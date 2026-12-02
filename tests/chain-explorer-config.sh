#!/usr/bin/env bash
# Resolve production configuration with synthetic inputs; never start containers.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
command -v docker >/dev/null
command -v jq >/dev/null
env -i PATH="$PATH" HOME="$HOME" \
    CHAIN_ID=2118 CHAIN_BLOCK_PERIOD=5 \
    POA_DOMAIN=rpc.example.invalid ACME_EMAIL=ops@example.invalid \
    RPC_ALLOWED_IPS=192.0.2.1 RPC_AUTH_TOKEN=synthetic-fixture-only \
    EXPLORER_DOMAIN=explorer.example.invalid \
    EXPLORER_DB_PASSWORD=synthetic-fixture-only EXPLORER_SECRET_KEY_BASE=synthetic-fixture-only \
    docker compose --env-file /dev/null -f "$root/docker/chain/prod/compose.yml" \
    --profile tools --profile explorer config --format json > "$work/config.json"
valid() {
    jq -e '
      .services["explorer-backend"].environment as $e |
      $e.INDEXER_DISABLE_BLOCK_REWARD_FETCHER == "true" and
      $e.DISABLE_INDEXER != "true" and
      $e.INDEXER_DISABLE_INTERNAL_TRANSACTIONS_FETCHER == "true" and
      (.services.besu.command | index("--rpc-http-api=ETH,NET,WEB3") != null) and
      (.services | length == 6 and all(.[];
        .logging.driver == "json-file" and .logging.options["max-size"] == "20m" and
        .logging.options["max-file"] == "3"))
    ' "$1" >/dev/null
}
valid "$work/config.json"
printf 'PASS: reward fetching disabled, ordinary indexing preserved, RPC scope and log limits unchanged.\n'
for mutation in \
    'del(.services["explorer-backend"].environment.INDEXER_DISABLE_BLOCK_REWARD_FETCHER)' \
    '.services["explorer-backend"].environment.DISABLE_INDEXER = "true"' \
    '.services["explorer-backend"].logging.options["max-size"] = "-1"'; do
    jq "$mutation" "$work/config.json" > "$work/mutant.json"
    if valid "$work/mutant.json"; then
        echo 'FAIL: unsafe configuration accepted.' >&2
        exit 1
    fi
done
printf 'PASS: missing reward guard, disabled indexer and unlimited logs rejected (3 negative fixtures).\n'
