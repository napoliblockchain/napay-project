#!/usr/bin/env bash
# Fetch one ciphertext member selected from an independently verified manifest.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
tools=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
fail() { printf 'Backup member download failed: %s\n' "$1" >&2; exit 1; }
check=false
if [[ ${1:-} == --check ]]; then check=true; shift; fi
[[ $# -eq 6 || $# -eq 7 ]] || fail 'expected config, plaintext-manifest, plaintext-SHA256, member, max-bytes, output-directory and optional CA.'
config=$1; manifest=$2; expected=$3; requested=$4; maximum=$5; output=$6; ca=${7:-}
source "$tools/private-inputs.sh"
source "$tools/s3-client.sh"
[[ $requested =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,179}\.gpg$ ]] || fail 'invalid requested member.'
[[ $maximum =~ ^[1-9][0-9]{0,11}$ ]] || fail 'expected a positive canonical byte limit.'
[[ $maximum -le 107374182400 ]] || fail 'byte limit exceeds 100 GiB.'
# Capture only the verifier's complete, successful report; never parse the input again.
report=$(bash "$tools/verify-manifest.sh" "$manifest" "$expected" 2>/dev/null) || fail 'manifest validation failed.'
digest=''
while IFS=$'\t' read -r hash member object; do
    [[ $member != "$requested" ]] || digest=$hash
done <<< "$report"
[[ $digest =~ ^[a-f0-9]{64}$ ]] || fail 'requested member is not in the verified manifest.'
offsite_load_s3_config
offsite_private_path "$output" directory
[[ -z $ca ]] || offsite_private_path "$ca" public
target="$output/$digest-$requested"
[[ ! -e $target && ! -L $target ]] || fail 'destination already exists.'
if $check; then
    printf 'Member download preflight complete; no network request made.\n'
    exit 0
fi
source "$tools/fetch-cipher.sh"
offsite_fetch_cipher "$requested" "$digest" "$maximum" 30m
printf 'Encrypted member downloaded and hash verified.\n'
