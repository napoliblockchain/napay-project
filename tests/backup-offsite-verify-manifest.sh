#!/usr/bin/env bash
# Pure offline manifest validation, no GPG keys, database or network.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
tool="$root/docker/backup-offsite/verify-manifest.sh"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
hash=$(printf a%.0s {1..64})
checks=0
pass() { checks=$((checks + 1)); printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
run() { bash "$tool" "$work/manifest" "$(sha256sum "$work/manifest" | cut -d' ' -f1)"; }
reject() {
    local label=$1; shift
    if "$@" > "$work/output" 2> "$work/error"; then fail "$label"; fi
    [[ ! -s $work/output ]] || fail 'invalid manifest published partial report'
    pass "$label"
}
printf '%s  database.sql.gz.gpg\n' "$hash" > "$work/manifest"
run > "$work/valid"
grep -qx "$(printf '%s\tdatabase.sql.gz.gpg\t%s-database.sql.gz.gpg' "$hash" "$hash")" "$work/valid" || fail 'object name mismatch'
pass 'canonical manifest yields bounded object basename report'
reject 'wrong independent plaintext checksum refused' bash "$tool" "$work/manifest" "$(printf b%.0s {1..64})"
reject 'malformed expected hash refused' bash "$tool" "$work/manifest" nope
for i in {1..16}; do printf '%s  member-%s.gpg\n' "$hash" "$i"; done > "$work/manifest"
run > "$work/max"
[[ $(wc -l < "$work/max") == 17 ]] || fail '16 member boundary'
pass '16 members accepted'
printf '%s  member-17.gpg\n' "$hash" >> "$work/manifest"
reject '17 members refused without partial output' run
printf '%s  same.gpg\n%s  same.gpg\n' "$hash" "$hash" > "$work/manifest"
reject 'duplicate members refused' run
for name in ../escape.gpg /absolute.gpg nested/file.gpg '-option.gpg' 'bad name.gpg' plain.sql; do
    printf '%s  valid.gpg\n%s  %s\n' "$hash" "$hash" "$name" > "$work/manifest"
    reject "unsafe member refused: $name" run
done
printf '%s  valid.gpg\r\n' "$hash" > "$work/manifest"
reject 'CRLF refused' run
printf '%s  valid.gpg' "$hash" > "$work/manifest"
reject 'missing final newline refused' run
printf '%s  valid\0.gpg\n' "$hash" > "$work/manifest"
reject 'NUL rejected despite Bash read stripping it' run
printf '%s valid.gpg\n' "$hash" > "$work/manifest"
reject 'noncanonical separator refused' run
printf '\n' > "$work/manifest"
reject 'blank manifest refused' run
head -c 65537 /dev/zero > "$work/manifest"
reject 'oversized manifest refused' run
printf '%s  valid.gpg\n' "$hash" > "$work/manifest"
chmod 644 "$work/manifest"
reject 'public plaintext manifest refused' run
chmod 600 "$work/manifest"
ln -s "$work/manifest" "$work/link"
reject 'symlink manifest refused' bash "$tool" "$work/link" "$(sha256sum "$work/manifest" | cut -d' ' -f1)"
before=$(sha256sum "$work/manifest")
run > "$work/final"
[[ $(sha256sum "$work/manifest") == "$before" ]] || fail 'source changed'
pass 'valid retry succeeds and source stays unchanged'
printf 'PASS %s manifest validation checks\n' "$checks"
