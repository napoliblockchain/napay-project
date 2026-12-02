#!/usr/bin/env bash
# Synthetic recovery drill only; never accepts a production database endpoint.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
export BACKUP_TEST_MYSQL_RESTORE=1
exec bash "$root/tests/backup-offsite-e2e.sh"
