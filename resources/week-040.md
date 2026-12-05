# Week 40 Resources: Mastering Shell Scripting: Advanced Sed & AWK, Stream Pipelines, Defensive Coding, Concurrency & Structured Logging

## 📅 Timeline: Days 274 - 280 (November 30, 2026 – December 6, 2026)

---

## Day 274 / 1000 — Day 18 / 30: Advanced `sed` Scripts & Multiline Editing
- **Date:** November 30, 2026 (Calendar: November 30, 2026 (Monday))

```text
                           The Advanced sed Architecture
                           
                    [ Raw Text Stream / Inode Input ]
                                    │
                                    ▼ (Reads next line, strips newline \n)
                     ┌─────────────────────────────┐
                     │        PATTERN SPACE        │ <── Primary working buffer
                     │ (Can hold 1 to N lines via N)│
                     └──────────────┬──────────────┘
                                    │
                     ┌──────────────┴──────────────┐
       h / H (Copy / Append)        │         g / G (Copy / Append)
                     ▼              │              ▲
       ┌───────────────────────────┐│              │
       │        HOLD SPACE         ││              │
       │ (Secondary memory buffer) ││              │
       └───────────────────────────┘│              │
                     ▲              │              │
                     └────────  x (Exchange) ──────┘
                                    │
                       Branching & Looping (b, t, :label)
                                    │
                     Is '-n' (quiet mode) active?
                         ├── NO  ──> Emit Pattern Space to stdout (reappends \n)
                         └── YES ──> Suppress output (print only on explicit 'p' or 'P')
                                    │
                         Clear Pattern Space Buffer (unless preserved by D)
                                    │
                         Advance to next cycle / line
```

```text
Syntax:  [address]command  or  [address]command\
text to insert
```

```bash
# Delete all lines matching 'inactive'
sed '/inactive/d' servers.txt

# Delete lines 2 through 4 (line range)
sed '2,4d' servers.txt

# Delete all empty lines
sed '/^$/d' application.log

# Delete the header (line 1)
sed '1d' inventory.csv
```

```bash
# Print only lines containing 'active'
sed -n '/active/p' servers.txt

# Print lines 10 through 20
sed -n '10,20p' system.log
```

```bash
sed '/server-01/i\
# Primary Production Ingress Node' servers.txt
```

```bash
sed '/server-01/a\
# End of Ingress Tier' servers.txt
```

```bash
sed '/server-02/c\
server-02 maintenance mode' servers.txt
```

```text
name=Kevin
name=Joshua
name=Cloud
```

```bash
sed -E 's/name=(.*)/\1: name/' names.txt
```

```text
Kevin: name
Joshua: name
Cloud: name
```

```bash
echo "2026-11-30" | sed -E 's/([0-9]{4})-([0-9]{2})-([0-9]{2})/\3\/\2\/\1/'
```

```bash
# Wrap all port numbers in brackets
sed -E 's/[0-9]{4,5}/[&]/g' endpoints.txt
# Turns: port 8080 -> port [8080]
```

```text
Line 1: FIRST
Line 2: SECOND
```

```bash
sed -n '1{h;d}; 2{G;p}' two_lines.txt
```

```text
Line Cycle 1 (Input = "FIRST"):
  1. Pattern Space = "FIRST"
  2. Command 'h' copies "FIRST" into Hold Space (Hold Space = "FIRST")
  3. Command 'd' purges Pattern Space and immediately ends Cycle 1 (No output).

Line Cycle 2 (Input = "SECOND"):
  1. Pattern Space = "SECOND"
  2. Hold Space still contains "FIRST" (preserved across cycles!)
  3. Command 'G' appends Hold Space to Pattern Space:
     Pattern Space = "SECOND\nFIRST"
  4. Command 'p' prints Pattern Space:
     SECOND
     FIRST
```

```bash
printf "HELLO\nWORLD\n" | sed -n 'N;p'
# Output:
# HELLO
# WORLD

# Join pairs of lines with a space:
printf "HELLO\nWORLD\n" | sed -n 'N;s/\n/ /;p'
# Output: HELLO WORLD
```

```bash
sed '
s/error/ERROR/
b end
s/server/DATABASE/
:end
' application.log
```

```bash
echo "error detected" | sed '
s/error/ERROR/
t success
b end
:success
s/detected/FOUND/
:end
'
# Output: ERROR FOUND
```

```bash
sed ':again; s/  / /g; t again' input.txt
```

```text
Input: "Cloud     Infrastructure"
Cycle 1: "Cloud   Infrastructure"   (Substitution succeeded -> t jumps to :again)
Cycle 2: "Cloud  Infrastructure"    (Substitution succeeded -> t jumps to :again)
Cycle 3: "Cloud Infrastructure"     (Substitution succeeded -> t jumps to :again)
Cycle 4: "Cloud Infrastructure"     (No double space found -> t falls through, loop ends)
```

```nginx
server {
    listen 80;
    server_name example.com;

    location / {
        proxy_pass http://localhost:3000;
    }
}
```

```bash
# 1. Update server_name directive
sed -i -E "s/server_name [^;]+;/server_name app.cloudmorph.io;/" nginx.conf

# 2. Update proxy_pass upstream target (using pipe delimiter to avoid LTS)
sed -i -E "s|proxy_pass http://[^;]+;|proxy_pass http://localhost:8080;|" nginx.conf

# 3. Inject reverse proxy forwarding headers after proxy_pass
sed -i '/proxy_pass/a\
        proxy_set_header Host $host;\
        proxy_set_header X-Real-IP $remote_addr;\
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;\
        proxy_set_header X-Forwarded-Proto $scheme;' nginx.conf

# 4. Inject SSL listener and certificates after server_name
sed -i '/server_name/a\
    listen 443 ssl;\
    ssl_certificate /etc/ssl/certs/app.crt;\
    ssl_certificate_key /etc/ssl/private/app.key;' nginx.conf
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 18_nginx_conf_updater.sh
# TRACK    : Linux & Shell Scripting — Day 18/30 (Week 11)
# JOURNEY  : Day 274 / 1000
# PURPOSE  : Advanced sed Automated Nginx Reverse Proxy Configuration Updater
# USAGE    : ./18_nginx_conf_updater.sh [OPTIONS] <nginx.conf>
# ==============================================================================

# Defensive strict mode
set -Eeuo pipefail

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
# 2. DEFAULT PARAMETERS
# ------------------------------------------------------------------------------
CONFIG_FILE=""
NEW_SERVER_NAME=""
NEW_UPSTREAM=""
INJECT_HEADERS=false
ENABLE_SSL=false
SSL_CERT="/etc/ssl/certs/example.crt"
SSL_KEY="/etc/ssl/private/example.key"

# ------------------------------------------------------------------------------
# 3. USAGE & HELP DOCUMENTATION
# ------------------------------------------------------------------------------
show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS] <nginx.conf>

Automated Nginx Reverse Proxy Configuration Updater using Advanced sed.

Arguments:
  nginx.conf                Path to Nginx server configuration file

Options:
  -s, --server-name DOMAIN  Update server_name directive (e.g. app.example.com)
  -u, --upstream URL        Update proxy_pass destination (e.g. http://localhost:8080)
  --inject-headers          Inject standard reverse proxy forwarding headers (idempotent)
  --enable-ssl              Inject SSL listen directive and TLS certificate paths (idempotent)
  --ssl-cert PATH           Custom TLS certificate path (default: /etc/ssl/certs/example.crt)
  --ssl-key PATH            Custom TLS private key path (default: /etc/ssl/private/example.key)
  -h, --help                Display this documentation and exit

Features:
  - Validates configuration file existence and read/write permissions
  - Creates automatic pre-flight backup (<file>.bak)
  - Modifies directives using GNU/BSD compatible sed in-place replacement
  - Guarantees idempotency (prevents duplicate headers or SSL directive insertion)
  - Runs 'nginx -t' syntax validation if nginx binary is detected in PATH

Exit Codes:
  0 : Configuration updated and validated successfully
  1 : Invalid arguments, missing file, or processing failure
EOF
}

# ------------------------------------------------------------------------------
# 4. CLI ARGUMENT PARSING
# ------------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
    show_help
    exit 1
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            show_help
            exit 0
            ;;
        -s|--server-name)
            NEW_SERVER_NAME="$2"
            shift 2
            ;;
        -u|--upstream)
            NEW_UPSTREAM="$2"
            shift 2
            ;;
        --inject-headers)
            INJECT_HEADERS=true
            shift
            ;;
        --enable-ssl)
            ENABLE_SSL=true
            shift
            ;;
        --ssl-cert)
            SSL_CERT="$2"
            shift 2
            ;;
        --ssl-key)
            SSL_KEY="$2"
            shift 2
            ;;
        -*)
            echo -e "${RED}[ERROR] Unknown option: $1${RESET}" >&2
            show_help
            exit 1
            ;;
        *)
            if [[ -z "$CONFIG_FILE" ]]; then
                CONFIG_FILE="$1"
            else
                echo -e "${RED}[ERROR] Unexpected extra argument: $1${RESET}" >&2
                show_help
                exit 1
            fi
            shift
            ;;
    esac
done

if [[ -z "$CONFIG_FILE" ]]; then
    echo -e "${RED}[ERROR] Target configuration file is required.${RESET}" >&2
    show_help
    exit 1
fi

if [[ ! -e "$CONFIG_FILE" ]]; then
    echo -e "${RED}[ERROR] File does not exist: ${CONFIG_FILE}${RESET}" >&2
    exit 1
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo -e "${RED}[ERROR] Path is not a regular file: ${CONFIG_FILE}${RESET}" >&2
    exit 1
fi

if [[ ! -r "$CONFIG_FILE" || ! -w "$CONFIG_FILE" ]]; then
    echo -e "${RED}[ERROR] Missing read/write permissions on: ${CONFIG_FILE}${RESET}" >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# 5. PRE-FLIGHT BACKUP
# ------------------------------------------------------------------------------
BACKUP_FILE="${CONFIG_FILE}.bak"
if ! cp -- "$CONFIG_FILE" "$BACKUP_FILE"; then
    echo -e "${RED}[ERROR] Failed to generate backup at: ${BACKUP_FILE}${RESET}" >&2
    exit 1
fi

echo -e "${CYAN}====================================================${RESET}"
echo -e "${BOLD}${CYAN}      NGINX CONFIGURATION UPDATER (SED AUTOMATION)  ${RESET}"
echo -e "${CYAN}====================================================${RESET}"
echo -e "${BLUE}[INFO]${RESET} Target file    : ${BOLD}${CONFIG_FILE}${RESET}"
echo -e "${BLUE}[INFO]${RESET} Backup created : ${GREEN}${BACKUP_FILE}${RESET}"

ORIGINAL_LINES=$(wc -l < "$CONFIG_FILE" | tr -d ' ')

# Detect GNU vs BSD sed for in-place editing
SED_INPLACE=(-i)
if ! sed --version >/dev/null 2>&1; then
    SED_INPLACE=(-i '')
fi

# ------------------------------------------------------------------------------
# 6. STREAM MODIFICATIONS (SED)
# ------------------------------------------------------------------------------

# A. Update server_name if specified
if [[ -n "$NEW_SERVER_NAME" ]]; then
    echo -e "${BLUE}[INFO]${RESET} Updating server_name -> ${BOLD}${NEW_SERVER_NAME}${RESET}"
    sed "${SED_INPLACE[@]}" -E "s/server_name [^;]+;/server_name ${NEW_SERVER_NAME};/" "$CONFIG_FILE"
fi

# B. Update proxy_pass upstream if specified
if [[ -n "$NEW_UPSTREAM" ]]; then
    echo -e "${BLUE}[INFO]${RESET} Updating proxy_pass  -> ${BOLD}${NEW_UPSTREAM}${RESET}"
    sed "${SED_INPLACE[@]}" -E "s|proxy_pass [^;]+;|proxy_pass ${NEW_UPSTREAM};|" "$CONFIG_FILE"
fi

# C. Inject Reverse Proxy Forwarding Headers (Idempotent)
if [[ "$INJECT_HEADERS" == true ]]; then
    if grep -q "proxy_set_header Host" "$CONFIG_FILE"; then
        echo -e "${YELLOW}[WARN] Proxy headers already present. Skipping insertion.${RESET}"
    else
        echo -e "${BLUE}[INFO]${RESET} Injecting standard reverse proxy forwarding headers..."
        sed "${SED_INPLACE[@]}" '/proxy_pass/a\
        proxy_set_header Host $host;\
        proxy_set_header X-Real-IP $remote_addr;\
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;\
        proxy_set_header X-Forwarded-Proto $scheme;' "$CONFIG_FILE"
    fi
fi

# D. Inject SSL / TLS Directives (Idempotent)
if [[ "$ENABLE_SSL" == true ]]; then
    if grep -q "listen 443 ssl" "$CONFIG_FILE"; then
        echo -e "${YELLOW}[WARN] SSL configuration already present. Skipping insertion.${RESET}"
    else
        echo -e "${BLUE}[INFO]${RESET} Injecting SSL/TLS configuration directives..."
        sed "${SED_INPLACE[@]}" "/server_name/a\\
    listen 443 ssl;\\
    ssl_certificate ${SSL_CERT};\\
    ssl_certificate_key ${SSL_KEY};" "$CONFIG_FILE"
    fi
fi

FINAL_LINES=$(wc -l < "$CONFIG_FILE" | tr -d ' ')

# ------------------------------------------------------------------------------
# 7. CONFIGURATION VALIDATION (IF NGINX AVAILABLE)
# ------------------------------------------------------------------------------
VALIDATION_STATUS="SKIPPED (nginx binary not found in PATH)"
if command -v nginx >/dev/null 2>&1; then
    echo
    echo -e "${BLUE}[INFO]${RESET} Validating syntax with 'nginx -t'..."
    if nginx -t -c "$(realpath "$CONFIG_FILE")" >/dev/null 2>&1; then
        VALIDATION_STATUS="PASSED (nginx -t verified)"
        echo -e "${GREEN}[SUCCESS] Nginx configuration test passed.${RESET}"
    else
        VALIDATION_STATUS="FAILED (syntax error detected)"
        echo -e "${RED}[ERROR] Nginx configuration test failed. Restoring from backup.${RESET}" >&2
        cp -- "$BACKUP_FILE" "$CONFIG_FILE"
        exit 1
    fi
fi

# ------------------------------------------------------------------------------
# 8. AUDIT REPORT & SUMMARY
# ------------------------------------------------------------------------------
echo
echo -e "${BOLD}${CYAN}========== MODIFICATION AUDIT REPORT ==========${RESET}"
printf "%-20s : %s\n" "Config File" "$CONFIG_FILE"
printf "%-20s : %s\n" "Backup File" "$BACKUP_FILE"
printf "%-20s : %d\n" "Original Lines" "$ORIGINAL_LINES"
printf "%-20s : %d\n" "Final Lines" "$FINAL_LINES"
printf "%-20s : %s\n" "Validation" "$VALIDATION_STATUS"
printf "%-20s : %b\n" "Status" "${GREEN}${BOLD}SUCCESS${RESET}"
echo -e "${BOLD}${CYAN}================================================${RESET}"

echo
echo -e "${BOLD}${BLUE}Updated Configuration Preview:${RESET}"
echo -e "${CYAN}------------------------------------------------${RESET}"
cat "$CONFIG_FILE"
echo -e "${CYAN}------------------------------------------------${RESET}"
```

```text
====================================================
      NGINX CONFIGURATION UPDATER (SED AUTOMATION)  
====================================================
[INFO] Target file    : sample_nginx.conf
[INFO] Backup created : sample_nginx.conf.bak
[INFO] Updating server_name -> app.cloudmorph.io
[INFO] Updating proxy_pass  -> http://localhost:8080
[INFO] Injecting standard reverse proxy forwarding headers...
[INFO] Injecting SSL/TLS configuration directives...

========== MODIFICATION AUDIT REPORT ==========
Config File          : sample_nginx.conf
Backup File          : sample_nginx.conf.bak
Original Lines       : 8
Final Lines          : 15
Validation           : SKIPPED (nginx binary not found in PATH)
Status               : SUCCESS
================================================

Updated Configuration Preview:
------------------------------------------------
server {
    listen 80;
    server_name app.cloudmorph.io;
    listen 443 ssl;
    ssl_certificate /etc/ssl/certs/example.crt;
    ssl_certificate_key /etc/ssl/private/example.key;

    location / {
        proxy_pass http://localhost:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
------------------------------------------------
```

```bash
sed '/DEBUG/d' application.log
```

```bash
sed -n '/ERROR/p' application.log
```

```bash
sed 's/localhost/127.0.0.1/' nginx.conf
```

```bash
sed -E 's/user=(.*)/\1:USER/' users.txt
```

```bash
sed -n '1h; 2{G;p}' input.txt
```

```bash
sed ':again; s/  / /g; t again' input.txt
```

```bash
# ------------------------------------------------------------------------------
# ADVANCED SED CHEAT SHEET
# ------------------------------------------------------------------------------

# Memory Register Transfers
sed 'h' file.txt            # Overwrite Hold Space with Pattern Space
sed 'H' file.txt            # Append Pattern Space to Hold Space (with \n)
sed 'g' file.txt            # Overwrite Pattern Space with Hold Space
sed 'G' file.txt            # Append Hold Space to Pattern Space (with \n)
sed 'x' file.txt            # Swap Pattern Space and Hold Space

# Multiline Cycle Primitives
sed 'N' file.txt            # Append next line to pattern space
sed 'P' file.txt            # Print up to first newline in pattern space
sed 'D' file.txt            # Delete up to first newline and restart cycle without read
sed 'n' file.txt            # Print pattern space (if auto-print) and read next line

# Line Insertions, Append & Change
sed '/pattern/i\text' file  # Insert text before matching line
sed '/pattern/a\text' file  # Append text after matching line
sed '/pattern/c\text' file  # Replace entire matching line

# Branching & Looping
sed ':label; ...; b label'  # Unconditional branch to :label
sed ':label; ...; t label'  # Branch to :label if s/// succeeded

# Backreferences & Sub-expressions
sed -E 's/([A-Z]+)-([0-9]+)/\2:\1/' file.txt  # Invert order of groups
sed -E 's/[0-9]+/(&)/' file.txt               # Wrap entire match using '&'
```

---

## Day 275 / 1000 — Day 19 / 30: AWK Advanced Programming & Associative Arrays
- **Date:** December 01, 2026 (Calendar: December 1, 2026 (Tuesday))

```text
                       Advanced AWK Hash Aggregation Model
                       
                 [ Access Log Stream: IP METHOD PATH STATUS BYTES ]
                                         │
                                         ▼
               ┌──────────────────────────────────────────────────┐
               │             Pattern / Action Loop                │
               │  1. Validate record schema (NF >= 5, numeric)    │
               │  2. Accumulate into Hash Maps in Memory:         │
               │     • requests[ip]++                             │
               │     • traffic[ip] += bytes                       │
               │     • errors[ip]++   (when status >= 400)        │
               └─────────────────────────┬────────────────────────┘
                                         │ (EOF reached)
                                         ▼
               ┌──────────────────────────────────────────────────┐
               │                    END Block                     │
               │  • Iterate keys via for (ip in requests)         │
               │  • Sort keys descending by traffic[ip]           │
               │  • Convert bytes -> MiB (bytes / 1048576)        │
               │  • Print formatted operational summary           │
               └──────────────────────────────────────────────────┘
```

```bash
# Calculate total, average, and peak response size across an access log
awk '
{
    total += $5
    if ($5 > maximum)
        maximum = $5
}
END {
    printf "Total   : %d bytes (%.2f MiB)\n", total, total / (1024 * 1024)
    printf "Average : %.2f bytes\n", (NR > 0 ? total / NR : 0)
    printf "Maximum : %d bytes\n", maximum
}
' access.log
```

```bash
# Identify HTTP 404 targets
awk '$4 == 404 { print $1, $3 }' access.log

# Flag heavy error payloads (>= 400 status and > 1000 bytes)
awk '$4 >= 400 && $5 > 1000 { print "Large error response:", $1, $4, $5 }' access.log

# Isolate 5xx server failures
awk '$4 >= 500 && $4 < 600 { print }' access.log

# Filter traffic for a specific client IP
awk '$1 == "192.168.1.10" { print }' access.log
```

```awk
{
    if ($4 >= 500) {
        print $1, "SERVER ERROR"
    } else if ($4 >= 400) {
        print $1, "CLIENT ERROR"
    } else {
        print $1, "SUCCESS"
    }
}
```

```awk
   BEGIN {
       for (i = 1; i <= 5; i++) {
           print "Infrastructure check:", i
       }
   }
   ```

```awk
   BEGIN {
       count = 1
       while (count <= 5) {
           print "Processing:", count
           count++
       }
   }
   ```

```awk
   BEGIN {
       servers["web01"] = "healthy"
       servers["web02"] = "unhealthy"
       for (server in servers) {
           print server, servers[server]
       }
   }
   ```

```bash
# Example: Grouped bandwidth summation by client IP
awk '
{
    traffic[$1] += $5
}
END {
    for (ip in traffic) {
        printf "%-18s %10d bytes\n", ip, traffic[ip]
    }
}
' access.log
```

```bash
awk '
BEGIN {
    msg = "Server returned HTTP 503 error"
    if (match(msg, /[0-9][0-9][0-9]/)) {
        printf "Offset: %d | Length: %d | Status: %s\n",
               RSTART, RLENGTH, substr(msg, RSTART, RLENGTH)
    }
}'
# Output: Offset: 22 | Length: 3 | Status: 503
```

```bash
THRESHOLD=3000000
ENVIRONMENT="production"

awk -v limit="$THRESHOLD" -v env="$ENVIRONMENT" '
BEGIN {
    printf "[%s] Alert threshold: %d bytes\n", env, limit
}
$5 > limit {
    print "Large response:", $1, $5
}' access.log
```

```bash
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
```

```text
============================================================
          IP TRAFFIC & STATUS LOG AGGREGATOR                
============================================================
[INFO] Log Source : linux-mastery/scripts/sample_access.log
[INFO] Timestamp  : 2026-12-01 11:16:58

CLIENT IP            REQUESTS  TRAFFIC (MiB)     ERRORS FLAG
------------------------------------------------------------
192.168.1.11                2           6.00          0 HIGH_TRAFFIC
192.168.1.13                1           3.00          0 HIGH_TRAFFIC
192.168.1.10                3           2.50          0 NORMAL
192.168.1.12                2           0.75          2 NORMAL
------------------------------------------------------------
Unique Client IPs  : 4
Valid Requests     : 8
Invalid Records    : 2
Total Traffic      : 12845056 bytes (12.25 MiB)
Avg Response Size  : 1568.00 KiB

HTTP Status Breakdown:
  2xx (Success)    : 6
  3xx (Redirect)   : 0
  4xx (Client Err) : 1
  5xx (Server Err) : 1
============================================================
```

```bash
# ------------------------------------------------------------------------------
# ADVANCED AWK & HASH AGGREGATION CHEAT SHEET
# ------------------------------------------------------------------------------

# Associative Array Patterns
awk '{ count[$1]++ } END { for (k in count) print k, count[k] }' log
awk '{ sum[$1] += $5 } END { for (k in sum) printf "%-15s %d\n", k, sum[k] }' log
awk '!seen[$1]++' file.txt                           # Streaming deduplication
awk '{ if ($1 in map) print map[$1] }' file.txt       # Safe membership check

# String & Regex Functions
awk '{ n = split($0, arr, ","); print n, arr[1] }'    # Split CSV string
awk '{ print substr($1, 1, 7) }'                      # Extract 7-char prefix
awk '{ gsub(/http:/, "https:", $0); print }'          # Global replace in $0
awk 'match($0, /[0-9]{3}/) { print substr($0, RSTART, RLENGTH) }'

# Variable Injection
awk -v limit="$MAX_BYTES" '$5 > limit { print $1, $5 }' access.log
```

---

## Day 276 / 1000 — Day 20 / 30: The Stream Pipeline Triad (`sort`, `uniq`, `xargs`, `cut`, `tr`)
- **Date:** December 02, 2026 (Calendar: December 2, 2026 (Wednesday))

```text
                       UNIX Pipeline Streaming Flow
                       
  [ Producer: find -print0 ] ──(FD 1)──> [ Kernel Pipe Buffer ] ──(FD 0)──> [ sort -z ]
                                                                                 │
  [ Consumer: while read ]   <──(FD 0)── [ Kernel Pipe Buffer ] <──(FD 1)── [ head -z ]
```

```bash
# 1. Sort CSV numerically descending on column 2
sort -t',' -k2,2nr students.csv

# 2. Identify the 20 largest directory/file entries under /var/log
du -ah /var/log | sort -hr | head -20
```

```bash
grep "ERROR" application.log | sort | uniq -c | sort -nr | head -10
```

```bash
# UNSAFE: Breaks if filenames contain spaces or single quotes
find . -type f | xargs rm -f

# SAFE & PARALLEL: Null-terminated handoff across 4 worker processes
find /var/log/archive -type f -name "*.log" -print0 | xargs -0 -P 4 -I {} gzip "{}"
```

```bash
# Extract column 1 (usernames) and column 7 (login shell) from /etc/passwd
cut -d':' -f1,7 /etc/passwd

# Extract columns 1 and 3 from a CSV file
cut -d',' -f1,3 users.csv

# Extract characters 1 through 5
echo "INFRASTRUCTURE" | cut -c1-5    # Output: INFRA
```

```bash
# 1. Rank Top Client IPs from Access Logs
cut -d' ' -f1 access.log | sort | uniq -c | sort -nr

# 2. Extract, Normalize to Lowercase, and Deduplicate Email Column
cut -d',' -f3 users.csv | tr 'A-Z' 'a-z' | sort -u

# 3. Discover Top 20 Largest Files Under /var/log
find /var/log -type f -exec du -h {} + | sort -hr | head -20
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 20_disk_space_hog_hunter.sh
# TRACK    : Linux & Shell Scripting — Day 20/30 (Week 11 Consolidation)
# JOURNEY  : Day 276 / 1000
# PURPOSE  : Automated Disk Space Analysis & Top Files/Directories Hunter
# USAGE    : ./20_disk_space_hog_hunter.sh [OPTIONS] [TARGET_DIR]
# ==============================================================================

set -o pipefail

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
# 2. DEFAULT CONFIGURATION & HELP
# ------------------------------------------------------------------------------
TARGET=""
LIMIT=20

show_help() {
    cat << EOF
Usage: ${0##*/} [OPTIONS] [TARGET_DIR]

Automated Disk Space Hog Hunter using GNU Stream Pipeline Utilities.

Arguments:
  TARGET_DIR              Directory to inspect (default: current directory '.')

Options:
  -n, --limit NUM         Number of top entries to display (default: 20)
  -h, --help              Display this help message and exit

Features:
  - Identifies top N largest immediate subdirectories (du -x -h --max-depth=1)
  - Identifies top N largest files recursively (null-safe find/sort/head)
  - Handles filenames containing spaces, tabs, and special characters safely
  - Aggregates total disk footprint consumed by the top N largest files
  - Gracefully suppresses permission-denied noise without modifying files

Exit Codes:
  0 : Analysis completed successfully
  1 : Invalid arguments, missing directory, or missing GNU utilities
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
        -n|--limit)
            if [[ $# -lt 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
                echo -e "${RED}[ERROR] --limit requires a positive integer.${RESET}" >&2
                exit 1
            fi
            LIMIT="$2"
            shift 2
            ;;
        -*)
            echo -e "${RED}[ERROR] Unknown option: $1${RESET}" >&2
            show_help
            exit 1
            ;;
        *)
            if [[ -z "$TARGET" ]]; then
                TARGET="$1"
            else
                echo -e "${RED}[ERROR] Unexpected extra argument: $1${RESET}" >&2
                show_help
                exit 1
            fi
            shift
            ;;
    esac
done

TARGET="${TARGET:-.}"

# ------------------------------------------------------------------------------
# 4. PREREQUISITE & DIRECTORY VALIDATION
# ------------------------------------------------------------------------------
if [[ ! -d "$TARGET" ]]; then
    echo -e "${RED}[ERROR] Directory does not exist: ${TARGET}${RESET}" >&2
    exit 1
fi

for cmd in du find sort head numfmt; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo -e "${RED}[ERROR] Required GNU/Linux utility missing: ${cmd}${RESET}" >&2
        exit 1
    fi
done

TARGET="$(cd -- "$TARGET" && pwd -P)" || {
    echo -e "${RED}[ERROR] Unable to resolve physical path for: ${TARGET}${RESET}" >&2
    exit 1
}

echo -e "${CYAN}==================================================${RESET}"
echo -e "${BOLD}${CYAN}           DISK SPACE HOG HUNTER v1.0             ${RESET}"
echo -e "${CYAN}==================================================${RESET}"
echo -e "${BLUE}[INFO]${RESET} Target : ${BOLD}${TARGET}${RESET}"
echo -e "${BLUE}[INFO]${RESET} Limit  : Top ${LIMIT} entries"
echo -e "${BLUE}[INFO]${RESET} Date   : $(date '+%Y-%m-%d %H:%M:%S')"
echo

# ------------------------------------------------------------------------------
# 5. DIRECTORY SPACE ANALYSIS
# ------------------------------------------------------------------------------
echo -e "${BOLD}${BLUE}[1] TOP ${LIMIT} LARGEST DIRECTORIES${RESET}"
echo -e "${CYAN}--------------------------------------------------${RESET}"

du -x -h --max-depth=1 "$TARGET" 2>/dev/null |
    sort -hr |
    head -n "$LIMIT" || true

echo

# ------------------------------------------------------------------------------
# 6. RECURSIVE FILE ANALYSIS (NULL-TERMINATED STREAM SAFE FOR SPACES)
# ------------------------------------------------------------------------------
echo -e "${BOLD}${BLUE}[2] TOP ${LIMIT} LARGEST FILES${RESET}"
echo -e "${CYAN}--------------------------------------------------${RESET}"

TOTAL_TOP_BYTES=0
FILE_COUNT=0

while IFS=$'\t' read -r -d '' bytes filepath; do
    readable_size=$(numfmt --to=iec-i --suffix=B "$bytes")
    printf "%-12s %s\n" "$readable_size" "$filepath"
    TOTAL_TOP_BYTES=$(( TOTAL_TOP_BYTES + bytes ))
    FILE_COUNT=$(( FILE_COUNT + 1 ))
done < <(
    find "$TARGET" -xdev -type f -printf '%s\t%p\0' 2>/dev/null |
        sort -z -t $'\t' -k1,1nr |
        head -z -n "$LIMIT"
)

if (( FILE_COUNT == 0 )); then
    echo -e "${YELLOW}[INFO] No regular files discovered inside target directory.${RESET}"
else
    TOTAL_TOP_HUMAN=$(numfmt --to=iec-i --suffix=B "$TOTAL_TOP_BYTES")
    echo -e "${CYAN}--------------------------------------------------${RESET}"
    printf "${BOLD}%-12s${RESET} Total across top %d file(s) (%d bytes)\n" \
           "$TOTAL_TOP_HUMAN" "$FILE_COUNT" "$TOTAL_TOP_BYTES"
fi

# ------------------------------------------------------------------------------
# 7. SUMMARY & SAFE OPERATIONS ADVISORY
# ------------------------------------------------------------------------------
echo
echo -e "${CYAN}==================================================${RESET}"
echo -e "${BOLD}${GREEN}               ANALYSIS COMPLETED                 ${RESET}"
echo -e "${CYAN}==================================================${RESET}"
echo
echo -e "${YELLOW}[RECOMMENDATION]${RESET}"
echo "Review large directories and files manually."
echo "Inspect application logs, stale archives, temp caches, and build artifacts."
echo "Safety Notice: Read-only audit complete. No files were modified or deleted."

exit 0
```

```text
==================================================
           DISK SPACE HOG HUNTER v1.0             
==================================================
[INFO] Target : /c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery
[INFO] Limit  : Top 5 entries
[INFO] Date   : 2026-12-02 20:51:39

[1] TOP 5 LARGEST DIRECTORIES
--------------------------------------------------
205K	/c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts
205K	/c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery

[2] TOP 5 LARGEST FILES
--------------------------------------------------
13KiB        /c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/14_service_ctl.sh
9.3KiB       /c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/18_nginx_conf_updater.sh
8.6KiB       /c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/10_service_poller.sh
8.1KiB       /c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/15_security_audit_grep.sh
8.0KiB       /c/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/09_os_detector.sh
--------------------------------------------------
47KiB        Total across top 5 file(s) (47685 bytes)

==================================================
               ANALYSIS COMPLETED                 
==================================================
```

```bash
printf "500\n20\n1000\n5\n200\n" | sort -nr | head -n 3
# Output: 1000, 500, 200
```

```bash
grep "ERROR" server.log | sort | uniq -c | sort -nr | head -n 5
```

```bash
find /tmp/test_files -type f -print0 | xargs -0 wc -l
```

```bash
cut -d':' -f1 /etc/passwd | tr 'a-z' 'A-Z' | sort
```

---

## Day 277 / 1000 — Day 21 / 30: Week 11 Consolidation & Log Analysis Engine
- **Date:** December 03, 2026 (Calendar: December 3, 2026 (Thursday))

```text
                Raw Nginx / Apache Access Logs (.log or .gz)
                                     │
                                     ▼ (Streamed directly; .gz -> mktemp FIFO/file)
                    ┌─────────────────────────────────┐
                    │   gawk FPAT Token Extraction    │
                    │  • IP, [Timestamp], "Request",  │
                    │    Status, Bytes, Latency       │
                    └────────────────┬────────────────┘
                                     │
           ┌─────────────────────────┼─────────────────────────┐
           ▼                         ▼                         ▼
   [ Status & Errors ]     [ Frequency Rankings ]     [ Latency & Traffic ]
   • 2xx / 3xx / 4xx       • sort | uniq -c           • sort -n -> p50/p95/p99
   • 5xx & malformed         | sort -rn | head -10    • Hourly bucket counts
           │                         │                         │
           └─────────────────────────┼─────────────────────────┘
                                     │
                       ┌─────────────┴─────────────┐
                       ▼                           ▼
              Terminal & summary.txt      XSS-Escaped report.html
```

```text
203.0.113.25 - - [03/Dec/2026:10:15:20 +0530] "GET /api/users HTTP/1.1" 200 1024 0.125
```

```awk
BEGIN {
    FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])"
}
```

```bash
awk '{print $1}' access.log | sort | uniq -c | sort -rn | head -10
```

```bash
  mmdblookup --file GeoLite2-City.mmdb --ip 203.0.113.25 country iso_code
  ```

```bash
# 404 scanner / broken link detection
gawk 'BEGIN{FPAT="([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])"} $4 == 404 { ... }' access.log \
  | sort | uniq -c | sort -rn
```

```nginx
log_format performance
    '$remote_addr - $remote_user [$time_local] '
    '"$request" $status $body_bytes_sent '
    '$request_time';
```

```text
========================================================
          INFRASTRUCTURE LOG ANALYSIS ENGINE            
========================================================
[+] Input validation successful: projects/21_log_analyzer/access.log

========================================================
          INFRASTRUCTURE LOG ANALYSIS ENGINE            
========================================================
Log Source   : projects/21_log_analyzer/access.log
Generated At : 2026-12-03 23:59:17
--------------------------------------------------------

[1] HTTP STATUS DISTRIBUTION
--------------------------------------------------------
Total Valid Requests : 20
Malformed Records    : 1
2xx (Success)        : 12 (60.00%)
3xx (Redirect)       : 1 (5.00%)
4xx (Client Error)   : 5 (25.00%)
5xx (Server Error)   : 2 (10.00%)
Combined Error Rate  : 35.00%

[2] TOP 10 REQUESTING IP ADDRESSES
--------------------------------------------------------
      6 203.0.113.25
      3 203.0.113.26
      2 203.0.113.30
      2 203.0.113.29
      2 203.0.113.28
      2 203.0.113.27
      1 203.0.113.33
      1 203.0.113.32
      1 203.0.113.31

[3] TOP 10 REQUESTED URLs
--------------------------------------------------------
      4 /api/users
      4 /api/products
      3 /api/orders
      2 /missing-page
      2 /api/login
      1 /wp-login.php
      1 /legacy-v1
      1 /api/health
      1 /api/checkout
      1 /admin/config

[4] 404 NOT FOUND ENDPOINTS
--------------------------------------------------------
      2 /missing-page
      1 /wp-login.php
      1 /admin/config

[5] RESPONSE TIME & LATENCY PERCENTILES
--------------------------------------------------------
Samples Analyzed : 20
Average Latency  : 0.3035 s
Maximum Latency  : 2.1500 s
p50 (Median)     : 0.1250 s
p95 Latency      : 1.2500 s
p99 Latency      : 2.1500 s

[6] PEAK TRAFFIC WINDOWS (BY HOUR)
--------------------------------------------------------
      6 14:00-14:59
      5 11:00-11:59
      5 10:00-10:59
      4 15:00-15:59

========================================================
[+] Plaintext summary saved: projects/21_log_analyzer/reports/summary.txt
[+] HTML analytics report saved: projects/21_log_analyzer/reports/report.html
```

---

## Day 278 / 1000 — Day 22 / 30: The Unofficial Strict Mode & Defensive Coding
- **Date:** December 04, 2026 (Calendar: December 4, 2026 (Friday))

```text
                       Unofficial Bash Strict Mode
                       
        ┌──────────────────┬──────────────────┬──────────────────┐
        │     set -e       │     set -u       │  set -o pipefail │
        │   (errexit)      │    (nounset)     │    (pipefail)    │
        ├──────────────────┼──────────────────┼──────────────────┤
        │ Abort immediately│ Abort if an      │ Propagate first  │
        │ on unhandled     │ unset variable   │ non-zero status  │
        │ non-zero status  │ is expanded      │ in any pipeline  │
        └──────────────────┴──────────────────┴──────────────────┘
```

```bash
SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
ENVIRONMENT="${ENVIRONMENT:-development}"
LOG_LEVEL="${LOG_LEVEL:-INFO}"
DEBUG="${DEBUG:-false}"
```

```bash
# BAD: Suppresses BOTH "no matches" (1) AND "permission denied / missing file" (2)
grep -q "ERROR" /var/log/app.log || true
```

```bash
if grep -q "ERROR" "$target_file"; then
    log_warn "Errors detected in file"
else
    local status=$?
    if [[ "$status" -eq 1 ]]; then
        log_info "No errors detected"
    else
        die "Unable to analyze file" "$status"
    fi
fi
```

```bash
export PS4='+(${BASH_SOURCE}:${LINENO}): ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'

DEBUG="${DEBUG:-false}"
if [[ "$DEBUG" == "true" ]]; then
    set -x
fi
```

```text
+(linux-mastery/scripts/22_strict_template.sh:107): main(): line_count=3
+(linux-mastery/scripts/22_strict_template.sh:111): main(): grep -q ERROR /tmp/test.log
```

```text
Bash Strict Mode (set -euo pipefail) + Custom PS4 Tracing
                         │
                         ▼
Safe Parameter Defaults (SCRIPT_NAME, ENVIRONMENT, LOG_LEVEL, DEBUG)
                         │
                         ▼
Structured Logging (log_info -> stdout | log_warn, log_error, die -> stderr)
                         │
                         ▼
Input Validation (Argument count -> exit 2 | require_file -> exit 1)
                         │
                         ▼
main() Inspection & Explicit grep Exit Code Differentiation (0 / 1 / 2+)
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 22_strict_template.sh
# TRACK    : Linux & Shell Scripting — Day 22/30 (Defensive Coding)
# JOURNEY  : Day 278 / 1000
# PURPOSE  : Hardened Production-Oriented Strict Mode Bash Template
# USAGE    : ./22_strict_template.sh [OPTIONS] <file>
# ==============================================================================

# 1. STRICT MODE
set -euo pipefail

# 2. DEBUG CONFIGURATION
export PS4='+(${BASH_SOURCE}:${LINENO}): ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'

DEBUG="${DEBUG:-false}"

if [[ "$DEBUG" == "true" ]]; then
    set -x
fi

# 3. SAFE DEFAULT VARIABLES
SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
ENVIRONMENT="${ENVIRONMENT:-development}"
LOG_LEVEL="${LOG_LEVEL:-INFO}"

# 4. LOGGING FUNCTIONS
log_info() {
    echo "[INFO] $*"
}

log_warn() {
    echo "[WARN] $*" >&2
}

log_error() {
    echo "[ERROR] $*" >&2
}

# 5. ERROR HANDLING & CLEANUP
die() {
    log_error "$1"
    exit "${2:-1}"
}

usage() {
    cat << EOF
Usage: ${SCRIPT_NAME} [OPTIONS] <file>

Hardened Strict Mode Bash Template (set -euo pipefail) demonstrating safe
variable defaults, custom PS4 tracing, input validation, and explicit exit
status handling.

Environment Overrides:
  DEBUG=true|false             Enable Bash execution trace (default: false)
  ENVIRONMENT=<name>           Target runtime profile (default: development)
  LOG_LEVEL=<level>            Logging verbosity tag (default: INFO)

Options:
  -h, --help                   Display this help message and exit

Exit Codes:
  0 : Validation and inspection completed successfully
  1 : Missing/unreadable target file or unexpected command failure
  2 : Invalid CLI usage or missing required arguments
EOF
}

# 6. INPUT VALIDATION
require_file() {
    local file="$1"

    if [[ ! -f "$file" ]]; then
        die "Required file not found: $file"
    fi

    if [[ ! -r "$file" ]]; then
        die "File is not readable: $file"
    fi
}

# 7. MAIN FUNCTION
main() {
    if [[ $# -ge 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
        usage
        exit 0
    fi

    log_info "Starting $SCRIPT_NAME"
    log_info "Environment: $ENVIRONMENT"
    log_info "Log level: $LOG_LEVEL"

    # Validate argument count
    if [[ $# -lt 1 ]]; then
        echo "Usage: $SCRIPT_NAME <file>" >&2
        exit 2
    fi

    local target_file="$1"

    require_file "$target_file"
    log_info "File validation successful"

    # Count lines safely without subshell failure
    local line_count
    line_count="$(wc -l < "$target_file" | tr -d ' ')"
    log_info "Total lines: $line_count"

    # Demonstrate distinguishing normal no-match (1) from real grep failure (2+)
    if grep -q "ERROR" "$target_file"; then
        log_warn "Errors detected in file"
    else
        local status=$?
        if [[ "$status" -eq 1 ]]; then
            log_info "No errors detected"
        else
            die "Unable to analyze file" "$status"
        fi
    fi

    log_info "Script completed successfully"
}

# 8. EXECUTION
main "$@"
```

```bash
   AWS_REGION="${AWS_REGION:-ap-south-1}"
   ENVIRONMENT="${ENVIRONMENT:-development}"
   LOG_LEVEL="${LOG_LEVEL:-INFO}"
   ```

---

## Day 279 / 1000 — Day 23 / 30: Signal Traps, Mutex Locks & Atomic Cleanup
- **Date:** December 05, 2026 (Calendar: December 5, 2026 (Saturday))

```text
                       Bash Signal & Cleanup Lifecycle
                       
    Normal Completion           CTRL+C (SIGINT)             kill -TERM (SIGTERM)
           │                           │                            │
           │                           ▼                            ▼
           │                   trap '... exit 130'          trap '... exit 143'
           │                           │                            │
           └───────────────────────────┴────────────────────────────┘
                                       │
                                       ▼
                           [ trap cleanup EXIT ]
                      • Captures incoming exit_code=$?
                      • Removes $TEMP_DIR if allocated
                      • Releases lock ONLY if LOCK_OWNED=true
                      • Returns preserved $exit_code
                      
    (Note: SIGKILL / kill -9 bypasses userspace completely -> no trap runs,
     though kernel automatically closes open FDs and releases flock locks.)
```

```bash
TEMP_FILE=$(mktemp)
TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/atomic_runner.XXXXXX")
```

```bash
exec 200>"$LOCK_FILE"
if ! flock -n 200; then
    echo "Another instance is already running!"
    exit 1
fi
```

```bash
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
```

```text
[2026-12-05 13:48:34] [INFO   ] Starting Atomic Lock Runner (PID: 1450)
[2026-12-05 13:48:34] [LOCK   ] Exclusive atomic mkdir lock acquired (/tmp/test_mutex_run2.lock.d)
[2026-12-05 13:48:34] [TEMP   ] Workspace created: /tmp/atomic_runner.xdCp6J

[2026-12-05 13:48:34] [JOB    ] Starting batch processing (5 batch(es), delay=1s)...
[2026-12-05 13:48:34] [JOB    ] Processing batch 1 / 5
--- Concurrent Instance 1 (PID 1460) ---
[2026-12-05 13:48:34] [ERROR  ] Another instance is already running (PID: 1450)!
[2026-12-05 13:48:35] [CLEANUP] Exiting with status: 1
--- Concurrent Instance 2 (PID 1472) ---
[2026-12-05 13:48:35] [ERROR  ] Another instance is already running (PID: 1450)!
[2026-12-05 13:48:36] [CLEANUP] Exiting with status: 1
--- kill -TERM 1450 ---
[2026-12-05 13:48:37] [SIGNAL ] SIGTERM received. Initiating graceful exit...
[2026-12-05 13:48:37] [CLEANUP] Starting atomic cleanup (status=143)...
[2026-12-05 13:48:37] [CLEANUP] Temporary workspace removed: /tmp/atomic_runner.xdCp6J
[2026-12-05 13:48:37] [CLEANUP] Atomic lock directory released: /tmp/test_mutex_run2.lock.d
[2026-12-05 13:48:37] [CLEANUP] Exiting with status: 143
--- Stale Lock Recovery (Dead PID 999999) ---
[2026-12-05 13:48:38] [WARN   ] Recovering stale lock directory left by dead PID 999999
[2026-12-05 13:48:38] [LOCK   ] Recovered and acquired atomic mkdir lock (/tmp/test_mutex_run2.lock.d)
[2026-12-05 13:48:39] [SUCCESS] Batch job completed successfully!
```

---

## Day 280 / 1000 — Day 24 / 30: Structured Logging & Syslog Integration
- **Date:** December 06, 2026 (Calendar: December 6, 2026 (Sunday))

```text
                  24_structured_logger.sh Event Pipeline
                  
  Public API: log_debug / log_info / log_notice / log_warn / log_error / log_fatal
                                   │
                                   ▼
                 Threshold Gate: severity >= LOG_SEVERITY[$LOG_LEVEL]
                       ├── Below threshold -> return 0 (filtered)
                       └── Passes gate     -> generate UTC ISO-8601 timestamp
                                   │
                    Format Mode (text vs json via _json_escape)
                                   │
           ┌───────────────────────┼───────────────────────┐
           ▼                       ▼                       ▼
     FD 1 / FD 2 Router      LOG_FILE Append         Syslog Forward
   • <=3 -> stdout (1)     • Plaintext/JSON        • LOG_SYSLOG=1
   • >=4 -> stderr (2)       (no ANSI codes)       • logger -p user.<prio>
   • Color iff TTY & !NO_COLOR
```

```bash
# Forward structured message tagged with component and syslog priority
logger -t "$component" -p "user.$priority" -- "$formatted"

# Inspect forwarded logs under systemd
journalctl -t day24-test -n 20
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 24_structured_logger.sh
# TRACK    : Mastering Linux & Bash Scripting — Day 24/30 (Week 12)
# JOURNEY  : Day 280 / 1000
# PURPOSE  : Reusable Structured Logging Library (Text/JSON, TTY Color, Syslog)
# USAGE    : source /path/to/24_structured_logger.sh
# ==============================================================================

# Prevent multiple sourcing
if [[ -n "${STRUCTURED_LOGGER_LOADED:-}" ]]; then
    return 0 2>/dev/null || exit 0
fi

STRUCTURED_LOGGER_LOADED=1

# ------------------------------------------------------------------------------
# 1. CONFIGURATION & DEFAULTS
# ------------------------------------------------------------------------------
LOG_TAG="${LOG_TAG:-cloud-infra}"
LOG_COMPONENT="${LOG_COMPONENT:-}"
LOG_LEVEL="${LOG_LEVEL:-INFO}"
LOG_FORMAT="${LOG_FORMAT:-text}"           # text | json
LOG_FILE="${LOG_FILE:-}"                   # Optional persistent file path
LOG_SYSLOG="${LOG_SYSLOG:-0}"              # 1 = forward via logger utility
LOG_FATAL_EXIT="${LOG_FATAL_EXIT:-0}"      # 1 = exit automatically on log_fatal
LOG_FATAL_EXIT_CODE="${LOG_FATAL_EXIT_CODE:-1}"

# Severity ordering: lower number = less severe
declare -A LOG_SEVERITY=(
    [DEBUG]=0
    [INFO]=1
    [NOTICE]=2
    [WARN]=3
    [ERROR]=4
    [FATAL]=5
)

# Syslog severity mapping
declare -A SYSLOG_SEVERITY=(
    [DEBUG]=debug
    [INFO]=info
    [NOTICE]=notice
    [WARN]=warning
    [ERROR]=err
    [FATAL]=crit
)

# ANSI terminal color sequences
declare -A LOG_COLORS=(
    [DEBUG]='\033[0;36m'
    [INFO]='\033[0;32m'
    [NOTICE]='\033[0;34m'
    [WARN]='\033[0;33m'
    [ERROR]='\033[0;31m'
    [FATAL]='\033[1;31m'
)

LOG_RESET='\033[0m'

# ------------------------------------------------------------------------------
# 2. CONFIGURATION VALIDATION & RUNTIME HELPERS
# ------------------------------------------------------------------------------
if [[ -z "${LOG_SEVERITY[$LOG_LEVEL]+_}" ]]; then
    printf 'Invalid LOG_LEVEL: %s. Falling back to INFO.\n' "$LOG_LEVEL" >&2
    LOG_LEVEL="INFO"
fi

log_set_level() {
    local new_level="${1:-}"
    if [[ -z "$new_level" || -z "${LOG_SEVERITY[$new_level]+_}" ]]; then
        printf 'Invalid LOG_LEVEL requested: %s (expected DEBUG|INFO|NOTICE|WARN|ERROR|FATAL)\n' \
            "$new_level" >&2
        return 1
    fi
    LOG_LEVEL="$new_level"
    return 0
}

_json_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\r'/\\r}"
    s="${s//$'\t'/\\t}"
    printf '%s' "$s"
}

# ------------------------------------------------------------------------------
# 3. CORE LOGGING ENGINE
# ------------------------------------------------------------------------------
_log_emit() {
    local level="$1"
    local component="$2"
    shift 2

    local message="$*"
    local timestamp
    local formatted
    local threshold
    local severity
    local output_fd
    local color_enabled=0
    local priority

    # Validate level
    if [[ -z "${LOG_SEVERITY[$level]+_}" ]]; then
        return 2
    fi

    severity="${LOG_SEVERITY[$level]}"
    threshold="${LOG_SEVERITY[$LOG_LEVEL]}"

    # Filter messages below configured severity threshold
    (( severity >= threshold )) || return 0

    # Generate ISO 8601 UTC timestamp
    timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ") || return 1

    # Format message payload (text or JSON)
    if [[ "$LOG_FORMAT" == "json" ]]; then
        formatted=$(printf '{"timestamp":"%s","level":"%s","component":"%s","message":"%s"}' \
            "$timestamp" \
            "$level" \
            "$(_json_escape "$component")" \
            "$(_json_escape "$message")")
    else
        formatted="$timestamp [$level] [$component] $message"
    fi

    # Route ERROR (4) and FATAL (5) to stderr; lower levels to stdout
    if (( severity >= 4 )); then
        output_fd=2
    else
        output_fd=1
    fi

    # Enable colors only on interactive TTYs when NO_COLOR is unset/empty
    if [[ -z "${NO_COLOR:-}" && "$LOG_FORMAT" != "json" ]]; then
        if (( output_fd == 1 )) && [[ -t 1 ]]; then
            color_enabled=1
        elif (( output_fd == 2 )) && [[ -t 2 ]]; then
            color_enabled=1
        fi
    fi

    # Emit to target descriptor
    if (( color_enabled )); then
        printf '%b%s%b\n' \
            "${LOG_COLORS[$level]}" "$formatted" "$LOG_RESET" >&"$output_fd"
    else
        printf '%s\n' "$formatted" >&"$output_fd"
    fi

    # Optional plaintext persistence to LOG_FILE (never includes ANSI codes)
    if [[ -n "${LOG_FILE:-}" ]]; then
        printf '%s\n' "$formatted" >> "$LOG_FILE" 2>/dev/null || :
    fi

    # Optional syslog forwarding via logger
    if [[ "${LOG_SYSLOG:-0}" == "1" ]] && command -v logger >/dev/null 2>&1; then
        priority="${SYSLOG_SEVERITY[$level]}"
        logger -t "$component" -p "user.$priority" -- "$formatted" || :
    fi

    # Optional FATAL auto-exit (disabled by default to keep logging/control decoupled)
    if [[ "$level" == "FATAL" && "${LOG_FATAL_EXIT:-0}" == "1" ]]; then
        exit "$LOG_FATAL_EXIT_CODE"
    fi
}

_log() {
    local level="$1"
    shift
    local comp="${LOG_COMPONENT:-$LOG_TAG}"
    _log_emit "$level" "$comp" "$@"
}

# ------------------------------------------------------------------------------
# 4. PUBLIC LOGGING INTERFACE
# ------------------------------------------------------------------------------
log_debug()  { _log DEBUG  "$@"; }
log_info()   { _log INFO   "$@"; }
log_notice() { _log NOTICE "$@"; }
log_warn()   { _log WARN   "$@"; }
log_error()  { _log ERROR  "$@"; }
log_fatal()  { _log FATAL  "$@"; }

log_with_component() {
    local level="$1"
    local component="$2"
    shift 2
    _log_emit "$level" "$component" "$@"
}
```

```text
--- STDOUT vs STDERR Separation (LOG_LEVEL=DEBUG) ---
[STDOUT]
2026-12-05T19:42:33Z [DEBUG] [day24-test] Checking configuration variables
2026-12-05T19:42:33Z [INFO] [day24-test] Application started successfully
2026-12-05T19:42:33Z [NOTICE] [day24-test] Configuration loaded
2026-12-05T19:42:33Z [WARN] [day24-test] Disk usage reached 80%
2026-12-05T19:42:34Z [NOTICE] [nginx-ingress] Upstream pool reloaded cleanly
This is normal application output

[STDERR]
2026-12-05T19:42:33Z [ERROR] [day24-test] Database connection failed
2026-12-05T19:42:33Z [FATAL] [day24-test] Critical service unavailable
2026-12-05T19:42:34Z [ERROR] [day24-test] This error remains visible after log_set_level ERROR

--- JSON Structured Mode + LOG_FILE ---
{"timestamp":"2026-12-05T19:42:34Z","level":"DEBUG","component":"day24-test","message":"Checking configuration variables"}
{"timestamp":"2026-12-05T19:42:34Z","level":"INFO","component":"day24-test","message":"Application started successfully"}
{"timestamp":"2026-12-05T19:42:35Z","level":"FATAL","component":"day24-test","message":"Critical service unavailable"}
```

---

