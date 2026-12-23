// Package generate makes the text of every file `ndg apply` writes, from a loaded config.
package generate

import (
	"fmt"
	"sort"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/brk"
	"github.com/campfireshuffle/nom-de-git/internal/config"
)

const made = "# Made by ndg apply from config.toml. Do not edit."

// Names lists the generated files, in the order apply writes them: gitconfig, places, then per label in
// byte order LABEL.gitconfig and, without ssh_command, LABEL.ssh_config.
func Names(s *config.Setup) []string {
	names := []string{"gitconfig", "places"}
	var labels []string
	for _, a := range s.Accounts {
		labels = append(labels, a.Label)
	}
	sort.Strings(labels)
	for _, l := range labels {
		names = append(names, l+".gitconfig")
		if s.Account(l).SSHCommand == "" {
			names = append(names, l+".ssh_config")
		}
	}
	return names
}

// q writes a value for inside double quotes in a git config file.
func q(v string) string {
	return strings.NewReplacer(`\`, `\\`, `"`, `\"`, "\n", `\n`).Replace(v)
}

// patterns makes every character of a folder literal in a gitdir: rule, inside its double quotes.
var patterns = strings.NewReplacer("[", `\\[`, "]", `\\]`, "*", `\\*`, "?", `\\?`, `"`, `\"`)

// Helper is the https credential helper of an account, as git holds the value: it asks gh for LOGIN's
// github.com token and hands git nothing when there is none. It names the host, so a GH_HOST set for
// another host changes nothing.
func Helper(login string) string {
	return `!f() { test "$1" = get || exit 0; t=$(gh auth token --hostname github.com --user ` + login +
		` 2>/dev/null) && test -n "$t" && { echo username=` + login + `; echo password=$t; } || echo 'ndg: ` +
		login + ` is not logged in to gh' >&2; }; f`
}

// File is the text of one generated file.
func File(s *config.Setup, name string) string {
	switch {
	case name == "places":
		return s.Places()
	case name == "gitconfig":
		return rules(s)
	case strings.HasSuffix(name, ".gitconfig"):
		return account(s, strings.TrimSuffix(name, ".gitconfig"))
	case strings.HasSuffix(name, ".ssh_config"):
		return sshConfig(s, strings.TrimSuffix(name, ".ssh_config"))
	}
	return ""
}

// rules is the path search as git rules: weakest first, the default account, then the listed folders
// shallow to deep, so the folder nearest a repo is the last match and wins.
func rules(s *config.Setup) string {
	var b strings.Builder
	fmt.Fprintf(&b, "%s\n[include]\n  path = %s.gitconfig\n", made, s.Default)
	for _, r := range s.Rules {
		if r.Path == "" {
			continue
		}
		p := r.Path
		if p == "/" {
			p = ""
		}
		if !brk.Is("no-escape") {
			p = patterns.Replace(p)
		}
		fmt.Fprintf(&b, "[includeIf \"gitdir:%s/\"]\n  path = %s.gitconfig\n", p, r.Label)
	}
	return b.String()
}

// account is LABEL.gitconfig: the same full set of keys for every account, so nothing of the default
// shows through.
func account(s *config.Setup, label string) string {
	a := s.Account(label)
	sk := s.KeyOf(label) + ".pub"
	if brk.Is("sign-default") {
		sk = s.Home + "/.ssh/nom-de-git-" + label + ".pub"
	}
	if brk.Is("sign-other") && a.SSHCommand != "" {
		sk = s.KeyOf(s.Default) + ".pub"
	}
	return made + `
[user]
  name = "` + q(a.Name) + `"
  email = "` + q(a.Email) + `"
  signingkey = "` + q(sk) + `"
[gpg]
  format = ssh
[commit]
  gpgsign = true
[core]
  sshCommand = "` + q(s.SSHOf(label)) + `"
[credential "https://github.com"]
  helper =
  helper = "` + q(Helper(a.GitHub)) + `"
`
}

// sshConfig is LABEL.ssh_config: the account's key, offered to github.com only; every other host is as the
// person's own ssh config has it. ControlPath none: a connection the person's config shares (ControlMaster)
// is keyed by host, not by account, so the next account's push would go out as the one that opened it.
func sshConfig(s *config.Setup, label string) string {
	shared := "  ControlPath none\n"
	if brk.Is("shares-connections") {
		shared = ""
	}
	return made + `
Host github.com ssh.github.com
  IdentityFile "` + s.KeyOf(label) + `"
  IdentitiesOnly yes
` + shared + `Match all
Include ~/.ssh/config
Include /etc/ssh/ssh_config
`
}

// Made reports whether b is a file apply made: its first line says so.
func Made(b []byte) bool { return strings.HasPrefix(string(b), made+"\n") }
