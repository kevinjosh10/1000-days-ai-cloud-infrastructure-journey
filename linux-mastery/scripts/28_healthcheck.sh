#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 28_healthcheck.sh
# TRACK    : Mastering Linux & Shell Scripting — Day 28/30 (Week 12)
# JOURNEY  : Day 284 / 1000
# PURPOSE  : Automated Server Health Dashboard, Threshold Alerts & JSON Telemetry
# USAGE    : ./28_healthcheck.sh [--once | --daemon | --help] [OPTIONS]
# ==============================================================================

set -uo pipefail

# ------------------------------------------------------------------------------
# 1. CONFIGURATION & DEFAULTS
# ------------------------------------------------------------------------------
DISK_THRESHOLD="${DISK_THRESHOLD:-85}"
RAM_THRESHOLD="${RAM_THRESHOLD:-90}"
CPU_THRESHOLD="${CPU_THRESHOLD:-90}"
INODE_THRESHOLD="${INODE_THRESHOLD:-90}"

INTERVAL="${INTERVAL:-60}"
ALERT_COOLDOWN="${ALERT_COOLDOWN:-3600}"
ALERT_EMAIL="${ALERT_EMAIL:-}"

REPORT_DIR="${REPORT_DIR:-./reports}"
ALERT_STATE="${ALERT_STATE:-./.last_alert}"
MODE="once"
NO_CLEAR=false

HOSTNAME_VALUE=$(hostname)

# Colors (disabled automatically when stdout is not a TTY)
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    NC='\033[0m'
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    NC=''
fi

show_help() {
    cat << EOF
Usage: ${0##*/} [MODE] [OPTIONS]

Automated Linux Server Health & Resource Metric Collector.

Modes:
  --once                    Run a single health check and exit (default)
  --daemon                  Run continuous monitoring loop every INTERVAL seconds
  -h, --help                Display this help message and exit

Options:
  --report-dir DIR          Directory for JSON health reports (default: ./reports)
  --disk-threshold NUM      Disk usage warning threshold % (default: 85)
  --no-clear                Skip clearing terminal screen before dashboard output

Environment Variables:
  ALERT_EMAIL               Optional recipient for mail alerts (with cooldown)
  ALERT_COOLDOWN            Seconds between alert emails (default: 3600)
EOF
}

# ------------------------------------------------------------------------------
# 2. CLI ARGUMENT PARSING
# ------------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case "$1" in
        --once)
            MODE="once"
            shift
            ;;
        --daemon)
            MODE="daemon"
            shift
            ;;
        --report-dir)
            REPORT_DIR="$2"
            shift 2
            ;;
        --disk-threshold)
            DISK_THRESHOLD="$2"
            shift 2
            ;;
        --no-clear)
            NO_CLEAR=true
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            show_help
            exit 1
            ;;
    esac
done

mkdir -p "$REPORT_DIR"

# ------------------------------------------------------------------------------
# 3. METRIC COLLECTORS
# ------------------------------------------------------------------------------
get_cpu_usage() {
    if [[ ! -r /proc/stat ]]; then
        echo 0
        return
    fi

    local cpu user nice system idle iowait irq softirq steal rest
    read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
    local total1=$(( ${user:-0} + ${nice:-0} + ${system:-0} + ${idle:-0} + ${iowait:-0} + ${irq:-0} + ${softirq:-0} + ${steal:-0} ))
    local idle1=$(( ${idle:-0} + ${iowait:-0} ))

    sleep 1

    read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
    local total2=$(( ${user:-0} + ${nice:-0} + ${system:-0} + ${idle:-0} + ${iowait:-0} + ${irq:-0} + ${softirq:-0} + ${steal:-0} ))
    local idle2=$(( ${idle:-0} + ${iowait:-0} ))

    local total_diff=$(( total2 - total1 ))
    local idle_diff=$(( idle2 - idle1 ))

    if (( total_diff > 0 )); then
        echo $(( (total_diff - idle_diff) * 100 / total_diff ))
    else
        echo 0
    fi
}

get_ram_usage() {
    if [[ ! -r /proc/meminfo ]]; then
        echo 0
        return
    fi

    local total=0 available=0
    read -r total available < <(
        awk '
        /MemTotal/     { t = $2 }
        /MemAvailable/ { a = $2 }
        END            { print t + 0, a + 0 }
        ' /proc/meminfo
    )

    if (( total > 0 )); then
        echo $(( (total - available) * 100 / total ))
    else
        echo 0
    fi
}

get_swap_usage() {
    if [[ ! -r /proc/meminfo ]]; then
        echo 0
        return
    fi

    awk '
    /SwapTotal/ { total = $2 }
    /SwapFree/  { free  = $2 }
    END {
        if (total > 0)
            printf "%.0f\n", (total - free) * 100 / total
        else
            print 0
    }' /proc/meminfo
}

get_disk_usage() {
    local val
    val=$(df -P / 2>/dev/null | awk 'NR==2 { for (i=1; i<=NF; i++) if ($i ~ /^[0-9]+%$/) { gsub("%", "", $i); print $i; exit } }')
    if [[ "$val" =~ ^[0-9]+$ ]]; then
        echo "$val"
    else
        echo 0
    fi
}

get_inode_usage() {
    local val
    val=$(df -Pi / 2>/dev/null | awk 'NR==2 { for (i=1; i<=NF; i++) if ($i ~ /^[0-9]+%$/) { gsub("%", "", $i); print $i; exit } }')
    if [[ "$val" =~ ^[0-9]+$ ]]; then
        echo "$val"
    else
        echo 0
    fi
}

get_zombie_count() {
    ps -eo stat 2>/dev/null |
        awk '$1 ~ /^Z/ { count++ } END { print count + 0 }'
}

get_established_connections() {
    if command -v ss >/dev/null 2>&1; then
        ss -tan state established 2>/dev/null | tail -n +2 | wc -l | tr -d ' '
    elif command -v netstat >/dev/null 2>&1; then
        netstat -an 2>/dev/null | grep -c "ESTABLISHED" || true
    else
        echo 0
    fi
}

get_listening_ports() {
    if command -v ss >/dev/null 2>&1; then
        ss -tuln 2>/dev/null | tail -n +2 | wc -l | tr -d ' '
    elif command -v netstat >/dev/null 2>&1; then
        netstat -an 2>/dev/null | grep -c "LISTENING" || true
    else
        echo 0
    fi
}

# ------------------------------------------------------------------------------
# 4. THRESHOLD EVALUATION, DASHBOARD & ALERTING
# ------------------------------------------------------------------------------
check_threshold() {
    local metric="$1"
    local value="$2"
    local threshold="$3"

    if (( value > threshold )); then
        echo "$metric (${value}% > ${threshold}%)" >> "$ALERTS_FILE"
        return 1
    fi
    return 0
}

show_metric() {
    local name="$1"
    local value="$2"
    local threshold="$3"

    if (( value > threshold )); then
        printf "${RED}%-25s %s%% [WARNING]${NC}\n" "$name" "$value"
    else
        printf "${GREEN}%-25s %s%% [OK]${NC}\n" "$name" "$value"
    fi
}

send_alert() {
    [[ -z "$ALERT_EMAIL" ]] && return 0
    [[ ! -s "$ALERTS_FILE" ]] && return 0
    command -v mail >/dev/null 2>&1 || return 0

    local now last=0
    now=$(date +%s)

    if [[ -f "$ALERT_STATE" ]]; then
        read -r last < "$ALERT_STATE" || last=0
    fi

    if (( now - last < ALERT_COOLDOWN )); then
        return 0
    fi

    {
        echo "Server: $HOSTNAME_VALUE"
        echo "Time: $(date -u +'%Y-%m-%dT%H:%M:%SZ')"
        echo
        echo "Threshold violations:"
        cat "$ALERTS_FILE"
    } | mail -s "SERVER HEALTH WARNING: $HOSTNAME_VALUE" "$ALERT_EMAIL"

    if (( $? == 0 )); then
        echo "$now" > "$ALERT_STATE"
        echo "Email alert submitted."
    else
        echo "Email submission failed." >&2
    fi
}

# ------------------------------------------------------------------------------
# 5. MAIN HEALTH CHECK ROUTINE
# ------------------------------------------------------------------------------
run_healthcheck() {
    local timestamp
    timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    ALERTS_FILE=$(mktemp)

    local cpu ram swap disk inode zombies connections ports
    cpu=$(get_cpu_usage)
    ram=$(get_ram_usage)
    swap=$(get_swap_usage)
    disk=$(get_disk_usage)
    inode=$(get_inode_usage)
    zombies=$(get_zombie_count)
    connections=$(get_established_connections)
    ports=$(get_listening_ports)

    local status="HEALTHY"
    check_threshold "CPU" "$cpu" "$CPU_THRESHOLD" || status="WARNING"
    check_threshold "RAM" "$ram" "$RAM_THRESHOLD" || status="WARNING"
    check_threshold "DISK" "$disk" "$DISK_THRESHOLD" || status="WARNING"
    check_threshold "INODES" "$inode" "$INODE_THRESHOLD" || status="WARNING"

    if [[ "$NO_CLEAR" != true && -t 1 ]]; then
        clear
    fi

    echo "========================================"
    echo "        SERVER HEALTH DASHBOARD"
    echo "========================================"
    echo "Hostname : $HOSTNAME_VALUE"
    echo "Timestamp: $timestamp"
    echo

    show_metric "CPU Usage" "$cpu" "$CPU_THRESHOLD"
    show_metric "RAM Usage" "$ram" "$RAM_THRESHOLD"
    show_metric "Disk Usage" "$disk" "$DISK_THRESHOLD"
    show_metric "Inode Usage" "$inode" "$INODE_THRESHOLD"

    echo
    echo "Swap Usage             : ${swap}%"
    echo "Zombie Processes       : $zombies"
    echo "Established Connections: $connections"
    echo "Listening Ports        : $ports"
    echo
    echo "Overall Status: $status"
    echo "========================================"

    local report="$REPORT_DIR/health_$(date -u +%Y%m%dT%H%M%SZ).json"

    if command -v jq >/dev/null 2>&1; then
        jq -n \
            --arg hostname "$HOSTNAME_VALUE" \
            --arg timestamp "$timestamp" \
            --arg status "$status" \
            --argjson cpu "$cpu" \
            --argjson ram "$ram" \
            --argjson swap "$swap" \
            --argjson disk "$disk" \
            --argjson inode "$inode" \
            --argjson zombies "$zombies" \
            --argjson connections "$connections" \
            --argjson ports "$ports" \
            '{
                hostname: $hostname,
                timestamp: $timestamp,
                status: $status,
                metrics: {
                    cpu_usage: $cpu,
                    ram_usage: $ram,
                    swap_usage: $swap,
                    disk_usage: $disk,
                    inode_usage: $inode,
                    zombie_processes: $zombies,
                    established_connections: $connections,
                    listening_ports: $ports
                }
            }' > "$report"
    else
        cat > "$report" <<EOF
{
  "hostname": "${HOSTNAME_VALUE}",
  "timestamp": "${timestamp}",
  "status": "${status}",
  "metrics": {
    "cpu_usage": ${cpu},
    "ram_usage": ${ram},
    "swap_usage": ${swap},
    "disk_usage": ${disk},
    "inode_usage": ${inode},
    "zombie_processes": ${zombies},
    "established_connections": ${connections},
    "listening_ports": ${ports}
  }
}
EOF
    fi

    echo
    echo "JSON Report: $report"

    send_alert
    rm -f -- "$ALERTS_FILE"
}

case "$MODE" in
    once)
        run_healthcheck
        ;;
    daemon)
        echo "Starting health monitoring daemon (interval: ${INTERVAL}s)..."
        while true; do
            run_healthcheck
            sleep "$INTERVAL"
        done
        ;;
esac
