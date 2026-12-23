// Package config reads config.toml, refuses it whole when it is wrong anywhere, and resolves the folders it
// lists to real ones.
//
// A refusal is one line, `config.toml line N: REASON`, naming the first thing wrong. The lines are checked top
// to bottom (parse.go), then what only the whole file shows, such as a missing key (check.go), then the folders
// on disk (setup.go).
package config

import (
	"fmt"
	"os"

	"github.com/campfireshuffle/nom-de-git/internal/mutant"
)

// Account is one block of the config.
type Account struct {
	Label, GitHub, Name, Email, SSHCommand, Key string
	Line                                        int // the line of its [label]
}

// Folder is one entry of a block's folders list, as typed.
type Folder struct {
	Label, Entry string
	Line         int // the line of its folders key
}

// Config is config.toml as read: the default label, the blocks and the folder entries, in file order.
type Config struct {
	Default  string
	Accounts []Account
	Folders  []Folder
}

// Account returns the block with this label, or an empty one.
func (c *Config) Account(label string) Account {
	if a := c.find(label); a != nil {
		return *a
	}
	return Account{}
}

// find returns the block with this label, or nil.
func (c *Config) find(label string) *Account {
	for i := range c.Accounts {
		if c.Accounts[i].Label == label {
			return &c.Accounts[i]
		}
	}
	return nil
}

// Read reads and checks the config file at path. Its errors, like all of this package's, are meant to be
// printed after `ndg: `.
func Read(path string) (*Config, error) {
	fi, err := os.Stat(path)
	if err != nil || !fi.Mode().IsRegular() {
		return nil, fmt.Errorf("no config at %s", path)
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("cannot read %s", path)
	}
	return Parse(data)
}

// refuse is the error for something wrong at a line of config.toml. Every caller stops at the first one. Under
// NDG_BREAK=no-checks it is nil, so every caller must be able to carry on.
func refuse(line int, format string, a ...any) error {
	if mutant.Is("no-checks") {
		return nil
	}
	return fmt.Errorf("config.toml line %d: %s", line, fmt.Sprintf(format, a...))
}
