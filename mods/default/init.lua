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

local function sound_stub(tbl)
	return tbl or {}
end

default.node_sound_defaults = sound_stub
default.node_sound_stone_defaults = sound_stub
default.node_sound_dirt_defaults = sound_stub
default.node_sound_sand_defaults = sound_stub
default.node_sound_gravel_defaults = sound_stub
default.node_sound_wood_defaults = sound_stub
default.node_sound_leaves_defaults = sound_stub
default.node_sound_glass_defaults = sound_stub
default.node_sound_ice_defaults = sound_stub
default.node_sound_metal_defaults = sound_stub
default.node_sound_water_defaults = sound_stub
default.node_sound_snow_defaults = sound_stub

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
