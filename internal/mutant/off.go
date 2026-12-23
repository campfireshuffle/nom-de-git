//go:build !ndgbreak

package mutant

// Enabled is whether this build has the breaks.
const Enabled = false

// Is reports whether NDG_BREAK names this break: never, in this build.
func Is(string) bool { return false }
