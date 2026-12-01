#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 19_ip_traffic_aggregator.sh
# TRACK    : Linux & Shell Scripting — Day 19/30 (Week 11)
# JOURNEY  : Day 275 / 1000
# PURPOSE  : Advanced AWK Associative Arrays & IP Traffic Log Aggregator
# USAGE    : ./19_ip_traffic_aggregator.sh [OPTIONS] [LOG_FILE]
# ==============================================================================

set -euo pipefail

# ------------------------------------------------------------------------------
# 1. COLOR & FORMATTING CONSTANTS
# ------------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

# ------------------------------------------------------------------------------
# 2. CONFIGURATION & DEFAULTS
# ------------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE=""
BYTES_THRESHOLD=0
SORT_OUTPUT=true

show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS] [LOG_FILE]

IP Traffic Aggregator & HTTP Status Analyzer using Advanced AWK Associative Arrays.

Arguments:
  LOG_FILE                  Path to access log file (format: IP METHOD PATH STATUS BYTES)
                            Defaults to ./access.log or ${SCRIPT_DIR}/sample_access.log

Options:
  -t BYTES, --threshold N   Flag IPs exceeding N total bytes (default: 0, disabled)
  --no-sort                 Preserve AWK hash iteration order instead of sorting by traffic
  -h, --help                Display this help message and exit

Exit Codes:
  0 : Report generated successfully
  1 : Missing, unreadable, or invalid log input
EOF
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
        -t|--threshold)
            if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+$ ]]; then
                echo -e "${RED}[ERROR] --threshold requires a non-negative integer.${RESET}" >&2
                exit 1
            fi
            BYTES_THRESHOLD="$2"
            shift 2
            ;;
        --no-sort)
            SORT_OUTPUT=false
            shift
            ;;
        -*)
            echo -e "${RED}[ERROR] Unknown option: $1${RESET}" >&2
            show_help
            exit 1
            ;;
        *)
            if [[ -z "$LOG_FILE" ]]; then
                LOG_FILE="$1"
            else
                echo -e "${RED}[ERROR] Unexpected extra argument: $1${RESET}" >&2
                show_help
                exit 1
            fi
            shift
            ;;
    esac
done

if [[ -z "$LOG_FILE" ]]; then
    if [[ -f "access.log" ]]; then
        LOG_FILE="access.log"
    else
        LOG_FILE="${SCRIPT_DIR}/sample_access.log"
    fi
fi

if [[ ! -f "$LOG_FILE" ]]; then
    echo -e "${RED}[ERROR] Log file not found: ${LOG_FILE}${RESET}" >&2
    exit 1
fi

if [[ ! -r "$LOG_FILE" ]]; then
    echo -e "${RED}[ERROR] Cannot read log file: ${LOG_FILE}${RESET}" >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# 4. AWK AGGREGATION ENGINE
# ------------------------------------------------------------------------------
echo -e "${CYAN}============================================================${RESET}"
echo -e "${BOLD}${CYAN}          IP TRAFFIC & STATUS LOG AGGREGATOR                ${RESET}"
echo -e "${CYAN}============================================================${RESET}"
echo -e "${BLUE}[INFO]${RESET} Log Source : ${BOLD}${LOG_FILE}${RESET}"
echo -e "${BLUE}[INFO]${RESET} Timestamp  : $(date '+%Y-%m-%d %H:%M:%S')"
echo

awk -v threshold="$BYTES_THRESHOLD" -v sort_rows="$SORT_OUTPUT" '
BEGIN {
    total_requests = 0
    total_bytes    = 0
    invalid        = 0
    status_2xx     = 0
    status_3xx     = 0
    status_4xx     = 0
    status_5xx     = 0
}

# Skip blank or comment lines
/^[[:space:]]*$/ || /^[[:space:]]*#/ {
    next
}

{
    if (NF < 5) {
        invalid++
        next
    }

    ip     = $1
    status = $4
    bytes  = $5

    if (bytes !~ /^[0-9]+$/ || status !~ /^[0-9]{3}$/) {
        invalid++
        next
    }

    requests[ip]++
    traffic[ip] += bytes

    if (!(ip in max_req) || bytes > max_req[ip]) {
        max_req[ip] = bytes
    }

    total_requests++
    total_bytes += bytes

    if (status >= 200 && status < 300) {
        status_2xx++
    } else if (status >= 300 && status < 400) {
        status_3xx++
    } else if (status >= 400 && status < 500) {
        status_4xx++
        errors[ip]++
    } else if (status >= 500 && status < 600) {
        status_5xx++
        errors[ip]++
    }
}

END {
    printf "%-18s %10s %14s %10s %s\n",
           "CLIENT IP", "REQUESTS", "TRAFFIC (MiB)", "ERRORS", "FLAG"
    print "------------------------------------------------------------"

    # Build temporary index for sorting if GNU awk PROCINFO is unavailable or sort_rows is requested
    n = 0
    for (ip in requests) {
        n++
        ips[n] = ip
    }

    if (sort_rows == "true" && n > 1) {
        # Simple insertion sort descending by traffic[ip] for POSIX portability
        for (i = 2; i <= n; i++) {
            key_ip = ips[i]
            j = i - 1
            while (j >= 1 && traffic[ips[j]] < traffic[key_ip]) {
                ips[j + 1] = ips[j]
                j--
            }
            ips[j + 1] = key_ip
        }
    }

    for (i = 1; i <= n; i++) {
        ip      = ips[i]
        mib     = traffic[ip] / (1024 * 1024)
        err_cnt = (ip in errors) ? errors[ip] : 0
        flag    = (threshold > 0 && traffic[ip] > threshold) ? "HIGH_TRAFFIC" : "NORMAL"

        printf "%-18s %10d %14.2f %10d %s\n",
               ip, requests[ip], mib, err_cnt, flag
    }

    print "------------------------------------------------------------"
    printf "Unique Client IPs  : %d\n", n
    printf "Valid Requests     : %d\n", total_requests
    printf "Invalid Records    : %d\n", invalid
    printf "Total Traffic      : %d bytes (%.2f MiB)\n",
           total_bytes, total_bytes / (1024 * 1024)

    if (total_requests > 0) {
        printf "Avg Response Size  : %.2f KiB\n",
               (total_bytes / total_requests) / 1024
    }

    print ""
    print "HTTP Status Breakdown:"
    printf "  2xx (Success)    : %d\n", status_2xx
    printf "  3xx (Redirect)   : %d\n", status_3xx
    printf "  4xx (Client Err) : %d\n", status_4xx
    printf "  5xx (Server Err) : %d\n", status_5xx
    print "============================================================"
}
' "$LOG_FILE"
