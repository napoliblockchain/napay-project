#!/usr/bin/env bash
# Validate an already decrypted manifest against independently recorded evidence.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
fail() { printf 'Backup manifest validation failed: %s\n' "$1" >&2; exit 1; }
[[ $# -eq 2 ]] || fail 'expected private-manifest-file and plaintext-SHA256.'
file=$1; expected=$2
source "$(dirname -- "$0")/private-inputs.sh"
[[ $expected =~ ^[a-f0-9]{64}$ ]] || fail 'expected a lowercase plaintext SHA256.'
offsite_private_path "$file" backup
[[ $(stat -c '%s' -- "$file") -le 65536 ]] || fail 'manifest is too large.'
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# Bound the snapshot even if a source changes while it is being read.
head -c 65537 -- "$file" > "$scratch/input"
[[ -s $scratch/input && $(stat -c '%s' -- "$scratch/input") -le 65536 ]] || fail 'invalid snapshot size.'
[[ $(sha256sum -- "$scratch/input" | cut -d' ' -f1) == "$expected" ]] || fail 'plaintext checksum mismatch.'
declare -A seen=()
count=0
: > "$scratch/canonical"
printf 'sha256\tmember\tobject\n' > "$scratch/report"
while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ ^([a-f0-9]{64})\ \ ([A-Za-z0-9][A-Za-z0-9._-]{0,179}\.gpg)$ ]] || fail 'invalid manifest entry.'
    hash=${BASH_REMATCH[1]}; member=${BASH_REMATCH[2]}
    [[ ! -v seen[$member] ]] || fail 'duplicate member.'
    seen[$member]=1
    count=$((count + 1))
    [[ $count -le 16 ]] || fail 'too many members.'
    printf '%s  %s\n' "$hash" "$member" >> "$scratch/canonical"
    printf '%s\t%s\t%s-%s\n' "$hash" "$member" "$hash" "$member" >> "$scratch/report"
done < "$scratch/input"
[[ $count -gt 0 ]] || fail 'empty manifest.'
cmp -s -- "$scratch/input" "$scratch/canonical" || fail 'noncanonical manifest encoding.'
cat -- "$scratch/report"
