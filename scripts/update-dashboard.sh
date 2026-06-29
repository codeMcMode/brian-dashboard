#!/usr/bin/env bash
# Brian Dashboard — safe git pull update (boot-time recommended)
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

LOG_DIR="${HOME}/.local/share/brian-dashboard/logs"
LOG_FILE="${LOG_DIR}/update.log"
BACKUP_DIR="${HOME}/.local/share/brian-dashboard/backups"

mkdir -p "${LOG_DIR}" "${BACKUP_DIR}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}"
}

log "Update started."

if [[ ! -d "${INSTALL_DIR}/.git" ]]; then
    log "ERROR: ${INSTALL_DIR} is not a git repository. Clone from GitHub first."
    exit 1
fi

cd "${INSTALL_DIR}"

# Backup current version
BACKUP_NAME="backup-$(date '+%Y%m%d-%H%M%S')"
cp -a "${INSTALL_DIR}/app" "${BACKUP_DIR}/${BACKUP_NAME}"
log "Backed up app/ to ${BACKUP_DIR}/${BACKUP_NAME}"

# Fetch and pull
git fetch origin 2>&1 | tee -a "${LOG_FILE}"

CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
REMOTE_BRANCH=""

if git show-ref --verify --quiet "refs/remotes/origin/main"; then
    REMOTE_BRANCH="main"
elif git show-ref --verify --quiet "refs/remotes/origin/master"; then
    REMOTE_BRANCH="master"
else
    log "ERROR: No main or master branch found on remote."
    exit 1
fi

LOCAL_HASH="$(git rev-parse HEAD)"
REMOTE_HASH="$(git rev-parse "origin/${REMOTE_BRANCH}")"

if [[ "${LOCAL_HASH}" == "${REMOTE_HASH}" ]]; then
    log "Already up to date (${LOCAL_HASH:0:8})."
    exit 0
fi

log "Updating ${LOCAL_HASH:0:8} -> ${REMOTE_HASH:0:8}..."

if git pull origin "${REMOTE_BRANCH}" 2>&1 | tee -a "${LOG_FILE}"; then
    log "Update successful."
    chmod +x "${INSTALL_DIR}/scripts/"*.sh 2>/dev/null || true
    chmod +x "${INSTALL_DIR}/scripts/"*.py 2>/dev/null || true

    # Keep only last 5 backups
    ls -1dt "${BACKUP_DIR}"/backup-* 2>/dev/null | tail -n +6 | xargs rm -rf 2>/dev/null || true
    exit 0
else
    log "ERROR: git pull failed. Restoring backup..."
    rm -rf "${INSTALL_DIR}/app"
    cp -a "${BACKUP_DIR}/${BACKUP_NAME}" "${INSTALL_DIR}/app"
    log "Restored from backup. Dashboard unchanged."
    exit 1
fi
