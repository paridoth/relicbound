# Craftler

Craftler is a minimal standalone game for [Luanti](https://www.luanti.org/) (formerly Minetest).

## Layout

- `game.conf` — game metadata (requires Luanti 5.8.0+)
- `mods/craftler_core` — core mechanics: starter node registrations and placeholder content

## Installation

Copy or symlink this directory into your Luanti `games/` folder, then create a new world
with the **Craftler** game selected.

## Development

This is a clean-slate scaffold; gameplay content lives in `mods/craftler_core`.