#!/usr/bin/env bash
# Documentation-only guard: one canonical state shared by each SIP and the index.
set -euo pipefail
[[ $# -eq 0 ]] || { echo 'This check takes no arguments.' >&2; exit 1; }
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
index="$root/sip/README.md"
fail() { printf 'SIP consistency failed: %s\n' "$1" >&2; exit 1; }
declare -A seen=()
count=0
for file in "$root"/sip/SIP-[0-9][0-9][0-9]-*.md; do
    [[ -f $file ]] || fail 'no SIP documents found.'
    name=$(basename -- "$file")
    id=${name:4:3}
    [[ ! -v seen[$id] ]] || fail "duplicate identifier SIP-$id."
    seen[$id]=1
    state=$(sed -n 's/^- Stato: //p' "$file")
    case $state in OPEN|VERIFY|IN_PROGRESS|COMPLETED|REJECTED) ;; *) fail "invalid or missing state in SIP-$id." ;; esac
    mapfile -t rows < <(grep -F "| [SIP-$id]" "$index")
    [[ ${#rows[@]} == 1 ]] || fail "expected one index row for SIP-$id."
    row=${rows[0]}
    indexed=$(awk -F '|' '{gsub(/[[:space:]]/, "", $(NF-1)); print $(NF-1)}' <<< "$row")
    [[ $indexed == "$state" ]] || fail "state mismatch for SIP-$id."
    pattern="\\[SIP-$id\\]\\(([^)]*)\\)"
    [[ $row =~ $pattern && ${BASH_REMATCH[1]} == "$name" ]] || fail "incorrect index link for SIP-$id."
    count=$((count + 1))
done
rows=$(grep -c '^| \[SIP-[0-9][0-9][0-9]\]' "$index")
[[ $rows == "$count" ]] || fail 'orphan index row.'
[[ -f $root/sip/AUDIT-DEVELOP-2026-11-26.md ]] || fail 'reconciliation evidence missing.'
printf 'PASS: %s SIP identifiers, states and index links agree.\n' "$count"
