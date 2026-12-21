#!/bin/bash
# ===========================================================================
# Play-Relicbound-Mac.command — macOS (Intel & Apple Silicon) 1-click
# installer & launcher for Relicbound. Double-click in Finder or run in Terminal.
#
# - Auto-detects Intel (x86_64) vs Apple Silicon (arm64) and installs Luanti
#   automatically into ~/Applications/Luanti.app (no Homebrew required!).
# - Downloads the latest Relicbound main.zip into ~/Library/Application Support/
#   minetest/games/relicbound (replacing any old copy).
# - Configures Minecraft-style controls, LAN NPC LLM, and Voice Bridge.
# - Launches Luanti with the Relicbound game selected.
# ===========================================================================
set -e

GAME_ID="relicbound"
LUANTI_VERSION="5.18.1"
REPO_ZIP_URL="https://github.com/paridoth/relicbound/archive/refs/heads/main.zip"
MINETEST_DIR="$HOME/Library/Application Support/minetest"
GAMES_DIR="$MINETEST_DIR/games"
GAME_DIR="$GAMES_DIR/$GAME_ID"

echo "=== Relicbound launcher (macOS) ================================"

# ---------------------------------------------------------------------------
# 1) Luanti engine — locate existing app or auto-download official macOS zip.
# ---------------------------------------------------------------------------
find_luanti_app() {
	for candidate in \
		"/Applications/Luanti.app" \
		"/Applications/luanti.app" \
		"$HOME/Applications/Luanti.app" \
		"$HOME/Applications/luanti.app"; do
		if [ -d "$candidate" ]; then
			echo "$candidate"
			return 0
		fi
	done
	return 1
}

LUANTI_APP="$(find_luanti_app || true)"
if [ -z "$LUANTI_APP" ]; then
	ARCH="$(uname -m)"
	if [ "$ARCH" = "arm64" ]; then
		LUANTI_ZIP_URL="https://github.com/luanti-org/luanti/releases/download/${LUANTI_VERSION}/luanti_${LUANTI_VERSION}_macos12.3_arm64.zip"
	else
		LUANTI_ZIP_URL="https://github.com/luanti-org/luanti/releases/download/${LUANTI_VERSION}/luanti_${LUANTI_VERSION}_macos12.3_x86_64.zip"
	fi
	echo "Luanti not found — downloading Luanti ${LUANTI_VERSION} (${ARCH})..."
	mkdir -p "$HOME/Applications"
	LUANTI_TMP_ZIP="$(mktemp /tmp/luanti_mac.XXXXXX.zip)"
	LUANTI_STAGE="$(mktemp -d /tmp/luanti_stage.XXXXXX)"
	if curl -L --fail --progress-bar -o "$LUANTI_TMP_ZIP" "$LUANTI_ZIP_URL"; then
		unzip -q -o "$LUANTI_TMP_ZIP" -d "$LUANTI_STAGE"
		FOUND_APP="$(find "$LUANTI_STAGE" -maxdepth 3 -iname 'luanti.app' -type d | head -n 1)"
		if [ -n "$FOUND_APP" ]; then
			rm -rf "$HOME/Applications/Luanti.app" "$HOME/Applications/luanti.app"
			mv "$FOUND_APP" "$HOME/Applications/Luanti.app"
			xattr -dr com.apple.quarantine "$HOME/Applications/Luanti.app" 2>/dev/null || true
			echo "Installed Luanti to $HOME/Applications/Luanti.app"
		fi
	elif command -v brew >/dev/null 2>&1; then
		echo "Direct download failed — trying Homebrew..."
		brew install --cask luanti || true
	fi
	rm -rf "$LUANTI_STAGE" "$LUANTI_TMP_ZIP"
	LUANTI_APP="$(find_luanti_app || true)"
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
set_conf "craftler_npc.llm_model" "qwen3-8b"
set_conf "craftler_npc.voice_enabled" "true"
set_conf "craftler_npc.voice_url" "http://127.0.0.1:8765"
set_conf "keymap_inventory" "KEY_KEY_E"
set_conf "keymap_special1" "KEY_LCONTROL"
set_conf "keymap_sneak" "KEY_LSHIFT"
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
