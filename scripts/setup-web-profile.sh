#!/usr/bin/env bash
# One-time setup for Brian's external-website Chrome profile (web-profile).
# Sets homepage and a "Brian Home" bookmark pointing at the dashboard.
set -euo pipefail

WEB_PROFILE="${HOME}/.config/brian-dashboard/web-profile"
DEFAULT_DIR="${WEB_PROFILE}/Default"
PORT="${BRIAN_DASHBOARD_PORT:-8888}"
DASHBOARD_HOME="http://127.0.0.1:${PORT}/"

mkdir -p "${DEFAULT_DIR}"

if [[ ! -f "${DEFAULT_DIR}/Bookmarks" ]]; then
    cat > "${DEFAULT_DIR}/Bookmarks" <<EOF
{
   "checksum": "",
   "roots": {
      "bookmark_bar": {
         "children": [
            {
               "date_added": "0",
               "guid": "brian-home-001",
               "id": "1",
               "name": "🏠 Brian Home",
               "type": "url",
               "url": "${DASHBOARD_HOME}"
            }
         ],
         "date_added": "0",
         "date_modified": "0",
         "guid": "bookmark-bar-root",
         "id": "2",
         "name": "Bookmarks bar",
         "type": "folder"
      },
      "other": {
         "children": [],
         "date_added": "0",
         "date_modified": "0",
         "guid": "other-root",
         "id": "3",
         "name": "Other bookmarks",
         "type": "folder"
      },
      "synced": {
         "children": [],
         "date_added": "0",
         "date_modified": "0",
         "guid": "synced-root",
         "id": "4",
         "name": "Mobile bookmarks",
         "type": "folder"
      }
   },
   "version": 1
}
EOF
    echo "Created bookmark: 🏠 Brian Home → ${DASHBOARD_HOME}"
fi

if [[ ! -f "${DEFAULT_DIR}/Preferences" ]]; then
    cat > "${DEFAULT_DIR}/Preferences" <<EOF
{
   "homepage": "${DASHBOARD_HOME}",
   "homepage_is_newtabpage": false,
   "bookmark_bar": {
      "show_on_all_tabs": true
   },
   "distribution": {
      "skip_first_run_ui": true
   }
}
EOF
    echo "Set homepage to ${DASHBOARD_HOME}"
else
    echo "Preferences already exist — homepage not overwritten."
    echo "Manually set homepage to: ${DASHBOARD_HOME}"
fi

echo ""
echo "Web profile ready at: ${WEB_PROFILE}"
echo "Brian can close external sites with the X button to reveal the dashboard."
echo "Use the 🏠 Brian Home bookmark to return to the dashboard from the web browser."
