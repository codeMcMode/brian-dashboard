#!/usr/bin/env bash
# Brian Dashboard — robust git update from GitHub (reset --hard, backup, verify, rollback)
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/.." && -f "${SCRIPT_DIR}/../app/index.html" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

LOG_DIR="${HOME}/.local/share/brian-dashboard/logs"
LOG_FILE="${LOG_DIR}/update.log"
BACKUP_DIR="${HOME}/.local/share/brian-dashboard/backups"
CONFIG_DIR="${HOME}/.config/brian-dashboard"
LOCAL_JSON="${CONFIG_DIR}/local.json"

mkdir -p "${LOG_DIR}" "${BACKUP_DIR}" "${CONFIG_DIR}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}"
}

verify_installation() {
    [[ -f "${INSTALL_DIR}/app/index.html" ]] || return 1
    [[ -f "${INSTALL_DIR}/app/app.js" ]] || return 1
    [[ -f "${INSTALL_DIR}/scripts/launch-dashboard.sh" ]] || return 1
    return 0
}

restore_backup() {
    local backup_path="$1"
    if [[ ! -d "${backup_path}/app" ]] || [[ ! -d "${backup_path}/scripts" ]]; then
        log "ERROR: Backup incomplete at ${backup_path}"
        return 1
    fi
    rm -rf "${INSTALL_DIR}/app" "${INSTALL_DIR}/scripts"
    cp -a "${backup_path}/app" "${INSTALL_DIR}/app"
    cp -a "${backup_path}/scripts" "${INSTALL_DIR}/scripts"
    chmod +x "${INSTALL_DIR}/scripts/"*.sh 2>/dev/null || true
    chmod +x "${INSTALL_DIR}/scripts/"*.py 2>/dev/null || true
    log "Restored from backup: ${backup_path}"
    return 0
}

prune_backups() {
    ls -1dt "${BACKUP_DIR}"/backup-* 2>/dev/null | tail -n +8 | xargs rm -rf 2>/dev/null || true
}

# Ensure local config exists (never stored in git)
bash "${INSTALL_DIR}/scripts/init-local-config.sh" >> "${LOG_FILE}" 2>&1 || true

log "========== Update started =========="

if [[ ! -d "${INSTALL_DIR}/.git" ]]; then
    log "ERROR: ${INSTALL_DIR} is not a git repository."
    echo "UPDATE_FAILED:Not a git repository."
    exit 1
fi

cd "${INSTALL_DIR}"

REMOTE_BRANCH="main"
if ! git show-ref --verify --quiet "refs/remotes/origin/main"; then
    if git show-ref --verify --quiet "refs/remotes/origin/master"; then
        REMOTE_BRANCH="master"
    else
        log "ERROR: No origin/main or origin/master found."
        echo "UPDATE_FAILED:Remote branch not found."
        exit 1
    fi
fi

LOCAL_HASH="$(git rev-parse HEAD)"
log "Fetching origin/${REMOTE_BRANCH}..."
if ! git fetch origin "${REMOTE_BRANCH}" >> "${LOG_FILE}" 2>&1; then
    log "ERROR: git fetch failed."
    echo "UPDATE_FAILED:Could not reach GitHub."
    exit 1
fi

REMOTE_HASH="$(git rev-parse "origin/${REMOTE_BRANCH}")"

if [[ "${LOCAL_HASH}" == "${REMOTE_HASH}" ]]; then
    log "Already up to date (${LOCAL_HASH:0:8})."
    echo "UPDATE_OK:Already up to date."
    exit 0
fi

# Backup before applying update
BACKUP_NAME="backup-$(date '+%Y%m%d-%H%M%S')"
BACKUP_PATH="${BACKUP_DIR}/${BACKUP_NAME}"
mkdir -p "${BACKUP_PATH}"
cp -a "${INSTALL_DIR}/app" "${BACKUP_PATH}/app"
cp -a "${INSTALL_DIR}/scripts" "${BACKUP_PATH}/scripts"
log "Backed up app/ and scripts/ to ${BACKUP_PATH}"

log "Applying update ${LOCAL_HASH:0:8} -> ${REMOTE_HASH:0:8} (git reset --hard)"
if ! git reset --hard "origin/${REMOTE_BRANCH}" >> "${LOG_FILE}" 2>&1; then
    log "ERROR: git reset --hard failed. Rolling back..."
    restore_backup "${BACKUP_PATH}" || true
    echo "UPDATE_FAILED:Update failed. The previous version is still running."
    exit 1
fi

chmod +x "${INSTALL_DIR}/scripts/"*.sh 2>/dev/null || true
chmod +x "${INSTALL_DIR}/scripts/"*.py 2>/dev/null || true

# Re-ensure local config (not touched by git)
bash "${INSTALL_DIR}/scripts/init-local-config.sh" >> "${LOG_FILE}" 2>&1 || true

if ! verify_installation; then
    log "ERROR: Verification failed after update. Rolling back..."
    restore_backup "${BACKUP_PATH}" || true
    echo "UPDATE_FAILED:Update failed. The previous version is still running."
    exit 1
fi

# Quick HTTP server smoke test (optional)
PORT="${BRIAN_DASHBOARD_PORT:-8888}"
if command -v curl &>/dev/null; then
    if pgrep -f "python3 -m http.server ${PORT}" &>/dev/null; then
        if ! curl -sf --max-time 3 "http://127.0.0.1:${PORT}/" >/dev/null 2>&1; then
            log "WARNING: Dashboard HTTP server not responding after update (may need restart)."
        fi
    fi
fi

prune_backups
log "Update successful (${REMOTE_HASH:0:8}). Local config preserved at ${LOCAL_JSON}"
log "========== Update finished =========="
echo "UPDATE_OK:Dashboard updated successfully."
