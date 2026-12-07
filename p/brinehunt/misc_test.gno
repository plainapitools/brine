package brinehunt

import (
	"errors"
	"strconv"
	"testing"

	"gno.land/p/brine/v0"
	"gno.land/p/nt/seqid/v0"
	"gno.land/p/onbloc/diff/v0"
)

func TestSeqID(t *testing.T) {
	report(t, "String/FromString/Binary round trip", []brine.Gen{brine.Uint64()}, func(a []any) error {
		id := seqid.ID(a[0].(uint64))
		back, err := seqid.FromString(id.String())
		if err != nil || back != id {
			return errors.New("FromString(" + id.String() + ") = " + strconv.FormatUint(uint64(back), 10))
		}
		b, ok := seqid.FromBinary(id.Binary())
		if !ok || b != id {
			return errors.New("FromBinary round trip broken")
		}
		return nil
	})
	// docs: "lexicographic order matches numeric order across the rollover"
	report(t, "String order == numeric order", []brine.Gen{brine.Uint64(), brine.Uint64()}, func(a []any) error {
		x, y := seqid.ID(a[0].(uint64)), seqid.ID(a[1].(uint64))
		if (x < y) != (x.String() < y.String()) || (x == y) != (x.String() == y.String()) {
			return errors.New("order differs: " + x.String() + " vs " + y.String() + " for " + strconv.FormatUint(uint64(x), 10) + ", " + strconv.FormatUint(uint64(y), 10))
		}
		if (x < y) != (x.Binary() < y.Binary()) {
			return errors.New("Binary order differs")
		}
		return nil
	})
}

func apply(edits []diff.Edit, keepIns bool) string {
	var out []rune
	for _, e := range edits {
		switch e.Type {
		case diff.EditKeep:
			out = append(out, e.Char)
		case diff.EditInsert:
			if keepIns {
				out = append(out, e.Char)
			}
		case diff.EditDelete:
			if !keepIns {
				out = append(out, e.Char)
			}
		}
	}
	return string(out)
}

func lcs(a, b []rune) int {
	dp := make([][]int, len(a)+1)
	for i := range dp {
		dp[i] = make([]int, len(b)+1)
	}
	for i := 1; i <= len(a); i++ {
		for j := 1; j <= len(b); j++ {
			if a[i-1] == b[j-1] {
				dp[i][j] = dp[i-1][j-1] + 1
			} else if dp[i-1][j] >= dp[i][j-1] {
				dp[i][j] = dp[i-1][j]
			} else {
				dp[i][j] = dp[i][j-1]
			}
		}
	}
	return dp[len(a)][len(b)]
}

func TestMyersDiff(t *testing.T) {
	report(t, "edit script rebuilds both strings and is minimal", []brine.Gen{brine.String(10), brine.String(10)}, func(a []any) error {
		old, nw := a[0].(string), a[1].(string)
		edits := diff.MyersDiff(old, nw)
		if got := apply(edits, true); got != nw {
			return errors.New("keep+insert gives " + strconv.Quote(got) + ", want new " + strconv.Quote(nw))
		}
		if got := apply(edits, false); got != old {
			return errors.New("keep+delete gives " + strconv.Quote(got) + ", want old " + strconv.Quote(old))
		}
		changes := 0
		for _, e := range edits {
			if e.Type != diff.EditKeep {
				changes++
			}
		}
		if want := len([]rune(old)) + len([]rune(nw)) - 2*lcs([]rune(old), []rune(nw)); changes != want {
			return errors.New("script has " + strconv.Itoa(changes) + " edits, minimum is " + strconv.Itoa(want))
		}
		return nil
	})
}
