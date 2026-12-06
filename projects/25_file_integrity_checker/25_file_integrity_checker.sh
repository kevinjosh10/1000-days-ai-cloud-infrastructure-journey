#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 25_file_integrity_checker.sh
# TRACK    : Mastering Linux & Shell Scripting — Day 25/30 (Week 12)
# JOURNEY  : Day 281 / 1000
# PURPOSE  : SHA-256 File Integrity Monitoring (FIM) & Baseline Auditor
# USAGE    : ./25_file_integrity_checker.sh [--init [--force] | --check]
# ==============================================================================

set -Eeuo pipefail

# ------------------------------------------------------------------------------
# 1. PATHS & CLEANUP TRAP
# ------------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${SCRIPT_DIR}/config/critical_files.txt"
BASELINE_DIR="${SCRIPT_DIR}/baselines"
BASELINE_FILE="${BASELINE_DIR}/baseline.sha256"
REPORT_DIR="${SCRIPT_DIR}/reports"
REPORT_FILE="${REPORT_DIR}/integrity_report.log"

MODE=""
FORCE_INIT=false

TEMP_DIR=$(mktemp -d)
cleanup() {
    rm -rf -- "$TEMP_DIR"
}
trap cleanup EXIT INT TERM

# ------------------------------------------------------------------------------
# 2. HELP & CLI PARSING
# ------------------------------------------------------------------------------
show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS]

Linux File Integrity Monitoring (FIM) utility using SHA-256 checksums.

Modes (choose one):
  --init          Generate trusted SHA-256 baseline (baselines/baseline.sha256)
  --check         Verify current files against trusted baseline

Options:
  --force         Allow overwriting an existing baseline during --init
  -h, --help      Display this help message and exit

Exit Codes:
  0 : Baseline initialized or all monitored files intact
  1 : Integrity violation detected (modified, missing, or new files)
  2 : Invalid arguments, missing config, symlink hazard, or corrupted baseline
EOF
}

if [[ $# -eq 0 ]]; then
    show_help
    exit 2
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --init)
            MODE="init"
            shift
            ;;
        --check)
            MODE="check"
            shift
            ;;
        --force)
            FORCE_INIT=true
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            echo "[ERROR] Unknown option: $1" >&2
            show_help
            exit 2
            ;;
    esac
done

if [[ -z "$MODE" ]]; then
    echo "[ERROR] Must specify either --init or --check." >&2
    show_help
    exit 2
fi

# ------------------------------------------------------------------------------
# 3. PREREQUISITE VALIDATION
# ------------------------------------------------------------------------------
if ! command -v sha256sum >/dev/null 2>&1; then
    echo "[ERROR] sha256sum utility is required." >&2
    exit 2
fi

if [[ ! -f "$CONFIG_FILE" || ! -r "$CONFIG_FILE" ]]; then
    echo "[ERROR] Critical files list not found or unreadable: $CONFIG_FILE" >&2
    exit 2
fi

mkdir -p "$BASELINE_DIR" "$REPORT_DIR"

utc_now() {
    date -u +"%Y-%m-%dT%H:%M:%SZ"
}

# ------------------------------------------------------------------------------
# 4. MODE: INITIALIZE BASELINE (--init)
# ------------------------------------------------------------------------------
run_init() {
    if [[ -f "$BASELINE_FILE" && "$FORCE_INIT" != true ]]; then
        echo "[ERROR] Baseline already exists: $BASELINE_FILE" >&2
        echo "[INFO] Use '--init --force' to overwrite intentionally." >&2
        exit 2
    fi

    local tmp_baseline="${BASELINE_DIR}/baseline.sha256.tmp.$$"
    : > "$tmp_baseline"

    local count=0
    while IFS= read -r rel_path || [[ -n "$rel_path" ]]; do
        # Strip optional CR and skip comments/blank lines
        rel_path="${rel_path//$'\r'/}"
        [[ -z "$rel_path" || "$rel_path" =~ ^[[:space:]]*# ]] && continue

        local full_path="${SCRIPT_DIR}/${rel_path}"

        if [[ -L "$full_path" ]]; then
            echo "[ERROR] Symlink detected (rejected for security): $rel_path" >&2
            rm -f -- "$tmp_baseline"
            exit 2
        fi

        if [[ ! -f "$full_path" || ! -r "$full_path" ]]; then
            echo "[ERROR] Monitored file missing or unreadable: $rel_path" >&2
            rm -f -- "$tmp_baseline"
            exit 2
        fi

        local hash
        hash=$(sha256sum -- "$full_path" | awk '{print $1}')
        printf "%s  %s\n" "$hash" "$rel_path" >> "$tmp_baseline"
        count=$(( count + 1 ))
    done < "$CONFIG_FILE"

    if (( count == 0 )); then
        echo "[ERROR] No valid file paths found in $CONFIG_FILE" >&2
        rm -f -- "$tmp_baseline"
        exit 2
    fi

    # Atomic replacement + restrictive permissions
    mv -- "$tmp_baseline" "$BASELINE_FILE"
    chmod 600 "$BASELINE_FILE"

    local ts
    ts=$(utc_now)
    echo "[$ts] [INIT] Baseline created with $count file(s): $BASELINE_FILE" | tee -a "$REPORT_FILE"
    exit 0
}

# ------------------------------------------------------------------------------
# 5. MODE: VERIFY INTEGRITY (--check)
# ------------------------------------------------------------------------------
run_check() {
    if [[ ! -f "$BASELINE_FILE" || ! -r "$BASELINE_FILE" ]]; then
        echo "[ERROR] Baseline not found: $BASELINE_FILE (run --init first)" >&2
        exit 2
    fi

    declare -A baseline_hashes
    declare -A current_hashes

    # Load and validate baseline
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line//$'\r'/}"
        [[ -z "$line" ]] && continue
        if [[ ! "$line" =~ ^([0-9a-f]{64})[[:space:]]+(.+)$ ]]; then
            echo "[ERROR] Corrupted baseline entry detected: $line" >&2
            exit 2
        fi
        baseline_hashes["${BASH_REMATCH[2]}"]="${BASH_REMATCH[1]}"
    done < "$BASELINE_FILE"

    # Compute current hashes for configured files
    while IFS= read -r rel_path || [[ -n "$rel_path" ]]; do
        rel_path="${rel_path//$'\r'/}"
        [[ -z "$rel_path" || "$rel_path" =~ ^[[:space:]]*# ]] && continue

        local full_path="${SCRIPT_DIR}/${rel_path}"
        if [[ -L "$full_path" ]]; then
            echo "[ALERT] SYMLINK_HAZARD: $rel_path" >&2
            current_hashes["$rel_path"]="SYMLINK"
        elif [[ -f "$full_path" && -r "$full_path" ]]; then
            current_hashes["$rel_path"]=$(sha256sum -- "$full_path" | awk '{print $1}')
        else
            current_hashes["$rel_path"]="MISSING"
        fi
    done < "$CONFIG_FILE"

    local ts
    ts=$(utc_now)
    local modified=0 missing=0 added=0 unchanged=0

    {
        echo "========================================================"
        echo "FILE INTEGRITY CHECK REPORT — $ts"
        echo "========================================================"

        for path in "${!baseline_hashes[@]}"; do
            if [[ -z "${current_hashes[$path]+_}" || "${current_hashes[$path]}" == "MISSING" ]]; then
                echo "[ALERT] MISSING: $path"
                missing=$(( missing + 1 ))
            elif [[ "${current_hashes[$path]}" == "SYMLINK" ]]; then
                echo "[ALERT] SYMLINK_DETECTED: $path"
                modified=$(( modified + 1 ))
            elif [[ "${current_hashes[$path]}" != "${baseline_hashes[$path]}" ]]; then
                echo "[ALERT] MODIFIED: $path"
                modified=$(( modified + 1 ))
            else
                echo "[OK] UNCHANGED: $path"
                unchanged=$(( unchanged + 1 ))
            fi
        done

        for path in "${!current_hashes[@]}"; do
            if [[ -z "${baseline_hashes[$path]+_}" && "${current_hashes[$path]}" != "MISSING" ]]; then
                echo "[ALERT] NEW_FILE: $path"
                added=$(( added + 1 ))
            fi
        done

        echo "--------------------------------------------------------"
        echo "Summary: Unchanged=$unchanged | Modified=$modified | Missing=$missing | New=$added"
        echo "========================================================"
    } | tee -a "$REPORT_FILE"

    if (( modified > 0 || missing > 0 || added > 0 )); then
        exit 1
    fi

    exit 0
}

case "$MODE" in
    init)  run_init ;;
    check) run_check ;;
esac
