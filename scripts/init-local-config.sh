#!/usr/bin/env bash
# Create ~/.config/brian-dashboard/local.json from repo defaults if missing.
set -euo pipefail

CONFIG_DIR="${HOME}/.config/brian-dashboard"
LOCAL_JSON="${CONFIG_DIR}/local.json"
INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi
DEFAULT_JSON="${INSTALL_DIR}/app/apps.json"

mkdir -p "${CONFIG_DIR}"

if [[ -f "${LOCAL_JSON}" ]]; then
    echo "Local config already exists: ${LOCAL_JSON}"
    exit 0
fi

if [[ ! -f "${DEFAULT_JSON}" ]]; then
    echo "ERROR: Default config not found at ${DEFAULT_JSON}" >&2
    exit 1
fi

cp "${DEFAULT_JSON}" "${LOCAL_JSON}"
chmod 600 "${LOCAL_JSON}"
echo "Created local config: ${LOCAL_JSON}"
echo "Edit this file to customise Brian's buttons and URLs (not tracked by git)."
