#!/bin/bash
# ===========================================================================
# Play-Relicbound-Mac.command — macOS (M1/Apple Silicon) 1-click installer &
# launcher for Relicbound. Double-click in Finder or run from Terminal.
#
# - Ensures Luanti is installed (/Applications/Luanti.app or via Homebrew).
# - Downloads the latest Relicbound main.zip into ~/Library/Application Support/
#   minetest/games/relicbound (replacing any old copy).
# - Launches Luanti with the Relicbound game selected.
# ===========================================================================
set -e

GAME_ID="relicbound"
REPO_ZIP_URL="https://github.com/paridoth/relicbound/archive/refs/heads/main.zip"
MINETEST_DIR="$HOME/Library/Application Support/minetest"
GAMES_DIR="$MINETEST_DIR/games"
GAME_DIR="$GAMES_DIR/$GAME_ID"

echo "=== Relicbound launcher (macOS) ================================"

# ---------------------------------------------------------------------------
# 1) Luanti engine — check for the app bundle; install via Homebrew if missing.
# ---------------------------------------------------------------------------
LUANTI_APP=""
if [ -d "/Applications/Luanti.app" ]; then
	LUANTI_APP="/Applications/Luanti.app"
elif [ -d "$HOME/Applications/Luanti.app" ]; then
	LUANTI_APP="$HOME/Applications/Luanti.app"
else
	echo "Luanti not found — installing via Homebrew..."
	if command -v brew >/dev/null 2>&1; then
		brew install --cask luanti || true
	else
		echo ""
		echo "Homebrew is not installed. Install Luanti manually:"
		echo "  1) Install Homebrew: https://brew.sh"
		echo "  2) Then run: brew install --cask luanti"
		echo "Or download Luanti directly from https://www.luanti.org/"
		echo ""
	fi
	if [ -d "/Applications/Luanti.app" ]; then
		LUANTI_APP="/Applications/Luanti.app"
	elif [ -d "$HOME/Applications/Luanti.app" ]; then
		LUANTI_APP="$HOME/Applications/Luanti.app"
	fi
fi

if [ -z "$LUANTI_APP" ]; then
	echo ""
	echo "ERROR: Luanti.app not found after install attempt."
	echo "Get it from https://www.luanti.org/ or run: brew install --cask luanti"
	read -r -p "Press Enter to close..." _
	exit 1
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
# 3) Configure LAN NPC LLM endpoint in minetest.conf (safe/idempotent).
# ---------------------------------------------------------------------------
CONF_FILE="$MINETEST_DIR/minetest.conf"
touch "$CONF_FILE"
set_conf() {
	local key="$1" val="$2"
	if grep -qE "^${key}[[:space:]]*=" "$CONF_FILE"; then
		sed -i '' -E "s|^${key}[[:space:]]*=.*|${key} = ${val}|" "$CONF_FILE"
	else
		printf '%s = %s\n' "$key" "$val" >> "$CONF_FILE"
	fi
}
set_conf "secure.http_mods" "craftler_npc"
set_conf "craftler_npc.llm_url" "http://100.83.48.106:8080/v1/chat/completions"
set_conf "craftler_npc.llm_model" "llama-3.1-8b-instruct"
set_conf "craftler_npc.voice_enabled" "true"
set_conf "craftler_npc.voice_url" "http://127.0.0.1:8765"
if ! grep -qE "^craftler_npc\.llm_api_key[[:space:]]*=" "$CONF_FILE"; then
	LLM_KEY="${RELICBOUND_LLM_KEY:-}"
	if [ -z "$LLM_KEY" ] && [ -t 0 ]; then
		read -r -p "Enter LAN NPC LLM API key (or press Enter to skip for offline mode): " LLM_KEY
	fi
	if [ -n "$LLM_KEY" ]; then
		set_conf "craftler_npc.llm_api_key" "$LLM_KEY"
	fi
fi

# ---------------------------------------------------------------------------
# 4) Voice Bridge venv (TTS + Mic STT, automatic when python3 is installed).
# ---------------------------------------------------------------------------
VOICE_VENV="$MINETEST_DIR/voice-venv"
if command -v python3 >/dev/null 2>&1; then
	if [ ! -x "$VOICE_VENV/bin/python" ]; then
		echo "Setting up Voice Bridge (first-time STT/TTS setup)..."
		python3 -m venv "$VOICE_VENV" || true
		"$VOICE_VENV/bin/pip" install -q faster-whisper sounddevice numpy || true
	fi
	if [ -x "$VOICE_VENV/bin/python" ]; then
		pkill -f "tools/voice_bridge.py" >/dev/null 2>&1 || true
		nohup "$VOICE_VENV/bin/python" "$GAME_DIR/tools/voice_bridge.py" >/tmp/relicbound_voice.log 2>&1 &
	fi
fi

# ---------------------------------------------------------------------------
# 5) Launch Luanti with the Relicbound game selected.
# ---------------------------------------------------------------------------
echo "Starting Luanti..."
open "$LUANTI_APP" --args --gameid "$GAME_ID"
