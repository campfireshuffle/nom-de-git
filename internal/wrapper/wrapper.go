// Package wrapper is ndg reached through a link named gh. The rule: a place has exactly one identity, the
// listed folder nearest above you (for a repo, above where its .git lives), else the default. The wrapper
// gives gh that identity's github.com token in GH_TOKEN and reads NOTHING else: not -R/--repo, not
// GH_REPO, not a URL, not an owner/name argument, not ~/.gitconfig.
//
// It leaves a GH_TOKEN or GITHUB_TOKEN alone, passes `gh auth ...` through with no token (its only look at
// an argument), steps aside whenever GH_HOST is set, never reading its value, writes nothing, and hands
// every argument to the real gh unchanged. Its messages, all three: `ndg: LOGIN is not logged in to gh`
// (exit 1), `ndg: cannot read PATH` (the generated list, exit 1) and `ndg: cannot find the real gh on
// PATH` (127).
package wrapper

import (
	"fmt"
	"os"
	"os/exec"
	"strings"
	"syscall"

	"github.com/campfireshuffle/nom-de-git/internal/brk"
	"github.com/campfireshuffle/nom-de-git/internal/place"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Run runs the real gh with args, as the place's account. It returns only when it does not run gh.
func Run(args []string) int {
	real := findReal()
	if real == "" {
		fmt.Fprintln(os.Stderr, "ndg: cannot find the real gh on PATH")
		return 127
	}
	env := os.Environ()
	if len(args) > 0 && args[0] == "auth" && !brk.Is("token-into-auth") {
		if brk.Is("auth-prints") || brk.Is("auth-rewrites-gitconfig") {
			return authThen(real, args)
		}
		return run(real, args, env)
	}
	if os.Getenv("GH_TOKEN")+os.Getenv("GITHUB_TOKEN") != "" && !brk.Is("overwrites-token") {
		return run(real, args, env)
	}
	if host := os.Getenv("GH_HOST"); host != "" && !brk.Is("ignores-GH_HOST") && !(brk.Is("reads-GH_HOST") && host == "github.com") {
		return run(real, args, env)
	}

	// The identity of this place: the path search over the list `ndg apply` generated.
	places := os.Getenv("HOME") + "/.config/nom-de-git/places"
	if !sys.IsFile(places) {
		return run(real, args, env) // never applied: nothing is generated, so gh runs as it always did
	}
	b, err := os.ReadFile(places)
	if !sys.CanRead(places) || err != nil {
		fmt.Fprintf(os.Stderr, "ndg: cannot read %s\n", places)
		return 1
	}
	start := place.Here()
	if brk.Is("default-outside-repo") {
		if _, in := place.GitDir(env); !in {
			start = "/"
		}
	}
	hit, _ := place.Search(string(b), start)
	login := hit.Login
	switch {
	case brk.Is("no-place"):
		login = ""
	case brk.Is("wrapper-asks-git"):
		login = asksGit()
	}
	if brk.On {
		login = honours(login, string(b), args)
	}
	found := login
	if login == "" {
		login = "none"
	}

	lookup := []string{"auth", "token", "--hostname", "github.com", "--user", login}
	if brk.Is("no-hostname") {
		lookup = []string{"auth", "token", "--user", login}
	}
	cmd := exec.Command(real, lookup...)
	cmd.Stdin = os.Stdin
	out, err := cmd.Output()
	if err != nil {
		fmt.Fprintf(os.Stderr, "ndg: %s is not logged in to gh\n", login)
		return 1
	}
	if brk.Is("prints-a-line") {
		fmt.Fprintf(os.Stderr, "ndg: gh runs as %s\n", found)
	}
	if brk.Is("adds-an-argument") {
		args = append(args, "--hostname", "github.com")
	}
	return run(real, args, append(without(env, "GH_TOKEN"), "GH_TOKEN="+strings.TrimRight(string(out), "\n")))
}

// findReal is the first gh on PATH that is not this program, compared as files, links resolved.
func findReal() string {
	exe, _ := os.Executable()
	self := sys.ReadlinkF(exe)
	names := brk.Is("compare-names") // the mutant compares names, and so calls itself
	if names {
		self = os.Args[0]
		if !strings.Contains(self, "/") {
			for _, d := range dirs() {
				if sys.CanRun(d + "/" + self) {
					self = d + "/" + self
					break
				}
			}
		}
	}
	for _, d := range dirs() {
		p := d + "/gh"
		if !sys.CanRun(p) {
			continue
		}
		if (names && p != self) || (!names && sys.ReadlinkF(p) != self) {
			return p
		}
	}
	return ""
}

// dirs are the PATH folders as the shell splits them for a for loop.
func dirs() []string {
	path := os.Getenv("PATH")
	if path == "" {
		return nil
	}
	return strings.Split(strings.TrimSuffix(path, ":"), ":")
}

// run replaces this process with the real gh.
func run(real string, args, env []string) int {
	err := syscall.Exec(real, append([]string{real}, args...), env)
	fmt.Fprintln(os.Stderr, err)
	return 126
}

func without(env []string, name string) []string {
	var out []string
	for _, e := range env {
		if !strings.HasPrefix(e, name+"=") {
			out = append(out, e)
		}
	}
	return out
}
