#!/usr/bin/env bash
# Upload sealed ciphertexts, then the encrypted manifest; publish a receipt last.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
tools=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
fail() { printf 'Backup set upload failed: %s\n' "$1" >&2; exit 1; }
check=false
if [[ ${1:-} == --check ]]; then check=true; shift; fi
[[ $# -eq 5 || $# -eq 6 ]] || fail 'expected config, public-key, fingerprint, sealed-set, state-directory and optional CA.'
config=$1; key=$2; fingerprint=${3^^}; directory=$4; state=$5; ca=${6:-}
source "$tools/private-inputs.sh"
[[ $fingerprint =~ ^([A-F0-9]{40}|[A-F0-9]{64})$ ]] || fail 'a full fingerprint is required.'
offsite_private_path "$config" config
offsite_private_path "$key" public
offsite_private_path "$directory" directory
offsite_private_path "$state" directory
[[ -z $ca ]] || offsite_private_path "$ca" public
[[ $state != "$directory" && $state != "$directory/"* && $directory != "$state/"* ]] \
    || fail 'sealed set and upload state must be separate directories.'
command -v flock >/dev/null || fail 'flock is unavailable.'
# Lock the owned directory inode, not a caller-replaceable lock file.
exec {queue_lock}< "$state"
flock -n "$queue_lock" || fail 'another operation is using this upload state.'
bash "$tools/seal-set.sh" --verify "$directory" >/dev/null
archives=()
while IFS= read -r line || [[ -n $line ]]; do
    archives+=("${line:66}")
done < "$directory/manifest.sha256"
for name in "${archives[@]}"; do
    bash "$tools/upload.sh" --check "$config" "$directory/$name" ${ca:+"$ca"} >/dev/null
done
manifest_hash=$(sha256sum -- "$directory/manifest.sha256" | cut -d' ' -f1)
config_hash=$(sha256sum -- "$config" | cut -d' ' -f1)
identity=$(printf '%s\n' "$fingerprint" "$manifest_hash" "$config_hash" | sha256sum | cut -d' ' -f1)
context="$state/upload-$identity"
scratch=$(mktemp -d)
staging=''
receipt_partial=''
cleanup() {
    rm -rf -- "$scratch"
    [[ -z $receipt_partial ]] || rm -f -- "$receipt_partial"
    [[ -z $staging ]] || rm -rf -- "$staging"
    return 0
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# Reuse key validation from encrypt.sh, including on retries and offline checks.
bash "$tools/encrypt.sh" "$key" "$fingerprint" "$directory/manifest.sha256" "$scratch" >/dev/null
if [[ ! -e $context && ! -L $context ]]; then
    staging=$(mktemp -d "$state/.preparing.XXXXXXXX")
    cp -- "$scratch/manifest.sha256.gpg" "$staging/manifest.sha256.gpg"
    printf '%s\n' "$manifest_hash" > "$staging/source.sha256"
    sha256sum -- "$staging/manifest.sha256.gpg" | cut -d' ' -f1 > "$staging/envelope.sha256"
    mv -T -- "$staging" "$context"
    staging=''
fi
offsite_private_path "$context" directory
for name in source.sha256 envelope.sha256 manifest.sha256.gpg; do
    offsite_private_path "$context/$name" backup
done
[[ $(stat -c '%s' -- "$context/source.sha256") == 65 \
    && $(stat -c '%s' -- "$context/envelope.sha256") == 65 \
    && $(stat -c '%s' -- "$context/manifest.sha256.gpg") -le 65536 ]] || fail 'cached manifest metadata is invalid.'
[[ $(cat "$context/source.sha256") == "$manifest_hash" ]] || fail 'cached manifest source mismatch.'
envelope_hash=$(cat "$context/envelope.sha256")
[[ $envelope_hash =~ ^[a-f0-9]{64}$ && $(sha256sum -- "$context/manifest.sha256.gpg" | cut -d' ' -f1) == "$envelope_hash" ]] \
    || fail 'cached encrypted manifest integrity mismatch.'
bash "$tools/upload.sh" --check "$config" "$context/manifest.sha256.gpg" ${ca:+"$ca"} >/dev/null
printf 'version=1\nsource_sha256=%s\nmanifest_sha256=%s\narchives=%s\n' \
    "$manifest_hash" "$envelope_hash" "${#archives[@]}" > "$scratch/receipt"
receipt="$context/complete.receipt"
if [[ -e $receipt || -L $receipt ]]; then
    offsite_private_path "$receipt" backup
    cmp -s -- "$scratch/receipt" "$receipt" || fail 'completion receipt mismatch.'
fi
# Detect source/config edits before any network call, including during preparation.
bash "$tools/seal-set.sh" --verify "$directory" >/dev/null
[[ $(sha256sum -- "$directory/manifest.sha256" | cut -d' ' -f1) == "$manifest_hash" \
    && $(sha256sum -- "$config" | cut -d' ' -f1) == "$config_hash" ]] || fail 'inputs changed during preparation.'
if $check; then
    printf 'Backup set upload prepared; no network request made.\n'
    exit 0
fi
for name in "${archives[@]}"; do
    bash "$tools/upload.sh" "$config" "$directory/$name" ${ca:+"$ca"} >/dev/null
done
bash "$tools/seal-set.sh" --verify "$directory" >/dev/null
[[ $(sha256sum -- "$directory/manifest.sha256" | cut -d' ' -f1) == "$manifest_hash" \
    && $(sha256sum -- "$config" | cut -d' ' -f1) == "$config_hash" ]] || fail 'inputs changed during transfer.'
bash "$tools/upload.sh" "$config" "$context/manifest.sha256.gpg" ${ca:+"$ca"} >/dev/null
# A prior receipt is historical only: uploads above still reconfirm all objects.
if [[ ! -e $receipt ]]; then
    receipt_partial=$(mktemp "$context/.receipt.XXXXXXXX")
    cp -- "$scratch/receipt" "$receipt_partial"
    if ! ln -T -- "$receipt_partial" "$receipt" 2>/dev/null; then
        rm -f -- "$receipt_partial"
        fail 'completion receipt cannot be published.'
    fi
    rm -f -- "$receipt_partial"
fi
printf 'Backup set upload complete; receipt: %s\n' "$receipt"
