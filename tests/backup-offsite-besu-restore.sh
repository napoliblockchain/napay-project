#!/usr/bin/env bash
# Cold recovery of a disposable synthetic validator only.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
export BACKUP_TEST_BESU_RESTORE=1
exec bash "$root/tests/backup-offsite-e2e.sh"
