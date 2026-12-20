#!/bin/bash
# ===========================================================================
# install-relicbound-linux.sh — Linux 1-click installer/launcher for Relicbound.
# Uses Flatpak Luanti (org.luanti.luanti). Run with: ./install-relicbound-linux.sh
#
# - Installs org.luanti.luanti via flatpak if missing.
# - Pulls the latest Relicbound main.zip into ~/.var/app/org.luanti.luanti/
#   .minetest/games/relicbound (replacing any old copy).
# - Sets the flatpak filesystem override so the game dir is visible, then
#   launches flatpak run org.luanti.luanti with Relicbound selected.
# ===========================================================================
set -e

APP_ID="org.luanti.luanti"
GAME_ID="relicbound"
REPO_ZIP_URL="https://github.com/paridoth/relicbound/archive/refs/heads/main.zip"
MINETEST_DIR="$HOME/.var/app/$APP_ID/.minetest"
GAMES_DIR="$MINETEST_DIR/games"
GAME_DIR="$GAMES_DIR/$GAME_ID"

echo "=== Relicbound launcher (Linux / Flatpak) ======================"

# ---------------------------------------------------------------------------
# 1) Luanti engine — install via flatpak if missing.
# ---------------------------------------------------------------------------
if ! flatpak info "$APP_ID" >/dev/null 2>&1; then
	echo "Luanti not found — installing $APP_ID via flatpak..."
	flatpak install -y --noninteractive flathub "$APP_ID" \
		|| { echo "ERROR: flatpak install failed. Is flatpak installed?"; exit 1; }
fi

# ---------------------------------------------------------------------------
# 2) Relicbound game — fetch latest main.zip and replace games/relicbound.
# ---------------------------------------------------------------------------
echo "Installing latest Relicbound game (main branch)..."
mkdir -p "$GAMES_DIR"
TMP_ZIP="$(mktemp /tmp/relicbound_main.XXXXXX.zip)"
STAGE_DIR="$(mktemp -d /tmp/relicbound_stage.XXXXXX)"
curl -L --fail -o "$TMP_ZIP" "$REPO_ZIP_URL"
unzip -q -o "$TMP_ZIP" -d "$STAGE_DIR"
SRC_DIR="$(find "$STAGE_DIR" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
rm -rf "$GAME_DIR"
mv "$SRC_DIR" "$GAME_DIR"
rm -rf "$STAGE_DIR" "$TMP_ZIP"
echo "Game updated at $GAME_DIR"

# ---------------------------------------------------------------------------
# 3) Flatpak override so the sandbox can see the game directory.
# ---------------------------------------------------------------------------
flatpak override --user "$APP_ID" \
	--filesystem="$HOME/.var/app/$APP_ID/.minetest" || true

# ---------------------------------------------------------------------------
# 4) Launch Luanti with the Relicbound game selected.
# ---------------------------------------------------------------------------
echo "Starting Luanti..."
flatpak run "$APP_ID" --gameid "$GAME_ID"
