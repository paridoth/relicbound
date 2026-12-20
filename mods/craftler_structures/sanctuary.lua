-- sanctuary.lua — the grand 27x27 Safe-Zone Sanctuary Mansion.
-- Built once per world near spawn (0, sy, 0) on first player join; the new
-- player is teleported safely into its courtyard. Also available via
-- /spawn_sanctuary.

local storage = core.get_mod_storage()

-- Content ids (air must be 0). ----------------------------------------------------

local content_ids = {air = 0}
local next_cid = 1
local function cid(name)
	if name == "air" then return 0 end
	local id = content_ids[name]
	if not id then
		id = next_cid
		next_cid = next_cid + 1
		content_ids[name] = id
	end
	return id
end

-- Voxel helpers ---------------------------------------------------------------------

local function read_area(p1, p2)
	local vm = VoxelManip()
	local vminp, vmaxp = vm:read_from_map(p1, p2)
	if not vminp then return nil end
	return {
		vm = vm,
		area = VoxelArea:new({MinEdge = vminp, MaxEdge = vmaxp}),
		minp = vminp, maxp = vmaxp,
		data = vm:get_data(),
	}
end

local function set(ctx, x, y, z, name)
	if x >= ctx.minp.x and x <= ctx.maxp.x
			and y >= ctx.minp.y and y <= ctx.maxp.y
			and z >= ctx.minp.z and z <= ctx.maxp.z then
		ctx.data[ctx.area:index(x, y, z)] = cid(name)
	end
end

local function fill(ctx, x0, y0, z0, x1, y1, z1, name)
	for x = x0, x1 do
		for y = y0, y1 do
			for z = z0, z1 do
				set(ctx, x, y, z, name)
			end
		end
	end
end

-- Return the ground surface y under (x, z), or nil.
local function surface_y(ctx, x, z)
	local c_air = cid("air")
	for y = ctx.maxp.y, ctx.minp.y, -1 do
		if ctx.data[ctx.area:index(x, y, z)] ~= c_air then
			local above = (y + 1 <= ctx.maxp.y)
				and ctx.data[ctx.area:index(x, y + 1, z)] or c_air
			if above == c_air then return y end
		end
	end
	return nil
end

-- The mansion itself ---------------------------------------------------------------

-- Build the Sanctuary Mansion around (0, sy, 0). Returns ok, ground_y.
local function build_mansion()
	local ctx = read_area({x = -20, y = -80, z = -20}, {x = 20, y = 100, z = 20})
	if not ctx then return false end

	-- Find terrain height at the center and flatten a 34x34 courtyard plot.
	local sy = surface_y(ctx, 0, 0) or 1
	fill(ctx, -17, sy - 3, -20, 17, sy - 1, 17, "craftler_core:dirt")
	fill(ctx, -17, sy, -20, 17, sy, 17, "craftler_core:grass")
	fill(ctx, -16, sy + 1, -19, 16, sy + 24, 16, "air")

	-- Foundation & ground floor (wood boards + carpet runner).
	fill(ctx, -13, sy, -13, 13, sy, 13, "craftler_core:wood")
	fill(ctx, -1, sy, -13, 1, sy, 13, "craftler_structures:carpet")

	-- Perimeter walls, two storeys tall (sy .. sy+7).
	for x = -13, 13 do
		for z = -13, 13 do
			if x == -13 or x == 13 or z == -13 or z == 13 then
				fill(ctx, x, sy, z, x, sy + 7, z, "craftler_structures:stone_brick")
			end
		end
	end
	-- Windows on both storeys (alternating bays).
	for i = -12, 12, 3 do
		set(ctx, i, sy + 2, -13, "craftler_structures:vault_glass")
		set(ctx, i, sy + 5, -13, "craftler_structures:vault_glass")
		set(ctx, i, sy + 2, 13, "craftler_structures:vault_glass")
		set(ctx, i, sy + 5, 13, "craftler_structures:vault_glass")
		set(ctx, -13, sy + 2, i, "craftler_structures:vault_glass")
		set(ctx, 13, sy + 5, i, "craftler_structures:vault_glass")
	end

	-- Grand entrance: 3-wide doorway on the south face (z = -13).
	fill(ctx, -1, sy + 1, -13, 1, sy + 3, -13, "air")

	-- Second-floor balcony along the north wall, with metal railing.
	fill(ctx, -12, sy + 4, 9, 12, sy + 4, 12, "craftler_core:wood")
	fill(ctx, -12, sy + 5, 9, 12, sy + 5, 9, "craftler_structures:metal_trim")
	-- Stairs up to the balcony (stepped wood blocks along the west wall).
	for i = 0, 3 do
		fill(ctx, -12, sy + 1, 8 - i, -10, sy + i, 8 - i, "craftler_core:wood")
	end

	-- Roof slab.
	fill(ctx, -14, sy + 8, -14, 14, sy + 8, 14, "craftler_core:wood")
	fill(ctx, -13, sy + 9, -13, 13, sy + 9, 13, "craftler_structures:carpet")

	-- Interior furnishing -----------------------------------------------------------
	-- Library wall (bookshelves ground and balcony floor).
	for i = -8, 8, 2 do
		set(ctx, i, sy + 1, 12, "craftler_structures:bookshelf")
		if math.abs(i) <= 6 then
			set(ctx, i, sy + 5, 12, "craftler_structures:bookshelf")
		end
	end
	-- Clothing Design Wall in the west hall (if craftler_fashion is loaded).
	local wardrobe = "craftler_structures:bookshelf"
	if core.registered_nodes["craftler_fashion:wardrobe_wall"] then
		wardrobe = "craftler_fashion:wardrobe_wall"
	end
	set(ctx, -6, sy + 1, 12, wardrobe)
	-- Forge and Tech Bench in the east wing.
	set(ctx, 9, sy + 1, -8, "craftler_structures:forge")
	set(ctx, 7, sy + 1, -8, "craftler_rpg:tech_bench")
	if not core.registered_items["craftler_rpg:tech_bench"] then
		set(ctx, 7, sy + 1, -8, "craftler_structures:forge")
	end
	set(ctx, 9, sy + 1, -5, "craftler_structures:forge")
	-- Lanterns along the walls and courtyard path.
	for i = -10, 10, 5 do
		set(ctx, i, sy + 6, -12, "craftler_structures:lantern")
		set(ctx, i, sy + 6, 11, "craftler_structures:lantern")
	end
	set(ctx, -3, sy + 1, -15, "craftler_structures:lantern")
	set(ctx, 3, sy + 1, -15, "craftler_structures:lantern")

	local vm = ctx.vm
	pcall(function()
		vm:write_to_map(ctx.data)
		if vm.update_map then vm:update_map() end
	end)
	return true, sy
end

-- Public build entry -----------------------------------------------------------------

local function build_and_record()
	if craftler_core.get_sanctuary_pos and craftler_core.get_sanctuary_pos() then
		return true -- already standing
	end
	local ok, sy = build_mansion()
	if not ok then return false end
	if craftler_core.set_sanctuary_pos then
		craftler_core.set_sanctuary_pos({x = 0, y = sy + 1, z = 0})
	end

	-- Friendly residents: a Design Scribe and two villagers inside.
	core.after(1.0, function()
		local spots = {
			{name = "craftler_core:scribe", pos = {x = 2, y = sy + 1, z = -4}},
			{name = "craftler_npc:villager", pos = {x = -3, y = sy + 1, z = -3}},
			{name = "craftler_npc:villager", pos = {x = 4, y = sy + 1, z = -2}},
		}
		for _, s in ipairs(spots) do
			if core.registered_entities[s.name] and core.add_entity then
				pcall(function() core.add_entity(s.pos, s.name) end)
			end
		end
	end)
	return true
end

-- First joiner on a new world gets the mansion (and a safe welcome home). ------

core.register_on_joinplayer(function(player)
	if storage:get_string("sanctuary_built") ~= "" then return end
	core.after(1.5, function()
		local ok = build_and_record()
		if not ok then return end
		storage:set_string("sanctuary_built", "1")
		-- Don't yank players around in showcase worlds that already have a
		-- campus built.
		if core.settings:get_bool("craftler.showcase_mode", false) then return end
		local spos = craftler_core.get_sanctuary_pos and craftler_core.get_sanctuary_pos()
		if spos and player and player:is_player() then
			player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 16})
			core.chat_send_player(player:get_player_name(),
				"Welcome home — the Sanctuary Mansion is yours.")
		end
	end)
end)

core.register_chatcommand("spawn_sanctuary", {
	description = "Build (if needed) and travel to the Sanctuary Mansion.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		if not build_and_record() then
			return false, "The mansion could not be raised here."
		end
		storage:set_string("sanctuary_built", "1")
		local spos = craftler_core.get_sanctuary_pos and craftler_core.get_sanctuary_pos()
		if spos then
			player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 16})
			return true, "Welcome to the Sanctuary Mansion."
		end
		return false, "Sanctuary position unknown."
	end,
})