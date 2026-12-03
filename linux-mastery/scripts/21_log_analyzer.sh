#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 21_log_analyzer.sh
# TRACK    : Linux & Shell Scripting — Day 21/30 (Week 11 Consolidation)
# JOURNEY  : Day 277 / 1000
# PURPOSE  : End-to-End Nginx/Apache Log Analytics & Reporting Engine
# USAGE    : ./21_log_analyzer.sh [OPTIONS] [LOG_FILE] [REPORT_DIR]
# ==============================================================================

set -Eeuo pipefail

# ------------------------------------------------------------------------------
# 1. GLOBAL CONFIGURATION & CLEANUP TRAP
# ------------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE=""
REPORT_DIR=""
RAW_LOG_FILE=""

TEMP_DIR=$(mktemp -d)
cleanup() {
    rm -rf "$TEMP_DIR"
}
trap cleanup EXIT INT TERM

# Color constants (disabled automatically when stdout is not a TTY)
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    BOLD='\033[1m'
    RESET='\033[0m'
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    CYAN=''
    BOLD=''
    RESET=''
fi

# ------------------------------------------------------------------------------
# 2. HELP & CLI PARSING
# ------------------------------------------------------------------------------
show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS] [LOG_FILE] [REPORT_DIR]

End-to-End Streaming Log Analytics Engine combining gawk (FPAT), grep, sed,
sort, uniq, cut, and tr to inspect Nginx/Apache access logs (.log or .gz).

Arguments:
  LOG_FILE      Path to access log (default: ./access.log or project sample log)
  REPORT_DIR    Output directory for summary.txt and report.html (default: ./reports)

Options:
  -h, --help    Display this help message and exit

Outputs Generated:
  <REPORT_DIR>/summary.txt   Plaintext operational summary report
  <REPORT_DIR>/report.html   Styled, XSS-escaped HTML analytics report
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            show_help
            exit 0
            ;;
        -*)
            echo -e "${RED}[ERROR] Unknown option: $1${RESET}" >&2
            show_help
            exit 1
            ;;
        *)
            if [[ -z "$LOG_FILE" ]]; then
                LOG_FILE="$1"
            elif [[ -z "$REPORT_DIR" ]]; then
                REPORT_DIR="$1"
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
    if [[ -f "${SCRIPT_DIR}/access.log" ]]; then
        LOG_FILE="${SCRIPT_DIR}/access.log"
    elif [[ -f "access.log" ]]; then
        LOG_FILE="access.log"
    else
        LOG_FILE="${SCRIPT_DIR}/../../projects/21_log_analyzer/access.log"
    fi
fi

REPORT_DIR="${REPORT_DIR:-${SCRIPT_DIR}/reports}"

# ------------------------------------------------------------------------------
# 3. VALIDATION & STREAM PREPARATION
# ------------------------------------------------------------------------------
validate_input() {
    if [[ ! -f "$LOG_FILE" ]]; then
        echo -e "${RED}[ERROR] Log file does not exist: ${LOG_FILE}${RESET}" >&2
        exit 1
    fi

    if [[ ! -r "$LOG_FILE" ]]; then
        echo -e "${RED}[ERROR] Log file is not readable: ${LOG_FILE}${RESET}" >&2
        exit 1
    fi

    if [[ ! -s "$LOG_FILE" ]]; then
        echo -e "${RED}[ERROR] Log file is empty: ${LOG_FILE}${RESET}" >&2
        exit 1
    fi

    for cmd in gawk sort uniq head sed tr; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            echo -e "${RED}[ERROR] Required utility missing: ${cmd}${RESET}" >&2
            exit 1
        fi
    done

    mkdir -p "$REPORT_DIR"

    # Support gzipped rotated logs without loading into memory
    if [[ "$LOG_FILE" == *.gz ]]; then
        if ! command -v gzip >/dev/null 2>&1; then
            echo -e "${RED}[ERROR] gzip is required to read compressed logs.${RESET}" >&2
            exit 1
        fi
        RAW_LOG_FILE="${TEMP_DIR}/decompressed_access.log"
        gzip -cd -- "$LOG_FILE" > "$RAW_LOG_FILE"
    else
        RAW_LOG_FILE="$LOG_FILE"
    fi

    echo -e "${GREEN}[+] Input validation successful:${RESET} ${LOG_FILE}"
}

# Shared gawk helper snippet logic:
# Supports both Nginx performance format:
#   IP [timestamp] "METHOD URL PROTO" STATUS BYTES [LATENCY]
# and standard combined format with ident/user fields:
#   IP - user [timestamp] "METHOD URL PROTO" STATUS BYTES [LATENCY]

# ------------------------------------------------------------------------------
# 4. ANALYTICAL FUNCTIONS
# ------------------------------------------------------------------------------
analyze_status() {
    gawk '
    BEGIN {
        FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])"
    }
    {
        if ($2 ~ /^\[/) { code = $4 }
        else if ($4 ~ /^\[/) { code = $6 }
        else { invalid++; next }

        if (code !~ /^[0-9]{3}$/) { invalid++; next }

        if (code ~ /^2/)      success++
        else if (code ~ /^3/) redirect++
        else if (code ~ /^4/) client_error++
        else if (code ~ /^5/) server_error++
        total++
    }
    END {
        printf "Total Valid Requests : %d\n", total + 0
        printf "Malformed Records    : %d\n", invalid + 0
        if (total > 0) {
            printf "2xx (Success)        : %d (%.2f%%)\n", success + 0, (success + 0) / total * 100
            printf "3xx (Redirect)       : %d (%.2f%%)\n", redirect + 0, (redirect + 0) / total * 100
            printf "4xx (Client Error)   : %d (%.2f%%)\n", client_error + 0, (client_error + 0) / total * 100
            printf "5xx (Server Error)   : %d (%.2f%%)\n", server_error + 0, (server_error + 0) / total * 100
            printf "Combined Error Rate  : %.2f%%\n", ((client_error + 0) + (server_error + 0)) / total * 100
        }
    }
    ' "$RAW_LOG_FILE"
}

top_ips() {
    gawk '
    BEGIN { FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])" }
    ($2 ~ /^\[/ && NF >= 5) || ($4 ~ /^\[/ && NF >= 7) {
        print $1
    }
    ' "$RAW_LOG_FILE" |
        sort |
        uniq -c |
        sort -rn |
        head -10
}

top_urls() {
    gawk '
    BEGIN { FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])" }
    {
        if ($2 ~ /^\[/)      req = $3
        else if ($4 ~ /^\[/) req = $5
        else next

        sub(/^"/, "", req)
        sub(/"$/, "", req)
        split(req, parts, " ")
        if (parts[2] != "") print parts[2]
    }
    ' "$RAW_LOG_FILE" |
        sort |
        uniq -c |
        sort -rn |
        head -10
}

analyze_404() {
    local output
    output=$(
        gawk '
        BEGIN { FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])" }
        {
            if ($2 ~ /^\[/)      { req = $3; code = $4 }
            else if ($4 ~ /^\[/) { req = $5; code = $6 }
            else next

            if (code == 404) {
                sub(/^"/, "", req)
                sub(/"$/, "", req)
                split(req, parts, " ")
                if (parts[2] != "") print parts[2]
            }
        }
        ' "$RAW_LOG_FILE" |
            sort |
            uniq -c |
            sort -rn
    )

    if [[ -z "$output" ]]; then
        echo "No 404 Not Found endpoints detected."
    else
        printf "%s\n" "$output"
    fi
}

analyze_latency() {
    local sorted_lat="${TEMP_DIR}/latency_sorted.txt"

    gawk -v out_file="$sorted_lat" '
    BEGIN {
        FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])"
    }
    {
        if ($2 ~ /^\[/ && NF >= 6)      lat = $6
        else if ($4 ~ /^\[/ && NF >= 8) lat = $8
        else next

        if (lat ~ /^[0-9]+([.][0-9]+)?$/) {
            total += lat
            count++
            if (lat > maximum) maximum = lat
            print lat > out_file
        }
    }
    END {
        if (count > 0) {
            printf "Samples Analyzed : %d\n", count
            printf "Average Latency  : %.4f s\n", total / count
            printf "Maximum Latency  : %.4f s\n", maximum
        } else {
            print "No valid response-time data found."
        }
    }
    ' "$RAW_LOG_FILE"

    if [[ -s "$sorted_lat" ]]; then
        sort -n "$sorted_lat" -o "$sorted_lat"
        local count p50_idx p95_idx p99_idx p50_val p95_val p99_val
        count=$(wc -l < "$sorted_lat" | tr -d ' ')
        if (( count > 0 )); then
            p50_idx=$(( (50 * count + 99) / 100 ))
            p95_idx=$(( (95 * count + 99) / 100 ))
            p99_idx=$(( (99 * count + 99) / 100 ))

            p50_val=$(sed -n "${p50_idx}p" "$sorted_lat")
            p95_val=$(sed -n "${p95_idx}p" "$sorted_lat")
            p99_val=$(sed -n "${p99_idx}p" "$sorted_lat")

            printf "p50 (Median)     : %.4f s\n" "$p50_val"
            printf "p95 Latency      : %.4f s\n" "$p95_val"
            printf "p99 Latency      : %.4f s\n" "$p99_val"
        fi
    fi
}

analyze_traffic() {
    gawk '
    BEGIN { FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])" }
    {
        if ($2 ~ /^\[/)      ts = $2
        else if ($4 ~ /^\[/) ts = $4
        else next

        gsub(/^\[/, "", ts)
        split(ts, parts, /[:\/]/)
        hour = parts[4]
        if (hour ~ /^[0-9][0-9]$/) traffic[hour]++
    }
    END {
        for (h in traffic) {
            printf "%7d %s:00-%s:59\n", traffic[h], h, h
        }
    }
    ' "$RAW_LOG_FILE" |
        sort -rn
}

# ------------------------------------------------------------------------------
# 5. REPORTING (TERMINAL SUMMARY + XSS-ESCAPED HTML)
# ------------------------------------------------------------------------------
html_escape() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}

generate_summary() {
    local summary_file="${REPORT_DIR}/summary.txt"

    {
        echo "========================================================"
        echo "          INFRASTRUCTURE LOG ANALYSIS ENGINE            "
        echo "========================================================"
        echo "Log Source   : ${LOG_FILE}"
        echo "Generated At : $(date '+%Y-%m-%d %H:%M:%S')"
        echo "--------------------------------------------------------"
        echo
        echo "[1] HTTP STATUS DISTRIBUTION"
        echo "--------------------------------------------------------"
        analyze_status
        echo
        echo "[2] TOP 10 REQUESTING IP ADDRESSES"
        echo "--------------------------------------------------------"
        top_ips
        echo
        echo "[3] TOP 10 REQUESTED URLs"
        echo "--------------------------------------------------------"
        top_urls
        echo
        echo "[4] 404 NOT FOUND ENDPOINTS"
        echo "--------------------------------------------------------"
        analyze_404
        echo
        echo "[5] RESPONSE TIME & LATENCY PERCENTILES"
        echo "--------------------------------------------------------"
        analyze_latency
        echo
        echo "[6] PEAK TRAFFIC WINDOWS (BY HOUR)"
        echo "--------------------------------------------------------"
        analyze_traffic
        echo
        echo "========================================================"
    } > "$summary_file"

    cat "$summary_file"
    echo -e "${GREEN}[+] Plaintext summary saved:${RESET} ${summary_file}"
}

generate_html() {
    local html_file="${REPORT_DIR}/report.html"
    local generated_ts
    generated_ts=$(date '+%Y-%m-%d %H:%M:%S')

    {
        cat <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Infrastructure Log Analysis Report</title>
    <style>
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; margin: 2rem auto; max-width: 960px; background: #0f172a; color: #e2e8f0; line-height: 1.5; padding: 0 1rem; }
        h1 { color: #38bdf8; border-bottom: 2px solid #1e293b; padding-bottom: 0.5rem; }
        h2 { color: #7dd3fc; margin-top: 2rem; font-size: 1.15rem; }
        .meta { color: #94a3b8; font-size: 0.9rem; margin-bottom: 1.5rem; }
        pre { background: #1e293b; border: 1px solid #334155; border-radius: 8px; padding: 1rem; overflow-x: auto; color: #f8fafc; font-size: 0.9rem; }
        footer { margin-top: 3rem; font-size: 0.85rem; color: #64748b; text-align: center; }
    </style>
</head>
<body>
    <h1>Infrastructure Log Analysis Report</h1>
    <div class="meta">
        <strong>Log Source:</strong> $(printf '%s' "$LOG_FILE" | html_escape)<br>
        <strong>Generated At:</strong> $(printf '%s' "$generated_ts" | html_escape)<br>
        <strong>Engine:</strong> 21_log_analyzer.sh (gawk FPAT + UNIX Stream Pipeline)
    </div>

    <h2>1. HTTP Status Distribution</h2>
    <pre>$(analyze_status | html_escape)</pre>

    <h2>2. Top 10 Requesting IP Addresses</h2>
    <pre>$(top_ips | html_escape)</pre>

    <h2>3. Top 10 Requested URLs</h2>
    <pre>$(top_urls | html_escape)</pre>

    <h2>4. 404 Not Found Endpoints</h2>
    <pre>$(analyze_404 | html_escape)</pre>

    <h2>5. Response Time &amp; Latency Percentiles</h2>
    <pre>$(analyze_latency | html_escape)</pre>

    <h2>6. Peak Traffic Windows (Hourly)</h2>
    <pre>$(analyze_traffic | html_escape)</pre>

    <footer>Generated by 21_log_analyzer.sh &mdash; Day 277 / 1000 Cloud Infrastructure Journey</footer>
</body>
</html>
EOF
    } > "$html_file"

    echo -e "${GREEN}[+] HTML analytics report saved:${RESET} ${html_file}"
}

# ------------------------------------------------------------------------------
# 6. MAIN ENTRYPOINT
# ------------------------------------------------------------------------------
main() {
    echo -e "${CYAN}========================================================${RESET}"
    echo -e "${BOLD}${CYAN}          INFRASTRUCTURE LOG ANALYSIS ENGINE            ${RESET}"
    echo -e "${CYAN}========================================================${RESET}"

    validate_input
    echo
    generate_summary
    generate_html

    echo
    echo -e "${BOLD}${GREEN}[+] Log analysis completed successfully.${RESET}"
}

main
