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

The runtime commands are `encrypt`, `upload`, `seal-set`, `upload-set`, `catalog-state`, `fetch-manifest`, `verify-manifest`, `fetch-member`, `recover-file` and `version`. Mount only the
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
- Automatic queue selection and scheduling (durable encrypted sets already exist).
- Integration with existing local backup service and failure reporting.
- Production cold-chain capture, external key custody and live-provider recovery tests.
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
and production MySQL/Besu recovery remain separate work; D1/D2 cover synthetic restores. There is no global remote catalog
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

## Offline upload-state catalog (E1)

```sh
bash docker/backup-offsite/catalog-state.sh /absolute/private/upload-state
# Container dispatcher: catalog-state /state (mount /state read-only).
bash tests/backup-offsite-catalog.sh
```

Reads only validated C1 cache/receipts under a shared nonblocking directory
lock. No config, key, network, decryption or writes to upload state. Emits TSV
only after validating every published context, with hashes and `prepared` or
`historical_complete` status; a missing receipt has unknown archive count `-`.
The latter status is historical, not remote availability or authenticated
provenance. Context order is lexical, not chronological. Unpublished
`.preparing.*` directories are excluded; nothing is cleaned automatically.
Limits: 4096 contexts, 64 KiB per cached envelope. Corrupt metadata, receipts,
permissions, symlinks or an active uploader lock fail without partial output.

Keep reports private. Remote inventory without local state is not implemented.
Recovery gates and remaining operational work: [SIP-038 recovery runbook](../../sip/SIP-038/RECUPERO.md).

## Fetch an encrypted manifest by known hash (E2)

Arguments to the tools container dispatcher:

```sh
fetch-manifest --check /inputs/recovery.env CIPHERTEXT_SHA256 /download /inputs/ca.crt
fetch-manifest /inputs/recovery.env CIPHERTEXT_SHA256 /download /inputs/ca.crt
```

The CA argument is optional; normal system trust stays enabled. Use a private
recovery S3 config with read-only credentials, not the production uploader's
credentials where separate permissions are available. Config has the same six
literal fields and endpoint restrictions as upload. Mount config/CA read-only,
only the private output directory writable, and never mount a recovery private
key. Preflight can use `--network none` and makes no state changes.

This retrieves exactly `<hash>-manifest.sha256.gpg` under the configured prefix.
Supply the ciphertext SHA256 from an independent receipt/evidence, not a guessed
filename or an untrusted latest index. The command does not list a bucket,
select a set, download archive members, decrypt data or restore a database.
Rclone uses a clean client environment, verified TLS, finite retries/timeouts,
and bounded reads/transfer; only manifests of 1-65536 bytes are accepted.
The SHA256 and asymmetric envelope structure must validate before atomic
no-replace publication as `/download/<hash>-manifest.sha256.gpg` (0600).
Raw SDK diagnostics are suppressed; errors clean only their own temporary
files. An existing destination is an error, even if its bytes are identical.

Envelope inspection cannot verify encrypted integrity or producer identity.
Offline decryption, manifest grammar checks and archive recovery remain
separate gates. The provider's actual read-only policy and egress/redirect
confinement still need production validation; a configured hostname alone
is not an enforced network allowlist. No live Contabo access in these tests.

`tests/backup-offsite-fetch-manifest.sh` exercises the command offline using
real synthetic GPG ciphertext and a mocked client. `backup-offsite-e2e.sh`
checks the same command against isolated real TLS S3. Config parsing/client
setup live in `s3-client.sh`, shared with upload without widening its contract.

## Verify an already decrypted manifest offline (E3a, pending review)

Container dispatcher arguments:

```sh
verify-manifest /inputs/manifest.sha256 EXPECTED_PLAINTEXT_SHA256
```

Run with `--network none`, private input mounted read-only and no recovery key
or S3 configuration. Supply the plaintext digest from independent evidence
(`source_sha256` in the receipt), not a newly calculated digest of an untrusted
file. This command does not decrypt: use it only after successful offline GPG
recovery into a private file; never feed unverified GPG stdout into an importer.

Reads a bounded private snapshot, checks the expected hash and canonical C1
format: 1-16 rows, lowercase SHA256, two spaces, safe ASCII `.gpg` basenames,
no duplicate names. NUL, CRLF and missing final newline are refused. Only after
all checks succeed does stdout receive TSV `sha256`, `member`, `object` with
safe `<sha256>-<member>` object basenames. Protect redirected reports with
umask077. The source is not changed. No network, member download, private key,
archive extraction or DB operation; no provenance/availability assertion.

Test: `bash tests/backup-offsite-verify-manifest.sh`.

## Fetch one ciphertext member (E3b, pending review)

Container dispatcher arguments:

```sh
fetch-member --check /inputs/recovery.env /inputs/manifest.sha256 EXPECTED_PLAINTEXT_SHA256 data.sql.gz.gpg 1073741824 /download /inputs/ca.crt
fetch-member /inputs/recovery.env /inputs/manifest.sha256 EXPECTED_PLAINTEXT_SHA256 data.sql.gz.gpg 1073741824 /download /inputs/ca.crt
```

The byte ceiling is required, canonical decimal, 1 through 107374182400
(100 GiB); choose according to the reviewed recovery plan and available space.
The example permits 1 GiB, not a measured archive size. C1 does not record
member sizes. Transfer deadline is 30 minutes, idle timeout 30 seconds; retries
are bounded and failures do not resume partial files automatically.

The manifest must have been successfully decrypted offline. Its plaintext
hash must come from independent evidence. The command reuses `verify-manifest`
and selects exactly one listed `.gpg` basename from its complete report; it
never trusts a caller-supplied member hash or URL. Output is the private file
`<ciphertext-sha256>-<member>`, published without replacement after size,
checksum and OpenPGP-envelope checks. No decryption, extraction, DB import or
producer-signature assertion. A failure cleans only its own staging.

Use the existing hardened container profile with no private key or original
dumps mounted. Mount recovery config, plaintext manifest metadata and CA
read-only, private output writable. Preflight can use network none and creates
no output files; real transfer needs approved TLS egress and read-only storage
permissions. Egress/redirect and live-provider policy gates remain open.

`fetch-cipher.sh` shares the bounded transfer with `fetch-manifest`, whose
64 KiB / 1 minute limits remain unchanged. Tests:
`bash tests/backup-offsite-fetch-member.sh`; shared TLS fixture covers a real
selected C1 member and rejection of an explicit insufficient byte limit.

## Offline integrity-checked decryption (E3c, pending review)

Run only on a trusted recovery machine. Never copy a recovery private key or
passphrase onto production uploaders, S3, Git, chat or application `.env` files.
Use a separate container with **`--network none`**, no S3 config, read-only
root/cap-drop/no-new-privileges, and private tmpfs for `/tmp`. Mount recovery
key/ciphertext/passphrase read-only and only the private plaintext output
writable. The tools image contains the existing client, but recovery does not
invoke it; network isolation is an operator/deployment requirement.

Container dispatcher arguments (example for a manifest):

```sh
recover-file /inputs/private.gpg FULL_PRIMARY_FINGERPRINT /inputs/manifest.gpg CIPHERTEXT_SHA256 65536 /recovered manifest.sha256 /inputs/passphrase
```

The passphrase-file argument is optional only for an unprotected recovery key;
a protected key without it fails noninteractively. File must be private and
nonempty, at most 4 KiB; GPG reads its first line through a newly opened file
descriptor, never via argument or environment. Prepare temporary passphrase
files only on trusted encrypted storage/tmpfs; do not retain them as routine
configuration. Key export must contain exactly one primary secret key, at most
16 MiB; encryption subkeys are supported. Pin the full primary fingerprint
from independent custody records, not from an untrusted key file.

Required plaintext byte ceiling is canonical decimal, 1..100 GiB, enforced by
GPG `--max-output`. Key inspection/import deadlines are one minute each;
decryption deadline is 30 minutes. The command checks ciphertext SHA256 before
and after recovery, uses a fresh isolated GPG keyring without user options or
online key retrieval, and requires one successful protected MDC/AEAD message
for the pinned primary key. Output is nonempty, 0600 and atomically published
without replacement only after all checks. Failures remove own keyring and
unpublished plaintext; original keys/ciphertexts remain untouched. Existing
destinations and symlinks are refused.

This verifies OpenPGP decryption/integrity, not producer identity or the payload
format. A recovered manifest still requires `verify-manifest` with its independent
plaintext hash. A recovered gzip/tar/SQL file still requires format, decompressed
size/path and application/DB checks. The plaintext limit does **not** bound a
later gzip expansion or tar extraction. Never pipe GPG stdout into an importer.
Cleanup is not guaranteed forensic erasure: tmpfs, host storage encryption and
key-custody controls remain mandatory operational concerns.

Test: `bash tests/backup-offsite-recover-file.sh`. Fixtures use disposable keys,
including passphrase-protected keys and primary-plus-encryption-subkey cases.
The TLS fixture recovers downloaded manifest/member ciphertext only in separate
network-none containers, then checks exact bytes and rejects damaged ciphertext.
