#!/usr/bin/env bash
# Offline historical inventory, never a remote availability or provenance check.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
fail() { printf 'Backup catalog failed: %s\n' "$1" >&2; exit 1; }
[[ $# -eq 1 ]] || fail 'expected upload-state-directory.'
source "$(dirname -- "$0")/private-inputs.sh"
state=$1
offsite_private_path "$state" directory
command -v flock >/dev/null || fail 'flock is unavailable.'
exec {queue_lock}< "$state"
flock -sn "$queue_lock" || fail 'upload state is in use.'
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
printf 'context\tsource_sha256\tmanifest_sha256\tarchives\tstatus\n' > "$scratch/report"
shopt -s nullglob
contexts=("$state"/upload-*)
[[ ${#contexts[@]} -le 4096 ]] || fail 'too many contexts.'
for context in "${contexts[@]}"; do
    name=${context##*/}
    [[ $name =~ ^upload-[a-f0-9]{64}$ ]] || fail 'invalid context name.'
    offsite_private_path "$context" directory
    for file in source.sha256 envelope.sha256 manifest.sha256.gpg; do
        offsite_private_path "$context/$file" backup
    done
    [[ $(stat -c '%s' -- "$context/source.sha256") == 65 \
        && $(stat -c '%s' -- "$context/envelope.sha256") == 65 \
        && $(stat -c '%s' -- "$context/manifest.sha256.gpg") -le 65536 ]] || fail 'invalid context metadata size.'
    source_hash=$(cat -- "$context/source.sha256")
    envelope_hash=$(cat -- "$context/envelope.sha256")
    [[ $source_hash =~ ^[a-f0-9]{64}$ && $envelope_hash =~ ^[a-f0-9]{64}$ ]] || fail 'invalid context hash.'
    printf '%s\n' "$source_hash" > "$scratch/hash"
    cmp -s -- "$scratch/hash" "$context/source.sha256" || fail 'invalid source hash encoding.'
    printf '%s\n' "$envelope_hash" > "$scratch/hash"
    cmp -s -- "$scratch/hash" "$context/envelope.sha256" || fail 'invalid envelope hash encoding.'
    [[ $(sha256sum -- "$context/manifest.sha256.gpg" | cut -d' ' -f1) == "$envelope_hash" ]] || fail 'encrypted manifest hash mismatch.'
    count='-'; status=prepared
    receipt="$context/complete.receipt"
    if [[ -e $receipt || -L $receipt ]]; then
        offsite_private_path "$receipt" backup
        [[ $(stat -c '%s' -- "$receipt") -le 256 ]] || fail 'receipt too large.'
        mapfile -t lines < "$receipt"
        [[ ${#lines[@]} == 4 && ${lines[3]} =~ ^archives=([1-9]|1[0-6])$ ]] || fail 'invalid receipt.'
        count=${lines[3]#archives=}
        printf 'version=1\nsource_sha256=%s\nmanifest_sha256=%s\narchives=%s\n' \
            "$source_hash" "$envelope_hash" "$count" > "$scratch/receipt"
        cmp -s -- "$scratch/receipt" "$receipt" || fail 'receipt does not match context.'
        status=historical_complete
    fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$source_hash" "$envelope_hash" "$count" "$status" >> "$scratch/report"
done
cat -- "$scratch/report"
