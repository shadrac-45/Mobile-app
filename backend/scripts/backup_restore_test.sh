#!/bin/sh
# Verify pg_dump backup and clean restore preserve schema, balances, ledger sum, and triggers.
# Usage (from repository root):
#   docker compose exec -T db sh /scripts/backup_restore_test.sh
# Or invoke from host via:
#   sh backend/scripts/backup_restore_test.sh
set -eu

DB_USER="${POSTGRES_USER:-emberbank_owner}"
DB_NAME="${POSTGRES_DB:-emberbank}"
RESTORE_DB="emberbank_restore_test"
DUMP_FILE="/tmp/emberbank_backup_test.dump"

cleanup() {
  docker compose exec -T db psql -U "$DB_USER" -d postgres -v ON_ERROR_STOP=1 \
    -c "DROP DATABASE IF EXISTS $RESTORE_DB;" >/dev/null 2>&1 || true
  docker compose exec -T db rm -f "$DUMP_FILE" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "[1/5] Dumping database '$DB_NAME' via pg_dump..."
docker compose exec -T db pg_dump -U "$DB_USER" -d "$DB_NAME" -Fc -f "$DUMP_FILE"

echo "[2/5] Creating clean target database '$RESTORE_DB'..."
docker compose exec -T db psql -U "$DB_USER" -d postgres -v ON_ERROR_STOP=1 \
  -c "DROP DATABASE IF EXISTS $RESTORE_DB;" \
  -c "CREATE DATABASE $RESTORE_DB OWNER $DB_USER;"

echo "[3/5] Restoring dump into '$RESTORE_DB'..."
docker compose exec -T db pg_restore -U "$DB_USER" -d "$RESTORE_DB" --no-owner --role="$DB_USER" "$DUMP_FILE"

echo "[4/5] Verifying table count, Alex balances, global ledger net sum, and triggers..."
TABLE_COUNT=$(docker compose exec -T db psql -U "$DB_USER" -d "$RESTORE_DB" -tAc \
  "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_name <> 'alembic_version';")
ALEX_POSTED=$(docker compose exec -T db psql -U "$DB_USER" -d "$RESTORE_DB" -tAc \
  "SELECT cached_posted_pesewas FROM accounts WHERE account_number = '1029384756';")
ALEX_AVAILABLE=$(docker compose exec -T db psql -U "$DB_USER" -d "$RESTORE_DB" -tAc \
  "SELECT cached_available_pesewas FROM accounts WHERE account_number = '1029384756';")
LEDGER_SUM=$(docker compose exec -T db psql -U "$DB_USER" -d "$RESTORE_DB" -tAc \
  "SELECT COALESCE(SUM(signed_amount_pesewas), 0) FROM ledger_entries;")
TRIGGER_COUNT=$(docker compose exec -T db psql -U "$DB_USER" -d "$RESTORE_DB" -tAc \
  "SELECT count(*) FROM information_schema.triggers WHERE event_object_table IN ('ledger_entries', 'ledger_journals', 'audit_log');")

echo "  tables=$TABLE_COUNT (expected 36)"
echo "  alex_posted_pesewas=$ALEX_POSTED (expected 497950)"
echo "  alex_available_pesewas=$ALEX_AVAILABLE (expected 482750)"
echo "  global_ledger_net_sum=$LEDGER_SUM (expected 0)"
echo "  immutability_and_balance_triggers=$TRIGGER_COUNT (expected >= 6)"

[ "$TABLE_COUNT" = "36" ]
[ "$ALEX_POSTED" = "497950" ]
[ "$ALEX_AVAILABLE" = "482750" ]
[ "$LEDGER_SUM" = "0" ]
[ "$TRIGGER_COUNT" -ge 6 ]

echo "[5/5] Backup & restore verification PASSED."
