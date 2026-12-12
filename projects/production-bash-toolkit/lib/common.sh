#!/usr/bin/env bash

# ==============================================================================
# LIBRARY  : common.sh
# PROJECT  : production-bash-toolkit (Day 30/30 — Day 286/1000)
# PURPOSE  : Reusable Bash utility functions for production automation scripts
# ==============================================================================

is_non_empty_file() {
    local file="$1"
    [[ -f "$file" && -s "$file" ]]
}

require_command() {
    local cmd="$1"
    if command -v "$cmd" >/dev/null 2>&1; then
        return 0
    else
        echo "ERROR: Required command not found: $cmd" >&2
        return 127
    fi
}

get_file_extension() {
    local filename="$1"
    [[ "$filename" == *.* ]] || return 1
    printf '%s\n' "${filename##*.}"
}
