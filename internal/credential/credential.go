// Package credential is git's credential helper for https://github.com remotes. git runs `ndg credential LOGIN
// get`, by ndg's full path, whatever program started git. It hands git the account's token, or nothing and
// the reason on stderr.
package credential

import (
	"fmt"
	"io"
	"os"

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
	token, err := gh.Token(gh.Find(), login)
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
