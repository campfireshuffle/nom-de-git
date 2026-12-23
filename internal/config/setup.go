package config

import (
	"sort"
	"strings"
	"unicode/utf8"

	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Listed is a folder entry resolved to the real folder it names.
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

// Load reads home's config.toml and resolves every folder entry to the real folder. A folder listed by two
// accounts refuses the whole config.
func Load(home string) (*Setup, error) {
	dir := home + "/.config/nom-de-git"
	cfg, err := Read(dir + "/config.toml")
	if err != nil {
		return nil, err
	}
	s := &Setup{Config: cfg, Home: home, Dir: dir}
	for _, f := range cfg.Folders {
		s.Listed = append(s.Listed, Listed{Path: resolve(s.expandHome(f.Entry)), Label: f.Label, Line: f.Line})
	}
	if mutant.Is("drop-last") {
		s.Listed = dropLast(s.Listed)
	}
	if err := checkListed(s.Listed); err != nil {
		return nil, err
	}
	s.Rules = shallowToDeep(s.Listed)
	return s, nil
}

// KeyFile is the account's private key, absolute: `key`, or ~/.ssh/nom-de-git-LABEL.
func (s *Setup) KeyFile(label string) string {
	if k := s.Account(label).Key; k != "" {
		return s.expandHome(k)
	}
	return s.Home + "/.ssh/nom-de-git-" + label
}

// GitSSHCommand is the command git runs for SSH for the account: `ssh_command`, or ssh with the generated
// LABEL.ssh_config.
func (s *Setup) GitSSHCommand(label string) string {
	if c := s.Account(label).SSHCommand; c != "" {
		return c
	}
	return "ssh -F " + s.Dir + "/" + label + ".ssh_config"
}

// expandHome writes ~/x as /home/you/x.
func (s *Setup) expandHome(path string) string {
	if rest, ok := strings.CutPrefix(path, "~/"); ok {
		return s.Home + "/" + rest
	}
	return path
}

// resolve is the real folder behind path, letter case as on disk, so that whichever path leads there matches. A
// folder that cannot be resolved stays as typed. path is text: it is never expanded as a pattern.
func resolve(path string) string {
	for strings.HasSuffix(path, "/") && path != "/" {
		path = path[:len(path)-1]
	}
	if !mutant.Is("no-resolve") {
		if real := sys.RealPath(path); real != "" {
			path = real
		}
	}
	if real := sys.OnDisk(path); real != "" && !mutant.Is("typed-case") {
		path = real
	}
	return path
}

// checkListed refuses what only the resolved folders show: one folder under two accounts, and a backslash in
// the folder behind a link.
func checkListed(listed []Listed) error {
	owner := map[string]string{} // path -> label
	for _, l := range listed {
		if o, ok := owner[l.Path]; ok && o != l.Label {
			if err := refuse(l.Line, "folder %s is listed by [%s] and [%s]", l.Path, o, l.Label); err != nil {
				return err
			}
		}
		owner[l.Path] = l.Label
	}
	for _, l := range listed {
		if strings.Contains(l.Path, `\`) {
			if err := refuse(l.Line, "folder %s in [%s] has a backslash", l.Path, l.Label); err != nil {
				return err
			}
		}
	}
	return nil
}

// shallowToDeep orders the folders so that one always comes after the folders above it, and drops repeats.
// Shorter paths come first, which is enough: a folder's path is longer than that of any folder above it.
func shallowToDeep(listed []Listed) []Listed {
	if mutant.Is("typed-order") {
		return listed
	}
	sorted := append([]Listed(nil), listed...)
	sort.SliceStable(sorted, func(i, j int) bool {
		a, b := sorted[i].Path, sorted[j].Path
		if la, lb := utf8.RuneCountInString(a), utf8.RuneCountInString(b); la != lb {
			return (la < lb) != mutant.Is("deep-first")
		}
		return a < b
	})
	var rules []Listed
	for i, l := range sorted {
		if i == 0 || l.Path != sorted[i-1].Path {
			rules = append(rules, l)
		}
	}
	return rules
}

// dropLast is NDG_BREAK=drop-last: the last folder of each account is lost.
func dropLast(listed []Listed) []Listed {
	last := map[string]int{}
	for i, l := range listed {
		last[l.Label] = i
	}
	var kept []Listed
	for i, l := range listed {
		if last[l.Label] != i {
			kept = append(kept, l)
		}
	}
	return kept
}
