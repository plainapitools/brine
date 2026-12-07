package brinehunt

import (
	"errors"
	"strconv"
	"testing"

	"gno.land/p/brine/v0"
	"gno.land/p/nt/grc20/v0"
)

// grc20 ledger vs a plain-map model. The model follows the documented rules:
// balances never negative, supply == sum of balances, transfers to self are
// rejected, allowance is spent by TransferFrom, zero balances are not "known".
type tokState struct {
	tok   *grc20.Token
	led   *grc20.PrivateLedger
	bal   map[int]int64
	allow map[int]int64 // owner*10+spender
	supply int64
}

func newTok(cur realm) (tok *grc20.Token, led *grc20.PrivateLedger) {
	func(cur realm) {
		tok, led = grc20.NewToken("Brine", "BRN", 6, 1, cur)
	}(cross(cur))
	return
}

func grc20Machine(cur realm, strictKnown bool) brine.Machine {
	who := brine.Int(0, 3)
	amt := brine.Int(0, 50)
	a := func(i int) address { return brine.AddressN(i) }
	okErr := func(got error, ok bool, what string) error {
		if (got == nil) != ok {
			if got == nil {
				return errors.New(what + " succeeded but the model says it must fail")
			}
			return errors.New(what + " failed (" + got.Error() + ") but the model says it must succeed")
		}
		return nil
	}
	return brine.Machine{
		Init: func() any {
			tok, led := newTok(cur)
			return &tokState{tok: tok, led: led, bal: map[int]int64{}, allow: map[int]int64{}}
		},
		Cmds: []brine.Cmd{
			{Name: "mint", Arg: brine.Zip(who, amt), Run: func(st any, x any) error {
				s, p := st.(*tokState), x.([]any)
				w, n := p[0].(int), int64(p[1].(int))
				err := s.led.Mint(a(w), n)
				if err == nil {
					s.bal[w] += n
					s.supply += n
				}
				return okErr(err, true, "Mint")
			}},
			{Name: "burn", Arg: brine.Zip(who, amt), Run: func(st any, x any) error {
				s, p := st.(*tokState), x.([]any)
				w, n := p[0].(int), int64(p[1].(int))
				ok := s.bal[w] >= n
				err := s.led.Burn(a(w), n)
				if err == nil {
					s.bal[w] -= n
					s.supply -= n
				}
				return okErr(err, ok, "Burn")
			}},
			{Name: "transfer", Arg: brine.Zip(who, who, amt), Run: func(st any, x any) error {
				s, p := st.(*tokState), x.([]any)
				f, t, n := p[0].(int), p[1].(int), int64(p[2].(int))
				ok := f != t && s.bal[f] >= n
				err := s.led.Transfer(a(f), a(t), n)
				if err == nil {
					s.bal[f] -= n
					s.bal[t] += n
				}
				return okErr(err, ok, "Transfer")
			}},
			{Name: "approve", Arg: brine.Zip(who, who, amt), Run: func(st any, x any) error {
				s, p := st.(*tokState), x.([]any)
				o, sp, n := p[0].(int), p[1].(int), int64(p[2].(int))
				err := s.led.Approve(a(o), a(sp), n)
				if err == nil {
					s.allow[o*10+sp] = n
				}
				return okErr(err, true, "Approve")
			}},
			{Name: "transferFrom", Arg: brine.Zip(who, who, who, amt), Run: func(st any, x any) error {
				s, p := st.(*tokState), x.([]any)
				o, sp, t, n := p[0].(int), p[1].(int), p[2].(int), int64(p[3].(int))
				ok := o != t && s.bal[o] >= n && (n == 0 || s.allow[o*10+sp] >= n)
				err := s.led.TransferFrom(a(o), a(sp), a(t), n)
				if err == nil {
					s.bal[o] -= n
					s.bal[t] += n
					if n > 0 {
						s.allow[o*10+sp] -= n
					}
				}
				return okErr(err, ok, "TransferFrom")
			}},
		},
		Invariant: func(st any) error {
			s := st.(*tokState)
			var sum int64
			known := 0
			for w := 0; w < 4; w++ {
				if got := s.tok.BalanceOf(a(w)); got != s.bal[w] {
					return errors.New("BalanceOf(addr" + itoa2(w) + ") = " + i64s(got) + ", model " + i64s(s.bal[w]))
				}
				sum += s.bal[w]
				if s.bal[w] > 0 {
					known++
				}
				for sp := 0; sp < 4; sp++ {
					if got := s.tok.Allowance(a(w), a(sp)); got != s.allow[w*10+sp] {
						return errors.New("Allowance(" + itoa2(w) + "," + itoa2(sp) + ") = " + i64s(got) + ", model " + i64s(s.allow[w*10+sp]))
					}
				}
			}
			if s.tok.TotalSupply() != sum {
				return errors.New("TotalSupply " + i64s(s.tok.TotalSupply()) + " != sum of balances " + i64s(sum))
			}
			if strictKnown && s.tok.KnownAccounts() != known {
				return errors.New("KnownAccounts = " + strconv.Itoa(s.tok.KnownAccounts()) + ", but only " + strconv.Itoa(known) + " accounts hold tokens")
			}
			return nil
		},
		MaxCmds: 25,
	}
}

func i64s(n int64) string { return strconv.FormatInt(n, 10) }

func TestGRC20Model(cur realm, t *testing.T) {
	for seed := uint64(1); seed <= 20; seed++ {
		res := brine.CheckMachine(grc20Machine(cur, false), brine.Config{Seed: seed * 1000, Runs: 100, MaxSize: 40})
		if !res.Passed {
			t.Errorf("%s", res.Report())
			return
		}
	}
}

// Zero-value Transfer/TransferFrom/Mint create a ledger entry with balance 0
// for the receiver, while spending down to 0 deletes the sender's entry, so
// KnownAccounts depends on history, not on who holds tokens.
func TestFindingGRC20ZeroAccounts(cur realm, t *testing.T) {
	res := brine.CheckMachine(grc20Machine(cur, true), brine.Config{Seed: 1, Runs: 100, MaxSize: 40})
	if res.Passed {
		t.Errorf("expected KnownAccounts inconsistency, upstream may be fixed")
		return
	}
	t.Logf("%s", res.Report())
}
