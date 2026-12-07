package brinehunt

import (
	"errors"
	"testing"

	"gno.land/p/brine/v0"
	"gno.land/p/nt/grc20/v0"
)

// This is the README example: a stateful test of the real grc20 token.
type tokenModel struct {
	tok *grc20.Token
	led *grc20.PrivateLedger
	bal [3]int64 // the model: what each of addr0..addr2 should hold
}

func TestReadmeGRC20Machine(cur realm, t *testing.T) {
	addr := brine.AddressN
	m := brine.Machine{
		Init: func() any {
			tok, led := newTok(cur)
			led.Mint(addr(0), 100)
			return &tokenModel{tok, led, [3]int64{100, 0, 0}}
		},
		Cmds: []brine.Cmd{{
			Name: "transfer",
			Arg:  brine.Zip(brine.Int(0, 2), brine.Int(0, 2), brine.Amount(120)),
			Run: func(state, arg any) error {
				s, a := state.(*tokenModel), arg.([]any)
				from, to, n := brine.ArgInt(a, 0), brine.ArgInt(a, 1), int64(brine.ArgInt(a, 2))
				if s.led.Transfer(addr(from), addr(to), n) == nil { // success: update the model
					s.bal[from] -= n
					s.bal[to] += n
				}
				return nil
			},
		}},
		Invariant: func(state any) error {
			s := state.(*tokenModel)
			for i, want := range s.bal {
				if got := s.tok.BalanceOf(addr(i)); got != want {
					return errors.New("balance of addr" + itoa2(i) + " is " + i64s(got) + ", model says " + i64s(want))
				}
			}
			if s.tok.TotalSupply() != 100 {
				return errors.New("supply changed")
			}
			return nil
		},
	}
	brine.RunMachine(t, m, brine.Config{Runs: 200})
}
