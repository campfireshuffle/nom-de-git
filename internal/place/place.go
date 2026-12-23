// Package place is THE path search, used by the gh wrapper and the report alike. Start at a folder; if an
// account lists it, that is the identity; otherwise go up one folder and look again; at the top, the default.
package place

import (
	"os"
	"os/exec"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Hit is what the search found: the label, its login, and the listed folder or the word `default`.
type Hit struct{ Label, Login, Folder string }

// Search searches a list, the text of `places`: one line `default TAB label TAB login` and one line
// `real folder TAB label TAB login` per listed folder. It returns the nearest listed folder at or above
// start, else the default. ok is false when the list has no default.
func Search(list, start string) (h Hit, ok bool) {
	var def *Hit
	folders := map[string]Hit{}
	for _, line := range strings.Split(strings.TrimSuffix(list, "\n"), "\n") {
		f := strings.Split(line, "\t")
		for len(f) < 3 {
			f = append(f, "")
		}
		if f[0] == "default" {
			def = &Hit{Label: f[1], Login: f[2], Folder: "default"}
		} else if f[0] != "" {
			folders[f[0]] = Hit{Label: f[1], Login: f[2], Folder: f[0]}
		}
	}
	p := start
	for {
		if h, ok := folders[p]; ok {
			return h, true
		}
		if p == "/" || p == "" {
			break
		}
		i := strings.LastIndex(p, "/")
		if i < 0 {
			break
		}
		p = p[:i]
		if p == "" {
			p = "/"
		}
	}
	if def == nil {
		return Hit{}, false
	}
	return *def, true
}

// GitDir is git's answer to `git rev-parse --absolute-git-dir` here, and whether git gave one.
func GitDir(env []string) (string, bool) {
	cmd := exec.Command("git", "rev-parse", "--absolute-git-dir")
	cmd.Env = env
	out, err := cmd.Output()
	return strings.TrimRight(string(out), "\n"), err == nil
}

// Start is where the search starts, as a real path: for a repo, where its .git lives; otherwise the
// folder you are in.
func Start(gitDir string, inRepo bool) string {
	if inRepo && gitDir != "" {
		return sys.ReadlinkF(gitDir)
	}
	return sys.Physical()
}

// Here is the start of the search where you are, asking git with the environment as it is.
func Here() string { return Start(GitDir(os.Environ())) }
