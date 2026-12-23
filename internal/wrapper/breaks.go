package wrapper

// Breaks for mutants only (NDG_BREAK, see package brk), too long to sit where they apply. None applies
// unless NDG_BREAK names it.

import (
	"os"
	"os/exec"
	"regexp"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/brk"
	"github.com/campfireshuffle/nom-de-git/internal/place"
)

// honours lets a name in the command switch the account, as the "honours-*" mutants do: when the owner a
// command names is the login of a listed account, gh runs as that login.
func honours(login, places string, args []string) string {
	logins := map[string]bool{}
	for _, l := range strings.Split(places, "\n") {
		if f := strings.Split(l, "\t"); len(f) >= 3 && f[2] != "" {
			logins[f[2]] = true
		}
	}
	own := func(owner string) {
		if o := strings.ToLower(owner); logins[o] {
			login = o
		}
	}
	switch {
	case brk.Is("honours-R"):
		prev := ""
		for _, a := range args {
			if prev == "-R" {
				own(ownerOf(a))
			}
			if strings.HasPrefix(a, "-R=") {
				own(ownerOf(a[3:]))
			} else if strings.HasPrefix(a, "-R") && len(a) > 2 {
				own(ownerOf(a[2:]))
			}
			prev = a
		}
	case brk.Is("honours-repo-long"):
		prev := ""
		for _, a := range args {
			if prev == "--repo" {
				own(ownerOf(a))
			}
			if strings.HasPrefix(a, "--repo=") {
				own(ownerOf(a[7:]))
			}
			prev = a
		}
	case brk.Is("honours-GH_REPO"):
		if r := os.Getenv("GH_REPO"); r != "" {
			own(ownerOf(r))
		}
	case brk.Is("honours-url"):
		for _, a := range args {
			if strings.HasPrefix(a, "https://github.com/") || strings.HasPrefix(a, "git@github.com:") || strings.HasPrefix(a, "ssh://git@github.com/") {
				own(ownerOf(a))
				break
			}
		}
	case brk.Is("honours-bare-outside"):
		if _, in := place.GitDir(os.Environ()); in {
			break
		}
		notRepo := regexp.MustCompile(`(?s)^(-.*|/.*|\..*|.*/|.*/.*/.*|.*[^A-Za-z0-9._/-].*)$`)
		for _, a := range args {
			if notRepo.MatchString(a) || !strings.Contains(a, "/") {
				continue
			}
			own(a[:strings.Index(a, "/")])
			break
		}
	}
	return login
}

// ownerOf is the owner part of OWNER/NAME, a URL or an scp-like address.
func ownerOf(s string) string {
	if i := strings.Index(s, "://"); i >= 0 {
		s = s[i+3:]
	}
	if i := strings.Index(s, "@"); i >= 0 {
		s = s[i+1:]
	}
	if strings.HasPrefix(s, "github.com") && len(s) > len("github.com") && strings.ContainsRune(":/", rune(s[len("github.com")])) {
		s = s[len("github.com")+1:]
	}
	if i := strings.Index(s, "/"); i >= 0 {
		s = s[:i]
	}
	return s
}

// asksGit is the login in the https helper git has in effect here: the second reading of the place that
// the wrapper must not make.
func asksGit() string {
	out, _ := exec.Command("git", "config", "--get-all", "credential.https://github.com.helper").Output()
	re := regexp.MustCompile(`.*gh auth token .*--user ([^ ]*) .*`)
	login := ""
	for _, l := range strings.Split(string(out), "\n") {
		if m := re.FindStringSubmatch(l); m != nil {
			login = m[1]
		}
	}
	return login
}

// authThen runs `gh auth ...` and then does something of its own: prints a line, or rewrites ~/.gitconfig.
func authThen(real string, args []string) int {
	cmd := exec.Command(real, args...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	cmd.Run()
	if brk.Is("auth-prints") {
		os.Stderr.WriteString("ndg: done\n")
	} else {
		gc := os.Getenv("HOME") + "/.gitconfig"
		if b, err := os.ReadFile(gc); err == nil && os.WriteFile(gc+".n", b, 0o644) == nil {
			os.Rename(gc+".n", gc)
		}
	}
	return cmd.ProcessState.ExitCode()
}
