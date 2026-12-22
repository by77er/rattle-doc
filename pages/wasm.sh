#!/bin/bash
# Makes pages/wasm/*.json from rattle-wasm at its tag v0.1.0. It is written in AnTT alone and has no Bazel module,
# so rattle_doc can't read it, and these pages call nothing proved: its proofs are checked by its own check.sh.
#   bazel build //doc:rattle_doc && pages/wasm.sh
set -euo pipefail
cd "$(dirname "$0")/.."
program=bazel-bin/doc/rattle_doc
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone --quiet --depth 1 --branch v0.1.0 https://github.com/by77er/rattle-wasm.git "$work/rattle-wasm"
for part in model compiler processor backend; do
    name=$(sed -n 's/^ *"name": *"\([^"]*\)".*/\1/p' "$work/rattle-wasm/$part/antt-project.json" | head -1)
    "$program" read --crate "$name" --library rattle_wasm@0.1.0 --specs "$work/rattle-wasm/$part/src" \
        --source "https://github.com/by77er/rattle-wasm/blob/v0.1.0/$part" --out "pages/wasm/$name.json"
done
