// Package wrapper is ndg reached through a link named gh. The rule: a place has exactly one identity, the
// listed folder nearest above you (for a repo, above where its .git lives), else the default. The wrapper
// gives gh that identity's github.com token in GH_TOKEN and reads NOTHING else: not -R/--repo, not
// GH_REPO, not a URL, not an owner/name argument, not ~/.gitconfig.
//
// It leaves a GH_TOKEN or GITHUB_TOKEN alone, passes `gh auth ...` through with no token (its only look at
// an argument), steps aside whenever GH_HOST is set, never reading its value, writes nothing, and hands
// every argument to the real gh unchanged. Its messages, all three: `ndg: gh has no token for LOGIN; see gh auth status`
// (exit 1), `ndg: cannot read PATH` (the generated list, exit 1) and `ndg: cannot find the real gh on
// PATH` (127).
package wrapper

import (
	"cmp"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"syscall"

	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/place"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Run runs the real gh with args, as the place's account. It returns only when it does not run gh.
func Run(args []string) int {
	gh := findReal()
	if gh == "" {
		fmt.Fprintln(os.Stderr, "ndg: cannot find the real gh on PATH")
		return 127
	}
	env := os.Environ()
	if len(args) > 0 && args[0] == "auth" && !mutant.Is("token-into-auth") {
		if mutant.Is("auth-prints") || mutant.Is("auth-rewrites-gitconfig") {
			return authThen(gh, args)
		}
		return become(gh, args, env)
	}
	if stepsAside() {
		return become(gh, args, env)
	}
	places := os.Getenv("HOME") + "/.config/nom-de-git/places"
	if !sys.IsFile(places) {
		return become(gh, args, env) // never applied: nothing is generated, so gh runs as it always did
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
	token, err := tokenOf(gh, login)
	if err != nil {
		fmt.Fprintf(os.Stderr, "ndg: gh has no token for %s; see gh auth status\n", login)
		return 1
	}
	if mutant.Is("prints-a-line") {
		fmt.Fprintf(os.Stderr, "ndg: gh runs as %s\n", login)
	}
	if mutant.Is("adds-an-argument") {
		args = append(args, "--hostname", "github.com")
	}
	return become(gh, args, append(sys.WithoutEnv(env, "GH_TOKEN"), "GH_TOKEN="+token))
}

// stepsAside reports whether the person's own environment already chooses for gh: a token, or any GH_HOST.
func stepsAside() bool {
	if os.Getenv("GH_TOKEN")+os.Getenv("GITHUB_TOKEN") != "" && !mutant.Is("overwrites-token") {
		return true
	}
	host := os.Getenv("GH_HOST")
	return host != "" && !mutant.Is("ignores-GH_HOST") && !(mutant.Is("reads-GH_HOST") && host == "github.com")
}

// tokenOf asks the real gh for the login's github.com token. It fails when that account is not logged in.
func tokenOf(gh, login string) (string, error) {
	args := []string{"auth", "token", "--hostname", "github.com", "--user", login}
	if mutant.Is("no-hostname") {
		args = []string{"auth", "token", "--user", login}
	}
	cmd := exec.Command(gh, args...)
	cmd.Stdin = os.Stdin
	out, err := cmd.Output()
	return strings.TrimRight(string(out), "\n"), err
}

// findReal is the first gh on PATH that is not this program, "" when there is none. It compares the files
// behind the links: by name the wrapper would find itself under another path, and call itself without end.
func findReal() string {
	exe, _ := os.Executable()
	self, realPath := sys.RealPath(exe), sys.RealPath
	if mutant.Is("compare-names") {
		self, realPath = nameAsRun(), func(path string) string { return path }
	}
	for _, dir := range pathDirs() {
		if gh := dir + "/gh"; sys.CanRun(gh) && realPath(gh) != self {
			return gh
		}
	}
	return ""
}

// pathDirs are the folders of PATH.
func pathDirs() []string {
	path := strings.TrimSuffix(os.Getenv("PATH"), ":")
	if path == "" {
		return nil
	}
	return strings.Split(path, ":")
}

// become replaces this process with the real gh. It returns, with an exit code, only when that fails.
func become(gh string, args, env []string) int {
	err := syscall.Exec(gh, append([]string{gh}, args...), env)
	fmt.Fprintln(os.Stderr, err)
	return 126
}
