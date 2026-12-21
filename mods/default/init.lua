-- Lightweight `default` compatibility shim for Relicbound.
-- Provides sound stubs, GUI theme strings, and item aliases so vendored mods
-- (`castle_masonry`, `scifi_nodes`, `mobs_animal`, `mobs_monster`) load cleanly
-- and integrate with Relicbound's blocks and Salvaged Scrap economy.

default = rawget(_G, "default") or {}

default.LIGHT_MAX = 14
default.gui_bg = ""
default.gui_bg_img = ""
default.gui_slots = ""

function default.get_hotbar_bg(_x, _y)
	return ""
end

-- Real Luanti node sound tables backed by open-source foley .ogg assets in
-- mods/craftler_core/sounds/ (vendored from minetest_game `default` mod,
-- numbered .1/.2/.3 variants resolved by the engine like upstream).
local SFX_FOOT_GRASS = {name = "default_grass_footstep", gain = 0.45}
local SFX_FOOT_WOOD = {name = "default_wood_footstep", gain = 0.5}
-- minetest_game has no "stone" footstep; the hard-material set is
-- default_hard_footstep (used upstream by node_sound_stone_defaults).
local SFX_FOOT_STONE = {name = "default_hard_footstep", gain = 0.4}

local function snd(footstep, dig_gain)
	return {
		footstep = footstep,
		dig = {name = "default_dig_cracky", gain = dig_gain},
		dug = {name = "default_dug_node", gain = 0.5},
		place = {name = "default_place_node", gain = 0.5},
	}
end

function default.node_sound_defaults()
	return snd(SFX_FOOT_GRASS, 0.35)
end

function default.node_sound_stone_defaults()
	return snd(SFX_FOOT_STONE, 0.5)
end

function default.node_sound_dirt_defaults()
	return snd(SFX_FOOT_GRASS, 0.3)
end

function default.node_sound_sand_defaults()
	return snd(SFX_FOOT_GRASS, 0.25)
end

function default.node_sound_gravel_defaults()
	return snd(SFX_FOOT_STONE, 0.4)
end

function default.node_sound_wood_defaults()
	return snd(SFX_FOOT_WOOD, 0.35)
end

function default.node_sound_leaves_defaults()
	return snd(SFX_FOOT_GRASS, 0.2)
end

function default.node_sound_glass_defaults()
	return snd(SFX_FOOT_STONE, 0.5)
end

function default.node_sound_ice_defaults()
	return snd(SFX_FOOT_STONE, 0.3)
end

function default.node_sound_metal_defaults()
	return snd(SFX_FOOT_STONE, 0.45)
end

function default.node_sound_water_defaults()
	return snd(SFX_FOOT_GRASS, 0.25)
end

function default.node_sound_snow_defaults()
	return snd(SFX_FOOT_GRASS, 0.2)
end

-- Additional material aliases bridging castle_masonry & scifi_nodes to Relicbound.
core.register_alias("default:cobble", "craftler_core:cobble")
core.register_alias("default:mossycobble", "craftler_core:mossy_stone")
core.register_alias("default:desert_stone", "craftler_core:stone")
core.register_alias("default:sandstone", "craftler_core:sand")
core.register_alias("default:gravel", "craftler_core:cobble")
core.register_alias("default:steel_ingot", "craftler_core:scrap")
core.register_alias("default:iron_lump", "craftler_core:scrap")
core.register_alias("default:mese_crystal", "craftler_core:rad_crystal")
core.register_alias("default:torch", "craftler_structures:lantern")
core.register_alias("default:glass", "craftler_structures:vault_glass")
core.register_alias("default:stonebrick", "craftler_structures:stone_brick")
core.register_alias("default:obsidian", "craftler_dimensions:void_obsidian")
