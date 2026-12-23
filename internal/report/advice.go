package report

import (
	"cmp"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/apply"
	"github.com/campfireshuffle/nom-de-git/internal/config"
	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

const docs = "https://github.com/campfireshuffle/nom-de-git"

// advice says how to make the rows that differ match, one entry per thing to do. A person sees it on a
// terminal; piped output never has it. It names only what ndg can see: its own files, git's settings and the
// environment.
func advice(s *config.Setup, label string, rows []row, git gitCmd) []string {
	if mutant.Is("no-advice") {
		return nil
	}
	if !apply.UpToDate(s) { // the other rows may differ because of it
		return []string{"Your config changed. Run:\n\n  ndg apply"}
	}
	var out []string
	add := func(format string, a ...any) { out = append(out, fmt.Sprintf(format, a...)) }
	bad := map[string]string{}
	for _, r := range rows[1:] {
		if r.expected != r.actual {
			bad[r.key] = r.actual
		}
	}
	_, hasGitRows := bad["https"]
	if hasGitRows && !included(s.Dir, git) {
		add("Add this at the very end of ~/.gitconfig:\n\n  [include]\n    path = ~/.config/nom-de-git/gitconfig")
		for _, k := range []string{"name", "email", "signing", "ssh", "https"} {
			delete(bad, k)
		}
	}
	for _, r := range rows[1:] {
		actual, differs := bad[r.key]
		if !differs {
			continue
		}
		setting := map[string]string{"name": "user.name", "email": "user.email", "signing": "commit.gpgsign", "ssh": "core.sshCommand"}[r.key]
		switch {
		case r.key == "https":
			add("Another tool's settings, often gh's, come after nom-de-git's, so https:// remotes use its account.\nMove the nom-de-git [include] lines to the very end of ~/.gitconfig.")
		case r.key == "ssh" && os.Getenv("GIT_SSH_COMMAND") != "":
			add("GIT_SSH_COMMAND is set, and git uses it instead. Unset it.")
		case r.key == "signing" && actual == "none":
			add("%s", missingKey(s.KeyFile(label)))
		case r.key == "gh":
			add("%s", ghAdvice(actual))
		case setting != "" && setInRepo(setting, git):
			add("This repo sets its own %s. To use the account's, run:\n\n  git config --unset %s", setting, setting)
		default:
			add("Something else sets %s. See %s/blob/main/docs/troubleshooting.md", r.key, docs)
		}
	}
	return out
}

// included reports whether git reads anything from ndg's folder here.
func included(dir string, git gitCmd) bool {
	for _, field := range strings.Split(git.ask("config", "-z", "--show-origin", "--list"), "\x00") {
		if file, ok := strings.CutPrefix(field, "file:"); ok && sys.RealPath(filepath.Dir(file)) == sys.RealPath(dir) {
			return true
		}
	}
	return false
}

func setInRepo(setting string, git gitCmd) bool {
	scope, _, _ := strings.Cut(git.ask("config", "--show-scope", "--get", setting), "\t")
	return scope == "local"
}

func missingKey(key string) string {
	if sys.IsFile(key) {
		return fmt.Sprintf("The public half of the key is missing. Make it with:\n\n  ssh-keygen -y -f %s > %s.pub", key, key)
	}
	return fmt.Sprintf("The key is missing. Make one, then add it to GitHub:\n\n  ssh-keygen -t ed25519 -f %s", key)
}

// ghAdvice is for a gh row that differs.
func ghAdvice(actual string) string {
	switch {
	case actual == "token":
		return "GH_TOKEN or GITHUB_TOKEN is set, and gh uses it instead. Unset it."
	case actual == "GH_HOST":
		return "GH_HOST is set, so gh uses its own login for that host. Unset it for github.com."
	case onPath("gh") == "":
		return "gh isn't installed. That's fine if you only use git@github.com: remotes."
	}
	file, line := "your shell's startup file", `export PATH="$HOME/.config/nom-de-git/bin:$PATH"`
	switch shell := filepath.Base(os.Getenv("SHELL")); {
	case shell == "fish":
		file, line = "~/.config/fish/config.fish", "fish_add_path --path --move ~/.config/nom-de-git/bin"
	case shell == "zsh":
		file = "~/.zshrc"
	case shell == "bash" && runtime.GOOS == "darwin":
		file = "~/.bash_profile"
	case shell == "bash":
		file = "~/.bashrc"
	}
	return fmt.Sprintf("Add this at the end of %s, then open a new terminal:\n\n  %s", file, line)
}

// summary is the one line a person sees when every row matches.
func summary(label string, rows []row) string {
	actual := map[string]string{}
	for _, r := range rows[1:] {
		actual[r.key] = r.actual
	}
	who := cmp.Or(actual["gh"], "none")
	if actual["email"] != "" {
		who += ", " + actual["email"]
	}
	return fmt.Sprintf("%s: %s  %s✓%s", label, who, green, reset)
}
