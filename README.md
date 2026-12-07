# Brine

Property-based testing for Gno. Describe what must always be true, and Brine
hunts for inputs that break it, then **shrinks** the failure to the smallest
case that still breaks. It runs inside plain `gno test`.

## Why

Gno realms hold money and state, and a unit test only checks the cases you
thought of. Go has `testing/quick` and fuzzing; the Gno `examples/` tree has
no property-testing package (checked: no QuickCheck-style library, and the
`testing` fuzz helper is not a generator/shrinker kit). Brine fills that gap.

## Demo video

https://youtu.be/kg1FArFdlXs (82 s)

## Live on the Gno testnet (onyx-1)

- Package: `gno.land/p/g17hq5aqqkt0lf2prx2x0lcy9zljg3v6rvm583l0/brine/v0` (addpkg tx `BZQRTsC5Ldo1g5u0chW8aGTy9cE9vRl/PDj4cJx4Jds=`)
- Demo realm: `gno.land/r/g17hq5aqqkt0lf2prx2x0lcy9zljg3v6rvm583l0/brinedemo` (addpkg tx `VILDEjqYZUOE2NUU4/wceEj2oA0ImTkxqunsvOzs29U=`)
- Open it: https://onyx.testnets.gno.land/r/g17hq5aqqkt0lf2prx2x0lcy9zljg3v6rvm583l0/brinedemo

The realm runs a property against a token ledger with a planted bug and prints
the shrunk counterexample. The quick start below uses the short path
`gno.land/p/brine/v0`; on onyx-1 import the deployed path above.

## Quick start

Put this in any `*_test.gno` file (checked: it runs verbatim under `gno test`):

```go
package mypkg

import (
	"errors"
	"testing"

	"gno.land/p/brine/v0"
)

func TestAddCommutes(t *testing.T) {
	brine.Run(t,
		[]brine.Gen{brine.Int(-1000, 1000), brine.Int(-1000, 1000)},
		func(a []any) error {
			x, y := brine.ArgInt(a, 0), brine.ArgInt(a, 1)
			if x+y != y+x {
				return errors.New("not commutative")
			}
			return nil
		},
		brine.Config{Seed: 1, Runs: 200})
}
```

A property gets one value per generator and returns `nil` (holds) or an error
(broken). A panic counts as broken too.

When a property breaks, Brine prints the shrunk case and a replay line. For
"fail when `n >= 5000`" over `brine.Int(0, 1000000)` it prints:

```
FAILED after 6 cases (seed 6)
  original: [634259]
  shrunk:   [5000]  (15 shrink steps, 95 tried)
  because:  too big
  replay:   brine.Config{Seed: 6, Size: 2, Runs: 1}
```

To use the deployed package from your own code, import
`gno.land/p/g17hq5aqqkt0lf2prx2x0lcy9zljg3v6rvm583l0/brine/v0`. In this repo
the same package is `gno.land/p/brine/v0`.

## Generators

| Generator | Produces | Shrinks to |
|---|---|---|
| `Int(lo, hi)` | int, edges hit often | binary search toward 0 (or nearest bound) |
| `Amount(max)` | token amount `0..max` | 0 |
| `Uint64()` | full-range uint64, edges often | 0 |
| `Bool()` | bool | false |
| `OneOf(a, b, ...)` | one fixed choice | first choice |
| `String(maxLen)` | short strings | "" / fewer chars |
| `Coin(denom, max)`, `Ugnot(max)` | `chain.Coin` (read with `ArgCoin`) | amount to 0 |
| `Address()` | one of 5 valid addresses (`AddressN(i)`) | addr0 |
| `SliceOf(g, maxLen)` | `[]any` | empty, chunks removed (half, quarter, ...), simpler items |
| `Zip(g1, g2, ...)` | `[]any` tuple (a struct of values) | each part independently |
| `Map(g, f, inv)` | `f` applied to `g`'s values | via `inv` (the inverse of `f`; `nil` = no shrinking) |
| `Filter(g, keep)` | only values where `keep` is true | candidates that fail `keep` are dropped (can stop at a local minimum; prefer `Map` for sparse predicates) |

Make your own: a `Gen` is just `Make` and `Shrink` functions.

Everything is deterministic: run `i` uses seed `Config.Seed + i`, so the
failure report prints a one-line replay (`Config{Seed, Size, Runs: 1}`, tested
to fail again). Same seed, same result, on any machine.

## Demo: finding a planted bug

`r/brinedemo` is a small token ledger with a bug in `TransferBuggy`
(read both balances, then write both; a self-transfer mints tokens). The
property is "total balances never change". Brine output:

```
FAILED after 26 cases (seed 26)
  original: [[[addr2, addr2, 1], [addr0, addr0, 1], [addr0, addr1, 2], [addr3, addr0, 2]]]
  shrunk:   [[[addr0, addr0, 1]]]  (2 shrink steps, ...)
  because:  after op 1: total is 101, supply is 100
```

One self-transfer of one token: that is the bug, with the noise removed. The
realm's `Render()` runs this (buggy ledger vs fixed ledger) and shows the
shrunk counterexample in gnoweb, plus a **shrink trace**: every accepted step
from the first failing input down to the minimal one (`Result.Trace`).
`/r/brinedemo:7` reruns with seed 7. The default page (seed 1) is precomputed and
stored as a constant (a test checks it matches a live run), so viewing it
costs almost no gas; other seeds run live.

## Found in real gno.land code

Brine was pointed at packages in the gno `examples/` tree (uint256, diff,
ufmt, seqid, avl, bptree, grc20, and more). Each failure was shrunk to a
minimal repro:

1. `ufmt.Sprintf("%x", []byte{...})` prints "(unhandled)" although the docs
   promise it works (doc mismatch). Filed: gnolang/gno#6583.
2. Minor: a zero-amount grc20 transfer adds a phantom known account. Filed: gnolang/gno#6584.

Three more findings, in packages that gno.land mainnet genesis is built from,
were reported privately to the Gno security team on 2026-12-07, as its
security policy asks. Details will be added here once fixes are deployed.

Verified at gno master 4c8ca191 (2026-12-04). Details, expected vs actual, and
the tests to rerun them: [FINDINGS.md](FINDINGS.md) (tests in
[p/brinehunt](p/brinehunt)).

## Stateful tests

Describe commands and an invariant; Brine generates command sequences, runs
them, and shrinks a failing sequence to the shortest one.

```go
m := brine.Machine{
	Init: func() any { return NewLedger(owner, 100) },
	Cmds: []brine.Cmd{{
		Name: "transfer",
		Arg:  brine.Zip(brine.Address(), brine.Address(), brine.Amount(120)),
		Run: func(state, arg any) error { /* apply to system and model */ return nil },
	}},
	Invariant: func(state any) error { /* compare system with model */ return nil },
}
brine.RunMachine(t, m, brine.Config{Runs: 200})
// step 1 transfer([addr0, addr0, 1]): total is 101, supply is 100
```

### Example: the real grc20 token vs a model

A ledger test in about 40 lines. The model is three numbers; Brine generates
transfer sequences (including self-transfers and overdrafts) and compares the
real `grc20` token with the model after every step. Full source:
[p/brinehunt/example_grc20_test.gno](p/brinehunt/example_grc20_test.gno).

```go
m := brine.Machine{
	Init: func() any {
		tok, led := newToken(cur) // grc20.NewToken(...), plus led.Mint(addr0, 100)
		return &tokenModel{tok, led, [3]int64{100, 0, 0}}
	},
	Cmds: []brine.Cmd{{
		Name: "transfer",
		Arg:  brine.Zip(brine.Int(0, 2), brine.Int(0, 2), brine.Amount(120)),
		Run: func(state, arg any) error {
			s, a := state.(*tokenModel), arg.([]any)
			from, to, n := brine.ArgInt(a, 0), brine.ArgInt(a, 1), int64(brine.ArgInt(a, 2))
			if s.led.Transfer(addr(from), addr(to), n) == nil { // it worked: update the model
				s.bal[from] -= n
				s.bal[to] += n
			}
			return nil
		},
	}},
	Invariant: func(state any) error { /* BalanceOf(addr i) == model, TotalSupply() == 100 */ return nil },
}
brine.RunMachine(t, m, brine.Config{Runs: 200})
```

The bigger version in [p/brinehunt/grc20_test.gno](p/brinehunt/grc20_test.gno)
adds mint, burn, approve and transferFrom, and is what found the phantom
account quirk.

## Typed properties

`PropInt`, `PropInt2`, `PropInts`, `PropString` adapt a normal function:
`brine.Run(t, gens, brine.PropInt2(func(a, b int) error {...}), cfg)`.

## Run it

```
gno test ./p/brine     # tests of Brine itself (incl. exact-boundary shrinking, replay)
gno test ./r/brinedemo # demo realm tests (bug found, fix holds, Render)
gnodev local           # from the repo root, then open /r/brinedemo
GNOROOT=<gno checkout> sh hunt.sh   # the examples/ bug hunt, see p/brinehunt/doc.gno
```

## Layout

- `p/brine` : the package (`rand.gno` PRNG, `gen.gno` generators, `check.gno` runner, shrinker, report)
- `p/brine/model.gno` : stateful `Machine` helper
- `p/brinehunt` : properties against examples/ packages (tests only)
- `r/brinedemo` : demo realm with the planted bug

## Limits (honest)

- Values are `any`; the `Prop*` adapters cover the common shapes, but this
  Gno version has no generics, so there is no fully typed `Gen[T]` yet.
- Shrinking is greedy, argument by argument (a local minimum, not always the
  global one). Ints and uint64 binary-search to the exact failure boundary.
- Address pool is small on purpose: collisions find bugs.
- The demo page runs 40 cases per seed (cheap queries); the tests run 200.

## License

MIT
