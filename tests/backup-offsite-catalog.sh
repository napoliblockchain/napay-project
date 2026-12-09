#!/usr/bin/env bash
# Synthetic local C1 metadata only: no GPG private keys, Docker or network.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/state"
tool="$root/docker/backup-offsite/catalog-state.sh"
checks=0
pass() { checks=$((checks + 1)); printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
run() { bash "$tool" "$work/state"; }
reject() {
    local label=$1; shift
    if "$@" > "$work/output" 2> "$work/error"; then fail "$label"; fi
    [[ ! -s $work/output ]] || fail 'invalid inventory published partial output'
    pass "$label"
}
run > "$work/empty"
[[ $(wc -l < "$work/empty") == 1 ]] || fail 'empty catalog header'
pass 'empty state publishes only TSV header'
id=$(printf a%.0s {1..64}); hash=$(printf b%.0s {1..64})
context="$work/state/upload-$id"
mkdir "$context"
printf '%s\n' "$hash" > "$context/source.sha256"
printf 'synthetic ciphertext metadata fixture\n' > "$context/manifest.sha256.gpg"
sha256sum "$context/manifest.sha256.gpg" | cut -d' ' -f1 > "$context/envelope.sha256"
envelope=$(cat "$context/envelope.sha256")
run > "$work/prepared"
grep -q $'\t-\tprepared$' "$work/prepared" || fail 'prepared status'
pass 'context without receipt is prepared, not complete'
printf 'version=1\nsource_sha256=%s\nmanifest_sha256=%s\narchives=2\n' "$hash" "$envelope" > "$context/complete.receipt"
run > "$work/complete"
grep -q $'\t2\thistorical_complete$' "$work/complete" || fail 'historical status'
pass 'valid receipt yields explicitly historical completion'
other="$work/state/upload-$(printf c%.0s {1..64})"
cp -r "$context" "$other"
run > "$work/two"
[[ $(wc -l < "$work/two") == 3 ]] || fail 'rotation context missing'
pass 'same set in separate publication contexts remains separate rows'
mkdir "$work/state/.preparing.fixture"
run > "$work/staging"
cmp -s "$work/staging" "$work/two" || fail 'staging exposed'
pass 'unpublished staging does not become a catalog entry'
printf 'broken\n' >> "$other/complete.receipt"
reject 'malformed later receipt refuses whole report without partial output' run
cp "$context/complete.receipt" "$other/complete.receipt"
sed -i 's/archives=2/archives=17/' "$other/complete.receipt"
reject 'archive count outside 1-16 refused' run
cp "$context/complete.receipt" "$other/complete.receipt"
sed -i "s/$hash/$id/" "$other/complete.receipt"
reject 'receipt source hash mismatch refused' run
cp "$context/complete.receipt" "$other/complete.receipt"
printf x >> "$other/manifest.sha256.gpg"
reject 'changed ciphertext refused' run
cp "$context/manifest.sha256.gpg" "$other/manifest.sha256.gpg"
printf 'not-a-hash\n' > "$other/source.sha256"
reject 'malformed hash metadata refused' run
cp "$context/source.sha256" "$other/source.sha256"
chmod 644 "$other/complete.receipt"
reject 'public receipt refused' run
chmod 600 "$other/complete.receipt"
cp "$other/complete.receipt" "$work/saved"
rm "$other/complete.receipt"
ln -s "$work/saved" "$other/complete.receipt"
reject 'symlink receipt refused' run
rm "$other/complete.receipt"; cp "$work/saved" "$other/complete.receipt"
ln -s "$context" "$work/state/upload-$(printf d%.0s {1..64})"
reject 'symlink context refused' run
rm "$work/state/upload-$(printf d%.0s {1..64})"
mkdir "$work/state/upload-invalid"
reject 'invalid context name refused' run
rmdir "$work/state/upload-invalid"
chmod 755 "$work/state"
reject 'public state directory refused' run
chmod 700 "$work/state"
ln -s "$work/state" "$work/link"
reject 'symlink state directory refused' bash "$tool" "$work/link"
exec {held}< "$work/state"; flock -n "$held"
reject 'active uploader lock refused without waiting' run
exec {held}<&-
run > "$work/after"
cmp -s "$work/two" "$work/after" || fail 'state changed by catalog'
pass 'catalog leaves source metadata unchanged and releases locks'
reject 'unexpected arguments refused' bash "$tool" "$work/state" extra
printf 'PASS %s catalog checks\n' "$checks"
