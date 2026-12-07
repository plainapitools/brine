#!/bin/sh
# Run the examples-hunt properties. `gno test` only sees packages inside the
# workspace, so copy the examples packages we test into ./ext first
# (ext/ is git-ignored). Usage: GNOROOT=<gno checkout> sh hunt.sh
set -e
mkdir -p ext/onbloc
E="${GNOROOT:?set GNOROOT to a gno checkout}/examples/gno.land/p"
for p in avl bptree ufmt seqid grc20 cford32; do cp -r "$E/nt/$p" ext/; done
for p in uint256 diff; do cp -r "$E/onbloc/$p" ext/onbloc/; done
gno test -v ./p/brinehunt
