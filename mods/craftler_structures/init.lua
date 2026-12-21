-- craftler_structures: procedural above-ground and underground structures.
-- luacheck: globals mobs

local modname = core.get_current_modname()
local Structures = dofile(core.get_modpath(modname) .. "/generator.lua")
local Cities = dofile(core.get_modpath(modname) .. "/cities.lua")

local storage = core.get_mod_storage()

craftler_structures = rawget(_G, "craftler_structures") or {}

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

core.log("action", "craftler_structures loaded from "
	.. core.get_modpath(modname))

-- Landmark tracking ----------------------------------------------------------

local MAX_LANDMARKS = 100

function craftler_structures.get_landmarks()
	local list = core.deserialize(storage:get_string("landmarks") or "")
	return type(list) == "table" and list or {}
end

-- Append {kind, x, y, z} to the persisted landmark list (oldest entries
-- fall off beyond MAX_LANDMARKS). `pos` may be nil, then base is used.
local function record_landmark(kind, pos)
	if not pos then return end
	local list = core.deserialize(storage:get_string("landmarks")) or {}
	if type(list) ~= "table" then list = {} end
	table.insert(list, {kind = kind, x = pos.x, y = pos.y, z = pos.z})
	while #list > MAX_LANDMARKS do
		table.remove(list, 1)
	end
	storage:set_string("landmarks", core.serialize(list))
end

-- Nodes ----------------------------------------------------------------------

core.register_node("craftler_structures:concrete", {
	description = "Cracked Concrete",
	tiles = {"craftler_concrete.png"},
	groups = {cracky = 2, level = 2},
})

core.register_node("craftler_structures:rusted_metal", {
	description = "Rusted Steel Plating",
	tiles = {"craftler_rusted_metal.png"},
	groups = {cracky = 1, metal = 2},
})

core.register_node("craftler_structures:ruin_stone", {
	description = "Mossy Ancient Carved Stone",
	tiles = {"craftler_ruin_stone.png"},
	groups = {cracky = 3, stone = 1},
})

core.register_node("craftler_structures:glow_core", {
	description = "Glowing Reactor Core",
	tiles = {"craftler_glow_core.png"},
	light_source = 11,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
})

core.register_node("craftler_structures:grate", {
	description = "Industrial Floor Grate",
	tiles = {"craftler_grate.png"},
	drawtype = "allfaces",
	walkable = true,
	groups = {cracky = 2, oddly_breakable_by_hand = 2},
})

-- Decorative / structure blocks (Milestone 12) --------------------------------

core.register_node("craftler_structures:stone_brick", {
	description = "Fitted Stone Bricks",
	tiles = {"craftler_stone_brick.png"},
	groups = {cracky = 2, stone = 1},
})

core.register_node("craftler_structures:metal_trim", {
	description = "Vault Steel Trim",
	tiles = {"craftler_metal_trim.png"},
	groups = {cracky = 1, metal = 1},
})

core.register_node("craftler_structures:vault_glass", {
	description = "Reinforced Vault Glass",
	tiles = {"craftler_vault_glass.png"},
	drawtype = "glasslike",
	paramtype = "light",
	sunlight_propagates = true,
	use_texture_alpha = "clip",
	groups = {cracky = 3, glass = 1, oddly_breakable_by_hand = 2},
})

core.register_node("craftler_structures:neon_sign", {
	description = "Wasteland Neon Sign",
	tiles = {"craftler_neon_sign.png"},
	light_source = 10,
	groups = {oddly_breakable_by_hand = 2, snappy = 2},
})

core.register_node("craftler_structures:lantern", {
	description = "Wrought-Iron Lantern",
	tiles = {"craftler_lantern.png"},
	light_source = 12,
	groups = {oddly_breakable_by_hand = 3},
})

core.register_node("craftler_structures:bookshelf", {
	description = "Bookshelf",
	tiles = {"craftler_bookshelf.png"},
	groups = {snappy = 3, choppy = 3, oddly_breakable_by_hand = 3,
		flammable = 2, wood = 1},
})

core.register_node("craftler_structures:forge", {
	description = "Stone Hearth Forge",
	tiles = {"craftler_forge.png"},
	light_source = 9,
	groups = {cracky = 3, stone = 1},
})

core.register_node("craftler_structures:carpet", {
	description = "Woven Rug",
	tiles = {"craftler_carpet.png"},
	groups = {oddly_breakable_by_hand = 3, flammable = 3},
})

core.register_node("craftler_structures:vent", {
	description = "Industrial Air Vent",
	tiles = {"craftler_vent.png"},
	groups = {cracky = 2, metal = 1, oddly_breakable_by_hand = 2},
})

core.register_node("craftler_structures:rusted_pillar", {
	description = "Rusted Support Pillar",
	tiles = {"craftler_rusted_metal.png"},
	groups = {cracky = 1, metal = 1, pillar_vertical = 1},
})

core.register_node("craftler_structures:console", {
	description = "Salvaged Console Terminal",
	tiles = {"craftler_console.png"},
	drawtype = "nodebox",
	paramtype = "light",
	paramtype2 = "facedir",
	light_source = 8,
	node_box = {
		type = "fixed",
		fixed = {-0.45, -0.5, -0.35, 0.45, 0.25, 0.45},
	},
	groups = {cracky = 2, oddly_breakable_by_hand = 2},
})

core.register_node("craftler_structures:crate", {
	description = "Supply Crate",
	tiles = {"craftler_crate.png"},
	groups = {choppy = 2, flammable = 2, oddly_breakable_by_hand = 2},
	-- Right-click to salvage contents instead of breaking it.
	on_rightclick = function(pos, _node, clicker)
		local inv = clicker:get_inventory()
		if not inv then return end

		-- Scrap + building blocks out of the crate.
		local block_names = {
			"craftler_structures:stone_brick",
			"craftler_structures:concrete",
			"craftler_core:wood",
		}
		local scrap_count = math.random(3, 6)
		local block_count = math.random(4, 8)
		local left1 = inv:add_item("main",
			{name = "craftler_core:scrap", count = scrap_count})
		local left2 = inv:add_item("main", {
			name = block_names[math.random(#block_names)],
			count = block_count,
		})

		-- Salvaging is worth +25 XP if the RPG mod is loaded.
		if craftler_rpg and craftler_rpg.add_xp then
			craftler_rpg.add_xp(clicker:get_player_name(), 25)
		end

		core.chat_send_player(clicker:get_player_name(),
			("Salvaged %d scrap and %d blocks from the crate!")
			:format(scrap_count, block_count))
		if left1 and left1.is_empty and not left1:is_empty() then
			core.add_item(pos, left1)
		end
		if left2 and left2.is_empty and not left2:is_empty() then
			core.add_item(pos, left2)
		end
		core.set_node(pos, {name = "air"})
	end,
})

-- Milestone 33: Sealed Vault Door. Right-click with (or near) a Vault Master
-- Keycard to consume it, blast the door open, and reveal a loot crate hidden
-- behind it.
core.register_node("craftler_structures:sealed_door", {
	description = "Sealed Vault Door",
	tiles = {"craftler_sealed_door.png"},
	sound_breaks = "default_dig_cracky",
	groups = {cracky = 1, metal = 2, door = 1,
		oddly_breakable_by_hand = 0},
	on_rightclick = function(pos, _node, clicker)
		-- Take one keycard: wielded first, then from the inventory.
		local consumed = false
		local wielded = clicker:get_wielded_item()
		if wielded and wielded:get_name() == "craftler_rpg:vault_keycard"
				and wielded:get_count() >= 1 then
			wielded:set_count(wielded:get_count() - 1)
			clicker:set_wielded_item(wielded)
			consumed = true
		else
			local inv = clicker:get_inventory()
			if inv and inv:contains_item("main", "craftler_rpg:vault_keycard 1") then
				local removed = inv:remove_item("main", "craftler_rpg:vault_keycard 1")
				consumed = removed and (not removed.is_empty or not removed:is_empty())
			end
		end
		if not consumed then
			core.chat_send_player(clicker:get_player_name(),
				"The Sealed Vault Door stays shut — you need a "
				.. "Vault Master Keycard (Raider Captains and bosses "
				.. "carry them).")
			return
		end

		-- Blast the door open.
		core.set_node(pos, {name = "air"})

		-- Spawn a loot crate one block behind the door (in the direction
		-- the clicker faces); fall back to the doorway itself if blocked.
		local dir = clicker:get_look_horizontal() or 0
		local ahead = {
			x = pos.x + math.floor(-math.sin(dir) + 0.5),
			y = pos.y,
			z = pos.z + math.floor(math.cos(dir) + 0.5),
		}
		if core.registered_nodes["craftler_rpg:loot_crate"] then
			local node_ahead = core.get_node_or_nil(ahead)
			local def_ahead = node_ahead
				and core.registered_nodes[node_ahead.name]
			if not (def_ahead and def_ahead.walkable) then
				core.set_node(ahead, {name = "craftler_rpg:loot_crate", param2 = 3})
			else
				core.set_node(pos, {name = "craftler_rpg:loot_crate", param2 = 3})
			end
		elseif core.registered_items["craftler_rpg:loot_crate"] then
			core.add_item(pos, make_stack("craftler_rpg:loot_crate"))
		end

		if craftler_rpg and craftler_rpg.add_xp then
			craftler_rpg.add_xp(clicker:get_player_name(), 50)
		end
		core.chat_send_player(clicker:get_player_name(),
			"The keycard hums — the vault door grinds open!")
	end,
})

core.register_node("craftler_structures:rune_pillar", {
	description = "Rune-Lit Pillar",
	tiles = {"craftler_rune_pillar.png"},
	light_source = 6,
	groups = {cracky = 3, stone = 1},
})

-- Mapgen ---------------------------------------------------------------------

-- Roughly one above-ground structure per six surface chunks; vaults are
-- rarer still.
local SURFACE_CHANCE = 6
local VAULT_CHANCE = 10
local CITY_CHANCE = 28

core.register_on_generated(function(minp, maxp, blockseed)
	local vm, emin, emax = core.get_mapgen_object("voxelmanip")
	if not vm then return end
	local data = vm:get_data()
	local ctx = Structures.wrap(vm, emin, emax, data)
	local rng = Structures.make_rng(PseudoRandom(blockseed))

	local cx = math.floor((minp.x + maxp.x) / 2)
	local cz = math.floor((minp.z + maxp.z) / 2)
	-- Keep the Sanctuary Estate plot around (0, 0) clear of random surface ruins.
	if math.abs(cx) < 52 and math.abs(cz) < 52 and minp.y > -5 then return end
	local sy = Structures.surface_y(ctx, cx, cz)

	-- Rare handcrafted city (Scrapheap Citadel) on flat-ish surface chunks.
	if sy and sy >= 2 and sy <= 30 and rng(1, CITY_CHANCE) == 1 then
		-- Keep the 39x39 footprint plus clearance inside the chunk.
		if (maxp.x - minp.x) >= 44 and (maxp.z - minp.z) >= 44 then
			local px = math.min(math.max(cx, minp.x + 22), maxp.x - 22)
			local pz = math.min(math.max(cz, minp.z + 22), maxp.z - 22)
			Cities.scrapheap_citadel(ctx, {x = px, y = sy, z = pz})
			record_landmark("citadel", {x = px, y = sy, z = pz})
			vm:set_data(data)
			vm:calc_lighting()
			vm:write_to_map()
			core.log("action", ("craftler_structures: Scrapheap Citadel at %s")
				:format(core.pos_to_string({x = px, y = sy, z = pz})))
			return
		end
	end

	-- Above-ground structures: only where the surface sits in [2, 35].
	if sy and sy >= 2 and sy <= 35 and rng(1, SURFACE_CHANCE) == 1 then
		-- Keep footprints inside the chunk.
		local px = math.min(math.max(cx, minp.x + 6), maxp.x - 6)
		local pz = math.min(math.max(cz, minp.z + 6), maxp.z - 6)
		local pos = {x = px, y = sy, z = pz}

		if rng(1, 2) == 1 then
			Structures.face_shrine(ctx, pos, rng)
			record_landmark("shrine", pos)
			core.log("action", ("craftler_structures: face shrine at %s")
				:format(core.pos_to_string(pos)))
		else
			Structures.spawn_inhabitants(Structures.bunker(ctx, pos, rng))
			record_landmark("bunker", pos)
			core.log("action", ("craftler_structures: bunker at %s")
				:format(core.pos_to_string(pos)))
		end
		vm:set_data(data)
		vm:calc_lighting()
		vm:write_to_map()
		return
	end

	-- Underground vault complex within the [-35, -10] depth band.
	if minp.y <= -10 and maxp.y >= -35 then
		local lo = math.max(minp.y + 1, -35)
		local hi = math.min(maxp.y - 6, -10)
		if lo <= hi and rng(1, VAULT_CHANCE) == 1 then
			local fy = rng(lo, hi)
			local base = {x = minp.x + 1, y = fy, z = minp.z + 1}
			local spots = Structures.vault(ctx, base, fy, rng)
			Structures.spawn_inhabitants(spots)
			record_landmark("vault", base)
			vm:set_data(data)
			vm:calc_lighting()
			vm:write_to_map()
			core.log("action", ("craftler_structures: vault at %s")
				:format(core.pos_to_string(base)))
		end
	end
end)

-- Chat command -----------------------------------------------------------------

core.register_chatcommand("spawn_structure", {
	description = "Test-spawn a structure near you: face shrine, bunker, or vault.",
	params = "[face|bunker|vault]",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "No player." end
		param = (param or ""):lower()
		if param ~= "face" and param ~= "bunker" and param ~= "vault" then
			return false, "Usage: /spawn_structure [face|bunker|vault]"
		end

		-- Probe a point ~6 blocks in front of the player for its surface.
		local p = player:get_pos()
		local dir = player:get_look_horizontal() or 0
		local tx = math.floor(p.x + math.sin(-dir) * 6 + 0.5)
		local tz = math.floor(p.z + math.cos(-dir) * 6 + 0.5)

		local p1 = {x = tx - 32, y = p.y - 112, z = tz - 32}
		local p2 = {x = tx + 32, y = p.y + 64,  z = tz + 32}
		local vm = VoxelManip()
		local vminp, vmaxp = vm:read_from_map(p1, p2)
		if not vminp then return false, "No map around you to build on." end
		local ctx = Structures.wrap(vm, vminp, vmaxp, vm:get_data())

		local sy = Structures.surface_y(ctx, tx, tz) or math.floor(p.y)
		local base = {x = tx, y = sy, z = tz}
		local rng = Structures.make_rng(PseudoRandom(os.time()))
		local label

		if param == "face" then
			Structures.face_shrine(ctx, base, rng)
			label = "face shrine"
		elseif param == "bunker" then
			Structures.spawn_inhabitants(Structures.bunker(ctx, base, rng))
			label = "relay bunker"
		else -- vault: floor ~24 blocks below the surface here
			local fy = sy - 24
			Structures.spawn_inhabitants(
				Structures.vault(ctx, {x = tx - 8, y = fy, z = tz - 8},
					fy, rng))
			label = "vault complex (floor at y=" .. fy .. ")"
		end

		vm:set_data(ctx.data)
		vm:write_to_map(true)
		return true, ("Spawned %s near you."):format(label)
	end,
})

-- Handcrafted areas available to /spawn_area. Each builder takes
-- (ctx, pos) and returns the area's meeting-point position.
local HANDCRAFTED_AREAS = {
	citadel = {
		build = Cities.scrapheap_citadel,
		label = "Scrapheap Citadel",
		note = "Vex Ironjaw, Dr. Sera Voss, Two-Bit Kael and Commander Marek "
			.. "have taken up posts inside.",
	},
	observatory = {
		build = Cities.sunken_observatory,
		label = "Sunken Observatory",
		note = "Aurelius Vance the Archivist keeps the orrery spire burning; "
			.. "a wisp and a sentinel patrol the rotunda.",
	},
	barrow = {
		build = Cities.sky_barrow,
		label = "Sky Barrow",
		note = "A stone guardian and a runed colossus brood in the crypt "
			.. "below the portal.",
	},
}

core.register_chatcommand("spawn_area", {
	description = "Spawn a handcrafted city area ~22 blocks in front of you.",
	params = "[citadel|observatory|barrow]",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "No player." end
		param = (param or ""):lower()
		if param == "" then param = "citadel" end
		local area = HANDCRAFTED_AREAS[param]
		if not area then
			return false, "Usage: /spawn_area [citadel|observatory|barrow]"
		end

		-- Probe a point ~22 blocks in front of the player.
		local p = player:get_pos()
		local dir = player:get_look_horizontal() or 0
		local tx = math.floor(p.x + math.sin(-dir) * 22 + 0.5)
		local tz = math.floor(p.z + math.cos(-dir) * 22 + 0.5)

		-- Room for the 39x39 footprint plus clearance around it.
		local vm = VoxelManip()
		local p1 = {x = tx - 48, y = math.floor(p.y) - 80, z = tz - 48}
		local p2 = {x = tx + 48, y = math.floor(p.y) + 80, z = tz + 48}
		local vminp, vmaxp = vm:read_from_map(p1, p2)
		if not vminp then return false, "No map around you to build on." end
		local ctx = Structures.wrap(vm, vminp, vmaxp, vm:get_data())

		local sy = Structures.surface_y(ctx, tx, tz) or math.floor(p.y)
		local base = {x = tx, y = sy, z = tz}
		local meeting = area.build(ctx, base) or base
		record_landmark(param == "observatory" and "observatory"
			or param == "barrow" and "barrow" or "citadel", meeting)
		vm:set_data(ctx.data)
		vm:write_to_map(true)

		core.log("action", ("/spawn_area: %s built %s at %s")
			:format(name, area.label, core.pos_to_string(
				{x = tx, y = sy, z = tz})))
		return true, ("%s raised at (%d, %d) — mind the \13\10%s!")
			:format(area.label, tx, sy, area.note)
	end,
})

-- Explorer Wayfinder ---------------------------------------------------------

-- Compass direction from a delta in x/z (Minetest: -z is north).
local function compass_dir(dx, dz)
	local ang = math.atan2(dx, -dz) -- 0 = north, grows toward east (+x)
	if ang < 0 then ang = ang + 2 * math.pi end
	local sectors = {"N", "NE", "E", "SE", "S", "SW", "W", "NW"}
	return sectors[math.floor((ang + math.pi / 8) / (math.pi / 4)) % 8 + 1]
end

local function use_wayfinder(itemstack, user)
	if not user or not user:get_pos() then return itemstack end
	local list = core.deserialize(storage:get_string("landmarks")) or {}

	local best, best_dist
	for _, lm in ipairs(list) do
		local pos = {x = lm.x, y = lm.y, z = lm.z}
		local d = vector.distance(user:get_pos(), pos)
		if not best_dist or d < best_dist then
			best, best_dist = lm, d
		end
	end

	if not best then
		core.chat_send_player(user:get_player_name(),
			"The wayfinder crackles: no landmarks charted yet. Walk into "
			.. "new chunks or use /spawn_area to raise one!")
		return itemstack
	end

	local p = user:get_pos()
	core.chat_send_player(user:get_player_name(),
		("Wayfinder locks on: %s at (%d, %d, %d) — head %s, about %d blocks away.")
		:format(best.kind, best.x, best.y, best.z,
			compass_dir(best.x - p.x, best.z - p.z),
			math.floor(best_dist + 0.5)))
	return itemstack
end

core.register_craftitem("craftler_structures:wayfinder", {
	description = "Explorer Wayfinder",
	inventory_image = "craftler_glow_core.png",
	on_use = use_wayfinder,
	on_secondary_use = use_wayfinder,
})

-- Feature showcase plaza ------------------------------------------------------

-- Build the showcase plaza centered on `center_pos`. With include_cities,
-- also raise the full Showcase World campus (Scrapheap Citadel, Sunken
-- Observatory, Sky Barrow) plus tech/benches/loot and perimeter spawns.
-- Returns ok, message.
local function build_showcase(center_pos, include_cities)
	if type(center_pos) ~= "table" then return false, "Bad center position." end
	local tx = math.floor((center_pos.x or 0) + 0.5)
	local tz = math.floor((center_pos.z or 0) + 0.5)
	local py = math.floor(center_pos.y or 0)

	-- Compact plaza needs only a 56x140x36 box; the campus stretches it out
	-- to cover all three city footprints around (tx, sy, tz).
	local vm = VoxelManip()
	local p1, p2
	if include_cities then
		p1 = {x = tx - 52, y = py - 70, z = tz - 52}
		p2 = {x = tx + 52, y = py + 69, z = tz + 46}
	else
		p1 = {x = tx - 28, y = py - 70, z = tz - 18}
		p2 = {x = tx + 27, y = py + 69, z = tz + 17}
	end
	local vminp, vmaxp = vm:read_from_map(p1, p2)
	if not vminp then return false, "No map around you to build on." end
	local ctx = Structures.wrap(vm, vminp, vmaxp, vm:get_data())

	local sy = Structures.surface_y(ctx, tx, tz) or py
	local rng = Structures.make_rng(PseudoRandom(os.time()))

	-- Level the 48x30 plaza floor: grass on top, dirt below, air above.
	local fx0, fx1 = tx - 24, tx + 23
	local fz0, fz1 = tz - 15, tz + 14
	Structures.fill(ctx, fx0, sy - 3, fz0, fx1, sy - 1, fz1,
		"craftler_core:dirt")
	Structures.fill(ctx, fx0, sy, fz0, fx1, sy, fz1,
		"craftler_core:grass")
	Structures.fill(ctx, fx0, sy + 1, fz0, fx1, sy + 18, fz1, "air")

	-- Structures on and under the plaza.
	local shrine_pos = {x = tx - 15, y = sy, z = tz}
	Structures.face_shrine(ctx, shrine_pos, rng)

	local bunker_pos = {x = tx, y = sy, z = tz}
	local spots = Structures.bunker(ctx, bunker_pos, rng)

	local vault_base = {x = tx + 10, y = sy - 24, z = tz - 8}
	for _, s in ipairs(Structures.vault(ctx, vault_base, sy - 24, rng)) do
		spots[#spots + 1] = s
	end

	-- Surface stairwell entrance down to the vault entry hall.
	-- Fill a solid 2-wide shaft, then carve alternating step cells so it
	-- zigzags down from the plaza into the hall interior.
	local sx, sz = vault_base.x + 4, vault_base.z + 12
	for y = sy - 24, sy do
		Structures.fill(ctx, sx, y, sz, sx + 1, y, sz,
			"craftler_structures:concrete")
	end
	-- Top landing opening.
	for _, dy in ipairs({0, 1}) do
		Structures.fill(ctx, sx, sy + dy, sz, sx + 1, sy + dy, sz, "air")
	end
	for k = 0, 23 do
		local x = sx + (k % 2)
		local y = sy - k
		Structures.fill(ctx, x, y, sz, x, y, sz, "air")
	end

	-- Full Showcase World campus: build handcrafted cities BEFORE writing VM!
	if include_cities then
		local citadel_at = Cities.scrapheap_citadel(ctx,
			{x = tx + 28, y = sy, z = tz})
		record_landmark("citadel", citadel_at)
		local obs_at = Cities.sunken_observatory(ctx,
			{x = tx - 24, y = sy, z = tz + 24})
		record_landmark("observatory", obs_at)
		local barrow_at = Cities.sky_barrow(ctx,
			{x = tx, y = sy, z = tz - 26})
		record_landmark("barrow", barrow_at)
	end

	vm:set_data(ctx.data)
	vm:calc_lighting()
	vm:write_to_map(true)

	-- Inhabitants: structure dwellers plus two extra villagers strolling
	-- the plaza walkway.
	Structures.spawn_inhabitants(spots)
	core.after(0.5, function()
		for _, pos in ipairs({
			{x = tx - 8 + 0.5, y = sy + 1, z = tz + 0.5},
			{x = tx + 7 + 0.5, y = sy + 1, z = tz - 6 + 0.5},
		}) do
			if core.registered_entities["craftler_npc:villager"] then
				core.add_entity(pos, "craftler_npc:villager")
			end
		end
	end)

	-- Combat/loot test corner: crate + enemies on the far plaza edge.
	core.after(0.55, function()
		-- Two loot crates along the far edge of the plaza floor.
		if core.registered_nodes["craftler_rpg:loot_crate"] then
			for _, dx in ipairs({-2, 2}) do
				core.set_node({x = fx1 - 3 + dx, y = sy + 1,
					z = fz1 - 3}, {name = "craftler_rpg:loot_crate"})
			end
		end
		-- Spawn a vault bot and stone guardian for immediate combat tests.
		if mobs and mobs.add_mob then
			local corner = fx0 + 4
			mobs:add_mob({x = corner + 0.5, y = sy + 1, z = fz0 + 8 + 0.5},
				{name = "craftler_rpg:vault_bot"})
			mobs:add_mob({x = corner + 2 + 0.5, y = sy + 1,
				z = fz0 + 12 + 0.5}, {name = "craftler_rpg:stone_guardian"})
		end
	end)

	-- Farm animals on the grass edge, if mobs_animal is loaded.
	local animal_spots = {
		"mobs_animal:cow", "mobs_animal:sheep", "mobs_animal:chicken",
	}
	core.after(0.6, function()
		for i, aname in ipairs(animal_spots) do
			if core.registered_entities[aname] then
				local pos = {x = fx0 + 3 + i * 5 + 0.5, y = sy + 1,
					z = fz0 + 2 + 0.5}
				core.add_entity(pos, aname)
			end
		end
	end)

	-- Full Showcase World campus: extra benches, beacons, crates & perimeter spawns.
	if include_cities then
		-- Crafting + settlement gear on the plaza, once blocks land.
		core.after(0.55, function()
			if core.registered_nodes["craftler_rpg:tech_bench"] then
				core.set_node({x = fx1 - 8, y = sy + 1, z = fz0 + 3},
					{name = "craftler_rpg:tech_bench"})
			end
			if core.registered_nodes["craftler_settlements:beacon"] then
				core.set_node({x = fx0 + 5, y = sy + 1, z = fz1 - 4},
					{name = "craftler_settlements:beacon"})
			end
		end)

		-- Loot crates on the outer ring around the campus.
		core.after(0.6, function()
			if core.registered_nodes["craftler_rpg:loot_crate"] then
				for _, off in ipairs({{fx0 - 6, tz}, {fx1 + 6, tz},
						{tx, fz1 + 6}}) do
					core.set_node({x = off[1], y = sy + 1, z = off[2]},
						{name = "craftler_rpg:loot_crate"})
				end
			end
		end)

		-- Sample mobs_animal residents and craftler_rpg enemies on the
		-- outer perimeter, just beyond the flattened plaza.
		core.after(0.7, function()
			for _, aname in ipairs({"mobs_animal:cow", "mobs_animal:sheep",
					"mobs_animal:pig"}) do
				if core.registered_entities[aname] then
					local pos = {x = fx0 - 4.5, y = sy + 1, z = tz + 0.5}
					core.add_entity(pos, aname)
				end
			end
			if mobs and mobs.add_mob then
				for _, mname in ipairs({"craftler_rpg:vault_bot",
						"craftler_rpg:stone_guardian"}) do
					if core.registered_entities[mname] then
						mobs:add_mob({x = fx1 + 4.5, y = sy + 1,
							z = tz + 0.5}, {name = mname})
					end
				end
			end
		end)
	end

	if include_cities then
		return true, ("Showcase World campus built at (%d, %d) — plaza "
			.. "+ citadel, observatory, barrow with inhabitants.")
			:format(tx, sy)
	end
	return true, ("Showcase plaza built at (%d, %d) — shrine, bunker, "
		.. "vault + inhabitants spawned."):format(tx, sy)
end

-- Resolve a build spot ~18 blocks in front of the player and hand it to
-- build_showcase. Shared by /showcase and /showcase_all.
local function showcase_near_player(name, include_cities)
	local player = core.get_player_by_name(name)
	if not player then return false, "No player." end

	local p = player:get_pos()
	if not p then return false, "No player position yet." end
	local dir = player:get_look_horizontal() or 0
	-- Probe a point ~18 blocks in front of the player.
	local tx = math.floor(p.x + math.sin(-dir) * 18 + 0.5)
	local tz = math.floor(p.z + math.cos(-dir) * 18 + 0.5)
	return build_showcase({x = tx, y = p.y, z = tz}, include_cities)
end

core.register_chatcommand("showcase", {
	description = "Build a plaza near you with every structure feature for testing.",
	params = "",
	func = function(name)
		return showcase_near_player(name, false)
	end,
})

core.register_chatcommand("showcase_all", {
	description = "Build the full Showcase World campus near you: plaza "
		.. "+ Scrapheap Citadel, Sunken Observatory and Sky Barrow.",
	params = "",
	func = function(name)
		return showcase_near_player(name, true)
	end,
})

-- Optional auto-showcase: when craftler.showcase_mode is enabled, raise the
-- campus once per world for the first joiner (once blocks have settled).
core.register_on_joinplayer(function(player)
	if not core.settings:get_bool("craftler.showcase_mode", false) then
		return
	end
	if storage:get_string("showcase_built") ~= "" then return end
	core.after(1.5, function()
		local p = player:get_pos()
		if not p then return end
		storage:set_string("showcase_built", core.pos_to_string(p))
		build_showcase({x = math.floor(p.x + 0.5), y = p.y,
			z = math.floor(p.z + 0.5)}, true)
	end)
end)

-- Wilderness Shrines: interactive buff nodes & aura API (Milestone M40).
dofile(core.get_modpath(modname) .. "/shrines.lua")

-- Sanctuary Mansion safe zone (Milestone 24).
dofile(core.get_modpath(modname) .. "/sanctuary.lua")

-- Vault traps & locked relic chests (Milestone M42).
local modpath = core.get_modpath(modname)
dofile(modpath .. "/traps.lua")

-- M44: Interactive Vault Terminal Hacking (Fallout) — wires an
-- on_rightclick formspec onto craftler_structures:console.
dofile(modpath .. "/hacking.lua")

-- M48: World Wonders at the Sanctuary Estate (Civ 4) — monumental
-- snap-build wonders with permanent server-wide co-op buffs.
dofile(modpath .. "/wonders.lua")

-- M52: Waystone Fast-Travel Network — craftable linked fast-travel nodes.
dofile(modpath .. "/waystones.lua")