-- craftler_structures: procedural above-ground and underground structures.

local modname = core.get_current_modname()
local Structures = dofile(core.get_modpath(modname) .. "/generator.lua")

core.log("action", "craftler_structures loaded from "
	.. core.get_modpath(modname))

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

-- Mapgen ---------------------------------------------------------------------

-- Roughly one above-ground structure per six surface chunks; vaults are
-- rarer still.
local SURFACE_CHANCE = 6
local VAULT_CHANCE = 10

core.register_on_generated(function(minp, maxp, blockseed)
	local vm, emin, emax = core.get_mapgen_object("voxelmanip")
	if not vm then return end
	local data = vm:get_data()
	local ctx = Structures.wrap(vm, emin, emax, data)
	local rng = Structures.make_rng(PseudoRandom(blockseed))

	-- Above-ground structures: only where the surface sits in [2, 35].
	local cx = math.floor((minp.x + maxp.x) / 2)
	local cz = math.floor((minp.z + maxp.z) / 2)
	local sy = Structures.surface_y(ctx, cx, cz)

	if sy and sy >= 2 and sy <= 35 and rng(1, SURFACE_CHANCE) == 1 then
		-- Keep footprints inside the chunk.
		local px = math.min(math.max(cx, minp.x + 6), maxp.x - 6)
		local pz = math.min(math.max(cz, minp.z + 6), maxp.z - 6)
		local pos = {x = px, y = sy, z = pz}

		if rng(1, 2) == 1 then
			Structures.face_shrine(ctx, pos, rng)
			core.log("action", ("craftler_structures: face shrine at %s")
				:format(core.pos_to_string(pos)))
		else
			Structures.spawn_inhabitants(Structures.bunker(ctx, pos, rng))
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