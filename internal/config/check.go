package config

import (
	"bytes"
	"regexp"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/mutant"
)

// loginRE is a GitHub login: letters and digits with single hyphens between, and for a managed user an
// underscore and the company's short code. It is at most maxLogin long.
var loginRE = regexp.MustCompile(`^[A-Za-z0-9]+(-[A-Za-z0-9]+)*(_[A-Za-z0-9]+)?$`)

const maxLogin = 39

// checkWhole runs the checks that need the whole file, in a fixed order.
func (p *parser) checkWhole() error {
	if err := p.checkDefault(); err != nil {
		return err
	}
	logins := map[string]string{} // lower-case login -> label, for the break one-login
	for _, a := range p.cfg.Accounts {
		if err := p.checkAccount(a); err != nil {
			return err
		}
		login := strings.ToLower(a.GitHub)
		if other, dup := logins[login]; dup && mutant.Is("one-login") {
			return refuse(a.Line, "[%s] and [%s] have the same github login %s", other, a.Label, a.GitHub)
		}
		logins[login] = a.Label
	}
	for _, f := range p.cfg.Folders {
		if err := checkEntry(f); err != nil {
			return err
		}
	}
	return nil
}

func (p *parser) checkDefault() error {
	if len(p.cfg.Accounts) == 0 {
		lastLine := p.line(len(bytes.TrimSuffix(p.data, []byte("\n"))))
		if err := refuse(lastLine, "there is no account block"); err != nil {
			return err
		}
	}
	line, set := p.keyLines[blockKey{"", "default"}]
	if !set {
		return refuse(1, "default is missing")
	}
	if p.cfg.find(p.cfg.Default) == nil {
		return refuse(line, "default names no block: %s", p.cfg.Default)
	}
	return nil
}

func (p *parser) checkAccount(a Account) error {
	switch {
	case a.GitHub == "":
		return refuse(a.Line, "[%s] has no github", a.Label)
	case a.Name == "":
		return refuse(a.Line, "[%s] has no name", a.Label)
	case a.Email == "":
		return refuse(a.Line, "[%s] has no email", a.Label)
	case a.SSHCommand != "" && a.Key != "":
		return refuse(a.Line, "[%s] sets both ssh_command and key: use one", a.Label)
	case !loginRE.MatchString(a.GitHub) || len(a.GitHub) > maxLogin:
		return refuse(p.keyLines[blockKey{a.Label, "github"}], "github in [%s] is not a GitHub login: %s", a.Label, a.GitHub)
	}
	return nil
}

func checkEntry(f Folder) error {
	switch {
	case !strings.HasPrefix(f.Entry, "~/") && !strings.HasPrefix(f.Entry, "/"):
		return refuse(f.Line, "folders entry %s in [%s] must start with ~/ or /", f.Entry, f.Label)
	case strings.Contains(f.Entry, `\`):
		return refuse(f.Line, "folders entry %s in [%s] has a backslash", f.Entry, f.Label)
	case hasControl(f.Entry):
		return refuse(f.Line, "a folders entry in [%s] has a control character", f.Label)
	}
	return nil
}
