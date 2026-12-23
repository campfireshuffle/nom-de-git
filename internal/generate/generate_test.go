package generate

import (
	"testing"

	"github.com/campfireshuffle/nom-de-git/internal/config"
)

const header = "# Made by ndg apply from config.toml. Do not edit.\n"

func TestFiles(t *testing.T) {
	setup := &config.Setup{
		Config: &config.Config{
			Default: "work",
			Accounts: []config.Account{
				{Label: "work", GitHub: "bob", Name: `Bob "B" \ Example`, Email: "bob@acme.example", Key: "~/keys/work"},
				{Label: "corp", GitHub: "carol", Name: "Carol", Email: "carol@corp.example", SSHCommand: "corp-ssh -x"},
			},
		},
		Home: "/home/you",
		Dir:  "/home/you/.config/nom-de-git",
		Rules: []config.Listed{
			{Path: "/", Label: "work"},
			{Path: `/srv/a[1]*?"b`, Label: "corp"},
		},
	}
	want := []File{
		{"places", "default\twork\tbob\n"},
		{"corp.gitconfig", header + `[user]
  name = "Carol"
  email = "carol@corp.example"
  signingkey = "/home/you/.ssh/nom-de-git-corp.pub"
[gpg]
  format = ssh
[commit]
  gpgsign = true
[core]
  sshCommand = "corp-ssh -x"
[credential "https://github.com"]
  helper =
  helper = "!f() { test \"$1\" = get || exit 0; t=$(gh auth token --hostname github.com --user carol 2>/dev/null) && test -n \"$t\" && { echo username=carol; echo password=$t; } || echo 'ndg: gh has no token for carol; see gh auth status' >&2; }; f"
`},
		{"work.gitconfig", header + `[user]
  name = "Bob \"B\" \\ Example"
  email = "bob@acme.example"
  signingkey = "/home/you/keys/work.pub"
[gpg]
  format = ssh
[commit]
  gpgsign = true
[core]
  sshCommand = "ssh -F /home/you/.config/nom-de-git/work.ssh_config"
[credential "https://github.com"]
  helper =
  helper = "!f() { test \"$1\" = get || exit 0; t=$(gh auth token --hostname github.com --user bob 2>/dev/null) && test -n \"$t\" && { echo username=bob; echo password=$t; } || echo 'ndg: gh has no token for bob; see gh auth status' >&2; }; f"
`},
		{"work.ssh_config", header + `Host github.com ssh.github.com
  IdentityFile "/home/you/keys/work"
  IdentitiesOnly yes
  ControlPath none
Match all
Include ~/.ssh/config
Include /etc/ssh/ssh_config
`},
		{"gitconfig", header + `[include]
  path = work.gitconfig
[includeIf "gitdir:/"]
  path = work.gitconfig
[includeIf "gitdir:/srv/a\\[1\\]\\*\\?\"b/"]
  path = corp.gitconfig
`},
	}
	got := Files(setup)
	if len(got) != len(want) {
		t.Fatalf("got %d files, want %d", len(got), len(want))
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("file %d:\n got %s\n%s\nwant %s\n%s", i, got[i].Name, got[i].Text, want[i].Name, want[i].Text)
		}
	}
}

func TestIsMade(t *testing.T) {
	for text, want := range map[string]bool{
		header:                       true,
		header + "[user]\n":          true,
		"":                           false,
		"[user]\n" + header:          false,
		header[:len(header)-1] + "x": false,
	} {
		if IsMade(text) != want {
			t.Errorf("IsMade(%q) is not %v", text, want)
		}
	}
}
