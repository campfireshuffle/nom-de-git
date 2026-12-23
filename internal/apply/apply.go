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

	"github.com/campfireshuffle/nom-de-git/internal/brk"
	"github.com/campfireshuffle/nom-de-git/internal/config"
	"github.com/campfireshuffle/nom-de-git/internal/generate"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Run applies the config under home and returns the exit code. self is the path bin/gh links to.
func Run(home, self string, stdout, stderr io.Writer) int {
	s, err := config.Load(home)
	if err != nil {
		fmt.Fprintf(stderr, "ndg: %s\n", err)
		return 2
	}
	g := s.Dir
	have := existing(g)
	for _, f := range append(have, g+"/bin/gh") { // every file apply reads back
		if sys.IsFile(f) && !sys.CanRead(f) && !brk.Is("raw-errors") {
			fmt.Fprintf(stderr, "ndg: cannot read %s\n", f)
			return 2
		}
	}
	names := generate.Names(s)
	want := map[string]string{}
	for _, n := range names {
		want[n] = generate.File(s, n)
	}
	if !brk.Is("always-write") && upToDate(g, have, want) && linked(g, self) {
		if brk.Is("apply-prints") {
			fmt.Fprintln(stdout, "All good.")
		}
		return 0
	}
	tmp := fmt.Sprintf("%s/.new.%d", g, os.Getpid())
	cant := func(err error) int {
		os.RemoveAll(tmp)
		if brk.Is("raw-errors") {
			fmt.Fprintln(stderr, err)
		} else {
			fmt.Fprintf(stderr, "ndg: cannot write in %s\n", g)
		}
		return 1
	}
	for _, d := range []string{g + "/bin", tmp} {
		if err := os.MkdirAll(d, 0o777); err != nil {
			return cant(err)
		}
	}
	for _, n := range names {
		if err := os.WriteFile(tmp+"/"+n, []byte(want[n]), 0o666); err != nil {
			return cant(err)
		}
	}
	for _, n := range append(names[1:], names[0]) { // the rules last: they never name a missing file
		if err := os.Rename(tmp+"/"+n, g+"/"+n); err != nil {
			return cant(err)
		}
	}
	for _, f := range existing(g) { // an account no longer in the config
		if _, ok := want[filepath.Base(f)]; !ok {
			os.Remove(f)
		}
	}
	if !linked(g, self) {
		if err := os.Symlink(self, tmp+"/gh"); err != nil {
			return cant(err)
		}
		if err := os.Rename(tmp+"/gh", g+"/bin/gh"); err != nil {
			return cant(err)
		}
	}
	os.Remove(tmp)
	return 0
}

// existing lists the generated files there now: gitconfig, places, and each *.gitconfig and *.ssh_config that
// apply made. One the person put there is not ours to compare or remove. One that cannot be read is listed, so
// that apply says so.
func existing(g string) []string {
	var files []string
	for _, f := range []string{g + "/gitconfig", g + "/places"} {
		if sys.IsFile(f) {
			files = append(files, f)
		}
	}
	for _, pat := range []string{"/*.gitconfig", "/*.ssh_config"} {
		m, _ := filepath.Glob(g + pat)
		for _, f := range m {
			b, err := os.ReadFile(f)
			if sys.IsFile(f) && (err != nil || generate.Made(b) || brk.Is("removes-any")) {
				files = append(files, f)
			}
		}
	}
	return files
}

// upToDate reports whether the generated files there are exactly the ones wanted, byte for byte.
func upToDate(g string, have []string, want map[string]string) bool {
	if len(have) != len(want) {
		return false
	}
	for _, f := range have {
		w, ok := want[filepath.Base(f)]
		b, err := os.ReadFile(f)
		if !ok || err != nil || string(b) != w {
			return false
		}
	}
	return true
}

// linked reports whether bin/gh is a link to self.
func linked(g, self string) bool {
	t, err := os.Readlink(g + "/bin/gh")
	return err == nil && t == self
}

// Self is the path of this program as it was started, links not resolved, so that bin/gh keeps working
// when a package manager replaces the file behind that path.
func Self() string {
	if brk.Is("self-resolved") { // the file behind the links, as it is today
		p, _ := os.Executable()
		p, _ = filepath.EvalSymlinks(p)
		return p
	}
	arg := os.Args[0]
	if !strings.Contains(arg, "/") {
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
