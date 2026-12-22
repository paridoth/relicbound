# Relicbound

> **Sanctuary • Relics • Factions • Dimensions**  
> A standalone procedural voxel co-op RPG for [Luanti](https://www.luanti.org/) (`5.8.0+`) where **exploration — not tree-punching** — drives progression.

![Relicbound Banner](menu/header.png)

**Relicbound** fuses five classic design traditions into one seamless co-op world:

- **Dwarf Fortress — Deep Procedural History & Secrets**: Every world generates a deterministic 200-year chronicle across three historical epochs (*Mythic Age*, *The Collapse*, *Wasteland Age*), complete with a world-shattering Cataclysm, named founders and outcasts, lost legendary relics, and site-linked rumors/mysteries readable in your **World Chronicle Tome** and `Chronicle` inventory tab.
- **Alpha Centauri / Civ 4 / Master of Orion 2 — Living Factions & Village Adoption**: Four ideological powers (*hero-seekers*, *redeemable zealots*, *mercenary caravaneers*, and *world-burners*) dynamically declare **Wars** and forge **Alliances** over time, dispatch bounty patrols after hated enemies, and let you **adopt procedural wasteland villages** as their Hero Patron for tribute and raider-wave defense rewards.
- **Local-LLM 3D NPCs & Talking Pets**: Procedurally dressed 3D villagers, named city specialists, Sanctuary Estate staff (*Alaric the Butler*, *Barnaby the Rancher*, *Lyra the Master Architect*), and talking animal pets (*dogs, cats, birds, frogs, snakes*) connect to any OpenAI-compatible local LLM (`llama.cpp` / Ollama / vLLM). NPCs remember trades and favors, shift faction reputation, offer quests, delve into dungeons beside you, level up from kills, and support an optional local **Voice Bridge (TTS + Mic STT)**.
- **Diablo II — Scarce-Charge Relics, Skills, Runes & Gravestones**: Invest in **Might**, **Tech**, and **Arcane**; cast AoE skills (`/skill slam | emp | nova`); socket runes (`/socket`) for lifesteal, lightning, frost, or charge restoration; and master a **scarce-charge loot economy** where Common workhorse weapons endure ~120 fights while Legendary relics unleash devastating power for ~18 charges. Die in the wilds and an **Adventurer Gravestone** holds all your gear until you fight your way back.
- **Cozy Sanctuary Estate vs. Dangerous Frontier**: Every world begins inside a safe-zone **43×43 walled Sanctuary Estate** featuring peaceful homestead gardening, livestock raising, **Monster Rancher** companion hatching/evolution, **Workshop Tycoon** extractors, a 14-platform **Sky Obby** speed-run course, **Sims-style Mansion Wing snap-building**, a **Clothing Design Wall**, and a 48-slot categorized **Auto-Stash Vault**. Step through the **Frontier Barrier Gate** when you're ready for survival action — or toggle **Ghost Builder Mode (`/ghost`)** so casual builders and decorators can play invulnerably alongside hardcore dungeon delvers.

---

## 1-Click Quick Install (Windows, Apple Silicon Mac & Linux)

No Git, no compiling, and no manual mod setup required. Every launcher automatically installs Luanti (if missing), downloads the latest **Relicbound** build from GitHub, and launches straight into the game:

### Windows (10 / 11)
1. Click to download **[`Play-Relicbound.bat`](https://github.com/paridoth/relicbound/releases/latest/download/Play-Relicbound.bat)** (downloads directly).
2. Double-click `Play-Relicbound.bat`.
3. It installs portable Luanti + Relicbound under `%LOCALAPPDATA%\Relicbound` and launches the game. Re-run `Play-Relicbound.bat` anytime to auto-update to the latest version!

### macOS (Intel & Apple Silicon M1–M4 — No Homebrew Needed)
1. Click to download **[`Play-Relicbound-Mac.command`](https://github.com/paridoth/relicbound/releases/latest/download/Play-Relicbound-Mac.command)** (downloads directly).
2. In Terminal, make it executable once and run (or double-click in Finder):
   ```bash
   chmod +x ~/Downloads/Play-Relicbound-Mac.command
   ~/Downloads/Play-Relicbound-Mac.command
   ```
3. Automatically detects Intel vs. Apple Silicon, downloads Luanti 5.18.1 into `~/Applications/Luanti.app`, installs Relicbound into `~/Library/Application Support/minetest/games/relicbound`, and launches Luanti.

### Linux (Ubuntu / Linux Mint / Fedora / SteamOS via Flatpak)
```bash
curl -fsSL https://github.com/paridoth/relicbound/releases/latest/download/install-relicbound-linux.sh -o install-relicbound-linux.sh
chmod +x install-relicbound-linux.sh
./install-relicbound-linux.sh
```

### Printable Color Player Manuals (PDF)
- **[Relicbound Player Manual (6 Pages)](https://github.com/paridoth/relicbound/releases/latest/download/Relicbound-Player-Manual.pdf)** — Quick Index, Controls, First 10 Minutes Tutorial, Co-op & Ghost Mode.
- **[The Sanctuary Guidebook (8 Pages)](https://github.com/paridoth/relicbound/releases/latest/download/Relicbound-Sanctuary-Guide.pdf)** — In-depth peaceful play guide (Mansion Wings, Gardening, Pets, Monster Rancher, Wardrobe, Workshop Tycoon & Sky Obby).

---

## Core Gameplay Pillars

### 1. The Sanctuary Estate (Safe Zone) & Frontier Barrier Gate
New worlds spawn you at the gates of your **Sanctuary Estate** — a monster-free haven equipped with:
- **2-Story Manor, Library & Crafting Hall**: Pre-stocked with a **Tech Workbench**, **Arcane Altar**, **Stone Hearth Forges**, **Clothing Design Wall**, **Workshop Tycoon Extractor**, and **Sanctuary Auto-Stash Vault**.
- **Sims-Style Mansion Wing Builder**: Right-click the **Sanctuary Architect Table** (or run `/mansion_build <wing>`) to snap-build furnished architectural wings onto the estate (*Trophy & Relic Hall*, *Greenhouse Conservatory*, *Monster Rancher Barn*, *Co-op Guest Quarters*, *Observatory Spire*) for 6 scrap each — or **free** in `/ghost` mode.
- **Homesteading, Monster Rancher & Mini-Games**:
  - Till dirt/grass with a **Gardener's Trowel**, grow 3-stage **Aether Herbs** (harvested into Stimpaks, Lore Elixirs, Berries, and Animal Feed), and feed/milk paddock livestock.
  - Hatch **Monster Cores** (dropped by wilderness enemies!) at the **Monster Rancher Shrine**, train Power/HP/Speed with scrap or farm produce, and summon combat companions that evolve visually at **Lv 3** and **Lv 5**.
  - Upgrade **Workshop Tycoon Extractors** across Tiers 1–5 for passive scrap & stimpak generation, or run `/spawn_obby` for a timed 14-platform **Sky Obby** course with bounce pads, speed ramps, and checkpoint fall-recovery.
- **Auto-Stash Vault & Inventory Sorting**: Right-click the vault (or run `/stash` / `/sort`) to browse 48 persistent slots across `All`, `Gear`, `Materials`, `Homestead`, and `Relics` tabs, dump non-hotbar loot in one click, and consolidate/sort your pack while preserving weapon rarity & wear.
- **Frontier Barrier Gate**: Step up to the glowing south gate and right-click to warp 120 blocks out into the untamed **Wilderness Frontier**. Run `/sanctuary` anytime to return home safely.

### 2. Exploration-First World, Handcrafted Cities & Bizarre Dimensions
You spawn with a full **Explorer Starter Kit** (Scrap Pickaxe, Hatchet, Blade, Stimpaks, Lanterns, **Explorer Wayfinder**, **Dimensional Rift Tuner**, **Explorer's Field Guide**, and **World Chronicle Tome**):
- **Biomes & Ruins**: Explore Grasslands, Shores, Irradiated Ashlands (with damaging Rad Crystals & charred deadwood), and Ancient Mossy Highlands dotted with **Skyrim-style Monolith Face Shrines**, **Fallout Relay Bunkers**, **Subterranean 4-Room Vaults** (with **Sealed Vault Doors** unlocked by boss-dropped **Vault Master Keycards**), and claimable **Wasteland Outposts**.
- **Handcrafted Cities**: Discover (or test-spawn via `/spawn_area citadel | observatory | barrow`) the walled 35×35 **Scrapheap Citadel**, glass-domed **Sunken Observatory**, and subterranean **Sky Barrow** crypt, populated by named NPCs and boss guardians (*Overseer Mk-IX* and *Runed Colossus*).
- **Three Vertical Dimensions**: Use the **Dimensional Rift Tuner** (or `/dim backrooms | void | chaos | overworld`) to open physical shimmering portals or rift-jump directly into:
  - **Liminal Backrooms** (`y = -10000`): Endless damp wallpaper corridors, mustard carpet, and buzzing fluorescent ceiling grids.
  - **Monolith Void** (`y = -15000`): Low-gravity (`0.55g`) floating obsidian islands crowned with resonant crystal spires.
  - **Random Material Chaos** (`y = -20000`): Surreal floating pillars forged from 2–3 world-seed-selected materials (iridescent bismuth, static-glitched glass, contained plasma).

### 3. Asymmetric Tech × Magic Travel & Synergies
Choose engineering, sorcery, or fuse both:
- **Flight & Mounts**: Craft a **Scrap Jetpack** (duration & speed scale with `Tech`) or a **Tome of Aether Flight** (scales with `Arcane`), ride a ground **Hoverbike**, or fly on an **Aether Steed**.
- **Cross-Over Synergies**: Cast **Overcharge Spells** (+3 damage to Tech rifles/blasters and boosts **Tesla Defense Turrets** from 5 → 8 damage for you and nearby co-op allies) or trigger **Arcane Capacitors** (+4 AoE lightning splash on Magic staffs and Arcane Nova).

### 4. Inclusive Co-op & Built-In Co-Design (`/ghost` & `/idea`)
- **Co-op Hunting Bonuses**: Fighting near non-ghost teammates automatically shares **+50% bonus XP** and **+50% faction reputation gains**.
- **Ghost Builder Mode (`/ghost`)**: Makes a player completely invulnerable (and unable to harm monsters/players), grants floaty low-gravity jump physics, prefixes their nametag with `[Ghost]`, and makes Mansion Wing expansions free — perfect for younger players or builders who want to explore and decorate stress-free alongside combat players.
- **In-Game Design Scribe (`/idea`)**: Right-click the **Design Scribe NPC** in the Sanctuary Crafting Hall (or type `/idea <note>`) to record timestamped, coordinate-tagged design ideas directly to `design_notes.txt` inside the world folder for review.

---

## Local LLM NPCs, Talking Pets & Voice Bridge Setup

Relicbound runs 100% playable offline (NPCs still trade, guard, delve, and fight; pets speak in cute animal sounds), and comes alive when pointed at any OpenAI-compatible local LLM server (`llama-server`, Ollama, LM Studio, vLLM):

Add to your `minetest.conf` (or `luanti.conf`):

```ini
secure.http_mods = craftler_npc
craftler_npc.llm_url = http://127.0.0.1:8080/v1/chat/completions
craftler_npc.llm_model = llama-3.1-8b-instruct
craftler_npc.llm_api_key = YOUR_OPTIONAL_BEARER_KEY

# Optional local TTS + Microphone STT sidecar (tools/voice_bridge.py):
craftler_npc.voice_enabled = false
craftler_npc.voice_url = http://127.0.0.1:8765
```

To enable spoken NPC replies and the **Mic** button in NPC dialogue, run the optional sidecar:

```bash
python3 tools/voice_bridge.py
```

---

## In-Game Commands & Controls Reference

| Command / Key | What It Does |
| :--- | :--- |
| **`I`** | Open inventory tabs: **Crafting**, **Character** (stats & armor), **Chronicle**, **Factions**, **Quests** |
| **`Enter`** (in NPC/Pet chat) | Send message directly without clicking *Send* |
| `/sanctuary` | Warp safely back to the Sanctuary Estate courtyard |
| `/stash` / `/sort` | Open your 48-slot **Auto-Stash Vault** / consolidate & sort main inventory |
| `/ghost` | Toggle invulnerable **Ghost Builder Mode** (free mansion wings + floaty builder physics) |
| `/nv` (or `/nightvision`) | Toggle Minecraft-style fullbright dark vision |
| `/skill <slam\|emp\|nova>` | Cast an active RPG skill (`/cast` also works) |
| `/socket` | Socket a rune from your pack into your wielded weapon |
| `/dim <backrooms\|void\|chaos\|overworld>` | Rift-jump between dimensions |
| `/mansion_build <trophy\|greenhouse\|barn\|quarters\|observatory>` | Snap-build a furnished wing onto the Sanctuary Estate |
| `/wardrobe` | Open the **Clothing Design Wall** outfit customizer |
| `/spawn_pet <dog\|cat\|bird\|frog\|snake>` | Summon a talking animal pet companion |
| `/spawn_obby` | Build a 14-platform **Sky Obby** speed-run course nearby |
| `/idea <note>` | Log a coordinate-stamped game design note to `design_notes.txt` |
| `/lore [full]` / `/quests` | Print world lore summary (or switch to Chronicle tab) / view active quests |
| `/showcase` / `/showcase_all` | Raise a testing showcase plaza (or full 3-city Showcase World campus) |

---

## Repository Architecture & Automated Testing

All custom textures are generated at **32×32** (2× vanilla 16×16 voxel resolution) via deterministic Python/Pillow scripts in [`tools/`](tools/).

- `mods/craftler_core` — Terrain, 4 biomes, fast tools, night vision, Field Guide & Chronicle books, Auto-Stash Vault, Ghost Mode, & Adventurer Gravestones
- `mods/craftler_lore` — 200-year deterministic world pre-history, 3 epochs, 4 factions, 3 relics, & 3 site-bound secrets
- `mods/craftler_factions` — Reputation (`-100..+100`), dynamic War/Alliance simulation, diplomatic gifts, & hostile bounty patrols
- `mods/craftler_npc` — 3D `character.b3d` local-LLM villagers, memory, scrap trading/upgrades, dungeon combat/leveling, & Voice Bridge client
- `mods/craftler_quests` — Procedural faction hunt quests & rewards
- `mods/craftler_rpg` — Levels, Might/Tech/Arcane stats, scarce-charge rarity loot, 3-slot armor, active skills, rune socketing, Tech Bench, Arcane Altar, & Tesla Turrets
- `mods/craftler_structures` — Face Shrines, Relay Bunkers, 4-room Vaults, Sealed Vault Doors, Scrapheap Citadel, Sunken Observatory, Sky Barrow, & the 43×43 Sanctuary Estate + Mansion Wing Builder
- `mods/craftler_settlements` — Procedural wasteland outposts, Co-op Settlement Beacons, Village Adoption, & Raider Wave defense
- `mods/craftler_dimensions` — Liminal Backrooms, Monolith Void, Random Material Chaos, portals, & Dimensional Rift Tuner
- `mods/craftler_travel` — Scrap Jetpack, Tome of Aether Flight, Hoverbike, & flying Aether Steed
- `mods/craftler_pets` — Talking dog, cat, bird, frog, & snake companions
- `mods/craftler_fashion` — UV-layered Clothing Design Wall & persistent custom outfits
- `mods/craftler_homestead` — Irrigated gardening, 3-stage Aether Herbs, & livestock tending
- `mods/craftler_ranch` — Monster Rancher Shrine, stat training, & evolving combat companions
- `mods/craftler_tycoon` — 5-tier Workshop Tycoon Extractors & 14-platform Sky Obby course
- Vendored zero-conflict base libraries: `player_api`, `sfinv`, `mobs` (`mobs_redo`), `mobs_animal`, `mobs_monster`, `hudbars`, `castle_masonry`, `scifi_nodes`

Run the automated syntax, static-analysis, and unit test suite locally:

```bash
find mods/craftler_* -name '*.lua' -exec luac5.1 -p {} +
luacheck mods/craftler_*
lua5.1 tests/run_lua_tests.lua
python3 tests/test_npc_llm.py
```
