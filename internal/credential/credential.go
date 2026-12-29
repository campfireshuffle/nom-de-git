// Package credential is git's credential helper for https://github.com remotes. git runs `ndg credential LOGIN
// get`, by ndg's full path, whatever program started git. It hands git the account's token, or nothing and
// the reason on stderr. When gh has none, a GH_TOKEN that GitHub says is the account's own will do: a sandbox
// may block the keychain and pass the token that way.
package credential

import (
	"errors"
	"fmt"
	"io"
	"os"
	"strings"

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
	var noToken gh.NoToken
	if env := os.Getenv("GH_TOKEN"); env != "" && !mutant.Is("credential-ignores-GH_TOKEN") &&
		(errors.As(err, &noToken) || mutant.Is("credential-prefers-GH_TOKEN")) {
		if mutant.Is("credential-trusts-GH_TOKEN") || strings.EqualFold(gh.Owner(path), login) {
			token, err = env, nil
		} else {
			err = fmt.Errorf("%w; GH_TOKEN is not %s's or could not be checked", err, login)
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
