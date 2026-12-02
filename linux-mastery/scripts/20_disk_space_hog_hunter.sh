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
