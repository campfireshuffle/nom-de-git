// Package place finds the account of a place. This is the one path search, used by the gh wrapper and the
// report alike: start at a folder; if an account lists it, that is the account; otherwise go up one folder and
// look again; at the top, the default. Git does the same search itself, over the rules package generate writes.
package place

import (
	"fmt"
	"os"
	"os/exec"
	"path"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/config"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Default is the word that stands for a folder where the default account applies.
const Default = "default"

// Hit is what the search found: the label, its login, and the listed folder or Default.
type Hit struct{ Label, Login, Folder string }

// List is the text the search reads, and of the generated file `places`: the line `default TAB label TAB login`,
// then a line `real folder TAB label TAB login` per listed folder, in the order of the config.
func List(s *config.Setup) string {
	var b strings.Builder
	line := func(folder, label string) {
		fmt.Fprintf(&b, "%s\t%s\t%s\n", folder, label, s.Account(label).GitHub)
	}
	line(Default, s.Default)
	for _, l := range s.Listed {
		if l.Path != "" {
			line(l.Path, l.Label)
		}
	}
	return b.String()
}

// Search returns the nearest folder of list at or above start, else the default. start is a real path, as Start
// gives it. The Hit is empty when the list has no default.
func Search(list, start string) Hit {
	hits := map[string]Hit{} // by folder, and Default
	for _, line := range strings.Split(list, "\n") {
		f := append(strings.Split(line, "\t"), "", "") // a short line has empty fields
		hits[f[0]] = Hit{Label: f[1], Login: f[2], Folder: f[0]}
	}
	for dir := start; path.IsAbs(dir); dir = path.Dir(dir) {
		if h, ok := hits[dir]; ok {
			return h
		}
		if dir == "/" {
			break
		}
	}
	return hits[Default]
}

// GitDir is git's answer to `git rev-parse --absolute-git-dir` here, and whether git gave one.
func GitDir(env []string) (dir string, inRepo bool) {
	cmd := exec.Command("git", "rev-parse", "--absolute-git-dir")
	cmd.Env = env
	out, err := cmd.Output()
	return strings.TrimRight(string(out), "\n"), err == nil
}

// Start is where the search starts, as a real path: for a repo, where its .git lives, so that a worktree keeps
// its repo's account; otherwise the folder you are in.
func Start(gitDir string, inRepo bool) string {
	if inRepo && gitDir != "" {
		return sys.RealPath(gitDir)
	}
	return sys.WorkingDir()
}

// Here is the start of the search where you are, asking git with the environment as it is.
func Here() string { return Start(GitDir(os.Environ())) }
