#!/usr/bin/env python3
"""Relicbound Voice Bridge — local TTS/STT bridge for craftler_npc.

Listens on 127.0.0.1:8765 and exposes:

  GET  /health -> {ok, tts, stt} describing which backends are available.
  POST /speak  -> {npc_id, name, text}: speaks `text` via piper or espeak-ng.
  POST /listen -> {seconds}: records from the mic and transcribes with
                  faster-whisper.

Usage:
    python3 tools/voice_bridge.py            # foreground
    nohup python3 tools/voice_bridge.py &    # quick daemonize
"""

import hashlib
import os
import json
import shutil
import subprocess
import tempfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST = "127.0.0.1"
PORT = 8765


def detect_tts():
    if shutil.which("piper"):
        return "piper"
    for name in ("espeak-ng", "espeak"):
        if shutil.which(name):
            return name
    return None


TTS_BACKEND = detect_tts()

try:
    import faster_whisper  # noqa: F401
    STT_BACKEND = "faster_whisper"
except Exception:
    STT_BACKEND = None


def pitch_for(npc_id):
    """Derive a stable espeak pitch (Hz) from the npc id."""
    try:
        digest = hashlib.sha256(str(npc_id).encode("utf-8")).hexdigest()
        return int(digest, 16) % 40 + 30
    except Exception:
        return 50


def speak(text, npc_id=None):
    """Speak text with piper (preferred) or espeak-ng/espeak."""
    if TTS_BACKEND == "piper":
        # Allow PIPER_MODEL env override for the voice .onnx path.
        onnx = os.environ.get("PIPER_MODEL", "")
        proc_tts = subprocess.Popen(
            ["piper"] + (["--model", onnx] if onnx else []) + ["--output-raw"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        proc_play = subprocess.Popen(
            ["aplay", "-r", "22050", "-f", "S16_LE", "-c", "1"],
            stdin=proc_tts.stdout, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL)
        proc_tts.stdout.close()
        proc_tts.communicate(text.encode("utf-8"), timeout=60)
        proc_play.wait(timeout=60)
        return True
    if TTS_BACKEND in ("espeak-ng", "espeak"):
        pitch = pitch_for(npc_id or "")
        subprocess.run(
            [TTS_BACKEND, "-p", str(pitch), "--", text],
            timeout=60, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, check=False)
        return True
    return False


def listen(seconds):
    """Record `seconds` of mic audio and transcribe with faster-whisper."""
    if STT_BACKEND != "faster_whisper":
        return None, "Install faster-whisper (pip install faster-whisper) for STT"
    wav_path = tempfile.mktemp(suffix=".wav")
    try:
        subprocess.run(
            ["arecord", "-f", "S16_LE", "-r", "16000", "-c", "1",
             "-d", str(int(seconds)), wav_path],
            timeout=seconds + 30, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, check=True)
        model = faster_whisper.WhisperModel("base.en")
        segments, _info = model.transcribe(wav_path)
        text = " ".join(seg.text.strip() for seg in segments).strip()
        return text, None
    except FileNotFoundError:
        return None, "arecord not found — install alsa-utils"
    except Exception as exc:  # noqa: BLE001
        return None, "STT failed: %s" % exc
    finally:
        try:
            if os.path.exists(wav_path):
                os.remove(wav_path)
        except Exception:
            pass


class Handler(BaseHTTPRequestHandler):
    def _send_json(self, obj, code=200):
        body = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_json(self):
        try:
            length = int(self.headers.get("Content-Length") or 0)
            raw = self.rfile.read(length) if length else b"{}"
            data = json.loads(raw.decode("utf-8"))
            return data if isinstance(data, dict) else {}
        except Exception:
            return {}

    def do_GET(self):
        if self.path.split("?")[0] == "/health":
            self._send_json({"ok": True, "tts": TTS_BACKEND,
                             "stt": STT_BACKEND})
        else:
            self._send_json({"ok": False, "error": "not found"}, 404)

    def do_POST(self):
        route = self.path.split("?")[0]
        data = self._read_json()
        if route == "/speak":
            text = str(data.get("text") or "")
            if not text:
                self._send_json({"ok": False, "error": "empty text"})
                return
            if not speak(text, data.get("npc_id")):
                self._send_json({
                    "ok": False,
                    "error": "Install espeak-ng or piper for TTS"})
                return
            self._send_json({"ok": True})
        elif route == "/listen":
            try:
                seconds = float(data.get("seconds", 4))
            except (TypeError, ValueError):
                seconds = 4.0
            text, err = listen(max(1.0, min(seconds, 60.0)))
            if err:
                self._send_json({"ok": False, "error": err})
            else:
                self._send_json({"ok": True, "text": text or ""})
        else:
            self._send_json({"ok": False, "error": "not found"}, 404)

    def log_message(self, fmt, *args):  # quiet logs
        pass


def main():
    server = ThreadingHTTPServer((HOST, PORT), Handler)
    print("Voice bridge listening on http://%s:%d (tts=%s stt=%s)"
          % (HOST, PORT, TTS_BACKEND or "none", STT_BACKEND or "none"))
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()