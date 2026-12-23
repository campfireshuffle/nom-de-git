// Package wrapper is ndg reached through a link named gh. The rule: a place has exactly one identity, the
// listed folder nearest above you (for a repo, above where its .git lives), else the default. The wrapper
// gives gh that identity's github.com token in GH_TOKEN and reads NOTHING else: not -R/--repo, not
// GH_REPO, not a URL, not an owner/name argument, not ~/.gitconfig.
//
// It leaves a GH_TOKEN or GITHUB_TOKEN alone, passes `gh auth ...` through with no token (its only look at
// an argument), steps aside whenever GH_HOST is set, never reading its value, writes nothing, and hands
// every argument to the real gh unchanged. Its messages, all three: `ndg: gh has no token for LOGIN: REASON`
// (exit 1), `ndg: cannot read PATH` (the generated list, exit 1) and `ndg: cannot find gh` (127).
package wrapper

import (
	"cmp"
	"fmt"
	"os"
	"syscall"

	"github.com/campfireshuffle/nom-de-git/internal/gh"
	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/place"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Run runs the real gh with args, as the place's account. It returns only when it does not run gh.
func Run(args []string) int {
	real := gh.Find()
	if real == "" {
		fmt.Fprintf(os.Stderr, "ndg: %s\n", gh.ErrNotFound)
		return 127
	}
	env := os.Environ()
	if len(args) > 0 && args[0] == "auth" && !mutant.Is("token-into-auth") {
		if mutant.Is("auth-prints") {
			return authThen(real, args)
		}
		return become(real, args, env)
	}
	if stepsAside() {
		return become(real, args, env)
	}
	places := os.Getenv("HOME") + "/.config/nom-de-git/places"
	if !sys.IsFile(places) {
		return become(real, args, env) // never applied: nothing is generated, so gh runs as it always did
	}
	list, err := os.ReadFile(places)
	if err != nil {
		fmt.Fprintf(os.Stderr, "ndg: cannot read %s\n", places)
		return 1
	}

	login := place.Search(string(list), place.Here()).Login
	if mutant.Enabled {
		login = brokenLogin(login, string(list), args)
	}
	login = cmp.Or(login, "none")
	token, err := gh.Token(real, login)
	if err != nil {
		fmt.Fprintf(os.Stderr, "ndg: %s\n", err)
		return 1
	}
	if mutant.Is("prints-a-line") {
		fmt.Fprintf(os.Stderr, "ndg: gh runs as %s\n", login)
	}
	if mutant.Is("adds-an-argument") {
		args = append(args, "--hostname", "github.com")
	}
	return become(real, args, append(sys.WithoutEnv(env, "GH_TOKEN"), "GH_TOKEN="+token))
}

// stepsAside reports whether the person's own environment already chooses for gh: a token, or any GH_HOST.
func stepsAside() bool {
	if os.Getenv("GH_TOKEN")+os.Getenv("GITHUB_TOKEN") != "" && !mutant.Is("overwrites-token") {
		return true
	}
	host := os.Getenv("GH_HOST")
	return host != "" && !mutant.Is("ignores-GH_HOST") && !(mutant.Is("reads-GH_HOST") && host == "github.com")
}

// become replaces this process with the real gh. It returns, with an exit code, only when that fails.
func become(gh string, args, env []string) int {
	err := syscall.Exec(gh, append([]string{gh}, args...), env)
	fmt.Fprintln(os.Stderr, err)
	return 126
}
