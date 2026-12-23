// Package brk lets a test break one thing on purpose. A spike's mutant sets NDG_BREAK to the name of a
// break; the spike must then fail. Breaks exist only in a build with the tag ndgbreak, which the spikes use
// for mutant runs alone. Without the tag Is is a constant false, so the compiler drops every break and the
// shipped binary has none of them.
package brk
