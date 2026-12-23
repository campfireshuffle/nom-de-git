package mutant

import (
	"regexp"
	"strings"
)

// LoginInHelper is for the breaks that ask git for the account instead of searching: the login in the last
// credential helper made by ndg. helpers is what
// `git config --get-all credential.https://github.com.helper` prints.
func LoginInHelper(helpers string) string {
	made := regexp.MustCompile(`.*gh auth token .*--user ([^ ]*) .*`)
	login := ""
	for _, l := range strings.Split(helpers, "\n") {
		if m := made.FindStringSubmatch(l); m != nil {
			login = m[1]
		}
	}
	return login
}
