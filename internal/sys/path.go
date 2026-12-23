package sys

import (
	"os"
	"path/filepath"
	"strings"
	"syscall"

	"github.com/campfireshuffle/nom-de-git/internal/mutant"
)

// maxLinks is how many links RealPath follows before it takes them for a loop.
const maxLinks = 40

// RealPath is path, absolute, with every link resolved, as `readlink -f` prints it. Unlike
// filepath.EvalSymlinks it allows the last part to be missing: a folder can be listed before it is made. It
// returns "" when the path cannot be resolved.
func RealPath(path string) string {
	if path == "" {
		return ""
	}
	if !filepath.IsAbs(path) {
		wd, err := os.Getwd()
		if err != nil {
			return ""
		}
		path = wd + "/" + path
	}
	todo := strings.Split(path, "/") // the parts still to walk
	done := ""                       // the real path so far, "" for /
	links := 0
	for len(todo) > 0 {
		part := todo[0]
		todo = todo[1:]
		switch part {
		case "", ".":
			continue
		case "..":
			done = done[:max(0, strings.LastIndex(done, "/"))]
			continue
		}
		next := done + "/" + part
		fi, err := os.Lstat(next)
		if err != nil {
			if os.IsNotExist(err) && !more(todo) {
				done = next
				continue
			}
			return ""
		}
		if fi.Mode()&os.ModeSymlink != 0 {
			links++
			if links > maxLinks {
				return ""
			}
			target, err := os.Readlink(next)
			if err != nil {
				return ""
			}
			if strings.HasPrefix(target, "/") {
				done = ""
			}
			todo = append(strings.Split(target, "/"), todo...)
			continue
		}
		if !fi.IsDir() && more(todo) {
			return ""
		}
		done = next
	}
	if done == "" {
		return "/"
	}
	return done
}

// more reports whether parts still name something: not only empty parts and dots.
func more(parts []string) bool {
	for _, p := range parts {
		if p != "" && p != "." {
			return true
		}
	}
	return false
}

// WorkingDir is the folder you are in, with no link in its path, as the kernel has it. It does not trust $PWD,
// as os.Getwd does: on macOS, `cd ~/WORK` keeps the case typed there, while the folder on disk is `work`.
func WorkingDir() string {
	wd, err := syscall.Getwd()
	if mutant.Is("trusts-PWD") {
		wd, err = os.Getwd()
	}
	if err != nil {
		return ""
	}
	if real, err := filepath.EvalSymlinks(wd); err == nil {
		return real
	}
	return wd
}
