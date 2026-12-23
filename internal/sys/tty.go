//go:build linux || darwin

package sys

import (
	"syscall"
	"unsafe"
)

// IsTerminal is `test -t FD`.
func IsTerminal(fd uintptr) bool {
	var t syscall.Termios
	_, _, errno := syscall.Syscall(syscall.SYS_IOCTL, fd, uintptr(getTermios), uintptr(unsafe.Pointer(&t)))
	return errno == 0
}
