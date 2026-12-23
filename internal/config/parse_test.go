package config

import "testing"

const head = `default = "personal"

[personal]
github = "alice"
name = "A"
email = "a@x"

[work]
github = "bob"
name = "B"
email = "b@x"
`

// The refusals of verification/spikes/s19, without the ones that need folders on disk.
func TestRefusals(t *testing.T) {
	for _, c := range []struct{ conf, want string }{
		{head + `color = "red"`, `config.toml line 12: unknown key color in [work]`},
		{head + `email = "c@x"`, `config.toml line 12: email is set twice in [work]`},
		{head + `key = 5`, `config.toml line 12: key must be a quoted string`},
		{head + `folders = "~/work"`, `config.toml line 12: folders must be a list, like ["~/work"]`},
		{head + `folders = ["~/a" "~/b"]`, `config.toml line 12: cannot read the value of folders`},
		{head + `this is not a setting`, `config.toml line 12: cannot read this line`},
		{head + `folders = ["work"]`, `config.toml line 12: folders entry work in [work] must start with ~/ or /`},
		{head + `folders = ["~"]`, `config.toml line 12: folders entry ~ in [work] must start with ~/ or /`},
		{head + "ssh_command = \"corp-ssh\"\nkey = \"~/.ssh/k\"", `config.toml line 8: [work] sets both ssh_command and key: use one`},
		{head + `[Work]`, `config.toml line 12: [Work] is not a label: use lower-case letters, digits, - or _`},
		{head + `[work]`, `config.toml line 12: two blocks are called [work]`},
		{head + `folders = ["~/a\\b"]`, `config.toml line 12: folders entry ~/a\b in [work] has a backslash`},
		{head + "folders = [\"~/a\tb\"]", `config.toml line 12: a folders entry in [work] has a control character`},
		{head + "folders = [\"~/work\", \"/srv/a\033[0mb\"]", `config.toml line 12: a folders entry in [work] has a control character`},
		{head + "[side]\nname = \"S\"\nemail = \"s@x\"", `config.toml line 12: [side] has no github`},
		{"color = \"x\"\n" + head, `config.toml line 1: unknown key color`},
		{"default = \"work\"\n" + head, `config.toml line 2: default is set twice`},
		{head[len("default = \"personal\"\n"):], `config.toml line 1: default is missing`},
		{`default = "nope"` + head[len(`default = "personal"`):], `config.toml line 1: default names no block: nope`},
		{"default = \"personal\"\n", `config.toml line 1: there is no account block`},
		{head + "folders = [\n  \"~/a\",\n  \"~/b\" \"~/c\",\n]", `config.toml line 12: cannot read the value of folders`},
	} {
		_, err := Parse([]byte(c.conf))
		if err == nil || err.Error() != c.want {
			t.Errorf("%q:\n got %v\nwant %s", c.conf, err, c.want)
		}
	}
	for _, bad := range []string{"bob; touch /root/pwned", "-bob", "bob-", "bo--b", "bob smith", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"} {
		conf := head[:len(head)-len("github = \"bob\"\nname = \"B\"\nemail = \"b@x\"\n")] + "github = \"" + bad + "\"\nname = \"B\"\nemail = \"b@x\"\n"
		want := "config.toml line 9: github in [work] is not a GitHub login: " + bad
		if _, err := Parse([]byte(conf)); err == nil || err.Error() != want {
			t.Errorf("%q: got %v, want %s", bad, err, want)
		}
	}
}

func TestAccepted(t *testing.T) {
	c, err := Parse([]byte(`# my accounts
default = "personal"   # used everywhere else

[personal]
  github = "alice"
  name   = "A # not a comment"
  email  = 'a@x'

[work]   # the day job
github = "bob"
name = "B"
email = "b@x"
folders = [
  "~/work",   # one folder
  '~/My "Code"',
]
`))
	if err != nil {
		t.Fatal(err)
	}
	if c.Default != "personal" || c.Account("personal").Name != "A # not a comment" || c.Account("personal").Email != "a@x" ||
		len(c.Folders) != 2 || c.Folders[1].Entry != `~/My "Code"` || c.Folders[1].Line != 13 {
		t.Errorf("%+v", c)
	}
}
