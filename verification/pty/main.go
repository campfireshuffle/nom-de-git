//go:build linux

// Command pty runs a command with a terminal as its stdin, stdout and stderr, copies what it prints to
// stdout and exits with its code. The spikes use it to see what a person sees.
package main

import (
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"syscall"
	"unsafe"
)

func ioctl(fd, request uintptr, arg *int32) {
	if _, _, errno := syscall.Syscall(syscall.SYS_IOCTL, fd, request, uintptr(unsafe.Pointer(arg))); errno != 0 {
		panic(errno)
	}
}

func main() {
	master, err := os.OpenFile("/dev/ptmx", os.O_RDWR, 0)
	if err != nil {
		panic(err)
	}
	var unlock, number int32
	ioctl(master.Fd(), syscall.TIOCSPTLCK, &unlock)
	ioctl(master.Fd(), syscall.TIOCGPTN, &number)
	slave, err := os.OpenFile(fmt.Sprintf("/dev/pts/%d", number), os.O_RDWR|syscall.O_NOCTTY, 0)
	if err != nil {
		panic(err)
	}
	cmd := exec.Command(os.Args[1], os.Args[2:]...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = slave, slave, slave
	if err := cmd.Start(); err != nil {
		panic(err)
	}
	slave.Close()
	io.Copy(os.Stdout, master) // ends with an error once the command has closed the terminal
	err = cmd.Wait()
	var exit *exec.ExitError
	if errors.As(err, &exit) {
		os.Exit(exit.ExitCode())
	}
}
