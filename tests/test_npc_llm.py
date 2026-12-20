#!/usr/bin/env python3
"""Smoke test for the craftler_npc LLM backend.

Reads LOCAL_LLM_KEY from /home/josh/.hermes/.env (or the environment),
posts a sample persona system prompt to the local LLM, and prints the
latency and NPC reply. The API key is never printed.
"""

import json
import os
import pathlib
import time
import urllib.request
import urllib.error

LLM_URL = "http://100.83.48.106:8080/v1/chat/completions"
LLM_MODEL = os.environ.get("LLM_MODEL", "llama-3.1-8b-instruct")
ENV_PATH = pathlib.Path("/home/josh/.hermes/.env")


def read_key_from_env_file(path: pathlib.Path) -> str:
    """Read LOCAL_LLM_KEY from a .env-style file without printing it."""
    if not path.is_file():
        return ""
    for line in path.read_text().splitlines():
        line = line.strip()
        if line.startswith("LOCAL_LLM_KEY="):
            return line.split("=", 1)[1].strip().strip('"').strip("'")
    return ""


def build_system_prompt(persona: dict) -> str:
    """Mirror of Generator.build_system_prompt in generator.lua."""
    return " ".join([
        f"You are {persona['name']}, a {persona['role']} in the world of Relicbound.",
        "Personality: you are {} and {}.".format(
            persona["traits"][0], persona["traits"][1]),
        f"Speech style: you {persona['speech_style']}.",
        f"Quirk: {persona['quirk']}.",
        "Stay in character at all times. Never mention being an AI, a language "
        "model, or a program.",
        "Keep replies brief: 1-3 sentences.",
    ])


def main() -> None:
    api_key = os.environ.get("LOCAL_LLM_KEY") or read_key_from_env_file(ENV_PATH)
    # A sample persona matching generator.lua output shape.
    persona = {
        "name": "Ada Emberfoot",
        "role": "Blacksmith",
        "traits": ["gruff but kind", "nostalgic"],
        "speech_style": "uses old-fashioned rural idioms",
        "quirk": "keeps a pet chicken named Gerald",
        "color": "#8a4b2f",
    }

    body = json.dumps({
        "model": LLM_MODEL,
        "messages": [
            {"role": "system", "content": build_system_prompt(persona)},
            {"role": "user", "content": "Hello, who are you?"},
        ],
        "max_tokens": 180,
        "temperature": 0.8,
    }).encode()

    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    req = urllib.request.Request(LLM_URL, data=body, headers=headers, method="POST")

    print(f"Smoke test: POST {LLM_URL} (model={LLM_MODEL})")
    start = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            data = json.load(resp)
    except urllib.error.HTTPError as e:
        print(f"HTTP error {e.code}: {e.read().decode(errors='replace')[:400]}")
        raise SystemExit(1)
    except Exception as e:  # noqa: BLE001 - smoke test wants any failure surfaced
        print(f"Request failed: {e}")
        raise SystemExit(1)
    latency = time.monotonic() - start

    try:
        reply = data["choices"][0]["message"]["content"].strip()
    except (KeyError, IndexError, TypeError):
        print(f"Unexpected response shape: {json.dumps(data)[:400]}")
        raise SystemExit(1)

    print(f"Latency: {latency:.2f}s")
    print(f"{persona['name']} says: {reply}")


if __name__ == "__main__":
    main()