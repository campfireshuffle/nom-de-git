package place

import (
	"testing"

	"github.com/campfireshuffle/nom-de-git/internal/config"
)

func TestSearch(t *testing.T) {
	setup := &config.Setup{
		Config: &config.Config{
			Default:  "personal",
			Accounts: []config.Account{{Label: "personal", GitHub: "alice"}, {Label: "work", GitHub: "bob"}, {Label: "side", GitHub: "carol"}},
		},
		Listed: []config.Listed{{Path: "/home/you/work", Label: "work"}, {Path: "/home/you/work/side", Label: "side"}},
	}
	list := List(setup)
	want := "default\tpersonal\talice\n/home/you/work\twork\tbob\n/home/you/work/side\tside\tcarol\n"
	if list != want {
		t.Fatalf("List:\n got %q\nwant %q", list, want)
	}

	personal := Hit{"personal", "alice", Default}
	work := Hit{"work", "bob", "/home/you/work"}
	side := Hit{"side", "carol", "/home/you/work/side"}
	for _, c := range []struct {
		name, list, start string
		want              Hit
	}{
		{"a listed folder", list, "/home/you/work", work},
		{"deep inside it", list, "/home/you/work/a/b/.git", work},
		{"the nearest listed folder wins", list, "/home/you/work/side/a", side},
		{"above every listed folder", list, "/home/you", personal},
		{"a name that starts with a listed one", list, "/home/you/workx", personal},
		{"the top", list, "/", personal},
		{"a start that could not be found", list, "", personal},
		{"/ itself is listed", "default\tpersonal\talice\n/\twork\tbob\n", "/srv", Hit{"work", "bob", "/"}},
		{"an empty list", "", "/home/you", Hit{}},
	} {
		if got := Search(c.list, c.start); got != c.want {
			t.Errorf("%s: got %+v, want %+v", c.name, got, c.want)
		}
	}
}
