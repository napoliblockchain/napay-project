#!/bin/sh
# Offline synthetic Yii -> workerd compatibility spike. No app config or database.
set -eu
[ "$#" -eq 1 ] || { echo 'Usage: check-password-compat.sh /absolute/path/to/napay/vendor' >&2; exit 1; }
case "$1" in /*) ;; *) echo 'Vendor path must be absolute.' >&2; exit 1;; esac
vendor=$(CDPATH= cd -- "$1" && pwd -P)
[ -f "$vendor/yiisoft/yii2/Yii.php" ] && [ -f "$vendor/autoload.php" ] || exit 1
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
php_image=${NAPAY_PASSWORD_PHP_IMAGE:-napay/napay:dev}
node_image=${NAPAY_WORKERS_TOOLS_IMAGE:-napay/workers-tools:local}
docker image inspect "$php_image" >/dev/null
docker image inspect "$node_image" >/dev/null
umask 077
state=$(mktemp -d "${TMPDIR:-/tmp}/napay-password-spike.XXXXXXXX")
trap 'rm -rf -- "$state"' EXIT HUP INT TERM
docker run --rm --pull=never --network none --read-only --cap-drop ALL --security-opt no-new-privileges \
    --user "$(id -u):$(id -g)" --memory 256m --cpus 1 --pids-limit 64 \
    --tmpfs /tmp:rw,noexec,nosuid,nodev,size=32m \
    -v "$vendor:/legacy-vendor:ro" -v "$root/test/password-compat:/spike:ro" \
    --entrypoint php "$php_image" /spike/fixture.php > "$state/fixture.json"
docker run --rm --pull=never --network none --read-only --cap-drop ALL --security-opt no-new-privileges \
    --user "$(id -u):$(id -g)" --memory 1g --cpus 2 --pids-limit 128 \
    --tmpfs /tmp:rw,noexec,nosuid,nodev,size=256m \
    -e HOME=/tmp -e XDG_CONFIG_HOME=/tmp/config -e WRANGLER_SEND_METRICS=false -e CI=true \
    -v "$root:/app" -v "$state:/fixtures:ro" -w /app --entrypoint sh "$node_image" \
    -c 'set -e; npm run typecheck; npm run test:password-compat'
