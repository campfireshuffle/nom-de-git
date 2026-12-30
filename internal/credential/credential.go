// Package credential is git's credential helper for https://github.com remotes. git runs `ndg credential LOGIN
// get`, by ndg's full path, whatever program started git. It hands git the account's token, or nothing and
// the reason on stderr. When gh has none, a GH_TOKEN that GitHub says is the account's own will do: a sandbox
// may block the keychain and pass the token that way.
package credential

import (
	"fmt"
	"io"
	"os"
	"strings"
	"time"

	"github.com/campfireshuffle/nom-de-git/internal/gh"
	"github.com/campfireshuffle/nom-de-git/internal/mutant"
)

// Run answers git. git also tells a helper to store and to erase, which ndg does not do: gh keeps the tokens.
func Run(login, operation string, stdout, stderr io.Writer) int {
	if operation != "get" {
		return 0
	}
	if mutant.Is("credential-rewrites-gitconfig") {
		rewriteGitconfig()
	}
	path := gh.Find()
	token, err := gh.Token(path, login)
	_, noToken := err.(gh.NoToken)
	if env := os.Getenv("GH_TOKEN"); env != "" && !mutant.Is("credential-ignores-GH_TOKEN") &&
		(noToken || mutant.Is("credential-prefers-GH_TOKEN")) {
		owner := ""
		if !mutant.Is("credential-trusts-GH_TOKEN") {
			owner = gh.Owner(path, 10*time.Second)
		}
		switch {
		case mutant.Is("credential-trusts-GH_TOKEN") || owner != "" && strings.EqualFold(owner, login):
			token, err = env, nil
		case owner != "":
			err = fmt.Errorf("%w; GH_TOKEN is %s's", err, owner)
		default:
			err = fmt.Errorf("%w; GH_TOKEN could not be checked with GitHub", err)
		}
	}
	if err != nil {
		if mutant.Is("credential-quits") {
			fmt.Fprintln(stdout, "quit=1")
		}
		if mutant.Is("credential-empty") {
			fmt.Fprintf(stdout, "username=%s\npassword=\n", login)
		}
		fmt.Fprintf(stderr, "ndg: %s\n", err)
		return 1
	}
	if !mutant.Is("credential-no-username") {
		fmt.Fprintf(stdout, "username=%s\n", login)
	}
	fmt.Fprintf(stdout, "password=%s\n", token)
	return 0
}

// rewriteGitconfig replaces ~/.gitconfig with a copy: what NDG_BREAK=credential-rewrites-gitconfig does.
func rewriteGitconfig() {
	file := os.Getenv("HOME") + "/.gitconfig"
	if text, err := os.ReadFile(file); err == nil && os.WriteFile(file+".n", text, 0o644) == nil {
		os.Rename(file+".n", file)
	}
}
