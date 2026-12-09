#!/usr/bin/env bash
# Real synthetic GPG envelope, offline mocked S3 reads; no production keys.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
tool="$root/docker/backup-offsite/fetch-manifest.sh"
work=$(mktemp -d)
cleanup() { gpgconf --homedir "$work/recovery" --kill all >/dev/null 2>&1 || true; rm -rf -- "$work"; }
trap cleanup EXIT
mkdir "$work/recovery" "$work/out" "$work/cipher" "$work/bin"
gpg_cmd=(gpg --no-options --homedir "$work/recovery" --batch --no-tty --pinentry-mode loopback --passphrase '')
"${gpg_cmd[@]}" --quick-generate-key 'Fetch fixture <fixture@example.invalid>' rsa2048 encr 0 >/dev/null 2>&1
fingerprint=$("${gpg_cmd[@]}" --with-colons --list-keys 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')
"${gpg_cmd[@]}" --export "$fingerprint" > "$work/public.gpg"
printf 'synthetic manifest\n' > "$work/manifest.sha256"
bash "$root/docker/backup-offsite/encrypt.sh" "$work/public.gpg" "$fingerprint" "$work/manifest.sha256" "$work/cipher" >/dev/null
cp "$work/cipher/manifest.sha256.gpg" "$work/remote"
digest=$(sha256sum "$work/remote" | cut -d' ' -f1)
target="$work/out/$digest-manifest.sha256.gpg"
cat > "$work/config.env" <<'ENV'
S3_ENDPOINT=https://eu2.contabostorage.com
S3_BUCKET=napay-test
S3_PREFIX=vps-a/napay
S3_REGION=default
S3_ACCESS_KEY_ID=fixture-access-key
S3_SECRET_ACCESS_KEY=fixture-secret-key
ENV
{
    printf '#!/usr/bin/env bash\nset -euo pipefail\nwork=%q\n' "$work"
    cat <<'MOCK'
[[ -z ${AWS_ACCESS_KEY_ID:-}${HTTPS_PROXY:-}${RCLONE_CONFIG_OFFSITE_ENDPOINT:-} ]] || exit 81
printf '%s\n' "$@" > "$work/calls"
[[ $1 == cat && $2 == offsite:napay-test/vps-a/napay/*-manifest.sha256.gpg ]] || exit 82
if [[ -f $work/race ]]; then printf 'do not overwrite\n' > "$(cat "$work/race")"; fi
if [[ -f $work/force-fail ]]; then
    printf 'partial bytes'; printf 'fixture-secret-key signed-url-secret\n' >&2; exit 42
fi
cat "$work/remote"
MOCK
} > "$work/bin/rclone"
chmod 700 "$work/bin/rclone"
export PATH="$work/bin:$PATH"
checks=0
pass() { checks=$((checks + 1)); printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
run() { bash "$tool" "$work/config.env" "$digest" "$work/out"; }
reject() {
    local label=$1; shift
    if "$@" > "$work/log" 2>&1; then fail "$label"; fi
    [[ -z $(find "$work/out" -maxdepth 1 -name '.fetch.*' -print -quit) ]] || fail 'staging leaked'
    ! grep -q 'fixture-secret-key\|signed-url-secret' "$work/log" || fail 'SDK diagnostics leaked'
    pass "$label"
}
bash "$tool" --check "$work/config.env" "$digest" "$work/out" > /dev/null
[[ ! -e $work/calls && -z $(ls -A "$work/out") ]] || fail 'preflight wrote or contacted S3'
pass 'preflight validates without client calls or output-state mutation'
AWS_ACCESS_KEY_ID=poison HTTPS_PROXY=http://127.0.0.1:9 RCLONE_CONFIG_OFFSITE_ENDPOINT=http://127.0.0.1:9 run >/dev/null
cmp "$target" "$work/remote"
[[ $(stat -c '%a' "$target") == 600 ]] || fail 'output permissions'
for flag in --count --max-transfer --cutoff-mode --max-duration --s3-no-check-bucket; do
    grep -qx -- "$flag" "$work/calls" || fail 'missing download safeguard'
done
pass 'exact ciphertext published privately after bounded read with isolated client environment'
config_path=$(awk 'previous=="--config" {print; exit} {previous=$0}' "$work/calls")
[[ ! -e $config_path ]] || fail 'temporary credentials remain'
pass 'temporary client credentials removed'
reject 'existing destination refused without overwrite' run
cmp "$target" "$work/remote"
rm "$target" "$work/calls"
reject 'invalid hash refused' bash "$tool" "$work/config.env" ../../escape "$work/out"
[[ ! -e $work/calls ]] || fail 'invalid hash reached client'
chmod 755 "$work/out"
reject 'public destination directory refused' run
chmod 700 "$work/out"
ln -s "$work/out" "$work/link"
reject 'symlink output directory refused' bash "$tool" "$work/config.env" "$digest" "$work/link"
ln -s "$work/missing" "$target"
reject 'dangling destination symlink refused' run
rm "$target"
touch "$work/force-fail"
reject 'partial client failure never publishes and redacts SDK diagnostics' run
[[ ! -e $target ]] || fail 'partial published'
rm "$work/force-fail"
printf 'different remote bytes\n' > "$work/remote"
reject 'wrong remote checksum refused without publication' run
[[ ! -e $target ]] || fail 'corrupt published'
digest=$(sha256sum "$work/remote" | cut -d' ' -f1)
reject 'matching checksum on plaintext is not an encrypted manifest' run
head -c 65537 /dev/zero > "$work/remote"
digest=$(sha256sum "$work/remote" | cut -d' ' -f1)
reject 'oversized manifest refused' run
cp "$work/cipher/manifest.sha256.gpg" "$work/remote"
digest=$(sha256sum "$work/remote" | cut -d' ' -f1)
printf '%s\n' "$target" > "$work/race"
reject 'destination created during transfer is never overwritten' run
grep -qx 'do not overwrite' "$target" || fail 'racing destination replaced'
rm "$target" "$work/race"
run >/dev/null
cmp "$target" "$work/remote"
[[ -z $(find "$work/out" -maxdepth 1 -name '.fetch.*' -print -quit) ]] || fail 'success staging leaked'
pass 'retry after failures succeeds and leaves no own staging'
printf 'PASS %s manifest download checks\n' "$checks"
