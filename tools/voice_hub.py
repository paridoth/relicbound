#!/usr/bin/env python3
"""Relicbound Central GPU Voice Hub + Browser Push-to-Talk.

One Python process serves TWO HTTP servers so every LAN player gets
zero-install microphone input + spoken NPC replies (no client PCs needed):

  * HTTPS Browser UI on 0.0.0.0:8765 — self-signed cert auto-generated via
    openssl into ~/.local/share/relicbound/voice_{cert,key}.pem. Set
    RELICBOUND_VOICE_NO_SSL=1 to serve plain HTTP (used by unit tests).
  * HTTP Game API on 0.0.0.0:8766 (override with RELICBOUND_VOICE_API_PORT)
    for the Luanti `http_api` client in mods/craftler_npc.

Endpoints (both servers):
  GET  /health                     -> {"ok": true, "mode": "voice_hub"}
  GET  /                           -> self-contained browser PTT page
  POST /upload?player=<name>       -> WAV bytes -> faster-whisper STT, queued
  GET  /poll?player=<name>         -> pops oldest queued transcript
  POST /speak {player,name,text}   -> queues an NPC reply for the browser
  GET  /replies?player=<name>      -> pops queued replies [{name,text},...]
"""

import http.server
import io
import json
import os
import ssl
import subprocess
import threading
import time
import urllib.parse
import wave

HOST = "0.0.0.0"
UI_PORT = int(os.environ.get("RELICBOUND_VOICE_UI_PORT", "8765"))
API_PORT = int(os.environ.get("RELICBOUND_VOICE_API_PORT", "8766"))
NO_SSL = os.environ.get("RELICBOUND_VOICE_NO_SSL", "") == "1"
CERT_DIR = os.path.join(os.path.expanduser("~"), ".local", "share",
                        "relicbound")
CERT_PEM = os.path.join(CERT_DIR, "voice_cert.pem")
KEY_PEM = os.path.join(CERT_DIR, "voice_key.pem")

# Per-player queues: browser PTT transcripts & spoken NPC replies.
pending_inputs = {}   # player -> list[str] (transcripts waiting for the game)
pending_replies = {}  # player -> list[{name, text}] (for browser TTS)
lan_servers = {}      # "addr:port" -> Luanti LAN serverlist entry + last_seen
_queue_lock = threading.Lock()
REPLY_CAP = 20

_whisper_model = None
_whisper_lock = threading.Lock()


def get_whisper():
    """Load faster-whisper tiny.en lazily (auto GPU device, CPU/int8 fallback)."""
    global _whisper_model
    with _whisper_lock:
        if _whisper_model is None:
            from faster_whisper import WhisperModel
            model_name = os.environ.get("RELICBOUND_WHISPER_MODEL", "tiny.en")
            try:
                _whisper_model = WhisperModel(model_name, device="auto",
                                              compute_type="int8")
            except Exception:
                _whisper_model = WhisperModel(model_name, device="cpu",
                                              compute_type="int8")
        return _whisper_model


def ensure_cert():
    """Generate a long-lived self-signed cert/key if missing. Returns paths."""
    if not (os.path.exists(CERT_PEM) and os.path.exists(KEY_PEM)):
        os.makedirs(CERT_DIR, exist_ok=True)
        subprocess.run([
            "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
            "-days", "3650",
            "-subj", "/CN=relicbound-voice-hub",
            "-keyout", KEY_PEM, "-out", CERT_PEM,
        ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return CERT_PEM, KEY_PEM


BROWSER_HTML = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Relicbound Voice Hub</title>
<style>
 body{font-family:system-ui,sans-serif;background:#16171d;color:#eee;
      max-width:640px;margin:2rem auto;padding:0 1rem;text-align:center}
 h1{color:#f5c542}
 #talk{width:90%;max-width:480px;height:120px;font-size:1.4rem;border-radius:16px;
       border:none;background:#3b7bd4;color:#fff;cursor:pointer;user-select:none;
       touch-action:none;margin:1.5rem 0}
 #talk.rec{background:#d4453b}
 #status{min-height:1.5em;color:#bbb}
 #log{background:#22232c;border-radius:8px;padding:.75rem;min-height:3em;
      text-align:left;margin-top:1rem;white-space:pre-wrap}
 button.mute{margin-top:1rem;background:#444;color:#eee;border:none;
             border-radius:8px;padding:.5rem 1rem;cursor:pointer}
</style>
</head>
<body>
<h1>&#127908; Relicbound Voice Hub</h1>
<p>Player: <input id="pname" size="16"></p>
<button id="talk">Hold to Talk / Click to Record</button>
<div id="status">&nbsp;</div>
<div id="log"><b>You said:</b> <span id="said">...</span></div>
<button class="mute" id="mute">&#128266; Replies: ON (click to mute)</button>
<script>
const $ = (id) => document.getElementById(id);
let player = localStorage.getItem("relicbound_player") || "";
$("pname").value = player;
$("pname").onchange = () => {
  player = $("pname").value.trim();
  localStorage.setItem("relicbound_player", player);
};
let muted = false;
$("mute").onclick = () => {
  muted = !muted;
  $("mute").innerHTML = muted ? "&#128263; Replies: MUTED" : "&#128266; Replies: ON (click to mute)";
};

// --- spoken NPC replies ------------------------------------------------------
setInterval(async () => {
  if (!player || muted) return;
  try {
    const r = await fetch("/replies?player=" + encodeURIComponent(player));
    const d = await r.json();
    if (d.ok && d.replies) for (const rep of d.replies) {
      $("log").innerHTML = "<b>" + (rep.name || "NPC") + ":</b> " + rep.text
        + "\\n" + $("log").innerHTML;
      const u = new SpeechSynthesisUtterance(rep.text);
      speechSynthesis.speak(u);
    }
  } catch (e) {}
}, 1200);

// --- record raw 16kHz mono 16-bit PCM WAV in the browser ----------------------
function encodeWav(samples, rate) {
  const buf = new ArrayBuffer(44 + samples.length * 2);
  const v = new DataView(buf);
  const ws = (o, s) => { for (let i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
  ws(0, "RIFF"); v.setUint32(4, 36 + samples.length * 2, true); ws(8, "WAVE");
  ws(12, "fmt "); v.setUint32(16, 16, true); v.setUint16(20, 1, true);
  v.setUint16(22, 1, true); v.setUint32(24, rate, true); v.setUint32(28, rate * 2, true);
  v.setUint16(32, 2, true); v.setUint16(34, 16, true);
  ws(36, "data"); v.setUint32(40, samples.length * 2, true);
  for (let i = 0; i < samples.length; i++) {
    let s = Math.max(-1, Math.min(1, samples[i]));
    v.setInt16(44 + i * 2, s < 0 ? s * 0x8000 : s * 0x7FFF, true);
  }
  return buf;
}

let ctx = null, stream = null, proc = null, chunks = [], recording = false;
async function startRec() {
  if (recording) return;
  if (!player) { $("status").textContent = "Set your in-game name first!"; return; }
  try {
    stream = await navigator.mediaDevices.getUserMedia({audio: true});
    ctx = new AudioContext({sampleRate: 16000});
    const src = ctx.createMediaStreamSource(stream);
    proc = ctx.createScriptProcessor(4096, 1, 1);
    chunks = [];
    proc.onaudioprocess = (e) => {
      if (recording) chunks.push(new Float32Array(e.inputBuffer.getChannelData(0)));
    };
    src.connect(proc); proc.connect(ctx.destination);
    recording = true;
    $("talk").classList.add("rec");
    $("status").textContent = "Recording... release to send.";
  } catch (e) { $("status").textContent = "Mic error: " + e; }
}

async function stopRec() {
  if (!recording) return;
  recording = false;
  $("talk").classList.remove("rec");
  $("status").textContent = "Transcribing...";
  try { proc.disconnect(); stream.getTracks().forEach(t => t.stop()); } catch (e) {}
  const total = chunks.reduce((n, c) => n + c.length, 0);
  const merged = new Float32Array(total);
  let off = 0;
  for (const c of chunks) { merged.set(c, off); off += c.length; }
  chunks = [];
  const wav = encodeWav(merged, 16000);
  try {
    const r = await fetch("/upload?player=" + encodeURIComponent(player),
                          {method: "POST", body: wav});
    const d = await r.json();
    if (d.ok) { $("said").textContent = d.text; $("status").textContent = "\\u2705 sent"; }
    else $("status").textContent = "Upload failed.";
  } catch (e) { $("status").textContent = "Upload error: " + e; }
}

const btn = $("talk");
btn.addEventListener("pointerdown", startRec);
window.addEventListener("pointerup", stopRec);
btn.addEventListener("touchstart", (e) => { e.preventDefault(); startRec(); });
window.addEventListener("touchend", stopRec);
</script>
</body>
</html>
"""


def _wav_to_float32(raw: bytes):
    """Parse 16-bit PCM WAV bytes into float32 mono @16kHz (stdlib wave+numpy)."""
    import numpy as np
    with wave.open(io.BytesIO(raw), "rb") as wf:
        n_ch = wf.getnchannels()
        width = wf.getsampwidth()
        rate = wf.getframerate()
        frames = wf.readframes(wf.getnframes())
    if width != 2:
        raise ValueError(f"expected 16-bit PCM WAV, got {width * 8}-bit")
    samples = np.frombuffer(frames, dtype="<i2").astype(np.float32) / 32768.0
    if n_ch > 1:  # downmix to mono
        samples = samples.reshape(-1, n_ch).mean(axis=1).astype(np.float32)
    if rate != 16000 and samples.size > 1:  # cheap linear resample to 16kHz
        dur = samples.size / float(rate)
        target = int(dur * 16000)
        x_old = numpy_arange(samples.size)
        x_new = numpy_arange(target)
        samples = numpy_interpolate(x_new, x_old, samples).astype(np.float32)
    return samples


def numpy_arange(n):
    import numpy as np
    return np.arange(n)


def numpy_interpolate(x_new, x_old, y):
    import numpy as np
    return np.interp(x_new, x_old, y)


class VoiceHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):  # silence per-request logging
        pass

    # ---- helpers -----------------------------------------------------------
    def _send_json(self, code: int, payload: dict):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _query_player(self):
        qs = urllib.parse.urlparse(self.path).query
        params = urllib.parse.parse_qs(qs)
        player = (params.get("player") or [""])[0].strip()
        return player or None

    # ---- routes -------------------------------------------------------------
    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path

        if path == "/health":
            self._send_json(200, {"ok": True, "mode": "voice_hub"})
            return

        if path in ("/list", "/lan_servers.json"):
            now = time.time()
            active = []
            total_clients = 0
            with _queue_lock:
                stale = [k for k, v in lan_servers.items() if now - v.get("last_seen", 0) > 45]
                for k in stale:
                    lan_servers.pop(k, None)
                for srv in lan_servers.values():
                    entry = {k: v for k, v in srv.items() if k != "last_seen"}
                    active.append(entry)
                    total_clients += int(entry.get("clients", 0))
            self._send_json(200, {
                "total": {"clients": total_clients, "servers": len(active)},
                "list": active,
            })
            return

        if path == "/" or path == "":
            body = BROWSER_HTML.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        if path == "/poll":
            player = self._query_player()
            with _queue_lock:
                queue = pending_inputs.get(player) if player else None
                text = queue.pop(0) if queue else ""
                if queue is not None and not queue:
                    pending_inputs.pop(player, None)
            self._send_json(200, {"ok": bool(text), "text": text or ""})
            return

        if path == "/replies":
            player = self._query_player()
            with _queue_lock:
                replies = pending_replies.pop(player, []) if player else []
            self._send_json(200, {"ok": True, "replies": replies})
            return

        if path == "/lan_announce":
            try:
                data = json.loads(raw.decode("utf-8"))
            except Exception:
                data = {}
            addr = str(data.get("address") or self.client_address[0]).strip()
            port = int(data.get("port") or 30000)
            key = f"{addr}:{port}"
            with _queue_lock:
                lan_servers[key] = {
                    "address": addr,
                    "port": port,
                    "name": str(data.get("name") or "Relicbound LAN World"),
                    "description": str(data.get("description") or "Local LAN Co-op"),
                    "clients": int(data.get("clients") or 0),
                    "clients_max": int(data.get("clients_max") or 15),
                    "gameid": "relicbound",
                    "version": "5.18.1",
                    "proto_min": 37,
                    "proto_max": 48,
                    "last_seen": time.time(),
                }
            self._send_json(200, {"ok": True, "address": addr, "port": port})
            return

        self._send_json(404, {"ok": False, "error": "Not found"})

    def do_POST(self):
        path = urllib.parse.urlparse(self.path).path
        length = int(self.headers.get("Content-Length", "0") or "0")
        raw = self.rfile.read(length) if length > 0 else b""

        if path == "/upload":
            player = self._query_player()
            if not player:
                self._send_json(400, {"ok": False, "error": "missing ?player="})
                return
            try:
                audio = _wav_to_float32(raw)
                model = get_whisper()
                segments, _info = model.transcribe(audio, beam_size=1,
                                                   vad_filter=True)
                text = " ".join(s.text.strip() for s in segments).strip()
            except Exception as exc:  # STT failure must not kill the hub
                self._send_json(500, {"ok": False, "error": f"STT failed: {exc}"})
                return
            if text:
                with _queue_lock:
                    pending_inputs.setdefault(player, []).append(text)
                    while len(pending_inputs[player]) > REPLY_CAP:
                        pending_inputs.pop(player, None)
                        break
            self._send_json(200, {"ok": True, "text": text})
            return

        if path == "/speak":
            try:
                data = json.loads(raw.decode("utf-8"))
            except Exception:
                data = {}
            player = str(data.get("player", "")).strip()
            if not player:
                self._send_json(400, {"ok": False, "error": "missing player"})
                return
            reply = {"name": str(data.get("name", "")),
                     "text": str(data.get("text", ""))}
            with _queue_lock:
                queue = pending_replies.setdefault(player, [])
                queue.append(reply)
                while len(queue) > REPLY_CAP:
                    queue.pop(0)
            self._send_json(200, {"ok": True})
            return

        if path == "/lan_announce":
            try:
                data = json.loads(raw.decode("utf-8"))
            except Exception:
                data = {}
            addr = str(data.get("address") or self.client_address[0]).strip()
            port = int(data.get("port") or 30000)
            key = f"{addr}:{port}"
            with _queue_lock:
                lan_servers[key] = {
                    "address": addr,
                    "port": port,
                    "name": str(data.get("name") or "Relicbound LAN World"),
                    "description": str(data.get("description") or "Local LAN Co-op"),
                    "clients": int(data.get("clients") or 0),
                    "clients_max": int(data.get("clients_max") or 15),
                    "gameid": "relicbound",
                    "version": "5.18.1",
                    "proto_min": 37,
                    "proto_max": 48,
                    "last_seen": time.time(),
                }
            self._send_json(200, {"ok": True, "address": addr, "port": port})
            return

        self._send_json(404, {"ok": False, "error": "Not found"})


def _make_server(host, port, ssl_context=None):
    server = http.server.ThreadingHTTPServer((host, port), VoiceHandler)
    if ssl_context is not None:
        server.socket = ssl_context.wrap_socket(server.socket,
                                                server_side=True)
    return server


def main():
    threads = []

    # Game API server — always plain HTTP (no SSL cert friction for Luanti).
    api = _make_server(HOST, API_PORT)
    threading.Thread(target=api.serve_forever, daemon=True,
                     name="voice-api").start()
    threads.append(api)
    print(f"[voice_hub] Game API listening on http://{HOST}:{API_PORT}")

    # Browser UI server — HTTPS with self-signed cert (plain HTTP in tests).
    if NO_SSL:
        ui = _make_server(HOST, UI_PORT)
        scheme = "http"
    else:
        cert, key = ensure_cert()
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(certfile=cert, keyfile=key)
        ui = _make_server(HOST, UI_PORT, ssl_context=ctx)
        scheme = "https"
    threading.Thread(target=ui.serve_forever, daemon=True,
                     name="voice-ui").start()
    threads.append(ui)
    print(f"[voice_hub] Browser PTT UI listening on {scheme}://{HOST}:{UI_PORT}"
          f" (player URL: {scheme}://<this-host>:{UI_PORT}/?player=NAME)")

    try:
        while True:
            time.sleep(3600)
    except KeyboardInterrupt:
        for srv in threads:
            srv.shutdown()


if __name__ == "__main__":
    main()