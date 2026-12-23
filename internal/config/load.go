package config

import (
	"fmt"
	"sort"
	"strings"
	"unicode/utf8"

	"github.com/campfireshuffle/nom-de-git/internal/brk"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Folder entries resolved: Path is the real folder an entry names.
type Listed struct {
	Path, Label string
	Line        int
}

// Setup is a config that was not refused, with its folders resolved.
type Setup struct {
	*Config
	Home, Dir string   // the home folder; ~/.config/nom-de-git
	Listed    []Listed // every entry, in file order
	Rules     []Listed // one per folder, shallow to deep: the order of the generated git rules
}

// Abs writes ~/x as /home/you/x.
func (s *Setup) Abs(p string) string {
	if strings.HasPrefix(p, "~/") {
		return s.Home + "/" + p[2:]
	}
	return p
}

// KeyOf is the account's key file, absolute: `key`, or ~/.ssh/nom-de-git-LABEL.
func (s *Setup) KeyOf(label string) string {
	k := s.Account(label).Key
	if k == "" {
		k = "~/.ssh/nom-de-git-" + label
	}
	return s.Abs(k)
}

// SSHOf is the command git runs for SSH for the account.
func (s *Setup) SSHOf(label string) string {
	if c := s.Account(label).SSHCommand; c != "" {
		return c
	}
	return "ssh -F " + s.Dir + "/" + label + ".ssh_config"
}

// Load reads home's config.toml and resolves every folder entry to the real folder, letter case as on
// disk, so whichever path leads there matches. An entry is text: it is never expanded as a pattern. A folder listed by two
// accounts refuses the whole config.
func Load(home string) (*Setup, error) {
	dir := home + "/.config/nom-de-git"
	cfg, err := Read(dir + "/config.toml")
	if err != nil {
		return nil, err
	}
	s := &Setup{Config: cfg, Home: home, Dir: dir}
	for _, f := range cfg.Folders {
		p := s.Abs(f.Entry)
		for strings.HasSuffix(p, "/") && p != "/" {
			p = p[:len(p)-1]
		}
		if !brk.Is("no-resolve") {
			if r := sys.ReadlinkF(p); r != "" {
				p = r
			}
		}
		if r := sys.OnDisk(p); r != "" && !brk.Is("typed-case") {
			p = r
		}
		s.Listed = append(s.Listed, Listed{Path: p, Label: f.Label, Line: f.Line})
	}
	if brk.Is("drop-last") {
		last := map[string]int{}
		for i, l := range s.Listed {
			last[l.Label] = i
		}
		var kept []Listed
		for i, l := range s.Listed {
			if last[l.Label] != i {
				kept = append(kept, l)
			}
		}
		s.Listed = kept
	}
	if !brk.Is("no-checks") {
		owner := map[string]string{}
		for _, l := range s.Listed {
			if o, ok := owner[l.Path]; ok && o != l.Label {
				return nil, Refused(fmt.Sprintf("config.toml line %d: folder %s is listed by [%s] and [%s]", l.Line, l.Path, o, l.Label))
			}
			owner[l.Path] = l.Label
		}
		for _, l := range s.Listed {
			if strings.Contains(l.Path, `\`) {
				return nil, Refused(fmt.Sprintf("config.toml line %d: folder %s in [%s] has a backslash", l.Line, l.Path, l.Label))
			}
		}
	}
	s.Rules = append([]Listed(nil), s.Listed...)
	if brk.Is("typed-order") {
		return s, nil
	}
	deep := brk.Is("deep-first")
	sort.SliceStable(s.Rules, func(i, j int) bool {
		a, b := s.Rules[i], s.Rules[j]
		la, lb := utf8.RuneCountInString(a.Path), utf8.RuneCountInString(b.Path)
		if la != lb {
			return (la < lb) != deep
		}
		if a.Path != b.Path {
			return a.Path < b.Path
		}
		return fmt.Sprint(a.Line) < fmt.Sprint(b.Line)
	})
	seen := map[string]bool{}
	rules := s.Rules[:0]
	for _, l := range s.Rules {
		if !seen[l.Path] {
			seen[l.Path] = true
			rules = append(rules, l)
		}
	}
	s.Rules = rules
	return s, nil
}

// Places is the generated list `places`: the default, then every listed folder by its real path, with its
// label and login. The gh wrapper and the report search it.
func (s *Setup) Places() string {
	var b strings.Builder
	fmt.Fprintf(&b, "default\t%s\t%s\n", s.Default, s.Account(s.Default).GitHub)
	for _, l := range s.Listed {
		if l.Path != "" {
			fmt.Fprintf(&b, "%s\t%s\t%s\n", l.Path, l.Label, s.Account(l.Label).GitHub)
		}
	}
	return b.String()
}
