#!/usr/bin/env bash
# Compose senza .env del progetto, solo con le variabili richieste (come il deploy in produzione):
# nessun avviso "variable is not set" e porte dei servizi interni pubblicate solo su 127.0.0.1.
# Solo "docker compose config": nessuna immagine, nessun container.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/p/docker/compose"
cp "$root/docker-compose.yml" "$work/p/"
cp "$root"/docker/compose/*.yml "$work/p/docker/compose/"
optional='ADMINER_HOST_PORT|MAILHOG_SMTP_HOST_PORT|MAILHOG_UI_HOST_PORT|PROMETHEUS_HOST_PORT|GRAFANA_HOST_PORT|GATEWAY_HTTP_PORT|GATEWAY_HTTPS_PORT|NOTIFY_ALLOWED_ORIGINS|WS_NOTIFY_HOST_PORT'
grep -vE "^($optional)=" "$root/.env.example" > "$work/env"
compose=(env -u GATEWAY_HTTP_PORT -u GATEWAY_HTTPS_PORT docker compose --project-directory "$work/p" --env-file "$work/env" -f "$work/p/docker-compose.yml")
checks=0
check() { if eval "$1"; then checks=$((checks + 1)); else echo "FAIL: $2" >&2; exit 1; fi; }

for profile in deploy ops observability realtime; do
  out=$("${compose[@]}" --profile "$profile" config --quiet 2>&1)
  check '! grep -q "is not set" <<<"$out"' "profile $profile: no unset-variable warnings"
done
check '! grep -q NOTIFY_INTERNAL_SECRET "$root/docker/compose/wallet.yml" "$root/.env.example"' 'unused NOTIFY_INTERNAL_SECRET removed'
config=$("${compose[@]}" --profile ops --profile observability --profile realtime config --format json)
for service in adminer mailhog prometheus grafana ws-notify mysql-main redis-main; do
  check 'jq -e --arg s "$service" ".services[\$s].ports | length > 0 and all(.host_ip == \"127.0.0.1\")" <<<"$config" >/dev/null' "$service published on loopback only"
done
echo "PASS $checks compose env checks"
