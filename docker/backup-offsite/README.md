# Off-site backup tools - SIP-038

## Current scope

`encrypt.sh` and `upload.sh` are separate tools, not an installed backup service.
The Dockerfile pins Alpine 3.23 and official rclone 1.76.0 by digest. It installs
Bash, GnuPG, coreutils and system CAs from Alpine's signed package repository;
those package versions are not snapshot-pinned. Default user is 1000:1000.
No timer, production bucket or VPS has been configured. Do not activate yet.

```sh
bash docker/backup-offsite/encrypt.sh \
  /absolute/private/recipient-public.gpg FULL_PRIMARY_FINGERPRINT \
  /absolute/private/backups/napay-20261126-daily.sql.gz \
  /absolute/private/encrypted
```

- The input backup must be complete, nonempty, owner-readable and owner-only.
- The output directory must already exist, be owned by the current user and
  have owner-only read/write/traverse permissions. Inputs must use canonical
  absolute paths outside this repository, without symbolic links.
- The public key must be owned by the current user and not group/world
  writable. A full primary-key fingerprint must be verified independently.
- The recovery private key must stay off the production machines. The script
  rejects private-key files and bundles containing multiple primary keys.
- The script uses a fresh isolated temporary keyring, never the user's keyring
  or an online key lookup. Output is a binary OpenPGP file with AES256; GnuPG
  enforces recipient usability. No backup filename is embedded in the payload.
- Output is published atomically as `<source-basename>.gpg`, mode 0600, without
  replacement. A duplicate destination is an explicit error, not an upload
  retry policy. Failed operations clean their own temporary files only.
- The source backup is never changed or deleted. No retention policy is applied.
- Logs contain generic outcomes, not backup content, key material or raw GPG
  diagnostics. Do not enable shell tracing around private configuration.

OpenPGP integrity checking detects ciphertext damage; encryption alone does
not authenticate who produced an archive. Storage permissions and the later
restore procedure must account for replacement of an object by an attacker.

## Offline tests

```sh
bash tests/backup-offsite.sh
bash tests/backup-offsite-transport.sh
```

Tests generate disposable recovery keys under a private temporary directory;
they never use production keys, S3, Docker, a database or a network service.
Recovery writes into the disposable directory only. Real recovery must write
into a private temporary file and publish it only after GPG succeeds; GPG can
emit partial plaintext before reporting an integrity failure.

## Container and S3 upload

```sh
docker build -t napay/backup-offsite:sip038-test docker/backup-offsite
bash tests/backup-offsite-e2e.sh
```

The e2e test uses real rclone and a disposable TLS S3 fixture on an internal
Docker network. It publishes no host ports and removes its containers/network.
It tests data recovery, TLS trust/hostname failures, invalid credentials,
duplicate retries and refusal to replace a different existing remote object.
This is not a Contabo policy test, a MySQL restore or a Besu restore.

The runtime commands are `encrypt`, `upload`, `seal-set`, `upload-set` and `version`. Mount only the
inputs needed by each phase, use the host UID/GID for the private files and:

- Both phases: `--read-only --cap-drop ALL --security-opt no-new-privileges`,
  `--memory 256m --cpus 1 --pids-limit 64`, private temporary storage such as
  `--tmpfs /tmp:rw,noexec,nosuid,nodev,size=32m`. Never mount the Docker socket.
- Encryption: `--network none`, public recipient key and backup mounted `:ro`,
  encrypted output directory writable. Never mount the recovery private key.
- Upload: encrypted file, private configuration and optional public CA mounted
  `:ro`; do not mount the original plaintext backup. Network must reach the
  configured HTTPS endpoint; the production egress deployment remains pending.

Upload usage inside the container:

```sh
upload --check /inputs/config.env /inputs/archive.gpg
upload /inputs/config.env /inputs/archive.gpg
```

Optional third argument is an additional trusted CA file. `--check` performs
local validation only, never a network request or authentication test. Config
syntax is literal `KEY=value`, without quotes, interpolation or shell commands;
all six fields in `config.env.example` are required. Keep actual credentials in
an owner-only file outside repositories. Do not pass them as Docker environment
variables, command arguments or build arguments.

The uploader accepts only asymmetric OpenPGP envelopes, including GnuPG 2.4
AEAD packets. Packet inspection cannot verify encrypted integrity without the
recovery key. Remote names include SHA256 of the ciphertext; `--immutable` and
`--checksum` protect existing objects. The uploader never uses sync/delete or
creates buckets. Rclone may require metadata read permissions, not write-only.
Timeouts and retries are finite; raw SDK diagnostics are deliberately suppressed.
Errors preserve the local archive. SHA256 here is not a producer signature.

## Outstanding

- Contabo credentials, real bucket policies, object versioning/retention and
  live-provider validation; approval of endpoint/bucket and key custody.
- A durable manifest of backup sets and automatic retry selection.
- Integration with existing local backup service and failure reporting.
- Consistent chain backup, external key custody, download and full restore tests.
- User approval of remote retention, bucket policies and production activation.

## Durable encrypted sets

`seal-set` prepares 1-16 immutable source backups as one directory with a
`manifest.sha256` over the ciphertext files. The private queue directory must
already exist. Inputs are sorted, and the set ID includes the recipient
fingerprint, source names and source hashes. Repeating the same inputs reuses
validated ciphertext; input order does not create a second set.

```sh
bash docker/backup-offsite/seal-set.sh /private/public.gpg FULL_FINGERPRINT \
  /private/queue /private/backups/napay.sql.gz /private/backups/wallet.sql.gz
bash docker/backup-offsite/seal-set.sh --verify /private/queue/set-SET_ID
```

The container dispatcher also accepts `seal-set`. Publish is atomic and never
replaces an existing set. A failed encryption leaves no completed set; stale
staging from an abrupt host crash is not automatically deleted. Source files
must be completed immutable backups, not live databases. Source hashes are
checked again before and after encryption. The checksum manifest is local and
is not a producer signature or an uploaded remote manifest.

`bash tests/backup-offsite-set.sh` verifies exact recovery, retry identity,
input order, corruption, path/permission checks and concurrent publication.
This adds no timer, database access, remote upload or retention policy.

## Complete encrypted set uploads (C1)

```sh
upload-set --check /inputs/config.env /inputs/public.gpg FULL_FINGERPRINT \
  /sealed /state /inputs/ca.crt
upload-set /inputs/config.env /inputs/public.gpg FULL_FINGERPRINT \
  /sealed /state /inputs/ca.crt
```

The CA argument is optional. Mount the sealed set, config and public key
read-only; mount a separate persistent private state directory writable. Never
mount the recovery private key or original plaintext dumps in this phase.
Run `--check` with network disabled first: it validates every member and prepares
the encrypted manifest cache, but does not contact S3 or write a completion
receipt. Encryption uses only the pinned public key and no online key lookup.
The real upload uses the same durable state; a nonblocking directory-inode
lock serializes the whole queue. A concurrent caller fails instead of waiting.
The state and sealed-set directories cannot contain each other.

All archive objects are uploaded first using the existing immutable,
content-addressed transport. The encrypted manifest is uploaded last. Only
then is `complete.receipt` atomically published (mode0600) under a context
bound to the config digest, recipient fingerprint and plaintext manifest hash.
Raw config values never appear in the receipt. Each object retains the existing
bounded timeout/retry policy; there is no new background job or remote delete.

Manifest rows identify remote members as `<sha256>-<member-name>` under the
configured bucket/prefix. The encrypted manifest itself is stored as
`<sha256>-manifest.sha256.gpg`; its ciphertext hash is in the local receipt.
This supports later recovery, but an independent remote inventory/download
and MySQL/Besu restore remain separate work. There is no global remote catalog
or signed provenance assertion. Loss of local state requires inventory/recovery,
not trusting guessed object names.

Retries reuse identical cached manifest ciphertext. They reconfirm every
remote upload even if a historical receipt exists: a receipt is not a current
availability guarantee. A failed retry leaves any historical receipt intact
but exits nonzero. No new receipt is created after a member or manifest failure.
Corrupt caches/receipts are rejected, not regenerated or silently overwritten.
Changing config/credentials or recipient creates a new upload context.

`tests/backup-offsite-upload-set.sh` uses actual GPG and an S3 client mock;
`tests/backup-offsite-e2e.sh` also uploads a complete set to real isolated TLS S3.
No timer, production credentials, Contabo bucket or retention is activated.

For container execution of the offline *mock* suites, their temporary shell
clients require an explicit `exec` test-only tmpfs. Docker may default tmpfs to
`noexec` even when omitted. Never reuse that exception for production or TLS
runtime checks: those continue using `--tmpfs /tmp:rw,noexec,nosuid,nodev,...`.

## Isolated MySQL recovery drill (D1)

```sh
BACKUP_TOOLS_IMAGE=napay/backup-offsite:c1-test \
  bash tests/backup-offsite-mysql-restore.sh
```

This test requires the locally built C1 tools image and the existing MySQL8.4
image. It never accepts a database hostname, production env or existing volume.
It creates two networkless MySQL containers with unique disposable volumes;
only the S3 fixture and tools share an internal network. No ports are published.
A private temporary client option file holds random fixture credentials; no
password is passed in process arguments. Both event schedulers remain OFF.

The test mounts the existing Napay `docker/mysql-tools.sh` read-only. In a
separate orchestrator worktree without the nested Napay checkout, explicitly
set `NAPAY_MYSQL_TOOLS_FILE=/absolute/clone/napay/docker/mysql-tools.sh`.
`BACKUP_MYSQL_IMAGE` can select an already present compatible fixture image;
the drill never pulls a missing database image implicitly.

The original TLS test remains available without MySQL. The drill adds a real
SQL dump and a restore from the uploaded set: decrypted manifest, verified
ciphertext hash, GPG integrity, gzip validation and private atomic publication
before importing into the empty target. Data, exact decimals, binary/UTF8,
migration history and FK/view/trigger/routine/event objects are
checked; a target restart and functional FK/trigger/routine probes follow.
Damaged ciphertext publishes no plaintext and leaves the target empty. A repeat
restore into a nonempty target is rejected without changing its contents.

Cleanup removes only the fixture's labelled containers and newly created
volumes. Recovery keys and datasets are synthetic. This is not a production
restore command, a reviewed disaster-recovery runbook, a Contabo permission
test or a Besu recovery test. C1 review and real off-site activation remain
separate gates; no timer or retention is installed by running the drill.

## Isolated cold Besu recovery drill (D2)

```sh
docker build -t napay/chain-tools:backup-drill docker/chain/tools
BACKUP_TOOLS_IMAGE=napay/backup-offsite:c1-test \
  bash tests/backup-offsite-besu-restore.sh
```

The fixture requires the existing Besu26.9.0 image and the locally built tools
image. `BACKUP_BESU_IMAGE` and `BACKUP_CHAIN_TOOLS_IMAGE` select locally present
fixture images; source and target use the same immutable Besu image ID. No
implicit pull or image upgrade. MySQL and Besu modes are mutually exclusive.

It initializes a new QBFT chain with ID2118038, not production2118, plus fresh
validator/faucet identities; deploys the existing TTS contract and makes a
synthetic transfer. The chain uses its own internal Docker network and private
temporary bind volumes. No ports, shared chain data or production RPC access.
Source running -> snapshot rejected. Source active -> restored validator start
rejected. Only after a clean source stop is its physical DB/genesis/key snapshot
archived, encrypted and sent as a member of the C1 set to the internal TLS S3.

Recovery uses the same downloaded-manifest, ciphertext hash and private atomic
GPG/gzip helpers as the MySQL drill. Extraction accepts regular files/directories
only, rejects path traversal/links/special files, requires an empty target and
refuses overwrite. Archive owner IDs are never applied. Private fixture keys
and metadata are compared without printing key material. The source remains
stopped when the restored validator starts: never run duplicate copies of a
validator identity. The probe compares genesis/historical block hashes, receipt,
TTS bytecode/supply/balances, then checks new blocks and a new synthetic transfer.

Besu needs JNA/RocksDB native code. To preserve read-only root and noexec /tmp,
the fixture extracts the appropriate native resources from the exact selected
image into a separate code directory and mounts that directory read-only in
both nodes. No library download/version change or executable writable recovery
buffer is introduced. This is fixture packaging, not a production image audit.
Only amd64/arm64 native-resource layouts are handled; unsupported layouts fail.

This proves a cold recovery of the synthetic single-validator fixture with the
same image, not hot snapshot safety, cross-version database compatibility,
production key custody, multi-validator recovery or the live chain runbook.
Never stop or clone a production validator by substituting its directory into
this test. Only unique labelled fixture containers and temporary directories
are removed. Neither tool installs a backup timer or retention policy.

## Review and rotation notes

C1 upload and D1/D2 synthetic recovery passed independent CLA review on
2026-12-02; this does not authorize live activation. ShellCheck was unavailable.

Changing S3 credentials/config creates a new upload context and another
ciphertext manifest for the same plaintext set. This is expected, not a new
dataset generation. A recovery catalog must distinguish the plaintext set
identity from its publication contexts. Do not delete older manifests or
receipts automatically when rotating credentials; remote retention and cleanup
require a separate reviewed procedure.
