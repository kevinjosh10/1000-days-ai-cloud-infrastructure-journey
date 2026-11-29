# Week 39 Resources: Mastering Shell Scripting: Stream Processing, CLI Engineering, Regex, Sed & AWK Text Processing

## 📅 Timeline: Days 267 - 273 (November 23, 2026 – November 29, 2026)

---

## Day 267 / 1000 — Day 11 / 30: Stream Processing with `read` & File Descriptors
- **Date:** November 23, 2026 (Calendar: November 23, 2026 (Monday))

```text
                     Standard Process File Descriptor Table
                     
  File Descriptor   Name      Standard Source / Destination     Default Stream Binding
  ────────────────────────────────────────────────────────────────────────────────────
        0           stdin     Keyboard / Pipe / Redirected File   [ Input Stream ]
        1           stdout    Terminal Screen / Display Buffer    [ Output Stream ]
        2           stderr    Terminal Screen / Diagnostic Buffer [ Error / Log Stream ]
```

```text
                          Dual-Channel Stream Separation
                          
                               ┌───────────────────┐
                               │   deploy_app.sh   │
                               └─────────┬─────────┘
                                         │
                    ┌────────────────────┴────────────────────┐
                    │                                         │
                    ▼ (FD 1: stdout)                          ▼ (FD 2: stderr)
          Structured Payloads                       Operational Diagnostics
          JSON / CSV / Configs                      [INFO], [WARN], [ERROR]
                    │                                         │
                    ▼                                         ▼
            > deployment.json                         2> deployment.log
```

```bash
# Problem: Default read strips leading and trailing whitespace
read line <<< "   production-cluster-01   "
echo "[$line]"  # Outputs: "[production-cluster-01]" (Whitespace stripped!)
```

```bash
# Solution: Temporarily clear IFS for the read invocation
IFS= read line <<< "   production-cluster-01   "
echo "[$line]"  # Outputs: "[   production-cluster-01   ]" (Intact!)
```

```bash
# Problem: Unescaped read corrupts backslashes
read path <<< "server\production\node1"
echo "$path"  # Outputs: "serverproductionnode1"

# Solution: Raw mode preserves literal backslashes
read -r path <<< "server\production\node1"
echo "$path"  # Outputs: "server\production\node1"
```

```bash
IFS= read -r variable_name
```

```bash
while IFS= read -r line; do
    echo "Processing line: $line"
done < input_file.txt
```

```text
                     The Unterminated Final Line Drop
                     
  File contents:
  Line 1: "web-server-01\n"   ──► read succeeds (exit 0) ──► Loop processes Line 1
  Line 2: "db-server-01\n"    ──► read succeeds (exit 0) ──► Loop processes Line 2
  Line 3: "backup-01" [EOF]   ──► read hits EOF (exit 1) ──► LOOP TERMINATES!
                                                             (Line 3 is dropped!)
```

```bash
while IFS= read -r line || [[ -n "$line" ]]; do
    echo "Guaranteed processing: $line"
done < input_file.txt
```

```bash
#!/usr/bin/env bash
# THE PIPELINE SUBSHELL TRAP (ANTI-PATTERN)

counter=0

cat servers.txt | while IFS= read -r server; do
    ((counter += 1))
    echo "Found server: $server"
done

echo "Total servers counted: $counter"
```

```text
Actual Output:
Total servers counted: 0
```

```text
                    Visualizing Subshell Scope Erasure
                    
  [ PARENT SHELL ]
  counter = 0
         │
         ▼ (pipe spawns subshell)
  ┌───────────────────────────────────────────────┐
  │ [ CHILD SUBSHELL ]                            │
  │ counter = 0                                   │
  │ counter = 1 -> counter = 2 -> counter = 4     │
  │ (Child subshell process terminates)           │
  └───────────────────────┬───────────────────────┘
                          │
  [ PARENT SHELL RESUMES ]
  echo "Total: $counter"  ──► 0 ! (Parent memory was never modified)
```

```bash
counter=0
while IFS= read -r server || [[ -n "$server" ]]; do
    ((counter += 1))
done < servers.txt

echo "Total servers counted: $counter" # Correctly outputs: 4
```

```bash
shopt -s lastpipe
set +m

counter=0
cat servers.txt | while IFS= read -r server; do
    ((counter += 1))
done
echo "Total: $counter" # Outputs: 4
```

```bash
while IFS= read -r line || [[ -n "$line" ]]; do
    echo "Processing: $line"
    ((counter += 1))
done < <(command_generating_stream)
```

```text
                        Process Substitution Anatomy
                        
             while IFS= read -r line; do ... done < <(command)
                                                  │ │
      Input Redirection Operator (Standard <) ────┘ │
                                                    │
      Process Substitution Construct ───────────────┘
      (Kernel exposes command output as anonymous pipe: /dev/fd/63)
```

```bash
#!/usr/bin/env bash
set -euo pipefail

total_running_instances=0

# Stream active production servers directly into the current shell
while IFS= read -r instance_id || [[ -n "$instance_id" ]]; do
    echo "Auditing running instance: $instance_id"
    ((total_running_instances += 1))
done < <(printf '%s\n' "i-01234abc" "i-05678def" "i-09999xyz")

echo "Total running instances audited: $total_running_instances" # Outputs: 3
```

```bash
#!/usr/bin/env bash

# 1. Clone stdout (FD 1) to FD 3
exec 3>&1

# 2. Redirect stdout (FD 1) to a logfile
exec 1> /tmp/application.log

echo "This message is written directly into /tmp/application.log"

# 3. Write directly to the terminal screen using saved FD 3
echo "This message bypasses the logfile and goes directly to stdout!" >&3

# 4. Restore original stdout
exec 1>&3

echo "This message is now back on standard terminal stdout"

# 5. Clean up by closing FD 3
exec 3>&-
```

```text
       servers.csv (On Disk)
                 │
                 ▼
     [ exec 4< "$CSV_FILE" ]  ──► Binds CSV stream to Custom Input FD 4
                 │
                 ▼
       Read Header via FD 4   ──► Validate Schema: "server_name,region,instance_type,environment,status"
                 │
                 ▼
       Record Loop (FD 4)     ──► while IFS=, read -r -u 4 server region instance env status extra ...
                 │
                 ├── Clean Whitespace: Pure Bash trim()
                 ├── Check Extra Columns: Ensure $extra is empty
                 ├── Validate Record: Mandatory fields & Whitelist Enums
                 │
                 ├── VALID RECORD ──► Route Structured Payload to Saved Stdout (FD 3):
                 │                    printf 'SERVER_NAME=%s\n...' >&3
                 │
                 └── INVALID RECORD ──► Log Warning to Stderr (FD 2):
                                       warn "Record $TOTAL: Validation failed..." >&2
                 │
                 ▼
     [ exec 4<&- ; exec 3>&- ] ──► Cleanly close all custom descriptors
```

```csv
server_name,region,instance_type,environment,status
web-server-01,ap-south-1,t3.micro,production,active
database-server-01,ap-south-1,t3.small,production,active
cache-server-01,us-east-1,t3.micro,development,active
backup-server-01,eu-west-1,t3.small,staging,inactive
invalid-server,,t3.micro,production,active
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 11_csv_database_reader.sh
# TRACK    : Mastering Shell Scripting & Automation — Day 11/30 (Week 10)
# JOURNEY  : Day 267 / 1000
# PURPOSE  : Stream Processing with read, Custom File Descriptors & Schema Validation
# USAGE    : ./11_csv_database_reader.sh [csv_file]
# ==============================================================================

# Defensive strict mode
set -uo pipefail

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
# 2. CONFIGURATION & SCRIPT DIRECTORY RESOLUTION
# ------------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_NAME="${0##*/}"

show_help() {
    cat <<EOF
Usage: ${SCRIPT_NAME} [CSV_FILE]

Stream Processing CSV Database Engine with Custom File Descriptors.

Arguments:
  CSV_FILE               Path to CSV database (default: servers.csv in script directory)

Options:
  --help, -h             Display this documentation and exit

Separating Structured Data from Diagnostics:
  ./${SCRIPT_NAME} > structured_payload.txt 2> operational.log

Exit Codes:
  0 : Processing completed successfully (regardless of individual record validation)
  1 : Missing/unreadable CSV file, empty file, or schema mismatch
EOF
}

if [[ $# -ge 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
    show_help
    exit 0
fi

# Locate default CSV in current directory or script directory
DEFAULT_CSV="servers.csv"
if [[ ! -f "$DEFAULT_CSV" && -f "${SCRIPT_DIR}/servers.csv" ]]; then
    DEFAULT_CSV="${SCRIPT_DIR}/servers.csv"
fi

CSV_FILE="${1:-$DEFAULT_CSV}"

# Counters
TOTAL=0
VALID=0
INVALID=0

# ------------------------------------------------------------------------------
# 3. STREAM & FILE DESCRIPTOR SETUP
# ------------------------------------------------------------------------------
# Duplicate stdout (FD 1) onto custom File Descriptor 3 for structured payload delivery
exec 3>&1

# Operational diagnostic loggers route strictly to stderr (FD 2)
log() {
    printf "${CYAN}[INFO]${RESET} %s\n" "$*" >&2
}

warn() {
    printf "${YELLOW}[WARN]${RESET} %s\n" "$*" >&2
}

error() {
    printf "${RED}[ERROR]${RESET} %s\n" "$*" >&2
}

# ------------------------------------------------------------------------------
# 4. DATA SANITIZATION & SCHEMA VALIDATION HELPERS
# ------------------------------------------------------------------------------
# Pure Bash whitespace trimming (eliminates leading & trailing whitespace without subprocess fork)
trim() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

# Validate record schema and enum field constraints
validate_record() {
    local server="$1"
    local region="$2"
    local instance="$3"
    local environment="$4"
    local status="$5"

    # Mandatory field presence checks
    [[ -n "$server" ]] || return 1
    [[ -n "$region" ]] || return 1
    [[ -n "$instance" ]] || return 1

    # Environment enum validation
    case "$environment" in
        production|staging|development) ;;
        *) return 1 ;;
    esac

    # Status enum validation
    case "$status" in
        active|inactive) ;;
        *) return 1 ;;
    esac

    return 0
}

# ------------------------------------------------------------------------------
# 5. CSV FILE VERIFICATION & DESCRIPTOR BINDING
# ------------------------------------------------------------------------------
if [[ ! -f "$CSV_FILE" || ! -r "$CSV_FILE" ]]; then
    error "CSV database missing or unreadable at: ${CSV_FILE}"
    exec 3>&- # Close custom FD 3 before exiting
    exit 1
fi

# Open CSV file for read operations specifically on custom File Descriptor 4
exec 4< "$CSV_FILE"

# Ingest header line from FD 4
if ! IFS= read -r -u 4 header; then
    error "CSV file is completely empty."
    exec 4<&-
    exec 3>&-
    exit 1
fi

# Normalize and validate header against expected schema
header=$(trim "$header")
expected_header="server_name,region,instance_type,environment,status"

if [[ "$header" != "$expected_header" ]]; then
    error "Invalid CSV schema."
    error "Expected: ${expected_header}"
    error "Received: ${header}"
    exec 4<&-
    exec 3>&-
    exit 1
fi

log "CSV processing initiated for target: ${CSV_FILE}"

# ------------------------------------------------------------------------------
# 6. STREAM PROCESSING RECORD LOOP (Custom FD 4)
# ------------------------------------------------------------------------------
while IFS=, read -r -u 4 \
    server_name region instance_type environment status extra || \
    [[ -n "${server_name:-}${region:-}${instance_type:-}${environment:-}${status:-}${extra:-}" ]]
do
    # Skip empty lines
    if [[ -z "${server_name:-}${region:-}${instance_type:-}${environment:-}${status:-}${extra:-}" ]]; then
        continue
    fi

    TOTAL=$((TOTAL + 1))

    # Sanitize whitespace on every column
    server_name=$(trim "${server_name:-}")
    region=$(trim "${region:-}")
    instance_type=$(trim "${instance_type:-}")
    environment=$(trim "${environment:-}")
    status=$(trim "${status:-}")
    extra=$(trim "${extra:-}")

    # Reject records with unexpected extraneous columns
    if [[ -n "$extra" ]]; then
        INVALID=$((INVALID + 1))
        warn "Record ${TOTAL}: Extraneous column detected. Discarding corrupted line."
        continue
    fi

    # Execute schema validation rules
    if ! validate_record \
        "$server_name" \
        "$region" \
        "$instance_type" \
        "$environment" \
        "$status"; then
        INVALID=$((INVALID + 1))
        warn "Record ${TOTAL}: Validation failed for entity '${server_name:-[UNNAMED]}'. Missing fields or illegal enum."
        continue
    fi

    VALID=$((VALID + 1))

    # Stream structured configuration payload directly to FD 3 (Saved stdout)
    printf '%s\n' "----------------------------------------" >&3
    printf 'SERVER_NAME=%s\n' "$server_name" >&3
    printf 'REGION=%s\n' "$region" >&3
    printf 'INSTANCE_TYPE=%s\n' "$instance_type" >&3
    printf 'ENVIRONMENT=%s\n' "$environment" >&3
    printf 'STATUS=%s\n' "$status" >&3

    log "Successfully validated and emitted payload: ${server_name} (${environment})"
done

# ------------------------------------------------------------------------------
# 7. DESCRIPTOR CLEANUP & SUMMARY REPORTING
# ------------------------------------------------------------------------------
# Close input descriptor FD 4
exec 4<&-

# Output operational summary to stderr (FD 2)
log "========================================"
log "        CSV PROCESSING SUMMARY          "
log "========================================"
log "Total Records Ingested : ${TOTAL}"
log "Valid Records Emitted  : ${VALID}"
log "Invalid Records Skipped: ${INVALID}"
log "========================================"

# Close saved stdout descriptor FD 3
exec 3>&-

exit 0
```

```bash
#!/usr/bin/env bash
trim() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

raw_data="   \t  ap-south-1   "
cleaned=$(trim "$raw_data")
echo "Raw length: ${#raw_data} | Cleaned: '${cleaned}' | Cleaned length: ${#cleaned}"
# Cleaned length is exactly 10 characters ("ap-south-1")
```

```bash
#!/usr/bin/env bash
validate_fields() {
    local name="$1" region="$2" type="$3"
    if [[ -z "$name" || -z "$region" || -z "$type" ]]; then
        echo "REJECTED: Mandatory field missing (name='$name', region='$region', type='$type')" >&2
        return 1
    fi
    echo "ACCEPTED: $name"
}

validate_fields "" "ap-south-1" "t3.micro"       # REJECTED: missing name
validate_fields "web-02" "" "t3.small"          # REJECTED: missing region
validate_fields "web-03" "ap-south-1" ""        # REJECTED: missing type
```

```bash
#!/usr/bin/env bash
# Method A: Subshell (Counter vanishes)
cntA=0
printf '%s\n' a b c | while read -r line; do ((cntA++)); done
echo "Method A (Pipeline Subshell): cntA = $cntA" # Outputs: 0

# Method B: Input Redirection (Counter preserved)
cntB=0
while read -r line; do ((cntB++)); done < <(printf '%s\n' a b c)
echo "Method B (Process Substitution): cntB = $cntB" # Outputs: 3
```

```bash
#!/usr/bin/env bash
kernel_daemons=0

while IFS= read -r process || [[ -n "$process" ]]; do
    ((kernel_daemons++))
done < <(ps -ef | grep -E 'kworker|ksoftirqd' | head -n 5)

echo "Total sampled kernel daemons: $kernel_daemons"
```

```bash
#!/usr/bin/env bash
exec 3>&1                 # FD 3 = Terminal stdout
exec 4< servers.csv       # FD 4 = servers.csv input
read -r -u 4 header       # Read header
read -r -u 4 first_line   # Read first record
printf "STRUCTURED: %s\n" "$first_line" >&3
echo "[DIAGNOSTIC] First line processed successfully" >&2
exec 4<&-                 # Close input FD 4
exec 3>&-                 # Close saved stdout FD 3
```

```bash
# Verify syntax
bash -n linux-mastery/scripts/11_csv_database_reader.sh

# Deep static analysis
shellcheck linux-mastery/scripts/11_csv_database_reader.sh
```

---

## Day 268 / 1000 — Day 12 / 30: Functions, Local Scoping & Return Protocols
- **Date:** November 24, 2026 (Calendar: November 24, 2026 (Tuesday))

```text
                     Bash Function Execution Context
                     
  Script-Level Environment                       Function Environment
  ┌────────────────────────────────────┐         ┌────────────────────────────────────┐
  │ $0 : ./deploy.sh                   │         │ $0 : ./deploy.sh (Preserved!)      │
  │ $1 : "us-east-1"                   │  CALL   │ $1 : "web-cluster-01" (Overridden!)│
  │ $2 : "production"                  │ ──────► │ $2 : "t3.medium"                   │
  │ $# : 2                             │         │ $# : 2                             │
  │ "$@" : ("us-east-1" "production")  │         │ "$@" : ("web-cluster-01" ...)      │
  └────────────────────────────────────┘         └────────────────────────────────────┘
```

```bash
# Standard 1: POSIX Standard (Recommended for portability)
function_name() {
    # commands
}

# Standard 2: Bash/Korn Extension (Redundant keyword)
function function_name {
    # commands
}
```

```bash
#!/usr/bin/env bash

inspect_args() {
    echo "Function argument count : $#"
    echo "Function first argument : $1"
    shift
    echo "After shift, first arg  : $1"
}

inspect_args "alpha" "beta" "gamma"
```

```bash
#!/usr/bin/env bash
# ANTI-PATTERN: Accidental Global Pollution

target_env="production"

configure_stage() {
    target_env="staging" # Mutates the global variable!
}

configure_stage
echo "Target environment is: $target_env" # PRINTS: staging (FATAL BUG!)
```

```bash
#!/usr/bin/env bash

target_env="production"

configure_stage() {
    local target_env="staging" # Confined to function scope
    echo "Inside function: $target_env"
}

configure_stage
echo "Outside function: $target_env" # PRINTS: production (Safe!)
```

```text
                         Bash Dynamic Scoping Model
                         
  ┌────────────────────────────────────────────────────────┐
  │ outer_function()                                       │
  │   local auth_token="secret_xyz"                        │
  │   inner_function() ─────────────────────────────┐      │
  └─────────────────────────────────────────────────┼──────┘
                                                    │
                                                    ▼
  ┌────────────────────────────────────────────────────────┐
  │ inner_function()                                       │
  │   echo "Token: $auth_token"                            │
  │   (Accesses outer_function's local variable directly!) │
  └────────────────────────────────────────────────────────┘
```

```bash
#!/usr/bin/env bash

outer() {
    local cluster_region="ap-south-1"
    inner
}

inner() {
    # cluster_region is visible because inner was invoked during outer's lifecycle!
    echo "Inner function accessed caller scope: $cluster_region"
}

outer # Outputs: Inner function accessed caller scope: ap-south-1
```

```bash
is_service_active() {
    local service="$1"
    systemctl is-active --quiet "$service" && return 0 || return 1
}

if is_service_active "nginx"; then
    echo "Nginx is running"
fi
```

```bash
calculate_status() {
    return 256 # 256 % 256 = 0
}

calculate_status
echo "Exit status: $?" # PRINTS: 0 (FALSE SUCCESS!)
```

```text
  Value Returned     Internal Arithmetic     Actual $? Status
  ───────────────────────────────────────────────────────────
      return 1             1 % 256                1  (Error)
      return 255         255 % 256              255 (Error)
      return 256         256 % 256                0  (SUCCESS! FATAL BUG)
      return 512         512 % 256                0  (SUCCESS! FATAL BUG)
```

```bash
generate_node_id() {
    local region="$1"
    local timestamp
    timestamp=$(date +%s)
    printf '%s-worker-%s\n' "$region" "$timestamp"
}

# Caller captures stdout in variable
new_node=$(generate_node_id "us-east-1")
echo "Created node: $new_node"
```

```bash
active_nodes=10

scale_up() {
    active_nodes=$((active_nodes + 5))
    echo "$active_nodes"
}

# Invoked via command substitution subshell
scaled_count=$(scale_up)

echo "Returned payload : $scaled_count" # Prints: 15
echo "Caller variable  : $active_nodes" # Prints: 10 (NOT MUTATED!)
```

```bash
#!/usr/bin/env bash

# Function modifies caller's variable directly
get_cluster_endpoint() {
    local cluster="$1"
    local -n target_var=$2 # target_var aliases the caller's variable

    if [[ "$cluster" == "prod" ]]; then
        target_var="k8s.production.internal:6443"
    else
        target_var="k8s.staging.internal:6443"
    fi
}

endpoint=""
get_cluster_endpoint "prod" endpoint
echo "Resolved Endpoint: $endpoint" # PRINTS: k8s.production.internal:6443
```

```bash
get_server_metrics() {
    local -n cpu_out=$1
    local -n ram_out=$2
    local -n disk_out=$3

    cpu_out=42
    ram_out=68
    disk_out=15
}

cpu=0; ram=0; disk=0
get_server_metrics cpu ram disk
echo "CPU: ${cpu}% | RAM: ${ram}% | Disk: ${disk}%"
```

```bash
# HAZARDOUS COLLISION:
calculate() {
    local -n result_ref=$1
    local total=100         # If caller passes variable named 'total'...
    result_ref=$total       # result_ref may alias the local 'total' instead!
}
```

```text
                  12_network_math_lib.sh Architecture
                  
    validate_ip "192.168.1.1"     ──► Status Code: 0 (Valid) / 1 (Invalid)
    ip_to_int "192.168.1.1"       ──► Stdout: 3232235777
    int_to_ip 3232235777          ──► Stdout: 192.168.1.1
    calculate_subnet IP Prefix    ──► Direct Mutation of Caller Variables:
                                      - net_ref   = 192.168.1.0
                                      - bcast_ref = 192.168.1.255
                                      - hosts_ref = 254
    ping_latency "8.8.8.8"        ──► Stdout: "7 ms" (via Regex Match)
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# LIBRARY  : 12_network_math_lib.sh
# TRACK    : Mastering Shell Scripting & Automation — Day 12/30 (Week 10)
# JOURNEY  : Day 268 / 1000
# PURPOSE  : Modular IPv4 Validation, Integer Conversion, and CIDR Math Library
# USAGE    : source ./12_network_math_lib.sh
# ==============================================================================

# Guard against double-sourcing
if [[ -n "${_NETWORK_MATH_LIB_LOADED:-}" ]]; then
    return 0
fi
_NETWORK_MATH_LIB_LOADED=1

# ------------------------------------------------------------------------------
# 1. IPV4 FORMAT & BOUNDARY VALIDATION
# ------------------------------------------------------------------------------
# Validates whether a given string is a syntactically valid IPv4 address.
# Returns 0 on valid IPv4, 1 on invalid format or out-of-range octet.
validate_ip() {
    local ip="${1:-}"
    local IFS='.'
    local -a octets

    [[ -n "$ip" ]] || return 1

    read -r -a octets <<< "$ip"

    # IPv4 must have exactly 4 octets
    [[ ${#octets[@]} -eq 4 ]] || return 1

    local octet
    for octet in "${octets[@]}"; do
        # Each octet must be 1 to 3 decimal digits
        [[ "$octet" =~ ^[0-9]{1,3}$ ]] || return 1

        # Must be between 0 and 255. Use base-10 (10#$octet) to prevent octal errors on leading zeroes
        (( 10#$octet <= 255 )) || return 1
    done

    return 0
}

# ------------------------------------------------------------------------------
# 2. INTEGER TO IPV4 CONVERSION (Approach A: Command Substitution)
# ------------------------------------------------------------------------------
# Converts an unsigned 32-bit integer (0 - 4294967295) to dotted-decimal IPv4 string.
# Emits dotted IP string to stdout. Returns 0 on success, 1 on invalid input.
int_to_ip() {
    local number="${1:-}"

    [[ "$number" =~ ^[0-9]+$ ]] || return 1
    (( number <= 4294967295 )) || return 1

    printf '%d.%d.%d.%d\n' \
        "$(( (number >> 24) & 255 ))" \
        "$(( (number >> 16) & 255 ))" \
        "$(( (number >> 8) & 255 ))" \
        "$(( number & 255 ))"
}

# ------------------------------------------------------------------------------
# 3. IPV4 TO INTEGER CONVERSION (Approach A: Command Substitution)
# ------------------------------------------------------------------------------
# Converts a dotted-decimal IPv4 address into its unsigned 32-bit integer representation.
# Emits 32-bit unsigned integer to stdout. Returns 0 on success, 1 on invalid input.
ip_to_int() {
    local ip="${1:-}"
    validate_ip "$ip" || return 1

    local IFS='.'
    local -a octets
    read -r -a octets <<< "$ip"

    printf '%u\n' "$(( (10#${octets[0]} << 24) + (10#${octets[1]} << 16) + (10#${octets[2]} << 8) + 10#${octets[3]} ))"
}

# ------------------------------------------------------------------------------
# 4. CIDR SUBNET CALCULATION (Approach B: Name References declare -n)
# ------------------------------------------------------------------------------
# Calculates network address, broadcast address, and usable host count.
# Modifies caller variables directly in place via name references without subshell overhead.
# Usage: calculate_subnet <ip> <prefix> <network_var> <broadcast_var> <hosts_var>
calculate_subnet() {
    local _cs_ip="$1"
    local _cs_prefix="$2"
    local -n _cs_net_ref=$3
    local -n _cs_bcast_ref=$4
    local -n _cs_hosts_ref=$5

    validate_ip "$_cs_ip" || return 1
    [[ "$_cs_prefix" =~ ^[0-9]{1,2}$ ]] || return 1
    (( _cs_prefix >= 0 && _cs_prefix <= 32 )) || return 1

    local _cs_ip_int
    _cs_ip_int=$(ip_to_int "$_cs_ip") || return 1

    local _cs_mask_int _cs_net_int _cs_bcast_int _cs_calc_hosts

    if (( _cs_prefix == 32 )); then
        _cs_mask_int=4294967295
        _cs_calc_hosts=1
    elif (( _cs_prefix == 0 )); then
        _cs_mask_int=0
        _cs_calc_hosts=4294967294
    else
        _cs_mask_int=$(( (0xFFFFFFFF << (32 - _cs_prefix)) & 0xFFFFFFFF ))
        _cs_calc_hosts=$(( (1 << (32 - _cs_prefix)) - 2 ))
    fi

    _cs_net_int=$(( _cs_ip_int & _cs_mask_int ))
    _cs_bcast_int=$(( _cs_net_int | (~_cs_mask_int & 0xFFFFFFFF) ))

    _cs_net_ref=$(int_to_ip "$_cs_net_int")
    _cs_bcast_ref=$(int_to_ip "$_cs_bcast_int")
    _cs_hosts_ref="$_cs_calc_hosts"

    return 0
}

# ------------------------------------------------------------------------------
# 5. ICMP PING LATENCY MEASUREMENT
# ------------------------------------------------------------------------------
# Sends a single probe and extracts round-trip latency in milliseconds.
# Emits "<latency> ms" to stdout. Returns 0 on success, 1 on unreachable host or error.
ping_latency() {
    local host="${1:-}"
    local output

    [[ -n "$host" ]] || return 1

    # Probe host with single packet (supporting Linux -c and Windows -n fallback)
    output=$(ping -c 1 -W 2 "$host" 2>/dev/null) || \
    output=$(ping -n 1 -w 2000 "$host" 2>/dev/null) || return 1

    # Match timing payload across standard ping implementations (Linux and Windows)
    local regex='time[=<]([0-9.]+)[[:space:]]*ms'
    local fallback_regex='time=([0-9.]+)'

    if [[ "$output" =~ $regex ]]; then
        printf '%s ms\n' "${BASH_REMATCH[1]}"
        return 0
    elif [[ "$output" =~ $fallback_regex ]]; then
        printf '%s ms\n' "${BASH_REMATCH[1]}"
        return 0
    else
        return 1
    fi
}
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# TEST HARNESS : test_network_math.sh
# TRACK        : Mastering Shell Scripting & Automation — Day 12/30 (Week 10)
# JOURNEY      : Day 268 / 1000
# PURPOSE      : Test Harness for 12_network_math_lib.sh Functions & Name References
# USAGE        : ./test_network_math.sh
# ==============================================================================

# Defensive strict mode
set -uo pipefail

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
# 2. LOAD MODULAR LIBRARY
# ------------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_PATH="${SCRIPT_DIR}/12_network_math_lib.sh"

if [[ ! -r "$LIB_PATH" ]]; then
    echo -e "${RED}ERROR: Cannot locate library at: ${LIB_PATH}${RESET}" >&2
    exit 1
fi

# shellcheck source=12_network_math_lib.sh
source "$LIB_PATH"

echo -e "${CYAN}====================================================${RESET}"
echo -e "${BOLD}${CYAN}         NETWORK MATHEMATICS TEST HARNESS           ${RESET}"
echo -e "${CYAN}====================================================${RESET}"

# ------------------------------------------------------------------------------
# 3. TEST 1: IP VALIDATION (Exit Status Return Protocol)
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}${BLUE}[TEST 1] IPv4 Validation (Status Code Return Protocol)${RESET}"
echo "----------------------------------------------------"

test_ips=("192.168.1.10" "10.0.0.1" "255.255.255.255" "192.168.1.300" "10.0.0" "invalid.ip.string")

for candidate in "${test_ips[@]}"; do
    if validate_ip "$candidate"; then
        printf "  %-20s -> ${GREEN}[VALID]${RESET} (exit: 0)\n" "$candidate"
    else
        printf "  %-20s -> ${RED}[INVALID]${RESET} (exit: 1)\n" "$candidate"
    fi
done

# ------------------------------------------------------------------------------
# 4. TEST 2: INTEGER <-> IP CONVERSIONS (Command Substitution Approach)
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}${BLUE}[TEST 2] Integer <-> IPv4 Dotted-Decimal Conversions${RESET}"
echo "----------------------------------------------------"

sample_int=3232235777
converted_ip=$(int_to_ip "$sample_int")
echo -e "  Integer: ${sample_int} -> Converted IP: ${GREEN}${converted_ip}${RESET}"

sample_ip="192.168.1.1"
converted_int=$(ip_to_int "$sample_ip")
echo -e "  IP: ${sample_ip}       -> Converted Int: ${GREEN}${converted_int}${RESET}"

if [[ "$sample_int" -eq "$converted_int" && "$sample_ip" == "$converted_ip" ]]; then
    echo -e "  ${GREEN}[PASS] Bidirectional conversion symmetry verified.${RESET}"
else
    echo -e "  ${RED}[FAIL] Conversion asymmetry detected.${RESET}"
fi

# ------------------------------------------------------------------------------
# 5. TEST 3: CIDR SUBNET CALCULATION (Name References Approach B)
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}${BLUE}[TEST 3] CIDR Calculations via Name References (declare -n)${RESET}"
echo "----------------------------------------------------"

cidr_ip="192.168.1.50"
cidr_prefix=24

# Declare destination variables in caller scope
net_addr=""
bcast_addr=""
usable_hosts=0

# Invocation passes variable names directly (no $ prefix)
calculate_subnet "$cidr_ip" "$cidr_prefix" net_addr bcast_addr usable_hosts

echo -e "  CIDR Block       : ${BOLD}${cidr_ip}/${cidr_prefix}${RESET}"
echo -e "  Network Address  : ${GREEN}${net_addr}${RESET}"
echo -e "  Broadcast Address: ${GREEN}${bcast_addr}${RESET}"
echo -e "  Usable Host Cap  : ${GREEN}${usable_hosts}${RESET}"

# Test second CIDR block (/16)
cidr_ip2="10.240.75.120"
cidr_prefix2=16
calculate_subnet "$cidr_ip2" "$cidr_prefix2" net_addr bcast_addr usable_hosts
echo
echo -e "  CIDR Block       : ${BOLD}${cidr_ip2}/${cidr_prefix2}${RESET}"
echo -e "  Network Address  : ${GREEN}${net_addr}${RESET}"
echo -e "  Broadcast Address: ${GREEN}${bcast_addr}${RESET}"
echo -e "  Usable Host Cap  : ${GREEN}${usable_hosts}${RESET}"

# ------------------------------------------------------------------------------
# 6. TEST 4: PING LATENCY TELEMETRY
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}${BLUE}[TEST 4] ICMP Round-Trip Latency Measurement${RESET}"
echo "----------------------------------------------------"

target_hosts=("127.0.0.1" "8.8.8.8" "1.1.1.1")

for target in "${target_hosts[@]}"; do
    echo -n "  Probing ${target}... "
    if latency=$(ping_latency "$target"); then
        echo -e "${GREEN}Latency: ${latency}${RESET}"
    else
        echo -e "${YELLOW}Probe unreachable / timed out${RESET}"
    fi
done

echo -e "\n${CYAN}====================================================${RESET}"
echo -e "${GREEN}${BOLD}ALL LIBRARY INTEGRATION TESTS EXECUTED SUCCESSFULLY${RESET}"
echo -e "${CYAN}====================================================${RESET}"
```

```bash
#!/usr/bin/env bash
check_server_status() {
    local host="${1:-}"
    [[ -n "$host" ]] || return 2
    if ping -c 1 -W 2 "$host" &>/dev/null; then
        echo "[ONLINE] Host $host responded to ICMP echo"
        return 0
    else
        echo "[OFFLINE] Host $host is unreachable" >&2
        return 1
    fi
}
```

```bash
#!/usr/bin/env bash
math_square() {
    local num="${1:-0}"
    [[ "$num" =~ ^-?[0-9]+$ ]] || return 1
    printf '%d\n' "$(( num * num ))"
}

result=$(math_square 12)
echo "12 squared is: $result" # Outputs: 144
```

```bash
#!/usr/bin/env bash
source "./12_network_math_lib.sh"

test_ip="10.250.0.1"
if validate_ip "$test_ip"; then
    echo "Deployment target $test_ip passed IPv4 syntax verification"
else
    echo "ERROR: Invalid deployment target $test_ip" >&2
    exit 1
fi
```

```bash
#!/usr/bin/env bash
get_system_limits() {
    local -n max_files_ref=$1
    local -n max_procs_ref=$2

    max_files_ref=$(ulimit -n)
    max_procs_ref=$(ulimit -u)
}

open_files=0; processes=0
get_system_limits open_files processes
echo "Max Open Files: $open_files | Max User Processes: $processes"
```

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/12_network_math_lib.sh"

vpc_cidr_base="172.16.0.0"
vpc_prefix=20

net="" bcast="" hosts=0
calculate_subnet "$vpc_cidr_base" "$vpc_prefix" net bcast hosts

echo "VPC Subnet Plan:"
echo " -> Network ID : $net"
echo " -> Broadcast  : $bcast"
echo " -> Pod Capacity: $hosts allocatable IPs"
```

```bash
# ------------------------------------------------------------------------------
# BASH FUNCTION ARCHITECTURE CHEAT SHEET
# ------------------------------------------------------------------------------
# 1. POSIX Function Declaration
my_func() {
    local first_arg="${1:-}"     # Explicit local binding
    local -a array_args=("$@")    # Capture all arguments locally
    return 0                      # Status code: 0=Success, 1-255=Error
}

# 2. Data Return Approach A: Command Substitution
get_value() {
    printf '%s\n' "payload_data"
}
val=$(get_value)                  # Subshell captures stdout; no caller mutation

# 3. Data Return Approach B: Name References (Bash 4.3+)
get_multi_values() {
    local -n _out_a=$1
    local -n _out_b=$2
    _out_a="Alpha"
    _out_b="Beta"
}
varA="" varB=""
get_multi_values varA varB        # In-place caller mutation; zero subshell fork

# 4. Library Sourcing with Guard
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/my_lib.sh"
```

---

## Day 269 / 1000 — Day 13 / 30: CLI Argument Parsing with `getopts`
- **Date:** November 25, 2026 (Calendar: November 25, 2026 (Wednesday))

```text
                  Evolution of CLI Argument Parsing in Linux
                  
  Level 1: Hardcoded Positional Indices ($1, $2, $3)
  └── Strict order: ./deploy.sh production 8080 /etc/app.conf
  └── Omission of optional parameters breaks all subsequent index mappings.
  
  Level 2: External Binary (getopt)
  └── /usr/bin/getopt binary; supports long options (--help)
  └── Forks external process; highly non-portable across BSD/macOS/Linux.
  
  Level 3: Bash Builtin (getopts) [ENTERPRISE STANDARD]
  └── In-memory shell builtin (Zero process fork overhead).
  └── Strict POSIX compliance; reliable flag handling across all Unix environments.
```

```bash
ENVIRONMENT="$1"
PORT="$2"
CONFIG="$3"
```

```bash
while getopts "optstring" variable_name; do
    case "$variable_name" in
        # option dispatch
    esac
done
```

```text
                         Deconstructing the Optstring
                         
                              ": h v f: p: q"
                               │ │ │  │   │  │
    Silent Error Handling Mode ┘ │ │  │   │  └─ Standalone Flag (-q)
                 Standalone Flag ┘ │  │   └──── Requires Argument (-p <PORT>)
                   Standalone Flag ┘  └──────── Requires Argument (-f <FILE>)
```

```text
                         Tracking $OPTIND Traversal
                         
  Command: ./deploy.sh  -v   -p   8080   production
  Indices:     $0       $1   $2    $3        $4
  
  Initial state    : OPTIND = 1
  After parsing -v : OPTIND = 2 (Option: v)
  After parsing -p : OPTIND = 4 (Option: p, OPTARG = "8080", consumes $2 & $3)
  Loop terminates  : OPTIND = 4
```

```bash
# Slicing off processed options
shift $((OPTIND - 1))

# Now $1 is guaranteed to be the first non-option positional argument
TARGET_ENV="${1:-}"
```

```text
./script.sh: illegal option -- z
./script.sh: option requires an argument -- p
```

```bash
while getopts ":hvf:p:" opt; do
    case "$opt" in
        v) VERBOSE=true ;;
        p) PORT="$OPTARG" ;;
        :)
            # Colon branch triggers when a required argument is missing
            echo "ERROR: Option -${OPTARG} requires a valid argument." >&2
            exit 1
            ;;
        \?)
            # Question mark branch triggers on an unrecognized option
            echo "ERROR: Unknown option: -${OPTARG}" >&2
            exit 1
            ;;
    esac
done
```

```bash
for arg in "$@"; do
    if [[ "$arg" == "--help" ]]; then
        usage
        exit 0
    fi
done
```

```text
  [ START: 13_cli_arg_framework.sh ]
                  │
                  ▼
     Pre-scan for --help flag ──► YES ──► Display Help, Exit 0
                  │
                  ▼
       [ getopts ":hvf:p:q" ]
                  │
                  ├── -h  ──► Display Help, Exit 0
                  ├── -v  ──► Set VERBOSE=true
                  ├── -q  ──► Set QUIET=true
                  ├── -f  ──► Set CONFIG_FILE=$OPTARG
                  ├── -p  ──► Set PORT=$OPTARG
                  ├── :   ──► Missing Argument Error, Exit 1
                  └── \?  ──► Unknown Option Error, Exit 1
                  │
                  ▼
     Execute: shift $((OPTIND - 1))
                  │
                  ▼
     Positional Argument Ingestion: Verify $# == 1 (ENVIRONMENT)
                  │
                  ▼
     [ Defensive Input Validation & Mutex Engine ]
                  │
                  ├── Mutex: Are both -v and -q enabled? ──► YES: Error, Exit 1
                  ├── Regex: Is PORT strictly numeric?   ──► NO : Error, Exit 1
                  ├── Range: Is 1 <= PORT <= 65535?      ──► NO : Error, Exit 1
                  ├── Whitelist: Is ENVIRONMENT valid?   ──► NO : Error, Exit 1
                  └── File: Does CONFIG_FILE exist?      ──► NO : Error, Exit 1
                  │
                  ▼
     Execute Cloud Deployment & Telemetry Output (Exit 0)
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 13_cli_arg_framework.sh
# TRACK    : Mastering Shell Scripting & Automation — Day 13/30 (Week 10)
# JOURNEY  : Day 269 / 1000
# PURPOSE  : Enterprise CLI Argument Parsing Framework with getopts & Validation
# USAGE    : ./13_cli_arg_framework.sh [OPTIONS] ENVIRONMENT
# ==============================================================================

# Defensive strict mode
set -uo pipefail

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
# 2. DEFAULT STATE & CONFIGURATION
# ------------------------------------------------------------------------------
SCRIPT_NAME="${0##*/}"
VERBOSE=false
QUIET=false
CONFIG_FILE=""
PORT=8080
ENVIRONMENT=""

# ------------------------------------------------------------------------------
# 3. HELP & DOCUMENTATION MENU
# ------------------------------------------------------------------------------
usage() {
    echo -e "${BOLD}${CYAN}====================================================${RESET}"
    echo -e "${BOLD}${CYAN}          ENTERPRISE CLOUD DEPLOYMENT CLI           ${RESET}"
    echo -e "${BOLD}${CYAN}====================================================${RESET}"
    echo
    echo -e "${BOLD}Usage:${RESET}"
    echo "  ${SCRIPT_NAME} [OPTIONS] ENVIRONMENT"
    echo
    echo -e "${BOLD}Options:${RESET}"
    echo "  -h            Display this comprehensive help documentation and exit"
    echo "  -v            Enable verbose diagnostic telemetry (mutually exclusive with -q)"
    echo "  -q            Quiet mode: suppress normal output (mutually exclusive with -v)"
    echo "  -f FILE       Path to application configuration file (must exist and be readable)"
    echo "  -p PORT       Network listen port number (valid range: 1 - 65535, default: 8080)"
    echo "  --help        Long option alternative for help documentation"
    echo
    echo -e "${BOLD}Positional Arguments:${RESET}"
    echo "  ENVIRONMENT   Deployment tier: dev | development | staging | production"
    echo
    echo -e "${BOLD}Examples:${RESET}"
    echo "  ${SCRIPT_NAME} -h"
    echo "  ${SCRIPT_NAME} -v production"
    echo "  ${SCRIPT_NAME} -q -p 9000 staging"
    echo "  ${SCRIPT_NAME} -f app.conf -p 8443 dev"
    echo "  ${SCRIPT_NAME} -v -f prod.conf -p 443 production"
    echo
    echo -e "${BOLD}Exit Codes:${RESET}"
    echo "  0 : Success / Clean execution (or help displayed)"
    echo "  1 : CLI option parsing failure, invalid argument, or validation error"
    echo
    echo -e "${BOLD}${CYAN}====================================================${RESET}"
}

# ------------------------------------------------------------------------------
# 4. LOGGING HELPERS
# ------------------------------------------------------------------------------
log_info() {
    if [[ "$VERBOSE" == true && "$QUIET" == false ]]; then
        echo -e "${CYAN}[INFO]${RESET} $*"
    fi
}

log_error() {
    echo -e "${RED}[ERROR]${RESET} $*" >&2
}

# ------------------------------------------------------------------------------
# 5. PRE-PARSING SCAN (Long Option Support for --help)
# ------------------------------------------------------------------------------
for arg in "$@"; do
    if [[ "$arg" == "--help" ]]; then
        usage
        exit 0
    fi
done

# ------------------------------------------------------------------------------
# 6. CLI OPTION PARSING VIA GETOPTS
# ------------------------------------------------------------------------------
# Leading colon enables silent error handling mode
while getopts ":hvf:p:q" opt; do
    case "$opt" in
        h)
            usage
            exit 0
            ;;
        v)
            VERBOSE=true
            ;;
        q)
            QUIET=true
            ;;
        f)
            CONFIG_FILE="$OPTARG"
            ;;
        p)
            PORT="$OPTARG"
            ;;
        :)
            log_error "Option -${OPTARG} requires a non-empty argument."
            usage >&2
            exit 1
            ;;
        \?)
            log_error "Unrecognized option: -${OPTARG}"
            usage >&2
            exit 1
            ;;
    esac
done

# ------------------------------------------------------------------------------
# 7. REMOVE PARSED OPTIONS FROM POSITIONAL PARAMETERS
# ------------------------------------------------------------------------------
shift $((OPTIND - 1))

# ------------------------------------------------------------------------------
# 8. POSITIONAL ARGUMENT INGESTION
# ------------------------------------------------------------------------------
if [[ $# -ne 1 ]]; then
    log_error "Exactly one target ENVIRONMENT argument is required (received: $#)."
    usage >&2
    exit 1
fi

ENVIRONMENT="$1"

# ------------------------------------------------------------------------------
# 9. DEFENSIVE INPUT VALIDATION & MUTEX GUARDS
# ------------------------------------------------------------------------------
# Mutex Guard: Verbose (-v) and Quiet (-q) cannot be simultaneously enabled
if [[ "$VERBOSE" == true && "$QUIET" == true ]]; then
    log_error "Conflicting options: -v (verbose) and -q (quiet) are mutually exclusive."
    exit 1
fi

# Port Numeric Validation
if [[ ! "$PORT" =~ ^[0-9]+$ ]]; then
    log_error "Port must be a positive integer. Received: '$PORT'"
    exit 1
fi

# Port Range Validation (1 - 65535)
if (( PORT < 1 || PORT > 65535 )); then
    log_error "Port '$PORT' is outside the allowable TCP/UDP boundary (1 - 65535)."
    exit 1
fi

# Environment Whitelist Validation
case "$ENVIRONMENT" in
    dev|development|staging|production)
        ;;
    *)
        log_error "Invalid target environment '$ENVIRONMENT'. Allowed: dev | development | staging | production."
        exit 1
        ;;
esac

# Configuration File Existence & Readability Validation
if [[ -n "$CONFIG_FILE" ]]; then
    if [[ ! -f "$CONFIG_FILE" ]]; then
        log_error "Specified configuration file does not exist: '$CONFIG_FILE'"
        exit 1
    fi
    if [[ ! -r "$CONFIG_FILE" ]]; then
        log_error "Specified configuration file is not readable (check permissions): '$CONFIG_FILE'"
        exit 1
    fi
fi

# ------------------------------------------------------------------------------
# 10. EXECUTION ORCHESTRATION & SUMMARY
# ------------------------------------------------------------------------------
log_info "Initiating cloud deployment orchestrator"
log_info "Input validation checks passed successfully"

if [[ "$QUIET" == false ]]; then
    echo
    echo -e "${CYAN}====================================================${RESET}"
    echo -e "${BOLD}${CYAN}            DEPLOYMENT PLAN CONFIRMED               ${RESET}"
    echo -e "${CYAN}====================================================${RESET}"
    printf "%-22s : %b\n" "Target Environment" "${GREEN}${BOLD}${ENVIRONMENT}${RESET}"
    printf "%-22s : %d\n" "Application Port" "$PORT"
    printf "%-22s : %s\n" "Configuration Path" "${CONFIG_FILE:-Default (Internal Builtin)}"
    printf "%-22s : %s\n" "Verbose Telemetry" "$VERBOSE"
    printf "%-22s : %s\n" "Quiet Suppression" "$QUIET"
    echo -e "${CYAN}====================================================${RESET}"
    echo
    echo -e "${GREEN}${BOLD}CLI argument framework executed and validated successfully.${RESET}"
fi

log_info "Deployment pipeline ready to dispatch payloads to ${ENVIRONMENT}"

exit 0
```

```bash
# ------------------------------------------------------------------------------
# GETOPTS CLI PARSING CHEAT SHEET
# ------------------------------------------------------------------------------

# 1. Option String Syntax
"hvf:p:"     # Default loud mode: f and p require arguments
":hvf:p:"    # Silent mode: suppresses built-in errors, uses : and ? branches

# 2. Loop Template
while getopts ":hvf:p:" opt; do
    case "$opt" in
        h) usage; exit 0 ;;
        v) VERBOSE=true ;;
        f) CONFIG="$OPTARG" ;;
        p) PORT="$OPTARG" ;;
        :) echo "Error: -$OPTARG requires an argument" >&2; exit 1 ;;
        \?) echo "Error: Invalid option -$OPTARG" >&2; exit 1 ;;
    esac
done

# 3. Strip Processed Flags
shift $((OPTIND - 1))

# 4. Access Remaining Positional Arguments
TARGET="${1:-}"
```

---

## Day 270 / 1000 — Day 14 / 30: Week 10 Consolidation & Control Script
- **Date:** November 26, 2026 (Calendar: November 26, 2026 (Thursday))

```text
                           Week 10 Bash Mastery Matrix
                           
  ┌────────────────────────────────────────────────────────────────────────┐
  │ 1. MODERN CONDITIONALS (Day 8 / Day 264)                               │
  │    • Evolution: test -> [ ] -> [[ ]] -> (( ))                          │
  │    • Inode tests: -e, -f, -d, -s, -L (Broken symlink detection)        │
  │    • Operators: -z, -n, =~ (Regex), &&, ||                             │
  ├────────────────────────────────────────────────────────────────────────┤
  │ 2. ADVANCED BRANCHING & CASE (Day 9 / Day 265)                         │
  │    • Direct exit-code evaluation: 'if command; then' (No $? trap)      │
  │    • The Ternary Fallacy: cmd1 && cmd2 || cmd3 failure modes           │
  │    • Declarative pattern matching: case with shell glob wildcards      │
  │    • Advanced fallthrough operators: ;; (break), ;&, and ;;&           │
  ├────────────────────────────────────────────────────────────────────────┤
  │ 3. LOOPS & SAFE ITERATION (Day 10 / Day 266)                           │
  │    • C-style loops: for (( i=0; i<N; i++ ))                            │
  │    • Array expansion safety: "${array[@]}" (Prevents word splitting)   │
  │    • Filesystem globbing safeguards: shopt -s nullglob (No $(ls))      │
  │    • Event loops: while vs until with break and continue               │
  │    • Resilient polling: Exponential Backoff with Ceiling Caps          │
  ├────────────────────────────────────────────────────────────────────────┤
  │ 4. STREAM PROCESSING & FILE DESCRIPTORS (Day 11 / Day 267)             │
  │    • Standard streams: stdin (0), stdout (1), stderr (2)               │
  │    • The definitive read idiom: while IFS= read -r line || [[ -n $l ]] │
  │    • Pipeline Subshell Trap & Scope Erasure resolution                 │
  │    • Process substitution: < <(command)                                │
  │    • Custom file descriptors: exec 3>&1, exec 4< file, exec 3>&-       │
  ├────────────────────────────────────────────────────────────────────────┤
  │ 5. FUNCTIONS & SCOPING PROTOCOLS (Day 12 / Day 268)                    │
  │    • Global namespace protection via 'local' keyword                   │
  │    • Bash Dynamic Scoping mechanics down the call stack                │
  │    • Return protocols: exit codes (0-255) vs modulo-256 truncation     │
  │    • Data emission: Command Substitution $() vs Name References -n     │
  │    • Modular library inclusion via 'source'                            │
  ├────────────────────────────────────────────────────────────────────────┤
  │ 6. CLI ARGUMENT PARSING (Day 13 / Day 269)                             │
  │    • POSIX getopts engine: optstrings, flags, and colons (f:)          │
  │    • Internal state pointers: $OPTARG and $OPTIND                      │
  │    • Positional slicing: shift $((OPTIND - 1))                         │
  │    • Silent error handling mode via leading colon (:hvf:p:)            │
  │    • Mutual exclusion (Mutex) validation and HereDoc help menus        │
  └────────────────────────────────────────────────────────────────────────┘
```

```text
                       Daemon Process Lifecycle Pipeline
                       
    [ Start Command ]
           │
           ▼
    Check PID File ──► Is PID alive? (kill -0) ──► YES: Error "Already Running"
           │                                          └── NO : Remove stale PID file
           ▼
    Launch daemon: nohup python3 -m http.server $PORT > log 2>&1 &
           │
           ▼
    Capture background PID: SERVICE_PID=$!
    Save PID to state directory: echo "$SERVICE_PID" > "$PID_FILE"
           │
           ▼
    Sleep 1s & Verify viability: kill -0 "$SERVICE_PID"
           ├── SUCCESS: Report running state with PID
           └── FAILURE: Read tail of log file, remove PID file, exit 1
```

```text
                        3-Tier Verification Model
                        
  Tier 1: Process Verification (OS Level)
  └── Command: kill -0 "$PID"
  └── Answers: Is the process scheduled in the kernel process table?
  
  Tier 2: Port & Socket Verification (Transport Level)
  └── Command: ss -ltnp | grep ":$PORT"
  └── Answers: Has the daemon successfully bound its listening socket?
  
  Tier 3: Application Health Verification (Application Layer)
  └── Command: curl -fsS --max-time "$TIMEOUT" "http://127.0.0.1:$PORT/"
  └── Answers: Is the application accepting requests and returning HTTP 200 OK?
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 14_service_ctl.sh
# TRACK    : Mastering Shell Scripting & Automation — Day 14/30 (Week 10 Capstone)
# JOURNEY  : Day 270 / 1000
# PURPOSE  : Enterprise Microservice Process Lifecycle Controller & Health Auditor
# USAGE    : ./14_service_ctl.sh <COMMAND> [OPTIONS]
# ==============================================================================

# Defensive strict mode
set -uo pipefail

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
# 2. DEFAULT STATE & CONFIGURATION
# ------------------------------------------------------------------------------
SCRIPT_NAME="${0##*/}"
SERVICE_NAME="auth-service"
ENVIRONMENT="dev"
PORT=8001
TIMEOUT=10
VERBOSE=false

# Resolve state storage directory
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/service-ctl"

# Detect Python interpreter
if command -v python3 &>/dev/null; then
    PYTHON_BIN="python3"
elif command -v python &>/dev/null; then
    PYTHON_BIN="python"
else
    PYTHON_BIN=""
fi

# ------------------------------------------------------------------------------
# 3. LOGGING FUNCTIONS
# ------------------------------------------------------------------------------
log() {
    echo -e "${CYAN}[INFO]${RESET} $(date '+%Y-%m-%d %H:%M:%S') - $*"
}

debug() {
    if [[ "$VERBOSE" == true ]]; then
        echo -e "${BLUE}[DEBUG]${RESET} $(date '+%Y-%m-%d %H:%M:%S') - $*"
    fi
}

warn() {
    echo -e "${YELLOW}[WARN]${RESET} $(date '+%Y-%m-%d %H:%M:%S') - $*" >&2
}

error() {
    echo -e "${RED}[ERROR]${RESET} $(date '+%Y-%m-%d %H:%M:%S') - $*" >&2
}

# ------------------------------------------------------------------------------
# 4. HELP & USAGE DOCUMENTATION
# ------------------------------------------------------------------------------
usage() {
    echo -e "${BOLD}${CYAN}====================================================${RESET}"
    echo -e "${BOLD}${CYAN}       MICROSERVICE PROCESS CONTROLLER v1.0         ${RESET}"
    echo -e "${BOLD}${CYAN}====================================================${RESET}"
    echo
    echo -e "${BOLD}Usage:${RESET}"
    echo "  ${SCRIPT_NAME} <COMMAND> [OPTIONS]"
    echo
    echo -e "${BOLD}Primary Commands:${RESET}"
    echo "  start       Start the background service daemon"
    echo "  stop        Gracefully terminate the running service (SIGTERM)"
    echo "  restart     Stop and restart the service"
    echo "  status      Verify if the service process is currently active"
    echo "  health      Perform an HTTP endpoint health check (HTTP probe)"
    echo
    echo -e "${BOLD}Options:${RESET}"
    echo "  -e ENV      Deployment environment: dev | staging | prod (default: dev)"
    echo "  -p PORT     Network listening port: 1 - 65535 (default: 8001)"
    echo "  -t SECONDS  Graceful shutdown / probe timeout: >= 1 (default: 10)"
    echo "  -v          Enable verbose debug telemetry"
    echo "  -h, --help  Display this documentation and exit"
    echo
    echo -e "${BOLD}Examples:${RESET}"
    echo "  ${SCRIPT_NAME} start -e dev -p 8001 -v"
    echo "  ${SCRIPT_NAME} status -p 8001"
    echo "  ${SCRIPT_NAME} health -p 8001 -t 5"
    echo "  ${SCRIPT_NAME} restart -e staging -p 8001 -t 15"
    echo "  ${SCRIPT_NAME} stop -p 8001"
    echo
    echo -e "${BOLD}Exit Codes:${RESET}"
    echo "  0 : Success / Service operational / Command completed"
    echo "  1 : Operational failure / Unhealthy service / Process not running"
    echo "  2 : Invalid CLI arguments or syntax error"
    echo
    echo -e "${BOLD}${CYAN}====================================================${RESET}"
}

# ------------------------------------------------------------------------------
# 5. PRE-PARSING & COMMAND EXTRACTION
# ------------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
    error "Missing required command."
    usage >&2
    exit 2
fi

# Pre-scan for help
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage
        exit 0
    fi
done

COMMAND="$1"
shift

# Validate primary command
case "$COMMAND" in
    start|stop|restart|status|health)
        ;;
    *)
        error "Unknown command: '$COMMAND'"
        usage >&2
        exit 2
        ;;
esac

# ------------------------------------------------------------------------------
# 6. OPTION PARSING VIA GETOPTS
# ------------------------------------------------------------------------------
while getopts ":e:p:t:vh" opt; do
    case "$opt" in
        e)
            ENVIRONMENT="$OPTARG"
            ;;
        p)
            PORT="$OPTARG"
            ;;
        t)
            TIMEOUT="$OPTARG"
            ;;
        v)
            VERBOSE=true
            ;;
        h)
            usage
            exit 0
            ;;
        :)
            error "Option -${OPTARG} requires a valid argument."
            exit 2
            ;;
        \?)
            error "Unrecognized option: -${OPTARG}"
            exit 2
            ;;
    esac
done

shift $((OPTIND - 1))

# Reject any unexpected leftover positional parameters
if [[ $# -gt 0 ]]; then
    error "Unexpected trailing arguments: $*"
    usage >&2
    exit 2
fi

# ------------------------------------------------------------------------------
# 7. DEFENSIVE INPUT VALIDATION
# ------------------------------------------------------------------------------
# Normalize environment
ENVIRONMENT="${ENVIRONMENT,,}"
case "$ENVIRONMENT" in
    dev|staging|prod)
        ;;
    *)
        error "Invalid environment '$ENVIRONMENT'. Allowed values: dev | staging | prod"
        exit 2
        ;;
esac

# Validate port
if [[ ! "$PORT" =~ ^[0-9]+$ ]]; then
    error "Port must be an integer. Received: '$PORT'"
    exit 2
fi

if (( PORT < 1 || PORT > 65535 )); then
    error "Port '$PORT' is out of range (1 - 65535)."
    exit 2
fi

# Validate timeout
if [[ ! "$TIMEOUT" =~ ^[0-9]+$ ]] || (( TIMEOUT < 1 )); then
    error "Timeout must be a positive integer >= 1. Received: '$TIMEOUT'"
    exit 2
fi

# ------------------------------------------------------------------------------
# 8. STATE DIRECTORY & FILE TARGETS
# ------------------------------------------------------------------------------
mkdir -p "$STATE_DIR"
PID_FILE="$STATE_DIR/${SERVICE_NAME}-${ENVIRONMENT}-${PORT}.pid"
LOG_FILE="$STATE_DIR/${SERVICE_NAME}-${ENVIRONMENT}-${PORT}.log"

debug "Configuration established:"
debug "  Command      : $COMMAND"
debug "  Service      : $SERVICE_NAME"
debug "  Environment  : $ENVIRONMENT"
debug "  Port         : $PORT"
debug "  Timeout      : ${TIMEOUT}s"
debug "  State Dir    : $STATE_DIR"
debug "  PID File     : $PID_FILE"
debug "  Log File     : $LOG_FILE"

# ------------------------------------------------------------------------------
# 9. SERVICE LIFECYCLE MANAGEMENT FUNCTIONS
# ------------------------------------------------------------------------------

# Start the background microservice
start_service() {
    # Check if a PID file already exists
    if [[ -f "$PID_FILE" ]]; then
        local existing_pid
        existing_pid=$(<"$PID_FILE")

        if [[ "$existing_pid" =~ ^[0-9]+$ ]] && kill -0 "$existing_pid" 2>/dev/null; then
            error "Service is already running with PID ${existing_pid} on port ${PORT}."
            return 1
        fi

        warn "Removing stale PID file: $PID_FILE (Previous PID: ${existing_pid:-unknown})"
        rm -f "$PID_FILE"
    fi

    # Verify Python runtime availability
    if [[ -z "$PYTHON_BIN" ]]; then
        error "Python runtime (python3 or python) not found in PATH."
        return 1
    fi

    log "Starting ${SERVICE_NAME} on port ${PORT} (${ENVIRONMENT})..."
    debug "Executing command: nohup $PYTHON_BIN -m http.server $PORT --bind 127.0.0.1 > '$LOG_FILE' 2>&1 &"

    # Launch service in background, decoupled from terminal
    nohup "$PYTHON_BIN" -m http.server "$PORT" --bind 127.0.0.1 > "$LOG_FILE" 2>&1 &
    local service_pid=$!

    echo "$service_pid" > "$PID_FILE"
    debug "Saved PID $service_pid to $PID_FILE"

    # Allow 1 second for initialization and probe viability
    sleep 1

    if kill -0 "$service_pid" 2>/dev/null; then
        echo -e "${GREEN}${BOLD}[SUCCESS] ${SERVICE_NAME} started successfully with PID ${service_pid}.${RESET}"
        log "Listening on http://127.0.0.1:${PORT}/ (Log: ${LOG_FILE})"
        return 0
    else
        error "Service process terminated immediately after start."
        if [[ -s "$LOG_FILE" ]]; then
            error "Last log output:"
            tail -n 5 "$LOG_FILE" >&2
        fi
        rm -f "$PID_FILE"
        return 1
    fi
}

# Gracefully terminate the service process
stop_service() {
    if [[ ! -f "$PID_FILE" ]]; then
        warn "PID file not found at: ${PID_FILE}"
        echo -e "${YELLOW}[STOPPED] Service is not running.${RESET}"
        return 0
    fi

    local service_pid
    service_pid=$(<"$PID_FILE")

    if [[ ! "$service_pid" =~ ^[0-9]+$ ]]; then
        error "Invalid or corrupted PID file content: '${service_pid}'"
        rm -f "$PID_FILE"
        return 1
    fi

    # Check if process is actually running
    if ! kill -0 "$service_pid" 2>/dev/null; then
        warn "Stale PID file detected. Process ${service_pid} is no longer running."
        rm -f "$PID_FILE"
        echo -e "${YELLOW}[STOPPED] Service is not running.${RESET}"
        return 0
    fi

    log "Sending SIGTERM to process PID ${service_pid}..."
    kill -15 "$service_pid" 2>/dev/null || true

    # Poll for graceful shutdown up to TIMEOUT seconds
    local elapsed=0
    while (( elapsed < TIMEOUT )); do
        if ! kill -0 "$service_pid" 2>/dev/null; then
            rm -f "$PID_FILE"
            echo -e "${GREEN}${BOLD}[SUCCESS] Service PID ${service_pid} stopped gracefully after ${elapsed}s.${RESET}"
            return 0
        fi
        debug "Waiting for PID ${service_pid} to shut down (${elapsed}/${TIMEOUT}s)..."
        sleep 1
        ((elapsed += 1))
    done

    # Timeout reached: Escalate or report failure
    warn "Graceful shutdown timed out after ${TIMEOUT}s. Service still responsive."
    echo -e "${RED}[ERROR] Process ${service_pid} did not terminate within ${TIMEOUT} seconds.${RESET}" >&2
    return 1
}

# Restart the service (Graceful Stop followed by Start)
restart_service() {
    log "Initiating service restart sequence..."
    stop_service || {
        error "Failed to stop running service cleanly. Aborting restart."
        return 1
    }
    sleep 1
    start_service
}

# Report running state of the service
status_service() {
    if [[ ! -f "$PID_FILE" ]]; then
        echo -e "${YELLOW}[STOPPED] Service is not running (No PID file).${RESET}"
        return 1
    fi

    local service_pid
    service_pid=$(<"$PID_FILE")

    if [[ "$service_pid" =~ ^[0-9]+$ ]] && kill -0 "$service_pid" 2>/dev/null; then
        echo -e "${GREEN}${BOLD}[RUNNING]${RESET} ${SERVICE_NAME} active | PID: ${service_pid} | Port: ${PORT} | Env: ${ENVIRONMENT}"
        return 0
    else
        echo -e "${RED}[STOPPED] Stale PID file detected (${service_pid} not alive).${RESET}"
        rm -f "$PID_FILE"
        return 1
    fi
}

# Perform HTTP application health check probe
health_check() {
    # Check if process is running first
    if [[ ! -f "$PID_FILE" ]]; then
        echo -e "${RED}[UNHEALTHY] Process is not running (PID file missing).${RESET}" >&2
        return 1
    fi

    local service_pid
    service_pid=$(<"$PID_FILE")
    if ! kill -0 "$service_pid" 2>/dev/null; then
        echo -e "${RED}[UNHEALTHY] Process PID ${service_pid} is dead.${RESET}" >&2
        rm -f "$PID_FILE"
        return 1
    fi

    local endpoint="http://127.0.0.1:${PORT}/"
    log "Probing service health endpoint: ${endpoint} (Timeout: ${TIMEOUT}s)..."

    # Probe HTTP endpoint
    if curl -fsS --connect-timeout 2 --max-time "$TIMEOUT" "$endpoint" -o /dev/null 2>/dev/null; then
        echo -e "${GREEN}${BOLD}[HEALTHY] Service on port ${PORT} responded with HTTP 200 OK.${RESET}"
        return 0
    else
        echo -e "${RED}${BOLD}[UNHEALTHY] Service on port ${PORT} failed health check (Connection refused or timed out).${RESET}" >&2
        return 1
    fi
}

# ------------------------------------------------------------------------------
# 10. COMMAND DISPATCHER
# ------------------------------------------------------------------------------
case "$COMMAND" in
    start)
        start_service
        ;;
    stop)
        stop_service
        ;;
    restart)
        restart_service
        ;;
    status)
        status_service
        ;;
    health)
        health_check
        ;;
esac
```

---

## Day 271 / 1000 — Day 15 / 30: Advanced grep & Regular Expressions
- **Date:** November 27, 2026 (Calendar: November 27, 2026 (Friday))

```text
                           The grep Pipeline Engine
                           
               [ Raw Text Stream / Inode Input ]
                               │
                               ▼
        ┌──────────────────────────────────────────────┐
        │ Regex Pattern Compilation (DFA / NFA Engine) │
        └──────────────────────┬───────────────────────┘
                               │
                Match Evaluator per Line
                               │
              ┌────────────────┴────────────────┐
              ▼                                 ▼
      [ MATCH FOUND ]                   [ NO MATCH ]
              │                                 │
              ▼                                 ▼
    Emit line / token to stdout         Silently discard
    Set Exit Status = 0                 Set Exit Status = 1
```

```text
                    Regex Flavor Complexity Hierarchy
                    
  BRE (Basic)                ERE (Extended)               PCRE (Perl-Compatible)
  grep "pat"                 grep -E "pat"                grep -P "pat"
  ──────────────────────────────────────────────────────────────────────────────
  • Default POSIX standard   • Modern POSIX standard      • Perl regular expressions
  • Metacharacters require   • Clean metacharacters       • Advanced tokens: \d, \w
    backslashes: \+, \?, \|    +, ?, |, (), {}              lookarounds (?=...), (?!...)
  • Harder to read           • Highly portable & clean    • Not universally available
```

```text
                        Contextual Window Mechanics
                        
        Line 40: Accepted password for dev from 10.0.0.5  ▲
        Line 41: pam_unix(sshd:session): session opened    │  -B 2 (Before)
        ─────────────────────────────────────────────────  ┴
  ──►   Line 42: Failed password for root from 203.0.113.10  [MATCH]
        ─────────────────────────────────────────────────  ┬
        Line 43: Connection closed by 203.0.113.10 port 22 │  -A 2 (After)
        Line 44: pam_unix(sshd:auth): check pass; user unk ▲
        
        Using: grep -C 2 "Failed password for root" auth.log
```

```bash
grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' auth.log
```

```text
                  Threat Intelligence Pipeline Architecture
                  
    [ auth.log ]
         │
         ▼
    grep -E "Failed password|Invalid user"    ──► Isolate security failure events
         │
         ▼
    grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}'   ──► Extract pure IP address tokens
         │
         ▼
    sort                                      ──► Group identical IPs consecutively
         │
         ▼
    uniq -c                                   ──► Deduplicate and prefix occurrence count
         │
         ▼
    sort -nr                                  ──► Rank numerically descending (Top attackers)
```

```bash
grep -E "Failed password|Invalid user" /var/log/auth.log | \
grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' | \
sort | \
uniq -c | \
sort -nr | \
head -n 10
```

```text
Nov 27 10:01:22 server sshd: Failed password for root from 203.0.113.10 port 22 ssh2
Nov 27 10:02:15 server sshd: Accepted password for admin from 192.0.2.50 port 22 ssh2
Nov 27 10:03:40 server sshd: Invalid user guest from 203.0.113.10 port 22
Nov 27 10:04:12 server sshd: Failed password for root from 203.0.113.10 port 22 ssh2
Nov 27 10:05:01 server sshd: Failed password for ubuntu from 198.51.100.25 port 22 ssh2
Nov 27 10:06:15 server sshd: Invalid user test from 198.51.100.25 port 22
Nov 27 10:07:20 server sshd: Failed password for root from 203.0.113.10 port 22 ssh2
Nov 27 10:08:00 server sshd: Accepted publickey for ubuntu from 192.0.2.50 port 22 ssh2
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 15_security_audit_grep.sh
# TRACK    : Linux & Shell Scripting — Day 15/30 (Week 11 Kickoff)
# JOURNEY  : Day 271 / 1000
# PURPOSE  : Advanced grep, Regex & SSH Authentication Security Log Auditor
# USAGE    : ./15_security_audit_grep.sh [custom_auth_log]
# ==============================================================================

# Defensive strict mode
set -uo pipefail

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
# 2. RESOLVE LOG SOURCE & TEMPORARY STAGING
# ------------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_NAME="${0##*/}"

show_help() {
    cat << EOF
Usage: ${SCRIPT_NAME} [LOG_FILE]

Security Log Auditing Utility using Advanced grep and Regular Expressions.

Arguments:
  LOG_FILE               Path to authentication log file (optional)

If no LOG_FILE is specified, the script automatically searches for:
  1. Local sample_auth.log in script directory
  2. /var/log/auth.log (Debian/Ubuntu)
  3. /var/log/secure (RHEL/CentOS/Rocky/Alma)
  4. Systemd journal via journalctl

Exit Codes:
  0 : Audit completed with low or normal findings
  1 : Security warning: High volume of failed authentication events detected
  2 : Missing or unreadable authentication logs
EOF
}

if [[ $# -ge 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
    show_help
    exit 0
fi

# Create a secure temporary file for normalized log analysis
TEMP_LOG=$(mktemp)
cleanup() {
    rm -f "$TEMP_LOG"
}
trap cleanup EXIT

# Determine log source
INPUT_ARG="${1:-}"

if [[ -n "$INPUT_ARG" ]]; then
    if [[ -r "$INPUT_ARG" ]]; then
        cp "$INPUT_ARG" "$TEMP_LOG"
        LOG_SOURCE="$INPUT_ARG"
    else
        echo -e "${RED}[ERROR] Specified log file not readable: ${INPUT_ARG}${RESET}" >&2
        exit 2
    fi
elif [[ -r "${SCRIPT_DIR}/sample_auth.log" ]]; then
    cp "${SCRIPT_DIR}/sample_auth.log" "$TEMP_LOG"
    LOG_SOURCE="${SCRIPT_DIR}/sample_auth.log (Local Sample)"
elif [[ -r "sample_auth.log" ]]; then
    cp "sample_auth.log" "$TEMP_LOG"
    LOG_SOURCE="sample_auth.log (Current Directory)"
elif [[ -r "/var/log/auth.log" ]]; then
    cp "/var/log/auth.log" "$TEMP_LOG"
    LOG_SOURCE="/var/log/auth.log (System Log)"
elif [[ -r "/var/log/secure" ]]; then
    cp "/var/log/secure" "$TEMP_LOG"
    LOG_SOURCE="/var/log/secure (System Log)"
elif command -v journalctl &>/dev/null; then
    if journalctl -u ssh -u sshd --no-pager -o cat > "$TEMP_LOG" 2>/dev/null; then
        LOG_SOURCE="systemd journal (ssh/sshd)"
    else
        echo -e "${RED}[ERROR] journalctl present but cannot read ssh logs (check permissions).${RESET}" >&2
        exit 2
    fi
else
    echo -e "${RED}[ERROR] No readable authentication logs found on system.${RESET}" >&2
    echo "Provide a target log path: ./${SCRIPT_NAME} <path_to_auth.log>" >&2
    exit 2
fi

# ------------------------------------------------------------------------------
# 3. HEADER & AUDIT INITIATION
# ------------------------------------------------------------------------------
echo -e "${CYAN}====================================================${RESET}"
echo -e "${BOLD}${CYAN}         SSH SECURITY LOG AUDITOR v1.0              ${RESET}"
echo -e "${CYAN}====================================================${RESET}"
echo -e "Log Source : ${GREEN}${LOG_SOURCE}${RESET}"
echo -e "Analyzed At: $(date '+%Y-%m-%d %H:%M:%S')"
echo -e "${CYAN}----------------------------------------------------${RESET}"

# ------------------------------------------------------------------------------
# 4. FAILED AUTHENTICATION DETECTION
# ------------------------------------------------------------------------------
echo
echo -e "${BOLD}${BLUE}========== FAILED AUTHENTICATION EVENTS ============${RESET}"

# Display matching lines with line numbers
grep -nE "Failed password|authentication failure" "$TEMP_LOG" || true

FAILED_COUNT=$(grep -cE "Failed password|authentication failure" "$TEMP_LOG" || true)

echo -e "----------------------------------------------------"
echo -e "Total Failed Authentication Events: ${BOLD}${RED}${FAILED_COUNT}${RESET}"

# ------------------------------------------------------------------------------
# 5. INVALID USER DETECTION
# ------------------------------------------------------------------------------
echo
echo -e "${BOLD}${BLUE}============== INVALID USER EVENTS =================${RESET}"

grep -nE "Invalid user" "$TEMP_LOG" || true

INVALID_COUNT=$(grep -cE "Invalid user" "$TEMP_LOG" || true)

echo -e "----------------------------------------------------"
echo -e "Total Invalid User Account Events : ${BOLD}${YELLOW}${INVALID_COUNT}${RESET}"

# ------------------------------------------------------------------------------
# 6. SOURCE IP EXTRACTION & FREQUENCY DISTRIBUTION
# ------------------------------------------------------------------------------
echo
echo -e "${BOLD}${BLUE}=========== ATTACKING SOURCE IP RANKING ============${RESET}"
printf "%-10s %-20s\n" "ATTEMPTS" "IP ADDRESS"
echo "----------------------------------------------------"

# Pipeline:
# 1. Filter lines with failed or invalid user events
# 2. Extract only IPv4 address strings using -oE
# 3. Sort identical IP addresses together
# 4. Count repetitions via uniq -c
# 5. Sort numerically in descending order
grep -E "Failed password|Invalid user|authentication failure" "$TEMP_LOG" | \
grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' | \
sort | \
uniq -c | \
sort -nr || true

# Count distinct unique attacking IPs
UNIQUE_IPS=$(grep -E "Failed password|Invalid user|authentication failure" "$TEMP_LOG" | \
grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' | sort -u | wc -l | tr -d ' ')

# ------------------------------------------------------------------------------
# 7. SUCCESSFUL AUTHENTICATIONS (BASELINE COMPARISON)
# ------------------------------------------------------------------------------
echo
echo -e "${BOLD}${BLUE}========== SUCCESSFUL AUTHENTICATIONS ==============${RESET}"

grep -nE "Accepted password|Accepted publickey" "$TEMP_LOG" || true

ACCEPTED_COUNT=$(grep -cE "Accepted password|Accepted publickey" "$TEMP_LOG" || true)

echo -e "----------------------------------------------------"
echo -e "Total Authorized Logins           : ${BOLD}${GREEN}${ACCEPTED_COUNT}${RESET}"

# ------------------------------------------------------------------------------
# 8. FINAL SECURITY AUDIT SUMMARY & THRESHOLD EVALUATION
# ------------------------------------------------------------------------------
echo
echo -e "${CYAN}====================================================${RESET}"
echo -e "${BOLD}${CYAN}               SECURITY AUDIT SUMMARY               ${RESET}"
echo -e "${CYAN}====================================================${RESET}"
printf "%-32s : %d\n" "Total Failed Auth Events" "$FAILED_COUNT"
printf "%-32s : %d\n" "Total Invalid User Attempts" "$INVALID_COUNT"
printf "%-32s : %d\n" "Distinct Suspicious Source IPs" "$UNIQUE_IPS"
printf "%-32s : %d\n" "Total Authorized Logins" "$ACCEPTED_COUNT"
echo -e "${CYAN}----------------------------------------------------${RESET}"

# Alert threshold: >= 5 failed attempts warrants security alert
if (( FAILED_COUNT >= 5 )); then
    echo -e "${RED}${BOLD}[ALERT] HIGH THREAT DETECTED: ${FAILED_COUNT} failed attempts exceed threshold (>= 5).${RESET}"
    echo -e "${YELLOW}Recommendation: Review top offending IPs and update firewall / fail2ban rules.${RESET}"
    echo -e "${CYAN}====================================================${RESET}"
    exit 1
else
    echo -e "${GREEN}${BOLD}[STATUS] NORMAL: Failed authentication count is within acceptable threshold (< 5).${RESET}"
    echo -e "${CYAN}====================================================${RESET}"
    exit 0
fi
```

```bash
grep -E "Accepted password|Accepted publickey" sample_auth.log
```

```text
Nov 27 10:02:15 server sshd: Accepted password for admin from 192.0.2.50 port 22 ssh2
Nov 27 10:08:00 server sshd: Accepted publickey for ubuntu from 192.0.2.50 port 22 ssh2
```

```bash
grep -v "Failed" sample_auth.log
```

```bash
grep -oE 'Invalid user [^ ]+' sample_auth.log | awk '{print $3}'
```

```text
guest
test
```

```bash
grep -cE "Failed password|Invalid user" sample_auth.log
```

```bash
grep -C 1 -E "Invalid user test" sample_auth.log
```

```text
Nov 27 10:05:01 server sshd: Failed password for ubuntu from 198.51.100.25 port 22 ssh2
Nov 27 10:06:15 server sshd: Invalid user test from 198.51.100.25 port 22
Nov 27 10:07:20 server sshd: Failed password for root from 203.0.113.10 port 22 ssh2
```

```bash
# ------------------------------------------------------------------------------
# GREP & REGEX CHEAT SHEET
# ------------------------------------------------------------------------------
grep -E "pattern1|pattern2" file.log    # ERE Alternation (OR)
grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' # Extract IPv4 addresses
grep -v "pattern" file.log              # Invert match (exclude lines)
grep -c "pattern" file.log              # Count matching lines
grep -n "pattern" file.log              # Display line numbers
grep -q "pattern" file.log              # Quiet mode (exit status check)
grep -i "pattern" file.log              # Case-insensitive search
grep -F "literal_string" file.log       # Ultra-fast fixed-string search
grep -w "word" file.log                 # Whole-word boundary match
grep -C 3 "pattern" file.log            # 3 lines of context (before & after)
grep -rn "pattern" /path/to/dir/        # Recursive search with line numbers

# Threat Intelligence Pipeline
grep -E "Failed|Invalid" auth.log | grep -oE '[0-9.]+' | sort | uniq -c | sort -nr
```

---

## Day 272 / 1000 — Day 16 / 30: Stream Editor (`sed`) Fundamentals
- **Date:** November 28, 2026 (Calendar: November 28, 2026 (Saturday))

```text
                           The sed Line Execution Cycle
                           
             [ Input Stream / File Inode ]
                           │
                           ▼ (Reads next line, strips newline \n)
               ┌───────────────────────┐
               │     PATTERN SPACE     │ <── Active working buffer
               └───────────┬───────────┘
                           │
             Execute Command Sequence (1 .. N)
             Addressing checks & transformations (s, d, p, c, etc.)
                           │
                           ▼
             Is '-n' (quiet mode) active?
                 ├── NO  ──> Emit Pattern Space to stdout (reappends \n)
                 └── YES ──> Do not print (unless explicit 'p' command triggered)
                           │
                           ▼
               Clear Pattern Space Buffer
                           │
                           ▼
               Fetch next line (Repeat until EOF)
```

```text
   ┌─────────────────────────────────────────────────────────────┐
   │                        MEMORY MODEL                         │
   │                                                             │
   │    ┌──────────────────┐               ┌──────────────────┐  │
   │    │  PATTERN SPACE   │ ──  h / H  ──>│    HOLD SPACE    │  │
   │    │  (Active Line)   │ <── g / G  ── │  (Saved Memory)  │  │
   │    └──────────────────┘               └──────────────────┘  │
   │             │          ▲             ▲                      │
   │             │          └────  x  ────┘                      │
   │             ▼                                               │
   │       Standard Output                                       │
   └─────────────────────────────────────────────────────────────┘
```

```text
Syntax:  [address]command  or  [address1,address2]command
```

```bash
# Print only lines containing the keyword 'ERROR'
sed -n '/ERROR/p' app.log

# Delete all lines containing 'DEBUG'
sed '/DEBUG/d' app.log

# Range matching: Execute substitution only between 'BEGIN' and 'END' markers
sed '/BEGIN_CERTIFICATE/,/END_CERTIFICATE/s/old/new/g' cert.pem
```

```bash
# Print alternate lines starting from line 1 (odd lines: 1, 3, 5, 7...)
sed -n '1~2p' hosts.txt

# Print alternate lines starting from line 2 (even lines: 2, 4, 6, 8...)
sed -n '2~2p' hosts.txt
```

```bash
# Delete all lines EXCEPT lines 1 through 10 (keeps lines 1-10)
sed '1,10!d' file.txt

# Print all lines EXCEPT those containing 'INFO'
sed -n '/INFO/!p' app.log
```

```bash
# 1. Basic first occurrence replacement
sed 's/localhost/127.0.0.1/' config.env

# 2. Global replacement (all instances per line)
sed 's/AWS/Amazon/g' cloud_matrix.txt

# 3. Case-insensitive global replacement
sed 's/linux/Ubuntu/gi' platform.info

# 4. Selective printing: Only emit lines where replacement occurred (requires -n)
sed -n 's/cluster-east/cluster-west/p' topology.conf

# 5. Selective writing: Save modified lines directly to audit output
sed -n 's/DEPRECATED/OBSOLETE/w migrated.log' services.list

# 6. Replace only the second occurrence on a line
sed 's/admin/superuser/2' access_control.csv
```

```bash
# Unreadable and prone to syntax errors
sed 's/\/var\/log\/httpd\//\/var\/log\/nginx\//g' webserver.conf
```

```bash
# Delimiter: '#' (Highly recommended for URLs and filesystem paths)
sed 's#/var/log/httpd/#/var/log/nginx/#g' webserver.conf
sed 's#http://#https://#g' api_endpoints.txt

# Delimiter: '|' (Clean for regexes and pipelines)
sed 's|old_directory|new_directory|g' paths.conf

# Delimiter: '@' (Ideal for email addresses or complex strings)
sed 's@dev@prod@g' cluster.yaml

# Delimiter: ':' (Common in configuration assignments)
sed 's:port=8080:port=443:g' service.env
```

```bash
sed -i 's/APP_PORT=3000/APP_PORT=8080/' /etc/app/app.conf
```

```text
               OS Mechanics of In-Place Modification (sed -i)
               
  1. Original File (Inode 104251) ───[ Read Stream ]───> sed Engine
                                                             │
  2. Temporary File (Inode 104899) <──[ Write Stream ]───────┘
                                                             │
  3. Backup Step: Inode 104251 renamed to app.conf.bak       │
                                                             ▼
  4. Atomic Rename: Inode 104899 renamed to app.conf (Replaces original inode)
```

```bash
if sed --version >/dev/null 2>&1; then
    # GNU sed
    sed -i -e 's/old/new/g' "$TARGET_FILE"
else
    # BSD / macOS sed
    sed -i '' -e 's/old/new/g' "$TARGET_FILE"
fi
```

```bash
# Strip full-line comments and comments with leading whitespace
sed '/^[[:space:]]*#/d' /etc/nginx/nginx.conf
```

```bash
# Strip empty lines (^$) and lines containing only tabs/spaces
sed '/^[[:space:]]*$/d' server.env
```

```bash
# Safely replace key value regardless of previous assignment
sed -i.bak 's/^APP_PORT=.*/APP_PORT=8080/' app.conf
sed -i.bak 's/^APP_ENV=.*/APP_ENV=production/' app.conf
```

```bash
# Convert all HTTP API endpoints to HTTPS
sed -i.bak 's#http://#https://#g' microservices.env
```

```bash
# Execute chained transformations cleanly using multiple -e flags
sed -i.bak \
    -e '/^[[:space:]]*#/d' \
    -e '/^[[:space:]]*$/d' \
    -e 's/^APP_PORT=.*/APP_PORT=8080/' \
    -e 's/^APP_ENV=.*/APP_ENV=production/' \
    -e 's#http://#https://#g' \
    app.conf
```

```bash
#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 16_config_sanitizer.sh
# TRACK    : Linux & Shell Scripting — Day 16/30 (Week 11)
# JOURNEY  : Day 272 / 1000
# PURPOSE  : Stream Editor (sed) Automated Configuration File Sanitizer
# USAGE    : ./16_config_sanitizer.sh <config-file>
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
# 2. USAGE & HELP DOCUMENTATION
# ------------------------------------------------------------------------------
usage() {
    cat << EOF
Usage: ${0##*/} [OPTIONS] <config-file>

Automated Configuration Sanitizer using Linux Stream Editor (sed).

Options:
  -h, --help       Display this help message and exit

Transformations Performed:
  1. Creates automatic backup copy (<config-file>.bak)
  2. Removes all full-line and indented comments (/^[[:space:]]*#/d)
  3. Strips blank and whitespace-only lines (/^[[:space:]]*$/d)
  4. Updates APP_PORT from 3000 to 8080 (s/^APP_PORT=.*/APP_PORT=8080/)
  5. Updates APP_ENV from development to production (s/^APP_ENV=.*/APP_ENV=production/)
  6. Normalizes HTTP endpoint URLs to HTTPS using custom delimiters (s#http://#https://#g)
  7. Trims any trailing whitespace from configuration keys

Exit Codes:
  0 : Sanitization completed successfully
  1 : Invalid arguments, missing file, or processing failure
EOF
}

# ------------------------------------------------------------------------------
# 3. ARGUMENT VALIDATION & FILE CHECKS
# ------------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
    usage
    exit 1
fi

if [[ "$1" == "-h" || "$1" == "--help" ]]; then
    usage
    exit 0
fi

if [[ $# -ne 1 ]]; then
    echo -e "${RED}[ERROR] Expected exactly 1 argument, but received $#${RESET}" >&2
    usage
    exit 1
fi

CONFIG_FILE="$1"

if [[ ! -e "$CONFIG_FILE" ]]; then
    echo -e "${RED}[ERROR] Target configuration file does not exist: ${CONFIG_FILE}${RESET}" >&2
    exit 1
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo -e "${RED}[ERROR] Target path is not a regular file: ${CONFIG_FILE}${RESET}" >&2
    exit 1
fi

if [[ ! -r "$CONFIG_FILE" || ! -w "$CONFIG_FILE" ]]; then
    echo -e "${RED}[ERROR] Insufficient read/write permissions for file: ${CONFIG_FILE}${RESET}" >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# 4. BACKUP CREATION
# ------------------------------------------------------------------------------
BACKUP_FILE="${CONFIG_FILE}.bak"

if ! cp -- "$CONFIG_FILE" "$BACKUP_FILE"; then
    echo -e "${RED}[ERROR] Failed to create backup file at ${BACKUP_FILE}${RESET}" >&2
    exit 1
fi

echo -e "${CYAN}====================================================${RESET}"
echo -e "${BOLD}${CYAN}      CONFIG FILE SANITIZER (SED AUTOMATION)        ${RESET}"
echo -e "${CYAN}====================================================${RESET}"
echo -e "${BLUE}[INFO]${RESET} Target file    : ${BOLD}${CONFIG_FILE}${RESET}"
echo -e "${BLUE}[INFO]${RESET} Backup created : ${GREEN}${BACKUP_FILE}${RESET}"

# Count initial lines
ORIGINAL_LINES=$(wc -l < "$CONFIG_FILE" | tr -d ' ')

# ------------------------------------------------------------------------------
# 5. STREAM TRANSFORMATION VIA SED
# ------------------------------------------------------------------------------
# Detect GNU sed vs BSD / macOS sed for portable in-place modification
SED_OPTS=(-i)
if ! sed --version >/dev/null 2>&1; then
    # BSD / macOS sed requires an argument to -i (empty string for no backup extension)
    SED_OPTS=(-i '')
fi

sed "${SED_OPTS[@]}" \
    -e '/^[[:space:]]*#/d' \
    -e '/^[[:space:]]*$/d' \
    -e 's/[[:space:]]\+$//' \
    -e 's/^APP_PORT=.*/APP_PORT=8080/' \
    -e 's/^APP_ENV=.*/APP_ENV=production/' \
    -e 's#http://#https://#g' \
    "$CONFIG_FILE"

# Count final lines
FINAL_LINES=$(wc -l < "$CONFIG_FILE" | tr -d ' ')
REMOVED_LINES=$(( ORIGINAL_LINES - FINAL_LINES ))

# ------------------------------------------------------------------------------
# 6. SANITIZATION AUDIT REPORT
# ------------------------------------------------------------------------------
echo
echo -e "${BOLD}${CYAN}========== SANITIZATION REPORT ==========${RESET}"
printf "%-18s : %s\n" "File" "$CONFIG_FILE"
printf "%-18s : %s\n" "Backup" "$BACKUP_FILE"
printf "%-18s : %d\n" "Original Lines" "$ORIGINAL_LINES"
printf "%-18s : %d\n" "Final Lines" "$FINAL_LINES"
printf "%-18s : %d\n" "Removed Lines" "$REMOVED_LINES"
printf "%-18s : %b\n" "Status" "${GREEN}${BOLD}SUCCESS${RESET}"
echo -e "${BOLD}${CYAN}=========================================${RESET}"

echo
echo -e "${BOLD}${BLUE}Sanitized Configuration Preview:${RESET}"
echo -e "${CYAN}-----------------------------------------${RESET}"
cat "$CONFIG_FILE"
echo -e "${CYAN}-----------------------------------------${RESET}"
```

```text
====================================================
      CONFIG FILE SANITIZER (SED AUTOMATION)        
====================================================
[INFO] Target file    : sample_app.conf
[INFO] Backup created : sample_app.conf.bak

========== SANITIZATION REPORT ==========
File               : sample_app.conf
Backup             : sample_app.conf.bak
Original Lines     : 14
Final Lines        : 7
Removed Lines      : 7
Status             : SUCCESS
=========================================

Sanitized Configuration Preview:
-----------------------------------------
APP_NAME=CloudMorph
APP_PORT=8080
APP_ENV=production
API_URL=https://api.example.com
METRICS_URL=https://metrics.internal.local:9090
DB_HOST=localhost
DB_PORT=5432
-----------------------------------------
```

```bash
sed -n '3,7p' input.txt
```

```bash
sed 's/Docker/Podman/g' deployment.yaml
```

```bash
sed '/DEBUG/d' app.log
```

```bash
sed 's#http://#https://#g' endpoints.txt
```

```bash
sed -n 's/AWS/Amazon/p' providers.txt
```

```bash
sed -i.bak 's/TIMEOUT=30/TIMEOUT=60/' app.conf
```

```bash
  # Wrap every IP address in square brackets
  sed -E 's/[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/\[&\]/g' log.txt
  
  # Prefix all numbers with USD currency symbol
  sed -E 's/[0-9]+/$\&/g' prices.txt
  ```

```bash
# ------------------------------------------------------------------------------
# SED FUNDAMENTALS CHEAT SHEET
# ------------------------------------------------------------------------------

# Basic Substitutions
sed 's/foo/bar/' file.txt              # Replace first match per line
sed 's/foo/bar/g' file.txt             # Replace all matches per line (global)
sed 's/foo/bar/gi' file.txt            # Case-insensitive global replacement
sed -n 's/foo/bar/p' file.txt          # Print only lines where replacement occurred
sed -n 's/foo/bar/w out.txt' file.txt  # Write replaced lines to out.txt

# Custom Delimiters (Preventing LTS)
sed 's#http://#https://#g' file.txt    # Delimiter '#'
sed 's|/var/log|/opt/log|g' file.txt   # Delimiter '|'
sed 's@dev@prod@g' file.txt            # Delimiter '@'

# Line Addressing & Deletion
sed -n '1p' file.txt                   # Print line 1 only
sed -n '3,7p' file.txt                 # Print lines 3 to 7
sed -n '$p' file.txt                   # Print last line
sed -n '1~2p' file.txt                 # Print odd lines (GNU extension)
sed '/pattern/d' file.txt              # Delete lines matching pattern
sed '1,5d' file.txt                    # Delete lines 1 through 5
sed '/^[[:space:]]*#/d' file.txt       # Delete comment lines
sed '/^[[:space:]]*$/d' file.txt       # Delete blank / whitespace lines

# In-Place File Editing
sed -i.bak 's/old/new/g' file.txt      # Edit in place with .bak backup
sed -i 's/old/new/g' file.txt          # Edit in place without backup (Linux)
sed -i '' 's/old/new/g' file.txt       # Edit in place without backup (macOS)

# Chained Operations
sed -i.bak -e 's/a/b/' -e 's/c/d/' file.txt
```

---

## Day 273 / 1000 — Day 18 / 30: AWK Core Architecture & Record Processing
- **Date:** November 30, 2026 (Calendar: November 29, 2026 (Sunday))

```text
                           The AWK Program Execution Pipeline
                           
                     ┌────────────────────────────────┐
                     │          BEGIN Block           │
                     │  Executes once BEFORE input    │
                     │  Initializes FS, OFS, headers  │
                     └───────────────┬────────────────┘
                                     │
                    Fetch Next Line from Stream / File
                                     │
                     ┌───────────────▼────────────────┐
                     │     Record Splitting (RS)      │
                     │  Default: Newline ('\n')       │
                     └───────────────┬────────────────┘
                                     │
                     ┌───────────────▼────────────────┐
                     │      Field Parsing (FS)        │
                     │  Divides record into $1..$NF   │
                     │  Increments NR and FNR         │
                     └───────────────┬────────────────┘
                                     │
                        Pattern Condition Evaluation
                                     │
                       Matched? ─────┼───── Not Matched?
                          │                       │
                          ▼                       ▼
               ┌───────────────────────┐   (Advance to next record)
               │     Action Block      │
               │   Calculations, Print │
               └──────────┬────────────┘
                          │
                   More Records? ───> Loop back to Fetch
                          │ (EOF reached)
                          ▼
                     ┌────────────────────────────────┐
                     │           END Block            │
                     │  Executes once AFTER all input │
                     │  Prints totals, averages, stats│
                     └────────────────────────────────┘
```

```text
                      Built-In State Variables
                      
  $0     = Entire raw line
  $1     = Field 1 (e.g., USER / PID)
  $2     = Field 2 (e.g., %CPU / Status)
  $NF    = Value of the very last field
  NF     = Number of Fields on current line (e.g., 4, 11)
  NR     = Total Number of Records read across ALL files
  FNR    = Number of Records in CURRENT file (resets to 1 per file)
```

```bash
# file1.txt has 3 lines; file2.txt has 2 lines
awk '{ printf "Global NR: %d | Local FNR: %d | Data: %s\n", NR, FNR, $0 }' file1.txt file2.txt
```

```text
Global NR: 1 | Local FNR: 1 | Data: lineA
Global NR: 2 | Local FNR: 2 | Data: lineB
Global NR: 3 | Local FNR: 3 | Data: lineC
Global NR: 4 | Local FNR: 1 | Data: lineD  <-- FNR resets to 1!
Global NR: 5 | Local FNR: 2 | Data: lineE
```

```bash
# Method 1: Command line -F flag
awk -F':' '{ print $1, $6 }' /etc/passwd

# Method 2: Setting FS inside BEGIN block
awk 'BEGIN { FS = "," } { print $1, $4 }' servers.csv
```

```bash
awk 'BEGIN { FS = ","; OFS = " | " } { print $1, $3, $4 }' servers.csv
```

```text
server_name | instance_type | environment
web-server-01 | t3.micro | production
database-server-01 | t3.small | production
```

```bash
# Process semicolon-delimited SQL dumps or microservice payloads
awk 'BEGIN { RS = ";" } { print "Record " NR ": " $0 }' payload.txt
```

```text
server01 running 45 2048
server02 stopped 10 1024
server03 running 85 4096
server04 running 25 8192
```

```bash
# 1. Exact string match
awk '$2 == "running" { print $1 }' servers.txt

# 2. Numerical inequality (> 50% CPU)
awk '$3 > 50 { print $1, $3 }' servers.txt

# 3. Compound condition (running AND CPU > 50)
awk '$2 == "running" && $3 > 50 { print $1, $3 }' servers.txt

# 4. Regex pattern match on specific field
awk '$1 ~ /server0[1-2]/ { print $0 }' servers.txt
```

```bash
awk '
BEGIN {
    count = 0
    total_cpu = 0
}
{
    total_cpu += $3
    count++
}
END {
    if (count > 0) {
        printf "Total Records : %d\n", count
        printf "Aggregate CPU : %.2f%%\n", total_cpu
        printf "Average CPU   : %.2f%%\n", total_cpu / count
    }
}' servers.txt
```

```text
USER       PID %CPU %MEM    VSZ   RSS TTY      STAT START   TIME COMMAND
root         1  0.1  0.2 168924 13540 ?        Ss   00:00   0:02 /sbin/init
www-data  1024 75.4  8.2 458920 67200 ?        S    01:15   3:42 /usr/bin/python3 ml.py
```

```bash
# Skip header line and print PIDs consuming more than 50% CPU
ps aux | awk 'NR > 1 && $3 > 50 { printf "PID: %-6s CPU: %5.1f%% CMD: %s\n", $2, $3, $11 }'

# Identify processes with Memory footprint > 10%
ps aux | awk 'NR > 1 && $4 > 10 { printf "PID: %-6s MEM: %5.1f%% CMD: %s\n", $2, $4, $11 }'

# Calculate Total Aggregate CPU and Memory across all running processes
ps aux | awk '
NR > 1 {
    cpu_sum += $3
    mem_sum += $4
    proc_count++
}
END {
    printf "Processes: %d | Total CPU: %.1f%% | Total MEM: %.1f%%\n", proc_count, cpu_sum, mem_sum
}'
```

```bash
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
```

```text
====================================================
       LINUX RESOURCE MONITOR
====================================================

Processing process records from: sample_ps_aux.txt...

PID        CPU(%)     MEM(%)     STATUS    
------------------------------------------
1024       75.40      8.20       HIGH CPU  
1150       12.30      24.50      HIGH MEM  
2048       62.00      14.80      HIGH BOTH 

======================================
           RESOURCE SUMMARY
======================================
Total processes       : 8
Aggregate CPU         : 151.90%
Aggregate Memory      : 51.20%
High CPU processes    : 2
High Memory processes : 2
Average CPU           : 18.99%
Average Memory        : 6.40%
======================================

Monitoring completed.
```

```bash
# 1. Print first field ($1)
awk '{ print $1 }' servers.txt

# 2. Print last field ($NF)
awk '{ print $NF }' servers.txt

# 3. Display number of fields per line (NF)
awk '{ print "Fields:", NF }' servers.txt

# 4. Display each line prefixed with its record number (NR)
awk '{ print NR, $0 }' servers.txt
```

```bash
# 1. Calculate Total CPU
awk '{ sum += $3 } END { print "Total CPU:", sum }' servers.txt

# 2. Calculate Average CPU
awk '{ sum += $3; count++ } END { if (count > 0) printf "Average CPU: %.2f%%\n", sum / count }' servers.txt

# 3. Find Highest CPU Value
awk 'NR == 1 || $3 > max { max = $3 } END { print "Max CPU:", max }' servers.txt

# 4. Count Servers above 50% CPU
awk '$3 > 50 { high++ } END { print "Servers > 50% CPU:", high }' servers.txt
```

```bash
# 1. Processes consuming > 20% CPU
awk 'NR > 1 && $3 > 20 { print $2, $3, $11 }' sample_ps_aux.txt

# 2. Processes consuming > 5% memory
awk 'NR > 1 && $4 > 5 { print $2, $4, $11 }' sample_ps_aux.txt

# 3. Display PID and full executable command
awk 'NR > 1 { printf "PID: %-6s CMD: %s\n", $2, $11 }' sample_ps_aux.txt

# 4. Count processes consuming > 10% CPU
awk 'NR > 1 && $3 > 10 { count++ } END { print "Count:", count }' sample_ps_aux.txt
```

```bash
awk '
BEGIN {
    printf "%-8s %-10s %-8s %-8s %-12s\n", "PID", "NAME", "CPU(%)", "MEM(%)", "STATUS"
    print "--------------------------------------------------------"
}
NR > 1 {
    status = "NORMAL"
    if ($3 >= 50 && $4 >= 10) status = "HIGH BOTH"
    else if ($3 >= 50)        status = "HIGH CPU"
    else if ($4 >= 10)        status = "HIGH MEM"
    
    printf "%-8s %-10s %-8.1f %-8.1f %-12s\n", $2, substr($11, 1, 10), $3, $4, status
}' sample_ps_aux.txt
```

```bash
# ------------------------------------------------------------------------------
# AWK CORE CHEAT SHEET
# ------------------------------------------------------------------------------

# Basic Invocations
awk '{ print $1, $NF }' file.txt                 # Print first and last field
awk -F':' '{ print $1, $3 }' /etc/passwd         # Custom delimiter ':'
awk -F',' 'BEGIN{OFS=" | "} {print $1, $2}' csv  # Custom input/output separators

# Conditional Filtering
awk '$3 > 50 { print $1 }' file.txt              # Numerical comparison
awk '$2 == "running"' file.txt                   # String exact match
awk '$1 ~ /^web-/ { print $0 }' file.txt         # Regex pattern match
awk 'NR > 1 { ... }' file.txt                    # Skip header row

# Accumulations & Aggregates
awk '{ sum += $1; n++ } END { print sum / n }'   # Calculate arithmetic average
awk 'NR == 1 || $1 > max { max = $1 } END { print max }' # Find maximum value

# Variable Passing from Bash
awk -v threshold="$LIMIT" '$3 >= threshold' log  # Inject shell variables safely

# Formatted Reporting
awk '{ printf "%-15s : %6.2f%%\n", $1, $2 }'     # Aligned columns with printf
```

---

