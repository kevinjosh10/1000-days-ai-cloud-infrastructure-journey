#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 26_parallel_ping_sweep.sh
# TRACK    : Mastering Linux & Shell Scripting — Day 26/30 (Week 12)
# JOURNEY  : Day 282 / 1000
# PURPOSE  : Parallel /24 Subnet Scanner using Bash Worker Pools & wait -n
# USAGE    : ./26_parallel_ping_sweep.sh [OPTIONS] <SUBNET_PREFIX>
# ==============================================================================

set -Eeuo pipefail

# ------------------------------------------------------------------------------
# 1. CONFIGURATION & DEFAULTS
# ------------------------------------------------------------------------------
MAX_JOBS=4
START_HOST=1
END_HOST=254
PING_TIMEOUT="2s"
SUBNET_INPUT=""
ALIVE_FILE=""

show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS] <SUBNET_PREFIX>

Parallel /24 IPv4 subnet scanner using Bash background workers, jobs -rp,
wait -n concurrency control, and execution timeouts.

Arguments:
  SUBNET_PREFIX         First 3 octets (e.g. 192.168.1) or CIDR (192.168.1.0/24)

Options:
  -j, --jobs NUM        Maximum concurrent worker processes (default: 4)
  -s, --start NUM       Starting host octet 1-254 (default: 1)
  -e, --end NUM         Ending host octet 1-254 (default: 254)
  -t, --timeout DUR     Per-host ping timeout (default: 2s)
  -h, --help            Display this help message and exit

Exit Codes:
  0   : Scan completed successfully
  1   : Invalid arguments or missing prerequisites
  130 : Interrupted via SIGINT (CTRL+C)
  143 : Terminated via SIGTERM
EOF
}

# ------------------------------------------------------------------------------
# 2. CLEANUP & SIGNAL TRAPS
# ------------------------------------------------------------------------------
cleanup() {
    local exit_code=$?
    local pids

    # Terminate any remaining background workers to prevent orphaned processes
    pids=$(jobs -rp 2>/dev/null || true)
    if [[ -n "$pids" ]]; then
        kill $pids 2>/dev/null || true
        wait $pids 2>/dev/null || true
    fi

    if [[ -n "$ALIVE_FILE" && -f "$ALIVE_FILE" ]]; then
        rm -f -- "$ALIVE_FILE"
    fi

    return "$exit_code"
}

trap cleanup EXIT
trap 'echo ""; echo "[SIGNAL] SIGINT received. Terminating active workers..."; exit 130' INT
trap 'echo ""; echo "[SIGNAL] SIGTERM received. Terminating active workers..."; exit 143' TERM

# ------------------------------------------------------------------------------
# 3. CLI ARGUMENT PARSING
# ------------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            show_help
            exit 0
            ;;
        -j|--jobs)
            if [[ $# -lt 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
                echo "[ERROR] --jobs requires a positive integer." >&2
                exit 1
            fi
            MAX_JOBS="$2"
            shift 2
            ;;
        -s|--start)
            if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+$ || "$2" -lt 1 || "$2" -gt 254 ]]; then
                echo "[ERROR] --start must be between 1 and 254." >&2
                exit 1
            fi
            START_HOST="$2"
            shift 2
            ;;
        -e|--end)
            if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+$ || "$2" -lt 1 || "$2" -gt 254 ]]; then
                echo "[ERROR] --end must be between 1 and 254." >&2
                exit 1
            fi
            END_HOST="$2"
            shift 2
            ;;
        -t|--timeout)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "[ERROR] --timeout requires a duration (e.g. 2s)." >&2
                exit 1
            fi
            PING_TIMEOUT="$2"
            shift 2
            ;;
        -*)
            echo "[ERROR] Unknown option: $1" >&2
            show_help
            exit 1
            ;;
        *)
            if [[ -z "$SUBNET_INPUT" ]]; then
                SUBNET_INPUT="$1"
            else
                echo "[ERROR] Unexpected extra argument: $1" >&2
                exit 1
            fi
            shift
            ;;
    esac
done

if [[ -z "$SUBNET_INPUT" ]]; then
    echo "[ERROR] Subnet prefix is required." >&2
    show_help
    exit 1
fi

if (( START_HOST > END_HOST )); then
    echo "[ERROR] --start ($START_HOST) cannot exceed --end ($END_HOST)." >&2
    exit 1
fi

# Normalize 192.168.1.0/24 -> 192.168.1
SUBNET_PREFIX="${SUBNET_INPUT%.0/24}"
SUBNET_PREFIX="${SUBNET_PREFIX%.}"

if [[ ! "$SUBNET_PREFIX" =~ ^([0-9]{1,3}\.){2}[0-9]{1,3}$ ]]; then
    echo "[ERROR] Invalid /24 subnet prefix: $SUBNET_INPUT (expected e.g. 192.168.1)" >&2
    exit 1
fi

for cmd in ping timeout awk; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "[ERROR] Required utility missing: $cmd" >&2
        exit 1
    fi
done

# Detect Linux iputils ping (-c 1 -W 1) vs Windows ping.exe (-n 1 -w 500)
IS_LINUX_PING=false
if ping -V >/dev/null 2>&1; then
    IS_LINUX_PING=true
fi

ALIVE_FILE=$(mktemp)

# ------------------------------------------------------------------------------
# 4. WORKER FUNCTION
# ------------------------------------------------------------------------------
ping_worker() {
    local target_ip="$1"
    local rc=0

    if [[ "$IS_LINUX_PING" == true ]]; then
        timeout "$PING_TIMEOUT" ping -c 1 -W 1 "$target_ip" >/dev/null 2>&1 || rc=$?
    else
        timeout "$PING_TIMEOUT" ping -n 1 -w 500 "$target_ip" >/dev/null 2>&1 || rc=$?
    fi

    if (( rc == 0 )); then
        echo "[ALIVE] $target_ip"
        echo "$target_ip" >> "$ALIVE_FILE"
    fi
}

# ------------------------------------------------------------------------------
# 5. PARALLEL WORKER POOL EXECUTION
# ------------------------------------------------------------------------------
echo "=================================="
echo "     PARALLEL SUBNET SCANNER"
echo "=================================="
echo ""
echo "Subnet: ${SUBNET_PREFIX}.0/24 (hosts ${START_HOST}..${END_HOST})"
echo "Max workers: $MAX_JOBS"
echo ""

START_TIME=$(date +%s.%N 2>/dev/null || date +%s)

for (( host = START_HOST; host <= END_HOST; host++ )); do
    while (( $(jobs -rp | wc -l) >= MAX_JOBS )); do
        wait -n 2>/dev/null || true
    done

    ping_worker "${SUBNET_PREFIX}.${host}" &
done

# Wait for all remaining workers to finish
wait

END_TIME=$(date +%s.%N 2>/dev/null || date +%s)
ELAPSED=$(awk -v s="$START_TIME" -v e="$END_TIME" 'BEGIN { printf "%.2f", (e - s) }')

TOTAL_CHECKED=$(( END_HOST - START_HOST + 1 ))
ALIVE_COUNT=$(wc -l < "$ALIVE_FILE" | tr -d ' ')

echo ""
echo "=================================="
echo "SCAN SUMMARY"
echo "=================================="
echo "Total hosts checked: $TOTAL_CHECKED"
echo "Alive hosts: $ALIVE_COUNT"
echo "Workers: $MAX_JOBS"
echo "Execution time: ${ELAPSED} seconds"
echo "=================================="

exit 0
