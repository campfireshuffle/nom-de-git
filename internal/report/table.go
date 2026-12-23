package report

import (
	"fmt"
	"io"
	"strings"
	"unicode/utf8"
)

// row is a line of the table. In the first one, account, expected and actual hold the label and the folder.
type row struct{ key, expected, actual string }

const (
	red   = "\033[31m"
	green = "\033[32m"
	reset = "\033[0m"
)

// writeRows writes the rows with one TAB between fields. In colour, for a terminal, it pads the columns
// instead, and actual is green when it equals expected, red when not.
func writeRows(w io.Writer, rows []row, colour bool) {
	if !colour {
		for _, r := range rows {
			fmt.Fprintf(w, "%s\t%s\t%s\n", r.key, r.expected, r.actual)
		}
		return
	}
	keyWidth, expectedWidth := 0, 0
	for _, r := range rows {
		keyWidth = max(keyWidth, utf8.RuneCountInString(r.key))
		expectedWidth = max(expectedWidth, utf8.RuneCountInString(r.expected))
	}
	for i, r := range rows {
		actual := r.actual
		switch {
		case i == 0: // the account line compares nothing
		case r.expected == r.actual:
			actual = green + actual + reset
		default:
			actual = red + actual + reset
		}
		fmt.Fprintf(w, "%s  %s  %s\n", pad(r.key, keyWidth), pad(r.expected, expectedWidth), actual)
	}
}

func pad(s string, width int) string {
	return s + strings.Repeat(" ", max(0, width-utf8.RuneCountInString(s)))
}
