#!/usr/bin/env bash

# ==============================================================================
# TEST HARNESS : test_logger.sh
# TRACK        : Mastering Linux & Bash Scripting — Day 24/30 (Week 12)
# JOURNEY      : Day 280 / 1000
# PURPOSE      : Verify 24_structured_logger.sh Levels, Streams, TTY & JSON Mode
# USAGE        : ./test_logger.sh
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_PATH="${SCRIPT_DIR}/24_structured_logger.sh"

# Test sourcing & double-sourcing guard
source "$LIB_PATH"
source "$LIB_PATH"

LOG_TAG="day24-test"

log_debug  "Checking configuration variables"
log_info   "Application started successfully"
log_notice "Configuration loaded"
log_warn   "Disk usage reached 80%"
log_error  "Database connection failed"
log_fatal  "Critical service unavailable"

# Component override test
log_with_component NOTICE "nginx-ingress" "Upstream pool reloaded cleanly"

# Runtime threshold change test
log_set_level ERROR
log_warn "This warning must be suppressed after log_set_level ERROR"
log_error "This error remains visible after log_set_level ERROR"

echo "This is normal application output"
