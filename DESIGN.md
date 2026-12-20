# Relicbound — Design Document & Overnight Roadmap

## Vision
**Relicbound** is a standalone Luanti voxel co-op RPG blending:
- **Dwarf Fortress**: 200-year procedural world pre-history, cataclysms, named heroes, and lost legendary relics (`craftler_lore`).
- **Master of Orion 2 / Civ 4 / Alpha Centauri**: 4 ideological factions with territory, rivalries, diplomacy, and LLM-driven NPCs whose dialogue changes reputation, issues quests, and recruits companions (`craftler_factions`, `craftler_npc`).
- **Diablo 2**: XP, levels, Might/Tech/Arcane stats, active skills, rarity/affix gear, armor, and named bosses (`craftler_rpg`, `craftler_quests`).
- **Minecraft**: Procedural biomes, voxel co-op base building, tech-tier crafting, and survival (`craftler_core`, `craftler_structures`, `sfinv`, `mobs_animal`).

## Completed (Milestones 1–5)
- `menu/` art + `sfinv` + `mobs_redo` + `mobs_animal` + `player_api`
- `craftler_core`: Biomes, trees, `/nightvision`, starter tools, co-op death handling
- `craftler_lore`: Persistent 200-year chronicle + `Chronicle` tab + `/lore`
- `craftler_factions`: Reputation `-100..+100`, stances, `Factions` tab
- `craftler_npc`: 3D `character.b3d` NPCs, Enter-to-send, lore/faction-aware LLM chat, `[REP]`, `[RECRUIT]`, `[SHARE_LORE]`, `[OFFER_QUEST]`
- `craftler_rpg`: Stats/levels, `Character` tab, HUD, 5 melee/ranged weapons, rarity loot, `loot_crate`, 3 enemy types
- `craftler_structures`: Skyrim Face Shrine, Fallout Relay Bunker, Surface-to-Vault complex, `/showcase`
- `craftler_quests`: Procedural kill quests, `Quests` tab, `/quests`

## Active Overnight Queue (Milestones 6–11)
- **M6 — Armor, Equipped Gear & Active RPG Skills:** Helmet/Chest/Boots (Scrap, Vault-Suit, Rune-Plate), damage reduction, stat bonuses, and 3 active skills (*Power Slam*, *EMP Pulse*, *Arcane Nova*).
- **M7 — NPC Barter/Trading & Role Services:** Faction-discounted shop UI in NPC dialog, medkits/ammo/gear trading, Scout structure hints, Blacksmith gear upgrades.
- **M8 — Settlements & Co-op Base Defense:** Procedural wasteland outposts, claimable Settlement Beacon, guard-assigned NPCs, and raider wave events.
- **M9 — Deep Biomes, Named Bosses & Legendary Relics:** Irradiated Ashlands & Ancient Highlands biomes, *Overseer Mk-IX* & *Runed Colossus* bosses guarding the 3 `craftler_lore` relics.
- **M10 — Tech Bench, Consumables & Crafting Progression:** Medkits, Arcane Elixirs, Energy Cells, and upgrade recipes.
- **M11 — Automated Lua Test Suite (`tests/run_lua_tests.lua`):** Headless `lua5.1` tests covering lore, factions, loot/XP, quests, and structures.
