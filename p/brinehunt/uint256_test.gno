package brinehunt

import (
	"errors"
	"testing"

	"gno.land/p/brine/v0"
	"gno.land/p/onbloc/uint256/v0"
)

// u256 is a generator for 256-bit values: four 64-bit limbs, edges likely.
func u256() brine.Gen {
	l := brine.Uint64()
	return brine.Zip(l, l, l, l)
}

func fromLimbs(v any) *uint256.Uint {
	l := v.([]any)
	var b [32]byte
	for i := 0; i < 4; i++ {
		x := l[i].(uint64)
		for j := 0; j < 8; j++ {
			b[i*8+j] = byte(x >> uint(56-8*j))
		}
	}
	return new(uint256.Uint).SetBytes(b[:])
}

func same(what string, got, want *uint256.Uint) error {
	if !got.Eq(want) {
		return errors.New(what + ": got " + got.Dec() + ", want " + want.Dec())
	}
	return nil
}

func tuple(n int) []brine.Gen {
	g := make([]brine.Gen, n)
	for i := range g {
		g[i] = u256()
	}
	return g
}

func TestUint256Identities(t *testing.T) {
	report(t, "Dec round trip", tuple(1), func(a []any) error {
		x := fromLimbs(a[0])
		y, err := uint256.FromDecimal(x.Dec())
		if err != nil {
			return errors.New("FromDecimal(" + x.Dec() + "): " + err.Error())
		}
		return same("FromDecimal(Dec(x))", y, x)
	})
	report(t, "(a+b)-b == a", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		z := new(uint256.Uint).Add(x, y)
		return same("(a+b)-b", z.Sub(z, y), x)
	})
	report(t, "a+(-a) == 0", tuple(1), func(a []any) error {
		x := fromLimbs(a[0])
		z := new(uint256.Uint).Neg(x)
		return same("a+(-a)", z.Add(z, x), uint256.Zero())
	})
	report(t, "a*b == b*a", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		return same("a*b vs b*a", new(uint256.Uint).Mul(x, y), new(uint256.Uint).Mul(y, x))
	})
	report(t, "a*(b+c) == a*b+a*c", tuple(3), func(a []any) error {
		x, y, c := fromLimbs(a[0]), fromLimbs(a[1]), fromLimbs(a[2])
		l := new(uint256.Uint).Mul(x, new(uint256.Uint).Add(y, c))
		r := new(uint256.Uint).Add(new(uint256.Uint).Mul(x, y), new(uint256.Uint).Mul(x, c))
		return same("distributive", l, r)
	})
	report(t, "DivMod: a == q*b + r, r < b", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		if y.IsZero() {
			return nil
		}
		q, r := new(uint256.Uint), new(uint256.Uint)
		q.DivMod(x, y, r)
		if !r.Lt(y) {
			return errors.New("remainder " + r.Dec() + " >= divisor " + y.Dec())
		}
		back := new(uint256.Uint).Mul(q, y)
		return same("q*b+r", back.Add(back, r), x)
	})
	report(t, "Div/Mod agree with DivMod", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		if y.IsZero() {
			return nil
		}
		q, r := new(uint256.Uint), new(uint256.Uint)
		q.DivMod(x, y, r)
		if err := same("Div", new(uint256.Uint).Div(x, y), q); err != nil {
			return err
		}
		return same("Mod", new(uint256.Uint).Mod(x, y), r)
	})
	report(t, "Add/Sub overflow flags", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		s, ov := new(uint256.Uint).AddOverflow(x, y)
		if ov != s.Lt(x) {
			return errors.New("AddOverflow flag " + boolS(ov) + " but sum " + s.Dec() + " vs x " + x.Dec())
		}
		_, ov = new(uint256.Uint).SubOverflow(x, y)
		if ov != x.Lt(y) {
			return errors.New("SubOverflow flag " + boolS(ov) + " for " + x.Dec() + " - " + y.Dec())
		}
		return nil
	})
	report(t, "MulOverflow flag", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		if y.IsZero() {
			return nil
		}
		p, ov := new(uint256.Uint).MulOverflow(x, y)
		if err := same("MulOverflow low part", p, new(uint256.Uint).Mul(x, y)); err != nil {
			return err
		}
		if !ov && !new(uint256.Uint).Div(p, y).Eq(x) {
			return errors.New("MulOverflow said no overflow, but (a*b)/b != a for " + x.Dec() + " * " + y.Dec())
		}
		if ov && new(uint256.Uint).Div(p, y).Eq(x) && !p.IsZero() {
			// possible only if wrapped result happens to divide back: report loudly
			return errors.New("MulOverflow flagged overflow but (a*b)/b == a for " + x.Dec() + " * " + y.Dec())
		}
		return nil
	})
	report(t, "MulMod == Mod(a*b) when no overflow", tuple(3), func(a []any) error {
		x, y, m := fromLimbs(a[0]), fromLimbs(a[1]), fromLimbs(a[2])
		p, ov := new(uint256.Uint).MulOverflow(x, y)
		if ov || m.IsZero() {
			return nil
		}
		return same("MulMod", new(uint256.Uint).MulMod(x, y, m), p.Mod(p, m))
	})
	report(t, "Lsh == mul by 2^n, Rsh == div", []brine.Gen{u256(), brine.Int(0, 300)}, func(a []any) error {
		x, n := fromLimbs(a[0]), uint(a[1].(int))
		pow := new(uint256.Uint).Lsh(uint256.One(), n) // 0 when n >= 256
		if err := same("Lsh", new(uint256.Uint).Lsh(x, n), new(uint256.Uint).Mul(x, pow)); err != nil {
			return err
		}
		if n < 256 {
			return same("Rsh", new(uint256.Uint).Rsh(x, n), new(uint256.Uint).Div(x, pow))
		}
		return same("Rsh>=256", new(uint256.Uint).Rsh(x, n), uint256.Zero())
	})
	report(t, "Exp(a,2) == a*a, Exp(a,3)", []brine.Gen{u256()}, func(a []any) error {
		x := fromLimbs(a[0])
		sq := new(uint256.Uint).Mul(x, x)
		if err := same("a^2", new(uint256.Uint).Exp(x, uint256.NewUint(2)), sq); err != nil {
			return err
		}
		return same("a^3", new(uint256.Uint).Exp(x, uint256.NewUint(3)), sq.Mul(sq, x))
	})
	report(t, "Cmp consistency", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		c := x.Cmp(y)
		if (c < 0) != x.Lt(y) || (c > 0) != x.Gt(y) || (c == 0) != x.Eq(y) || x.Lte(y) != (c <= 0) || x.Gte(y) != (c >= 0) {
			return errors.New("Cmp/Lt/Gt/Eq disagree for " + x.Dec() + " vs " + y.Dec())
		}
		return nil
	})
	report(t, "Not/And/Or/Xor", tuple(2), func(a []any) error {
		x, y := fromLimbs(a[0]), fromLimbs(a[1])
		// De Morgan and xor identities
		l := new(uint256.Uint).Not(new(uint256.Uint).And(x, y))
		r := new(uint256.Uint).Or(new(uint256.Uint).Not(x), new(uint256.Uint).Not(y))
		if err := same("De Morgan", l, r); err != nil {
			return err
		}
		xr := new(uint256.Uint).Xor(x, y)
		return same("xor", xr, new(uint256.Uint).AndNot(new(uint256.Uint).Or(x, y), new(uint256.Uint).And(x, y)))
	})
}

// digits generates decimal strings of 1..80 digits (no sign, leading zeros allowed),
// biased to the 76-78 digit range where 2^255 and 2^256 live.
func digits() brine.Gen {
	return brine.Gen{
		Name: "digits",
		Make: func(r *brine.Rand, size int) any {
			n := 1 + r.Intn(80)
			if r.Intn(2) == 0 {
				n = 76 + r.Intn(3)
			}
			b := make([]byte, n)
			for i := range b {
				b[i] = byte('0' + r.Intn(10))
				if r.Intn(3) == 0 {
					b[i] = '9'
				}
			}
			return string(b)
		},
		Shrink: brine.String(1).Shrink,
	}
}

func trimZeros(s string) string {
	for len(s) > 1 && s[0] == '0' {
		s = s[1:]
	}
	return s
}

func TestUint256DecimalParse(t *testing.T) {
	report(t, "FromDecimal accepts exactly the valid range and round-trips", []brine.Gen{digits()}, brine.PropString(func(s string) error {
		for i := 0; i < len(s); i++ {
			if s[i] < '0' || s[i] > '9' {
				return nil // shrinker may produce letters: not decimal
			}
		}
		const max = "115792089237316195423570985008687907853269984665640564039457584007913129639935"
		t := trimZeros(s)
		inRange := len(t) < len(max) || (len(t) == len(max) && t <= max)
		z, err := uint256.FromDecimal(s)
		if !inRange {
			if err == nil {
				return errors.New("FromDecimal(" + s + ") accepted a value above 2^256-1")
			}
			return nil
		}
		if err != nil {
			return errors.New("FromDecimal(" + s + ") rejected an in-range value: " + err.Error())
		}
		return eq("Dec(FromDecimal(s))", z.Dec(), t)
	}))
}
