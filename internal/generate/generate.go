// Package generate makes the text of every file `ndg apply` writes, from a loaded config.
package generate

import (
	"fmt"
	"sort"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/config"
	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/place"
)

// made is the first line of every generated file but `places`.
const made = "# Made by ndg apply from config.toml. Do not edit."

// IsMade reports whether text is of a file apply made: its first line says so.
func IsMade(text string) bool { return strings.HasPrefix(text, made+"\n") }

// File is one generated file: its name in ~/.config/nom-de-git and its text.
type File struct{ Name, Text string }

// Files makes the generated files, in the order apply puts them in place: `places`, then per label in byte order
// LABEL.gitconfig and, without ssh_command, LABEL.ssh_config. `gitconfig` is last, so that it never names a file
// that is not there yet.
func Files(s *config.Setup) []File {
	files := []File{{"places", place.List(s)}}
	accounts := append([]config.Account(nil), s.Accounts...)
	sort.Slice(accounts, func(i, j int) bool { return accounts[i].Label < accounts[j].Label })
	for _, a := range accounts {
		files = append(files, File{a.Label + ".gitconfig", accountConfig(s, a)})
		if a.SSHCommand == "" {
			files = append(files, File{a.Label + ".ssh_config", sshConfig(s, a.Label)})
		}
	}
	return append(files, File{"gitconfig", rules(s)})
}

// quoted escapes a value for inside double quotes in a git config file.
func quoted(v string) string {
	return strings.NewReplacer(`\`, `\\`, `"`, `\"`, "\n", `\n`).Replace(v)
}

// literal escapes a folder for a gitdir: rule, inside its double quotes, so that git takes every character as
// typed and none as a pattern.
var literal = strings.NewReplacer("[", `\\[`, "]", `\\]`, "*", `\\*`, "?", `\\?`, `"`, `\"`)

// credentialHelper is the https credential helper of an account, as git holds the value: it asks gh for LOGIN's
// github.com token and hands git nothing when there is none. It names the host, so a GH_HOST set for
// another host changes nothing.
func credentialHelper(login string) string {
	return `!f() { test "$1" = get || exit 0; t=$(gh auth token --hostname github.com --user ` + login +
		` 2>/dev/null) && test -n "$t" && { echo username=` + login + `; echo password=$t; } || echo 'ndg: gh has no token for ` +
		login + `; see gh auth status' >&2; }; f`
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
		folder := strings.TrimSuffix(r.Path, "/") // only / itself ends in one
		if !mutant.Is("no-escape") {
			folder = literal.Replace(folder)
		}
		fmt.Fprintf(&b, "[includeIf \"gitdir:%s/\"]\n  path = %s.gitconfig\n", folder, r.Label)
	}
	return b.String()
}

// accountConfig is LABEL.gitconfig: the same full set of keys for every account, so nothing of the default
// shows through.
func accountConfig(s *config.Setup, a config.Account) string {
	signingKey := s.KeyFile(a.Label) + ".pub"
	if mutant.Is("sign-default") {
		signingKey = s.Home + "/.ssh/nom-de-git-" + a.Label + ".pub"
	}
	if mutant.Is("sign-other") && a.SSHCommand != "" {
		signingKey = s.KeyFile(s.Default) + ".pub"
	}
	return made + `
[user]
  name = "` + quoted(a.Name) + `"
  email = "` + quoted(a.Email) + `"
  signingkey = "` + quoted(signingKey) + `"
[gpg]
  format = ssh
[commit]
  gpgsign = true
[core]
  sshCommand = "` + quoted(s.GitSSHCommand(a.Label)) + `"
[credential "https://github.com"]
  helper =
  helper = "` + quoted(credentialHelper(a.GitHub)) + `"
`
}

// sshConfig is LABEL.ssh_config: the account's key, offered to github.com only; every other host is as the
// person's own ssh config has it. ControlPath none: a connection the person's config shares (ControlMaster)
// is keyed by host, not by account, so the next account's push would go out as the one that opened it.
func sshConfig(s *config.Setup, label string) string {
	ownConnection := "  ControlPath none\n"
	if mutant.Is("shares-connections") {
		ownConnection = ""
	}
	return made + `
Host github.com ssh.github.com
  IdentityFile "` + s.KeyFile(label) + `"
  IdentitiesOnly yes
` + ownConnection + `Match all
Include ~/.ssh/config
Include /etc/ssh/ssh_config
`
}
