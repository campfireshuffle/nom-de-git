package wrapper

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// The program under test here is the test binary itself: a link to it plays the wrapper.
func TestFindReal(t *testing.T) {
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
		{"only the wrapper", []string{wrapper, again}, ""},
		{"an empty PATH", nil, ""},
	} {
		t.Setenv("PATH", strings.Join(c.path, ":"))
		if got := findReal(); got != c.want {
			t.Errorf("%s: got %q, want %q", c.name, got, c.want)
		}
	}
}
