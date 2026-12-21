#!/usr/bin/env python3
"""Automated smoke test for tools/voice_bridge.py (HTTP + in-memory Whisper STT)."""

import json
import os
import sys
import threading
import time
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))

import voice_bridge  # noqa: E402


def main():
    port = 18765
    server = voice_bridge.http.server.ThreadingHTTPServer(("127.0.0.1", port), voice_bridge.VoiceHandler)
    t = threading.Thread(target=server.serve_forever, daemon=True)
    t.start()
    time.sleep(0.1)

    try:
        # 1) /health check
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/health", timeout=5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            assert data.get("ok") is True, f"/health failed: {data}"

        # 2) /speak check (empty text no-op so it doesn't blare audio during automated runs)
        req = urllib.request.Request(
            f"http://127.0.0.1:{port}/speak",
            data=json.dumps({"text": ""}).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            assert data.get("ok") is True, f"/speak failed: {data}"

        # 3) In-memory faster-whisper transcription check (catches av.open / numpy issues)
        import numpy as np
        model = voice_bridge.get_whisper()
        silence = np.zeros(16000, dtype=np.float32)
        segments, _ = model.transcribe(silence, vad_filter=True)
        _ = list(segments)
        print("VOICE BRIDGE TEST PASSED (/health, /speak, in-memory faster-whisper OK)")
    finally:
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    main()
