#!/usr/bin/env bash

# ==========================================
# Process Resource Monitor
# Day 18/30 - AWK Core Architecture
# Day 273/1000 - Cloud Infrastructure Journey
# ==========================================

set -o pipefail

# ------------------------------------------------------------------------------
# 1. CONFIGURATION & CONSTANTS
# ------------------------------------------------------------------------------
CPU_THRESHOLD=50
MEM_THRESHOLD=10
DATA_FILE=""

show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS] [PROCESS_DATA_FILE]

Linux Process Resource Monitor using Bash & AWK.

Options:
  -c NUM, --cpu NUM    CPU threshold percentage (default: 50)
  -m NUM, --mem NUM    Memory threshold percentage (default: 10)
  -h, --help           Show this help message and exit

Arguments:
  PROCESS_DATA_FILE    Optional text file containing 'ps aux' output for offline audit.
                       If omitted, live system processes are collected using 'ps aux'.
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
        -c|--cpu)
            CPU_THRESHOLD="$2"
            shift 2
            ;;
        -m|--mem)
            MEM_THRESHOLD="$2"
            shift 2
            ;;
        -*)
            echo "ERROR: Unknown option: $1" >&2
            show_help
            exit 1
            ;;
        *)
            DATA_FILE="$1"
            shift
            ;;
    esac
done

echo "======================================"
echo "       LINUX RESOURCE MONITOR"
echo "======================================"

echo
if [[ -n "$DATA_FILE" ]]; then
    if [[ ! -f "$DATA_FILE" ]]; then
        echo "ERROR: File not found: $DATA_FILE" >&2
        exit 1
    fi
    echo "Processing process records from: $DATA_FILE..."
    RUN_COLLECTION() { cat "$DATA_FILE"; }
else
    echo "Collecting process information..."
    RUN_COLLECTION() { ps aux; }
fi

# ------------------------------------------------------------------------------
# 3. AWK PROCESSING PIPELINE
# ------------------------------------------------------------------------------
RUN_COLLECTION | awk -v cpu_limit="$CPU_THRESHOLD" \
           -v mem_limit="$MEM_THRESHOLD" '

BEGIN {
    printf "\n%-10s %-10s %-10s %-10s\n",
           "PID", "CPU(%)", "MEM(%)", "STATUS"

    print "------------------------------------------"

    count = 0
    total_cpu = 0
    total_mem = 0
    high_cpu = 0
    high_mem = 0
}

NR == 1 {
    next
}

{
    pid = $2
    cpu = $3
    mem = $4

    count++

    total_cpu += cpu
    total_mem += mem

    status = "NORMAL"

    if (cpu >= cpu_limit) {
        status = "HIGH CPU"
        high_cpu++
    }

    if (mem >= mem_limit) {
        status = (status == "NORMAL") ? "HIGH MEM" : "HIGH BOTH"
        high_mem++
    }

    if (cpu >= cpu_limit || mem >= mem_limit) {
        printf "%-10s %-10.2f %-10.2f %-10s\n",
               pid, cpu, mem, status
    }
}

END {

    print "\n======================================"
    print "           RESOURCE SUMMARY"
    print "======================================"

    printf "Total processes       : %d\n", count
    printf "Aggregate CPU         : %.2f%%\n", total_cpu
    printf "Aggregate Memory      : %.2f%%\n", total_mem

    printf "High CPU processes    : %d\n", high_cpu
    printf "High Memory processes : %d\n", high_mem

    if (count > 0) {
        printf "Average CPU           : %.2f%%\n",
               total_cpu / count

        printf "Average Memory        : %.2f%%\n",
               total_mem / count
    }

    print "======================================"
}
'

if [[ ${PIPESTATUS[0]} -ne 0 ]]; then
    echo "ERROR: Unable to collect process information."
    exit 1
fi

echo
echo "Monitoring completed."
