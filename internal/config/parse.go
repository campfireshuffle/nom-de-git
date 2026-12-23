package config

import (
	"bytes"
	"errors"
	"regexp"
	"strings"

	"github.com/pelletier/go-toml/v2/unstable"
)

var labelRE = regexp.MustCompile(`^[a-z0-9_-]+$`)

// blockKeys are the keys a block may have.
var blockKeys = map[string]bool{"github": true, "name": true, "email": true, "folders": true, "ssh_command": true, "key": true}

// parser holds what has been read so far. It walks the file with go-toml's low-level parser, because the
// refusals need line numbers and a fixed order, which decoding into a struct does not give.
type parser struct {
	data     []byte
	cfg      Config
	block    string           // the label of the block being read, "" before the first
	keyLines map[blockKey]int // the line of every key read
}

// blockKey names a key in a block. The label is "" for a key above the first block.
type blockKey struct{ label, key string }

// Parse reads and checks a config from its bytes.
func Parse(data []byte) (*Config, error) {
	p := &parser{data: data, keyLines: map[blockKey]int{}}
	if err := p.readLines(); err != nil {
		return nil, err
	}
	if err := p.checkWhole(); err != nil {
		return nil, err
	}
	return &p.cfg, nil
}

// readLines reads the file top to bottom, up to the first thing wrong.
func (p *parser) readLines() error {
	var toml unstable.Parser
	toml.Reset(p.data)
	next := 0 // the start of the line after the last expression read
	for toml.NextExpression() {
		e := toml.Expression()
		end := 0
		switch e.Kind {
		case unstable.KeyValue:
			end = int(e.Raw.Offset + e.Raw.Length)
			if err := p.keyValue(e); err != nil {
				return err
			}
		case unstable.Table, unstable.ArrayTable:
			for it := e.Key(); it.Next(); {
				end = int(it.Node().Raw.Offset + it.Node().Raw.Length)
			}
			if err := p.table(e); err != nil {
				return err
			}
		}
		next = len(p.data)
		if i := bytes.IndexByte(p.data[end:], '\n'); i >= 0 {
			next = end + i + 1
		}
	}
	if err := toml.Error(); err != nil {
		return p.syntaxError(next, err)
	}
	return nil
}

// line is the line number of a byte offset.
func (p *parser) line(offset int) int { return 1 + bytes.Count(p.data[:offset], []byte("\n")) }

// table reads a [label] line.
func (p *parser) table(e *unstable.Node) error {
	it := e.Key()
	it.Next()
	line := p.line(int(it.Node().Raw.Offset))
	if e.Kind == unstable.ArrayTable {
		return refuse(line, "cannot read this line")
	}
	return p.startBlock(dotted(e.Key()), line)
}

func (p *parser) startBlock(label string, line int) error {
	if !labelRE.MatchString(label) {
		if err := refuse(line, "[%s] is not a label: use lower-case letters, digits, - or _", label); err != nil {
			return err
		}
	}
	if p.cfg.find(label) != nil {
		if err := refuse(line, "two blocks are called [%s]", label); err != nil {
			return err
		}
	} else {
		p.cfg.Accounts = append(p.cfg.Accounts, Account{Label: label, Line: line})
	}
	p.block = label
	return nil
}

// keyValue reads a `key = value`.
func (p *parser) keyValue(e *unstable.Node) error {
	key := dotted(e.Key())
	line := p.line(int(e.Raw.Offset))
	if err := p.checkKey(key, line); err != nil {
		return err
	}
	value := e.Value()
	if key == "folders" {
		return p.folders(value, line)
	}
	if value.Kind != unstable.String {
		return refuse(line, "%s must be a quoted string", key)
	}
	p.set(key, string(value.Data))
	return nil
}

// checkKey checks a key where it stands: it is known there, and not set before.
func (p *parser) checkKey(key string, line int) error {
	id := blockKey{p.block, key}
	_, again := p.keyLines[id]
	p.keyLines[id] = line
	switch {
	case p.block == "" && key != "default":
		return refuse(line, "unknown key %s", key)
	case p.block == "" && again:
		return refuse(line, "default is set twice")
	case p.block != "" && !blockKeys[key]:
		return refuse(line, "unknown key %s in [%s]", key, p.block)
	case p.block != "" && again:
		return refuse(line, "%s is set twice in [%s]", key, p.block)
	}
	return nil
}

func (p *parser) folders(list *unstable.Node, line int) error {
	if list.Kind != unstable.Array {
		return refuse(line, `folders must be a list, like ["~/work"]`)
	}
	for it := list.Children(); it.Next(); {
		entry := it.Node()
		if entry.Kind != unstable.String {
			if err := refuse(line, "cannot read the value of folders"); err != nil {
				return err
			}
			continue
		}
		p.cfg.Folders = append(p.cfg.Folders, Folder{Label: p.block, Entry: string(entry.Data), Line: line})
	}
	return nil
}

// set stores the value of a key that holds a string.
func (p *parser) set(key, value string) {
	if p.block == "" {
		if key == "default" {
			p.cfg.Default = value
		}
		return
	}
	a := p.cfg.find(p.block)
	switch key {
	case "github":
		a.GitHub = value
	case "name":
		a.Name = value
	case "email":
		a.Email = value
	case "ssh_command":
		a.SSHCommand = value
	case "key":
		a.Key = value
	}
}

// dotted is a key as typed, its parts joined with dots.
func dotted(it unstable.Iterator) string {
	var parts []string
	for it.Next() {
		parts = append(parts, string(it.Node().Data))
	}
	return strings.Join(parts, ".")
}

// syntaxError turns go-toml's error into the refusal for the expression it is in. That expression starts at the
// first line from next on that is neither blank nor a comment. A line that is also wrong in a way checked
// elsewhere, such as an unknown key, gets that refusal: it says more.
func (p *parser) syntaxError(next int, err error) error {
	at := p.errorOffset(err)
	start, text := p.firstExpression(next, at)
	if text == "" || start > at {
		return refuse(p.line(at), "cannot read this line")
	}
	line := p.line(start)

	if strings.HasPrefix(text, "[") {
		if end := strings.Index(text, "]"); end > 0 && blankOrComment(text[end+1:]) {
			if err := p.startBlock(text[1:end], line); err != nil {
				return err
			}
		}
		return refuse(line, "cannot read this line")
	}

	key, value, found := strings.Cut(text, "=")
	if !found {
		return refuse(line, "cannot read this line")
	}
	key = strings.TrimRight(key, " \t")
	value = strings.TrimLeft(value, " \t")
	if err := p.checkKey(key, line); err != nil {
		return err
	}
	if key == "folders" && p.block != "" {
		if !strings.HasPrefix(value, "[") {
			return refuse(line, `folders must be a list, like ["~/work"]`)
		}
		read := string(p.data[start:min(at+1, len(p.data))])
		if hasControl(strings.NewReplacer("\n", "", "\r", "", "\t", "").Replace(read)) {
			return refuse(line, "a folders entry in [%s] has a control character", p.block)
		}
		return refuse(line, "cannot read the value of folders")
	}
	if strings.HasPrefix(value, `"`) || strings.HasPrefix(value, "'") {
		return refuse(line, "cannot read the value of %s", key)
	}
	return refuse(line, "%s must be a quoted string", key)
}

// errorOffset is where in the file go-toml stopped, or the end of the file when it does not say. The error only
// holds a slice of the data it was given, and two slices of one array that end together differ in capacity by
// their distance.
func (p *parser) errorOffset(err error) int {
	var perr *unstable.ParserError
	if errors.As(err, &perr) && perr.Highlight != nil {
		if at := cap(p.data) - cap(perr.Highlight); at >= 0 && at <= len(p.data) {
			return at
		}
	}
	return len(p.data)
}

// firstExpression finds the first line from offset start on that is neither blank nor a comment, looking no
// further than the line of offset at. It returns the line's offset and its text without indent and line end;
// the text is "" when there is no such line.
func (p *parser) firstExpression(start, at int) (int, string) {
	for start < len(p.data) {
		line, _, more := bytes.Cut(p.data[start:], []byte("\n"))
		text := strings.TrimSuffix(strings.TrimLeft(string(line), " \t"), "\r")
		if !blankOrComment(text) {
			return start, text
		}
		if !more || start+len(line) >= at {
			break
		}
		start += len(line) + 1
	}
	return start, ""
}

func blankOrComment(s string) bool {
	s = strings.TrimLeft(s, " \t")
	return s == "" || strings.HasPrefix(s, "#")
}

// hasControl reports whether s has a control character.
func hasControl(s string) bool {
	return strings.ContainsFunc(s, func(r rune) bool { return r < ' ' || r == 0x7f })
}
