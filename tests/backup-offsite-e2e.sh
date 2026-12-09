#!/usr/bin/env bash
# Disposable TLS S3 fixture. No public ports, real credentials or external S3.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
mysql_restore=${BACKUP_TEST_MYSQL_RESTORE:-0}
besu_restore=${BACKUP_TEST_BESU_RESTORE:-0}
[[ $besu_restore == 0 || $besu_restore == 1 ]] || { echo "Invalid Besu fixture mode." >&2; exit 1; }
[[ $mysql_restore != 1 || $besu_restore != 1 ]] || { echo "Choose one recovery drill at a time." >&2; exit 1; }
[[ $mysql_restore == 0 || $mysql_restore == 1 ]] || { echo "Invalid MySQL fixture mode." >&2; exit 1; }
if [[ $mysql_restore == 1 ]]; then source "$root/tests/fixtures/backup-offsite/mysql.sh"; fi
if [[ $besu_restore == 1 ]]; then source "$root/tests/fixtures/backup-offsite/besu.sh"; fi
image=${BACKUP_TOOLS_IMAGE:-napay/backup-offsite:sip038-test}
work=$(mktemp -d)
run="sip038-$(openssl rand -hex 12)"
network="$run-net"; server="$run-s3"
cleanup() {
    if [[ $besu_restore == 1 ]]; then besu_restore_cleanup; fi
    if [[ $mysql_restore == 1 ]]; then mysql_restore_cleanup; fi
    docker rm -f "$server" >/dev/null 2>&1 || true
    docker network rm "$network" >/dev/null 2>&1 || true
    gpgconf --homedir "$work/recovery" --kill all >/dev/null 2>&1 || true
    rm -rf -- "$work"
}
trap cleanup EXIT
pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
mkdir -p "$work/recovery" "$work/out" "$work/storage/napay-test" "$work/download"
gpg_cmd=(gpg --no-options --homedir "$work/recovery" --batch --no-tty --pinentry-mode loopback --passphrase '')
"${gpg_cmd[@]}" --quick-generate-key 'S3 recovery fixture <fixture@example.invalid>' rsa2048 encr 0 >/dev/null 2>&1
fingerprint=$("${gpg_cmd[@]}" --with-colons --list-keys 2>/dev/null | awk -F: '$1=="fpr" { print $10; exit }')
"${gpg_cmd[@]}" --export "$fingerprint" > "$work/public.gpg"
if [[ $mysql_restore == 1 ]]; then
    mysql_restore_setup
else
    printf 'exact synthetic restore from TLS S3\n' | gzip > "$work/data.sql.gz"
fi
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=SIP038 test CA' \
    -keyout "$work/ca.key" -out "$work/ca.crt" >/dev/null 2>&1
openssl req -newkey rsa:2048 -nodes -subj '/CN=eu2.contabostorage.com' \
    -keyout "$work/server.key" -out "$work/server.csr" >/dev/null 2>&1
printf 'subjectAltName=DNS:eu2.contabostorage.com\nextendedKeyUsage=serverAuth\n' > "$work/extensions"
openssl x509 -req -in "$work/server.csr" -CA "$work/ca.crt" -CAkey "$work/ca.key" \
    -CAcreateserial -days 1 -extfile "$work/extensions" -out "$work/server.crt" >/dev/null 2>&1
cat > "$work/config.env" <<'EOF'
S3_ENDPOINT=https://eu2.contabostorage.com
S3_BUCKET=napay-test
S3_PREFIX=vps-a/napay
S3_REGION=default
S3_ACCESS_KEY_ID=fixture-access-key
S3_SECRET_ACCESS_KEY=fixture-secret-key
EOF
runtime=(--rm --user "$(id -u):$(id -g)" --read-only --cap-drop ALL --security-opt no-new-privileges \
    --memory 256m --cpus 1 --pids-limit 64 --tmpfs /tmp:rw,noexec,nosuid,nodev,size=32m)
docker run "${runtime[@]}" --network none \
    -v "$work/public.gpg:/inputs/public.gpg:ro" -v "$work/data.sql.gz:/inputs/data.sql.gz:ro" \
    -v "$work/out:/output" "$image" encrypt /inputs/public.gpg "$fingerprint" /inputs/data.sql.gz /output >/dev/null
cipher="$work/out/data.sql.gz.gpg"
[[ -s $cipher ]] || fail 'container encryption'
pass 'non-root read-only container encrypts without network or private recovery key'
docker run "${runtime[@]}" --network none -v "$work/config.env:/inputs/config.env:ro" \
    -v "$cipher:/inputs/data.sql.gz.gpg:ro" "$image" upload --check /inputs/config.env /inputs/data.sql.gz.gpg >/dev/null
pass 'container preflight succeeds with network disabled'
docker network create --internal "$network" >/dev/null
# Permit non-root port 443 in this disposable namespace only; publish nothing.
docker run -d --name "$server" --user "$(id -u):$(id -g)" --read-only --cap-drop ALL \
    --sysctl net.ipv4.ip_unprivileged_port_start=0 \
    --security-opt no-new-privileges --memory 256m --cpus 1 --pids-limit 64 \
    --tmpfs /tmp:rw,noexec,nosuid,nodev,size=32m --network "$network" \
    --network-alias eu2.contabostorage.com --network-alias wrong.contabostorage.com \
    -v "$work/storage:/storage" -v "$work/server.crt:/tls/server.crt:ro" \
    -v "$work/server.key:/tls/server.key:ro" --entrypoint rclone "$image" serve s3 /storage \
    --addr :443 --cert /tls/server.crt --key /tls/server.key \
    --auth-key fixture-access-key,fixture-secret-key --min-tls-version tls1.2 >/dev/null
upload() {
    local config=$1; shift
    docker run "${runtime[@]}" --network "$network" -v "$config:/inputs/config.env:ro" \
        -v "$cipher:/inputs/data.sql.gz.gpg:ro" -v "$work/ca.crt:/inputs/ca.crt:ro" \
        "$image" upload /inputs/config.env /inputs/data.sql.gz.gpg "$@"
}
upload "$work/config.env" /inputs/ca.crt > "$work/upload.log" 2>&1 || { cat "$work/upload.log"; fail 'real TLS S3 upload'; }
digest=$(sha256sum "$cipher" | cut -d' ' -f1)
object="vps-a/napay/$digest-data.sql.gz.gpg"
remote="$work/storage/napay-test/$object"
cmp "$cipher" "$remote" || fail 'stored ciphertext mismatch'
pass 'real rclone uploads ciphertext to isolated TLS S3 with trusted CA'
upload "$work/config.env" /inputs/ca.crt >/dev/null
cmp "$cipher" "$remote" || fail 'retry changed remote bytes'
pass 'identical retry succeeds without changing encrypted content'
if upload "$work/config.env" > "$work/rejected.log" 2>&1; then fail 'untrusted TLS accepted'; fi
pass 'untrusted TLS certificate rejected without verification bypass'
sed 's/eu2.contabostorage.com/wrong.contabostorage.com/' "$work/config.env" > "$work/wrong.env"
if upload "$work/wrong.env" /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'wrong hostname accepted'; fi
pass 'TLS hostname mismatch rejected with otherwise trusted CA'
sed 's/fixture-secret-key/incorrect-secret-key/' "$work/config.env" > "$work/denied.env"
if upload "$work/denied.env" /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'invalid credentials accepted'; fi
pass 'invalid S3 credentials refused by the real fixture server'
cat > "$work/restore.conf" <<'EOF'
[offsite]
type = s3
provider = Other
env_auth = false
endpoint = https://eu2.contabostorage.com
region = default
access_key_id = fixture-access-key
secret_access_key = fixture-secret-key
EOF
docker run "${runtime[@]}" --network "$network" -v "$work/restore.conf:/inputs/restore.conf:ro" \
    -v "$work/ca.crt:/inputs/ca.crt:ro" -v "$work/download:/download" --entrypoint rclone "$image" \
    copyto "offsite:napay-test/$object" /download/recovered.gpg --config /inputs/restore.conf \
    --ca-cert /inputs/ca.crt --retries 1 --timeout 10s >/dev/null 2>&1
"${gpg_cmd[@]}" --decrypt "$work/download/recovered.gpg" > "$work/restored.gz" 2>/dev/null
cmp "$work/restored.gz" "$work/data.sql.gz" || fail 'downloaded recovery mismatch'
gzip -t "$work/restored.gz"
pass 'download, offline decryption and exact original-byte recovery succeed'
# C1: sealed pair + encrypted completion manifest, using the same real TLS fixture.
extra_mounts=(); extra_inputs=()
if [[ $besu_restore == 1 ]]; then
    besu_restore_setup
    extra_mounts=(-v "$work/chain.tar.gz:/inputs/chain.tar.gz:ro")
    extra_inputs=(/inputs/chain.tar.gz)
fi
mkdir "$work/sets" "$work/state"
printf 'second synthetic database\n' | gzip > "$work/second.sql.gz"
docker run "${runtime[@]}" --network none \
    -v "$work/public.gpg:/inputs/public.gpg:ro" -v "$work/data.sql.gz:/inputs/data.sql.gz:ro" \
    -v "$work/second.sql.gz:/inputs/second.sql.gz:ro" -v "$work/sets:/sets" "${extra_mounts[@]}" "$image" \
    seal-set /inputs/public.gpg "$fingerprint" /sets /inputs/data.sql.gz /inputs/second.sql.gz "${extra_inputs[@]}" >/dev/null
sealed=$(find "$work/sets" -mindepth 1 -maxdepth 1 -type d)
set_upload() {
    local network_option=$1; shift
    docker run "${runtime[@]}" --network "$network_option" \
        -v "$work/config.env:/inputs/config.env:ro" -v "$work/public.gpg:/inputs/public.gpg:ro" \
        -v "$work/ca.crt:/inputs/ca.crt:ro" -v "$sealed:/sealed:ro" -v "$work/state:/state" \
        "$image" upload-set "$@" /inputs/config.env /inputs/public.gpg "$fingerprint" /sealed /state /inputs/ca.crt
}
set_upload none --check >/dev/null
[[ -z $(find "$work/state" -name complete.receipt -print -quit) ]] || fail 'offline set preflight receipt'
pass 'non-root complete-set preflight prepares a durable encrypted manifest without network'
set_upload "$network" >/dev/null
context=$(find "$work/state" -mindepth 1 -maxdepth 1 -type d -name 'upload-*')
[[ -s $context/complete.receipt && $(stat -c '%a' "$context/complete.receipt") == 600 ]] || fail 'set completion receipt'
while read -r hash member; do
    cmp "$sealed/$member" "$work/storage/napay-test/vps-a/napay/$hash-$member" || fail 'set remote member mismatch'
done < "$sealed/manifest.sha256"
manifest_hash=$(sha256sum "$context/manifest.sha256.gpg" | cut -d' ' -f1)
manifest_object="vps-a/napay/$manifest_hash-manifest.sha256.gpg"
cmp "$context/manifest.sha256.gpg" "$work/storage/napay-test/$manifest_object"
pass 'real TLS S3 holds every sealed member and encrypted manifest before local receipt'
# E2: production ciphertext-only fetch command, without a recovery key mount.
mkdir "$work/fetch" "$work/fetch-failed"
fetch_manifest() {
    local network_option=$1 config_file=$2 destination_dir=$3; shift 3
    docker run "${runtime[@]}" --network "$network_option" \
        -v "$config_file:/inputs/config.env:ro" -v "$work/ca.crt:/inputs/ca.crt:ro" \
        -v "$destination_dir:/download" "$image" fetch-manifest "$@"
}
fetch_manifest none "$work/config.env" "$work/fetch" --check \
    /inputs/config.env "$manifest_hash" /download /inputs/ca.crt >/dev/null
[[ -z $(ls -A "$work/fetch") ]] || fail 'manifest preflight mutated destination'
pass 'manifest-fetch preflight validates with network disabled and no output mutation'
fetch_manifest "$network" "$work/config.env" "$work/fetch" \
    /inputs/config.env "$manifest_hash" /download /inputs/ca.crt >/dev/null
fetched="$work/fetch/$manifest_hash-manifest.sha256.gpg"
cmp "$fetched" "$context/manifest.sha256.gpg"
[[ $(stat -c '%a' "$fetched") == 600 ]] || fail 'fetched manifest permissions'
pass 'manifest-fetch retrieves exact private ciphertext over verified TLS without a recovery key'
if fetch_manifest "$network" "$work/config.env" "$work/fetch" \
    /inputs/config.env "$manifest_hash" /download /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'manifest overwrite accepted'; fi
cmp "$fetched" "$context/manifest.sha256.gpg"
pass 'manifest-fetch refuses an existing destination without changing it'
if fetch_manifest "$network" "$work/config.env" "$work/fetch-failed" \
    /inputs/config.env "$manifest_hash" /download > "$work/rejected.log" 2>&1; then fail 'manifest untrusted TLS accepted'; fi
pass 'manifest-fetch refuses an untrusted TLS certificate'
if fetch_manifest "$network" "$work/wrong.env" "$work/fetch-failed" \
    /inputs/config.env "$manifest_hash" /download /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'manifest wrong TLS hostname accepted'; fi
pass 'manifest-fetch refuses TLS hostname mismatch'
if fetch_manifest "$network" "$work/denied.env" "$work/fetch-failed" \
    /inputs/config.env "$manifest_hash" /download /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'manifest invalid credentials accepted'; fi
pass 'manifest-fetch refuses invalid S3 credentials'
printf 'tampered manifest bytes\n' > "$work/storage/napay-test/$manifest_object"
if fetch_manifest "$network" "$work/config.env" "$work/fetch-failed" \
    /inputs/config.env "$manifest_hash" /download /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'manifest wrong SHA accepted'; fi
cp "$context/manifest.sha256.gpg" "$work/storage/napay-test/$manifest_object"
[[ -z $(ls -A "$work/fetch-failed") ]] || fail 'failed download published ciphertext or leaked staging'
! grep -q 'fixture-secret-key\|signed-url' "$work/rejected.log" || fail 'manifest SDK detail leaked'
pass 'manifest-fetch refuses tampered remote bytes and leaves no failed-output staging'
head -c 65537 /dev/zero > "$work/oversized-manifest"
oversized_hash=$(sha256sum "$work/oversized-manifest" | cut -d' ' -f1)
cp "$work/oversized-manifest" "$work/storage/napay-test/vps-a/napay/$oversized_hash-manifest.sha256.gpg"
if fetch_manifest "$network" "$work/config.env" "$work/fetch-failed" \
    /inputs/config.env "$oversized_hash" /download /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'oversized manifest accepted'; fi
[[ -z $(ls -A "$work/fetch-failed") ]] || fail 'oversized download published or leaked staging'
pass 'manifest-fetch refuses an oversized object even when its expected hash matches'
docker run "${runtime[@]}" --network "$network" -v "$work/restore.conf:/inputs/restore.conf:ro" \
    -v "$work/ca.crt:/inputs/ca.crt:ro" -v "$work/download:/download" --entrypoint rclone "$image" \
    copyto "offsite:napay-test/$manifest_object" /download/manifest.gpg --config /inputs/restore.conf \
    --ca-cert /inputs/ca.crt --retries 1 --timeout 10s >/dev/null 2>&1
"${gpg_cmd[@]}" --decrypt "$work/download/manifest.gpg" > "$work/download/manifest.sha256" 2>/dev/null
cmp "$sealed/manifest.sha256" "$work/download/manifest.sha256"
pass 'downloaded encrypted manifest decrypts to the exact original set index'
source_manifest_hash=$(sed -n 's/^source_sha256=//p' "$context/complete.receipt")
docker run "${runtime[@]}" --network none \
    -v "$work/download/manifest.sha256:/inputs/manifest.sha256:ro" "$image" \
    verify-manifest /inputs/manifest.sha256 "$source_manifest_hash" > "$work/verified-member-report"
[[ $(wc -l < "$work/verified-member-report") == $(( $(wc -l < "$sealed/manifest.sha256") + 1 )) ]] || fail 'downloaded manifest member report'
pass 'offline manifest validator checks the recovered TLS set index against receipt evidence'
# E3b: fetch one selected ciphertext, never plaintext or an archive import.
mkdir "$work/member-fetch" "$work/member-failed"
fetch_member_fixture() {
    local network_option=$1 selected=$2 limit=$3 destination_dir=$4; shift 4
    docker run "${runtime[@]}" --network "$network_option" \
        -v "$work/config.env:/inputs/config.env:ro" -v "$work/ca.crt:/inputs/ca.crt:ro" \
        -v "$work/download/manifest.sha256:/inputs/manifest.sha256:ro" \
        -v "$destination_dir:/download" "$image" fetch-member "$@" /inputs/config.env \
        /inputs/manifest.sha256 "$source_manifest_hash" "$selected" "$limit" /download /inputs/ca.crt
}
fetch_member_fixture none data.sql.gz.gpg 1048576 "$work/member-fetch" --check >/dev/null
[[ -z $(ls -A "$work/member-fetch") ]] || fail 'member preflight mutated destination'
pass 'member-fetch preflight verifies selected member with network disabled and no output mutation'
fetch_member_fixture "$network" data.sql.gz.gpg 1048576 "$work/member-fetch" >/dev/null
member_hash=$(awk '$2=="data.sql.gz.gpg" {print $1}' "$sealed/manifest.sha256")
fetched_member="$work/member-fetch/$member_hash-data.sql.gz.gpg"
cmp "$fetched_member" "$sealed/data.sql.gz.gpg"
[[ $(stat -c '%a' "$fetched_member") == 600 ]] || fail 'fetched member permissions'
pass 'member-fetch recovers exact selected C1 ciphertext over TLS with no recovery key or source dump'
if fetch_member_fixture "$network" data.sql.gz.gpg 1048576 "$work/member-fetch" > "$work/rejected.log" 2>&1; then fail 'member overwrite accepted'; fi
cmp "$fetched_member" "$sealed/data.sql.gz.gpg"
pass 'member-fetch refuses existing output without changing it'
if fetch_member_fixture none absent.gpg 1048576 "$work/member-failed" > "$work/rejected.log" 2>&1; then fail 'absent member accepted'; fi
[[ -z $(ls -A "$work/member-failed") ]] || fail 'absent member changed output'
pass 'member-fetch refuses an unlisted member while networking is disabled'
if fetch_member_fixture "$network" data.sql.gz.gpg 1 "$work/member-failed" > "$work/rejected.log" 2>&1; then fail 'member byte limit bypassed'; fi
[[ -z $(ls -A "$work/member-failed") ]] || fail 'bounded member failure published output or leaked staging'
pass 'member-fetch enforces an explicit byte ceiling against real TLS S3 without publishing partial output'
# E3c: the recovery key is mounted only in separate network-none containers.
"${gpg_cmd[@]}" --export-secret-keys "$fingerprint" > "$work/recovery-private.gpg"
mkdir "$work/offline-recovered"
docker run "${runtime[@]}" --network none \
    -v "$work/recovery-private.gpg:/inputs/private.gpg:ro" \
    -v "$work/fetch/$manifest_hash-manifest.sha256.gpg:/inputs/manifest.gpg:ro" \
    -v "$work/offline-recovered:/recovered" "$image" recover-file /inputs/private.gpg \
    "$fingerprint" /inputs/manifest.gpg "$manifest_hash" 65536 /recovered manifest.sha256 >/dev/null
cmp "$work/offline-recovered/manifest.sha256" "$sealed/manifest.sha256"
docker run "${runtime[@]}" --network none \
    -v "$work/offline-recovered/manifest.sha256:/inputs/manifest.sha256:ro" "$image" \
    verify-manifest /inputs/manifest.sha256 "$source_manifest_hash" > "$work/offline-verified-report"
pass 'recover-file decrypts downloaded manifest offline and its plaintext matches independent receipt evidence'
docker run "${runtime[@]}" --network none \
    -v "$work/recovery-private.gpg:/inputs/private.gpg:ro" -v "$fetched_member:/inputs/member.gpg:ro" \
    -v "$work/offline-recovered:/recovered" "$image" recover-file /inputs/private.gpg \
    "$fingerprint" /inputs/member.gpg "$member_hash" 1048576 /recovered data.sql.gz >/dev/null
cmp "$work/offline-recovered/data.sql.gz" "$work/data.sql.gz"
gzip -t "$work/offline-recovered/data.sql.gz"
pass 'recover-file decrypts selected TLS ciphertext to exact original gzip bytes without an importer'
member_size=$(stat -c '%s' "$fetched_member")
head -c $((member_size - 12)) "$fetched_member" > "$work/damaged-recovery.gpg"
damaged_hash=$(sha256sum "$work/damaged-recovery.gpg" | cut -d' ' -f1)
if docker run "${runtime[@]}" --network none \
    -v "$work/recovery-private.gpg:/inputs/private.gpg:ro" -v "$work/damaged-recovery.gpg:/inputs/member.gpg:ro" \
    -v "$work/offline-recovered:/recovered" "$image" recover-file /inputs/private.gpg \
    "$fingerprint" /inputs/member.gpg "$damaged_hash" 1048576 /recovered damaged.sql.gz > "$work/rejected.log" 2>&1; then fail 'corrupt recovery accepted'; fi
[[ ! -e $work/offline-recovered/damaged.sql.gz \
    && -z $(find "$work/offline-recovered" -maxdepth 1 -name '.recover.*' -print -quit) ]] || fail 'corrupt recovery plaintext leaked'
pass 'recover-file refuses damaged ciphertext even with matching input hash and cleans unpublished plaintext'
if [[ $mysql_restore == 1 ]]; then mysql_restore_verify; fi
if [[ $besu_restore == 1 ]]; then besu_restore_verify; fi
cp "$context/complete.receipt" "$work/receipt-before-retry"
set_upload "$network" >/dev/null
cmp "$context/complete.receipt" "$work/receipt-before-retry"
[[ $(sha256sum "$context/manifest.sha256.gpg" | cut -d' ' -f1) == "$manifest_hash" ]] || fail 'set retry manifest identity'
pass 'real TLS set retry retains encrypted manifest and completion receipt bytes'
printf 'different remote bytes\n' > "$remote"
if upload "$work/config.env" /inputs/ca.crt > "$work/rejected.log" 2>&1; then fail 'different existing object overwritten'; fi
grep -q '^different remote bytes$' "$remote" || fail 'remote collision changed'
pass 'different existing remote object is not overwritten'
[[ $(docker inspect --format '{{len .HostConfig.PortBindings}}' "$server") == 0 ]] || fail 'public server port'
pass 'fixture publishes no host ports and uses only an internal Docker network'
