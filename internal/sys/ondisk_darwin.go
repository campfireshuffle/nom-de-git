package sys

import (
	"os"
	"syscall"
	"unsafe"
)

// OnDisk is the path the kernel gives for the open file or folder: on a disk that ignores letter case,
// the case as it is on disk (`work` for `~/Work`). It returns "" when the path cannot be opened.
func OnDisk(path string) string {
	f, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer f.Close()
	var buf [1024]byte // MAXPATHLEN
	if _, _, e := syscall.Syscall(syscall.SYS_FCNTL, f.Fd(), syscall.F_GETPATH, uintptr(unsafe.Pointer(&buf[0]))); e != 0 {
		return ""
	}
	return string(buf[:clen(buf[:])])
}

func clen(b []byte) int {
	for i, c := range b {
		if c == 0 {
			return i
		}
	}
	return len(b)
}
