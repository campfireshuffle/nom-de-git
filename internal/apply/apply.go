// Package apply is `ndg apply`: regenerate ndg's own files from config.toml. Silent on success; a
// second run changes no byte; a refused config changes nothing.
package apply

import (
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/config"
	"github.com/campfireshuffle/nom-de-git/internal/generate"
	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Run applies the config under home and returns the exit code: 0, 1 when a file cannot be written, 2 when the
// config is refused or a file cannot be read. self is the path the links go to.
func Run(home, self string, stdout, stderr io.Writer) int {
	s, err := config.Load(home)
	if err != nil {
		fmt.Fprintf(stderr, "ndg: %s\n", err)
		return 2
	}
	dir := s.Dir
	have := existing(dir)
	for _, f := range append(have, dir+"/bin/gh") { // every file apply reads back
		if sys.IsFile(f) && !sys.CanRead(f) && !mutant.Is("raw-errors") {
			fmt.Fprintf(stderr, "ndg: cannot read %s\n", f)
			return 2
		}
	}
	want := generate.Files(s)
	if upToDate(have, want) && linked(dir, self) && !mutant.Is("always-write") {
		if mutant.Is("apply-prints") {
			fmt.Fprintln(stdout, "All good.")
		}
		return 0
	}
	if err := write(dir, self, want); err != nil {
		if mutant.Is("raw-errors") {
			fmt.Fprintln(stderr, err)
		} else {
			fmt.Fprintf(stderr, "ndg: cannot write in %s\n", dir)
		}
		return 1
	}
	return 0
}

// UpToDate reports whether the generated files are what the config gives now.
func UpToDate(s *config.Setup) bool { return upToDate(existing(s.Dir), generate.Files(s)) }

// write puts the files and the links in place. Each is written whole in a folder next to them and then
// renamed, so git and gh never read half a file.
func write(dir, self string, files []generate.File) error {
	tmp := fmt.Sprintf("%s/.new.%d", dir, os.Getpid())
	defer os.RemoveAll(tmp)
	for _, d := range []string{dir + "/bin", tmp} {
		if err := os.MkdirAll(d, 0o777); err != nil {
			return err
		}
	}
	for _, f := range files {
		if err := os.WriteFile(tmp+"/"+f.Name, []byte(f.Text), 0o666); err != nil {
			return err
		}
	}
	for _, f := range files {
		if err := os.Rename(tmp+"/"+f.Name, dir+"/"+f.Name); err != nil {
			return err
		}
	}
	removeStale(dir, files)
	if linked(dir, self) {
		return nil
	}
	for i, link := range links {
		new := fmt.Sprintf("%s/link%d", tmp, i)
		if err := os.Symlink(self, new); err != nil {
			return err
		}
		if err := os.Rename(new, dir+link); err != nil {
			return err
		}
	}
	return nil
}

// removeStale removes the generated files of an account no longer in the config.
func removeStale(dir string, files []generate.File) {
	keep := map[string]bool{}
	for _, f := range files {
		keep[f.Name] = true
	}
	for _, f := range existing(dir) {
		if !keep[filepath.Base(f)] {
			os.Remove(f)
		}
	}
}

// existing lists the generated files there now: gitconfig, places, and each *.gitconfig and *.ssh_config that
// apply made. One the person put there is not ours to compare or remove. One that cannot be read is listed, so
// that apply says so.
func existing(dir string) []string {
	var files []string
	for _, f := range []string{dir + "/gitconfig", dir + "/places"} {
		if sys.IsFile(f) {
			files = append(files, f)
		}
	}
	for _, pattern := range []string{"/*.gitconfig", "/*.ssh_config"} {
		matches, _ := filepath.Glob(dir + pattern)
		for _, f := range matches {
			if !sys.IsFile(f) {
				continue
			}
			text, err := os.ReadFile(f)
			if err != nil || generate.IsMade(string(text)) || mutant.Is("removes-any") {
				files = append(files, f)
			}
		}
	}
	return files
}

// upToDate reports whether the generated files there are exactly the ones wanted, byte for byte.
func upToDate(have []string, want []generate.File) bool {
	if len(have) != len(want) {
		return false
	}
	texts := map[string]string{}
	for _, f := range want {
		texts[f.Name] = f.Text
	}
	for _, f := range have {
		wanted, ok := texts[filepath.Base(f)]
		text, err := os.ReadFile(f)
		if !ok || err != nil || string(text) != wanted {
			return false
		}
	}
	return true
}

// links are the two ways in to ndg: `gh` for your shell, whose PATH has bin, and `ndg` for git's credential
// helper. The second is not in bin, where it would come before the ndg you installed.
var links = []string{"/bin/gh", "/ndg"}

// linked reports whether the links are there and go to self.
func linked(dir, self string) bool {
	for _, link := range links {
		if target, err := os.Readlink(dir + link); err != nil || target != self {
			return false
		}
	}
	return true
}

// Self is the path of this program as it was started, links not resolved, so that the links keep working
// when a package manager replaces the file behind that path.
func Self() string {
	if mutant.Is("self-resolved") { // the file behind the links, as it is today
		p, _ := os.Executable()
		p, _ = filepath.EvalSymlinks(p)
		return p
	}
	arg := os.Args[0]
	if !strings.Contains(arg, "/") { // typed as a bare name: the shell found it on PATH
		if p, err := exec.LookPath(arg); err == nil {
			arg = p
		}
	}
	if strings.Contains(arg, "/") {
		if p, err := filepath.Abs(arg); err == nil {
			return p
		}
	}
	p, _ := os.Executable()
	return p
}
