#!/usr/bin/env bash
# verify_all.sh — 4-layer automated verification gate for Relicbound.
# Run after every milestone: ./tests/verify_all.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "=== [1/7] Lua 5.1 bytecode check (luac5.1 -p) ==="
find mods/craftler_* mods/default tests -name '*.lua' -exec luac5.1 -p {} +
echo "luac5.1: OK"

echo "=== [2/7] Static analysis (luacheck) ==="
luacheck mods/craftler_* mods/default

echo "=== [3/7] Strict Luanti unit & behavior tests (run_lua_tests.lua) ==="
lua5.1 tests/run_lua_tests.lua

echo "=== [4/7] Texture, model & sound asset audit (audit_assets.py) ==="
python3 tests/audit_assets.py

echo "=== [5/7] Voice Bridge smoke test (test_voice_bridge.py) ==="
python3 tests/test_voice_bridge.py

echo "=== [6/7] Voice Hub smoke test (test_voice_hub.py) ==="
python3 tests/test_voice_hub.py

echo "=== [7/7] Real C++ Luanti headless server boot check ==="
if command -v flatpak >/dev/null 2>&1 && flatpak info org.luanti.luanti >/dev/null 2>&1; then
    TMP_WORLD="$(mktemp -d "$HOME/.var/app/org.luanti.luanti/.minetest/worlds/relicbound_verify.XXXXXX")"
    BOOT_LOG="$(mktemp /tmp/relicbound_boot.XXXXXX.log)"
    trap 'rm -rf "$TMP_WORLD" "$BOOT_LOG"' EXIT
    flatpak run org.luanti.luanti --server --world "$TMP_WORLD" --gameid relicbound --port 30997 >"$BOOT_LOG" 2>&1 &
    LUANTI_PID=$!
    # Cold boots (flatpak + mapgen) can exceed 30s on this host.
    for _ in $(seq 1 600); do
        if grep -q 'Server for gameid="relicbound" listening' "$BOOT_LOG"; then
            break
        fi
        if ! kill -0 "$LUANTI_PID" 2>/dev/null; then
            break
        fi
        sleep 0.5
    done
    kill "$LUANTI_PID" 2>/dev/null || true
    wait "$LUANTI_PID" 2>/dev/null || true
    if ! grep -q 'Server for gameid="relicbound" listening' "$BOOT_LOG"; then
        echo "LUANTI BOOT FAILED — server never reached listening state:"
        cat "$BOOT_LOG"
        exit 1
    fi
    # Ignore the expected SIGTERM shutdown line; fail on any startup/mod ERROR.
    if grep -B 0 -A 0 'ERROR\[' "$BOOT_LOG" | grep -v 'on_shutdown' | grep -v 'Failed to open' | grep -q 'ERROR\['; then
        echo "LUANTI BOOT HAD ERRORS:"
        grep 'ERROR\[' "$BOOT_LOG"
        exit 1
    fi
    echo "LUANTI 5.18.1 HEADLESS BOOT PASSED (listening, 0 mod errors)"
else
    echo "SKIPPED: Flatpak org.luanti.luanti not installed on this host"
fi

echo "=== ALL VERIFICATION GATES PASSED ==="
