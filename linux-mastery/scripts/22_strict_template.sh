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
