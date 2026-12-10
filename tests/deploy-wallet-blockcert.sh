#!/usr/bin/env bash
# deploy-wallet.sh --check con la configurazione BlockCert facoltativa (SIP-047): spenta, completa o a metà.
# Solo valori sintetici in una cartella temporanea privata; --check non costruisce né avvia nulla.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -m 700 "$work/private"
printf 'x%.0s' {1..40} > "$work/private/indexer"
printf 'a%.0s' {1..64} > "$work/private/realtime"
printf 'COOKIE_VALIDATION_KEY=k\nENCRYPT_SECRET_KEY=k\nENCRYPT_SECRET_IV=k\n' > "$work/private/app.env"
printf 't%.0s' {1..48} > "$work/private/blockcert"
printf 'short' > "$work/private/short"
chmod 644 "$work/private/blockcert" "$work/private/short"
base="MYSQL_DATABASE=napay
MYSQL_USER=napay
MYSQL_PASSWORD=pw
MYSQL_ROOT_PASSWORD=root
APP_ENV=prod
WALLET_CHAIN_RPC_URL=https://rpc.example.invalid
WALLET_CHAIN_ID=2118
WALLET_TTS_TOKEN_ADDRESS=0x$(printf 'ab%.0s' {1..20})
WALLET_INDEXER_SECRET_FILE=$work/private/indexer
WALLET_REALTIME_KEY_FILE=$work/private/realtime
WALLET_APP_ENV_FILE=$work/private/app.env"
registry="0x$(printf 'cd%.0s' {1..20})"
checks=0
run() { printf '%s\n%s\n' "$base" "$1" > "$work/env"; chmod 600 "$work/env"; bash "$root/deploy-wallet.sh" "$work/env" --check > "$work/out" 2>&1; }
ok() { if run "$1"; then checks=$((checks + 1)); else cat "$work/out" >&2; echo "FAIL: $2" >&2; exit 1; fi; }
ko() { if run "$1"; then echo "FAIL: $2 (accepted)" >&2; exit 1; fi; grep -q "$3" "$work/out" || { cat "$work/out" >&2; echo "FAIL: $2 (message)" >&2; exit 1; }
       ! grep -q "$(cat "$work/private/blockcert")" "$work/out" || { echo "FAIL: $2 (credential printed)" >&2; exit 1; }; checks=$((checks + 1)); }

ok '' 'BlockCert off: deploy check passes'
full="WALLET_BLOCKCERT_URL=https://blockcert.example.invalid
WALLET_BLOCKCERT_REGISTRY_ADDRESS=$registry
WALLET_BLOCKCERT_TOKEN_FILE=$work/private/blockcert"
ok "$full" 'BlockCert complete: deploy check passes'
ko "${full/https:/http:}" 'BlockCert over http' 'WALLET_BLOCKCERT_URL'
ko "${full/invalid/invalid\/app}" 'BlockCert URL with a path' 'WALLET_BLOCKCERT_URL'
ko "${full/$registry/0x1234}" 'invalid registry address' 'WALLET_BLOCKCERT_REGISTRY_ADDRESS'
ko "${full/private\/blockcert/private\/short}" 'credential too short' 'WALLET_BLOCKCERT_TOKEN_FILE'
ko "${full/private\/blockcert/private\/missing}" 'credential file missing' 'WALLET_BLOCKCERT_TOKEN_FILE'
ko "WALLET_BLOCKCERT_REGISTRY_ADDRESS=$registry" 'registry without URL' 'WALLET_BLOCKCERT_URL'
ko "WALLET_BLOCKCERT_TOKEN_FILE=$work/private/blockcert" 'credential without URL' 'WALLET_BLOCKCERT_URL'
chmod 755 "$work/private"
ko "$full" 'credential in a shared folder' 'cartella'
chmod 700 "$work/private"

# compose: variabili e segreto al wallet; spenta = credenziale da /dev/null
printf '%s\n%s\n' "$base" "$full" > "$work/env"
config=$(docker compose --project-directory "$root" --env-file "$work/env" -f "$root/docker-compose.yml" --profile deploy config --format json 2>/dev/null)
jq -e --arg r "$registry" --arg f "$work/private/blockcert" '.services["wallet-web"].environment.BLOCKCERT_URL == "https://blockcert.example.invalid"
  and .services["wallet-web"].environment.BLOCKCERT_REGISTRY_ADDRESS == $r
  and .services["wallet-web"].environment.BLOCKCERT_SERVICE_TOKEN_FILE == "/run/secrets/wallet_blockcert_token"
  and .secrets.wallet_blockcert_token.file == $f' <<<"$config" >/dev/null || { echo 'FAIL: compose wiring' >&2; exit 1; }
checks=$((checks + 1))
printf '%s\n' "$base" > "$work/env"
config=$(docker compose --project-directory "$root" --env-file "$work/env" -f "$root/docker-compose.yml" --profile deploy config --format json 2>/dev/null)
jq -e '.services["wallet-web"].environment.BLOCKCERT_URL == "" and .secrets.wallet_blockcert_token.file == "/dev/null"' <<<"$config" >/dev/null \
  || { echo 'FAIL: compose without BlockCert' >&2; exit 1; }
checks=$((checks + 1))
echo "PASS $checks deploy-wallet BlockCert checks"
