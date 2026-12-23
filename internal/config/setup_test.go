package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// load writes head plus rest as the config of a new home, with ~/real and ~/link, a link to it, and loads it.
func load(t *testing.T, rest string) (home string, s *Setup, err error) {
	t.Helper()
	home, err = filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", home)
	for _, err := range []error{
		os.MkdirAll(home+"/.config/nom-de-git", 0o755),
		os.Mkdir(home+"/real", 0o755),
		os.Symlink("real", home+"/link"),
		os.WriteFile(home+"/.config/nom-de-git/config.toml", []byte(head+rest), 0o644),
	} {
		if err != nil {
			t.Fatal(err)
		}
	}
	s, err = Load(home)
	return home, s, err
}

func TestLoad(t *testing.T) {
	home, s, err := load(t, `folders = ["~/real/deep/er", "~/link/", "~/real", "~/new"]`)
	if err != nil {
		t.Fatal(err)
	}
	paths := func(listed []Listed) string {
		var p []string
		for _, l := range listed {
			p = append(p, strings.Replace(l.Path, home, "~", 1))
		}
		return strings.Join(p, " ")
	}
	// ~/real/deep is missing, so ~/real/deep/er cannot be resolved and stays as typed
	if got, want := paths(s.Listed), "~/real/deep/er ~/real ~/real ~/new"; got != want {
		t.Errorf("Listed: got %s, want %s", got, want)
	}
	if got, want := paths(s.Rules), "~/new ~/real ~/real/deep/er"; got != want {
		t.Errorf("Rules: got %s, want %s", got, want)
	}
}

func TestLoadRefusesOneFolderUnderTwoAccounts(t *testing.T) {
	home, _, err := load(t, "folders = [\"~/real\"]\n[side]\ngithub = \"carol\"\nname = \"C\"\nemail = \"c@x\"\nfolders = [\"~/link\"]\n")
	want := "config.toml line 17: folder " + home + "/real is listed by [work] and [side]"
	if err == nil || err.Error() != want {
		t.Errorf("got %v, want %s", err, want)
	}
}
