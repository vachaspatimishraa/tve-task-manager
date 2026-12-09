#!/usr/bin/env bash
set -euo pipefail

# Online SQLite backup using Node's built-in node:sqlite (safe under WAL mode without stopping traffic).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DB_PATH="${DB_PATH:-$SERVER_DIR/data/vinay_tasks.db}"
BACKUP_DIR="${BACKUP_DIR:-$SERVER_DIR/backups}"
RETENTION_DAYS="${RETENTION_DAYS:-14}"

if [[ ! -f "$DB_PATH" ]]; then
  echo "Database file not found: $DB_PATH" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_FILE="$BACKUP_DIR/vinay_tasks_${STAMP}.db"

NODE_NO_WARNINGS=1 node -e '
  import("node:sqlite").then(({ DatabaseSync }) => {
    const [dbPath, outFile] = process.argv.slice(1);
    const db = new DatabaseSync(dbPath);
    db.exec("PRAGMA busy_timeout = 5000;");
    const escaped = outFile.replace(/\x27/g, "\x27\x27");
    db.exec(`VACUUM INTO \x27${escaped}\x27;`);
    db.close();
  }).catch((err) => {
    console.error(err);
    process.exit(1);
  });
' "$DB_PATH" "$OUT_FILE"

chmod 600 "$OUT_FILE"
find "$BACKUP_DIR" -name 'vinay_tasks_*.db' -type f -mtime +"$RETENTION_DAYS" -delete
echo "Backup created: $OUT_FILE"
