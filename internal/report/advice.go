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
	"github.com/campfireshuffle/nom-de-git/internal/gh"
	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

const docs = "https://github.com/campfireshuffle/nom-de-git"

const includeLine = "\n\n  [include]\n    path = ~/.config/nom-de-git/gitconfig"

// problem is why a row differs. ndg names only what it can see: its own files, git's settings, your environment
// and where gh is.
type problem int

const (
	notApplied      problem = iota // the generated files are not what the config gives now
	otherGitconfig                 // GIT_CONFIG_GLOBAL hides ~/.gitconfig
	noInclude                      // git never reads ndg's files
	includeNotLast                 // another tool's credential helper comes after ndg's
	noGh                           // gh is not installed
	ghOutOfReach                   // your shell finds gh, other programs do not
	ghNotWrapped                   // the shell runs gh past ndg
	ghToken                        // GH_TOKEN or GITHUB_TOKEN is set
	ghHost                         // GH_HOST is set
	sshCommandIsSet                // GIT_SSH_COMMAND is set
	noPublicKey                    // the key is there, its .pub is not
	noKey                          // the key file is missing
	setInRepo                      // the repo has its own value
	unknown                        // something else
)

// fixes is what to do about each problem. The arguments come from the finding.
var fixes = map[problem]string{
	notApplied:      "Your config, or ndg itself, changed. Run:\n\n  ndg apply",
	otherGitconfig:  "GIT_CONFIG_GLOBAL is set, so git reads %s, not ~/.gitconfig.\nUnset it, or add this at the very end of that file:" + includeLine,
	noInclude:       "Add this at the very end of ~/.gitconfig:" + includeLine,
	includeNotLast:  "Another tool's settings, often gh's, come after nom-de-git's, so https:// remotes use its account.\nMove the nom-de-git [include] lines to the very end of ~/.gitconfig.",
	noGh:            "gh isn't installed. That's fine if you only use git@github.com: remotes.",
	ghOutOfReach:    "Homebrew, desktop apps and scheduled jobs can't find gh, so https:// remotes fail there. Link it where they look:\n\n  sudo ln -s %s /usr/local/bin/gh",
	ghNotWrapped:    "Add this at the end of %s, then open a new terminal:\n\n  %s",
	ghToken:         "GH_TOKEN or GITHUB_TOKEN is set, and gh uses it instead. Unset it.",
	ghHost:          "GH_HOST is set, so gh uses its own login for that host. Unset it for github.com.",
	sshCommandIsSet: "GIT_SSH_COMMAND is set, and git uses it instead. Unset it.",
	noPublicKey:     "The public half of the key is missing. Make it with:\n\n  ssh-keygen -y -f %[1]s > %[1]s.pub",
	noKey:           "The key is missing. Make one, then add it to GitHub:\n\n  ssh-keygen -t ed25519 -f %s",
	setInRepo:       "This repo sets its own %[1]s. To use the account's, run:\n\n  git config --unset %[1]s",
	unknown:         "Something else sets %s. See " + docs + "/blob/main/docs/troubleshooting.md",
}

// finding is a problem and what its fix names.
type finding struct {
	problem problem
	names   []any
}

func (f finding) String() string { return fmt.Sprintf(fixes[f.problem], f.names...) }

// gitSetting is the git setting behind a row.
var gitSetting = map[string]string{"name": "user.name", "email": "user.email", "signing": "commit.gpgsign", "ssh": "core.sshCommand"}

// advice is how to make the rows that differ match, one entry per problem. A person sees it on a terminal;
// piped output never has it.
func advice(s *config.Setup, label string, rows []row, git gitCmd) []string {
	if mutant.Is("no-advice") {
		return nil
	}
	var out []string
	seen := map[string]bool{}
	for _, f := range findings(s, label, rows, git) {
		if text := f.String(); !seen[text] { // two rows can have one cause
			seen[text] = true
			out = append(out, text)
		}
	}
	return out
}

func findings(s *config.Setup, label string, rows []row, git gitCmd) []finding {
	if !apply.UpToDate(s) { // the other rows may differ because of it
		return []finding{{problem: notApplied}}
	}
	var out []finding
	hidden := len(rows) > 2 && !included(s.Dir, git) // in a repo, and git reads none of ndg's files
	if hidden {
		out = append(out, whyHidden())
	}
	for _, r := range rows[1:] {
		if r.expected == r.actual || hidden && r.key != "gh" {
			continue
		}
		out = append(out, find(r, s.KeyFile(label), git))
	}
	return out
}

func whyHidden() finding {
	if file := os.Getenv("GIT_CONFIG_GLOBAL"); file != "" && !mutant.Is("ignores-GIT_CONFIG_GLOBAL") {
		return finding{otherGitconfig, []any{file}}
	}
	return finding{problem: noInclude}
}

// find names the problem behind one row.
func find(r row, key string, git gitCmd) finding {
	real := gh.Find()
	switch {
	case r.key == "https" && strings.HasPrefix(r.actual, "ndg for "):
		return finding{unknown, []any{r.key}}
	case r.key == "https" && r.actual != "no gh":
		return finding{problem: includeNotLast}
	case r.key == "gh" && r.actual == "token":
		return finding{problem: ghToken}
	case r.key == "gh" && r.actual == "GH_HOST":
		return finding{problem: ghHost}
	case gitSetting[r.key] == "" && real == "":
		return finding{problem: noGh}
	case r.key == "https":
		return finding{ghOutOfReach, []any{real}}
	case r.key == "gh":
		file, line := startupLine()
		return finding{ghNotWrapped, []any{file, line}}
	case r.key == "ssh" && os.Getenv("GIT_SSH_COMMAND") != "":
		return finding{problem: sshCommandIsSet}
	case r.key == "signing" && r.actual == "none" && sys.IsFile(key):
		return finding{noPublicKey, []any{key}}
	case r.key == "signing" && r.actual == "none":
		return finding{noKey, []any{key}}
	case scope(gitSetting[r.key], git) == "local":
		return finding{setInRepo, []any{gitSetting[r.key]}}
	}
	return finding{unknown, []any{r.key}}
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

// scope is where git has the setting from: local, global, and so on.
func scope(setting string, git gitCmd) string {
	scope, _, _ := strings.Cut(git.ask("config", "--show-scope", "--get", setting), "\t")
	return scope
}

// startupLine is the line that puts ndg's gh first, and the file it goes in. On a Mac a terminal starts a login
// shell, and so do many tools for a single command, which then never reads ~/.zshrc or ~/.bashrc.
func startupLine() (file, line string) {
	line = `export PATH="$HOME/.config/nom-de-git/bin:$PATH"`
	mac := runtime.GOOS == "darwin"
	switch shell := filepath.Base(os.Getenv("SHELL")); {
	case shell == "fish":
		return "~/.config/fish/config.fish", "fish_add_path --path --move ~/.config/nom-de-git/bin"
	case shell == "zsh" && mac:
		return "~/.zprofile", line
	case shell == "zsh":
		return "~/.zshrc", line
	case shell == "bash" && mac:
		return "~/.bash_profile", line
	case shell == "bash":
		return "~/.bashrc", line
	}
	return "your shell's startup file", line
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
