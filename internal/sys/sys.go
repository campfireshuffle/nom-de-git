// Package sys answers the questions the shell's test(1) and readlink -f answer, the same way.
package sys

import (
	"os"
	"path/filepath"
	"strings"
	"syscall"

	"github.com/campfireshuffle/nom-de-git/internal/brk"
)

// IsFile is `test -f`: it exists and, links followed, is a regular file.
func IsFile(path string) bool {
	fi, err := os.Stat(path)
	return err == nil && fi.Mode().IsRegular()
}

// CanRead is `test -r`.
func CanRead(path string) bool { return syscall.Access(path, 4) == nil }

// CanRun is `test -x`.
func CanRun(path string) bool { return syscall.Access(path, 1) == nil }

// ReadlinkF is `readlink -f`: the path with every link resolved. All but the last part must exist.
// It returns "" when the path cannot be resolved.
func ReadlinkF(path string) string {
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
	todo := strings.Split(path, "/")
	done := ""
	links := 0
	for len(todo) > 0 {
		part := todo[0]
		todo = todo[1:]
		switch part {
		case "", ".":
			continue
		case "..":
			done = filepath.Dir("/" + strings.TrimPrefix(done, "/"))
			if done == "/" {
				done = ""
			}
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
			if links > 40 {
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

// Physical is `pwd -P`: the folder you are in, with no link in its path, as the kernel has it. Not $PWD:
// on macOS, `cd ~/WORK` keeps the case typed there, while the folder on disk is `work`.
func Physical() string {
	wd, err := syscall.Getwd()
	if brk.Is("trusts-PWD") {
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
