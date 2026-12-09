#!/usr/bin/env bash
# Download only the ciphertext manifest identified by an independently known hash.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
tools=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
fail() { printf 'Backup manifest download failed: %s\n' "$1" >&2; exit 1; }
check=false
if [[ ${1:-} == --check ]]; then check=true; shift; fi
[[ $# -eq 3 || $# -eq 4 ]] || fail 'expected config-file, ciphertext-SHA256, output-directory and optional CA.'
config=$1; digest=$2; output=$3; ca=${4:-}
source "$tools/private-inputs.sh"
source "$tools/s3-client.sh"
[[ $digest =~ ^[a-f0-9]{64}$ ]] || fail 'expected a lowercase ciphertext SHA256.'
offsite_load_s3_config
offsite_private_path "$output" directory
[[ -z $ca ]] || offsite_private_path "$ca" public
target="$output/$digest-manifest.sha256.gpg"
[[ ! -e $target && ! -L $target ]] || fail 'destination already exists.'
if $check; then
    printf 'Manifest download preflight complete; no network request made.\n'
    exit 0
fi
source "$tools/fetch-cipher.sh"
offsite_fetch_cipher manifest.sha256.gpg "$digest" 65536 1m
printf 'Encrypted manifest downloaded and hash verified.\n'
