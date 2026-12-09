#!/usr/bin/env bash
# Real sealed C1 fixture, mocked network: exercise member selection and bounds.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
tool="$root/docker/backup-offsite/fetch-member.sh"
work=$(mktemp -d)
cleanup() { gpgconf --homedir "$work/recovery" --kill all >/dev/null 2>&1 || true; rm -rf -- "$work"; }
trap cleanup EXIT
mkdir "$work/recovery" "$work/sets" "$work/out" "$work/bin"
gpg_cmd=(gpg --no-options --homedir "$work/recovery" --batch --no-tty --pinentry-mode loopback --passphrase '')
"${gpg_cmd[@]}" --quick-generate-key 'Member fixture <fixture@example.invalid>' rsa2048 encr 0 >/dev/null 2>&1
fingerprint=$("${gpg_cmd[@]}" --with-colons --list-keys 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')
"${gpg_cmd[@]}" --export "$fingerprint" > "$work/public.gpg"
printf 'synthetic data\n' | gzip > "$work/data.sql.gz"
bash "$root/docker/backup-offsite/seal-set.sh" "$work/public.gpg" "$fingerprint" "$work/sets" "$work/data.sql.gz" >/dev/null
sealed=$(find "$work/sets" -mindepth 1 -maxdepth 1 -type d)
cp "$sealed/manifest.sha256" "$work/manifest"
manifest_hash=$(sha256sum "$work/manifest" | cut -d' ' -f1)
read -r digest member < "$work/manifest"
cp "$sealed/$member" "$work/remote"
target="$work/out/$digest-$member"
cat > "$work/config.env" <<'ENV'
S3_ENDPOINT=https://eu2.contabostorage.com
S3_BUCKET=napay-test
S3_PREFIX=vps-a/napay
S3_REGION=default
S3_ACCESS_KEY_ID=fixture-access-key
S3_SECRET_ACCESS_KEY=fixture-secret-key
ENV
{
    printf '#!/usr/bin/env bash\nset -euo pipefail\nwork=%q\nexpected=%q\n' "$work" "offsite:napay-test/vps-a/napay/$digest-$member"
    cat <<'MOCK'
[[ $1 == cat && $2 == "$expected" ]] || exit 81
printf '%s\n' "$@" > "$work/calls"
if [[ -f $work/failure ]]; then printf 'partial'; printf 'fixture-secret-key\n' >&2; exit 42; fi
cat "$work/remote"
MOCK
} > "$work/bin/rclone"
chmod 700 "$work/bin/rclone"
export PATH="$work/bin:$PATH"
checks=0
pass() { checks=$((checks + 1)); printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
run() { bash "$tool" "$work/config.env" "$work/manifest" "$manifest_hash" "$member" "${1:-1048576}" "$work/out"; }
reject() {
    local label=$1; shift
    if "$@" > "$work/log" 2>&1; then fail "$label"; fi
    [[ -z $(find "$work/out" -maxdepth 1 -name '.fetch.*' -print -quit) ]] || fail 'staging leaked'
    ! grep -q 'fixture-secret-key' "$work/log" || fail 'client diagnostics leaked'
    pass "$label"
}
bash "$tool" --check "$work/config.env" "$work/manifest" "$manifest_hash" "$member" 1048576 "$work/out" >/dev/null
[[ ! -e $work/calls && -z $(ls -A "$work/out") ]] || fail 'preflight side effects'
pass 'verified member preflight is offline without output mutation'
run >/dev/null
cmp "$target" "$sealed/$member"
[[ $(stat -c '%a' "$target") == 600 ]] || fail 'ciphertext not private'
pass 'selected actual C1 ciphertext downloaded with private atomic publication'
reject 'existing member destination refused' run
cmp "$target" "$sealed/$member"; rm "$target" "$work/calls"
for invalid in 0 01 -1 107374182401 9999999999999999999999 '1+1'; do
    reject "invalid byte limit refused: $invalid" run "$invalid"
    [[ ! -e $work/calls ]] || fail 'invalid bound reached client'
done
reject 'unknown member refused before network' bash "$tool" "$work/config.env" "$work/manifest" "$manifest_hash" absent.gpg 1048576 "$work/out"
reject 'member traversal refused before network' bash "$tool" "$work/config.env" "$work/manifest" "$manifest_hash" ../escape.gpg 1048576 "$work/out"
printf 'corrupt\n' >> "$work/manifest"
reject 'changed plaintext manifest refused before network' run
[[ ! -e $work/calls ]] || fail 'invalid manifest reached client'
cp "$sealed/manifest.sha256" "$work/manifest"
reject 'explicit transfer limit enforced below ciphertext size' run 1
[[ ! -e $target ]] || fail 'oversized member published'
touch "$work/failure"
reject 'partial client failure leaves no destination and redacts SDK output' run
rm "$work/failure"
printf 'tampered bytes\n' > "$work/remote"
reject 'member checksum mismatch refuses publication' run
[[ ! -e $target ]] || fail 'corrupt member published'
cp "$sealed/$member" "$work/remote"
run >/dev/null
cmp "$target" "$sealed/$member"
pass 'retry after failures recovers exact ciphertext without changing sealed source'
printf 'PASS %s member download checks\n' "$checks"
