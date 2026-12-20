# Relicbound

Relicbound is a minimal standalone post-collapse frontier RPG game for
[Luanti](https://www.luanti.org/) (formerly Minetest).

## One-Click Installers

- **Windows**: double-click [`installer/Play-Relicbound.bat`](installer/Play-Relicbound.bat) — it installs the latest Luanti win64 build and the Relicbound game, then launches it. No Git needed.
- **macOS (M1 / Apple Silicon)**: run [`installer/Play-Relicbound-Mac.command`](installer/Play-Relicbound-Mac.command) — checks for `/Applications/Luanti.app` (installs via Homebrew `brew install --cask luanti` if missing), installs the game into `~/Library/Application Support/minetest/games/craftler`, and launches Luanti.
- **Linux**: run [`installer/install-relicbound-linux.sh`](installer/install-relicbound-linux.sh) — installs `org.luanti.luanti` via Flatpak if missing, pulls the latest game into the Flatpak sandbox's games folder, sets the needed flatpak override, and launches.

## Layout

- `game.conf` — game metadata (requires Luanti 5.8.0+)
- `mods/craftler_core` — core mechanics: starter node registrations, books, co-op tools, and the Sanctuary Auto-Stash Vault
- `mods/craftler_*` — gameplay mods (RPG, travel, dimensions, homestead, ranch, tycoon, and more)

## Installation (manual)

Copy or symlink this directory into your Luanti `games/` folder, then create a new world
with the **craftler** game selected.

## Development

This is a clean-slate scaffold; gameplay content lives in `mods/craftler_core`.