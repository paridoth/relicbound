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

-- Grass (dirt with a green top overlay) --------------------------------------

core.register_node("craftler_core:grass", {
	description = "Grass",
	-- Top face is grass-green, sides/bottom are dirt.
	tiles = {"craftler_grass_top.png",
		"craftler_dirt.png", "craftler_dirt.png"},
	drop = "craftler_core:dirt",
	groups = {crumbly = 3, soil = 1, spreading_dirt_type = 1},
})

-- Sand ------------------------------------------------------------------------

core.register_node("craftler_core:sand", {
	description = "Sand",
	tiles = {"craftler_sand.png"},
	groups = {crumbly = 3, falling_node = 1},
	sounds = {dig_ground = {}},
})

-- Water ------------------------------------------------------------------------

core.register_node("craftler_core:water_source", {
	description = "Water",
	tiles = {"craftler_water.png"},
	special_tiles = {{name = "craftler_water.png", backface_culling = false}},
	drawtype = "liquid",
	waving = 1,
	walkable = false,
	drowning = true,
	pointable = false,
	liquidtype = "source",
	liquid_alternative_flowing = "craftler_core:water_source",
	liquid_alternative_source = "craftler_core:water_source",
	liquid_renewable = false,
})

-- Tree and leaves ---------------------------------------------------------------

core.register_node("craftler_core:tree", {
	description = "Tree",
	tiles = {"craftler_tree.png", "craftler_tree.png", "craftler_tree.png"},
	groups = {tree = 1, choppy = 2, flammable = 2},
})

core.register_node("craftler_core:leaves", {
	description = "Leaves",
	tiles = {"craftler_leaves.png"},
	drawtype = "allfaces",
	sunlight_propagates = true,
	groups = {snappy = 1, leaf_node = 1, flammable = 3},
})

-- Mapgen aliases -----------------------------------------------------------------

core.register_alias("mapgen_stone", "craftler_core:stone")
core.register_alias("mapgen_dirt", "craftler_core:dirt")
core.register_alias("mapgen_dirt_with_grass", "craftler_core:grass")
core.register_alias("mapgen_sand", "craftler_core:sand")
core.register_alias("mapgen_water_source", "craftler_core:water_source")
core.register_alias("mapgen_river_water_source", "craftler_core:water_source")

-- Biomes -------------------------------------------------------------------------

core.register_biome({
	name = "craftler_grassland",
	node_top = "craftler_core:grass",
	depth_top = 1,
	node_filler = "craftler_core:dirt",
	depth_filler = 3,
	node_stone = "craftler_core:stone",
	y_min = 1,
	y_max = 31000,
})

core.register_biome({
	name = "craftler_shore",
	node_top = "craftler_core:sand",
	depth_top = 1,
	node_filler = "craftler_core:dirt",
	depth_filler = 2,
	node_stone = "craftler_core:stone",
	y_min = -5,
	y_max = 3,
})

-- Tree decoration -----------------------------------------------------------------

local function tree_schematic()
	local sx, sy, sz = 5, 8, 5
	local cx, cz = 2, 2 -- trunk column (center of 5x5 footprint, 0..4)
	-- Flat node list in [z [y [x]]] order per the Schematic specifier docs.
	local data = {}
	for i = 1, sx * sy * sz do
		data[i] = {name = "air"}
	end
	local function set(x, y, z, name)
		if x < 0 or y < 0 or z < 0 or x >= sx or y >= sy or z >= sz then return end
		data[1 + x + z * sx + y * sx * sz] = {name = name}
	end
	-- Trunk: 4 tall.
	for y = 0, 3 do
		set(cx, y, cz, "craftler_core:tree")
	end
	-- Leaf blob around the top of the trunk.
	for dy = -1, 2 do
		local r = dy >= 1 and 2 or 1
		for dx = -r, r do
			for dz = -r, r do
				if not (dx == 0 and dz == 0 and dy <= 0) then
					set(cx + dx, 4 + dy, cz + dz, "craftler_core:leaves")
				end
			end
		end
	end
	-- Top tuft.
	set(cx, 7, cz, "craftler_core:leaves")
	return {size = {x = sx, y = sy, z = sz}, data = data}
end

core.register_decoration({
	name = "craftler_core:tree",
	deco_type = "schematic",
	schematic = tree_schematic(),
	flags = "place_center_x, place_center_z",
	place_on = {"craftler_core:grass"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_grassland"},
	fill_ratio = 0.005,
})

core.log("action", "registered starter nodes, biomes, and tree decoration")