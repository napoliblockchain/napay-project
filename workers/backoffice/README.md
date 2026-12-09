# Napay backoffice Worker: local runtime foundation

SIP-046 W2a, not a usable dashboard or a production migration. PHP stays unchanged.
This workspace lives in the orchestrator repository; it is not the Fidelity app.
No database, identity provider, account ID, secret, public route or remote binding.

## Local tools

Node22.23.5 Debian base is digest-pinned in `docker/Dockerfile`. The CA bundle is
installed from signed Debian repositories; OS packages are not snapshot-pinned.
Node/TypeScript/Wrangler versions are pinned and transitive npm integrity is in
the lockfile. JavaScript audit is distinct from an OS/image security assessment.

```sh
docker build -t napay/workers-tools:local docker
# Dependency installation needs npm registry access; no user/application secrets mounted.
docker run --rm --pull=never --user "$(id -u):$(id -g)" \
  --cap-drop ALL --security-opt no-new-privileges --memory 2g --cpus 2 --pids-limit 128 \
  --tmpfs /tmp:rw,noexec,nosuid,nodev,size=1g \
  -e HOME=/tmp -e npm_config_cache=/tmp/npm-cache -e npm_config_userconfig=/tmp/npmrc \
  -v "$PWD:/app" -w /app --entrypoint sh napay/workers-tools:local \
  -c 'npm ci --include=optional --ignore-scripts --no-audit --fund=false && npm audit'
# Tests/build are offline, no published host ports and no Cloudflare credentials.
sh scripts/check-local.sh
```

The current preflight targets Linux x64; ARM needs its own native-package check
and runtime validation before claiming support. `NAPAY_WORKERS_TOOLS_IMAGE` can
select an already built compatible image. Never bypass TLS or enable install
scripts to hide a native-runtime packaging failure. Local workerd requires system
CAs even without app subrequests: the Node slim base alone was insufficient.
Wrangler may warn that Request.cf metadata cannot be fetched on the isolated
network and use a placeholder. This app does not use it as identity evidence.

The container writes only generated/ignored `.wrangler` data in this workspace
and private `/tmp`; state and HOME for tests are disposable. No Docker socket,
production config, database, seed or recovery key is mounted. Tests publish no
host port and clean their child processes and temporary state.

## HTTP boundary

| Path | Methods | Result |
| --- | --- | --- |
| `/healthz` | GET, HEAD | 200, runtime-only, no database health assertion |
| `/api/backoffice/v2/stores` | GET | 503 `BACKOFFICE_NOT_READY` |
| `/api/backoffice/v2/sessions` | POST, DELETE | 503 `BACKOFFICE_NOT_READY`, no login/logout effect |

Unsupported methods return405 with Allow, unknown/legacy paths404. No redirects,
cookies, permissive CORS or authentication inferred from headers/query values.
Responses are no-store JSON with nosniff/referrer protections. The Worker does
not parse credentials or call an upstream. These disabled paths are provisional
foundation boundaries, not an approved production authentication contract.

The test uses real Wrangler/workerd with an ephemeral loopback port and an empty
env file outside Git. It checks13 subtests (Node also reports the parent test),
including concurrent denied access and synthetic credential non-disclosure.
Build uses `deploy --dry-run` only; no npm deploy script exists. workers_dev and
preview URLs are disabled; that is not a substitute for release authorization.

## Next gates

Before adding real login/data: compatible password verification, session/revocation
storage, distributed throttling, terms acceptance, role/ownership scope and ID/link
coexistence with PHP. Pooling semantics for connection-bound MySQL locks must be
proved, not assumed. No D1 production choice or SQL import is made here.

Manual `npm run dev`, on a suitably provisioned host, uses loopback31571 and
inspector31572. Verify free ports before use. No `.local` route, shared Caddy
change or long-running preview is started by the test script.

Reference: [SIP-046](../../sip/SIP-046-napay-cloudflare-workers.md).

## W2b: synthetic password compatibility spike

This is NOT a login implementation. `bcryptjs`3.0.3 is dev-only, imported only
by `test/password-compat/worker.ts`, never by `src/index.ts`. The normal build
and `/compare` route remain unaffected (the public Worker returns404 there).
No bcrypt algorithm is reimplemented and no hash prefix is rewritten to force
compatibility. No stored production hash has been inspected.

```sh
# Use the existing Napay vendor directory read-only, not an app env/config file.
sh scripts/check-password-compat.sh /absolute/path/to/napay/vendor
```

The runner needs the already present `napay/napay:dev` image and the local tools
image. `NAPAY_PASSWORD_PHP_IMAGE` can select an existing compatible PHP image;
no pull or PHP upgrade happens. It mounts only vendor and the synthetic fixture
script into PHP, with no application bootstrap, database, config or secrets.
Fixture hashes/passwords are disposable test data in a private temporary directory,
removed by the runner. No fixtures or test bindings are placed in production config.

PHP/Yii generates cost13 hashes and independently checks the outcomes. Variant
fixtures use PHP crypt to compute each variant, not a relabelled digest. The
spike accepts only tested2y/2a cost13, preserving bcrypt's72-byte truncation for
compatibility, including multi-byte UTF8 at that boundary. This does NOT define
validation for a future password creation/reset flow. 2x/2b, NUL, passwords over
1024 UTF8 bytes and unmeasured costs stay unsupported; invalid shapes stay invalid.
Those bounds are spike-only, not an approved change to legacy login rules.

Actual result2026-12-04: PHP8.3.36/Yii2.0.55;37 scenarios passed (38 including
parent),15 supported comparisons matched Yii. Local HTTP elapsed422..503ms,
median440ms on this host. These are wall times, NOT Cloudflare CPU measurements,
a throughput guarantee or proof that a Free/Paid plan is suitable. The test
runtime is loopback-only inside network-none Docker and returns no credential,
hash, cookie or session. Additional checks reject malformed/oversized requests,
unsupported variants and diagnostic disclosure. It creates no app login state.

The first run failed typecheck because the Workers TextDecoder types require an
explicit ignoreBOM option; corrected without relaxing fatal UTF8 decoding. The
subsequent full spike and normal foundation regression passed. npm audit reports
zero known vulnerabilities, not a guarantee of complete dependency/OS security.

Gate remains: full legacy hash compatibility (notably2x), distributed throttling
before expensive comparison, authoritative session/revocation storage, consistent
role/ownership and terms gates, PHP coexistence and measured deployed CPU/budget.
Do not reset passwords, lower bcrypt cost or silently migrate hashes to pass it.
