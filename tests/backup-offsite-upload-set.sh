#!/usr/bin/env bash
# Real disposable GPG envelopes and an immutable filesystem-backed S3 client mock.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
tool="$root/docker/backup-offsite/upload-set.sh"
work=$(mktemp -d)
cleanup() { gpgconf --homedir "$work/recovery" --kill all >/dev/null 2>&1 || true; rm -rf -- "$work"; }
trap cleanup EXIT
mkdir "$work/recovery" "$work/sets" "$work/state" "$work/bin" "$work/remote"
gpg_cmd=(gpg --no-options --homedir "$work/recovery" --batch --no-tty --pinentry-mode loopback --passphrase '')
"${gpg_cmd[@]}" --quick-generate-key 'Set fixture <fixture@example.invalid>' rsa2048 encr 0 >/dev/null 2>&1
fingerprint=$("${gpg_cmd[@]}" --with-colons --list-keys 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')
"${gpg_cmd[@]}" --export "$fingerprint" > "$work/public.gpg"
"${gpg_cmd[@]}" --export-secret-keys "$fingerprint" > "$work/private.gpg"
printf 'synthetic database A\n' > "$work/a.sql.gz"
printf 'synthetic database B\n' > "$work/b.sql.gz"
bash "$root/docker/backup-offsite/seal-set.sh" "$work/public.gpg" "$fingerprint" "$work/sets" "$work/a.sql.gz" "$work/b.sql.gz" >/dev/null
set_dir=$(find "$work/sets" -mindepth 1 -maxdepth 1 -type d)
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
[[ $1 == copyto && $3 == offsite:napay-test/vps-a/napay/* ]] || exit 81
name=${3##*/}
printf '%s\n' "$name" >> "$work/calls"
if [[ -f $work/fail-on && $name == *"$(cat "$work/fail-on")" ]]; then
    printf 'fixture-secret-key signed-url-private-detail\n' >&2; exit 42
fi
if [[ -e $work/remote/$name ]]; then cmp -s "$2" "$work/remote/$name"; else cp "$2" "$work/remote/$name"; fi
MOCK
} > "$work/bin/rclone"
chmod 700 "$work/bin/rclone"
export PATH="$work/bin:$PATH"
checks=0
pass() { checks=$((checks + 1)); printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
run() { bash "$tool" "$work/config.env" "$work/public.gpg" "$fingerprint" "$set_dir" "$work/state"; }
check() { bash "$tool" --check "$work/config.env" "$work/public.gpg" "$fingerprint" "$set_dir" "$work/state"; }
no_receipt() { [[ -z $(find "$work/state" -name complete.receipt -print -quit) ]]; }
reject() {
 local label=$1; shift
 rm -f "$work/calls"
 if "$@" > "$work/log" 2>&1; then fail "$label"; fi
 [[ ! -e $work/calls ]] || fail 'invalid input contacted S3'
 pass "$label"
}
check > "$work/log" 2>&1
[[ ! -e $work/calls ]] && no_receipt || fail 'preflight uploaded or wrote receipt'
context=$(find "$work/state" -mindepth 1 -maxdepth 1 -type d -name 'upload-*')
[[ -f $context/manifest.sha256.gpg && $(stat -c '%a' "$context") == 700 ]] || fail 'private durable context'
pass 'offline preflight prepares a private manifest context without network or receipt'
"${gpg_cmd[@]}" --decrypt "$context/manifest.sha256.gpg" > "$work/recovered-manifest" 2>/dev/null
cmp "$work/recovered-manifest" "$set_dir/manifest.sha256"
pass 'encrypted remote manifest recovers the exact sealed manifest'
envelope_hash=$(sha256sum "$context/manifest.sha256.gpg" | cut -d' ' -f1)
check >/dev/null
[[ $(sha256sum "$context/manifest.sha256.gpg" | cut -d' ' -f1) == "$envelope_hash" ]] || fail 'preflight regenerated ciphertext'
pass 'repeated preparation retains the identical encrypted manifest'
printf 'b.sql.gz.gpg\n' > "$work/fail-on"
if run > "$work/log" 2>&1; then fail 'partial transfer failure hidden'; fi
no_receipt && [[ $(wc -l < "$work/calls") == 2 ]] || fail 'receipt or manifest published after member failure'
! grep -q 'fixture-secret-key\|signed-url-private-detail' "$work/log" || fail 'client output leaked'
[[ $(find "$work/remote" -type f | wc -l) == 1 ]] || fail 'partial transfer fixture'
pass 'mid-set failure preserves uploaded members and writes no receipt or remote manifest'
rm -f "$work/fail-on" "$work/calls"
run >/dev/null
[[ $(wc -l < "$work/calls") == 3 && $(tail -n1 "$work/calls") == "$envelope_hash-manifest.sha256.gpg" ]] || fail 'manifest upload ordering'
[[ -s $context/complete.receipt && $(stat -c '%a' "$context/complete.receipt") == 600 ]] || fail 'private receipt'
pass 'retry uploads all members, manifest last, then publishes owner-only receipt'
cp "$context/complete.receipt" "$work/receipt-copy"
first=$(head -n1 "$work/calls"); rm "$work/remote/$first"; rm "$work/calls"
run >/dev/null
[[ -s $work/remote/$first && $(wc -l < "$work/calls") == 3 ]] || fail 'receipt incorrectly skipped remote confirmation'
cmp "$context/complete.receipt" "$work/receipt-copy"
pass 'historical receipt does not skip remote reconfirmation or change retry bytes'
printf 'manifest.sha256.gpg\n' > "$work/fail-on"
mkdir "$work/failing-state"
if bash "$tool" "$work/config.env" "$work/public.gpg" "$fingerprint" "$set_dir" "$work/failing-state" > "$work/log" 2>&1; then fail 'manifest failure hidden'; fi
[[ -z $(find "$work/failing-state" -name complete.receipt -print -quit) ]] || fail 'receipt after manifest failure'
pass 'final manifest upload failure never creates a completion receipt'
rm -f "$work/fail-on"
printf 'corrupt\n' >> "$context/complete.receipt"
reject 'corrupt completion receipt rejected before network' run
cp "$work/receipt-copy" "$context/complete.receipt"
cp "$context/manifest.sha256.gpg" "$work/envelope-copy"
printf 'corrupt\n' >> "$context/manifest.sha256.gpg"
reject 'cached encrypted manifest corruption rejected before network' run
cp "$work/envelope-copy" "$context/manifest.sha256.gpg"
cp "$set_dir/b.sql.gz.gpg" "$work/member-copy"
printf 'corrupt\n' >> "$set_dir/b.sql.gz.gpg"
reject 'corrupt second archive prevents even the first network request' run
cp "$work/member-copy" "$set_dir/b.sql.gz.gpg"
printf 'b.sql.gz.gpg\n' > "$work/fail-on"
if run > "$work/log" 2>&1; then fail 'failed retry hidden by historical receipt'; fi
cmp "$context/complete.receipt" "$work/receipt-copy"
pass 'failed retry is nonzero while preserving its historical success receipt'
rm -f "$work/fail-on"
cp "$set_dir/manifest.sha256" "$work/manifest-copy"
printf 'plaintext pretending to be ciphertext\n' > "$set_dir/b.sql.gz.gpg"
(cd "$set_dir" && sha256sum a.sql.gz.gpg b.sql.gz.gpg) > "$set_dir/manifest.sha256"
reject 'plaintext member with matching checksums refused before any upload' run
cp "$work/member-copy" "$set_dir/b.sql.gz.gpg"
cp "$work/manifest-copy" "$set_dir/manifest.sha256"
cp "$context/source.sha256" "$work/source-hash-copy"
printf 'malformed metadata\n' > "$context/source.sha256"
reject 'malformed cached sidecar rejected before network' run
cp "$work/source-hash-copy" "$context/source.sha256"
cp "$work/config.env" "$work/config-copy"
sed -i 's/fixture-secret-key/rotated-fixture-key/' "$work/config.env"
rm -f "$work/calls"
check >/dev/null
[[ ! -e $work/calls && $(find "$work/state" -maxdepth 1 -name 'upload-*' -type d | wc -l) == 2 ]] || fail 'rotated config reused old completion context'
cp "$work/config-copy" "$work/config.env"
pass 'configuration rotation gets a distinct prepared context without network'
reject 'private recovery key refused even with an existing valid context' \
 bash "$tool" "$work/config.env" "$work/private.gpg" "$fingerprint" "$set_dir" "$work/state"
reject 'wrong fingerprint refused before network' \
 bash "$tool" "$work/config.env" "$work/public.gpg" 0000000000000000000000000000000000000000 "$set_dir" "$work/state"
chmod 755 "$work/state"
reject 'public upload state refused' run
chmod 700 "$work/state"
ln -s "$work/state" "$work/state-link"
reject 'symlink upload state refused' bash "$tool" "$work/config.env" "$work/public.gpg" "$fingerprint" "$set_dir" "$work/state-link"
reject 'state inside the sealed set refused' bash "$tool" "$work/config.env" "$work/public.gpg" "$fingerprint" "$set_dir" "$set_dir"
exec {held}< "$work/state"
flock -n "$held"
reject 'concurrent operation on the same state refused without network' run
exec {held}<&-
rm -f "$work/calls"
run >/dev/null
pass 'queue lock is released after failures and successful runs'
[[ -s $work/a.sql.gz && -s $work/b.sql.gz && -s $set_dir/manifest.sha256 && -s $context/manifest.sha256.gpg ]]
bash "$root/docker/backup-offsite/seal-set.sh" --verify "$set_dir" >/dev/null
[[ -z $(find "$work/state" -maxdepth 1 -name '.preparing.*' -print -quit) ]] || fail 'staging directory leaked'
pass 'all original backups and sealed files retained; own staging cleaned'
bash "$root/docker/backup-offsite/catalog-state.sh" "$work/state" > "$work/catalog"
[[ $(wc -l < "$work/catalog") == 3 ]] || fail 'catalog lost a real C1 context'
grep -q 'historical_complete$' "$work/catalog" && grep -q 'prepared$' "$work/catalog" || fail 'catalog misclassified real C1 state'
pass 'offline catalog accepts real completed and rotated prepared C1 contexts'
bash "$root/docker/backup-offsite/verify-manifest.sh" "$set_dir/manifest.sha256" "$(sha256sum "$set_dir/manifest.sha256" | cut -d" " -f1)" > "$work/member-report"
[[ $(wc -l < "$work/member-report") == 3 ]] || fail 'manifest validator lost C1 members'
pass 'offline validator accepts the actual sealed C1 manifest'
printf 'PASS %s complete-set upload checks\n' "$checks"
