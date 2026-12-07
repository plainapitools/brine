package brinedemo

import (
	"strings"
	"testing"

	"gno.land/p/brine/v0"
)

func TestBrineFindsPlantedBug(t *testing.T) {
	res := Run(true, 1, 200)
	if res.Passed {
		t.Fatal("Brine should have found the planted bug")
	}
	// minimal counterexample: ONE step, a self-transfer of 1 token
	if got := brine.Show(res.Shrunk); got != "[[transfer([addr0, addr0, 1])]]" {
		t.Fatalf("shrunk to %s", got)
	}
}

func TestFixedLedgerHolds(t *testing.T) {
	for seed := uint64(1); seed <= 5; seed++ {
		if res := Run(false, seed, 200); !res.Passed {
			t.Fatal(res.Report())
		}
	}
}

func TestBugFoundForManySeeds(t *testing.T) {
	for seed := uint64(1); seed <= 40; seed++ {
		res := Run(true, seed, renderRuns)
		if res.Passed || brine.Show(res.Shrunk) != "[[transfer([addr0, addr0, 1])]]" {
			t.Fatalf("seed %d: %s", seed, res.Report())
		}
	}
}

func TestLedgerBasics(t *testing.T) {
	a, b := brine.AddressN(0), brine.AddressN(1)
	l := NewLedger(a, 10)
	if l.Transfer(a, b, 11) == nil || l.Transfer(a, b, 0) == nil {
		t.Fatal("invalid transfers must fail")
	}
	if err := l.Transfer(a, b, 4); err != nil || l.BalanceOf(a) != 6 || l.BalanceOf(b) != 4 {
		t.Fatal("transfer")
	}
	l.TransferBuggy(a, a, 3)
	if l.Total() == l.Supply {
		t.Fatal("planted bug should mint on self-transfer")
	}
}

func TestRender(t *testing.T) {
	out := Render("")
	for _, want := range []string{"# Brine", "Buggy ledger", "[[transfer([addr0, addr0, 1])]]", "PASS: 40 random cases", "Shrink trace", "| start |"} {
		if !strings.Contains(out, want) {
			t.Fatalf("render missing %q:\n%s", want, out)
		}
	}
	if !strings.Contains(Render("7"), "Seed 7") {
		t.Fatal("seed path ignored")
	}
}

func TestTraceEndsAtShrunk(t *testing.T) {
	res := Run(true, 1, renderRuns)
	if len(res.Trace) != res.Steps || brine.Show(res.Trace[len(res.Trace)-1]) != brine.Show(res.Shrunk) {
		t.Fatalf("trace %d steps vs %d", len(res.Trace), res.Steps)
	}
	if Render("") != page(1) {
		t.Fatal("cached page differs from live page")
	}
}
