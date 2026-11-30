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
    # Use pipe delimiter | to avoid leaning toothpick syndrome with http://
    sed "${SED_INPLACE[@]}" -E "s|proxy_pass [^;]+;|proxy_pass ${NEW_UPSTREAM};|" "$CONFIG_FILE"
fi

# C. Inject Reverse Proxy Forwarding Headers (Idempotent)
if [[ "$INJECT_HEADERS" == true ]]; then
    if grep -q "proxy_set_header Host" "$CONFIG_FILE"; then
        echo -e "${YELLOW}[WARN] Proxy headers already present. Skipping insertion.${RESET}"
    else
        echo -e "${BLUE}[INFO]${RESET} Injecting standard reverse proxy forwarding headers..."
        # Append headers immediately after proxy_pass directive using sed 'a'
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
        # Append SSL directives immediately after server_name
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
