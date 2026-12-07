package brinehunt

import (
	"errors"
	"testing"

	"gno.land/p/brine/v0"
)

// finding runs a property that is KNOWN to fail upstream. The test passes
// when Brine still finds the bug and shrinks it to wantShrunk; it fails (so
// you notice and delete it) once the upstream package is fixed. The shrunk
// report is logged: run with -v to read it.
func finding(t *testing.T, name, wantShrunk string, gens []brine.Gen, prop brine.Prop) {
	t.Helper()
	res := brine.Check(gens, prop, brine.Config{Seed: 1, Runs: 2000, MaxSize: 64})
	if res.Passed {
		t.Errorf("%s: no longer fails, upstream may be fixed", name)
		return
	}
	if got := brine.Show(res.Shrunk); wantShrunk != "" && got != wantShrunk {
		t.Errorf("%s: shrunk to %s, want %s", name, got, wantShrunk)
	}
	t.Logf("%s: %s", name, res.Report())
}

func report(t *testing.T, name string, gens []brine.Gen, prop brine.Prop) {
	t.Helper()
	res := brine.Check(gens, prop, brine.Config{Seed: 1, Runs: 2000, MaxSize: 64})
	if !res.Passed {
		t.Errorf("%s:\n%s", name, res.Report())
	}
}

func eq(what string, got, want string) error {
	if got != want {
		return errors.New(what + ": got " + got + ", want " + want)
	}
	return nil
}

