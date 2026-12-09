#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 27_backup_engine.sh
# TRACK    : Mastering Linux & Shell Scripting — Day 27/30 (Week 12)
# JOURNEY  : Day 283 / 1000
# PURPOSE  : Automated Backup, SHA-256 Integrity & Rotation Engine
# USAGE    : ./27_backup_engine.sh [OPTIONS]
# ==============================================================================

set -Eeuo pipefail

# ------------------------------------------------------------------------------
# 1. CONFIGURATION & DEFAULTS
# ------------------------------------------------------------------------------
BACKUP_DIR="./backups"
RETENTION_DAYS=7
SOURCES=(
    "/var/www/myapp"
    "/var/backups/myapp-db"
)
CUSTOM_SOURCES=()

EXCLUDES=(
    "--exclude=*.log"
    "--exclude=*.tmp"
    "--exclude=node_modules"
    "--exclude=.git"
    "--exclude=__pycache__"
)

S3_DEST="${S3_DEST:-}"
WEBHOOK_URL="${WEBHOOK_URL:-}"
TEMP_ARCHIVE=""
LOCK_MODE=""
LOCK_DIR=""
LOCK_OWNED=false

show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS]

Automated Backup & Rotation Engine with atomic archive publication, SHA-256
verification, age-based retention, optional S3 upload, and webhook alerts.

Options:
  -d, --dest DIR          Destination backup directory (default: ./backups)
  -r, --retention DAYS    Retention period in days (default: 7)
  -s, --source DIR        Source directory to back up (repeatable)
  -h, --help              Display this help message and exit

Environment Variables:
  S3_DEST                 Optional S3 URI (e.g. s3://my-bucket/backups)
  WEBHOOK_URL             Optional Slack/HTTP webhook endpoint for alerts
EOF
}

# ------------------------------------------------------------------------------
# 2. CLI ARGUMENT PARSING
# ------------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            show_help
            exit 0
            ;;
        -d|--dest)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "[ERROR] --dest requires a directory path." >&2
                exit 1
            fi
            BACKUP_DIR="$2"
            shift 2
            ;;
        -r|--retention)
            if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+$ ]]; then
                echo "[ERROR] --retention requires a non-negative integer." >&2
                exit 1
            fi
            RETENTION_DAYS="$2"
            shift 2
            ;;
        -s|--source)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "[ERROR] --source requires a directory path." >&2
                exit 1
            fi
            CUSTOM_SOURCES+=("$2")
            shift 2
            ;;
        -*)
            echo "[ERROR] Unknown option: $1" >&2
            show_help
            exit 1
            ;;
        *)
            echo "[ERROR] Unexpected argument: $1" >&2
            show_help
            exit 1
            ;;
    esac
done

if (( ${#CUSTOM_SOURCES[@]} > 0 )); then
    SOURCES=("${CUSTOM_SOURCES[@]}")
fi

# ------------------------------------------------------------------------------
# 3. LOGGING, NOTIFICATIONS & TRAPS
# ------------------------------------------------------------------------------
log() {
    echo "[$(date -u +'%Y-%m-%dT%H:%M:%SZ')] $1"
}

notify() {
    local message="$1"

    if [[ -n "$WEBHOOK_URL" ]]; then
        if command -v jq >/dev/null 2>&1 && command -v curl >/dev/null 2>&1; then
            curl -fsS -X POST \
                -H "Content-Type: application/json" \
                -d "$(jq -n --arg text "$message" '{text: $text}')" \
                "$WEBHOOK_URL" >/dev/null || log "WARNING: Notification failed"
        else
            log "WARNING: jq or curl unavailable; notification skipped"
        fi
    fi
}

cleanup() {
    if [[ -n "${TEMP_ARCHIVE:-}" && -f "${TEMP_ARCHIVE:-}" ]]; then
        rm -f -- "$TEMP_ARCHIVE"
    fi

    if [[ "$LOCK_OWNED" == true && "$LOCK_MODE" == "mkdir" && -n "$LOCK_DIR" && -d "$LOCK_DIR" ]]; then
        rm -f -- "$LOCK_DIR/pid" 2>/dev/null || true
        rmdir -- "$LOCK_DIR" 2>/dev/null || true
    fi
}

on_error() {
    local exit_code=$?
    trap - ERR
    log "ERROR: Backup failed (exit code $exit_code)"
    notify "BACKUP FAILED: Exit code $exit_code"
    exit "$exit_code"
}

# ------------------------------------------------------------------------------
# 4. INITIALIZATION & MUTEX LOCK
# ------------------------------------------------------------------------------
mkdir -p "$BACKUP_DIR"

if command -v flock >/dev/null 2>&1; then
    LOCK_MODE="flock"
    exec 200>"$BACKUP_DIR/.backup.lock"
    if ! flock -n 200; then
        log "Another backup is already running."
        exit 1
    fi
    LOCK_OWNED=true
else
    LOCK_MODE="mkdir"
    LOCK_DIR="$BACKUP_DIR/.backup.lock.d"
    if ! mkdir "$LOCK_DIR" 2>/dev/null; then
        log "Another backup is already running."
        exit 1
    fi
    LOCK_OWNED=true
    echo "$$" > "$LOCK_DIR/pid"
fi

trap cleanup EXIT
trap on_error ERR

log "Backup engine started."

# ------------------------------------------------------------------------------
# 5. SOURCE VALIDATION
# ------------------------------------------------------------------------------
for source in "${SOURCES[@]}"; do
    if [[ ! -d "$source" ]]; then
        log "Missing source directory: $source"
        exit 1
    fi
done

# ------------------------------------------------------------------------------
# 6. SNAPSHOT CREATION (ATOMIC TEMP -> MV)
# ------------------------------------------------------------------------------
TIMESTAMP=$(date -u +"%Y%m%d_%H%M%S")
ARCHIVE="$BACKUP_DIR/backup_${TIMESTAMP}.tar.gz"

if [[ -e "$ARCHIVE" ]]; then
    log "ERROR: Backup archive already exists: $ARCHIVE"
    exit 1
fi

TEMP_ARCHIVE=$(mktemp "$BACKUP_DIR/.backup_XXXXXX.tmp")

log "Creating compressed backup..."

TAR_ARGS=()
for source in "${SOURCES[@]}"; do
    parent=$(dirname "$source")
    name=$(basename "$source")
    TAR_ARGS+=(-C "$parent" "$name")
done

tar -czf "$TEMP_ARCHIVE" \
    "${EXCLUDES[@]}" \
    "${TAR_ARGS[@]}"

mv -- "$TEMP_ARCHIVE" "$ARCHIVE"
TEMP_ARCHIVE=""

log "Archive created: $ARCHIVE"

# ------------------------------------------------------------------------------
# 7. SHA-256 CHECKSUM GENERATION & VERIFICATION
# ------------------------------------------------------------------------------
log "Generating SHA256 checksum..."

sha256sum "$ARCHIVE" > "$ARCHIVE.sha256"

if ! sha256sum -c "$ARCHIVE.sha256"; then
    log "Checksum verification failed."
    exit 1
fi

log "Checksum verified successfully."

# ------------------------------------------------------------------------------
# 8. AGE-BASED RETENTION
# ------------------------------------------------------------------------------
log "Applying retention policy (${RETENTION_DAYS} days)..."

find "$BACKUP_DIR" \
    -type f \
    -name "backup_*.tar.gz" \
    -mmin "+$((RETENTION_DAYS * 1440))" \
    -print0 |
while IFS= read -r -d '' old_backup; do
    log "Deleting expired backup: $old_backup"
    rm -f -- "$old_backup" "$old_backup.sha256"
done

# ------------------------------------------------------------------------------
# 9. OPTIONAL REMOTE S3 TRANSFER
# ------------------------------------------------------------------------------
if [[ -n "$S3_DEST" ]]; then
    if command -v aws >/dev/null 2>&1; then
        log "Uploading backup to S3..."
        aws s3 cp "$ARCHIVE" "$S3_DEST/"
        aws s3 cp "$ARCHIVE.sha256" "$S3_DEST/"
        log "S3 upload completed."
    else
        log "WARNING: aws CLI not found; S3 upload skipped."
    fi
fi

# ------------------------------------------------------------------------------
# 10. SUMMARY & NOTIFICATION
# ------------------------------------------------------------------------------
SIZE=$(du -h "$ARCHIVE" | awk '{print $1}')

log "BACKUP COMPLETED SUCCESSFULLY"
log "Archive: $ARCHIVE"
log "Size: $SIZE"

notify "BACKUP SUCCESS: $ARCHIVE | Size: $SIZE"

exit 0
