-- sanctuary.lua — the grand 43x43 walled Sanctuary Estate for Relicbound.
-- Built once per world near spawn (0, sy, 0) on first player join; the new
-- player is teleported safely into its courtyard. Also available via
-- /spawn_sanctuary.

local storage = core.get_mod_storage()

-- NPC persona generator (optional; only when craftler_npc is present).
local NPCGen = nil
do
	local npc_path = core.get_modpath("craftler_npc")
	if npc_path then
		local ok, gen = pcall(dofile, npc_path .. "/generator.lua")
		if ok and type(gen) == "table" then NPCGen = gen end
	end
end

-- Content id cache (queries real Luanti content IDs via core.get_content_id). ----

local content_ids = {}
local function cid(name)
	local id = content_ids[name]
	if not id then
		id = core.get_content_id(name)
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
	local c_ign = cid("ignore")
	for y = ctx.maxp.y, ctx.minp.y, -1 do
		local here = ctx.data[ctx.area:index(x, y, z)]
		if here and here ~= c_air and here ~= c_ign then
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
	-- estate + shoulder). The floor never sits below y = 4, and a solid dry
	-- island foundation fills sy-6..sy-1 underneath, so the Sanctuary Estate
	-- is NEVER underwater or at sea level — even if (0, 0) is ocean!
	local sy = math.max(surface_y(ctx, 0, 0) or 4, 4)
	fill(ctx, -23, sy - 6, -23, 23, sy - 1, 23, "craftler_core:dirt")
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
	for t = -19, -6 do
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

	-- Milestone 31 furniture: the Architect Table by the courtyard and the
	-- Frontier Barrier Gate standing at the south archway.
	set(ctx, -3, sy + 1, -17, "craftler_structures:architect_table")
	set(ctx, 4, sy + 1, -20, "craftler_structures:frontier_gate")

	-- Milestone 32: the Sanctuary Auto-Stash Vault beside the wardrobe in the
	-- manor's crafting hall, plus a Workshop Tycoon Extractor.
	if core.registered_nodes["craftler_core:stash_vault"] then
		set(ctx, -8, sy + 1, -6, "craftler_core:stash_vault")
	end
	if core.registered_nodes["craftler_tycoon:extractor"] then
		set(ctx, -9, sy + 1, 5, "craftler_tycoon:extractor")
	end

	local vm = ctx.vm
	vm:set_data(ctx.data)
	if vm.calc_lighting then vm:calc_lighting() end
	vm:write_to_map(true)
	if vm.update_map then vm:update_map() end
	return true, sy
end

-- Named LLM Mansion NPCs ------------------------------------------------------------

-- Spawn a craftler_npc:villager whose persona keeps the given name/role.
local function spawn_mansion_npc(pos, name, role)
	if not NPCGen then return end
	core.after(1.5, function()
		if not core.registered_entities["craftler_npc:villager"] then return end
		local persona = NPCGen.generate_persona(math.random(1, 2147483646))
		persona.name = name
		persona.role = role
		pcall(function()
			core.add_entity(pos, "craftler_npc:villager",
				core.serialize({persona = persona, history = {}}))
		end)
	end)
end

-- Mansion Wing Builder (Sims-style snap wings) ---------------------------------------

local WING_COST = 6 -- craftler_core:scrap (free in ghost mode)

--- Tech perk: Modular Architecture halves the wing scrap price to 3.
local function wing_cost()
	return craftler_tycoon and craftler_tycoon.has_tech
		and craftler_tycoon.has_tech("modular_wings") and 3 or WING_COST
end

local WINGS = {
	{key = "trophy", label = "Trophy & Relic Hall"},
	{key = "greenhouse", label = "Greenhouse Conservatory"},
	{key = "barn", label = "Monster Rancher Barn"},
	{key = "quarters", label = "Co-op Guest Quarters"},
	{key = "observatory", label = "Observatory Spire"},
}

local WING_BY_KEY = {}
for i, w in ipairs(WINGS) do
	WING_BY_KEY[w.key] = i
end
WING_BY_KEY["1"] = 1
WING_BY_KEY["2"] = 2
WING_BY_KEY["3"] = 3
WING_BY_KEY["4"] = 4
WING_BY_KEY["5"] = 5

-- Per-wing snap-build functions. Each takes the estate ground level `sy` and
-- builds a furnished 8x8 (or tower) wing at a fixed anchor adjacent to the
-- Sanctuary Estate, overwriting whatever stands there via VoxelManip.
local function wing_trophy_hall(ctx, sy)
	local LOOT = core.registered_nodes["craftler_rpg:loot_crate"]
		and "craftler_rpg:loot_crate" or "craftler_structures:crate"
	-- 8x8 hall footprint: x -19..-12, z 13..20 (north courtyard).
	fill(ctx, -19, sy, 13, -12, sy, 20, "craftler_structures:stone_brick")
	fill(ctx, -18, sy + 1, 14, -13, sy + 1, 19, "craftler_structures:carpet")
	for x = -19, -12 do
		for z = 13, 20 do
			if x == -19 or x == -12 or z == 13 or z == 20 then
				fill(ctx, x, sy + 1, z, x, sy + 4, z,
					"craftler_structures:stone_brick")
			end
		end
	end
	-- Grand doorway on the south face.
	fill(ctx, -16, sy + 1, 13, -15, sy + 2, 13, "air")
	-- Roof slab + lantern crown.
	fill(ctx, -19, sy + 5, 13, -12, sy + 5, 20, "craftler_structures:carpet")
	set(ctx, -18, sy + 6, 14, "craftler_structures:lantern")
	set(ctx, -13, sy + 6, 19, "craftler_structures:lantern")
	-- Display pedestals with relic lighting.
	for _, p in ipairs({{-17, 16}, {-17, 18}, {-14, 16}, {-14, 18}}) do
		set(ctx, p[1], sy + 2, p[2], "craftler_structures:rune_pillar")
	end
	-- Trophy loot cache on the far wall.
	set(ctx, -13, sy + 2, 14, LOOT)
	set(ctx, -18, sy + 6, 17, "craftler_structures:lantern")
end

local function wing_greenhouse(ctx, sy)
	local soil = core.registered_nodes["craftler_homestead:garden_soil"]
		and "craftler_homestead:garden_soil" or "craftler_core:dirt"
	-- 8x8 footprint: x 6..13, z 5..12 (garden courtyard).
	fill(ctx, 6, sy, 5, 13, sy, 12, "craftler_core:wood")
	for x = 6, 13 do
		for z = 5, 12 do
			if x == 6 or x == 13 or z == 5 or z == 12 then
				fill(ctx, x, sy + 1, z, x, sy + 4, z,
					"craftler_structures:vault_glass")
			end
		end
	end
	fill(ctx, 6, sy + 5, 5, 13, sy + 5, 12, "craftler_structures:vault_glass")
	-- Entrance gap in the west wall.
	fill(ctx, 6, sy + 1, 8, 6, sy + 2, 9, "air")
	-- Cultivated soil beds with glowing herb rows inside.
	fill(ctx, 8, sy + 1, 7, 10, sy + 1, 7, soil)
	fill(ctx, 11, sy + 1, 8, 12, sy + 1, 10, soil)
	if core.registered_nodes["craftler_homestead:herb_1"] then
		set(ctx, 8, sy + 2, 7, "craftler_homestead:herb_1")
		set(ctx, 9, sy + 2, 7, "craftler_homestead:herb_2")
		set(ctx, 10, sy + 2, 7, "craftler_homestead:herb_3")
		set(ctx, 11, sy + 2, 8, "craftler_homestead:herb_2")
		set(ctx, 12, sy + 2, 9, "craftler_homestead:herb_1")
	end
	-- Grow lanterns in the corners.
	set(ctx, 7, sy + 3, 6, "craftler_structures:lantern")
	set(ctx, 12, sy + 3, 11, "craftler_structures:lantern")
end

local function wing_barn(ctx, sy)
	-- 8x8 footprint: x 9..16, z -17..-10 (the paddock corner; replaces the
	-- old open shelter with a proper rancher barn).
	fill(ctx, 9, sy, -17, 16, sy, -10, "craftler_structures:stone_brick")
	for x = 9, 16 do
		for z = -17, -10 do
			if x == 9 or x == 16 or z == -17 or z == -10 then
				fill(ctx, x, sy + 1, z, x, sy + 3, z, "craftler_core:wood")
			end
		end
	end
	-- Wide ranch doorway on the north face.
	fill(ctx, 11, sy + 1, -10, 14, sy + 3, -10, "air")
	fill(ctx, 8, sy + 4, -18, 17, sy + 4, -9, "craftler_structures:carpet")
	-- Monster ranch shrine at the heart of the barn (falls back to a rune
	-- pillar when craftler_ranch is absent).
	local shrine = core.registered_nodes["craftler_ranch:shrine"]
		and "craftler_ranch:shrine" or "craftler_structures:rune_pillar"
	set(ctx, 12, sy + 1, -14, shrine)
	set(ctx, 13, sy + 1, -14, shrine)
	-- Feed crates along the walls.
	set(ctx, 10, sy + 1, -16, "craftler_structures:crate")
	set(ctx, 15, sy + 1, -16, "craftler_structures:crate")
	set(ctx, 15, sy + 2, -16, "craftler_structures:crate")
	set(ctx, 10, sy + 1, -11, "craftler_structures:crate")
	set(ctx, 12, sy + 4, -13, "craftler_structures:lantern")
end

local function wing_guest_quarters(ctx, sy)
	-- 8x8 footprint: x 12..19, z -4..3 (east courtyard strip).
	fill(ctx, 12, sy, -4, 19, sy, 3, "craftler_core:wood")
	for x = 12, 19 do
		for z = -4, 3 do
			if x == 12 or x == 19 or z == -4 or z == 3 then
				fill(ctx, x, sy + 1, z, x, sy + 3, z,
					"craftler_structures:stone_brick")
			end
		end
	end
	-- Front doorway on the west face.
	fill(ctx, 12, sy + 1, -1, 12, sy + 2, 0, "air")
	-- Interior partition making two cozy bedrooms.
	fill(ctx, 13, sy + 1, -1, 18, sy + 3, -1, "craftler_core:wood")
	fill(ctx, 15, sy + 1, -1, 16, sy + 2, -1, "air")
	-- Carpeted sleeping rooms.
	fill(ctx, 14, sy + 1, 0, 17, sy + 1, 2, "craftler_structures:carpet")
	fill(ctx, 14, sy + 1, -3, 16, sy + 1, -2, "craftler_structures:carpet")
	-- Bookshelves and lanterns.
	set(ctx, 18, sy + 1, 0, "craftler_structures:bookshelf")
	set(ctx, 18, sy + 1, 1, "craftler_structures:bookshelf")
	set(ctx, 13, sy + 1, -3, "craftler_structures:bookshelf")
	fill(ctx, 12, sy + 4, -4, 19, sy + 4, 3, "craftler_core:wood")
	set(ctx, 13, sy + 5, -3, "craftler_structures:lantern")
	set(ctx, 18, sy + 5, 2, "craftler_structures:lantern")
end

local function wing_observatory(ctx, sy)
	-- 7-wide, 12-tall spire just outside the east estate wall.
	-- Foundation pad so the tower sits level even on a slope.
	fill(ctx, 23, sy - 2, -4, 29, sy - 1, 4, "craftler_core:dirt")
	fill(ctx, 23, sy, -4, 29, sy, 4, "craftler_structures:stone_brick")
	-- Tower shell: perimeter of a 5x5 footprint, 12 courses tall.
	for y = sy + 1, sy + 11 do
		for x = 24, 28 do
			for z = -3, 3 do
				if x == 24 or x == 28 or z == -3 or z == 3 then
					set(ctx, x, y, z, "craftler_structures:stone_brick")
				end
			end
		end
	end
	-- Stair block up to a mid-level landing, doorway at the base.
	fill(ctx, 26, sy + 1, 3, 26, sy + 2, 3, "air")
	set(ctx, 25, sy + 1, 2, "craftler_core:wood")
	set(ctx, 25, sy + 2, 1, "craftler_core:wood")
	-- Rune pillar orrery rising through the tower core.
	fill(ctx, 26, sy + 1, -1, 26, sy + 9, -1, "craftler_structures:rune_pillar")
	set(ctx, 26, sy + 10, -1, "craftler_structures:glow_core")
	-- Vault-glass dome crown.
	fill(ctx, 24, sy + 12, -3, 28, sy + 12, 3,
		"craftler_structures:vault_glass")
	set(ctx, 26, sy + 13, -1, "craftler_structures:lantern")
	-- Observation slit windows.
	for y = sy + 4, sy + 9, 2 do
		set(ctx, 28, y, 0, "craftler_structures:vault_glass")
	end
end

local WING_BUILDERS = {
	trophy = wing_trophy_hall,
	greenhouse = wing_greenhouse,
	barn = wing_barn,
	quarters = wing_guest_quarters,
	observatory = wing_observatory,
}

-- Forward declaration: build_mansion_wing (below) needs it before its
-- definition further down the file.
local build_and_record

-- Charge the player for a wing: 6 scrap, or FREE while in ghost mode.
local function charge_wing(name)
	if craftler_core.is_ghost and craftler_core.is_ghost(name) then
		return true, " (ghost builder discount: free!)"
	end
	local player = core.get_player_by_name(name)
	if not player then return false end
	local inv = player:get_inventory()
	if not inv then return false end
	local scrap = 0
	for _, listname in ipairs({"main", "craft"}) do
		for i = 1, inv:get_size(listname) do
			local stack = inv:get_stack(listname, i)
			if stack:get_name() == "craftler_core:scrap" then
				scrap = scrap + stack:get_count()
			end
		end
	end
	local cost = wing_cost()
	if scrap < cost then return false end
	local left = cost
	for _, listname in ipairs({"main", "craft"}) do
		for i = 1, inv:get_size(listname) do
			if left <= 0 then break end
			local stack = inv:get_stack(listname, i)
			if stack:get_name() == "craftler_core:scrap" then
				local take = math.min(left, stack:get_count())
				stack:take_item(take)
				inv:set_stack(listname, i, stack)
				left = left - take
			end
		end
	end
	return true
end

--- Build a furnished mansion wing next to the Sanctuary Estate.
function craftler_core.build_mansion_wing(name, key)
	local builder = WING_BUILDERS[key]
	if not builder then return false, "Unknown wing." end
	if not build_and_record() then
		return false, "The Sanctuary Estate could not be raised here."
	end
	local spos = craftler_core.get_sanctuary_pos and craftler_core.get_sanctuary_pos()
	if not spos then return false, "Sanctuary position unknown." end
	local ok = charge_wing(name)
	if not ok then
		return false, ("A wing costs %d craftler_core:scrap — bring more scrap!")
			:format(wing_cost())
	end
	-- Snap-build into the estate's flattened grounds with one VoxelManip.
	local ctx = read_area({x = -32, y = spos.y - 64, z = -32},
		{x = 32, y = spos.y + 96, z = 32})
	if not ctx then return false, "VoxelManip failed to load the estate." end
	local sy = spos.y - 1
	builder(ctx, sy)
	local vm = ctx.vm
	vm:set_data(ctx.data)
	if vm.calc_lighting then vm:calc_lighting() end
	vm:write_to_map(true)
	if vm.update_map then vm:update_map() end
	return true, ""
end

local function mansion_formspec(name)
	local free = ""
	if craftler_core.is_ghost and craftler_core.is_ghost(name) then
		free = " (ghost mode — wings are FREE!)"
	end
	local fs = "formspec_version[4]size[7,7.2]"
		.. "label[0.4,0.4;Sanctuary Mansion Wing Builder]"
		.. ("label[0.4,0.85;%s]"):format(core.formspec_escape(
			free ~= "" and free or ("Each wing costs %d Salvaged Scrap"):format(wing_cost())))
	local labels = {
		trophy = "Trophy & Relic Hall",
		greenhouse = "Greenhouse Conservatory",
		barn = "Monster Rancher Barn",
		quarters = "Co-op Guest Quarters",
		observatory = "Observatory Spire",
	}
	local y = 1.25
	for _, w in ipairs(WINGS) do
		fs = fs .. ("button[0.5,%.2f;6,0.75;wing_%s;%s]"):format(
			y, w.key, core.formspec_escape(labels[w.key]))
		y = y + 0.85
	end
	-- M48: one-click jump to the World Wonders kiosk UI.
	fs = fs .. ("button[0.5,%.2f;6,0.75;open_wonders_ui;World Wonders (Civ 4)]")
		:format(y)
	return fs
end

-- Public build entry -----------------------------------------------------------------

function build_and_record()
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
		-- Named LLM Mansion NPCs: staff and estate personnel.
		local mansion_npcs = {
			{pos = {x = -8, y = sy + 1, z = -8}, name = "Alaric", role = "Butler"},
			{pos = {x = 13, y = sy + 1, z = -14}, name = "Barnaby",
				role = "Estate Rancher"},
			{pos = {x = -4, y = sy + 1, z = -17}, name = "Lyra",
				role = "Master Architect"},
		}
		for _, m in ipairs(mansion_npcs) do
			spawn_mansion_npc(m.pos, m.name, m.role)
		end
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
	local function welcome_home()
		local ok = build_and_record()
		if not ok then return end
		storage:set_string("sanctuary_built", "1")
		-- Don't yank players around in showcase worlds that already have a
		-- campus built.
		if core.settings:get_bool("craftler.showcase_mode", false) then return end
		local spos = craftler_core.get_sanctuary_pos and craftler_core.get_sanctuary_pos()
		if spos and player and player:is_player() then
			player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 18})
			core.chat_send_player(player:get_player_name(),
				"Welcome home — the Sanctuary Estate is yours.")
		end
	end
	-- Kill the mapgen race that dropped fresh joiners into the ocean: emerge
	-- the spawn chunk range first, then build and teleport on completion.
	if core.emerge_area then
		core.emerge_area({x = -32, y = -32, z = -32}, {x = 32, y = 64, z = 32},
			function(_blockpos, _action, calls_remaining)
				if calls_remaining == 0 then welcome_home() end
			end)
	else
		core.after(1.5, welcome_home)
	end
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
			player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 18})
			return true, "Welcome to the Sanctuary Estate."
		end
		return false, "Sanctuary position unknown."
	end,
})

-- /sanctuary: safe return home to the courtyard (used by the Frontier Gate).
core.register_chatcommand("sanctuary", {
	description = "Warp safely back to the Sanctuary Estate courtyard.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local spos = craftler_core.get_sanctuary_pos
			and craftler_core.get_sanctuary_pos()
		if not spos and build_and_record() then
			spos = craftler_core.get_sanctuary_pos()
		end
		if not spos then return false, "Sanctuary position unknown." end
		player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 18})
		return true, "Welcome back to the Sanctuary courtyard."
	end,
})

-- Mansion Wing Builder nodes and commands --------------------------------------------

core.register_node("craftler_structures:architect_table", {
	description = "Sanctuary Architect Table",
	tiles = {"craftler_architect_table.png"},
	paramtype2 = "facedir",
	paramtype = "light",
	light_source = 4,
	sunlight_propagates = true,
	drop = "craftler_structures:architect_table",
	groups = {choppy = 2, oddly_breakable_by_hand = 1},
	on_rightclick = function(_pos, _node, clicker)
		if not clicker or not clicker:is_player() then return end
		local name = clicker:get_player_name()
		core.show_formspec(name, "craftler_structures:mansion_ui",
			mansion_formspec(name))
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_structures:mansion_ui" then return end
	local name = player:get_player_name()
	for _, w in ipairs(WINGS) do
		if fields["wing_" .. w.key] then
			local ok, why = craftler_core.build_mansion_wing(name, w.key)
			if ok then
				core.chat_send_player(name,
					("The %s rises beside the estate!"):format(w.label))
			else
				core.chat_send_player(name, why or "The wing failed to rise.")
			end
		end
	end
	return true
end)

core.register_chatcommand("mansion_build", {
	description = "Snap-build a furnished Sanctuary Mansion wing next door.",
	params = "<wing|help>",
	func = function(name, param)
		local key = (param or ""):lower()
		if key == "" then
			return false, "Usage: /mansion_build <"
				.. table.concat({"trophy", "greenhouse", "barn",
					"quarters", "observatory"}, "|")
			.. "> (or a number 1-5)"
		end
		if key == "help" then
			return false, "Wings: " .. table.concat((function()
				local keys = {}
				for _, w in ipairs(WINGS) do
					keys[#keys + 1] = w.key .. " — " .. w.label
			end
			return keys
		end)(), "; ")
	end
	-- Accept plain numbers too ("1".."5").
	local by_num = WING_BY_KEY[key]
	if by_num then key = WINGS[by_num].key end
	if not WING_BUILDERS[key] then return false, "Unknown wing: " .. key end
	local ok, why = craftler_core.build_mansion_wing(name, key)
	if ok then return true, "A new mansion wing is raised beside the estate!"
	end
	return false, why or "The wing failed to rise."
	end,
})

-- Frontier Barrier Gate ---------------------------------------------------------------

-- Scan a narrow column window for a clean walkable DRY surface: topmost solid
-- non-water block at y >= 2 with two air nodes above it (body + head room).
local function find_frontier_surface(minp, maxp)
	local ctx = read_area(minp, maxp)
	if not ctx then return nil end
	local c_air = cid("air")
	local c_ign = cid("ignore")
	local water_ids = {}
	for _, wn in ipairs({
		"craftler_core:water_source", "craftler_core:water_flowing",
		"default:water_source", "default:water_flowing",
		"default:river_water_source", "default:river_water_flowing",
	}) do
		if core.registered_nodes[wn] then
			water_ids[cid(wn)] = true
		end
	end
	local cx = math.floor((minp.x + maxp.x) / 2)
	local cz = math.floor((minp.z + maxp.z) / 2)
	for y = ctx.maxp.y, math.max(ctx.minp.y, 2), -1 do
		local here = ctx.data[ctx.area:index(cx, y, cz)]
		if here and here ~= c_air and here ~= c_ign and not water_ids[here] then
			local above = (y + 1 <= ctx.maxp.y)
				and ctx.data[ctx.area:index(cx, y + 1, cz)] or c_air
			local above2 = (y + 2 <= ctx.maxp.y)
				and ctx.data[ctx.area:index(cx, y + 2, cz)] or c_air
			if above == c_air and above2 == c_air then return y end
		end
	end
	return nil
end

--- One-click Frontier warp (M55): reused by the frontier_gate right-click
-- AND the Z Quick-Action Menu. Probes up to 8 compass directions across
-- 120 / 180 / 240 blocks to find real dry land (non-water, y >= 2) before
-- teleporting, falling back to a dry 3x3 stone landing pad only if every
-- probed sector is open ocean.
function craftler_structures.warp_to_frontier(player)
	if not player or type(player.get_player_name) ~= "function" then return false end
	local name = player:get_player_name()
	local ppos = player.get_pos and player:get_pos()
	if not ppos then return false end
	ppos = vector.round(ppos)
	local base_dir = (player.get_look_horizontal
		and player:get_look_horizontal()) or 0

	-- Build candidate landing spots: player's facing first, then 7 other
	-- compass bearings at 120, 180, and 240 blocks out.
	local candidates = {}
	for _, dist in ipairs({120, 180, 240}) do
		for step = 0, 7 do
			local angle = base_dir + step * (math.pi / 4)
			candidates[#candidates + 1] = {
				x = math.floor(ppos.x - math.sin(angle) * dist + 0.5),
				z = math.floor(ppos.z + math.cos(angle) * dist + 0.5),
			}
		end
	end

	local function place_fallback(target)
		local p = core.get_player_by_name(name)
		if not p then return end
		local stone = core.registered_nodes["craftler_core:stone"]
			and "craftler_core:stone" or "default:stone"
		for dx = -1, 1 do
			for dz = -1, 1 do
				core.set_node({x = target.x + dx, y = 6,
					z = target.z + dz}, {name = stone})
				core.set_node({x = target.x + dx, y = 7,
					z = target.z + dz}, {name = "air"})
				core.set_node({x = target.x + dx, y = 8,
					z = target.z + dz}, {name = "air"})
			end
		end
		p:move_to({x = target.x + 0.5, y = 7, z = target.z + 0.5})
		core.chat_send_player(name,
			"The barrier hums — you step through to the dangerous "
			.. "Wilderness Frontier! Press Z -> Recall Home to return.")
	end

	local function try_candidate(idx)
		local p = core.get_player_by_name(name)
		if not p then return end
		local target = candidates[idx]
		if not target then
			place_fallback(candidates[1])
			return
		end
		local minp = {x = target.x - 4, y = -8, z = target.z - 4}
		local maxp = {x = target.x + 4, y = 96, z = target.z + 4}
		local function check_land()
			local pl = core.get_player_by_name(name)
			if not pl then return end
			local surf = find_frontier_surface(minp, maxp)
			if surf and surf >= 2 then
				pl:move_to({x = target.x + 0.5, y = surf + 1, z = target.z + 0.5})
				core.chat_send_player(name,
					"The barrier hums — you step through to the dangerous "
					.. "Wilderness Frontier! Press Z -> Recall Home to return.")
			elseif idx < #candidates and core.emerge_area then
				try_candidate(idx + 1)
			else
				place_fallback(candidates[1])
			end
		end
		if core.emerge_area then
			core.emerge_area(minp, maxp, function(_blockpos, _action, calls_remaining)
				if calls_remaining == 0 then
					check_land()
				end
			end)
		else
			check_land()
		end
	end

	try_candidate(1)
	return true
end

core.register_node("craftler_structures:frontier_gate", {
	description = "Frontier Barrier Gate",
	tiles = {"craftler_frontier_gate.png"},
	light_source = 12,
	sunlight_propagates = true,
	drop = "craftler_structures:frontier_gate",
	groups = {cracky = 2, stone = 1},
	on_rightclick = function(_pos, _node, clicker)
		if not clicker or type(clicker.get_player_name) ~= "function" then return end
		craftler_structures.warp_to_frontier(clicker)
	end,
})