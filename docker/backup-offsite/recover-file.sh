#!/usr/bin/env bash
# Offline integrity-checked decryption; never extracts archives or imports data.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
fail() { printf 'Backup recovery failed: %s\n' "$1" >&2; exit 1; }
[[ $# -eq 7 || $# -eq 8 ]] || fail 'expected private-key, fingerprint, ciphertext, ciphertext-SHA256, max-plaintext-bytes, output-directory, output-name and optional passphrase-file.'
key=$1; fingerprint=${2^^}; cipher=$3; expected=$4; maximum=$5; output=$6; name=$7; passphrase=${8:-/dev/null}
source "$(dirname -- "$0")/private-inputs.sh"
[[ $fingerprint =~ ^([A-F0-9]{40}|[A-F0-9]{64})$ && $expected =~ ^[a-f0-9]{64}$ ]] || fail 'full fingerprint and lowercase ciphertext SHA256 are required.'
[[ $maximum =~ ^[1-9][0-9]{0,11}$ && $maximum -le 107374182400 ]] || fail 'plaintext byte limit must be 1 through 100 GiB.'
[[ $name =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,179}$ && $name != *.gpg && $name != *.partial ]] || fail 'invalid plaintext output name.'
offsite_private_path "$key" backup
offsite_private_path "$cipher" backup
offsite_private_path "$output" directory
[[ $(stat -c '%s' -- "$key") -le 16777216 ]] || fail 'private key file is too large.'
if [[ $# -eq 8 ]]; then
    offsite_private_path "$passphrase" config
    [[ $(stat -c '%s' -- "$passphrase") -le 4096 ]] || fail 'passphrase file is too large.'
fi
target="$output/$name"
[[ ! -e $target && ! -L $target ]] || fail 'plaintext destination already exists.'
[[ $(sha256sum -- "$cipher" | cut -d' ' -f1) == "$expected" ]] || fail 'ciphertext checksum mismatch.'
home=''; staging=''
cleanup() {
    if [[ -n $home ]]; then
        gpgconf --homedir "$home" --kill all >/dev/null 2>&1 || true
        rm -rf -- "$home"
    fi
    [[ -z $staging ]] || rm -rf -- "$staging"
    return 0
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
home=$(mktemp -d)
staging=$(mktemp -d "$output/.recover.XXXXXXXX")
gpg_cmd=(env -i PATH="$PATH" HOME="$home" TMPDIR="$home" LC_ALL=C \
    gpg --no-options --homedir "$home" --batch --no-tty --disable-dirmngr \
    --no-auto-key-retrieve --no-auto-key-import --auto-key-locate clear \
    --pinentry-mode loopback --passphrase-fd 3)
listing=$(timeout 1m "${gpg_cmd[@]}" --with-colons --show-keys -- "$key" 3< "$passphrase" 2>/dev/null) || fail 'private key inspection failed.'
[[ $(awk -F: '$1=="sec" {n++} END {print n+0}' <<< "$listing") == 1 \
    && $(awk -F: '$1=="sec" || $1=="pub" {n++} END {print n+0}' <<< "$listing") == 1 ]] || fail 'exactly one primary private key is required.'
actual=$(awk -F: '$1=="sec" {primary=1; next} primary && $1=="fpr" {print $10; exit}' <<< "$listing")
[[ $actual == "$fingerprint" ]] || fail 'private key fingerprint mismatch.'
timeout 1m "${gpg_cmd[@]}" --import -- "$key" 3< "$passphrase" >/dev/null 2>&1 || fail 'private key import failed.'
partial="$staging/plaintext"
timeout 30m "${gpg_cmd[@]}" --max-output "$maximum" --status-fd 4 --decrypt -- "$cipher" \
    3< "$passphrase" 4> "$staging/status" > "$partial" 2>/dev/null || fail 'decryption or integrity verification failed.'
awk -v fingerprint="$fingerprint" '
    $1=="[GNUPG:]" && $2=="DECRYPTION_KEY" {keys++; if ($4==fingerprint) pinned++}
    $1=="[GNUPG:]" && $2=="DECRYPTION_OKAY" {okay++}
    $1=="[GNUPG:]" && $2=="BEGIN_DECRYPTION" {begins++}
    $1=="[GNUPG:]" && $2=="END_DECRYPTION" {ends++}
    $1=="[GNUPG:]" && $2=="DECRYPTION_INFO" {
        infos++; if (($3 ~ /^[0-9]+$/ && $3+0>0) || ($5 ~ /^[0-9]+$/ && $5+0>0)) protected++
    }
    END {exit !(keys==1 && pinned==1 && okay==1 && begins==1 && ends==1 && infos==1 && protected==1)}
' "$staging/status" || fail 'decryption status does not prove a single protected message for the pinned key.'
[[ -s $partial && $(stat -c '%s' -- "$partial") -le $maximum ]] || fail 'plaintext size is invalid.'
[[ $(sha256sum -- "$cipher" | cut -d' ' -f1) == "$expected" ]] || fail 'ciphertext changed during recovery.'
ln -T -- "$partial" "$target" 2>/dev/null || fail 'plaintext destination cannot be published without replacement.'
printf 'Offline decryption and integrity verification complete.\n'
