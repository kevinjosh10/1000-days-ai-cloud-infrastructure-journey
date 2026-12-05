# Week 40 Notes: Mastering Shell Scripting: Advanced Sed & AWK, Stream Pipelines, Defensive Coding, Concurrency & Structured Logging

## 📅 Timeline: Days 274 - 280 (November 30, 2026 – December 6, 2026)

---

## Day 274 / 1000 — Day 18 / 30: Advanced `sed` Scripts & Multiline Editing
**Date:** November 30, 2026 (Calendar: November 30, 2026 (Monday))

---

# 1. Today's Learning Objectives & Week 11 Milestone

On Days 271, 272, and 273, we covered foundational stream filtering (`grep`), basic in-place substitutions (`sed -i`), and columnar table parsing (`awk`). While basic `sed` commands handle single-line search-and-replace, real-world cloud infrastructure files rarely conform to isolated single-line records:
- Multi-line Nginx / Apache reverse proxy stanzas.
- Indented Kubernetes YAML manifests and Docker compose definitions.
- Java stack traces and systemd multi-line logs spanning dozens of rows.
- Structured blocks requiring conditional line insertion, memory retention, and looping.

To automate production infrastructure safely, an engineer must unlock the **Turing-complete capabilities of `sed`**: multiline sliding windows, branching logic, persistent memory buffers (Hold Space), and regex backreferences.

By completing this session, I will:
- Understand the low-level dual-buffer architecture of `sed`: **Pattern Space** (active working scratchpad) and **Hold Space** (persistent auxiliary memory).
- Master line lifecycle commands: delete (`d`), print (`p`), insert before (`i`), append after (`a`), and change line (`c`).
- Capture and restructure sub-expressions using regex capture groups and backreferences (`\1`, `\2`).
- Transfer, append, and exchange data between buffers using `h`, `H`, `g`, `G`, and `x`.
- Ingest and process multi-line streams using `N` (next line), `D` (delete to first newline), `P` (print to first newline), and `n`.
- Implement non-linear execution flow using labels (`:label`), unconditional branches (`b`), and conditional test branches (`t`).
- Build loops inside `sed` to perform recursive operations like whitespace collapsing and structured token parsing.
- Engineer, validate, and execute `18_nginx_conf_updater.sh` to automate reverse proxy configuration patching with idempotency and backup protection.
- Solve all 6 hands-on challenges and answer senior infrastructure interview scenarios.

---

# 2. Advanced `sed` Architecture: The Dual-Buffer Execution Engine

The power of advanced `sed` lies in its dual-memory model:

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

### Buffer Comparison Matrix

| Architectural Dimension | Pattern Space | Hold Space |
|---|---|---|
| **Primary Purpose** | Active working area where commands execute | Secondary passive memory area for cross-cycle storage |
| **Execution Directives** | Directly mutated by `s`, `d`, `y`, `i`, `a`, `c` | Never directly modified by substitution commands |
| **Lifecycle** | Automatically emptied at the end of each cycle | Retains its contents indefinitely across cycle boundaries |
| **Initial State** | Populated with current line from stream | Initially empty (contains null / empty string) |
| **Output Behavior** | Printed to `stdout` automatically (unless `-n`) | Never printed directly to `stdout` (must move to Pattern Space first) |

---

# 3. Line Manipulation Primitives: `d`, `p`, `i`, `a`, and `c`

Beyond basic substitutions (`s///`), `sed` provides core commands to manipulate whole lines based on address matches:

```text
Syntax:  [address]command  or  [address]command\
text to insert
```

### A. Deleting Lines (`d`)
The `d` command discards the entire Pattern Space and immediately terminates the current execution cycle, reading the next line from input.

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

### B. Printing Lines (`-n` and `p`)
By default, `sed` operates in auto-print mode. Combining `-n` (quiet mode) with `p` prints only matching or successfully mutated lines:

```bash
# Print only lines containing 'active'
sed -n '/active/p' servers.txt

# Print lines 10 through 20
sed -n '10,20p' system.log
```

### C. Inserting Lines Before (`i`)
The `i` command outputs specified text immediately **before** the matching line:

```bash
sed '/server-01/i\
# Primary Production Ingress Node' servers.txt
```

### D. Appending Lines After (`a`)
The `a` command outputs specified text immediately **after** the matching line:

```bash
sed '/server-01/a\
# End of Ingress Tier' servers.txt
```

### E. Changing / Replacing Entire Lines (`c`)
The `c` command deletes the current pattern space and replaces it entirely with the replacement text:

```bash
sed '/server-02/c\
server-02 maintenance mode' servers.txt
```

---

# 4. Backreferences & Sub-Expression Capture (`\1`, `\2`)

Backreferences allow an engineer to capture arbitrary substrings using parentheses `(...)` and recall them within the replacement string using `\1`, `\2`, ..., `\9`.

### A. Restructuring Key-Value Configuration Lines

Input:
```text
name=Kevin
name=Joshua
name=Cloud
```

Command:
```bash
sed -E 's/name=(.*)/\1: name/' names.txt
```

Output:
```text
Kevin: name
Joshua: name
Cloud: name
```

### B. ISO-8601 Date Format Transformation

Converting `YYYY-MM-DD` timestamps to localized European format `DD/MM/YYYY`:

```bash
echo "2026-11-30" | sed -E 's/([0-9]{4})-([0-9]{2})-([0-9]{2})/\3\/\2\/\1/'
```

**Output:** `30/11/2026`

**Capture Group Mapping:**
- `\1`: `2026` (First group: 4 digits)
- `\2`: `11` (Second group: 2 digits)
- `\3`: `30` (Third group: 2 digits)

### C. The `&` Token (Full Match Reference)

While `\1` references the first parenthesized capture group, **`&`** references the entire text segment that matched the search expression:

```bash
# Wrap all port numbers in brackets
sed -E 's/[0-9]{4,5}/[&]/g' endpoints.txt
# Turns: port 8080 -> port [8080]
```

---

# 5. Pattern Space and Hold Space Manipulation (`h`, `H`, `g`, `G`, `x`)

To perform complex operations across line boundaries without loading entire files into shell memory, `sed` uses five dedicated memory-transfer instructions:

| Command | Action | Buffer Movement | Effect on Destination |
|---|---|---|---|
| **`h`** | Copy Pattern to Hold | Pattern $\rightarrow$ Hold | **Overwrites** Hold Space with Pattern Space |
| **`H`** | Append Pattern to Hold | Pattern $\rightarrow$ Hold | **Appends** `\n` + Pattern Space to Hold Space |
| **`g`** | Copy Hold to Pattern | Hold $\rightarrow$ Pattern | **Overwrites** Pattern Space with Hold Space |
| **`G`** | Append Hold to Pattern | Hold $\rightarrow$ Pattern | **Appends** `\n` + Hold Space to Pattern Space |
| **`x`** | Exchange Spaces | Pattern $\leftrightarrow$ Hold | **Swaps** contents of Pattern and Hold spaces |

### Practical Memory Trace: Reversing Two Consecutive Lines

Consider reversing a two-line file:
```text
Line 1: FIRST
Line 2: SECOND
```

Command:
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

---

# 6. Multiline Processing: `N`, `D`, `P`, and `n`

Standard `sed` commands operate within the confines of a single line. Multiline commands expand the Pattern Space to hold multiple lines separated by newline (`\n`) characters.

### A. `N` — Append Next Line to Pattern Space
Reads the next line from standard input and appends it to the Pattern Space with an embedded newline character:

```bash
printf "HELLO\nWORLD\n" | sed -n 'N;p'
# Output:
# HELLO
# WORLD

# Join pairs of lines with a space:
printf "HELLO\nWORLD\n" | sed -n 'N;s/\n/ /;p'
# Output: HELLO WORLD
```

### B. `P` — Print Through First Newline
Prints the portion of the Pattern Space up to the first embedded newline (`\n`).

### C. `D` — Delete Through First Newline
Deletes the portion of the Pattern Space up to the first embedded newline (`\n`), and then **restarts the execution cycle with the remaining text in the Pattern Space** without reading a new line from input!

### D. The Classic Sliding Window Pattern (`N;P;D`)

The `N;P;D` sequence creates a 2-line sliding window over an arbitrary stream. It is standard for detecting patterns that span line breaks (e.g., error messages split across two lines).

---

# 7. Branching & Looping in `sed` (`b`, `t`, `:label`)

`sed` scripts support conditional and unconditional jumping, elevating `sed` to a complete programming environment.

### A. Unconditional Branch (`b`)
The `b` command jumps unconditionally to a specified label. If no label is specified, it jumps to the end of the script (flushing Pattern Space and reading the next line).

```bash
sed '
s/error/ERROR/
b end
s/server/DATABASE/
:end
' application.log
```
*Result:* The second substitution is skipped because execution jumped directly to `:end`.

### B. Conditional Branch (`t`)
The `t` command jumps to a label **only if a substitution (`s///`) has succeeded** since the last line was read or the last conditional branch was evaluated.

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

### C. Constructing Loops: Collapsing Whitespace
A classic problem in stream parsing is collapsing arbitrary consecutive spaces down to a single space.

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

---

# 8. Real-World Engineering Application: Nginx Configuration Automation

In cloud infrastructure engineering, Nginx serves as the standard reverse proxy, SSL termination gateway, and Kubernetes Ingress controller. Automated pipelines frequently need to patch upstream target ports, server names, and headers without manual intervention.

### Target Architecture: Reverse Proxy Stanza

```nginx
server {
    listen 80;
    server_name example.com;

    location / {
        proxy_pass http://localhost:3000;
    }
}
```

### Essential Stream Transformations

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

---

# 9. Practical Project — `18_nginx_conf_updater.sh`

**Project Name:** Automated Nginx Reverse Proxy Configuration Updater  
**Script Path:** [`linux-mastery/scripts/18_nginx_conf_updater.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/18_nginx_conf_updater.sh)  
**Sample Configuration:** [`linux-mastery/scripts/sample_nginx.conf`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/sample_nginx.conf)

### Architecture & Engineering Features
1. **Defensive Validation:** Strict shell options (`set -Eeuo pipefail`), input validation for regular file type, and read/write permission verification.
2. **Pre-Flight Backup Creation:** Generates an automatic `<config>.bak` snapshot before applying changes.
3. **Idempotency Guarantees:** Inspects the configuration with `grep -q` prior to inserting headers or SSL directives, ensuring multiple runs do not duplicate blocks.
4. **Custom Delimiters:** Employs pipe `|` delimiters in `sed` to avoid leaning toothpick syndrome when rewriting URLs (`proxy_pass http://...`).
5. **Nginx Syntax Verification:** Automatically invokes `nginx -t` if the `nginx` binary is present on the host; restores the backup if syntax validation fails.

### Complete Script Source Code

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

### Execution & Verification Output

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

---

# 10. Hands-on Challenges Solved

### Challenge 1: Delete all lines containing DEBUG from `application.log`
```bash
sed '/DEBUG/d' application.log
```
*Mechanism:* Pattern address `/DEBUG/` sends matching records to delete command `d`, restarting the cycle immediately.

### Challenge 2: Print only lines containing ERROR
```bash
sed -n '/ERROR/p' application.log
```
*Mechanism:* Option `-n` suppresses auto-printing; action `p` outputs lines satisfying `/ERROR/`.

### Challenge 3: Replace the first occurrence of localhost with 127.0.0.1
```bash
sed 's/localhost/127.0.0.1/' nginx.conf
```
*Mechanism:* Omitting the `g` flag causes `s` to replace only the first occurrence per line.

### Challenge 4: Convert `user=kevin` into `kevin:USER`
```bash
sed -E 's/user=(.*)/\1:USER/' users.txt
```
*Mechanism:* Extended Regex capture group `(.*)` is extracted into backreference `\1` and reorganized.

### Challenge 5: Append hold space to pattern space
```bash
sed -n '1h; 2{G;p}' input.txt
```
*Mechanism:* The `G` command appends an embedded newline followed by the contents of the Hold Space into the active Pattern Space.

### Challenge 6: Collapse repeated spaces using a sed loop
```bash
sed ':again; s/  / /g; t again' input.txt
```
*Mechanism:* `:again` registers a label; `t again` evaluates whether `s/  / /g` made a replacement. If true, it jumps back to repeat until all contiguous spaces are collapsed.

---

# 11. Technical Interview Scenarios & Senior Engineering Answers

### Q1: Explain the difference between `d` and `D` in `sed`.
**Answer:**
- **`d` (Delete Line):** Deletes the *entire* Pattern Space immediately, aborts execution of any following commands for this cycle, and reads the next line from input.
- **`D` (Delete to First Newline):** In a multiline Pattern Space (created via `N`), `D` deletes text *only up to the first embedded newline `\n`*, leaving the remainder of the Pattern Space intact. It then restarts the command sequence at the top with the remaining buffer *without* reading a new line from input.

### Q2: How does the conditional branch `t` differ from the unconditional branch `b`?
**Answer:**
- **`b [label]`** jumps unconditionally to the specified label or to the end of the script if no label is given.
- **`t [label]`** is a test branch. It checks whether any substitution command (`s///`) has succeeded since the current line was read or since the last `t` instruction was executed. If a match occurred, it branches; otherwise, execution falls through to the next command.

### Q3: How does the `N;P;D` construct create a sliding window over text streams?
**Answer:**
The `N;P;D` sequence maintains a rolling two-line buffer:
1. `N` reads the second line, appending it to the first with an embedded `\n`.
2. Any multi-line pattern match or inspection occurs across both lines.
3. `P` prints only the first line (up to `\n`).
4. `D` deletes the first line up to `\n`, leaving the second line in Pattern Space.
5. `D` re-enters the cycle without reading, allowing `N` to fetch line 3, pairing lines 2 and 3.

### Q4: What is the risk of using `sed -i` to edit production Nginx configurations, and how do senior engineers mitigate it?
**Answer:**
- **Risks:** Inode replacement breaks Docker bind mounts, partial writes corrupt configurations on syntax errors, and non-idempotent scripts duplicate directives upon repeated CI/CD runs.
- **Mitigation:**
  1. Always generate an explicit pre-flight `.bak` backup.
  2. Guard insertions with idempotency checks (`grep -q`).
  3. Validate syntax using `nginx -t -c <path>` before confirming mutations, rolling back from backup if validation fails.

### Q5: How do backreferences `\1` and `\2` differ from `&` in the replacement string?
**Answer:**
- **`&`** references the **entire** matched pattern.
- **`\1` through `\9`** reference specific parenthesized **sub-expressions (capture groups)** defined inside the search regex.

---

# 12. Advanced `sed` Command Reference Cheat Sheet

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

# 13. Real-World Connection to AI Cloud Infrastructure Engineering

| Cloud Engineering Layer | Advanced `sed` Automation Use Case |
|---|---|
| **Nginx Ingress Controller Bootstrapping** | Modifying dynamic upstream socket definitions and rate-limiting blocks inside Kubernetes container entrypoint scripts. |
| **Blue/Green Deployment Cutover** | Automating port switches (`proxy_pass http://127.0.0.1:3001` $\rightarrow$ `3002`) in reverse proxy configurations followed by graceful reloads (`nginx -s reload`). |
| **Let's Encrypt / Certbot Automation** | Hook scripts that inject newly provisioned TLS certificates (`ssl_certificate`, `ssl_certificate_key`) and verify syntax before triggering ingress reloads. |
| **Cloud-Init VM User Data** | Hardening compute instances during provisioning by patching multi-line `/etc/ssh/sshd_config` or `/etc/security/limits.conf` stanzas. |

---

# 14. Day 274 Completion Checklist & Month 9 Wrap-Up

- [x] Mastered the execution flow between Pattern Space and Hold Space.
- [x] Utilized `h`, `H`, `g`, `G`, and `x` memory buffer commands to manipulate text streams.
- [x] Mastered line commands: `d` (delete), `p` (print), `i` (insert), `a` (append), and `c` (change).
- [x] Captured sub-expressions and applied backreferences (`\1`, `\2`) for text restructuring.
- [x] Understood multiline primitives `N`, `D`, `P`, and `n`.
- [x] Implemented control flow, labels (`:label`), unconditional branches (`b`), and conditional test branches (`t`).
- [x] Built a recursive space-collapsing loop in pure `sed`.
- [x] Engineered `18_nginx_conf_updater.sh` with argument parsing, pre-flight backup, and idempotency guards.
- [x] Created `sample_nginx.conf` and verified end-to-end transformation output.
- [x] Solved all 6 hands-on challenges and answered technical interview questions.
- [x] **Milestone Achieved:** Completed Month 9 of the 1000-Day Journey (**Day 274 / 1000 — 27.4%**)!

---

# 15. Tomorrow's Preview — Day 19 / 30

**Advanced AWK — Associative Arrays, Multi-File Correlation & Report Generation**
- Harnessing AWK associative arrays (hash maps) for frequency counting and grouping.
- Multi-file correlation: Joining `/etc/passwd` with process tables using `FNR == NR`.
- Advanced string and mathematical built-in functions (`split`, `substr`, `length`, `index`).
- Building Project 19: An automated Nginx web server access log analyzer generating traffic matrices.

---

**Day 274 / 1000. 1000 Days. 2 Hours Daily. Keep building.** 🚀

---

## Day 275 / 1000 — Day 19 / 30: AWK Advanced Programming & Associative Arrays
**Date:** December 01, 2026 (Calendar: December 1, 2026 (Tuesday))

---

# 1. Today's Learning Objectives & Month 10 Milestone

On Day 273, we introduced AWK's core architecture (`BEGIN`, pattern/action, `END`), record/field variables (`$0`, `$1..$NF`, `NR`, `FNR`), and formatted printing (`printf`). On Day 275, kicking off **Month 10** of the 1000-day cloud infrastructure engineering journey, we advance into **AWK as a full analytical programming language**.

In real-world SRE and cloud platform operations, inspecting individual log lines is insufficient. Engineers must aggregate millions of unstructured access records into actionable summaries:
- Computing total egress bandwidth per client IP or microservice.
- Classifying HTTP status families (`2xx`, `3xx`, `4xx`, `5xx`) in real time.
- Grouping, deduplicating, and counting anomalies in memory using hash tables.
- Validating schema integrity across malformed telemetry records.

By completing this session, I will:
- Reinforce AWK's three-phase execution architecture alongside regex match offsets (`RSTART`, `RLENGTH`).
- Master arithmetic, relational, and logical operators for stream calculations and filtering.
- Implement branching (`if / else if / else`) and looping (`for`, `while`, `for-in`) directly inside AWK.
- Harness **Associative Arrays (Hash Maps)** for frequency counting, grouped summation, deduplication (`!seen[$1]++`), maximum tracking, and key existence checks (`in`).
- Leverage AWK built-in string, regex, and time functions (`split`, `substr`, `length`, `index`, `match`, `sub`/`gsub`, `systime`).
- Inject shell configuration values safely into AWK via `-v`.
- Engineer, validate, and execute `19_ip_traffic_aggregator.sh` against realistic HTTP access logs containing valid and malformed records.

---

# 2. Advanced AWK Architecture & Variables

AWK executes sequentially record-by-record across three distinct execution blocks:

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

### Key Built-in Variables

| Variable | Description | Infrastructure Relevance |
|---|---|---|
| `$0` | Entire current record | Raw log line inspection and forwarding |
| `$1 .. $NF` | Individual parsed fields | Isolating Client IP (`$1`), HTTP Status (`$4`), Bytes (`$5`) |
| `NF` | Field count in active record | Guarding against truncated or malformed lines (`NF < 5`) |
| `NR` | Cumulative record counter across all inputs | Overall log volume and average denominators |
| `FNR` | Record counter within the active file | Differentiating per-node logs in multi-file runs |
| `RSTART` | 1-based start index of last `match()` hit | Extracting dynamic tokens from unstructured strings |
| `RLENGTH` | Character length of last `match()` hit | Slicing matched substrings cleanly via `substr()` |

---

# 3. Operators & Stream Calculations

### A. Arithmetic Operators

| Operator | Operation | Example |
|---|---|---|
| `+`, `-`, `*`, `/` | Standard arithmetic | `total / NR` |
| `%` | Modulus (remainder) | `NR % 1000 == 0` |
| `++`, `--` | Post/pre-increment & decrement | `requests[$1]++` |
| `+=`, `-=` | Compound assignment | `traffic[$1] += $5` |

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

### B. Relational & Logical Filtering

| Operator Group | Operators | Example Use Case |
|---|---|---|
| **Relational** | `==`, `!=`, `>`, `<`, `>=`, `<=` | `$4 == 404 { print $1, $3 }` |
| **Logical** | `&&` (AND), `\|\|` (OR), `!` (NOT) | `$4 >= 400 && $5 > 1000` |
| **Regex Match** | `~` (matches), `!~` (does not match) | `$5 !~ /^[0-9]+$/ { invalid++ }` |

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

---

# 4. Conditional Statements & Loops in AWK

### A. `if / else if / else` Classification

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

### B. Loop Constructs (`for`, `while`, `for-in`)

1. **C-Style `for` Loop:** Deterministic iteration over numeric indices or split arrays.
   ```awk
   BEGIN {
       for (i = 1; i <= 5; i++) {
           print "Infrastructure check:", i
       }
   }
   ```
2. **`while` Loop:** Condition-controlled execution (used for sorting or iterative algorithms).
   ```awk
   BEGIN {
       count = 1
       while (count <= 5) {
           print "Processing:", count
           count++
       }
   }
   ```
3. **`for (key in array)` Loop:** Iterates over all keys in an associative array.
   ```awk
   BEGIN {
       servers["web01"] = "healthy"
       servers["web02"] = "unhealthy"
       for (server in servers) {
           print server, servers[server]
       }
   }
   ```

> [!IMPORTANT]
> **Hash Iteration Order:** Standard POSIX AWK does **not** guarantee the iteration order of `for (key in array)`. For deterministic reports, either sort the key array manually inside `END` (e.g., insertion sort or GNU `asorti`) or pipe AWK's output into `sort`.

---

# 5. Associative Arrays (Hash Maps) Mastery

Associative arrays allow string-indexed key-value storage without pre-declaring array sizes — equivalent to Python `dict` or Go `map[string]T`.

### Core Aggregation Patterns

| Pattern | AWK Idiom | Internal Mechanism |
|---|---|---|
| **Frequency Counting** | `requests[$1]++` | Uninitialized keys default to `0`; first hit yields `1`, subsequent hits increment |
| **Grouped Summation** | `traffic[$1] += $5` | Sums `$5` per unique `$1` key |
| **Stream Deduplication** | `!seen[$1]++` | First hit evaluates `!0` (`true`) and sets `seen[$1]=1`; duplicates evaluate `!N` (`false`) |
| **Key Existence Check** | `if (ip in traffic)` | Tests key membership safely *without* accidentally auto-creating a zeroed entry |
| **Per-Key Maximum** | `if (!(ip in max) \|\| $5 > max[ip]) max[ip] = $5` | Tracks highest single payload observed per client IP |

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

---

# 6. Essential AWK Built-In Functions

| Function | Signature | Purpose & Example |
|---|---|---|
| **`split()`** | `split(str, arr, sep)` | Splits string by delimiter into 1-indexed array `arr` and returns element count. |
| **`substr()`** | `substr(str, start, len)` | Extracts substring starting at 1-based position `start`. |
| **`length()`** | `length(str)` | Returns character length of `str` (or `$0` if omitted). |
| **`index()`** | `index(str, sub)` | Returns 1-based start position of literal `sub`, or `0` if absent. |
| **`match()`** | `match(str, regex)` | Evaluates regex, setting `RSTART` and `RLENGTH`; returns `0` if no match. |
| **`sub()` / `gsub()`** | `gsub(regex, repl, target)` | Replaces first (`sub`) or all (`gsub`) matches in `target` (defaults to `$0`). |
| **`systime()`** | `systime()` | *(GNU AWK extension)* Returns current Unix epoch timestamp in seconds. |

### Token Extraction with `match()` & `RSTART` / `RLENGTH`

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

### Safe Shell-to-AWK Variable Passing (`-v`)

Because Bash and AWK maintain isolated symbol tables, passing configuration parameters via `-v` avoids brittle single-quote interpolation bugs:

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

---

# 7. Practical Project — `19_ip_traffic_aggregator.sh`

**Project Name:** IP Traffic Aggregator & HTTP Status Analyzer  
**Script Path:** [`linux-mastery/scripts/19_ip_traffic_aggregator.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/19_ip_traffic_aggregator.sh)  
**Sample Fixture:** [`linux-mastery/scripts/sample_access.log`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/sample_access.log)

### Architecture & Engineering Features
1. **Defensive CLI Parsing:** Supports `-t / --threshold <bytes>` for flagging high-bandwidth IPs, `--no-sort` to preserve hash order, `-h / --help` documentation, and custom log path overrides.
2. **Schema Validation & Record Sanitization:** Filters out blank/comment lines, validates field count (`NF >= 5`), and rejects corrupted/non-numeric status codes or byte sizes (`invalid++`) without distorting averages.
3. **Multi-Metric Associative Tracking:** Aggregates per-IP request counts (`requests[ip]`), cumulative egress bytes (`traffic[ip]`), error counts (`errors[ip]` for `4xx`/`5xx`), and global HTTP status buckets (`2xx`, `3xx`, `4xx`, `5xx`).
4. **POSIX-Portable Descending Sort:** Implements an in-memory key array sort inside `END` ordered descending by `traffic[ip]`, avoiding reliance on GNU-specific `PROCINFO["sorted_in"]`.
5. **MiB / KiB Unit Normalization:** Converts raw byte totals into binary **MiB** (`bytes / (1024 * 1024)`) and average payload size into **KiB**.

### Complete Script Source Code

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

### Execution & Verification Output

Command run: `./19_ip_traffic_aggregator.sh -t 3000000 linux-mastery/scripts/sample_access.log`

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

---

# 8. Technical Interview Scenarios & Engineering Insights

### Q1: How does `!seen[$1]++` achieve streaming deduplication in $O(1)$ average time per line?
**Answer:**  
AWK evaluates `$1` as a key in the hash table `seen`. If `$1` has not appeared previously, `seen[$1]` evaluates to an uninitialized `0` (empty numeric context). The `!` operator negates `0` to `true`, allowing the record action to run while post-increment (`++`) updates `seen[$1]` to `1`. Every subsequent occurrence of that IP finds a non-zero value, making `!seen[$1]` evaluate to `false`, skipping the record without requiring an external `sort -u` pass.

### Q2: Why should you test `if (key in array)` instead of `if (array[key] != "")`?
**Answer:**  
Evaluating `array[key]` directly in AWK triggers **auto-vivification**: AWK inserts `key` into the hash table with an empty value if it does not already exist, inflating memory usage and causing `key` to appear in subsequent `for (k in array)` loops. The `in` membership operator checks existence cleanly without mutating the array.

### Q3: Why did `19_ip_traffic_aggregator.sh` implement an insertion sort in `END` instead of relying on `PROCINFO["sorted_in"]`?
**Answer:**  
`PROCINFO["sorted_in"]` is a GNU AWK (`gawk` 4.0+) extension and is ignored on BSD AWK (macOS) or `mawk` (default on Debian/Ubuntu containers). Implementing a simple key-index sort over the aggregated array `ips[]` guarantees deterministic descending output across all POSIX-compliant AWK runtimes.

### Q4: How do you safely pass threshold variables containing special characters from Bash into AWK?
**Answer:**  
Always use `awk -v awk_var="$BASH_VAR" '...'`. Never interpolate `$BASH_VAR` directly inside single/double-quoted AWK bodies, which risks code injection, quoting mismatches, and broken regex escaping.

---

# 9. Advanced AWK Quick Reference Cheat Sheet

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

# 10. Real-World Connection to AI Cloud Infrastructure Engineering

| Cloud Engineering Layer | Advanced AWK Aggregation Use Case |
|---|---|
| **Ingress / Load Balancer Auditing** | Aggregating AWS ALB or Nginx access logs by client IP to detect bandwidth spikes, DDoS floods, and `4xx`/`5xx` error storms. |
| **Kubernetes Cost & Egress Attribution** | Grouping pod network or volume telemetry by namespace/label keys in hash maps to calculate per-tenant resource consumption. |
| **API Gateway SLA Reporting** | Parsing request latency columns across millions of records to isolate 5xx outage windows and average payload sizes per endpoint. |
| **ML Inference Cluster Monitoring** | Correlating inference request IDs and payload sizes per worker node to detect straggler GPUs or imbalanced batch routing. |

---

# 11. Day 275 Completion Checklist & Month 10 Kickoff

- [x] Reinforced AWK execution phases (`BEGIN`, pattern/action, `END`) and match variables (`RSTART`, `RLENGTH`).
- [x] Practiced arithmetic, relational, and logical expressions for HTTP status and payload filtering.
- [x] Implemented `if/else` branching and `for`, `while`, and `for-in` loops in AWK.
- [x] Mastered associative arrays (`requests[ip]++`, `traffic[ip] += bytes`, `!seen[$1]++`, `in`).
- [x] Practiced built-in functions (`split`, `substr`, `length`, `index`, `match`, `gsub`, `systime`).
- [x] Passed shell parameters safely using `awk -v`.
- [x] Engineered [`19_ip_traffic_aggregator.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/19_ip_traffic_aggregator.sh) with invalid-record resilience, HTTP status breakdown, MiB conversion, and portable descending sort.
- [x] Created [`sample_access.log`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/sample_access.log) (whitelisted in `.gitignore`) including valid and malformed test cases.
- [x] Verified syntax with `bash -n` and validated functional output.

---

# 12. Tomorrow's Preview — Day 20 / 30

**Week 11 Consolidation & Multi-Stage Text Processing Pipeline**
- Combining `grep`, `sed`, and `awk` into composable UNIX telemetry pipelines.
- Multi-file dataset joins in AWK (`FNR == NR`).
- Building Project 20: An end-to-end infrastructure log parser and alerting pipeline.

---

**Day 275 / 1000. 1000 Days. 2 Hours Daily. Keep building.** 🚀

---

## Day 276 / 1000 — Day 20 / 30: The Stream Pipeline Triad (`sort`, `uniq`, `xargs`, `cut`, `tr`)
**Date:** December 02, 2026 (Calendar: December 2, 2026 (Wednesday))

---

# 1. Today's Learning Objectives & Week 11 Consolidation

Throughout Week 11, we built proficiency in Linux's heavy-duty text engines: `grep`, `sed`, and `awk`. Today ties the entire stream-processing ecosystem together with the **core UNIX pipeline utilities**: `sort`, `uniq`, `xargs`, `cut`, and `tr`.

In cloud infrastructure engineering, inspecting multi-gigabyte logs or scanning millions of filesystem inodes inside a Bash `while read` loop is too slow and brittle. By composing small, specialized C-compiled binaries connected by UNIX pipes (`|`), engineers can normalize, sort, deduplicate, parallelize, and aggregate massive streams directly from the CLI.

By completing this session, I will:
- Design memory-conscious UNIX pipelines using standard output-to-input streaming (`|`).
- Master `sort` across lexicographical, numerical (`-n`), reverse (`-r`), human-readable (`-h`), key-delimited (`-t`, `-k`), and null-terminated (`-z`) modes.
- Understand `uniq`'s adjacency constraint and chain `sort | uniq -c | sort -nr` for frequency distributions.
- Batch commands safely with `xargs`, execute workloads concurrently (`-P`), and eliminate space/newline injection bugs via null-terminated pipelines (`find -print0 | xargs -0`).
- Extract structured fields and byte/character slices with `cut`, and normalize character sets with `tr`.
- Evaluate architectural trade-offs across **Bash**, **AWK**, and **Python** for data-processing workloads.
- Engineer, test, and validate `20_disk_space_hog_hunter.sh` across edge cases (spaces in filenames, empty directories, missing paths, and top-N aggregate size calculation).

---

# 2. Architectural Mechanics of Linux Stream Pipelines

The UNIX pipe (`|`) allocates a kernel-managed ring buffer (typically 64 KiB on Linux) linking `stdout` (FD `1`) of the producer process directly to `stdin` (FD `0`) of the consumer process.

```text
                       UNIX Pipeline Streaming Flow
                       
  [ Producer: find -print0 ] ──(FD 1)──> [ Kernel Pipe Buffer ] ──(FD 0)──> [ sort -z ]
                                                                                 │
  [ Consumer: while read ]   <──(FD 0)── [ Kernel Pipe Buffer ] <──(FD 1)── [ head -z ]
```

> [!IMPORTANT]
> **Pipeline Memory Reality:** While streaming filters like `grep`, `cut`, `tr`, and `head` operate in constant $O(1)$ memory per line, **`sort` must inspect the entire stream before emitting the first output byte**. For multi-gigabyte logs that exceed RAM, GNU `sort` automatically spills sorted chunks into temporary files (under `$TMPDIR` or `/tmp`) and performs an external merge sort.

---

# 3. `sort` — Organizing and Ordering Data Streams

| Flag | Operation | Cloud Infrastructure Use Case |
|---|---|---|
| `-n` | Numeric comparison | Sorting PIDs, latency metrics, or HTTP status codes numerically |
| `-r` | Reverse order | Ranking highest resource consumers or error frequencies first |
| `-h` | Human-readable suffixes (`K`, `M`, `G`, `T`) | Sorting `du -h` or `ls -lh` storage outputs accurately |
| `-k START,END` | Sort by specific field key range | Sorting CSV logs by column 2 (`-k2,2n`) |
| `-t CHAR` | Custom field delimiter | Parsing CSV (`-t','`) or `/etc/passwd` (`-t':'`) |
| `-u` | Unique sorted records | Deduplicating sorted IP lists or hostnames |
| `-z` | Null-byte (`\0`) record separator | Safely sorting filenames containing spaces or embedded newlines |

### Key-Based & Storage Usage Pipelines

```bash
# 1. Sort CSV numerically descending on column 2
sort -t',' -k2,2nr students.csv

# 2. Identify the 20 largest directory/file entries under /var/log
du -ah /var/log | sort -hr | head -20
```

---

# 4. `uniq` — Adjacency-Based Duplicate Detection

**Crucial Behavior:** `uniq` compares **only consecutive adjacent lines**. Running `uniq` on an unsorted stream fails to collapse non-adjacent duplicates. Always pre-sort (or use associative arrays in AWK when order must be preserved).

| Flag | Output Behavior | Example |
|---|---|---|
| *(none)* | Collapses adjacent identical lines to one | `sort ips.txt \| uniq` |
| `-c` | Prefixes each line with occurrence count | `sort logs \| uniq -c` |
| `-d` | Prints **only** lines that appeared more than once | `sort ips.txt \| uniq -d` |
| `-u` | Prints **only** lines that appeared exactly once | `sort ips.txt \| uniq -u` |
| `-i` | Case-insensitive comparison | `sort tags.txt \| uniq -ci` |

### Top Recurring Log Errors Pipeline
```bash
grep "ERROR" application.log | sort | uniq -c | sort -nr | head -10
```

---

# 5. `xargs` — Batching and Parallelizing Command Arguments

`xargs` reads tokens from `stdin` and constructs batched command-line invocations, avoiding shell `ARG_MAX` limits and dramatically reducing fork overhead compared to `find -exec ... \;`.

| Option | Behavior | Safety & Performance Benefit |
|---|---|---|
| `-0` | Expects null-byte (`\0`) terminated items | Immune to spaces, tabs, quotes, and newlines in filenames |
| `-P N` | Spawns up to `N` concurrent worker processes | Parallelizes CPU-bound compression or network checks across cores |
| `-I {}` | Substitutes `{}` per single item | Enables placing arguments anywhere inside complex commands |
| `-n N` | Limits each invocation to at most `N` arguments | Controls batch size cleanly |

### The Golden Rule of Safe Filename Passing

```bash
# UNSAFE: Breaks if filenames contain spaces or single quotes
find . -type f | xargs rm -f

# SAFE & PARALLEL: Null-terminated handoff across 4 worker processes
find /var/log/archive -type f -name "*.log" -print0 | xargs -0 -P 4 -I {} gzip "{}"
```

---

# 6. `cut` — Fast Column & Character Slicing

`cut` extracts fixed byte/character ranges or delimiter-separated fields with minimal CPU overhead.

```bash
# Extract column 1 (usernames) and column 7 (login shell) from /etc/passwd
cut -d':' -f1,7 /etc/passwd

# Extract columns 1 and 3 from a CSV file
cut -d',' -f1,3 users.csv

# Extract characters 1 through 5
echo "INFRASTRUCTURE" | cut -c1-5    # Output: INFRA
```

> [!NOTE]
> **`cut` vs `awk` Delimiter Limitation:** `cut -d' '` treats *every single space* as a distinct field boundary, breaking on multi-space aligned output like `ps aux` or `ls -l`. Use `awk` whenever fields are separated by arbitrary whitespace.

---

# 7. `tr` — Character Translation, Deletion, and Squeezing

`tr` (translate) operates strictly as a filter reading `stdin` and writing `stdout` (it does not accept file path arguments directly).

| Operation | Command Example | Result |
|---|---|---|
| **Lowercase $\rightarrow$ Uppercase** | `echo "cloud" \| tr 'a-z' 'A-Z'` | `CLOUD` |
| **Delete digits** | `echo "host01node2" \| tr -d '0-9'` | `hostnode` |
| **Replace spaces with underscores** | `echo "ai cloud" \| tr ' ' '_'` | `ai_cloud` |
| **Squeeze repeated spaces** | `echo "a    b   c" \| tr -s ' '` | `a b c` |
| **Strip Windows CRLF endings** | `tr -d '\r' < win.txt > unix.txt` | Clean LF line endings |

---

# 8. Composing the Stream Pipeline Triad

```bash
# 1. Rank Top Client IPs from Access Logs
cut -d' ' -f1 access.log | sort | uniq -c | sort -nr

# 2. Extract, Normalize to Lowercase, and Deduplicate Email Column
cut -d',' -f3 users.csv | tr 'A-Z' 'a-z' | sort -u

# 3. Discover Top 20 Largest Files Under /var/log
find /var/log -type f -exec du -h {} + | sort -hr | head -20
```

---

# 9. Architecture & Performance Comparison: Bash vs. AWK vs. Python

| Dimension | Native Stream Tools (`cut`/`sort`/`uniq`/`tr`) | AWK | Python |
|---|---|---|---|
| **Best Workload** | Simple slicing, sorting, squeezing, frequency ranks | Columnar math, hash aggregation, multi-condition filtering | APIs, JSON/YAML parsing, complex state machines |
| **Memory Profile** | Streaming (`cut`/`tr`), external merge spill (`sort`) | Holds associative arrays in RAM | Higher interpreter startup + object overhead |
| **Startup Latency** | Sub-millisecond C binaries | Sub-millisecond C engine | ~20–50 ms interpreter boot |
| **Whitespace Handling** | Brittle in `cut` | Native flexible regex `FS` | `.split()` / `csv` / `json` |

**Engineering Principle:** Use native stream utilities for quick filtering/sorting/squeezing, **AWK** for structured arithmetic & associative aggregation, and **Python** when data crosses into complex nested schemas (JSON/YAML) or external HTTP APIs.

---

# 10. Core Project — `20_disk_space_hog_hunter.sh`

**Script Path:** [`linux-mastery/scripts/20_disk_space_hog_hunter.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/20_disk_space_hog_hunter.sh)

### Engineered Features (Including Challenge 5 Total Calculation)
1. **Defensive Prerequisite & Path Validation:** Verifies target directory existence, resolves canonical physical paths (`pwd -P`), and checks for required GNU utilities (`du`, `find`, `sort`, `head`, `numfmt`).
2. **Configurable Limit (`-n / --limit`):** Defaults to Top 20 while allowing custom limits for quick inspections.
3. **Filesystem Boundary Isolation (`du -x`, `find -xdev`):** Prevents scanning mounted virtual filesystems (`/proc`, `/sys`, network mounts) when auditing root or `/var`.
4. **Null-Byte Pipeline Safety:** Streams `find -printf '%s\t%p\0' | sort -z -t $'\t' -k1,1nr | head -z -n "$LIMIT"` into a **process substitution** `while IFS=$'\t' read -r -d ''` loop so filenames with spaces/tabs are handled cleanly and parent shell accumulators (`TOTAL_TOP_BYTES`, `FILE_COUNT`) persist without subshell loss.
5. **Challenge 5 Aggregate Total:** Calculates and displays the exact byte total and IEC human-readable size (`numfmt --to=iec-i --suffix=B`) across the top `N` files.

### Complete Script Source Code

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

### Verified Execution & Edge-Case Matrix

| Edge Case Tested | Observed Result | Status |
|---|---|---|
| **Valid directory (`-n 5 linux-mastery`)** | Listed top directories + top 5 files totaling `47KiB` (`47685 bytes`), exit `0` | Passed |
| **Directory & file with spaces** | `dir with spaces/file with spaces.txt` (`19B`) parsed intact via `\0` separation | Passed |
| **Empty directory** | Printed `[INFO] No regular files discovered inside target directory.`, exit `0` | Passed |
| **Invalid directory** | Printed `[ERROR] Directory does not exist: ...`, exit `1` | Passed |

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

---

# 11. Hands-on Challenges Solved

### Challenge 1 — Sorting Top 3 Descending
```bash
printf "500\n20\n1000\n5\n200\n" | sort -nr | head -n 3
# Output: 1000, 500, 200
```

### Challenge 2 — Duplicate Error Analysis
```bash
grep "ERROR" server.log | sort | uniq -c | sort -nr | head -n 5
```

### Challenge 3 — Batch Line Counting via `find` + `xargs`
```bash
find /tmp/test_files -type f -print0 | xargs -0 wc -l
```

### Challenge 4 — Extract, Uppercase & Sort Usernames
```bash
cut -d':' -f1 /etc/passwd | tr 'a-z' 'A-Z' | sort
```

### Challenge 5 — Total Size of Top 20 Largest Files
Implemented directly in `20_disk_space_hog_hunter.sh` using process substitution (`< <(...)`) so `TOTAL_TOP_BYTES` accumulates in the parent shell and formats via `numfmt --to=iec-i --suffix=B`.

---

# 12. Knowledge Check Answers

1. **Why use `sort -n` instead of normal `sort` for numbers?**  
   Default `sort` evaluates strings lexicographically (ASCII byte order), placing `"1000"` before `"20"`. `-n` parses numerical values mathematically.
2. **What is the primary limitation of `uniq`?**  
   `uniq` only detects *adjacent* identical lines. Input must be sorted first (e.g. `sort file | uniq`) to collapse non-adjacent duplicates.
3. **What does `xargs -0` expect?**  
   Records terminated by the ASCII NUL character (`\0`) rather than whitespace or newlines.
4. **Which option enables parallel `xargs` execution?**  
   `-P <max-procs>` (e.g. `xargs -0 -P 4`).
5. **Which command extracts the third comma-separated field?**  
   `cut -d',' -f3 filename`
6. **Which command converts lowercase characters to uppercase?**  
   `tr 'a-z' 'A-Z'` (or POSIX `tr '[:lower:]' '[:upper:]'`).
7. **Why is `find -print0` useful?**  
   Filenames on POSIX systems can legally contain spaces, tabs, and newline characters. `\0` is the only byte guaranteed never to appear in a path, preventing argument splitting and command injection bugs.

---

# 13. Day 20 Completion Checklist

- [x] Mastered Linux stream pipelines and kernel buffer flow.
- [x] Mastered `sort` options (`-n`, `-r`, `-h`, `-k`, `-t`, `-z`).
- [x] Mastered `uniq` deduplication and frequency counting (`-c`, `-d`, `-u`).
- [x] Mastered `xargs` batching, `-P` parallelism, and `-0` null safety.
- [x] Practiced `cut` delimiter/character extraction and `tr` character transformations.
- [x] Evaluated performance trade-offs across Bash, AWK, and Python.
- [x] Built and validated [`20_disk_space_hog_hunter.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/20_disk_space_hog_hunter.sh) including Challenge 5 aggregate calculation.
- [x] Tested all edge cases (valid directory, spaces in paths, empty directory, invalid directory).
- [x] Completed all 5 hands-on challenges and 7 knowledge check questions.

---

# 14. Tomorrow — Day 21 / 30 Preview

**Date:** 03-12-2026 | **Journey:** Day 277 / 1000  
**Topic:** Linux Process Management & Job Control (`ps`, `top`, `htop`, `pgrep`, `pidof`, signals `SIGTERM`/`SIGKILL`/`SIGHUP`, `jobs`, `fg`, `bg`, `nohup`)  
**Project:** `21_process_resource_monitor.sh`

---

**Day 276 / 1000. 1000 Days. 2 Hours Daily. Don't just learn Linux commands — learn how to combine them to solve real infrastructure problems.** 🚀

---

## Day 277 / 1000 — Day 21 / 30: Week 11 Consolidation & Log Analysis Engine
**Date:** December 03, 2026 (Calendar: December 3, 2026 (Thursday))

---

# 1. Today's Learning Objectives & Week 11 Consolidation

Day 277 concludes Week 11 by synthesizing every text-processing utility mastered across Days 271–276 (`grep`, `sed`, `awk`/`gawk`, `sort`, `uniq`, `cut`, `tr`) into a modular, production-structured **Streaming Log Analysis Engine**.

Instead of reading gigabyte-scale access logs into Bash variables (`content=$(cat access.log)`), every analytical stage processes records line-by-line via POSIX/GNU streams, keeping memory bounded while extracting executive metrics:
- HTTP status distribution (`2xx`, `3xx`, `4xx`, `5xx`, combined error rate, malformed line counts).
- Top 10 requesting client IPs and Top 10 requested endpoints.
- `404 Not Found` endpoint discovery for broken links and scanner detection.
- Latency analytics: average, maximum, **p50**, **p95**, and **p99** response times.
- Hourly peak traffic distribution for auto-scaling and maintenance scheduling.
- Dual output generation: plaintext `summary.txt` and XSS-escaped HTML `report.html`.

---

# 2. Log Analysis Architecture & Pipeline Flow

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

---

# 3. Access Log Anatomy & GNU `awk` `FPAT` Structured Parsing

### Standard Whitespace Pitfall
In a classic Nginx/Apache combined log:
```text
203.0.113.25 - - [03/Dec/2026:10:15:20 +0530] "GET /api/users HTTP/1.1" 200 1024 0.125
```
Default whitespace splitting breaks `[03/Dec/2026:10:15:20 +0530]` across `$4` and `$5`, and splits `"GET /api/users HTTP/1.1"` across `$6`, `$7`, and `$8`. Any extra space inside a User-Agent or query string shifts every downstream column index.

### Solution: GNU `awk` `FPAT` (Field Pattern)
Instead of specifying what separates fields (`FS`), `FPAT` specifies **what constitutes a valid field**:

```awk
BEGIN {
    FPAT = "([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])"
}
```
- `([^[:space:]]+)`: Unquoted bare tokens (IP, status code, byte size, latency).
- `("[^"]+")`: Complete double-quoted strings treated as a single field (`"GET /api/users HTTP/1.1"`).
- `(\[[^]]+\])`: Complete bracketed timestamps treated as a single field (`[03/Dec/2026:10:15:20 +0530]`).

In `21_log_analyzer.sh`, inspecting whether `$2 ~ /^\[/` (custom `performance` format) or `$4 ~ /^\[/` (standard `- -` combined format) allows **both** log layouts to be parsed cleanly by the same codebase.

---

# 4. Analytical Modules Breakdown

### A. HTTP Status Code Distribution
- Categories tracked: `2xx` (Success), `3xx` (Redirection), `4xx` (Client Error), `5xx` (Server Error), plus `Malformed Records`.
- Rising `5xx` rates signal upstream application crashes, exhausted connection pools, or gateway timeouts (`502`/`504`).

### B. Top 10 Requesting IPs & GeoIP Context
```bash
awk '{print $1}' access.log | sort | uniq -c | sort -rn | head -10
```
- For geographic attribution without external API latency/cost, resolve top IPs locally against MaxMind GeoLite2:
  ```bash
  mmdblookup --file GeoLite2-City.mmdb --ip 203.0.113.25 country iso_code
  ```
- Treat IP geolocation strictly as approximate metadata rather than physical proof of location.

### C. Top Requested URLs & `404` Endpoints
```bash
# 404 scanner / broken link detection
gawk 'BEGIN{FPAT="([^[:space:]]+)|(\"[^\"]+\")|(\\[[^]]+\\])"} $4 == 404 { ... }' access.log \
  | sort | uniq -c | sort -rn
```
Frequently surfaces vulnerability scanners probing `/wp-login.php`, `/admin/config`, or broken frontend routes (`/missing-page`).

### D. Response Time & Latency Percentiles (`p50`, `p95`, `p99`)
Standard Nginx `combined` logs omit request timing; configure a custom Nginx `log_format` appending `$request_time`:
```nginx
log_format performance
    '$remote_addr - $remote_user [$time_local] '
    '"$request" $status $body_bytes_sent '
    '$request_time';
```
- **Average latency** hides tail outliers; **p95** and **p99** expose the slowest 5% and 1% of user experiences.
- Using `sort -n` on extracted response times + nearest-rank indexing (`p95=$(( (95 * count + 99) / 100 ))`, extracted with `sed -n "${p95}p"`) calculates exact percentiles without loading values into Bash arrays.

### E. Peak Traffic Windows
Slicing bracketed timestamps `[03/Dec/2026:10:15:20 +0530]` with `split(timestamp, parts, /[:\/]/)` isolates the hour (`parts[4]`) for Auto Scaling schedules and maintenance window selection.

---

# 5. Core Deliverable — `21_log_analyzer.sh`

**Standalone Script:** [`linux-mastery/scripts/21_log_analyzer.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/21_log_analyzer.sh)  
**Project Directory:** [`projects/21_log_analyzer/`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/README.md)  
- [`21_log_analyzer.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/21_log_analyzer.sh)
- [`access.log`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/access.log)
- [`reports/summary.txt`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/reports/summary.txt)
- [`reports/report.html`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/reports/report.html)

### Implemented Engineering Safeguards
1. **Strict Execution & Cleanup:** `set -Eeuo pipefail`, `mktemp -d`, and `trap cleanup EXIT INT TERM` guarantee zero leftover scratch files.
2. **Input & Format Resilience:** Validates existence, readability, non-zero size, required utilities, supports `.gz` rotated logs (`gzip -cd`), and tracks malformed records separately.
3. **HTML Security (`html_escape`):** Escapes `&`, `<`, `>`, and `"` via `sed` before injecting any log-derived strings into `report.html`, preventing stored XSS from malicious `User-Agent` or URL payloads.

### Verified Execution Output (`projects/21_log_analyzer/access.log`)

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

# 6. End-of-Day Knowledge Test Answers

1. **Why avoid loading a 500MB log file into a Bash variable?**  
   Bash stores variables contiguously in shell heap memory, risking OOM kills, severe allocation overhead, and word-splitting corruption, whereas streaming tools operate line-by-line in constant memory.
2. **What does `uniq -c` do?**  
   Prefixes each unique adjacent line with its consecutive repetition count.
3. **Why use `sort` before `uniq`?**  
   `uniq` only collapses *adjacent* duplicates; sorting groups identical lines together so every occurrence is counted once.
4. **What is the responsibility of `awk` in log analysis?**  
   Structured field extraction, conditional filtering, arithmetic totals/averages, and in-memory associative counting.
5. **Does a standard Nginx combined log necessarily contain request latency?**  
   No. `$request_time` must be explicitly added via a custom `log_format`.
6. **What is the difference between average latency and p95 latency?**  
   Average latency is the arithmetic mean across all requests (which fast responses can mask); **p95** guarantees that 95% of requests completed at or below that threshold, exposing tail degradation.
7. **What does `mktemp -d` do?**  
   Creates a uniquely named temporary directory securely under `/tmp` (preventing race conditions and predictable-path collisions).
8. **Why use `trap`?**  
   Registers cleanup callbacks (`rm -rf "$TEMP_DIR"`) triggered on normal exit or termination signals (`EXIT`, `INT`, `TERM`) so scratch data never leaks.
9. **What is GNU `awk` `FPAT`?**  
   A built-in regex variable defining what *matches a field* rather than what *separates fields*, enabling safe parsing of quoted strings and bracketed timestamps containing spaces.
10. **Why is streaming useful for processing large files?**  
    Processes records incrementally through kernel pipe buffers without holding entire datasets in RAM, enabling multi-gigabyte log analytics on constrained VMs and containers.

---

# 7. Real-World Connection to Cloud Infrastructure Engineering

| Today's Concept | Cloud & SRE Platform Equivalent |
|---|---|
| Access log `FPAT` extraction | AWS CloudWatch Logs Insights & ALB access log parsing |
| `4xx`/`5xx` error rates & `404` hunting | Datadog / Prometheus HTTP SLI error budgets & WAF anomaly alerts |
| `p50` / `p95` / `p99` percentile calculations | SRE tail-latency SLO monitoring & OpenTelemetry traces |
| Hourly peak traffic windows | AWS Auto Scaling predictive policies & capacity planning |

---

# 8. Day 21 Completion Checklist

- [x] Created [`projects/21_log_analyzer/`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/README.md) project directory and mirrored [`21_log_analyzer.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/21_log_analyzer.sh) in `linux-mastery/scripts/`.
- [x] Generated realistic [`access.log`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/access.log) fixture (whitelisted in `.gitignore`) including a malformed record.
- [x] Implemented `validate_input()`, `analyze_status()`, `top_ips()`, `top_urls()`, `analyze_404()`, `analyze_latency()` (avg, max, p50, p95, p99), `analyze_traffic()`, `generate_summary()`, and XSS-safe `generate_html()`.
- [x] Verified `.gz` compressed log handling and standard combined `- -` format auto-detection.
- [x] Generated and verified [`summary.txt`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/reports/summary.txt) and [`report.html`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/projects/21_log_analyzer/reports/report.html).
- [x] Completed `README.md`, knowledge test, and syntax validation (`bash -n`).

---

**Day 277 / 1000 — Scripting Mastery Day 21 / 30 (Week 11 Complete!)**  
**1000 Days. 2 Hours Daily. One step closer to becoming a Cloud Infrastructure Engineer.** 🚀

---

## Day 278 / 1000 — Day 22 / 30: The Unofficial Strict Mode & Defensive Coding
**Date:** December 04, 2026 (Calendar: December 4, 2026 (Friday))

---

# 1. Today's Learning Objectives & Reliability Milestone

Up through Week 11, our focus centered on text parsing, stream pipelines, and core control flow. Week 12 shifts from writing scripts that merely succeed on the happy path to engineering **defensive automation that fails safely, noisily, and predictably**.

By default, Bash is dangerously permissive:
- Unhandled non-zero commands continue silently into destructive steps (`rm -rf "$UNSET_DIR/*"`!).
- Unset variables expand to empty strings without warning.
- Broken upstream commands in pipelines (`false | true`) report exit code `0`.

By completing this session, I will:
- Understand the three pillars of Bash's **Unofficial Strict Mode** (`set -euo pipefail`) along with `set -e` edge cases.
- Apply safe parameter expansion defaults (`:-`, `-`, `:?`, `:=`) for environment-configurable scripts.
- Distinguish expected non-zero signals (e.g., `grep` returning `1` for no match) from genuine failures (`grep` returning `2+`), avoiding blind `|| true` suppression.
- Enable surgical debugging with `set -x` / `set +x` and custom `PS4` traces exposing file, line number, and function context — while avoiding credential leakage.
- Engineer, validate, and stress-test `22_strict_template.sh` across missing arguments, missing files, clean files, error detection, environment overrides, and execution tracing.

---

# 2. The Three Pillars of Strict Mode (`set -euo pipefail`)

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

### Important Caveats & Limitations of `set -e`
`set -e` is **not** a silver bullet. Bash intentionally suppresses `set -e` inside:
1. Conditions evaluated by `if`, `while`, or `until` (including functions called inside an `if` condition!).
2. Any command on the left-hand side of `&&` or `||`.
3. Any command preceded by `!`.

Therefore, critical infrastructure operations (Terraform apply, backups, database migrations) still require explicit verification and cleanup/rollback traps.

---

# 3. Safe Variable Defaults (`set -u` Parameter Expansion)

With `set -u` active, referencing an uninitialized variable triggers `unbound variable` and exits immediately. Parameter expansion solves this cleanly:

| Syntax | Behavior when `var` is Unset | Behavior when `var=""` (Empty) | Common Cloud Use Case |
|---|---|---|---|
| `${var:-default}` | Returns `default` | Returns `default` | `AWS_REGION="${AWS_REGION:-ap-south-1}"` |
| `${var-default}` | Returns `default` | Returns `""` | Respecting intentionally empty strings |
| `${var:=default}` | Sets `var=default` & returns it | Sets `var=default` & returns it | Lazy initialization inside libraries |
| `${var:?err msg}` | Prints `err msg` to stderr & exits | Prints `err msg` to stderr & exits | Enforcing required secrets (`API_KEY`) |

```bash
SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
ENVIRONMENT="${ENVIRONMENT:-development}"
LOG_LEVEL="${LOG_LEVEL:-INFO}"
DEBUG="${DEBUG:-false}"
```

---

# 4. Handling Legitimate Non-Zero Exit Codes (`|| true` vs `if`)

Not every non-zero exit code indicates a crash. For example, `grep` uses three distinct exit statuses:
- `0`: Match found
- `1`: Zero matches found (normal condition!)
- `2`: Fatal error (missing file, bad regex, permission denied)

### Why Blind `|| true` Is Hazardous
```bash
# BAD: Suppresses BOTH "no matches" (1) AND "permission denied / missing file" (2)
grep -q "ERROR" /var/log/app.log || true
```

### Production Pattern: Isolating Expected `1` from Fatal `2+`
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
This guarantees normal empty searches pass while unreadable logs abort immediately with the real status code.

---

# 5. Execution Tracing with `set -x` and Custom `PS4`

Setting `PS4` transforms generic `+ command` trace lines into actionable call-site telemetry containing **filename, line number, and enclosing function**:

```bash
export PS4='+(${BASH_SOURCE}:${LINENO}): ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'

DEBUG="${DEBUG:-false}"
if [[ "$DEBUG" == "true" ]]; then
    set -x
fi
```

Sample output observed during testing:
```text
+(linux-mastery/scripts/22_strict_template.sh:107): main(): line_count=3
+(linux-mastery/scripts/22_strict_template.sh:111): main(): grep -q ERROR /tmp/test.log
```

> [!CAUTION]
> **Credential Exposure Hazard:**  
> `set -x` prints expanded variable values directly to `stderr`. Never enable `set -x` globally around commands handling `AWS_SECRET_ACCESS_KEY`, database passwords, or Bearer tokens. Wrap sensitive blocks with `set +x` prior to credential handling.

---

# 6. Core Project — `22_strict_template.sh`

**Script Path:** [`linux-mastery/scripts/22_strict_template.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/22_strict_template.sh)

### Architecture Flow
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

### Complete Script Source Code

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

### Verified Test Suite Results (`bash -n` + 6 Scenarios)

| Scenario | Command | Observed Exit | Observed Behavior |
|---|---|---|---|
| **Syntax Check** | `bash -n 22_strict_template.sh` | `0` | Zero syntax errors |
| **Help Flag** | `./22_strict_template.sh -h` | `0` | Printed CLI & env override documentation |
| **Clean File** | `./22_strict_template.sh test.log` | `0` | `[INFO] Total lines: 2`, `[INFO] No errors detected` |
| **Missing Arg** | `./22_strict_template.sh` | `2` | Printed `Usage: 22_strict_template.sh <file>` to stderr |
| **Missing File** | `./22_strict_template.sh missing.log` | `1` | `[ERROR] Required file not found: missing_nonexistent.log` |
| **Error Match** | `./22_strict_template.sh err.log` | `0` | `[WARN] Errors detected in file` |
| **Env Override** | `ENVIRONMENT=production LOG_LEVEL=DEBUG ...` | `0` | Logged `Environment: production`, `Log level: DEBUG` |
| **Debug Trace** | `DEBUG=true ./22_strict_template.sh err.log` | `0` | Emitted custom `+(script:line): func():` trace |

---

# 7. Practical Challenges Solved

1. **`set -e` on unhandled failure:** Causes Bash to terminate immediately when a standalone command or right-most pipeline command exits non-zero.
2. **`set -u` unbound check:** Referencing `$UNDEFINED_VAR` with `set -u` emits `UNDEFINED_VAR: unbound variable` to `stderr` and exits with code `1`.
3. **Three safe variable defaults:**
   ```bash
   AWS_REGION="${AWS_REGION:-ap-south-1}"
   ENVIRONMENT="${ENVIRONMENT:-development}"
   LOG_LEVEL="${LOG_LEVEL:-INFO}"
   ```
4. **`|| true` vs `if ! command`:** `|| true` discards all error codes (including fatal permission/missing-file failures), whereas `if ! grep -q ...; then` captures `$?` safely inside a conditional block without triggering `set -e`.
5. **Grep status differentiation:** `status=$?` inside the `else` branch checks `-eq 1` (no match) vs `>= 2` (hard error).
6. **`PS4` tracing:** Customizing `PS4='+(${BASH_SOURCE}:${LINENO}): ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'` pinpoints exact failing line numbers inside functions.

---

# 8. Real-World Connection to Cloud Infrastructure Engineering

| Defensive Mechanism | Cloud / DevOps Application |
|---|---|
| `set -euo pipefail` | Prevents CI/CD deployment jobs from pushing broken artifacts if build or Terraform validation fails mid-pipeline. |
| `${VAR:-default}` / `${VAR:?msg}` | Separates dev/staging/prod configs cleanly while failing fast when required secrets (`TF_VAR_db_password`) are absent. |
| Explicit `grep` exit differentiation | Ensures health-check daemons distinguish "zero error logs" (`1`) from "missing log directory" (`2`). |
| `DEBUG=true` + custom `PS4` | Enables reproducible troubleshooting on failing GitHub Actions / GitLab CI runners without rewriting script code. |

---

# 9. Day 22 Completion Checklist

- [x] Mastered `set -euo pipefail` pillars and `set -e` edge cases.
- [x] Applied safe parameter expansion defaults (`:-`, `-`, `:=`, `:?`).
- [x] Practiced safe exit status inspection (`grep` `0` / `1` / `2+`) instead of indiscriminate `|| true`.
- [x] Configured execution tracing (`set -x`, `set +x`, custom `PS4`) with credential-hygiene awareness.
- [x] Built and validated [`22_strict_template.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/22_strict_template.sh).
- [x] Verified syntax via `bash -n` and executed all 6 functional/failure test scenarios.

---

**Day 278 / 1000 — Mastering Bash Scripting Day 22 / 30**  
**1000 Days. 2 Hours Daily. Build consistently. Automate intelligently. Engineer for reliability.** 🚀

---

## Day 279 / 1000 — Day 23 / 30: Signal Traps, Mutex Locks & Atomic Cleanup
**Date:** December 05, 2026 (Calendar: December 5, 2026 (Saturday))

---

# 1. Today's Learning Objectives & Concurrency Milestone

Even with `set -euo pipefail`, production infrastructure scripts still fail catastrophically when exposed to **real-world concurrency and asynchronous termination signals**:
- A cron job scheduled every 5 minutes takes 8 minutes under load, causing overlapping backup runners to corrupt shared archives.
- An operator hits `CTRL+C` (`SIGINT`) or Kubernetes issues `SIGTERM` during pod eviction, leaving orphaned temporary directories full of secrets on disk.
- Hardcoded temporary filenames (`/tmp/output.txt`) invite race conditions and symlink attacks across multi-user systems.

Today establishes **process lifecycle sovereignty**: catching catchable signals cleanly, managing ephemeral workspaces via `mktemp`, and enforcing mutual exclusion (mutex) locks.

---

# 2. Linux Process Signals & `trap` Lifecycle

| Signal | Number | Trigger | Catchable? | Standard Exit Code |
|---|---|---|---|---|
| **`SIGINT`** | `2` | Interactive interrupt (`CTRL + C`) | Yes | `130` (`128 + 2`) |
| **`SIGTERM`** | `15` | Graceful termination (`kill PID`, `systemd`, Kubernetes eviction) | Yes | `143` (`128 + 15`) |
| **`SIGKILL`** | `9` | Forceful kernel termination (`kill -9 PID`, OOM killer) | **No** | `137` (`128 + 9`) |
| **`EXIT`** | `0` *(pseudo)* | Fires whenever the shell exits (normal or after trapped `INT`/`TERM`) | Yes | Preserves original `$?` |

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

---

# 3. Safe Temporary Workspaces (`mktemp` & `mktemp -d`)

Hardcoded scratch paths like `/tmp/results.txt` create race conditions when concurrent tasks collide and security risks via `/tmp` symlink planting. `mktemp` uses randomized `XXXXXX` templates with restrictive `0700`/`0600` permissions:

```bash
TEMP_FILE=$(mktemp)
TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/atomic_runner.XXXXXX")
```

Paired with `trap cleanup EXIT`, `$TEMP_DIR` is automatically purged on normal exit, unhandled strict-mode errors, `SIGINT`, and `SIGTERM`.

---

# 4. Concurrency Control: `flock` vs Atomic `mkdir`

### A. Advisory File Locking with `flock` (FD 200)
`flock` acquires an advisory kernel lock bound to an **open file description** (not the filename path itself):

```bash
exec 200>"$LOCK_FILE"
if ! flock -n 200; then
    echo "Another instance is already running!"
    exit 1
fi
```
- **Non-blocking (`-n`):** Fails immediately with exit code `1` if another process already holds FD 200.
- **Automatic Kernel Release:** Even if the process crashes with `kill -9` (`SIGKILL`), the Linux kernel closes FD 200 and releases the lock automatically.
- **Why never delete `flock` lock files in `cleanup()`:** Unlinking a shared `flock` lock file while Process B waits allows Process C to create a *different inode* with the same path, letting two processes run simultaneously on different inodes!

### B. Atomic Directory Creation (`mkdir`)
Where `flock` is unavailable (e.g., BSD/macOS without coreutils or Windows Git Bash), `mkdir` is an atomic POSIX filesystem syscall: either it succeeds (`0`) or fails (`1`) if the directory already exists.

| Feature | `flock` (FD 200) | Atomic `mkdir` |
|---|---|---|
| **Kernel Atomicity** | Advisory lock on open file description | Atomic directory creation syscall |
| **Auto-Release on `SIGKILL`** | Yes (kernel closes open FD) | No (directory persists; requires stale PID check `kill -0`) |
| **Delete Lock on Exit?** | **No** (leave file inode intact) | **Yes** (only if `LOCK_OWNED=true`!) |
| **Portability** | GNU/Linux (`util-linux`) | Universal POSIX (Linux, macOS, BSD, Git Bash) |

> [!WARNING]
> **Critical Mutex Ownership Rule:**  
> When using `mkdir` locking with an `EXIT` trap, **only release the lock directory if the current process owns it (`LOCK_OWNED=true`)**! If a rejected second instance cleans up `$LOCK_DIR` on its `exit 1` path, it destroys the active instance's lock.

---

# 5. Core Project — `23_atomic_lock_runner.sh`

**Script Path:** [`linux-mastery/scripts/23_atomic_lock_runner.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/23_atomic_lock_runner.sh)

### Engineered Architecture & Challenge Integrations
1. **Dual-Engine Mutex Strategy:** Uses `exec 200>"$LOCK_FILE"` + `flock -n 200` on Linux hosts where `flock` exists, and transparently falls back to atomic `mkdir` locking with PID tracking + `kill -0` **stale lock recovery** on environments lacking `flock` (such as Git Bash on Windows / macOS).
2. **Ownership-Guarded `cleanup()`:** Enforces `LOCK_OWNED=true` only after exclusive lock acquisition so rejected concurrent runs never unlink the active instance's lock.
3. **Complete Signal Lifecycle:** Catches `SIGINT` (`130`), `SIGTERM` (`143`), and `EXIT`, preserving exit status while removing `$TEMP_DIR`.
4. **CLI Configurability (Level 2 Challenges):**
   - `-l / --lock-file PATH`: Custom lock path
   - `-b / --batches NUM`: Configurable batch count (default `10`)
   - `-d / --delay SEC`: Configurable per-batch delay (default `2`)
   - `-o / --output PATH`: Persist final report outside temporary workspace
   - Timestamped log formatting (`[YYYY-MM-DD HH:MM:SS] [LEVEL] ...`)

### Complete Script Source Code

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

### Verified Execution & Concurrency Test Log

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

# 6. Real-World Cloud Infrastructure Applications

| Concept | Production Cloud Engineering Application |
|---|---|
| `SIGTERM` (`143`) | Kubernetes pod preStop / eviction and systemd `ExecStop` graceful connection draining |
| `SIGINT` (`130`) | Operator interrupt during long CLI migrations triggering state rollback |
| `SIGKILL` (`137`) | Kernel OOM-killer / hard timeout kill (cannot run userspace traps; relies on kernel FD close for `flock`) |
| `mktemp -d` + `EXIT` | Ephemeral Terraform/Ansible staging directories purged automatically on exit |
| `flock -n` (FD 200) | Preventing overlapping EC2 EBS snapshot cron jobs or log-shipping daemons |

---

# 7. Day 23 Completion Checklist

- [x] Mastered Linux signals (`SIGINT`, `SIGTERM`, `SIGKILL`, `EXIT`) and standard exit codes (`130`, `143`).
- [x] Implemented dedicated `cleanup()` handler preserving original exit status across `EXIT`, `INT`, and `TERM`.
- [x] Managed isolated scratch workspaces safely via `mktemp -d`.
- [x] Implemented mutex concurrency control (`flock -n 200` primary + atomic `mkdir` fallback with `LOCK_OWNED` guard and stale PID recovery).
- [x] Built and validated [`23_atomic_lock_runner.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/23_atomic_lock_runner.sh).
- [x] Verified normal execution, simultaneous contention rejection, `SIGTERM` cleanup (`143`), stale lock recovery, and `bash -n` syntax.

---

**Day 279 / 1000 — Linux & Bash Scripting Day 23 / 30 (76.67%)**  
**1000 Days. 2 Hours Daily.** 🚀

---

## Day 280 / 1000 — Day 24 / 30: Structured Logging & Syslog Integration
**Date:** December 06, 2026 (Calendar: December 6, 2026 (Sunday))

---

# 1. Today's Learning Objectives & Observability Milestone

Enterprise cloud infrastructure platforms do not treat `echo "Something failed"` as acceptable telemetry. When scripts run inside cron jobs, Docker entrypoints, CI/CD runners, or systemd units across global regions, logs must be **consistent, filterable, timezone-normalized, stream-separated, and machine-ingestible**.

By completing this session, I will:
- Design a uniform structured log format (`TIMESTAMP [LEVEL] [COMPONENT] MESSAGE`) and JSON structured mode.
- Implement six ordered severity tiers (`DEBUG < INFO < NOTICE < WARN < ERROR < FATAL`) with threshold filtering and runtime updates (`log_set_level`).
- Normalize distributed timelines using ISO 8601 UTC timestamps (`date -u +"%Y-%m-%dT%H:%M:%SZ"`).
- Route operational messages (`DEBUG`–`WARN`) to `stdout` (FD `1`) and critical faults (`ERROR`–`FATAL`) to `stderr` (FD `2`).
- Apply ANSI colors exclusively on interactive terminals (`[[ -t 1 ]]` / `[[ -t 2 ]]`) while honoring `NO_COLOR` and piped streams cleanly.
- Forward logs optionally to Linux syslog (`logger -t ... -p user.<prio>`) and inspect them with `journalctl`.
- Package the library with a multiple-sourcing guard (`STRUCTURED_LOGGER_LOADED`) and validate it via [`test_logger.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/test_logger.sh).

---

# 2. Structured Logging Architecture & Severity Model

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

### Six Standard Log Levels & Syslog Priority Mapping

| Custom Level | Rank | Output FD | Syslog Priority (`user.*`) | Operational Use Case |
|---|---|---|---|---|
| **`DEBUG`** | `0` | `stdout` (1) | `debug` (7) | Variable inspection, trace-level diagnostics |
| **`INFO`** | `1` | `stdout` (1) | `info` (6) | Normal startup, health check pass |
| **`NOTICE`** | `2` | `stdout` (1) | `notice` (5) | Significant normal events (config reload, deploy finish) |
| **`WARN`** | `3` | `stdout` (1) | `warning` (4) | Recoverable threshold breaches (disk > 80%) |
| **`ERROR`** | `4` | `stderr` (2) | `err` (3) | Operation failure (DB timeout, failed upload) |
| **`FATAL`** | `5` | `stderr` (2) | `crit` (2) | Unrecoverable failure (optional `LOG_FATAL_EXIT=1`) |

---

# 3. UTC Timestamps, Stream Separation & TTY Hygiene

1. **ISO 8601 UTC Timestamps (`date -u +"%Y-%m-%dT%H:%M:%SZ"`):**  
   Produces `2026-12-06T10:30:00Z`. UTC eliminates daylight-saving shifts and regional offset drift so logs from `ap-south-1`, `us-east-1`, and `eu-west-1` merge onto a single chronological timeline.
2. **Stream Separation (`>&"$output_fd"`):**  
   Routing `ERROR` and `FATAL` to FD `2` (`stderr`) allows pipelines like `./check.sh > metrics.txt` to stay uncorrupted while alerts surface directly on error streams and Docker's `stderr` log driver.
3. **Interactive TTY & `NO_COLOR` Discipline:**  
   Checking `[[ -t 1 ]]` / `[[ -t 2 ]]` prevents ANSI escape codes (`\033[0;31m`) from polluting piped output (`./script.sh | grep ERROR`), log files, or JSON records, and respects the industry-standard `NO_COLOR` convention.

---

# 4. Syslog & `journald` Integration

The POSIX `logger` utility submits messages to `/dev/log` (consumed by `rsyslogd` or `systemd-journald`):

```bash
# Forward structured message tagged with component and syslog priority
logger -t "$component" -p "user.$priority" -- "$formatted"

# Inspect forwarded logs under systemd
journalctl -t day24-test -n 20
```

*Host Environment Note:* On minimal containers or Windows Git Bash where `logger` / `systemd` is unavailable, `command -v logger >/dev/null 2>&1` skips forwarding cleanly without breaking calling scripts.

---

# 5. Core Project — `24_structured_logger.sh` & Additional Challenges

**Library Path:** [`linux-mastery/scripts/24_structured_logger.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/24_structured_logger.sh)  
**Test Harness:** [`linux-mastery/scripts/test_logger.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/test_logger.sh)

Beyond the core specification, all **5 Additional Challenges** were implemented directly inside `24_structured_logger.sh`:
1. **`LOG_FILE` Persistence:** Appends ANSI-free log lines cleanly to `$LOG_FILE`.
2. **`LOG_FORMAT=json` Mode:** Emits valid JSON objects (`{"timestamp":...,"level":...,"component":...,"message":...}`) with `_json_escape()` handling backslashes, double quotes, tabs, and newlines.
3. **Configurable `LOG_FATAL_EXIT`:** Disabled (`0`) by default so logging remains decoupled from process control; when enabled (`1`), `log_fatal` exits with `$LOG_FATAL_EXIT_CODE`.
4. **Runtime Threshold Mutation (`log_set_level`):** Validates and changes `LOG_LEVEL` dynamically mid-execution.
5. **Custom Component Tags (`log_with_component` & `LOG_COMPONENT`):** Overrides `LOG_TAG` per call or per subsystem.

### Complete Library Source Code (`24_structured_logger.sh`)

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

### Verified Test Suite Output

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

# 6. Knowledge Assessment Answers

1. **Why do production systems use structured logging?**  
   Consistent delimiters/JSON schemas let log shippers (Fluent Bit, CloudWatch Agent, Promtail) index timestamps, severities, and components automatically without brittle custom regexes.
2. **Difference between `DEBUG`, `NOTICE`, `WARN`, and `ERROR`?**  
   `DEBUG` exposes diagnostic internals; `NOTICE` flags notable normal state transitions (reloads/deploys); `WARN` highlights non-fatal degradation (approaching thresholds); `ERROR` records failed operations.
3. **Why use UTC timestamps?**  
   Synchronizes distributed servers across timezones onto a single ambiguity-free timeline (no DST jumps).
4. **Difference between `stdout` and `stderr`?**  
   `stdout` (FD 1) emits normal output/data payloads; `stderr` (FD 2) emits diagnostics and errors independently.
5. **What does `2>&1` do?**  
   Duplicates FD `1` onto FD `2`, merging `stderr` into `stdout` so both streams travel together into a file or pipe.
6. **Why use `[[ -t 1 ]]`?**  
   Tests whether FD 1 is connected to an interactive terminal (TTY), disabling ANSI colors automatically when piped or redirected.
7. **Purpose of `/dev/log`?**  
   Standard UNIX domain socket where user-space applications and `logger` submit syslog messages to the local logging daemon.
8. **Difference between `syslog` and `journald`?**  
   Traditional `syslog` (`rsyslogd`) writes plain-text files under `/var/log/`; `systemd-journald` stores structured, indexed binary logs with unit/PID/boot metadata queried via `journalctl`.
9. **Why use `source` instead of executing a logging library?**  
   Executing runs in a child subshell whose functions vanish on exit; `source` loads functions, associative arrays, and variables into the caller's shell environment.
10. **How does severity threshold filtering work?**  
    Assigns numeric weights (`DEBUG=0 .. FATAL=5`) and short-circuits messages whose severity rank is below `LOG_SEVERITY[$LOG_LEVEL]`.

---

# 7. Day 24 Completion Checklist

- [x] Engineered [`24_structured_logger.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/24_structured_logger.sh) with sourcing guard and strict variable validation.
- [x] Implemented all 6 severity levels, ISO 8601 UTC timestamps, and dynamic `stdout`/`stderr` routing.
- [x] Implemented TTY-aware ANSI colors + `NO_COLOR` support.
- [x] Integrated optional `logger` syslog forwarding + all 5 extension challenges (`LOG_FILE`, `LOG_FORMAT=json`, `LOG_FATAL_EXIT`, `log_set_level`, `log_with_component`).
- [x] Created [`test_logger.sh`](file:///c:/Users/ADMIN/OneDrive/Desktop/1000-days-ai-cloud-infrastructure-journey/linux-mastery/scripts/test_logger.sh) and verified syntax (`bash -n`), stream separation, JSON output, and threshold filtering.

---

**Day 280 / 1000 — Day 24 / 30 Mastering Linux & Bash Scripting**  
**1000 Days. 2 Hours Daily. Keep building. Keep documenting. Keep shipping.** 🚀

---

