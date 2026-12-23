// Package report is `ndg`: one table of what is really in effect here, and nothing else. Line 1: account,
// the label, the folder the path search stopped at (or default). Then one line per channel: key, expected
// (what the picked account's block gives), actual (what will really be used here, however it came about).
// It writes nothing, asks no network, runs no gh and no credential helper.
package report

import (
	"fmt"
	"io"
	"os"
	"os/exec"
	"regexp"
	"strings"
	"unicode/utf8"

	"github.com/campfireshuffle/nom-de-git/internal/brk"
	"github.com/campfireshuffle/nom-de-git/internal/config"
	"github.com/campfireshuffle/nom-de-git/internal/place"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
)

type row struct{ key, expected, actual string }

// Run prints the report for home and returns the exit code: 0 when every actual equals its expected, 1
// when one differs, 2 when the config is refused or a file cannot be read.
func Run(home string, stdout, stderr io.Writer, terminal bool) int {
	s, err := config.Load(home)
	if err != nil {
		fmt.Fprintf(stderr, "ndg: %s\n", err)
		return 2
	}
	places := s.Dir + "/places"
	if sys.IsFile(places) && !sys.CanRead(places) {
		fmt.Fprintf(stderr, "ndg: cannot read %s\n", places)
		return 2
	}
	env := os.Environ()
	if !brk.Is("reads-GIT_CONFIG") { // `git config` alone reads it; git itself does not
		env = without(env, "GIT_CONFIG")
	}
	git := func(args ...string) string {
		cmd := exec.Command("git", args...)
		cmd.Env = env
		out, _ := cmd.Output()
		return strings.TrimRight(string(out), "\n")
	}

	gitDir, inRepo := place.GitDir(env)
	start := place.Start(gitDir, inRepo)
	from := start
	if brk.Is("walk-default") {
		from = "/"
	}
	hit, _ := place.Search(s.Places(), from)
	a := s.Account(hit.Label)
	rows := []row{{"account", hit.Label, hit.Folder}}
	if brk.Is("leaves-a-file") {
		os.WriteFile(s.Dir+"/.seen", nil, 0o666)
	}
	if inRepo {
		// name and email: what git would put on a commit now; author and committer both, when they differ
		au, co := ident(git("var", "GIT_AUTHOR_IDENT")), ident(git("var", "GIT_COMMITTER_IDENT"))
		if brk.Is("ident-from-config") {
			au = git("config", "user.name") + " <" + git("config", "user.email") + ">"
			co = au
		}
		an, ae := split(au)
		cn, ce := split(co)
		if an != cn {
			an += " / " + cn
		}
		if ae != ce {
			ae += " / " + ce
		}
		if brk.Is("name-is-label") {
			rows = append(rows, row{"name", hit.Label, or(an, "none")})
		} else {
			rows = append(rows, row{"name", a.Name, or(an, "none")})
		}
		rows = append(rows, row{"email", a.Email, or(ae, "none")})
		// signing: the key file git would sign with, or off
		sk := "off"
		if (git("config", "--type=bool", "commit.gpgsign") == "true" && git("config", "gpg.format") == "ssh") || brk.Is("signing-always") {
			sk = git("config", "--type=path", "user.signingkey")
			if sk == "" || !sys.IsFile(sk) {
				sk = "none"
			}
		}
		rows = append(rows, row{"signing", s.KeyOf(hit.Label) + ".pub", sk})
		// ssh: the command git would run (GIT_SSH_COMMAND beats core.sshCommand; GIT_SSH does not)
		cmd := git("config", "core.sshCommand")
		if c := os.Getenv("GIT_SSH_COMMAND"); c != "" && !brk.Is("ignores-GIT_SSH_COMMAND") {
			cmd = c
		}
		rows = append(rows, row{"ssh", s.SSHOf(hit.Label), or(cmd, "ssh")})
	}
	// gh: the account ndg hands gh here, by the SAME search the wrapper runs, over the same generated list.
	// `token` or `GH_HOST` when the wrapper steps aside for them; none when it hands gh nothing: gh is not
	// the wrapper, or nothing was ever applied.
	wrap := sys.ReadlinkF(lookPath("gh")) == sys.ReadlinkF(s.Dir+"/bin/gh") && lookPath("gh") != ""
	var act string
	switch host := os.Getenv("GH_HOST"); {
	case os.Getenv("GH_TOKEN")+os.Getenv("GITHUB_TOKEN") != "" && !brk.Is("report-ignores-token"):
		act = "token"
	case host != "" && !brk.Is("report-ignores-GH_HOST") && !(brk.Is("report-reads-GH_HOST") && host == "github.com"):
		act = "GH_HOST"
	case (!wrap && !brk.Is("report-assumes-wrapper")) || !sys.IsFile(places):
		act = "none"
	case brk.Is("report-asks-git"):
		act = asksGit(git)
	default:
		b, _ := os.ReadFile(places)
		h, _ := place.Search(string(b), start)
		act = h.Login
	}
	if brk.Is("runs-gh") {
		exec.Command("gh", "auth", "status").Run()
	}
	rows = append(rows, row{"gh", hit.Login, or(act, "none")})
	if brk.Is("report-asks-credential") {
		cmd := exec.Command("git", "credential", "fill")
		cmd.Env = env
		cmd.Stdin = strings.NewReader("protocol=https\nhost=github.com\n\n")
		cmd.Run()
	}

	rc := 0
	for _, r := range rows[1:] {
		if r.expected != r.actual {
			rc = 1
		}
	}
	writeRows(stdout, rows, terminal && !has(os.Environ(), "NO_COLOR"))
	return rc
}

var stamp = regexp.MustCompile(` [0-9]* [-+][0-9]*$`)

// ident drops the time from `git var` output: "Name <email> 1700000000 +0000".
func ident(s string) string { return stamp.ReplaceAllString(s, "") }

// split splits "Name <email>" as the shell's ${a% <*} and ${a##*<} do.
func split(s string) (name, email string) {
	name = s
	if i := strings.LastIndex(s, " <"); i >= 0 {
		name = s[:i]
	}
	email = s
	if i := strings.LastIndex(s, "<"); i >= 0 {
		email = s[i+1:]
	}
	return name, strings.TrimSuffix(email, ">")
}

func or(s, empty string) string {
	if s == "" {
		return empty
	}
	return s
}

// lookPath is `command -v`: the first regular file of that name in a PATH folder; an empty folder is
// the current one.
func lookPath(name string) string {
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

// asksGit is what NDG_BREAK=report-asks-git puts in place of the search: the login in the https helper git
// has in effect here.
func asksGit(git func(...string) string) string {
	re := regexp.MustCompile(`.*gh auth token .*--user ([^ ]*) .*`)
	login := ""
	for _, l := range strings.Split(git("config", "--get-all", "credential.https://github.com.helper"), "\n") {
		if m := re.FindStringSubmatch(l); m != nil {
			login = m[1]
		}
	}
	return login
}

func without(env []string, name string) []string {
	var out []string
	for _, e := range env {
		if !strings.HasPrefix(e, name+"=") {
			out = append(out, e)
		}
	}
	return out
}

func has(env []string, name string) bool {
	for _, e := range env {
		if strings.HasPrefix(e, name+"=") {
			return true
		}
	}
	return false
}

// writeRows writes the rows: one TAB between fields; on a terminal, padded, and actual green when it equals
// expected, red when not.
func writeRows(w io.Writer, rows []row, colour bool) {
	if !colour {
		for _, r := range rows {
			fmt.Fprintf(w, "%s\t%s\t%s\n", r.key, r.expected, r.actual)
		}
		return
	}
	wk, we := 0, 0
	for _, r := range rows {
		wk = max(wk, utf8.RuneCountInString(r.key))
		we = max(we, utf8.RuneCountInString(r.expected))
	}
	pad := func(s string, n int) string { return s + strings.Repeat(" ", max(0, n-utf8.RuneCountInString(s))) }
	for i, r := range rows {
		col := ""
		if i > 0 {
			col = "\033[31m"
			if r.expected == r.actual {
				col = "\033[32m"
			}
		}
		end := ""
		if col != "" {
			end = "\033[0m"
		}
		fmt.Fprintf(w, "%s  %s  %s%s%s\n", pad(r.key, wk), pad(r.expected, we), col, r.actual, end)
	}
}
