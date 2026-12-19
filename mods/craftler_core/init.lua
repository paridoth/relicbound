-- craftler_core: minimal core mod for the Craftler game

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)

core.log("action", "craftler_core loaded from " .. modpath)

-- Placeholder starter node: simple stone.
core.register_node("craftler_core:stone", {
	description = "Stone",
	tiles = {"craftler_stone.png"},
	groups = {cracky = 3},
	is_ground_content = true,
	drop = "craftler_core:cobble",
})

-- Placeholder starter node: simple dirt.
core.register_node("craftler_core:dirt", {
	description = "Dirt",
	tiles = {"craftler_dirt.png"},
	groups = {crumbly = 3, soil = 1},
	is_ground_content = true,
})

-- Crafted result of stone (placeholder cobble).
core.register_node("craftler_core:cobble", {
	description = "Cobble",
	tiles = {"craftler_stone.png"},
	groups = {cracky = 2, stone = 1},
})

-- Simple crafting recipe from the starter nodes.
core.register_craft({
	type = "shapeless",
	output = "craftler_core:cobble",
	recipe = {"craftler_core:stone"},
})

core.log("action", "registered starter nodes: craftler_core:stone, craftler_core:dirt")