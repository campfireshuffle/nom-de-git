//go:build !ndgbreak

package brk

// On is false: this build has no breaks.
const On = false

// Is is false: this build has no breaks.
func Is(string) bool { return false }
