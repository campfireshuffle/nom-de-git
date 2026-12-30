package gh

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// The program under test here is the test binary itself: a link to it plays the wrapper.
func TestFind(t *testing.T) {
	self, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	root := t.TempDir()
	t.Setenv("HOME", root)
	dir := func(name string) string {
		d := filepath.Join(root, name)
		if err := os.Mkdir(d, 0o755); err != nil {
			t.Fatal(err)
		}
		return d
	}
	must := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	empty, wrapper, again, plain, real, other := dir("empty"), dir("wrapper"), dir("again"), dir("plain"), dir("real"), dir("other")
	must(os.Symlink(self, wrapper+"/gh"))
	must(os.Symlink(wrapper+"/gh", again+"/gh"))
	must(os.WriteFile(plain+"/gh", nil, 0o644))
	must(os.WriteFile(real+"/gh", nil, 0o755))
	must(os.WriteFile(other+"/gh", nil, 0o755))

	for _, c := range []struct {
		name string
		path []string
		want string
	}{
		{"the wrapper is skipped", []string{wrapper, real}, real + "/gh"},
		{"also through a second link", []string{again, wrapper, real}, real + "/gh"},
		{"the first real one wins", []string{real, wrapper, other}, real + "/gh"},
		{"folders without a gh, and files that cannot run", []string{empty, plain, root + "/missing", real}, real + "/gh"},
		{"a colon at the end", []string{wrapper, real, ""}, real + "/gh"},
	} {
		t.Setenv("PATH", strings.Join(c.path, ":"))
		if got := Find(); got != c.want {
			t.Errorf("%s: got %q, want %q", c.name, got, c.want)
		}
	}
}

// gh is killed at the limit, but its child still holds the pipe. Owner must not wait for the child.
func TestOwnerTimeLimit(t *testing.T) {
	gh := t.TempDir() + "/gh"
	if err := os.WriteFile(gh, []byte("#!/bin/sh\necho bob\nsleep 20 &\nwait\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	start := time.Now()
	if got, took := Owner(gh, 100*time.Millisecond), time.Since(start); got != "" || took > 5*time.Second {
		t.Errorf("got %q after %s", got, took)
	}
}

// A package manager links ndg and gh in one folder. A program with a bare PATH finds gh there.
func TestFindBareBesideNdg(t *testing.T) {
	root := t.TempDir()
	t.Setenv("HOME", root+"/home")
	for _, d := range []string{"home/.config/nom-de-git", "brew/bin", "brew/Cellar/ndg/bin"} {
		if err := os.MkdirAll(root+"/"+d, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	for _, err := range []error{
		os.WriteFile(root+"/brew/Cellar/ndg/bin/ndg", nil, 0o755),
		os.Symlink("../Cellar/ndg/bin/ndg", root+"/brew/bin/ndg"),
		os.Symlink(root+"/brew/bin/ndg", root+"/home/.config/nom-de-git/ndg"),
		os.WriteFile(root+"/brew/bin/gh", nil, 0o755),
	} {
		if err != nil {
			t.Fatal(err)
		}
	}
	if got := find(root + "/nothing"); got != root+"/brew/bin/gh" {
		t.Errorf("got %q", got)
	}
}
