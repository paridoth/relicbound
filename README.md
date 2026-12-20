# Craftler

Craftler is a minimal standalone game for [Luanti](https://www.luanti.org/) (formerly Minetest).

## Layout

- `game.conf` — game metadata (requires Luanti 5.8.0+)
- `mods/craftler_core` — core mechanics: starter node registrations and placeholder content

## Windows 1-Click Play (No Git Needed)

Download [`installer/Play-Craftler.bat`](installer/Play-Craftler.bat) and double-click it. It:

1. Installs the latest Luanti stable win64 release into `%LOCALAPPDATA%\Craftler\luanti` (if missing).
2. Downloads the latest `main` branch zip into `%LOCALAPPDATA%\Craftler\games\craftler`, replacing any old copy.
3. Launches `luanti.exe` with the Craftler game selected.

No Git, no manual unzipping — just run the batch file and play.

## Installation (manual)

Copy or symlink this directory into your Luanti `games/` folder, then create a new world
with the **Craftler** game selected.

## Development

This is a clean-slate scaffold; gameplay content lives in `mods/craftler_core`.