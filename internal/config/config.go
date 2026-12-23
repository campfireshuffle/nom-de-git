// Package config reads config.toml and refuses it whole when it is wrong anywhere.
//
// A refusal is one line, `config.toml line N: REASON`, naming the first thing wrong in the order the file
// is read: every line top to bottom, then what only the whole file shows (a missing key, an unknown
// default, a bad folder entry).
package config

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"regexp"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/brk"
	"github.com/pelletier/go-toml/v2/unstable"
)

// Account is one block of the config.
type Account struct {
	Label, GitHub, Name, Email, SSHCommand, Key string
	Line                                        int // the line of its [label]
}

// Folder is one entry of a block's folders list, as typed.
type Folder struct {
	Label, Entry string
	Line         int // the line of its folders key
}

// Config is config.toml as read: the default label, the blocks and the folder entries, in file order.
type Config struct {
	Default  string
	Accounts []Account
	Folders  []Folder
}

// Account returns the block with this label, or an empty one.
func (c *Config) Account(label string) Account {
	for _, a := range c.Accounts {
		if a.Label == label {
			return a
		}
	}
	return Account{}
}

// Refused is the reason a config is not used. Its text follows `ndg: `.
type Refused string

func (r Refused) Error() string { return string(r) }

var (
	labelRE = regexp.MustCompile(`^[a-z0-9_-]+$`)
	loginRE = regexp.MustCompile(`^[A-Za-z0-9]+(-[A-Za-z0-9]+)*(_[A-Za-z0-9]+)?$`)
	keys    = map[string]bool{"github": true, "name": true, "email": true, "folders": true, "ssh_command": true, "key": true}
)

// Read reads the config file at path.
func Read(path string) (*Config, error) {
	fi, err := os.Stat(path)
	if err != nil || !fi.Mode().IsRegular() {
		return nil, Refused("no config at " + path)
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, Refused("cannot read " + path)
	}
	return Parse(data)
}

// reader holds what has been read so far, line by line, as the checks need it.
type reader struct {
	data    []byte
	cfg     Config
	cur     string         // the block being read, "" before the first
	hdr     map[string]int // label -> line of its header
	seen    map[string]bool
	keyLine map[string]int // label + "\x00" + key -> line
	val     map[string]string
	hasDef  bool
	defLine int
	err     error
}

// fail records the first refusal. It reports whether reading must stop. NDG_BREAK=no-checks ignores it.
func (r *reader) fail(line int, format string, a ...any) bool {
	if brk.Is("no-checks") {
		return false
	}
	if r.err == nil {
		r.err = Refused(fmt.Sprintf("config.toml line %d: ", line) + fmt.Sprintf(format, a...))
	}
	return true
}

func (r *reader) line(offset int) int { return 1 + bytes.Count(r.data[:offset], []byte("\n")) }

// Parse reads a config from its bytes.
func Parse(data []byte) (*Config, error) {
	r := &reader{data: data, hdr: map[string]int{}, seen: map[string]bool{}, keyLine: map[string]int{}, val: map[string]string{}}
	var p unstable.Parser
	p.Reset(data)
	next := 0 // where the expression after the last one read starts
	for p.NextExpression() {
		e := p.Expression()
		end := 0
		if e.Kind == unstable.KeyValue {
			end = int(e.Raw.Offset + e.Raw.Length)
			if r.keyValue(&p, e) {
				return nil, r.err
			}
		} else if e.Kind == unstable.Table || e.Kind == unstable.ArrayTable {
			it := e.Key()
			for it.Next() {
				end = int(it.Node().Raw.Offset + it.Node().Raw.Length)
			}
			if r.table(&p, e) {
				return nil, r.err
			}
		}
		next = end
		if i := bytes.IndexByte(data[end:], '\n'); i >= 0 {
			next = end + i + 1
		} else {
			next = len(data)
		}
	}
	if err := p.Error(); err != nil {
		if r.unreadable(next, err) {
			return nil, r.err
		}
	}
	if r.whole() {
		return nil, r.err
	}
	return &r.cfg, nil
}

func keyName(it unstable.Iterator) string {
	var parts []string
	for it.Next() {
		parts = append(parts, string(it.Node().Data))
	}
	return strings.Join(parts, ".")
}

func (r *reader) table(p *unstable.Parser, e *unstable.Node) bool {
	it := e.Key()
	it.Next()
	ln := r.line(int(it.Node().Raw.Offset))
	if e.Kind == unstable.ArrayTable {
		return r.fail(ln, "cannot read this line")
	}
	return r.header(keyName(e.Key()), ln)
}

func (r *reader) header(lab string, ln int) bool {
	if !labelRE.MatchString(lab) && r.fail(ln, "[%s] is not a label: use lower-case letters, digits, - or _", lab) {
		return true
	}
	if _, dup := r.hdr[lab]; dup && r.fail(ln, "two blocks are called [%s]", lab) {
		return true
	}
	if _, dup := r.hdr[lab]; !dup {
		r.cfg.Accounts = append(r.cfg.Accounts, Account{Label: lab, Line: ln})
	}
	r.hdr[lab] = ln
	r.cur = lab
	return false
}

// key checks a key where it stands: known, and not set before.
func (r *reader) key(k string, ln int) bool {
	if r.cur == "" {
		if k != "default" {
			return r.fail(ln, "unknown key %s", k)
		}
		if r.hasDef && r.fail(ln, "default is set twice") {
			return true
		}
		r.hasDef = true
		r.defLine = ln
		return false
	}
	if !keys[k] {
		return r.fail(ln, "unknown key %s in [%s]", k, r.cur)
	}
	id := r.cur + "\x00" + k
	if r.seen[id] && r.fail(ln, "%s is set twice in [%s]", k, r.cur) {
		return true
	}
	r.seen[id] = true
	r.keyLine[id] = ln
	return false
}

func (r *reader) keyValue(p *unstable.Parser, e *unstable.Node) bool {
	k := keyName(e.Key())
	ln := r.line(int(e.Raw.Offset))
	if r.key(k, ln) {
		return true
	}
	if !keys[k] && k != "default" {
		return false // only under no-checks
	}
	v := e.Value()
	if k == "folders" {
		if v.Kind != unstable.Array {
			return r.fail(ln, `folders must be a list, like ["~/work"]`)
		}
		it := v.Children()
		for it.Next() {
			n := it.Node()
			if n.Kind != unstable.String {
				if r.fail(ln, "cannot read the value of folders") {
					return true
				}
				continue
			}
			r.cfg.Folders = append(r.cfg.Folders, Folder{Label: r.cur, Entry: string(n.Data), Line: ln})
		}
		return false
	}
	if v.Kind != unstable.String {
		return r.fail(ln, "%s must be a quoted string", k)
	}
	if r.cur == "" {
		r.cfg.Default = string(v.Data)
	} else {
		r.val[r.cur+"\x00"+k] = string(v.Data)
	}
	return false
}

// unreadable turns a TOML syntax error into the refusal for the expression it is in, which starts at the
// first line from next on that is neither blank nor a comment.
func (r *reader) unreadable(next int, err error) bool {
	at := len(r.data)
	var perr *unstable.ParserError
	if errors.As(err, &perr) && perr.Highlight != nil {
		if off := cap(r.data) - cap(perr.Highlight); off >= 0 && off <= len(r.data) {
			at = off
		}
	}
	start, t := next, ""
	for start < len(r.data) {
		t = lineAt(r.data, start)
		end := bytes.IndexByte(r.data[start:], '\n')
		if (t != "" && !strings.HasPrefix(t, "#")) || end < 0 || start+end >= at {
			break
		}
		start += end + 1
	}
	if t == "" || strings.HasPrefix(t, "#") || start > at {
		return r.fail(r.line(min(at, len(r.data))), "cannot read this line")
	}
	ln := r.line(start)
	if strings.HasPrefix(t, "[") {
		e := strings.Index(t, "]")
		if e > 0 && tailOK(t[e+1:]) && r.header(t[1:e], ln) {
			return true
		}
		return r.fail(ln, "cannot read this line")
	}
	q := strings.Index(t, "=")
	if q < 0 {
		return r.fail(ln, "cannot read this line")
	}
	k := strings.TrimRight(t[:q], " \t")
	v := strings.TrimLeft(t[q+1:], " \t")
	if r.key(k, ln) {
		return true
	}
	if k == "folders" && r.cur != "" {
		if !strings.HasPrefix(v, "[") {
			return r.fail(ln, `folders must be a list, like ["~/work"]`)
		}
		if control(string(r.data[start:min(at+1, len(r.data))]), "\n\r") {
			return r.fail(ln, "a folders entry in [%s] has a control character", r.cur)
		}
		return r.fail(ln, "cannot read the value of folders")
	}
	if strings.HasPrefix(v, `"`) || strings.HasPrefix(v, "'") {
		return r.fail(ln, "cannot read the value of %s", k)
	}
	return r.fail(ln, "%s must be a quoted string", k)
}

// lineAt is the line that starts at offset, without its indent and line end.
func lineAt(data []byte, start int) string {
	l := data[start:]
	if i := bytes.IndexByte(l, '\n'); i >= 0 {
		l = l[:i]
	}
	return strings.TrimSuffix(strings.TrimLeft(string(l), " \t"), "\r")
}

func tailOK(s string) bool {
	s = strings.TrimLeft(s, " \t")
	return s == "" || strings.HasPrefix(s, "#")
}

// control reports a control character in s, other than TAB and those in except.
func control(s, except string) bool {
	for _, c := range []byte(s) {
		if (c < ' ' || c == 0x7f) && c != '\t' && !strings.ContainsRune(except, rune(c)) {
			return true
		}
	}
	return false
}

// whole runs the checks that need the whole file, in a fixed order: the first that fails is the one reported.
func (r *reader) whole() bool {
	for i := range r.cfg.Accounts {
		a := &r.cfg.Accounts[i]
		get := func(k string) string { return r.val[a.Label+"\x00"+k] }
		a.GitHub, a.Name, a.Email, a.SSHCommand, a.Key = get("github"), get("name"), get("email"), get("ssh_command"), get("key")
	}
	if len(r.cfg.Accounts) == 0 {
		n := bytes.Count(r.data, []byte("\n"))
		if len(r.data) > 0 && r.data[len(r.data)-1] != '\n' {
			n++
		}
		if r.fail(max(n, 1), "there is no account block") {
			return true
		}
	}
	if !r.hasDef {
		if r.fail(1, "default is missing") {
			return true
		}
	} else if _, ok := r.hdr[r.cfg.Default]; !ok && r.fail(r.defLine, "default names no block: %s", r.cfg.Default) {
		return true
	}
	logins := map[string]string{}
	for _, a := range r.cfg.Accounts {
		l := a.Label
		if a.GitHub == "" && r.fail(a.Line, "[%s] has no github", l) ||
			a.Name == "" && r.fail(a.Line, "[%s] has no name", l) ||
			a.Email == "" && r.fail(a.Line, "[%s] has no email", l) ||
			a.SSHCommand != "" && a.Key != "" && r.fail(a.Line, "[%s] sets both ssh_command and key: use one", l) {
			return true
		}
		if a.GitHub != "" && (!loginRE.MatchString(a.GitHub) || len(a.GitHub) > 39) &&
			r.fail(r.keyLine[l+"\x00github"], "github in [%s] is not a GitHub login: %s", l, a.GitHub) {
			return true
		}
		lo := strings.ToLower(a.GitHub)
		if other, dup := logins[lo]; brk.Is("one-login") && lo != "" && dup {
			return r.fail(a.Line, "[%s] and [%s] have the same github login %s", other, l, a.GitHub)
		}
		logins[lo] = l
	}
	for _, f := range r.cfg.Folders {
		if !strings.HasPrefix(f.Entry, "~/") && !strings.HasPrefix(f.Entry, "/") &&
			r.fail(f.Line, "folders entry %s in [%s] must start with ~/ or /", f.Entry, f.Label) {
			return true
		}
		if strings.Contains(f.Entry, `\`) && r.fail(f.Line, "folders entry %s in [%s] has a backslash", f.Entry, f.Label) {
			return true
		}
		if control(f.Entry, "") || strings.Contains(f.Entry, "\t") {
			if r.fail(f.Line, "a folders entry in [%s] has a control character", f.Label) {
				return true
			}
		}
	}
	return false
}
