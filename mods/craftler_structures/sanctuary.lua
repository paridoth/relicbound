-- sanctuary.lua — the grand 43x43 walled Sanctuary Estate for Relicbound.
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

-- The estate itself -------------------------------------------------------------------

local function build_estate()
	local ctx = read_area({x = -32, y = -80, z = -32}, {x = 32, y = 100, z = 32})
	if not ctx then return false end

	-- Find terrain height at the center and flatten a 45x45 plot (43x43
	-- estate + shoulder).
	local sy = surface_y(ctx, 0, 0) or 1
	fill(ctx, -23, sy - 3, -23, 23, sy - 1, 23, "craftler_core:dirt")
	fill(ctx, -23, sy, -23, 23, sy, 23, "craftler_core:grass")
	fill(ctx, -22, sy + 1, -22, 22, sy + 30, 22, "air")

	-- Perimeter stone_brick wall (the 43x43 estate line, +/-21) -------------
	for t = -21, 21 do
		fill(ctx, t, sy, -21, t, sy + 2, -21, "craftler_structures:stone_brick")
		fill(ctx, t, sy, 21, t, sy + 2, 21, "craftler_structures:stone_brick")
		fill(ctx, -21, sy, t, -21, sy + 2, t, "craftler_structures:stone_brick")
		fill(ctx, 21, sy, t, 21, sy + 2, t, "craftler_structures:stone_brick")
	end
	-- Gate opening on the south wall (center path stays open).
	fill(ctx, -2, sy, -21, 2, sy + 2, -21, "air")
	-- Lanterns crowning the wall.
	for t = -18, 18, 6 do
		set(ctx, t, sy + 3, -21, "craftler_structures:lantern")
		set(ctx, t, sy + 3, 21, "craftler_structures:lantern")
		set(ctx, -21, sy + 3, t, "craftler_structures:lantern")
		set(ctx, 21, sy + 3, t, "craftler_structures:lantern")
	end

	-- Central courtyard path (carpet from the gate to the manor door).
	fill(ctx, -1, sy, -20, 1, sy, -2, "craftler_structures:carpet")

	-- Grand 2-story Manor (west/center) -------------------------------------
	-- Manor footprint: x -19..-5, z -14..10. Wood floor + carpet runner.
	fill(ctx, -19, sy, -14, -5, sy, 10, "craftler_core:wood")
	fill(ctx, -13, sy, -14, -11, sy, 10, "craftler_structures:carpet")
	-- Perimeter stone walls, two storeys (sy .. sy+7).
	for x = -19, -5 do
		for z = -14, 10 do
			if x == -19 or x == -5 or z == -14 or z == 10 then
				fill(ctx, x, sy, z, x, sy + 7, z, "craftler_structures:stone_brick")
			end
		end
	end
	-- Windows on both storeys.
	for i = -13, 9, 3 do
		set(ctx, -19, sy + 2, i, "craftler_structures:vault_glass")
		set(ctx, -5, sy + 2, i, "craftler_structures:vault_glass")
	end
	for i = -18, -6, 3 do
		set(ctx, i, sy + 5, 10, "craftler_structures:vault_glass")
		set(ctx, i, sy + 2, 10, "craftler_structures:vault_glass")
	end
	-- Grand entrance: 3-wide doorway on the south face (z = -14).
	fill(ctx, -13, sy + 1, -14, -11, sy + 3, -14, "air")
	-- Stone colonnade porch along the south facade.
	for i = -18, -6, 3 do
		fill(ctx, i, sy, -16, i, sy + 5, -16, "craftler_structures:stone_brick")
		set(ctx, i, sy + 6, -16, "craftler_structures:lantern")
	end
	-- Colonnade roof walk.
	fill(ctx, -19, sy + 6, -17, -5, sy + 6, -15, "craftler_core:wood")
	-- Second-floor balcony along the north wall, with metal railing.
	fill(ctx, -18, sy + 4, 7, -6, sy + 4, 9, "craftler_core:wood")
	fill(ctx, -18, sy + 5, 7, -6, sy + 5, 7, "craftler_structures:metal_trim")
	-- Stairs up to the balcony (stepped wood blocks along the west wall).
	for i = 0, 3 do
		fill(ctx, -18, sy + 1, 4 + i, -16, sy + i + 1, 6, "craftler_core:wood")
	end
	-- Roof slab.
	fill(ctx, -20, sy + 8, -15, -4, sy + 8, 11, "craftler_core:wood")
	fill(ctx, -19, sy + 9, -14, -5, sy + 9, 10, "craftler_structures:carpet")

	-- Grand Library with bookshelf gallery (manor's east hall) ---------------
	for i = -4, 8, 2 do
		fill(ctx, -4, sy + 1, i, -4, sy + 3, i, "craftler_structures:bookshelf")
	end
	-- Reading nook benches.
	set(ctx, -6, sy + 1, 0, "craftler_core:wood")
	set(ctx, -6, sy + 1, 2, "craftler_core:wood")

	-- Crafting Hall (north wing): tech bench, arcane altar, forges, wardrobe.
	local bench = core.registered_items["craftler_rpg:tech_bench"]
		and "craftler_rpg:tech_bench" or "craftler_structures:forge"
	set(ctx, -8, sy + 1, 6, bench)
	if core.registered_items["craftler_rpg:arcane_altar"] then
		set(ctx, -7, sy + 1, 4, "craftler_rpg:arcane_altar")
	end
	fill(ctx, -9, sy + 1, 2, -9, sy + 2, 3, "craftler_structures:forge")
	local wardrobe = core.registered_items["craftler_fashion:wardrobe_wall"]
		and "craftler_fashion:wardrobe_wall" or "craftler_structures:bookshelf"
	set(ctx, -6, sy + 1, -6, wardrobe)
	set(ctx, -6, sy + 1, -7, wardrobe)

	-- Vault-glass conservatory sunroom (east of the manor) -------------------
	fill(ctx, -3, sy, -8, 4, sy, 4, "craftler_core:wood")
	for x = -3, 4 do
		for z = -8, 4 do
			if x == -3 or x == 4 or z == -8 or z == 4 then
				fill(ctx, x, sy + 1, z, x, sy + 4, z, "craftler_structures:vault_glass")
			end
		end
	end
	-- Conservatory roof.
	fill(ctx, -3, sy + 5, -8, 4, sy + 5, 4, "craftler_structures:vault_glass")
	-- Sunroom planters (herbs if craftler_homestead is loaded).
	local planter = core.registered_nodes["craftler_homestead:garden_soil"]
		and "craftler_homestead:garden_soil" or "craftler_core:dirt"
	set(ctx, -1, sy + 1, -6, planter)
	set(ctx, 2, sy + 1, -6, planter)

	-- Monster Rancher Shrine in the conservatory center (if craftler_ranch).
	if core.registered_nodes["craftler_ranch:shrine"] then
		set(ctx, 0, sy + 1, 0, "craftler_ranch:shrine")
	end

	-- Garden Courtyard (north-east): irrigated planter beds -------------------
	local has_soil = core.registered_nodes["craftler_homestead:garden_soil"] ~= nil
	if has_soil then
		-- Three long raised beds with wooden edging.
		for _, z in ipairs({8, 12, 16}) do
			fill(ctx, 7, sy, z, 19, sy, z, "craftler_core:wood")
			fill(ctx, 7, sy, z + 1, 19, sy, z + 1, planter)
		end
		-- Pre-planted herb rows (stage 1 / 2 / 3 across the three beds).
		local herbs = {
			["craftler_homestead:herb_1"] = 9,
			["craftler_homestead:herb_2"] = 13,
			["craftler_homestead:herb_3"] = 17,
		}
		for i = 0, 5 do
			set(ctx, 8 + i * 2, sy + 1, herbs["craftler_homestead:herb_1"],
				"craftler_homestead:herb_1")
			set(ctx, 8 + i * 2, sy + 1, herbs["craftler_homestead:herb_2"],
				"craftler_homestead:herb_2")
			set(ctx, 8 + i * 2, sy + 1, herbs["craftler_homestead:herb_3"],
				"craftler_homestead:herb_3")
		end
		-- Courtyard lanterns.
		set(ctx, 6, sy + 2, 10, "craftler_structures:lantern")
		set(ctx, 20, sy + 2, 14, "craftler_structures:lantern")
	end

	-- Fenced Animal Paddock (south-east): wooden fence + barn shelter --------
	local fence = core.registered_nodes["mobs:fence_wood"]
		and "mobs:fence_wood" or "craftler_core:wood"
	for t = 8, 20 do
		set(ctx, t, sy + 1, -6, fence)   -- north fence line
	end
	for t = -6, -19 do
		set(ctx, 8, sy + 1, t, fence)    -- west fence line
	end
	fill(ctx, 8, sy + 1, -20, 20, sy + 1, -19, fence)  -- south fence
	fill(ctx, 20, sy + 1, -19, 20, sy + 1, -6, fence)  -- east fence
	-- Gate gap in the north fence so the paddock reads as an enclosure.
	set(ctx, 12, sy + 1, -6, "air")
	-- Barn shelter (wood shell + carpet roof) in the paddock corner.
	fill(ctx, 10, sy, -18, 16, sy, -12, "craftler_core:wood")
	for x = 10, 16 do
		for z = -18, -12 do
			if x == 10 or x == 16 or z == -18 or z == -12 then
				fill(ctx, x, sy + 1, z, x, sy + 3, z, "craftler_core:wood")
			end
		end
	end
	fill(ctx, 12, sy + 1, -12, 14, sy + 2, -12, "air") -- barn doorway
	fill(ctx, 9, sy + 4, -19, 17, sy + 4, -11, "craftler_structures:carpet")
	set(ctx, 13, sy + 2, -15, "craftler_structures:lantern")

	-- Aether berry canes trellised along the manor's south wall.
	if core.registered_nodes["craftler_homestead:garden_soil"] then
		fill(ctx, -10, sy, -12, -8, sy, -11, planter)
	end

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
	local ok, sy = build_estate()
	if not ok then return false end
	if craftler_core.set_sanctuary_pos then
		craftler_core.set_sanctuary_pos({x = 0, y = sy + 1, z = 0})
	end

	-- Friendly residents: a Design Scribe in the Crafting Hall, villagers at
	-- the gate, and livestock for the south-east paddock.
	core.after(1.0, function()
		local spots = {
			{name = "craftler_core:scribe", pos = {x = -8, y = sy + 1, z = 5}},
			{name = "craftler_npc:villager", pos = {x = -2, y = sy + 1, z = -16}},
			{name = "craftler_npc:villager", pos = {x = 3, y = sy + 1, z = -13}},
		}
		for _, s in ipairs(spots) do
			if core.registered_entities[s.name] and core.add_entity then
				pcall(function() core.add_entity(s.pos, s.name) end)
			end
		end
		local animals = {"mobs_animal:cow", "mobs_animal:sheep",
			"mobs_animal:chicken", "mobs_animal:bunny"}
		local pens = {{x = 12, z = -9}, {x = 15, z = -10}, {x = 11, z = -13},
			{x = 14, z = -16}}
		if core.registered_entities["mobs_animal:cow"] and core.add_entity then
			for i, mob in ipairs(animals) do
				if core.registered_entities[mob] then
					local pen = pens[i] or pens[1]
					pcall(function()
						core.add_entity({x = pen.x, y = sy + 1, z = pen.z}, mob)
					end)
				end
			end
		end
	end)
	return true
end

-- First joiner on a new world gets the estate (and a safe welcome home). ------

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
			player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 24})
			core.chat_send_player(player:get_player_name(),
				"Welcome home — the Sanctuary Estate is yours.")
		end
	end)
end)

core.register_chatcommand("spawn_sanctuary", {
	description = "Build (if needed) and travel to the Sanctuary Estate.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		if not build_and_record() then
			return false, "The estate could not be raised here."
		end
		storage:set_string("sanctuary_built", "1")
		local spos = craftler_core.get_sanctuary_pos and craftler_core.get_sanctuary_pos()
		if spos then
			player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 24})
			return true, "Welcome to the Sanctuary Estate."
		end
		return false, "Sanctuary position unknown."
	end,
})