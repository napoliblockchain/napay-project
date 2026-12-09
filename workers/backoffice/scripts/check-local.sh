#!/bin/sh
# Validate only in a local network-none container; never logs in or deploys remotely.
set -eu
[ "$#" -eq 0 ] || { echo 'This check takes no arguments.' >&2; exit 1; }
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
image=${NAPAY_WORKERS_TOOLS_IMAGE:-napay/workers-tools:local}
docker image inspect "$image" >/dev/null
[ -f "$root/node_modules/@cloudflare/workerd-linux-64/bin/workerd" ] || {
    echo 'Install the locked Linux x64 toolchain with optional dependencies first.' >&2; exit 1;
}
docker run --rm --pull=never --network none --read-only --cap-drop ALL --security-opt no-new-privileges \
    --user "$(id -u):$(id -g)" --memory 1g --cpus 2 --pids-limit 128 \
    --tmpfs /tmp:rw,noexec,nosuid,nodev,size=256m \
    -e HOME=/tmp -e XDG_CONFIG_HOME=/tmp/config -e WRANGLER_SEND_METRICS=false -e CI=true \
    -v "$root:/app" -w /app --entrypoint sh "$image" \
    -c 'set -e; npm run typecheck; npm run build; npm test'
