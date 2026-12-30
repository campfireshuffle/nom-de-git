// Package gh finds the real gh and asks it for an account's token. Both ways a token leaves ndg use it: the gh
// wrapper and git's credential helper.
package gh

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Asking gh for a token ends in one of three states: a token, ErrNotFound, or NoToken.

// ErrNotFound means that there is no gh to ask.
var ErrNotFound = errors.New("cannot find gh")

// NoToken means that gh has no token for Login. Reason is gh's own: logged out, a locked keychain, offline.
type NoToken struct{ Login, Reason string }

func (e NoToken) Error() string { return "gh has no token for " + e.Login + ": " + e.Reason }

// Token asks the gh at path for the login's github.com token.
func Token(path, login string) (string, error) {
	if path == "" {
		return "", ErrNotFound
	}
	args := []string{"auth", "token", "--hostname", "github.com", "--user", login}
	if mutant.Is("no-hostname") {
		args = []string{"auth", "token", "--user", login}
	}
	out, err := exec.Command(path, args...).Output()
	token := strings.TrimRight(string(out), "\n")
	var exit *exec.ExitError
	switch {
	case errors.As(err, &exit):
		reason, _, _ := strings.Cut(string(exit.Stderr), "\n")
		return "", NoToken{login, reason}
	case err != nil:
		return "", NoToken{login, err.Error()}
	case token == "":
		return "", NoToken{login, "it gave an empty one"}
	}
	return token, nil
}

// Owner asks GitHub, through the gh at path, whose token GH_TOKEN is. "" means that it could not be checked.
// The token must go to GitHub and nowhere else, so gh gets the full URL and little of your environment: your
// gh config can name another server or a socket, and your pager and gh's telemetry would inherit the token.
// The time limit keeps git from hanging, also when a child of gh keeps the pipe open.
func Owner(path string, limit time.Duration) string {
	ctx, cancel := context.WithTimeout(context.Background(), limit)
	defer cancel()
	cmd := exec.CommandContext(ctx, path, "api", "https://api.github.com/user", "-q", ".login")
	cmd.WaitDelay = time.Second
	if !mutant.Is("credential-checks-with-own-env") {
		cmd.Env = []string{"GH_CONFIG_DIR=/nonexistent", "GH_TELEMETRY=disabled"}
		for _, name := range []string{"GH_TOKEN", "HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy",
			"NO_PROXY", "no_proxy", "SSL_CERT_FILE", "SSL_CERT_DIR"} {
			if value, ok := os.LookupEnv(name); ok {
				cmd.Env = append(cmd.Env, name+"="+value)
			}
		}
	}
	out, err := cmd.Output()
	login := strings.TrimRight(string(out), "\n")
	if err != nil || strings.ContainsAny(login, " \n") {
		return ""
	}
	return login
}

// barePath is the PATH of a program that did not get yours: Homebrew's git, cron, a desktop app.
const barePath = "/usr/bin:/bin:/usr/sbin:/sbin"

// Find is the real gh, "" when there is none.
func Find() string { return find(os.Getenv("PATH")) }

// FindBare is the gh that a program with a bare PATH reaches through ndg.
func FindBare() string { return find(barePath) }

// find looks on path, then beside ndg, where a package manager puts both, then where gh usually is. It skips
// this program, comparing the files behind the links: by name the wrapper would find itself under another path,
// and call itself without end.
func find(path string) string {
	exe, _ := os.Executable()
	self, realPath := sys.RealPath(exe), sys.RealPath
	if mutant.Is("compare-names") {
		self, realPath = asRun(), func(path string) string { return path }
	}
	dirs := split(path)
	if home := os.Getenv("HOME"); !mutant.Is("gh-on-path-only") {
		dirs = append(dirs, linkDirs(home+"/.config/nom-de-git/ndg")...)
		dirs = append(dirs, "/opt/homebrew/bin", "/usr/local/bin", "/home/linuxbrew/.linuxbrew/bin", home+"/.local/bin")
	}
	for _, dir := range dirs {
		if gh := dir + "/gh"; sys.CanRun(gh) && realPath(gh) != self {
			return gh
		}
	}
	return ""
}

// split is the folders of a PATH.
func split(path string) []string {
	path = strings.TrimSuffix(path, ":")
	if path == "" {
		return nil
	}
	return strings.Split(path, ":")
}

// linkDirs is the folder of each file on the way from a link to what it points at in the end.
func linkDirs(path string) []string {
	var dirs []string
	for range 40 {
		target, err := os.Readlink(path)
		if err != nil {
			break
		}
		if !filepath.IsAbs(target) {
			target = filepath.Join(filepath.Dir(path), target)
		}
		path = target
		dirs = append(dirs, filepath.Dir(path))
	}
	return dirs
}

// asRun is the path this program was run by, links not resolved: what NDG_BREAK=compare-names compares.
func asRun() string {
	name := os.Args[0]
	if strings.Contains(name, "/") {
		return name
	}
	for _, dir := range split(os.Getenv("PATH")) {
		if sys.CanRun(dir + "/" + name) {
			return dir + "/" + name
		}
	}
	return name
}
