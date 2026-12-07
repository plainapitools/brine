# Pass 2

- [ ] Human: Onyx faucet drip (hCaptcha) for the deploy key, then deploy
      `p/brine/v0` and `r/brinedemo` to onyx-1 (see D:\gno\CHECKLIST.md).
      Package namespace on testnet: need a registered name or use the
      deployer address path; update imports + README + gnomod paths to match.
- [ ] Re-run `gno test` against whatever gno version testnet runs (min/builtin
      and `cur` identifiers tripped the Dec 4 build; keep avoiding them).
- [ ] Demo video (60-90s): terminal `gno test` -> failing property + shrunk
      case -> gnoweb Render page -> fix -> green.
- [ ] Public repo (GitHub), add link to README; short DoraHacks description.
- [x] Pass 2 done: binary-search shrinker, replay with Size, cheap Render,
      stateful `Machine`, typed `Prop*` adapters, examples/ bug hunt (3 real bugs).
- [x] Pass 3: `Map`/`Filter`/`Coin`/`Ugnot`, shrink trace page, grc20 Machine example.
      No generics in this Gno version (`Gen[T]` blocked).
- [ ] Post the 4-5 upstream issues (drafts in D:\gno\UPSTREAM_ISSUES.md) after a fresh duplicate check.
- [ ] Deploy: see D:\gno\DEPLOY.md (needs faucet; watch gnolang/gno#6519 and #6527, the inert queue).
- [ ] gnodev log showed some "type check failed" tx errors on startup; check
      they are from preloaded examples, not our packages (both our packages
      deployed and Render works).
- [ ] Redeploy near deadline (testnet may reset).
