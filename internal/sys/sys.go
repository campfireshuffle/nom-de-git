// Package sys asks the system about files, paths, the environment and the terminal, where the standard library
// has no exact answer.
package sys

import (
	"os"
	"strings"
	"syscall"
)

// IsFile reports whether path, links followed, is a regular file.
func IsFile(path string) bool {
	fi, err := os.Stat(path)
	return err == nil && fi.Mode().IsRegular()
}

// CanRead reports whether this user may read path.
func CanRead(path string) bool { return syscall.Access(path, 4) == nil } // R_OK

// CanRun reports whether this user may execute path. It is true of most folders too.
func CanRun(path string) bool { return syscall.Access(path, 1) == nil } // X_OK

// WithoutEnv is env, in the form of os.Environ, without the variable name.
func WithoutEnv(env []string, name string) []string {
	var out []string
	for _, e := range env {
		if !strings.HasPrefix(e, name+"=") {
			out = append(out, e)
		}
	}
	return out
}
