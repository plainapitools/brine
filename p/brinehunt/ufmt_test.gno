package brinehunt

import (
	"errors"
	"math"
	"strconv"
	"testing"

	"gno.land/p/brine/v0"
	"gno.land/p/nt/ufmt/v0"
)

const hexdigits = "0123456789abcdef"

func toBytes(l []any) []byte {
	b := make([]byte, len(l))
	for i, v := range l {
		b[i] = byte(v.(int))
	}
	return b
}

// ufmt's Sprintf doc says: "%x ... Currently supports only uint8, []uint8,
// [32]uint8."
func TestFindingUfmtHexBytes(t *testing.T) {
	finding(t, "%x of []uint8", "[[]]", []brine.Gen{brine.SliceOf(brine.Int(0, 255), 8)}, func(a []any) error {
		b := toBytes(a[0].([]any))
		want := ""
		for _, c := range b {
			want += string(hexdigits[c>>4]) + string(hexdigits[c&15])
		}
		return eq("Sprintf(\"%x\", []uint8)", ufmt.Sprintf("%x", b), want)
	})
}

func TestUfmtInts(t *testing.T) {
	report(t, "%d int64/uint64", []brine.Gen{brine.Int(math.MinInt64, math.MaxInt64), brine.Uint64()}, func(a []any) error {
		i, u := a[0].(int), a[1].(uint64)
		if err := eq("%d int", ufmt.Sprintf("%d", i), strconv.Itoa(i)); err != nil {
			return err
		}
		if err := eq("%d int64", ufmt.Sprintf("%d", int64(i)), strconv.Itoa(i)); err != nil {
			return err
		}
		if err := eq("%d uint64", ufmt.Sprintf("%d", u), strconv.FormatUint(u, 10)); err != nil {
			return err
		}
		return eq("%v int64", ufmt.Sprintf("%v", int64(i)), strconv.Itoa(i))
	})
}

func TestUfmtStrings(t *testing.T) {
	report(t, "%q and %s", []brine.Gen{brine.String(12)}, brine.PropString(func(s string) error {
		if err := eq("%q", ufmt.Sprintf("%q", s), strconv.Quote(s)); err != nil {
			return err
		}
		if err := eq("%s", ufmt.Sprintf("%s", s), s); err != nil {
			return err
		}
		return eq("%v", ufmt.Sprintf("%v|%s", s, s), s+"|"+s)
	}))
	report(t, "literal text survives", []brine.Gen{brine.String(12)}, brine.PropString(func(s string) error {
		// a format with no verbs, only %% escapes, must be identity
		f, want := "", ""
		for _, c := range s {
			if c == ' ' {
				f += "%%"
				want += "%"
			} else {
				f += string(c)
				want += string(c)
			}
		}
		return eq("Sprintf(format)", ufmt.Sprintf(f), want)
	}))
}

var _ = errors.New
