-- craftler_core: core terrain, tools, biomes, night vision, books, stash,
-- and co-op systems for Relicbound.

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)

-- Cross-mod Lua API table (populated further down / by coop.lua).
craftler_core = rawget(_G, "craftler_core") or {}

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

-- Crafted result of stone.
core.register_node("craftler_core:cobble", {
	description = "Cobble",
	tiles = {"craftler_cobble.png"},
	groups = {cracky = 2, stone = 1},
})

-- Simple crafting recipe from the starter nodes.
core.register_craft({
	type = "shapeless",
	output = "craftler_core:cobble",
	recipe = {"craftler_core:stone"},
})

-- Wood ------------------------------------------------------------------------

core.register_node("craftler_core:wood", {
	description = "Wood Planks",
	tiles = {"craftler_wood.png"},
	groups = {snappy = 1, choppy = 2, flammable = 1, wood = 1},
})

core.register_craft({
	type = "shapeless",
	output = "craftler_core:wood 4",
	recipe = {"craftler_core:tree"},
})

-- Salvaged scrap -----------------------------------------------------------------

core.register_craftitem("craftler_core:scrap", {
	description = "Salvaged Scrap",
	inventory_image = "craftler_scrap.png",
})

-- Tools ---------------------------------------------------------------------------

-- Snappy mining: fast cracky times so base architecture digging stays fun
-- instead of sloggy vanilla pacing.
core.register_tool("craftler_core:pick_stone", {
	description = "Stone Pickaxe",
	inventory_image = "craftler_pick_stone.png",
	tool_capabilities = {
		full_punch_interval = 0.8,
		punch_attack_uses = 60,
		groupcaps = {
			cracky = {times = {[1] = 0.9, [2] = 0.45, [3] = 0.2},
				uses = 60, maxlevel = 3},
		},
		damage_groups = {fleshy = 3},
	}
})

core.register_tool("craftler_core:pick_scrap", {
	description = "Scrap Pickaxe",
	inventory_image = "craftler_pick_scrap.png",
	tool_capabilities = {
		full_punch_interval = 0.7,
		punch_attack_uses = 120,
		groupcaps = {
			cracky = {times = {[1] = 0.9, [2] = 0.45, [3] = 0.2},
				uses = 120, maxlevel = 3},
		},
		damage_groups = {fleshy = 4},
	}
})

-- Fast-chopping scrap hatchet: trees and crates fall quick.
core.register_tool("craftler_core:axe_scrap", {
	description = "Scrap Hatchet",
	inventory_image = "craftler_axe_scrap.png",
	tool_capabilities = {
		full_punch_interval = 0.8,
		punch_attack_uses = 120,
		groupcaps = {
			choppy = {times = {[1] = 0.8, [2] = 0.4, [3] = 0.2},
				uses = 120, maxlevel = 3},
		},
		damage_groups = {fleshy = 4},
	}
})

core.register_tool("craftler_core:sword_scrap", {
	description = "Scrap Blade",
	inventory_image = "craftler_sword_scrap.png",
	tool_capabilities = {
		punch_attack_uses = 90,
		damage_groups = {fleshy = 6},
	}
})

-- Tool crafting recipes (standard 3x3 shapes).

core.register_craft({
	output = "craftler_core:pick_stone",
	recipe = {
		{"craftler_core:cobble", "craftler_core:cobble", "craftler_core:cobble"},
		{"", "craftler_core:tree", ""},
		{"", "craftler_core:tree", ""},
	}
})

core.register_craft({
	output = "craftler_core:pick_scrap",
	recipe = {
		{"craftler_core:scrap", "craftler_core:scrap", "craftler_core:scrap"},
		{"", "craftler_core:tree", ""},
		{"", "craftler_core:tree", ""},
	}
})

core.register_craft({
	output = "craftler_core:axe_scrap",
	recipe = {
		{"craftler_core:scrap", "craftler_core:scrap", ""},
		{"craftler_core:scrap", "craftler_core:tree", ""},
		{"", "craftler_core:tree", ""},
	}
})

core.register_craft({
	output = "craftler_core:sword_scrap",
	recipe = {
		{"", "craftler_core:scrap", ""},
		{"", "craftler_core:scrap", ""},
		{"", "craftler_core:tree", ""},
	}
})

-- Irradiated wasteland nodes --------------------------------------------------

core.register_node("craftler_core:ash", {
	description = "Irradiated Ash",
	tiles = {"craftler_ash.png"},
	groups = {crumbly = 3, soil = 1},
	drop = "",
})

core.register_node("craftler_core:dead_tree", {
	description = "Charred Deadwood",
	tiles = {"craftler_dead_tree.png", "craftler_dead_tree.png",
		"craftler_dead_tree.png"},
	groups = {tree = 1, choppy = 2, flammable = 2},
})

core.register_node("craftler_core:mossy_stone", {
	description = "Mossy Highland Stone",
	tiles = {"craftler_mossy_stone.png"},
	groups = {cracky = 3, stone = 1},
	drop = "craftler_core:cobble",
})

core.register_node("craftler_core:rad_crystal", {
	description = "Irradiated Crystal",
	tiles = {"craftler_rad_crystal.png"},
	paramtype2 = "facedir",
	light_source = 8,
	damage_per_second = 2,
	drop = "craftler_core:scrap 2",
	groups = {cracky = 2},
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
	drowning = 1,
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

-- Pine conifer: dark bark trunk with needle foliage -------------------------

core.register_node("craftler_core:pine_tree", {
	description = "Pine Trunk",
	tiles = {"craftler_pine_tree.png", "craftler_pine_tree.png",
		"craftler_pine_needles.png"},
	groups = {tree = 1, choppy = 2, flammable = 2},
})

core.register_craft({
	type = "shapeless",
	output = "craftler_core:wood 4",
	recipe = {"craftler_core:pine_tree"},
})

core.register_node("craftler_core:pine_needles", {
	description = "Pine Needles",
	tiles = {"craftler_pine_needles.png"},
	drawtype = "allfaces_optional",
	paramtype = "light",
	sunlight_propagates = true,
	waving = 2,
	groups = {snappy = 1, leaf_node = 1, flammable = 3},
})

-- Red desert terrain ----------------------------------------------------------

core.register_node("craftler_core:red_sand", {
	description = "Red Sand",
	tiles = {"craftler_red_sand.png"},
	groups = {crumbly = 3, falling_node = 1, sand = 1},
})

core.register_node("craftler_core:red_sandstone", {
	description = "Red Sandstone",
	tiles = {"craftler_red_sandstone.png"},
	groups = {cracky = 2, stone = 1},
	drop = "craftler_core:red_sand",
})

-- Ground cover & flora ---------------------------------------------------------

core.register_node("craftler_core:tall_grass", {
	description = "Tall Grass",
	tiles = {"craftler_tall_grass.png"},
	drawtype = "plantlike",
	visual_scale = 0.8,
	paramtype = "light",
	sunlight_propagates = true,
	walkable = false,
	buildable_to = true,
	waving = 1,
	drop = "",
	groups = {snappy = 2, flammable = 2, grass = 1},
})

core.register_node("craftler_core:wildflower", {
	description = "Wildflower",
	tiles = {"craftler_wildflower.png"},
	drawtype = "plantlike",
	visual_scale = 0.7,
	paramtype = "light",
	sunlight_propagates = true,
	walkable = false,
	buildable_to = true,
	waving = 1,
	drop = "",
	groups = {snappy = 2, flammable = 1, flower = 1},
})

core.register_node("craftler_core:glow_mushroom", {
	description = "Glow Mushroom",
	tiles = {"craftler_glow_mushroom.png"},
	drawtype = "plantlike",
	visual_scale = 0.6,
	paramtype = "light",
	sunlight_propagates = true,
	walkable = false,
	light_source = 6,
	drop = "",
	groups = {snappy = 2},
})

core.register_node("craftler_core:dry_shrub", {
	description = "Dry Shrub",
	tiles = {"craftler_dry_shrub.png"},
	drawtype = "plantlike",
	visual_scale = 0.8,
	paramtype = "light",
	sunlight_propagates = true,
	walkable = false,
	buildable_to = true,
	drop = "",
	groups = {snappy = 1, flammable = 3},
})

-- Scattered boulder: irregular mossy-rock nodebox cluster ---------------------

core.register_node("craftler_core:boulder", {
	description = "Mossy Boulder",
	tiles = {"craftler_mossy_stone.png"},
	drawtype = "nodebox",
	paramtype = "light",
	node_box = {
		type = "fixed",
		fixed = {
			{-0.5, -0.5, -0.4, 0.45, 0.15, 0.4},
			{-0.35, -0.2, -0.5, 0.3, 0.35, 0.2},
			{-0.5, -0.35, 0.1, -0.05, 0.25, 0.5},
			{-0.15, 0.1, -0.35, 0.4, 0.5, 0.3},
		},
	},
	selection_box = {
		type = "fixed",
		fixed = {-0.5, -0.5, -0.5, 0.5, 0.5, 0.5},
	},
	sunlight_propagates = true,
	drop = "craftler_core:cobble 2",
	groups = {cracky = 3, stone = 1},
})

-- Mapgen aliases -----------------------------------------------------------------

core.register_alias("mapgen_stone", "craftler_core:stone")
core.register_alias("mapgen_dirt", "craftler_core:dirt")
core.register_alias("mapgen_dirt_with_grass", "craftler_core:grass")
core.register_alias("mapgen_sand", "craftler_core:sand")
core.register_alias("mapgen_stone_mossy", "craftler_core:mossy_stone")
core.register_alias("mapgen_tree_dead", "craftler_core:dead_tree")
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

-- Wasteland biomes -------------------------------------------------------------------

core.register_biome({
	name = "craftler_ashlands",
	node_top = "craftler_core:ash",
	depth_top = 1,
	node_filler = "craftler_core:dirt",
	depth_filler = 2,
	node_stone = "craftler_core:stone",
	y_min = 1,
	y_max = 31000,
	heat_point = 85,
	humidity_point = 15,
})

core.register_biome({
	name = "craftler_highlands",
	node_top = "craftler_core:mossy_stone",
	depth_top = 1,
	node_filler = "craftler_core:stone",
	depth_filler = 3,
	node_stone = "craftler_core:stone",
	y_min = 18,
	y_max = 31000,
	heat_point = 25,
	humidity_point = 45,
})

core.register_biome({
	name = "craftler_pine_forest",
	node_top = "craftler_core:grass",
	depth_top = 1,
	node_filler = "craftler_core:dirt",
	depth_filler = 3,
	node_stone = "craftler_core:stone",
	y_min = 1,
	y_max = 31000,
	heat_point = 30,
	humidity_point = 65,
})

core.register_biome({
	name = "craftler_red_wastes",
	node_top = "craftler_core:red_sand",
	depth_top = 2,
	node_filler = "craftler_core:red_sand",
	depth_filler = 5,
	node_stone = "craftler_core:red_sandstone",
	y_min = 1,
	y_max = 31000,
	heat_point = 90,
	humidity_point = 10,
})

core.register_biome({
	name = "craftler_glow_mire",
	node_top = "craftler_core:grass",
	depth_top = 1,
	node_filler = "craftler_core:dirt",
	depth_filler = 3,
	node_stone = "craftler_core:stone",
	y_min = 1,
	y_max = 31000,
	heat_point = 55,
	humidity_point = 88,
})

-- Ashland decorations -------------------------------------------------------------------

core.register_decoration({
	name = "craftler_core:rad_crystal",
	deco_type = "simple",
	shape = "single",
	height = 1,
	decoration = "craftler_core:rad_crystal",
	place_on = {"craftler_core:stone", "craftler_core:ash"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_ashlands"},
	fill_ratio = 0.004,
})

local function dead_tree_column()
	return {
		size = {x = 1, y = 3, z = 1},
		data = {
			{name = "craftler_core:dead_tree"},
			{name = "craftler_core:dead_tree"},
			{name = "craftler_core:dead_tree"},
		},
	}
end

core.register_decoration({
	name = "craftler_core:dead_tree",
	deco_type = "schematic",
	schematic = dead_tree_column(),
	flags = "place_center_x, place_center_z",
	place_on = {"craftler_core:ash"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_ashlands"},
	fill_ratio = 0.01,
})

-- Ground cover & flora decorations ---------------------------------------------

core.register_decoration({
	name = "craftler_core:tall_grass",
	deco_type = "simple",
	shape = "single",
	height = 1,
	decoration = "craftler_core:tall_grass",
	place_on = {"craftler_core:grass", "craftler_core:dirt"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_grassland", "craftler_glow_mire"},
	fill_ratio = 0.08,
})

core.register_decoration({
	name = "craftler_core:wildflower",
	deco_type = "simple",
	shape = "single",
	height = 1,
	decoration = "craftler_core:wildflower",
	place_on = {"craftler_core:grass"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_grassland"},
	fill_ratio = 0.02,
})

core.register_decoration({
	name = "craftler_core:boulder",
	deco_type = "simple",
	shape = "single",
	height = 1,
	decoration = "craftler_core:boulder",
	place_on = {"craftler_core:grass", "craftler_core:dirt",
		"craftler_core:red_sand", "craftler_core:stone"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_pine_forest", "craftler_red_wastes",
		"craftler_highlands"},
	fill_ratio = 0.008,
})

core.register_decoration({
	name = "craftler_core:dry_shrub",
	deco_type = "simple",
	shape = "single",
	height = 1,
	decoration = "craftler_core:dry_shrub",
	place_on = {"craftler_core:red_sand", "craftler_core:ash",
		"craftler_core:sand"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_red_wastes", "craftler_ashlands"},
	fill_ratio = 0.025,
})

core.register_decoration({
	name = "craftler_core:glow_mushroom",
	deco_type = "simple",
	shape = "single",
	height = 1,
	decoration = "craftler_core:glow_mushroom",
	place_on = {"craftler_core:dirt", "craftler_core:grass"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_glow_mire"},
	fill_ratio = 0.02,
})

-- Tree decoration -----------------------------------------------------------------

-- Tree schematics -------------------------------------------------------------
-- Luanti schematic `data` lists are flat in [z [y [x]]] order (x varies
-- fastest, then y, then z), so the 1-based flat index of (x, y, z) is:
--   1 + x + y * sx + z * sx * sy

-- Filled-schematic helper: every cell starts as air with force_place = false
-- so a tree never carves ugly air cubes into hillsides.
local function schematic_data(sx, sy, sz)
	local data = {}
	for i = 1, sx * sy * sz do
		data[i] = {name = "air", prob = 0, force_place = false}
	end
	return data
end

-- Lush rounded oak: 5-tall trunk with a layered, rounded leaf canopy.
local function tree_schematic()
	local sx, sy, sz = 7, 10, 7
	local cx, cz = 3, 3 -- trunk column (center of 7x7 footprint)
	local data = schematic_data(sx, sy, sz)
	local function set(x, y, z, name)
		if x < 0 or y < 0 or z < 0 or x >= sx or y >= sy or z >= sz then return end
		data[1 + x + y * sx + z * sx * sy] = {name = name}
	end
	-- Trunk: 5 tall.
	for y = 0, 4 do
		set(cx, y, cz, "craftler_core:tree")
	end
	-- Layered rounded crown: three squashed ellipsoid layers of leaves.
	local function leaf_layer(y_center, rx, rz, ry)
		for dy = -ry, ry do
			for dx = -rx, rx do
				for dz = -rz, rz do
					if (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry)
							+ (dz * dz) / (rz * rz) <= 1.0 then
						local keep = not (dx == 0 and dz == 0)
						if keep then
							set(cx + dx, y_center + dy, cz + dz,
								"craftler_core:leaves")
						end
					end
				end
			end
		end
	end
	leaf_layer(5, 3, 3, 1)
	leaf_layer(6, 2, 2, 1)
	leaf_layer(7, 1, 1, 0)
	-- Top tuft.
	set(cx, 8, cz, "craftler_core:leaves")
	return {size = {x = sx, y = sy, z = sz}, data = data}
end

-- Tall conical pine/evergreen: 7-tall trunk in tapering needle tiers.
local function pine_tree_schematic()
	local sx, sy, sz = 5, 12, 5
	local cx, cz = 2, 2
	local data = schematic_data(sx, sy, sz)
	local function set(x, y, z, name)
		if x < 0 or y < 0 or z < 0 or x >= sx or y >= sy or z >= sz then return end
		data[1 + x + y * sx + z * sx * sy] = {name = name}
	end
	-- Trunk: 7 tall (top node becomes the trunk's cap).
	for y = 0, 6 do
		set(cx, y, cz, "craftler_core:pine_tree")
	end
	-- Tapering tiers of needles: widest at the base, spire at the top.
	local tiers = {
		{y = 3, r = 2},
		{y = 5, r = 2},
		{y = 7, r = 1},
		{y = 9, r = 1},
	}
	for _, tier in ipairs(tiers) do
		for dx = -tier.r, tier.r do
			for dz = -tier.r, tier.r do
				local dist = math.abs(dx) + math.abs(dz)
				if dist <= tier.r and not (dx == 0 and dz == 0) then
					set(cx + dx, tier.y, cz + dz, "craftler_core:pine_needles")
				end
			end
		end
		-- Needle fringe one level below each tier for a shaggy silhouette.
		for dx = -tier.r + 1, tier.r - 1 do
			for dz = -tier.r + 1, tier.r - 1 do
				if math.abs(dx) + math.abs(dz) == tier.r then
					set(cx + dx, tier.y - 1, cz + dz, "craftler_core:pine_needles")
				end
			end
		end
	end
	-- Spire.
	for y = 10, 11 do
		set(cx, y, cz, "craftler_core:pine_tree")
		if y == 10 then
			set(cx + 1, y, cz, "craftler_core:pine_needles")
			set(cx - 1, y, cz, "craftler_core:pine_needles")
			set(cx, y, cz + 1, "craftler_core:pine_needles")
			set(cx, y, cz - 1, "craftler_core:pine_needles")
		end
	end
	return {size = {x = sx, y = sy, z = sz}, data = data}
end

-- Gnarled charred deadwood: 4-5 tall crooked trunk with twisted side branches.
local function dead_tree_schematic()
	local sx, sy, sz = 5, 6, 5
	local cx, cz = 2, 2
	local data = schematic_data(sx, sy, sz)
	local function set(x, y, z, name)
		if x < 0 or y < 0 or z < 0 or x >= sx or y >= sy or z >= sz then return end
		data[1 + x + y * sx + z * sx * sy] = {name = name}
	end
	-- Crooked 5-tall trunk (leans one node over at the top).
	for y = 0, 3 do
		set(cx, y, cz, "craftler_core:dead_tree")
	end
	set(cx, 4, cz, "craftler_core:dead_tree")
	-- Twisted side branches.
	set(cx + 1, 2, cz, "craftler_core:dead_tree")
	set(cx + 1, 3, cz, "craftler_core:dead_tree")
	if cx - 1 >= 0 then
		set(cx - 1, 1, cz, "craftler_core:dead_tree")
	end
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
	fill_ratio = 0.008,
})

core.register_decoration({
	name = "craftler_core:pine_tree",
	deco_type = "schematic",
	schematic = pine_tree_schematic(),
	flags = "place_center_x, place_center_z",
	place_on = {"craftler_core:grass"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_pine_forest", "craftler_highlands"},
	fill_ratio = 0.012,
})

core.register_decoration({
	name = "craftler_core:deadwood",
	deco_type = "schematic",
	schematic = dead_tree_schematic(),
	flags = "place_center_x, place_center_z",
	place_on = {"craftler_core:dirt", "craftler_core:grass"},
	y_min = 1,
	y_max = 31000,
	biomes = {"craftler_glow_mire"},
	fill_ratio = 0.01,
})

core.log("action", "registered starter nodes, biomes, and tree decoration")

-- Minecraft-style Night Vision ---------------------------------------------------

-- Invisible light node that keeps the area around a night-vision player lit.
core.register_node("craftler_core:nv_light", {
	description = "Night Vision Light",
	drawtype = "airlike",
	paramtype = "light",
	sunlight_propagates = true,
	light_source = 14,
	walkable = false,
	pointable = false,
	diggable = false,
	buildable_to = true,
	floodable = true,
	drop = "",
	groups = {not_in_creative_inventory = 1},
})

-- Per-player night vision state: {enabled = bool, last_light_pos = pos}.
local nv_state = {}

-- Remove a tracked nv_light node if it is still ours.
local function nv_remove_light(player)
	local st = nv_state[player:get_player_name()]
	if not st or not st.last_light_pos then return end
	local p = st.last_light_pos
	if core.get_node(p).name == "craftler_core:nv_light" then
		core.set_node(p, {name = "air"})
	end
	st.last_light_pos = nil
end

-- Place an nv_light at the player's rounded head position if that spot is air.
local function nv_place_light(player)
	if not player:is_player() then return end
	local p = player:get_pos()
	if not p then return end
	local pos = vector.round(p)
	pos.y = pos.y + 1
	if core.get_node(pos).name == "air" then
		core.set_node(pos, {name = "craftler_core:nv_light"})
		local pname = player:get_player_name()
		nv_state[pname] = nv_state[pname] or {}
		nv_state[pname].last_light_pos = pos
	end
end

-- Minecraft/Optifine-style holdable light: any wielded item whose definition
-- has a positive light_source (e.g. craftler_structures:lantern, glow_core,
-- rad_crystal, neon_sign) counts as a light source.
local function is_holding_light(player)
	local stack = player:get_wielded_item()
	if not stack or stack:is_empty() then return false end
	local name = stack:get_name()
	local def = core.registered_items[name]
		or (core.registered_nodes and core.registered_nodes[name])
	return def ~= nil and (def.light_source or 0) > 0
end

-- Throttled globalstep: follow players who move while night vision is on or
-- they are holding a light-emitting item.
local nv_timer = 0.0

core.register_globalstep(function(dtime)
	nv_timer = nv_timer + dtime
	if nv_timer < 0.25 then return end
	nv_timer = 0
	for _, player in ipairs(core.get_connected_players()) do
		local st = nv_state[player:get_player_name()]
		if (st and st.enabled) or is_holding_light(player) then
			nv_remove_light(player)
			nv_place_light(player)
		else
			nv_remove_light(player)
		end
	end
end)

local function toggle_night_vision(name)
	local player = core.get_player_by_name(name)
	if not player then
		return false, "Player not found"
	end
	local st = nv_state[name] or {}
	st.enabled = not st.enabled
	nv_state[name] = st
	if st.enabled then
		player:override_day_night_ratio(1)
		nv_place_light(player)
		return true, "Night vision enabled"
	else
		player:override_day_night_ratio(nil)
		nv_remove_light(player)
		nv_state[name] = nil
		return true, "Night vision disabled"
	end
end

core.register_chatcommand("nightvision", {
	description = "Toggle Minecraft-style night vision",
	params = "",
	func = toggle_night_vision,
})

core.register_chatcommand("nv", {
	description = "Alias for /nightvision",
	params = "",
	func = toggle_night_vision,
})

-- Minecraft-style Sprinting ------------------------------------------------------------

-- Per-player sprint state: sprinting[name] = true while a player is sprinting.
local sprinting = {}

-- Throttled globalstep: aux1 + a movement key starts a 1.6x speed sprint.
local sprint_timer = 0.0

core.register_globalstep(function(dtime)
	sprint_timer = sprint_timer + dtime
	if sprint_timer < 0.1 then return end
	sprint_timer = 0
	for _, player in ipairs(core.get_connected_players()) do
		local name = player:get_player_name()
		local ctrl = player:get_player_control()
		local wants_sprint = ctrl.aux1 and (ctrl.up or ctrl.down
			or ctrl.left or ctrl.right) or false
		if wants_sprint then
			if not sprinting[name] then
				-- Only boost players at normal speed; don't clobber obby ramp
				-- boosts (2.5) or jetpack overrides.
				local override = player:get_physics_override()
				if not override.speed or override.speed <= 1.65 then
					player:set_physics_override({speed = 1.6})
					sprinting[name] = true
				end
			end
		elseif sprinting[name] then
			player:set_physics_override({speed = 1.0})
			sprinting[name] = nil
		end
	end
end)

core.register_on_leaveplayer(function(player)
	sprinting[player:get_player_name()] = nil
end)

-- Adventurer Gravestone: wilderness deaths bury the player's gear in a
-- node-marked grave they can right-click to recover (logic in coop.lua).
core.register_node("craftler_core:gravestone", {
	description = "Adventurer Gravestone",
	tiles = {"craftler_gravestone.png"},
	drawtype = "nodebox",
	paramtype = "light",
	paramtype2 = "facedir",
	sunlight_propagates = true,
	light_source = 4,
	node_box = {
		type = "fixed",
		fixed = {
			{-0.4, -0.5, -0.2, 0.4, -0.35, 0.2},
			{-0.32, -0.35, -0.1, 0.32, 0.42, 0.1},
			{-0.22, 0.42, -0.1, 0.22, 0.5, 0.1},
		},
	},
	selection_box = {
		type = "fixed",
		fixed = {-0.4, -0.5, -0.2, 0.4, 0.5, 0.2},
	},
	drop = "craftler_core:cobble",
	groups = {cracky = 2, stone = 1, dig_immediate = 3,
		not_in_creative_inventory = 1},
	on_rightclick = function(pos, _node, clicker)
		if craftler_core.gravestone_restore then
			local ok, msg = craftler_core.gravestone_restore(pos, clicker)
			if clicker and clicker.is_player and clicker:is_player() then
				core.chat_send_player(clicker:get_player_name(),
					msg or "Nothing to recover here.")
			end
			return ok and true
		end
	end,
})

-- Co-op friendly deaths: wilderness deaths raise a gravestone (coop.lua);
-- ghost/Sanctuary deaths keep the cozy scrap-drop flow. Default drops are
-- always cancelled so gear never litters the ground.
core.register_on_dieplayer(function(player)
	if craftler_core.on_dieplayer_gravestone
			and craftler_core.on_dieplayer_gravestone(player) then
		return true
	end
	local pos = player:get_pos()
	if not pos then return true end

	local inv = player:get_inventory()
	local scrap_count = 0
	if inv then
		-- Strip loose scrap from the inventory; everything else (tools and
		-- weapons) is kept by canceling the default item drop.
		for _, listname in ipairs({"main", "craft"}) do
			for i = 1, inv:get_size(listname) do
				local stack = inv:get_stack(listname, i)
				if stack:get_name() == "craftler_core:scrap" then
					scrap_count = scrap_count + stack:get_count()
					stack:take_item() -- empty the slot in place
					inv:set_stack(listname, i, stack)
				end
			end
		end
	end

	if scrap_count > 0 then
		core.add_item(pos, {name = "craftler_core:scrap", count = scrap_count})
	end

	-- Cancel default drops so tools/weapons are not thrown on the ground.
	return true
end)

-- Clean up on leave.
core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	nv_remove_light(player)
	nv_state[name] = nil
end)

-- Starter Explorer Kit: new players jump straight into exploration with
-- tools, scrap, medicine, a wayfinder, and lanterns — no tree-punching first.
core.register_on_newplayer(function(player)
	local inv = player:get_inventory()
	if not inv then return end

	inv:add_item("main", {name = "craftler_core:pick_scrap", count = 1})
	inv:add_item("main", {name = "craftler_core:axe_scrap", count = 1})
	inv:add_item("main", {name = "craftler_core:sword_scrap", count = 1})
	inv:add_item("main", {name = "craftler_core:scrap", count = 6})

	-- Cross-mod kit items: only give what those mods actually registered.
	local function give_if_registered(name, count)
		if core.registered_items[name] then
			inv:add_item("main", {name = name, count = count})
		end
	end
	give_if_registered("craftler_rpg:stimpak", 2)
	give_if_registered("craftler_structures:wayfinder", 1)
	give_if_registered("craftler_structures:lantern", 8)
end)

-- Compatibility aliases: let mobs_animal and other Minetest-Game-compatible
-- mods work on Relicbound terrain by mapping default:* nodes onto ours.
core.register_alias("default:stone", "craftler_core:stone")
core.register_alias("default:dirt", "craftler_core:dirt")
core.register_alias("default:dirt_with_grass", "craftler_core:grass")
core.register_alias("default:sand", "craftler_core:sand")
core.register_alias("default:water_source", "craftler_core:water_source")
core.register_alias("default:tree", "craftler_core:tree")
core.register_alias("default:leaves", "craftler_core:leaves")
core.register_alias("default:wood", "craftler_core:wood")

-- In-Game Design Scribe & idea logger ---------------------------------------

-- Append a timestamped design note to the worldpath (and best-effort mirror it
-- to the project dir so the orchestrator can inspect it directly).
local function log_design_note(player_name, pos, note)
	if not note or note == "" then return end
	local stamp = os.date("%Y-%m-%d %H:%M:%S")
	local coords
	if pos and pos.x then
		coords = ("(%d, %d, %d)"):format(
			math.floor(pos.x + 0.5), math.floor(pos.y + 0.5),
			math.floor(pos.z + 0.5))
	else
		coords = "(?, ?, ?)"
	end
	local line = ("[%s] %s @ %s: %s\n"):format(stamp, player_name or "?",
		coords, note)

	-- Primary log: inside the world. Best-effort; never break gameplay.
	pcall(function()
		local f = assert(io.open(core.get_worldpath() .. "/design_notes.txt", "a"))
		f:write(line)
		f:close()
	end)

	-- Mirror: project checkout, for orchestrator inspection.
	pcall(function()
		local f = assert(io.open("/home/josh/projects/craftler/design_notes.txt", "a"))
		f:write(line)
		f:close()
	end)
end

core.register_chatcommand("idea", {
	description = "Log a design idea/note for the Relicbound project.",
	params = "<note>",
	func = function(name, param)
		if not param or param == "" then
			return false, "Usage: /idea <note>"
		end
		local player = core.get_player_by_name(name)
		log_design_note(name, player and player:get_pos(), param)
		return true, "Idea logged. Thank you, scribe."
	end,
})

-- Design Scribe NPC: right-click opens an idea form; submits go to the same
-- logger as /idea.
core.register_entity("craftler_core:scribe", {
	initial_properties = {
		visual = "mesh",
		mesh = "character.b3d",
		textures = {"npc_skin_acolyte.png"},
		nametag = "Design Scribe (Ideas & Notes)",
		visual_size = {x = 1, y = 1, z = 1},
		hp_max = 20,
		physical = true,
		stepheight = 1.1,
		collisionbox = {-0.3, 0.0, -0.3, 0.3, 1.7, 0.3},
		pointable = true,
	},
	on_activate = function(self)
		self.object:set_acceleration({x = 0, y = -9.81, z = 0})
	end,
	on_rightclick = function(_self, clicker)
		if not clicker or not clicker:is_player() then return end
		local name = clicker:get_player_name()
		core.show_formspec(name, "craftler_core:scribe_idea",
			"formspec_version[3]size[6.4,5.0]"
			.. "label[0.3,0.35;Design Scribe — log a Relicbound design idea:]"
			.. "textarea[0.3,0.7;5.8,3.1;note;;]"
			.. "button_exit[2.0,4.0;2.4,0.8;submit_idea;Submit Idea]")
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_core:scribe_idea" then return end
	local note = fields.submit_idea and fields.note or nil
	-- (textarea value arrives under the field's own key; handle both.)
	if not note or note == "" then note = fields.note end
	if not note or note == "" then return true end
	log_design_note(player:get_player_name(), player:get_pos(), note)
	core.chat_send_player(player:get_player_name(),
		"The scribe records your idea in the ledger.")
	return true
end)

core.register_chatcommand("spawn_scribe", {
	description = "Spawn the Design Scribe NPC in front of you.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local pos = player:get_pos()
		if not pos then return false, "Could not find your position." end
		local yaw = player:get_look_horizontal() or 0
		local fpos = {
			x = pos.x - math.sin(yaw) * 2,
			y = pos.y,
			z = pos.z + math.cos(yaw) * 2,
		}
		if not core.add_entity then return false, "add_entity unavailable." end
		local obj = core.add_entity(fpos, "craftler_core:scribe")
		if not obj then return false, "Could not spawn a scribe here." end
		obj:set_yaw(yaw + math.pi)
		return true, "The Design Scribe appears and opens the ledger."
	end,
})

-- Books (Explorer's Field Guide / World Chronicle Tome) ----------------------
dofile(modpath .. "/books.lua")

-- Sanctuary Auto-Stash Vault (per-player detached storage) -------------------
dofile(modpath .. "/stash.lua")

-- Co-op, Ghost Mode (/ghost), & Adventurer Gravestones ----------------------
dofile(modpath .. "/coop.lua")

-- Recall Stone & Town Portal Scrolls (M36) -----------------------------------
dofile(modpath .. "/recall.lua")

-- Z Quick-Action Menu: one-key access to combat, gear & sanctuary actions ---
dofile(modpath .. "/quickmenu.lua")

-- M43: Wilderness Campfires & Well-Rested Buff ------------------------------
dofile(modpath .. "/campfire.lua")

-- M44: Field Radio (Fallout) — craftable broadcast item + /radio shortcut ---
dofile(modpath .. "/radio.lua")

-- M45: Radiation & Chems (Fallout) — rad meter, Rad-Away & Rad-X chems -----
dofile(modpath .. "/radiation.lua")