//go:build ndgbreak

package brk

import "os"

// On is true: this build has the breaks, and NDG_BREAK picks one.
const On = true

// Is reports whether NDG_BREAK names this break.
func Is(name string) bool { return os.Getenv("NDG_BREAK") == name }
