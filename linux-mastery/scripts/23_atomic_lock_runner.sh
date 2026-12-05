#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 23_atomic_lock_runner.sh
# TRACK    : Linux & Shell Scripting — Day 23/30 (Week 12)
# JOURNEY  : Day 279 / 1000
# PURPOSE  : Signal Traps, Mutex Locks (flock / mkdir) & Atomic Cleanup Runner
# USAGE    : ./23_atomic_lock_runner.sh [OPTIONS]
# ==============================================================================

set -Eeuo pipefail

# ------------------------------------------------------------------------------
# 1. CONFIGURATION & DEFAULTS
# ------------------------------------------------------------------------------
USER_ID="${UID:-$(id -u)}"
LOCK_FILE="${TMPDIR:-/tmp}/atomic_lock_runner_${USER_ID}.lock"
LOCK_DIR=""
LOCK_MODE=""
LOCK_OWNED=false
TEMP_DIR=""
BATCH_COUNT=10
BATCH_DELAY=2
REPORT_OUT=""

show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS]

Batch-processing runner with exclusive mutex locking, signal traps
(EXIT, SIGINT, SIGTERM), and atomic temporary workspace cleanup.

Options:
  -l, --lock-file PATH   Custom lock file path (default: \$TMPDIR/atomic_lock_runner_\${UID}.lock)
  -b, --batches NUM      Number of batches to process (default: 10)
  -d, --delay SEC        Sleep duration per batch in seconds (default: 2)
  -o, --output PATH      Persist final report outside temporary workspace
  -h, --help             Display this help message and exit

Locking Strategy:
  - Primary:  flock -n on FD 200 (kernel-managed advisory lock on Linux)
  - Fallback: Atomic mkdir directory lock (portable on macOS / Git Bash)

Exit Codes:
  0   : Batch execution and cleanup completed cleanly
  1   : Lock held by another instance, invalid args, or runtime error
  130 : Terminated via SIGINT (CTRL+C)
  143 : Terminated via SIGTERM
EOF
}

# ------------------------------------------------------------------------------
# 2. TIMESTAMPED LOGGING
# ------------------------------------------------------------------------------
log_msg() {
    local level="$1"
    shift
    printf "[%s] [%-7s] %s\n" "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$*"
}

# ------------------------------------------------------------------------------
# 3. CLI ARGUMENT PARSING
# ------------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            show_help
            exit 0
            ;;
        -l|--lock-file)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "[ERROR] --lock-file requires a valid path." >&2
                exit 1
            fi
            LOCK_FILE="$2"
            shift 2
            ;;
        -b|--batches)
            if [[ $# -lt 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
                echo "[ERROR] --batches requires a positive integer." >&2
                exit 1
            fi
            BATCH_COUNT="$2"
            shift 2
            ;;
        -d|--delay)
            if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
                echo "[ERROR] --delay requires a non-negative number." >&2
                exit 1
            fi
            BATCH_DELAY="$2"
            shift 2
            ;;
        -o|--output)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "[ERROR] --output requires a file path." >&2
                exit 1
            fi
            REPORT_OUT="$2"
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

# ------------------------------------------------------------------------------
# 4. CLEANUP & SIGNAL HANDLERS
# ------------------------------------------------------------------------------
cleanup() {
    local exit_code=$?

    echo ""
    echo "========================================"
    log_msg "CLEANUP" "Starting atomic cleanup (status=$exit_code)..."

    if [[ -n "$TEMP_DIR" && -d "$TEMP_DIR" ]]; then
        rm -rf -- "$TEMP_DIR"
        log_msg "CLEANUP" "Temporary workspace removed: $TEMP_DIR"
    fi

    if [[ "$LOCK_OWNED" == true && "$LOCK_MODE" == "mkdir" && -n "$LOCK_DIR" && -d "$LOCK_DIR" ]]; then
        rm -f -- "$LOCK_DIR/pid" 2>/dev/null || true
        rmdir -- "$LOCK_DIR" 2>/dev/null || true
        log_msg "CLEANUP" "Atomic lock directory released: $LOCK_DIR"
    fi

    log_msg "CLEANUP" "Exiting with status: $exit_code"
    echo "========================================"

    return "$exit_code"
}

trap cleanup EXIT
trap 'echo ""; log_msg "SIGNAL" "SIGINT received (CTRL+C). Initiating graceful exit..."; exit 130' INT
trap 'echo ""; log_msg "SIGNAL" "SIGTERM received. Initiating graceful exit..."; exit 143' TERM

# ------------------------------------------------------------------------------
# 5. ACQUIRE MUTEX LOCK (FLOCK PRIMARY / ATOMIC MKDIR FALLBACK)
# ------------------------------------------------------------------------------
log_msg "INFO" "Starting Atomic Lock Runner (PID: $$)"

if command -v flock >/dev/null 2>&1; then
    LOCK_MODE="flock"
    exec 200>"$LOCK_FILE"

    if ! flock -n 200; then
        log_msg "ERROR" "Another instance holds flock on: $LOCK_FILE" >&2
        log_msg "INFO" "Exiting without starting the job."
        exit 1
    fi
    LOCK_OWNED=true
    log_msg "LOCK" "Exclusive flock acquired on FD 200 ($LOCK_FILE)"
else
    LOCK_MODE="mkdir"
    LOCK_DIR="${LOCK_FILE}.d"

    if ! mkdir "$LOCK_DIR" 2>/dev/null; then
        # Check for stale lock if PID file exists and process is no longer alive
        if [[ -f "$LOCK_DIR/pid" ]]; then
            stale_pid=$(cat "$LOCK_DIR/pid" 2>/dev/null || true)
            if [[ -n "$stale_pid" ]] && ! kill -0 "$stale_pid" 2>/dev/null; then
                log_msg "WARN" "Recovering stale lock directory left by dead PID $stale_pid" >&2
                rm -f -- "$LOCK_DIR/pid" 2>/dev/null || true
                rmdir -- "$LOCK_DIR" 2>/dev/null || true
                if mkdir "$LOCK_DIR" 2>/dev/null; then
                    LOCK_OWNED=true
                    echo "$$" > "$LOCK_DIR/pid"
                    log_msg "LOCK" "Recovered and acquired atomic mkdir lock ($LOCK_DIR)"
                else
                    log_msg "ERROR" "Another instance acquired the lock concurrently!" >&2
                    exit 1
                fi
            else
                log_msg "ERROR" "Another instance is already running (PID: ${stale_pid:-unknown})!" >&2
                log_msg "INFO" "Exiting without starting the job."
                exit 1
            fi
        else
            log_msg "ERROR" "Another instance holds atomic lock directory: $LOCK_DIR" >&2
            log_msg "INFO" "Exiting without starting the job."
            exit 1
        fi
    else
        LOCK_OWNED=true
        echo "$$" > "$LOCK_DIR/pid"
        log_msg "LOCK" "Exclusive atomic mkdir lock acquired ($LOCK_DIR)"
    fi
fi

# ------------------------------------------------------------------------------
# 6. CREATE TEMPORARY WORKSPACE
# ------------------------------------------------------------------------------
TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/atomic_runner.XXXXXX")
log_msg "TEMP" "Workspace created: $TEMP_DIR"

# ------------------------------------------------------------------------------
# 7. SIMULATED BATCH PROCESSING
# ------------------------------------------------------------------------------
echo ""
log_msg "JOB" "Starting batch processing ($BATCH_COUNT batch(es), delay=${BATCH_DELAY}s)..."

for (( step = 1; step <= BATCH_COUNT; step++ )); do
    log_msg "JOB" "Processing batch $step / $BATCH_COUNT"
    printf "[%s] Batch %d / %d completed (PID=%d)\n" \
        "$(date '+%Y-%m-%d %H:%M:%S')" "$step" "$BATCH_COUNT" "$$" \
        >> "$TEMP_DIR/batch_results.txt"
    sleep "$BATCH_DELAY"
done

# ------------------------------------------------------------------------------
# 8. GENERATE FINAL REPORT
# ------------------------------------------------------------------------------
echo ""
log_msg "REPORT" "Generating batch execution summary..."
echo "----------------------------------------"
cat "$TEMP_DIR/batch_results.txt"
echo "----------------------------------------"

if [[ -n "$REPORT_OUT" ]]; then
    mkdir -p "$(dirname "$REPORT_OUT")"
    cp -- "$TEMP_DIR/batch_results.txt" "$REPORT_OUT"
    log_msg "REPORT" "Persistent report written to: $REPORT_OUT"
fi

log_msg "SUCCESS" "Batch job completed successfully!"
exit 0
