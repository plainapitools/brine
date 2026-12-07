// Package brinehunt holds Brine properties written against packages from the
// gno.land examples tree (HEAD 2026-12-04, gno commit 4c8ca191). It has only
// tests; run them with `GNOROOT=<gno checkout> sh hunt.sh` (-v prints the
// shrunk reports). A TestFinding... test passes while Brine still finds the
// bug and fails the day upstream fixes it. Verified at gno master 4c8ca191
// (2026-12-04); no existing upstream issue or PR found for any of them.
//
// Checked, 2000 cases per property: uint256 (14 identities), diff (script rebuilds both strings, minimal vs an LCS oracle), ufmt, seqid
// (string order == numeric order), avl and bptree (stateful vs a map model,
// fanouts 4/5/6/8), grc20 (stateful vs a ledger model, 2000 sequences).
// Clean: uint256, diff, seqid, avl, bptree, grc20 balances/allowances/supply.
//
// Three more findings, in packages that gno.land mainnet genesis is built from,
// were reported privately to the Gno security team on 2026-12-07, as its
// security policy asks. Details will be added here once fixes are deployed.
//
// # 1. ufmt.Sprintf("%x", []byte) is documented but "(unhandled)" (doc mismatch)
//
// The Sprintf doc says %x supports "uint8, []uint8, [32]uint8"; writeHex only
// has a uint8 case. Even the empty slice fails. Test: TestFindingUfmtHexBytes.
//
// # 2. grc20 zero-amount transfers create phantom known accounts (minor)
//
// Spending a balance to 0 deletes the sender's entry, but a zero-amount
// Transfer, TransferFrom or Mint stores a 0-balance entry for the receiver,
// so KnownAccounts() and HasAddr() depend on call history. Shrunk:
// transferFrom(owner 0, spender 0, to 1, amount 0) -> KnownAccounts = 1 while
// no account holds tokens. Balances, allowances and supply matched the model.
// Test: TestFindingGRC20ZeroAccounts.
package brinehunt
