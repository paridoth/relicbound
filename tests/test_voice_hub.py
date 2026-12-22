#!/usr/bin/env python3
"""Smoke test for tools/voice_hub.py (HTTP PTT hub on ephemeral ports).

Runs with RELICBOUND_VOICE_NO_SSL=1 so both servers are plain HTTP.
Verifies /health, POST /speak -> GET /replies, and the /poll transcript queue.
"""

import json
import os
import sys
import threading
import urllib.request

os.environ["RELICBOUND_VOICE_NO_SSL"] = "1"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))

import voice_hub  # noqa: E402


def _get(url):
    with urllib.request.urlopen(url, timeout=5) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _post(url, payload=None):
    data = json.dumps(payload).encode("utf-8") if payload is not None else b""
    req = urllib.request.Request(url, data=data, method="POST",
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=5) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main():
    servers = []
    base_urls = []
    for _ in range(2):  # emulate the UI + game-API servers
        srv = voice_hub._make_server("127.0.0.1", 0)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        servers.append(srv)
        base_urls.append(f"http://127.0.0.1:{srv.server_address[1]}")

    try:
        for base in base_urls:
            # 1) /health on both servers
            data = _get(base + "/health")
            assert data == {"ok": True, "mode": "voice_hub"}, f"/health: {data}"

        api, ui = base_urls[0], base_urls[1]

        # 2) /speak -> /replies round trip (NPC replies for the browser)
        data = _post(api + "/speak", {"player": "tester", "name": "Bram",
                                      "text": "Well met, traveler!"})
        assert data.get("ok") is True, f"/speak: {data}"
        replies = _get(ui + "/replies?player=tester").get("replies")
        assert replies == [{"name": "Bram", "text": "Well met, traveler!"}], \
            f"/replies: {replies}"
        # Replies are consumed exactly once (popped).
        assert _get(ui + "/replies?player=tester").get("replies") == [], \
            "/replies should be empty after popping"

        # 3) /poll pops queued transcripts oldest-first.
        with voice_hub._queue_lock:
            voice_hub.pending_inputs["tester"] = ["hello there", "second line"]
        first = _get(ui + "/poll?player=tester")
        assert first == {"ok": True, "text": "hello there"}, f"/poll: {first}"
        second = _get(api + "/poll?player=tester")
        assert second == {"ok": True, "text": "second line"}, f"/poll: {second}"
        empty = _get(api + "/poll?player=tester")
        assert empty == {"ok": False, "text": ""}, f"/poll empty: {empty}"

        # 4) Browser page is served.
        with urllib.request.urlopen(ui + "/", timeout=5) as resp:
            page = resp.read().decode("utf-8")
        assert "getUserMedia" in page and "Hold to Talk" in page, "browser UI"

        print("VOICE HUB TEST PASSED (/health, /speak -> /replies, /poll)")
    finally:
        for srv in servers:
            srv.shutdown()
            srv.server_close()


if __name__ == "__main__":
    main()