#!/usr/bin/env bash
# Disposable recovery keys/data only; no network, production keys or imports.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
tool="$root/docker/backup-offsite/recover-file.sh"
work=$(mktemp -d)
cleanup() { gpgconf --homedir "$work/keyring" --kill all >/dev/null 2>&1 || true; rm -rf -- "$work"; }
trap cleanup EXIT
mkdir "$work/keyring" "$work/out" "$work/encrypted" "$work/temp"
gpg_cmd=(gpg --no-options --homedir "$work/keyring" --batch --no-tty --pinentry-mode loopback)
"${gpg_cmd[@]}" --passphrase '' --quick-generate-key 'Recovery fixture <fixture@example.invalid>' rsa2048 encr 0 >/dev/null 2>&1
fingerprint=$("${gpg_cmd[@]}" --with-colons --list-keys 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')
"${gpg_cmd[@]}" --export "$fingerprint" > "$work/public.gpg"
"${gpg_cmd[@]}" --passphrase '' --export-secret-keys "$fingerprint" > "$work/private.gpg"
printf 'synthetic exact offline recovery\n' | gzip > "$work/data.sql.gz"
bash "$root/docker/backup-offsite/encrypt.sh" "$work/public.gpg" "$fingerprint" "$work/data.sql.gz" "$work/encrypted" >/dev/null
cipher="$work/encrypted/data.sql.gz.gpg"
digest=$(sha256sum "$cipher" | cut -d' ' -f1)
checks=0
pass() { checks=$((checks + 1)); printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
run() { TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$fingerprint" "$cipher" "$digest" "${1:-1048576}" "$work/out" restored.sql.gz; }
reject() {
    local label=$1; shift
    if "$@" > "$work/log" 2>&1; then fail "$label"; fi
    [[ -z $(ls -A "$work/temp") && -z $(find "$work/out" -maxdepth 1 -name '.recover.*' -print -quit) ]] || fail 'private keyring or plaintext staging leaked'
    ! grep -q 'fixture-passphrase\|wrong-passphrase\|BEGIN PGP PRIVATE' "$work/log" || fail 'secret leaked'
    pass "$label"
}
run >/dev/null
cmp "$work/out/restored.sql.gz" "$work/data.sql.gz"
gzip -t "$work/out/restored.sql.gz"
[[ $(stat -c '%a' "$work/out/restored.sql.gz") == 600 && -z $(ls -A "$work/temp") ]] || fail 'permissions or keyring cleanup'
pass 'exact private plaintext recovery succeeds and temporary keyring is removed'
reject 'existing destination refused without mutation' run
cmp "$work/out/restored.sql.gz" "$work/data.sql.gz"; rm "$work/out/restored.sql.gz"
reject 'plaintext size limit refuses partial publication' run 1
[[ ! -e $work/out/restored.sql.gz ]] || fail 'partial plaintext published'
reject 'public-only key refused' env TMPDIR="$work/temp" bash "$tool" "$work/public.gpg" "$fingerprint" "$cipher" "$digest" 1048576 "$work/out" restored.sql.gz
reject 'wrong fingerprint refused' env TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$(printf A%.0s {1..40})" "$cipher" "$digest" 1048576 "$work/out" restored.sql.gz
reject 'wrong ciphertext hash refused' env TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$fingerprint" "$cipher" "$(printf a%.0s {1..64})" 1048576 "$work/out" restored.sql.gz
cp "$cipher" "$work/damaged.gpg"
# Damage only the integrity trailer; use its actual hash so GPG must detect it.
size=$(stat -c '%s' "$work/damaged.gpg")
head -c $((size - 12)) "$cipher" > "$work/damaged.gpg"
damaged_hash=$(sha256sum "$work/damaged.gpg" | cut -d' ' -f1)
reject 'damaged ciphertext never publishes plaintext despite a matching input hash' env TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$fingerprint" "$work/damaged.gpg" "$damaged_hash" 1048576 "$work/out" restored.sql.gz
[[ ! -e $work/out/restored.sql.gz ]] || fail 'damaged plaintext published'
chmod 644 "$work/private.gpg"
reject 'publicly readable recovery private key refused' run
chmod 600 "$work/private.gpg"
ln -s "$work/private.gpg" "$work/key-link"
reject 'symlink private key refused' env TMPDIR="$work/temp" bash "$tool" "$work/key-link" "$fingerprint" "$cipher" "$digest" 1048576 "$work/out" restored.sql.gz
reject 'output traversal refused' env TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$fingerprint" "$cipher" "$digest" 1048576 "$work/out" ../escape
# The source is not an encrypted message even though its hash is independently known.
plain_hash=$(sha256sum "$work/data.sql.gz" | cut -d' ' -f1)
reject 'unencrypted input refused' env TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$fingerprint" "$work/data.sql.gz" "$plain_hash" 1048576 "$work/out" restored.sql.gz
# Generate protected fixture key in the same disposable source keyring.
printf 'fixture-passphrase\n' > "$work/passphrase"
"${gpg_cmd[@]}" --passphrase-file "$work/passphrase" --quick-generate-key 'Protected recovery <protected@example.invalid>' rsa2048 encr 0 >/dev/null 2>&1
protected_fpr=$("${gpg_cmd[@]}" --with-colons --list-keys protected@example.invalid 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')
"${gpg_cmd[@]}" --export "$protected_fpr" > "$work/protected-public.gpg"
"${gpg_cmd[@]}" --passphrase-file "$work/passphrase" --export-secret-keys "$protected_fpr" > "$work/protected-private.gpg"
mkdir "$work/protected-encrypted"
bash "$root/docker/backup-offsite/encrypt.sh" "$work/protected-public.gpg" "$protected_fpr" "$work/data.sql.gz" "$work/protected-encrypted" >/dev/null
protected_cipher="$work/protected-encrypted/data.sql.gz.gpg"
protected_hash=$(sha256sum "$protected_cipher" | cut -d' ' -f1)
printf 'wrong-passphrase\n' > "$work/wrong-passphrase"
reject 'wrong passphrase refuses publication without leaking it' env TMPDIR="$work/temp" bash "$tool" "$work/protected-private.gpg" "$protected_fpr" "$protected_cipher" "$protected_hash" 1048576 "$work/out" restored.sql.gz "$work/wrong-passphrase"
TMPDIR="$work/temp" bash "$tool" "$work/protected-private.gpg" "$protected_fpr" "$protected_cipher" "$protected_hash" 1048576 "$work/out" restored.sql.gz "$work/passphrase" > "$work/log" 2>&1
cmp "$work/out/restored.sql.gz" "$work/data.sql.gz"
[[ -z $(ls -A "$work/temp") ]] || fail 'protected keyring leaked'
pass 'protected key recovers using private passphrase file descriptor, not argv or environment'
[[ -s $cipher && -s $work/private.gpg && -s $work/protected-private.gpg ]] || fail 'original source lost'
# Additional boundary, identity and AEAD coverage follows.
rm "$work/out/restored.sql.gz"
reject 'protected key without passphrase fails noninteractively' env TMPDIR="$work/temp" bash "$tool" "$work/protected-private.gpg" "$protected_fpr" "$protected_cipher" "$protected_hash" 1048576 "$work/out" restored.sql.gz
reject 'different private key cannot decrypt via ambient user keyring' env TMPDIR="$work/temp" bash "$tool" "$work/protected-private.gpg" "$protected_fpr" "$cipher" "$digest" 1048576 "$work/out" restored.sql.gz "$work/passphrase"
cat "$work/private.gpg" "$work/protected-private.gpg" > "$work/bundle.gpg"
reject 'multiple primary secret keys refused' env TMPDIR="$work/temp" bash "$tool" "$work/bundle.gpg" "$fingerprint" "$cipher" "$digest" 1048576 "$work/out" restored.sql.gz
for limit in 0 01 -1 '1+1' 107374182401; do reject "invalid plaintext ceiling refused: $limit" run "$limit"; done
ln -s "$work/missing" "$work/out/restored.sql.gz"
reject 'dangling output symlink refused' run
rm "$work/out/restored.sql.gz"
head -c 131072 /dev/zero > "$work/expanded.bin"
"${gpg_cmd[@]}" --trust-model always --compress-algo ZIP --recipient "$fingerprint" --encrypt < "$work/expanded.bin" > "$work/compressed.gpg" 2>/dev/null
compressed_hash=$(sha256sum "$work/compressed.gpg" | cut -d' ' -f1)
reject 'compressed OpenPGP payload expansion is bounded before publication' env TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$fingerprint" "$work/compressed.gpg" "$compressed_hash" 1024 "$work/out" expanded.bin
[[ ! -e $work/out/expanded.bin ]] || fail 'oversized expansion published'
"${gpg_cmd[@]}" --passphrase '' --quick-generate-key 'Subkey recovery <subkey@example.invalid>' rsa2048 sign 0 >/dev/null 2>&1
subkey_fpr=$("${gpg_cmd[@]}" --with-colons --list-keys subkey@example.invalid 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')
"${gpg_cmd[@]}" --passphrase '' --quick-add-key "$subkey_fpr" rsa2048 encr 0 >/dev/null 2>&1
"${gpg_cmd[@]}" --passphrase '' --export-secret-keys "$subkey_fpr" > "$work/subkey-private.gpg"
"${gpg_cmd[@]}" --trust-model always --recipient "$subkey_fpr" --encrypt < "$work/data.sql.gz" > "$work/subkey.gpg" 2>/dev/null
subkey_hash=$(sha256sum "$work/subkey.gpg" | cut -d' ' -f1)
TMPDIR="$work/temp" bash "$tool" "$work/subkey-private.gpg" "$subkey_fpr" "$work/subkey.gpg" "$subkey_hash" 1048576 "$work/out" subkey.sql.gz >/dev/null
cmp "$work/out/subkey.sql.gz" "$work/data.sql.gz"
[[ -z $(ls -A "$work/temp") ]] || fail 'subkey recovery keyring leaked'
pass 'encryption subkey resolves to the independently pinned primary fingerprint'
if gpg --dump-options | grep -x -- '--force-aead' >/dev/null; then
    "${gpg_cmd[@]}" --trust-model always --force-aead --cipher-algo AES256 --recipient "$fingerprint" --encrypt < "$work/data.sql.gz" > "$work/aead.gpg" 2>/dev/null
    aead_hash=$(sha256sum "$work/aead.gpg" | cut -d' ' -f1)
    TMPDIR="$work/temp" bash "$tool" "$work/private.gpg" "$fingerprint" "$work/aead.gpg" "$aead_hash" 1048576 "$work/out" aead.sql.gz >/dev/null
    cmp "$work/out/aead.sql.gz" "$work/data.sql.gz"
    [[ -z $(ls -A "$work/temp") ]] || fail 'AEAD keyring leaked'
    pass 'AEAD protected ciphertext recovers with integrity status on supported GPG'
fi
printf 'PASS %s offline recovery checks\n' "$checks"
