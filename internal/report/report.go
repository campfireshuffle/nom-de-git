// Package report is `ndg`: what is really in effect here. On a terminal that is one line when everything
// matches, and otherwise the table and what to do about it; piped, always the table alone. Line 1: account,
// the label, the folder the path search stopped at (or default). Then one line per channel: key, expected
// (what the picked account's block gives), actual (what will really be used here, however it came about).
// It writes nothing, asks no network, runs no gh and no credential helper.
package report

import (
	"cmp"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/config"
	"github.com/campfireshuffle/nom-de-git/internal/generate"
	"github.com/campfireshuffle/nom-de-git/internal/gh"
	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/place"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

// Run prints the report for home and returns the exit code: 0 when every actual equals its expected, 1
// when one differs, 2 when the config is refused or a file cannot be read.
func Run(home string, stdout, stderr io.Writer, terminal bool) int {
	s, err := config.Load(home)
	if err != nil {
		fmt.Fprintf(stderr, "ndg: %s\n", err)
		if terminal && !sys.IsFile(home+"/.config/nom-de-git/config.toml") {
			fmt.Fprintf(stdout, "Write it first: %s#quick-start\n", docs)
		}
		return 2
	}
	places := s.Dir + "/places"
	if sys.IsFile(places) && !sys.CanRead(places) {
		fmt.Fprintf(stderr, "ndg: cannot read %s\n", places)
		return 2
	}
	git := gitHere()
	gitDir, inRepo := place.GitDir(git.env)
	start := place.Start(gitDir, inRepo)

	// The expected account comes from the config as it is now, not from the list the last apply made.
	from := start
	if mutant.Is("walk-default") {
		from = "/"
	}
	hit := place.Search(place.List(s), from)

	rows := []row{{"account", hit.Label, hit.Folder}}
	if inRepo {
		rows = append(rows, gitRows(s, hit.Label, git)...)
	}
	rows = append(rows, row{"gh", hit.Login, ghActual(s.Dir, start, git)})
	sideEffects(s.Dir, git)

	code := 0
	for _, r := range rows[1:] {
		if r.expected != r.actual {
			code = 1
		}
	}
	_, noColour := os.LookupEnv("NO_COLOR")
	switch forPerson := terminal && !noColour || mutant.Is("pipes-advice"); {
	case !forPerson:
		writeRows(stdout, rows, false)
	case code == 0 && !mutant.Is("always-table") || mutant.Is("always-ok"):
		fmt.Fprintln(stdout, summary(hit.Label, rows))
	default:
		writeRows(stdout, rows, true)
		for _, a := range advice(s, hit.Label, rows, git) {
			fmt.Fprintf(stdout, "\n%s\n", a)
		}
	}
	return code
}

// gitRows are the channels git answers for: name, email, signing, ssh and https.
func gitRows(s *config.Setup, label string, git gitCmd) []row {
	a := s.Account(label)
	name, email := commitIdentity(git)
	expectedName := a.Name
	if mutant.Is("name-is-label") {
		expectedName = label
	}
	return []row{
		{"name", expectedName, cmp.Or(name, "none")},
		{"email", a.Email, cmp.Or(email, "none")},
		{"signing", s.KeyFile(label) + ".pub", signingKey(git)},
		{"ssh", s.GitSSHCommand(label), cmp.Or(sshCommand(git), "ssh")},
		{"https", "ndg", httpsHelper(s, a.GitHub, git)},
	}
}

// commitIdentity is the name and email git would put on a commit now; author and committer both, when they
// differ.
func commitIdentity(git gitCmd) (name, email string) {
	author, committer := withoutTime(git.ask("var", "GIT_AUTHOR_IDENT")), withoutTime(git.ask("var", "GIT_COMMITTER_IDENT"))
	if mutant.Is("ident-from-config") {
		author = git.ask("config", "user.name") + " <" + git.ask("config", "user.email") + ">"
		committer = author
	}
	name, email = splitIdent(author)
	committerName, committerEmail := splitIdent(committer)
	if name != committerName {
		name += " / " + committerName
	}
	if email != committerEmail {
		email += " / " + committerEmail
	}
	return name, email
}

var identTime = regexp.MustCompile(` [0-9]* [-+][0-9]*$`)

// withoutTime drops the time from `git var` output: "Name <email> 1700000000 +0000".
func withoutTime(ident string) string { return identTime.ReplaceAllString(ident, "") }

// splitIdent splits "Name <email>".
func splitIdent(ident string) (name, email string) {
	name, email = ident, ident
	if i := strings.LastIndex(ident, " <"); i >= 0 {
		name = ident[:i]
	}
	if i := strings.LastIndex(ident, "<"); i >= 0 {
		email = ident[i+1:]
	}
	return name, strings.TrimSuffix(email, ">")
}

// signingKey is the key file git would sign with, `off` when it would not sign with an ssh key, or `none` when
// the file is missing.
func signingKey(git gitCmd) string {
	signs := git.ask("config", "--type=bool", "commit.gpgsign") == "true" && git.ask("config", "gpg.format") == "ssh"
	if !signs && !mutant.Is("signing-always") {
		return "off"
	}
	if key := git.ask("config", "--type=path", "user.signingkey"); sys.IsFile(key) {
		return key
	}
	return "none"
}

// sshCommand is the command git would run for SSH, "" for its own default. GIT_SSH_COMMAND beats
// core.sshCommand. GIT_SSH does not, so it is not looked at.
func sshCommand(git gitCmd) string {
	if c := os.Getenv("GIT_SSH_COMMAND"); c != "" && !mutant.Is("ignores-GIT_SSH_COMMAND") {
		return c
	}
	return git.ask("config", "core.sshCommand")
}

// httpsHelper says whose credential helper git asks first for github.com: `ndg`, `other`, or `none`; or `no gh`
// when it is ndg's but a program with a bare PATH, such as Homebrew, could not reach gh through it; or `outdated`
// when it is not the one ndg makes now, as after an upgrade without `ndg apply`; or `ndg for LOGIN`, another account. git reads
// the helpers in order and an empty one clears those before it. Who the helper then names is not predicted.
func httpsHelper(s *config.Setup, login string, git gitCmd) string {
	if mutant.Is("assumes-https") {
		return "ndg"
	}
	first, helper := "", ""
	fields := strings.Split(git.ask("config", "-z", "--show-origin", "--get-regexp", `^credential\.(https://github\.com/?\.)?helper$`), "\x00")
	for i := 0; i+1 < len(fields); i += 2 { // origin, then key and value
		_, value, _ := strings.Cut(fields[i+1], "\n")
		switch {
		case value == "":
			first = ""
		case first == "":
			first, helper = fields[i], value
		}
	}
	switch file := strings.TrimPrefix(first, "file:"); {
	case first == "":
		return "none"
	case sys.RealPath(filepath.Dir(file)) != sys.RealPath(s.Dir):
		return "other"
	case helper != generate.CredentialHelper(s, login) && !mutant.Is("assumes-current"):
		if other, ok := strings.CutPrefix(helper, generate.CredentialHelper(s, "")); ok {
			return "ndg for " + other // git picked another account here than ndg does
		}
		return "outdated"
	case gh.FindBare() == "" && !mutant.Is("assumes-gh"):
		return "no gh"
	}
	return "ndg"
}

// ghActual is the login of the account ndg hands gh here, found as the wrapper finds it: the same search, over
// the same generated list. It is `token` or `GH_HOST` when the wrapper steps aside for one of those, and `none`
// when ndg hands gh nothing: gh is not the wrapper, or nothing was ever applied.
func ghActual(dir, start string, git gitCmd) string {
	places := dir + "/places"
	host := os.Getenv("GH_HOST")
	switch {
	case os.Getenv("GH_TOKEN")+os.Getenv("GITHUB_TOKEN") != "" && !mutant.Is("report-ignores-token"):
		return "token"
	case host != "" && !mutant.Is("report-ignores-GH_HOST") && !(mutant.Is("report-reads-GH_HOST") && host == "github.com"):
		return "GH_HOST"
	case !sys.IsFile(places) || !ghIsWrapper(dir) && !mutant.Is("report-assumes-wrapper"):
		return "none"
	case mutant.Is("report-asks-git"):
		return cmp.Or(mutant.LoginInHelper(git.ask("config", "--get-all", "credential.https://github.com.helper")), "none")
	}
	list, _ := os.ReadFile(places)
	return cmp.Or(place.Search(string(list), start).Login, "none")
}

// ghIsWrapper reports whether the gh this shell runs is the wrapper.
func ghIsWrapper(dir string) bool {
	gh := onPath("gh")
	return gh != "" && sys.RealPath(gh) == sys.RealPath(dir+"/bin/gh")
}

// onPath is the first regular file of that name in a PATH folder, "" when there is none. As in the shell, an
// empty folder is the current one.
func onPath(name string) string {
	for _, d := range strings.Split(os.Getenv("PATH"), ":") {
		p := name
		if d != "" {
			p = d + "/" + name
		}
		if sys.IsFile(p) {
			return p
		}
	}
	return ""
}

// gitCmd asks git questions with a fixed environment.
type gitCmd struct{ env []string }

// gitHere asks git as it is set up here, without GIT_CONFIG: `git config` alone reads that, and git itself
// does not.
func gitHere() gitCmd {
	if mutant.Is("reads-GIT_CONFIG") {
		return gitCmd{os.Environ()}
	}
	return gitCmd{sys.WithoutEnv(os.Environ(), "GIT_CONFIG")}
}

// ask runs git and returns what it printed, "" when it failed.
func (g gitCmd) ask(args ...string) string {
	cmd := exec.Command("git", args...)
	cmd.Env = g.env
	out, _ := cmd.Output()
	return strings.TrimRight(string(out), "\n")
}

// sideEffects holds the breaks that do what a report must never do. Without a break it does nothing.
func sideEffects(dir string, git gitCmd) {
	if mutant.Is("leaves-a-file") {
		os.WriteFile(dir+"/.seen", nil, 0o666)
	}
	if mutant.Is("runs-gh") {
		exec.Command("gh", "auth", "status").Run()
	}
	if mutant.Is("report-asks-credential") {
		cmd := exec.Command("git", "credential", "fill")
		cmd.Env = git.env
		cmd.Stdin = strings.NewReader("protocol=https\nhost=github.com\n\n")
		cmd.Run()
	}
}
