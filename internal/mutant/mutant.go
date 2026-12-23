// Package mutant holds the ways a test can break ndg on purpose.
//
// A test that cannot fail proves nothing, so the checks under verification/ also run ndg broken in one way and
// must then fail. The code that breaks sits where it applies, as `if mutant.Is("runs-gh") { ... }`, and the
// environment variable NDG_BREAK picks one by name. This works only in a build with the tag ndgbreak. In the
// shipped build Is is a constant false, so the compiler drops every break.
package mutant
