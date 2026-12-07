package brine

import (
	"chain"
	"errors"
	"strings"
	"testing"
)

func fail(t *testing.T, f string, a ...any) {
	t.Helper()
	t.Fatalf(f, a...)
}

// ---- Rand ----

func TestRandDeterministic(t *testing.T) {
	a, b := NewRand(42), NewRand(42)
	for i := 0; i < 50; i++ {
		if a.Next() != b.Next() {
			fail(t, "streams diverge at %d", i)
		}
	}
}

func TestRandSeedsDiffer(t *testing.T) {
	if NewRand(1).Next() == NewRand(2).Next() {
		fail(t, "different seeds gave same output")
	}
}

func TestRandIntn(t *testing.T) {
	r := NewRand(7)
	seen := map[int]bool{}
	for i := 0; i < 500; i++ {
		v := r.Intn(5)
		if v < 0 || v >= 5 {
			fail(t, "Intn out of range: %d", v)
		}
		seen[v] = true
	}
	if len(seen) != 5 {
		fail(t, "Intn(5) did not cover all values: %v", seen)
	}
	if r.Intn(0) != 0 || r.Intn(-3) != 0 {
		fail(t, "Intn(<=0) must be 0")
	}
}

func TestRandRange(t *testing.T) {
	r := NewRand(9)
	for i := 0; i < 500; i++ {
		v := r.Range(-3, 3)
		if v < -3 || v > 3 {
			fail(t, "Range out of bounds: %d", v)
		}
	}
	if v := r.Range(4, 4); v != 4 {
		fail(t, "Range(4,4) = %d", v)
	}
	if v := r.Range(5, 1); v < 1 || v > 5 {
		fail(t, "swapped bounds: %d", v)
	}
}

// ---- generators ----

func mk(g Gen, seed uint64, size int) any { return g.Make(NewRand(seed), size) }

func TestIntBoundsAndEdges(t *testing.T) {
	g := Int(10, 20)
	r := NewRand(1)
	sawLo, sawHi := false, false
	for i := 0; i < 300; i++ {
		v := g.Make(r, 50).(int)
		if v < 10 || v > 20 {
			fail(t, "out of bounds %d", v)
		}
		sawLo = sawLo || v == 10
		sawHi = sawHi || v == 20
	}
	if !sawLo || !sawHi {
		fail(t, "edges not hit")
	}
}

func TestIntSmallSizeStaysSmall(t *testing.T) {
	g := Int(-1000000, 1000000)
	r := NewRand(3)
	small := 0
	for i := 0; i < 200; i++ {
		if v := g.Make(r, 2).(int); v >= -4 && v <= 4 {
			small++
		}
	}
	// edges and the occasional full-range draw are the other ~30%
	if small < 120 {
		fail(t, "only %d/200 small values at size 2", small)
	}
}

func TestIntShrink(t *testing.T) {
	g := Int(-100, 100)
	c := g.Shrink(80)
	if Show(c) != "[0, 40, 60, 70, 75, 78, 79]" {
		fail(t, "shrink(80) = %s", Show(c))
	}
	c = g.Shrink(-5)
	if c[0] != 0 || c[len(c)-1] != -4 {
		fail(t, "shrink(-5) = %s", Show(c))
	}
	if len(g.Shrink(0)) != 0 {
		fail(t, "0 must not shrink")
	}
	// target clamps into range
	h := Int(5, 9)
	if c := h.Shrink(9); c[0] != 5 {
		fail(t, "target should be 5, got %s", Show(c))
	}
	// all candidates stay in range
	for _, v := range h.Shrink(8) {
		if v.(int) < 5 || v.(int) > 9 {
			fail(t, "candidate out of range: %v", v)
		}
	}
}

func TestAmount(t *testing.T) {
	g := Amount(1000)
	r := NewRand(5)
	for i := 0; i < 200; i++ {
		if v := g.Make(r, 30).(int); v < 0 || v > 1000 {
			fail(t, "amount %d", v)
		}
	}
}

func TestBool(t *testing.T) {
	g := Bool()
	r := NewRand(2)
	seenT, seenF := false, false
	for i := 0; i < 50; i++ {
		if g.Make(r, 1).(bool) {
			seenT = true
		} else {
			seenF = true
		}
	}
	if !seenT || !seenF {
		fail(t, "bool not both values")
	}
	if c := g.Shrink(true); len(c) != 1 || c[0] != false {
		fail(t, "true -> false")
	}
	if g.Shrink(false) != nil {
		fail(t, "false must not shrink")
	}
}

func TestOneOf(t *testing.T) {
	g := OneOf("x", "y", "z")
	r := NewRand(8)
	seen := map[string]bool{}
	for i := 0; i < 100; i++ {
		seen[g.Make(r, 1).(string)] = true
	}
	if len(seen) != 3 {
		fail(t, "oneof coverage %v", seen)
	}
	if c := g.Shrink("z"); len(c) != 1 || c[0] != "x" {
		fail(t, "shrink z -> x")
	}
	if g.Shrink("x") != nil || g.Shrink("nope") != nil {
		fail(t, "first/unknown must not shrink")
	}
}

func TestString(t *testing.T) {
	g := String(8)
	r := NewRand(11)
	maxSeen := 0
	for i := 0; i < 300; i++ {
		s := g.Make(r, 30).(string)
		if len(s) > 8 {
			fail(t, "too long: %q", s)
		}
		if len(s) > maxSeen {
			maxSeen = len(s)
		}
	}
	if maxSeen < 6 {
		fail(t, "never got long strings (%d)", maxSeen)
	}
	if s := g.Make(NewRand(1), 0).(string); s != "" {
		fail(t, "size 0 must give empty string, got %q", s)
	}
	c := g.Shrink("bc")
	// "", "b", "c", "c"(drop 0), "b"(drop 1), "ac", "ba"
	if c[0] != "" || len(c) != 7 {
		fail(t, "string shrink: %s", Show(c))
	}
	if len(g.Shrink("")) != 0 {
		fail(t, "empty must not shrink")
	}
	if len(g.Shrink("a")) != 1 { // only ""
		fail(t, "\"a\" should only shrink to empty: %s", Show(g.Shrink("a")))
	}
}

func TestAddress(t *testing.T) {
	g := Address()
	r := NewRand(4)
	seen := map[address]bool{}
	for i := 0; i < 200; i++ {
		a := g.Make(r, 5).(address)
		if !a.IsValid() {
			fail(t, "invalid address %s", string(a))
		}
		seen[a] = true
	}
	if len(seen) != addrPool {
		fail(t, "pool coverage: %d", len(seen))
	}
	if AddressN(0) == AddressN(1) {
		fail(t, "pool addresses must differ")
	}
	if c := g.Shrink(AddressN(3)); len(c) != 1 || c[0] != AddressN(0) {
		fail(t, "address shrink")
	}
	if g.Shrink(AddressN(0)) != nil {
		fail(t, "addr0 is minimal")
	}
	if Show(AddressN(2)) != "addr2" {
		fail(t, "Show address: %s", Show(AddressN(2)))
	}
}

func TestSliceOf(t *testing.T) {
	g := SliceOf(Int(0, 9), 6)
	r := NewRand(6)
	for i := 0; i < 100; i++ {
		xs := g.Make(r, 30).([]any)
		if len(xs) > 6 {
			fail(t, "too long %d", len(xs))
		}
	}
	c := g.Shrink([]any{3, 4})
	// first candidate: empty; next: halves
	if len(c[0].([]any)) != 0 {
		fail(t, "first shrink must be empty")
	}
	sawElem := false
	for _, x := range c {
		if Show(x) == "[0, 4]" || Show(x) == "[3, 0]" {
			sawElem = true
		}
	}
	if !sawElem {
		fail(t, "element shrink missing: %s", Show(c))
	}
	if len(g.Shrink([]any{})) != 0 {
		fail(t, "empty slice is minimal")
	}
	// shrinking must not mutate the original
	orig := []any{5, 6, 7}
	g.Shrink(orig)
	if Show(orig) != "[5, 6, 7]" {
		fail(t, "original mutated: %s", Show(orig))
	}
}

func TestZip(t *testing.T) {
	g := Zip(Int(0, 10), Bool())
	v := g.Make(NewRand(1), 5).([]any)
	if len(v) != 2 {
		fail(t, "tuple len")
	}
	c := g.Shrink([]any{10, true})
	// int candidates (4: 0, 5, 8, 9) + bool candidate (1), interleaved
	if len(c) != 5 {
		fail(t, "tuple shrink count %d: %s", len(c), Show(c))
	}
	// gen without shrinker is skipped, not a crash
	z := Zip(Gen{Name: "fixed", Make: func(r *Rand, s int) any { return 1 }})
	if len(z.Shrink([]any{1})) != 0 {
		fail(t, "no shrinker -> no candidates")
	}
}

func TestMakeIsDeterministic(t *testing.T) {
	g := SliceOf(Zip(Int(-50, 50), String(5), Address()), 8)
	if Show(mk(g, 99, 20)) != Show(mk(g, 99, 20)) {
		fail(t, "same seed, different value")
	}
	if Show(mk(g, 99, 20)) == Show(mk(g, 100, 20)) {
		fail(t, "different seeds, same value (unlikely)")
	}
}

// ---- Check / shrinking ----

func TestCheckPasses(t *testing.T) {
	res := Check([]Gen{Int(0, 100), Int(0, 100)}, func(a []any) error {
		if ArgInt(a, 0)+ArgInt(a, 1) != ArgInt(a, 1)+ArgInt(a, 0) {
			return errors.New("not commutative")
		}
		return nil
	}, Config{Runs: 50})
	if !res.Passed || res.Runs != 50 {
		fail(t, "should pass: %s", res.Report())
	}
	if !strings.HasPrefix(res.Report(), "OK: 50 cases") {
		fail(t, "report: %s", res.Report())
	}
}

func TestDefaultRuns(t *testing.T) {
	res := Check([]Gen{Bool()}, func(a []any) error { return nil }, Config{})
	if res.Runs != 100 {
		fail(t, "default runs = %d", res.Runs)
	}
}

func TestShrinkInt(t *testing.T) {
	// fails for any x >= 17: minimal counterexample is exactly 17
	res := Check([]Gen{Int(0, 1000)}, func(a []any) error {
		if ArgInt(a, 0) >= 17 {
			return errors.New("too big")
		}
		return nil
	}, Config{Runs: 200})
	if res.Passed {
		fail(t, "should fail")
	}
	if ArgInt(res.Shrunk, 0) != 17 {
		fail(t, "shrunk to %s, want 17", Show(res.Shrunk))
	}
	if res.Steps == 0 || res.Tried < res.Steps {
		fail(t, "step accounting off: %d/%d", res.Steps, res.Tried)
	}
}

func TestShrinkNegative(t *testing.T) {
	res := Check([]Gen{Int(-1000, 1000)}, func(a []any) error {
		if ArgInt(a, 0) <= -5 {
			return errors.New("too small")
		}
		return nil
	}, Config{Runs: 200})
	if res.Passed || ArgInt(res.Shrunk, 0) != -5 {
		fail(t, "want -5: %s", res.Report())
	}
}

func TestShrinkSlice(t *testing.T) {
	// fails whenever the slice contains a value >= 10: minimal is [10]
	res := Check([]Gen{SliceOf(Int(0, 100), 20)}, func(a []any) error {
		for _, v := range ArgList(a, 0) {
			if v.(int) >= 10 {
				return errors.New("found big element")
			}
		}
		return nil
	}, Config{Runs: 200})
	if res.Passed {
		fail(t, "should fail")
	}
	if Show(res.Shrunk) != "[[10]]" {
		fail(t, "shrunk to %s, want [[10]]", Show(res.Shrunk))
	}
}

func TestShrinkTwoArgs(t *testing.T) {
	// fails when a+b > 50: minimal has one arg at 0 and other at 51, or a split;
	// either way the sum is exactly 51.
	res := Check([]Gen{Int(0, 100), Int(0, 100)}, func(a []any) error {
		if ArgInt(a, 0)+ArgInt(a, 1) > 50 {
			return errors.New("sum too big")
		}
		return nil
	}, Config{Runs: 200})
	if res.Passed || ArgInt(res.Shrunk, 0)+ArgInt(res.Shrunk, 1) != 51 {
		fail(t, "want sum 51: %s", res.Report())
	}
}

func TestShrinkString(t *testing.T) {
	// fails for any string containing 'z' ... alphabet has z, so minimal is "z"
	res := Check([]Gen{String(30)}, func(a []any) error {
		if strings.Contains(ArgString(a, 0), "z") {
			return errors.New("has z")
		}
		return nil
	}, Config{Runs: 300})
	if res.Passed || ArgString(res.Shrunk, 0) != "z" {
		fail(t, "want \"z\": %s", res.Report())
	}
}

func TestPanicCountsAsFailure(t *testing.T) {
	res := Check([]Gen{Int(0, 10)}, func(a []any) error {
		if ArgInt(a, 0) > 3 {
			var m map[string]int
			m["boom"] = 1 // nil map write panics
		}
		return nil
	}, Config{Runs: 100})
	if res.Passed {
		fail(t, "panic must fail the property")
	}
	if ArgInt(res.Shrunk, 0) != 4 {
		fail(t, "shrunk %s want 4", Show(res.Shrunk))
	}
	if !strings.HasPrefix(res.Err, "panic:") {
		fail(t, "err = %q", res.Err)
	}
}

func TestSeedDeterminismAndReplay(t *testing.T) {
	gens := []Gen{Int(0, 1000)}
	prop := func(a []any) error {
		if ArgInt(a, 0) > 500 {
			return errors.New("big")
		}
		return nil
	}
	r1 := Check(gens, prop, Config{Seed: 5, Runs: 100})
	r2 := Check(gens, prop, Config{Seed: 5, Runs: 100})
	if r1.Report() != r2.Report() {
		fail(t, "not deterministic:\n%s\n%s", r1.Report(), r2.Report())
	}
	// replaying just the failing seed reproduces the same original input
	r3 := Check(gens, prop, Config{Seed: r1.Seed, Size: r1.Size, Runs: 1})
	if r3.Passed || Show(r3.Original) != Show(r1.Original) {
		fail(t, "replay mismatch: %s vs %s", Show(r3.Original), Show(r1.Original))
	}
}

func TestShrinkBudget(t *testing.T) {
	res := Check([]Gen{Int(0, 100000)}, func(a []any) error {
		if ArgInt(a, 0) >= 3 {
			return errors.New("x")
		}
		return nil
	}, Config{Runs: 100, MaxShrinks: 2})
	if res.Passed || res.Tried > 2 {
		fail(t, "budget ignored: tried %d", res.Tried)
	}
}

func TestShrinkKeepsFailing(t *testing.T) {
	// the shrunk value must itself fail the property, and the message must
	// be the one for the shrunk value.
	prop := func(a []any) error {
		if x := ArgInt(a, 0); x > 9 {
			return errors.New("value " + itoa(x))
		}
		return nil
	}
	res := Check([]Gen{Int(0, 500)}, prop, Config{Runs: 100})
	if prop(res.Shrunk) == nil || res.Err != "value 10" {
		fail(t, "bad shrunk: %s", res.Report())
	}
}

func TestReportFormat(t *testing.T) {
	res := Check([]Gen{Int(0, 100)}, func(a []any) error {
		if ArgInt(a, 0) > 5 {
			return errors.New("nope")
		}
		return nil
	}, Config{Runs: 50})
	rep := res.Report()
	for _, want := range []string{"FAILED after", "original:", "shrunk:   [6]", "because:  nope", "replay:"} {
		if !strings.Contains(rep, want) {
			fail(t, "report missing %q:\n%s", want, rep)
		}
	}
}

type fakeT struct{ msgs []string }

func (f *fakeT) Errorf(format string, args ...any) { f.msgs = append(f.msgs, format) }

func TestRunReportsToT(t *testing.T) {
	ft := &fakeT{}
	Run(ft, []Gen{Bool()}, func(a []any) error { return nil }, Config{})
	if len(ft.msgs) != 0 {
		fail(t, "passing property must not report")
	}
	Run(ft, []Gen{Bool()}, func(a []any) error { return errors.New("always") }, Config{})
	if len(ft.msgs) != 1 {
		fail(t, "failing property must report once")
	}
}

func TestShow(t *testing.T) {
	cases := map[string]any{
		"nil":      nil,
		`"hi"`:     "hi",
		"-3":       -3,
		"true":     true,
		"[1, [2]]": []any{1, []any{2}},
		"boom":     errors.New("boom"),
		"?":        3.5,
	}
	for want, v := range cases {
		if got := Show(v); got != want {
			fail(t, "Show(%v) = %s want %s", v, got, want)
		}
	}
}

func TestAccessors(t *testing.T) {
	a := []any{4, true, "s", AddressN(1), []any{1}}
	if ArgInt(a, 0) != 4 || !ArgBool(a, 1) || ArgString(a, 2) != "s" || ArgAddress(a, 3) != AddressN(1) || len(ArgList(a, 4)) != 1 {
		fail(t, "accessors")
	}
}

// ---- shrinker quality and replay ----

func shrinksExactly(t *testing.T, hi, lim int) {
	res := Check([]Gen{Int(0, hi)}, func(a []any) error {
		if ArgInt(a, 0) >= lim {
			return errors.New("big")
		}
		return nil
	}, Config{Runs: 300})
	if res.Passed || ArgInt(res.Shrunk, 0) != lim {
		fail(t, "want exactly %d: %s", lim, res.Report())
	}
	if res.Tried > 1000 {
		fail(t, "binary search should need few tries, used %d", res.Tried)
	}
}

func TestShrinkBoundaryLargeRange(t *testing.T) {
	shrinksExactly(t, 1000000, 5000)
	shrinksExactly(t, 1000000000, 77777777)
}

func TestShrinkSumMinimal(t *testing.T) {
	res := Check([]Gen{Int(0, 100000), Int(0, 100000)}, func(a []any) error {
		if ArgInt(a, 0)+ArgInt(a, 1) >= 1000 {
			return errors.New("sum")
		}
		return nil
	}, Config{Runs: 100})
	if res.Passed || ArgInt(res.Shrunk, 0)+ArgInt(res.Shrunk, 1) != 1000 {
		fail(t, "want sum 1000: %s", res.Report())
	}
}

func TestShrinkSliceChunks(t *testing.T) {
	// fails when the list holds a value >= 50: minimal is [50]
	res := Check([]Gen{SliceOf(Int(0, 1000), 40)}, func(a []any) error {
		for _, v := range ArgList(a, 0) {
			if v.(int) >= 50 {
				return errors.New("has big")
			}
		}
		return nil
	}, Config{Runs: 200})
	if res.Passed || Show(res.Shrunk) != "[[50]]" {
		fail(t, "want [[50]]: %s", res.Report())
	}
}

func TestReplayReproduces(t *testing.T) {
	gens := []Gen{SliceOf(Int(0, 100), 30)}
	prop := func(a []any) error {
		if len(ArgList(a, 0)) >= 6 {
			return errors.New("long")
		}
		return nil
	}
	for seed := uint64(0); seed < 20; seed++ {
		r := Check(gens, prop, Config{Seed: seed, Runs: 100})
		if r.Passed {
			continue
		}
		again := Check(gens, prop, Config{Seed: r.Seed, Size: r.Size, Runs: 1})
		if again.Passed || Show(again.Original) != Show(r.Original) {
			fail(t, "replay did not reproduce seed %d: %s", seed, r.Report())
		}
		want := "Config{Seed: " + itoa(int(r.Seed)) + ", Size: " + itoa(r.Size) + ", Runs: 1}"
		if !strings.Contains(r.Report(), want) {
			fail(t, "report lacks %q: %s", want, r.Report())
		}
	}
}

func TestTypedProps(t *testing.T) {
	res := Check([]Gen{Int(0, 1000), Int(0, 1000)}, PropInt2(func(a, b int) error {
		if a+b >= 10 {
			return errors.New("sum")
		}
		return nil
	}), Config{Runs: 100})
	if res.Passed || ArgInt(res.Shrunk, 0)+ArgInt(res.Shrunk, 1) != 10 {
		fail(t, "typed prop: %s", res.Report())
	}
	ok := Check([]Gen{String(8)}, PropString(func(s string) error {
		if len(s) > 8 {
			return errors.New("long")
		}
		return nil
	}), Config{})
	if !ok.Passed {
		fail(t, "Prop1: %s", ok.Report())
	}
}

// ---- stateful ----

type counter struct{ real, model int }

func counterMachine(bug bool) Machine {
	return Machine{
		Init: func() any { return &counter{} },
		Cmds: []Cmd{
			{Name: "add", Arg: Int(0, 100), Run: func(s any, a any) error {
				c := s.(*counter)
				c.model += a.(int)
				c.real += a.(int)
				return nil
			}},
			{Name: "reset", Run: func(s any, a any) error {
				c := s.(*counter)
				c.model = 0
				if !bug {
					c.real = 0
				}
				return nil
			}},
		},
		Invariant: func(s any) error {
			c := s.(*counter)
			if c.real != c.model {
				return errors.New("real " + itoa(c.real) + " != model " + itoa(c.model))
			}
			return nil
		},
	}
}

func TestMachineHolds(t *testing.T) {
	if res := CheckMachine(counterMachine(false), Config{Runs: 100}); !res.Passed {
		fail(t, "good machine failed: %s", res.Report())
	}
}

func TestMachineShrinksSequence(t *testing.T) {
	res := CheckMachine(counterMachine(true), Config{Runs: 200})
	if res.Passed {
		fail(t, "bug not found")
	}
	// minimal: add(1) then reset()
	if Show(res.Shrunk) != "[[add(1), reset()]]" {
		fail(t, "want [[add(1), reset()]]: %s", res.Report())
	}
	again := Check([]Gen{SliceOf(counterMachine(true).stepGen(), 20)}, counterMachine(true).prop(),
		Config{Seed: res.Seed, Size: res.Size, Runs: 1})
	if again.Passed {
		fail(t, "replay did not fail")
	}
}

// ---- Coin, Map, Filter ----

func TestCoinGen(t *testing.T) {
	g := Ugnot(1000)
	r := NewRand(3)
	for i := 0; i < 100; i++ {
		c := g.Make(r, 10).(chain.Coin)
		if c.Denom != "ugnot" || c.Amount < 0 || c.Amount > 1000 {
			fail(t, "bad coin %s", c.String())
		}
	}
	// property "no coin is worth 500 or more" shrinks to exactly 500ugnot
	res := Check([]Gen{g}, func(a []any) error {
		if ArgCoin(a, 0).Amount >= 500 {
			return errors.New("big coin")
		}
		return nil
	}, Config{Seed: 1, Runs: 200})
	if res.Passed || Show(res.Shrunk) != "[500ugnot]" {
		fail(t, "want [500ugnot]: %s", res.Report())
	}
}

func TestMapShrinksThroughInverse(t *testing.T) {
	even := Map(Int(0, 1000), func(v any) any { return v.(int) * 2 }, func(v any) any { return v.(int) / 2 })
	res := Check([]Gen{even}, PropInt(func(x int) error {
		if x%2 != 0 || x >= 100 {
			return errors.New("too big")
		}
		return nil
	}), Config{Seed: 1, Runs: 200})
	if res.Passed || Show(res.Shrunk) != "[100]" {
		fail(t, "want [100]: %s", res.Report())
	}
	if noInv := Map(Int(0, 9), func(v any) any { return v }, nil); noInv.Shrink != nil {
		fail(t, "Map without inverse must not shrink")
	}
}

func TestFilterKeepsPredicate(t *testing.T) {
	odd := Filter(Int(0, 1000), func(v any) bool { return v.(int)%2 == 1 })
	res := Check([]Gen{odd}, PropInt(func(x int) error {
		if x%2 == 0 {
			return errors.New("even value leaked through Filter")
		}
		if x >= 100 {
			return errors.New("big")
		}
		return nil
	}), Config{Seed: 1, Runs: 300})
	// Filter drops shrink candidates that fail the predicate, so it may stop
	// at a local minimum (105 here, not 101); it must still be odd and >= 100.
	if res.Passed || strings.Contains(res.Err, "leaked") {
		fail(t, "want a failing odd value: %s", res.Report())
	}
	if x := res.Shrunk[0].(int); x%2 != 1 || x < 100 || x > 110 {
		fail(t, "shrunk to %d", x)
	}
}
