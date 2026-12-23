// Command ndg: per folder, one GitHub identity for git and gh.
//
//	ndg          report what is in effect here; writes nothing
//	ndg apply    regenerate ndg's own files from ~/.config/nom-de-git/config.toml
//
// Reached through a link named gh, it is the gh wrapper.
package main

import (
	"os"
	"path/filepath"

	"github.com/campfireshuffle/nom-de-git/internal/apply"
	"github.com/campfireshuffle/nom-de-git/internal/credential"
	"github.com/campfireshuffle/nom-de-git/internal/report"
	"github.com/campfireshuffle/nom-de-git/internal/sys"
	"github.com/campfireshuffle/nom-de-git/internal/wrapper"
)

func main() {
	home := os.Getenv("HOME")
	switch {
	case filepath.Base(os.Args[0]) == "gh":
		os.Exit(wrapper.Run(os.Args[1:]))
	case len(os.Args) == 4 && os.Args[1] == "credential": // from the settings ndg apply writes; only git runs it
		os.Exit(credential.Run(os.Args[2], os.Args[3], os.Stdout, os.Stderr))
	case len(os.Args) > 1 && os.Args[1] == "apply":
		os.Exit(apply.Run(home, apply.Self(), os.Stdout, os.Stderr))
	default:
		os.Exit(report.Run(home, os.Stdout, os.Stderr, sys.IsTerminal(1)))
	}
}
