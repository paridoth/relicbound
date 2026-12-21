# Relicbound — Master Design Document & Long-Run Roadmap

**Relicbound** is a standalone Luanti (`5.8.0+`, verified on `5.18.1`) procedural voxel co-op RPG blending:
- **Dwarf Fortress**: 200-year procedural world pre-history, epochs, secrets, artifact provenance, wandering forgotten beasts, and living chronicles (`craftler_lore`).
- **Master of Orion 2 / Civ 4 / Alpha Centauri**: 4 ideological factions with dynamic Wars/Alliances, diplomatic treaties, tech research trees, world wonders, caravans, village adoption, and local-LLM-driven 3D NPCs (`craftler_factions`, `craftler_npc`, `craftler_settlements`).
- **Diablo II**: XP, levels, Might/Tech/Arcane stats, scarce-charge rarity gear, prefix/suffix affixes, 3-piece armor set bonuses, rune socketing, Relic Forge transmuting, elite monster packs, wilderness shrines, active skills, and Adventurer Gravestones (`craftler_rpg`, `craftler_quests`).
- **Neverwinter Nights**: Passive class feats, companion AI tactics, vault traps & lockpicking, and wilderness campfires (`craftler_rpg`, `craftler_npc`, `craftler_structures`).
- **Fallout**: Field Radio broadcasts, radiation & chems, terminal hacking (`Tech` skill checks), weapon mods, and post-apocalyptic vaults/bunkers (`craftler_core`, `craftler_structures`, `craftler_rpg`).
- **Minecraft + Cozy Sanctuary Estate**: 7 diverse biomes, safe-zone 43×43 Sanctuary Mansion Estate with Sims-style wing building, peaceful gardening, livestock raising, Monster Rancher, Workshop Tycoon, Sky Obby, Auto-Stash Vault, Ghost Builder Mode (`/ghost`), and holdable dynamic light sources.

---

## Completed Foundation (M1–M35 + Landscape/Audio/Review Pass)

- **Core & World (`craftler_core`, `default`)**: 7 biomes (Grassland, Shore, Ashlands, Highlands, Pine Forest, Red Wastes, Glow Mire), fixed Oak/Pine/Deadwood tree schematics, ground cover & boulders, Minecraft-style `Left Ctrl` sprint, holdable dynamic lights + `/nv`, readable Field Guide & Chronicle books, 48-slot Auto-Stash Vault (`/stash`, `/sort`), Ghost Builder Mode (`/ghost`), Adventurer Gravestones, Design Scribe (`/idea`), real `minetest_game` foley `.ogg` sounds + procedural RPG/portal `.ogg` FX.
- **Lore, Factions, NPCs & Pets**: Persistent 200-year chronicle (3 epochs, 4 factions, 3 relics, 3 secrets), reputation/diplomacy simulation, bounty patrols, 3D `character.b3d` local-LLM NPCs with memory/trade/combat/modes, cross-platform `tools/voice_bridge.py` (TTS + `faster-whisper` STT), and talking pets.
- **RPG, Cities, Dimensions, Travel & Sanctuary**: Stats/skills/armor/sockets/synergies, scarce-charge loot, 9 enemy/boss types, 3 handcrafted cities + procedural shrines/bunkers/vaults/outposts, 3 vertical dimensions (Backrooms, Monolith Void, Random Material Chaos), asymmetric Tech vs. Magic flight & mounts, Clothing Design Wall, Homesteading, Monster Rancher, Workshop Tycoon, Sky Obby, and Sims-style Sanctuary Wing Builder.

---

## Automated Quality Gate (Required After EVERY Milestone)

Before committing any milestone, Qwen (`pi`) **must** run and pass:
```bash
./tests/verify_all.sh
```
This runs:
1. `luac5.1 -p` bytecode check on every `.lua` file.
2. `luacheck mods/craftler_* mods/default` (`0 warnings / 0 errors`).
3. `lua5.1 tests/run_lua_tests.lua` (strict Luanti mocks, 3D schematic verticality, biome diversity, NPC movement/state-machine checks, RPG/loot/stash checks).
4. `python3 tests/audit_assets.py` (0 missing `.png`, `.b3d`, or `.ogg` assets).
5. `python3 tests/test_voice_bridge.py` (Voice Bridge `/health` + `/speak` + in-memory STT check).
6. Headless C++ `org.luanti.luanti --server --gameid relicbound` boot check (0 `ERROR` lines).

---

## Long-Run Unattended Roadmap (M36–M55)

Each milestone is designed to be self-contained, testable via `tests/run_lua_tests.lua`, and verifiable by `./tests/verify_all.sh`.

### Phase A — Diablo II Depth (`craftler_rpg`, `craftler_core`)
- **M36 — Recall Stone & Town Portal Scrolls**: Craftable `craftler_core:recall_stone` (save wilderness waypoint + `/recall` with 60s cooldown, violet burst, portal sound) and consumable `craftler_core:town_portal_scroll` that opens a temporary 30s glowing Sanctuary return portal in the wilds.
- **M37 — Diablo Prefix & Suffix Affixes + Artifact Provenance**: Expand `craftler_rpg/loot.lua` so Rare/Legendary drops roll a **Prefix** (*Voltaic*, *Vampiric*, *Overclocked*, *Runeforged*, *Aetherial*) and **Suffix** (*of Leeching*, *of the Titan*, *of Haste*, *of Warding*), plus **Dwarf Fortress-style provenance lore** on Legendaries naming the maker, epoch, and faction from `craftler_lore`.
- **M38 — 3-Piece Armor Set Bonuses**: Wearing 3/3 matching pieces in `craftler_rpg/armor.lua` activates a live Set Bonus shown on the Character tab:
  - *Scrap Set (3/3)*: **Scavenger's Fortitude** (+4 bonus armor & +15% scrap drops).
  - *Vault Tech Set (3/3)*: **Servo Overdrive** (+20% movement speed & +2 ranged damage).
  - *Rune Set (3/3)*: **Aether Regeneration** (+1 HP every 5s & -2s skill cooldowns).
- **M39 — Relic Forge (Horadric Cube Transmuter)**: Placeable `craftler_rpg:relic_forge` node + UI allowing players to: (1) **Reforge Rarity** (reroll affixes on a weapon for 6 scrap), (2) **Recharge Relic** (restore 50% weapon wear for 4 scrap + 1 rad crystal), and (3) **Fuse 3 Common Weapons → 1 Guaranteed Rare+**.
- **M40 — Elite / Champion Monster Packs & Wilderness Shrines**:
  - 20% of spawned wilderness enemies promote to **Elite** with a glowing nametag affix (*[Swift]*, *[Berserk]*, *[Thorns]*, *[Arcane-Shielded]*), 1.6× HP, and guaranteed loot/rune drops.
  - Procedural **Wilderness Shrines** (`craftler_structures:shrine_combat`, `shrine_xp`, `shrine_regen`, `shrine_fortune`) granting 45s co-op aura buffs on right-click.

### Phase B — Neverwinter Nights & Fallout Systems
- **M41 — Passive Class Feats (NWN)**: Unlock 1 **Feat Point** every 3 levels on the `Character` tab with 6 selectable passive feats: *Dual-Strike* (15% double damage), *Trap Sense* (disarm & detect traps), *Arcane Shield* (periodic 4-HP ward), *Master Scavenger* (+2 scrap from crates), *Pack Mule* (+25% stash/loot luck), *Battle Medic* (Stimpaks heal nearby co-op allies too).
- **M42 — Vault Traps & Locked Relic Chests (NWN)**: Pressure-plate **Shock Traps** and **Dart Traps** inside procedural vaults/barrows, plus **Locked Relic Chests** opened via `Tech >= 4` lockpicking check, a **Scrap Lockpick**, or *Trap Sense*.
- **M43 — Wilderness Campfires & Well-Rested Buff (NWN)**: Craftable `craftler_core:campfire` (lit nodebox with fire particles, light 11); right-clicking near a campfire heals to full HP, cooks raw meat/berries into hearty rations, and grants a 5-minute **Well-Rested (+15% XP)** buff.
- **M44 — Terminal Hacking & Field Radio (Fallout)**:
  - Make `craftler_structures:console` interactive: right-click to run a `Tech` skill check (or 3-guess Fallout word-lock mini-game) to unlock hidden Chronicle secrets, disable nearby traps, or award bonus XP/loot coordinates.
  - Craftable `craftler_core:field_radio` craftitem + `/radio` that broadcasts live faction War/Alliance news, nearest uncharted ruin coordinates, and radiant bounty alerts.
- **M45 — Radiation & Chems (Fallout)**: Standing in **Ashlands** or near **Rad Crystals** builds a `rad` meter (0–100) shown on HUD; high rads reduce max effective HP until cleared with craftable **Rad-Away** or blocked for 2 minutes with **Rad-X**.

### Phase C — Master of Orion 2 / Civ 4 / Alpha Centauri Strategy
- **M46 — Sanctuary Research Lab & Tech Tree (MoO2/SMAC)**: New `craftler_tycoon:research_console` in the Sanctuary Library with a 3-branch persistent world **Tech Tree** (*Engineering*, *Arcana*, *Homestead*) funded by scrap + relics/herbs, unlocking permanent co-op perks (faster extractors, cheaper mansion wings, stronger turrets, bonus weapon charges).
- **M47 — Diplomatic Treaties & Faction Quests Expansion (Civ 4)**: Add **Open Borders** (free fast-travel to faction outposts), **Research Pact** (+20% XP & tech progress), and **Mutual Defense** (allied NPC guards spawn when your settlement is raided) to the `Factions` tab when Friendly/Allied.
- **M48 — World Wonders at the Sanctuary Estate (Civ 4)**: Monumental snap-build Sanctuary Wonders (*The Aether Lighthouse*, *Great Archive Dome*, *Grand Foundry Spire*) costing high scrap + 1 Legendary Relic Token each, granting permanent server-wide co-op buffs.
- **M49 — Wandering Trade Caravans & Escort Events (Fallout/Civ)**: Spawn armed **Merchant Caravans** (Merchant NPC + Pack Guard) near outposts that sell rare runes/keycards and offer timed escort defense bonuses.

### Phase D — Dwarf Fortress Living World & Co-op Polish
- **M50 — Wandering Forgotten Beasts / World Titans (DF)**: Every ~15 minutes (or `/spawn_titan`), a procedurally named **Forgotten Beast** with randomized title, element, and Chronicle entry spawns in the Wilderness Frontier, dropping a guaranteed Legendary item + Relic Token + Monster Core.
- **M51 — Companion AI Tactics & NPC Relationships (NWN/DF)**: Add a compact **Tactics** toggle in NPC dialogue (*Aggressive* / *Defensive* / *Follow Close* / *Stay*) and record shared combat memories (`"Fought beside <player> against a Stone Guardian"`) fed into the LLM prompt.
- **M52 — Waystone Fast-Travel Network (Minecraft/RPG)**: Craftable `craftler_structures:waystone` nodes that players can name and link; right-clicking any Waystone opens a destination list of all discovered Waystones + Sanctuary Estate.
- **M53 — Fishing & Cooking (Minecraft/Homestead)**: Craftable `craftler_homestead:fishing_rod` usable on water for fish + sunken scrap/relics, plus cooking recipes at the Hearth Forge / Campfire for timed stat-boost meals (*Might Stew*, *Arcane Tea*, *Tech Espresso*).
- **M54 — Monster Rancher Arena & Tournaments**: Add a **Sparring Ring** wing/command where your trained Monster Rancher companion battles scaled arena waves for bonus XP, Monster Cores, and evolution badges.
- **M55 — Co-op Party HUD & Polish Pass**: Live top-right **Co-op Party HUD** displaying nearby teammates' names, HP bars, distance, and `[Ghost]` indicator, plus a full regression audit across `./tests/verify_all.sh`.
