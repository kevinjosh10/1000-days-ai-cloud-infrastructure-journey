#!/usr/bin/env bash

# ==============================================================================
# PROJECT  : 29_deploy_service.sh
# TRACK    : Mastering Linux & Shell Scripting — Day 29/30 (Week 12)
# JOURNEY  : Day 285 / 1000
# PURPOSE  : Enterprise Release-Based Deployment Engine with Atomic Switch & Rollback
# USAGE    : REPO_URL=<url> ./29_deploy_service.sh
# ==============================================================================

set -Eeuo pipefail

# ==========================================
# 1. CONFIGURATION
# ==========================================
APP_NAME="${APP_NAME:-myapp}"
REPO_URL="${REPO_URL:?Set REPO_URL}"
BRANCH="${BRANCH:-main}"

BASE_DIR="${BASE_DIR:-/var/www/myapp}"
RELEASES_DIR="$BASE_DIR/releases"
SHARED_DIR="$BASE_DIR/shared"
CURRENT="$BASE_DIR/current"

SERVICE="${SERVICE:-myapp}"
PORT="${PORT:-8080}"
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:$PORT/health}"

EXPECTED_COMMIT="${EXPECTED_COMMIT:-}"
MIN_DISK_MB=500

NEW_RELEASE=""
PREVIOUS_RELEASE=""
SWITCHED=0
HEALTHY=0

# ==========================================
# 2. LOGGING
# ==========================================
log() {
    echo "[$(date -Is)] $*"
}

die() {
    log "ERROR: $*"
    exit 1
}

# ==========================================
# 3. ROLLBACK
# ==========================================
rollback() {
    log "Starting rollback..."

    if [[ -n "$PREVIOUS_RELEASE" && -d "$PREVIOUS_RELEASE" ]]; then
        ln -s "$PREVIOUS_RELEASE" "$BASE_DIR/rollback_tmp"
        mv -Tf "$BASE_DIR/rollback_tmp" "$CURRENT"
        systemctl restart "$SERVICE" || true
        log "Previous release restored"
    else
        log "No previous release available"
    fi
}

# ==========================================
# 4. ERROR HANDLING
# ==========================================
on_error() {
    local exit_code=$?
    trap - ERR

    if (( SWITCHED == 1 && HEALTHY == 0 )); then
        rollback
    fi

    log "Deployment failed with exit code $exit_code"
    exit "$exit_code"
}

trap on_error ERR

# ==========================================
# 5. PRE-FLIGHT CHECKS
# ==========================================
preflight() {
    log "Running pre-flight checks"

    for cmd in git curl df awk ss systemctl; do
        command -v "$cmd" >/dev/null 2>&1 || die "Missing dependency: $cmd"
    done

    [[ $EUID -eq 0 ]] || die "Run with appropriate deployment privileges"

    systemctl cat "$SERVICE" >/dev/null || die "Service does not exist: $SERVICE"

    mkdir -p "$RELEASES_DIR" "$SHARED_DIR"

    local available
    available=$(df -Pm "$BASE_DIR" | awk 'NR==2 {print $4}')
    (( available >= MIN_DISK_MB )) || die "Insufficient disk space"

    log "Pre-flight checks passed"
}

# ==========================================
# 6. GIT DEPLOYMENT
# ==========================================
clone_release() {
    log "Cloning application repository"

    local commit_dir
    commit_dir=$(mktemp -d "$BASE_DIR/.clone.XXXXXX")

    git clone --depth 1 --branch "$BRANCH" "$REPO_URL" "$commit_dir"

    local actual_commit
    actual_commit=$(git -C "$commit_dir" rev-parse HEAD)

    if [[ -n "$EXPECTED_COMMIT" && "$actual_commit" != "$EXPECTED_COMMIT" ]]; then
        rm -rf "$commit_dir"
        die "Git commit verification failed"
    fi

    NEW_RELEASE="$RELEASES_DIR/${actual_commit}"

    if [[ -e "$NEW_RELEASE" ]]; then
        rm -rf "$commit_dir"
        die "Release already exists: $NEW_RELEASE"
    fi

    mv "$commit_dir" "$NEW_RELEASE"
    log "Release prepared: $actual_commit"
}

# ==========================================
# 7. CONFIGURATION
# ==========================================
configure_release() {
    log "Preparing application configuration"

    if [[ -f "$SHARED_DIR/.env" ]]; then
        ln -s "$SHARED_DIR/.env" "$NEW_RELEASE/.env"
    else
        die "Missing shared .env file"
    fi

    if [[ -f "$NEW_RELEASE/config.template" ]]; then
        command -v envsubst >/dev/null || die "envsubst is required"

        set -a
        source "$SHARED_DIR/.env"
        set +a

        envsubst < "$NEW_RELEASE/config.template" > "$NEW_RELEASE/config.yml"
    fi

    chmod 600 "$SHARED_DIR/.env"
}

# ==========================================
# 8. APPLICATION VALIDATION
# ==========================================
validate_release() {
    log "Validating application"

    if [[ -f "$NEW_RELEASE/requirements.txt" ]]; then
        command -v python3 >/dev/null || die "Python3 is missing"
        python3 -m py_compile "$NEW_RELEASE/app.py" || die "Python syntax validation failed"
    fi

    if [[ -x "$NEW_RELEASE/preflight.sh" ]]; then
        "$NEW_RELEASE/preflight.sh"
    fi

    # Migrations must be backward-compatible.
    if [[ -x "$NEW_RELEASE/migrate.sh" ]]; then
        "$NEW_RELEASE/migrate.sh"
    fi
}

# ==========================================
# 9. ATOMIC RELEASE SWITCH
# ==========================================
switch_release() {
    log "Switching production release"

    if [[ -L "$CURRENT" ]]; then
        PREVIOUS_RELEASE=$(readlink -f "$CURRENT")
    elif [[ -e "$CURRENT" ]]; then
        die "Current path exists but is not a symlink"
    fi

    ln -s "$NEW_RELEASE" "$BASE_DIR/current_tmp"
    mv -Tf "$BASE_DIR/current_tmp" "$CURRENT"

    SWITCHED=1
    log "Release switched"
}

# ==========================================
# 10. SERVICE RESTART
# ==========================================
restart_service() {
    log "Restarting service"

    systemctl restart "$SERVICE"
    systemctl is-active --quiet "$SERVICE" || die "Service failed to start"
}

# ==========================================
# 11. HEALTH VERIFICATION
# ==========================================
health_check() {
    log "Checking application health"

    for attempt in {1..30}; do
        if curl -fsS "$HEALTH_URL" >/dev/null; then
            HEALTHY=1
            log "Application is healthy"
            return 0
        fi

        log "Waiting for health check: $attempt/30"
        sleep 1
    done

    die "Health check failed after 30 seconds"
}

# ==========================================
# 12. MAIN DEPLOYMENT
# ==========================================
main() {
    log "Starting $APP_NAME deployment"

    preflight
    clone_release
    configure_release
    validate_release
    switch_release
    restart_service
    health_check

    log "Deployment completed successfully"
    log "Active release: $NEW_RELEASE"
}

main "$@"
