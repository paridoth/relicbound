#!/usr/bin/env python3
"""Relicbound Voice Bridge — cross-platform local TTS/STT sidecar for craftler_npc.

Endpoints (http://127.0.0.1:8765):
  GET  /health -> {"ok": true, "tts": ..., "stt": ...}
  POST /speak  -> {"npc_id": "...", "name": "...", "text": "..."}
  POST /listen -> {"seconds": 4} -> {"ok": true, "text": "..."}
"""

import http.server
import json
import os
import platform
import shutil
import subprocess
import tempfile
import threading
import wave

# Bind on all interfaces by default so the host's Luanti server can reach
# each LAN player's Voice Bridge (each player runs this on their own machine).
# Override with RELICBOUND_VOICE_HOST (or legacy VOICE_BRIDGE_HOST) as needed.
HOST = (os.environ.get("RELICBOUND_VOICE_HOST")
        or os.environ.get("VOICE_BRIDGE_HOST")
        or "0.0.0.0")
PORT = int(os.environ.get("VOICE_BRIDGE_PORT", "8765"))
SYSTEM = platform.system().lower()

_whisper_model = None
_whisper_lock = threading.Lock()


def get_whisper():
    global _whisper_model
    with _whisper_lock:
        if _whisper_model is None:
            from faster_whisper import WhisperModel
            model_name = os.environ.get("RELICBOUND_WHISPER_MODEL", "tiny.en")
            _whisper_model = WhisperModel(model_name, device="cpu", compute_type="int8")
        return _whisper_model


def speak_text(text: str) -> None:
    """Speak text aloud using OS-native TTS or espeak-ng/piper."""
    if not text or not text.strip():
        return
    clean = text.strip()
    if SYSTEM == "darwin" and shutil.which("say"):
        subprocess.Popen(["say", clean], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif SYSTEM == "windows":
        ps = (
            "Add-Type -AssemblyName System.Speech;"
            "$s=New-Object System.Speech.Synthesis.SpeechSynthesizer;"
            f"$s.Speak('{clean.replace(chr(39), chr(39)*2)}')"
        )
        subprocess.Popen(["powershell", "-NoProfile", "-Command", ps],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif shutil.which("espeak-ng"):
        subprocess.Popen(["espeak-ng", clean], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif shutil.which("spd-say"):
        subprocess.Popen(["spd-say", clean], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def record_audio(seconds: float):
    """Record mono 16kHz float32 audio directly in memory using sounddevice."""
    import sounddevice as sd
    import numpy as np

    samplerate = 16000
    frames = int(max(1.0, min(15.0, seconds)) * samplerate)
    audio = sd.rec(frames, samplerate=samplerate, channels=1, dtype="float32")
    sd.wait()
    return np.squeeze(audio)


class VoiceHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code: int, payload: dict):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            self._send_json(200, {"ok": True, "system": SYSTEM})
        else:
            self._send_json(404, {"ok": False, "error": "Not found"})

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0") or "0")
        raw = self.rfile.read(length) if length > 0 else b"{}"
        try:
            data = json.loads(raw.decode("utf-8"))
        except Exception:
            data = {}

        if self.path == "/speak":
            text = str(data.get("text", "")).strip()
            threading.Thread(target=speak_text, args=(text,), daemon=True).start()
            self._send_json(200, {"ok": True})
            return

        if self.path == "/listen":
            seconds = float(data.get("seconds", 4))
            try:
                audio = record_audio(seconds)
                model = get_whisper()
                segments, _ = model.transcribe(audio, beam_size=1, vad_filter=True)
                text = " ".join(seg.text.strip() for seg in segments).strip()
                self._send_json(200, {"ok": bool(text), "text": text})
            except Exception as exc:
                self._send_json(500, {"ok": False, "error": f"STT failed: {exc}"})
            return

        self._send_json(404, {"ok": False, "error": "Not found"})


def main():
    server = http.server.ThreadingHTTPServer((HOST, PORT), VoiceHandler)
    print(f"Relicbound Voice Bridge listening on http://{HOST}:{PORT} ({SYSTEM})")
    server.serve_forever()


if __name__ == "__main__":
    main()
