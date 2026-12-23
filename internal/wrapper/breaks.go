package wrapper

// The wrapper's breaks (see package mutant) that are too long to sit where they apply.

import (
	"os"
	"os/exec"
	"regexp"
	"strings"

	"github.com/campfireshuffle/nom-de-git/internal/mutant"
	"github.com/campfireshuffle/nom-de-git/internal/place"
)

// brokenLogin is the login the break in effect picks in place of the one the search found.
func brokenLogin(login, places string, args []string) string {
	switch {
	case mutant.Is("default-outside-repo"):
		if _, in := place.GitDir(os.Environ()); !in {
			return place.Search(places, "/").Login
		}
	case mutant.Is("no-place"):
		return ""
	case mutant.Is("wrapper-asks-git"): // a second reading of the place, which can disagree with the first
		out, _ := exec.Command("git", "config", "--get-all", "credential.https://github.com.helper").Output()
		return mutant.LoginInHelper(string(out))
	}
	return honours(login, places, args)
}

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
	case mutant.Is("honours-R"):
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
	case mutant.Is("honours-repo-long"):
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
	case mutant.Is("honours-GH_REPO"):
		if r := os.Getenv("GH_REPO"); r != "" {
			own(ownerOf(r))
		}
	case mutant.Is("honours-url"):
		for _, a := range args {
			if strings.HasPrefix(a, "https://github.com/") || strings.HasPrefix(a, "git@github.com:") || strings.HasPrefix(a, "ssh://git@github.com/") {
				own(ownerOf(a))
				break
			}
		}
	case mutant.Is("honours-bare-outside"):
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

// authThen runs `gh auth ...` and then prints a line of its own.
func authThen(gh string, args []string) int {
	cmd := exec.Command(gh, args...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	cmd.Run()
	os.Stderr.WriteString("ndg: done\n")
	return cmd.ProcessState.ExitCode()
}
