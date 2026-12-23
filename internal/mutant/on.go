//go:build ndgbreak

package mutant

import "os"

// Enabled is whether this build has the breaks.
const Enabled = true

// Is reports whether NDG_BREAK names this break.
func Is(name string) bool { return os.Getenv("NDG_BREAK") == name }
