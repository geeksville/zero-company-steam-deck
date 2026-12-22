#!/usr/bin/env bash
# Star Wars: Zero Company - Steam Deck Optimization Mod Installer (Native Only / No Frame Gen)
# Works standalone via:
#   curl -fsSL https://raw.githubusercontent.com/leviritchie/zero-company-steam-deck/main/install_no_framegen.sh | bash
# Or from a local clone / extracted release folder:
#   ./install_no_framegen.sh ["/optional/path/to/Star Wars Zero Company"]
set -euo pipefail

REPO="leviritchie/zero-company-steam-deck"
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/install.sh" ]; then
  exec bash "$SCRIPT_DIR/install.sh" --no-framegen "$@"
else
  exec bash <(curl -fsSL "https://raw.githubusercontent.com/${REPO}/main/install.sh") --no-framegen "$@"
fi
