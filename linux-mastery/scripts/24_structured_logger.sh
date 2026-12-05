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

    # Enable ANSI colors only on interactive TTYs when NO_COLOR is unset/empty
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
