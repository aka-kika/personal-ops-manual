#!/bin/bash
# Checks run.sh with made-up words and its own temporary repo and lists; no real name here.
# The temporary folder stays in the system's temp area, which macOS clears by itself.
set -u
gate="$(cd "$(dirname "$0")" && pwd)/run.sh"
tmp="$(mktemp -d -t publicgate)"
repo="$tmp/repo"; lists="$tmp/lists"
fail=0
bad() { echo "FAIL: $*"; fail=1; }
run() { PUBLIC_GATE_ROOT="$repo" PUBLIC_GATE_DIR="$lists" bash "$gate" >/dev/null; }
mkdir -p "$repo" "$lists"; git -C "$repo" init -q
echo 'Tests/PublicGate/run.sh' > "$repo/release.sh"
echo "nothing to see, Quuxly" > "$repo/a.txt"
git -C "$repo" add -A
printf '# made-up\nzorblax\n' > "$lists/names.txt"
printf 'quuxly\n' > "$lists/names-cs.txt"
printf 'frobnic\n' > "$lists/ops-manual.txt"
run || bad "a clean repo fails (or an exact-case line matched another case)"
echo "a ZORBLAX here" > "$repo/b.txt"; git -C "$repo" add -A
run && bad "a word from names.txt (other case) passes"
git -C "$repo" rm -q --cached b.txt
echo "x" > "$repo/frobnic-notes.md"; git -C "$repo" add frobnic-notes.md
run && bad "a file name from ops-manual.txt passes"
git -C "$repo" rm -q --cached frobnic-notes.md
echo "quuxly" > "$repo/c.txt"; git -C "$repo" add c.txt
run && bad "an exact-case word from names-cs.txt passes"
git -C "$repo" rm -q --cached c.txt
run || bad "the repo is not clean again"
PUBLIC_GATE_ROOT="$repo" PUBLIC_GATE_DIR="$tmp/none" bash "$gate" >/dev/null && bad "missing lists pass outside CI"
out="$(CI=1 PUBLIC_GATE_ROOT="$repo" PUBLIC_GATE_DIR="$tmp/none" bash "$gate")" || bad "missing lists fail on CI"
[ "$out" = "PublicGate: lists not here, skipped" ] || bad "CI without the lists does not say it skipped"
PUBLIC_GATE_ROOT="$tmp/not-a-repo" PUBLIC_GATE_DIR="$lists" bash "$gate" >/dev/null && bad "a git error passes"
[ $fail = 0 ] && echo "PublicGate test: all passed"
exit $fail
