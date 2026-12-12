#!/bin/bash
# Nothing private goes public: no tracked file, by its contents or its name, may hold a name
# from the maintainer's private names lists. The lists live outside every repo (a list inside a
# public repo would publish the names), in ${PUBLIC_GATE_DIR:-$HOME/.config/public-gate}:
#   names.txt, ops-manual.txt          case ignored
#   names-cs.txt, ops-manual-cs.txt    exact case
# One grep -E pattern per line; "#" starts a comment. A missing project file is fine.
# No folder or no names.txt: on CI (CI set) it says so and passes; anywhere else, release.sh
# included, it fails. A git error fails too. Tests/PublicGate/test.sh checks this script with a
# made-up word.
set -u
root="${PUBLIC_GATE_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}"
dir="${PUBLIC_GATE_DIR:-$HOME/.config/public-gate}"
if [ ! -r "$dir/names.txt" ]; then
    if [ -n "${CI:-}" ]; then echo "PublicGate: lists not here, skipped"; exit 0; fi
    echo "FAIL: the private names lists are missing ($dir)"; exit 1
fi
files="$(git -C "$root" ls-files 2>/dev/null)" || { echo "FAIL: git ls-files failed in $root"; exit 1; }
fail=0
check() { # list file, then -i or nothing
    [ -r "$1" ] || return 0
    while IFS= read -r pattern || [ -n "$pattern" ]; do
        case "$pattern" in ''|'#'*) continue ;; esac
        hits="$(git -C "$root" grep -I -l -E ${2:-} -e "$pattern" -- . 2>/dev/null)"; status=$?
        if [ $status -gt 1 ]; then echo "FAIL: git grep failed on a line of $(basename "$1")"; fail=1; continue; fi
        [ -n "$hits" ] && { echo "FAIL: a tracked file holds a private name ($(basename "$1")): $(echo $hits)"; fail=1; }
        names="$(printf '%s\n' "$files" | grep -E ${2:-} -e "$pattern")"
        [ -n "$names" ] && { echo "FAIL: a tracked file's name holds a private name ($(basename "$1")): $(echo $names)"; fail=1; }
    done < "$1"
}
check "$dir/names.txt" -i
check "$dir/ops-manual.txt" -i
check "$dir/names-cs.txt"
check "$dir/ops-manual-cs.txt"
grep -q 'Tests/PublicGate/run.sh' "$root/release.sh" 2>/dev/null || { echo "FAIL: release.sh does not run the public gate"; fail=1; }
[ $fail = 0 ] && echo "PublicGate: all passed"
exit $fail
