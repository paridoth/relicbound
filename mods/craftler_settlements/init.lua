-- craftler_settlements: procedural wasteland outposts, claimable co-op
-- beacons, village adoption, and base defense for Relicbound.

local BEACON_NODE = "craftler_settlements:beacon"

-- Beacon UI state: player name -> beacon position -----------------------------

local open_beacon_ui = {}

-- Active raider waves keyed by "x,y,z" of the beacon position.
-- Each entry: {pos = ..., trigger = <player name>}.
local active_waves = {}

-- Globalstep debounce timer for wave tracking.
local wave_timer = 0

local function pos_key(pos)
	return ("%d,%d,%d"):format(pos.x, pos.y, pos.z)
end

-- Node -----------------------------------------------------------------------

core.register_node(BEACON_NODE, {
	description = "Co-op Settlement Beacon",
	tiles = {"craftler_beacon.png"},
	light_source = 9,
	groups = {cracky = 2},

	after_place_node = function(pos, placer)
		if not placer or not placer:is_player() then return end
		local meta = core.get_meta(pos)
		local pname = placer:get_player_name()
		meta:set_string("owner", pname)
		meta:set_string("name", pname .. "'s Outpost")
	end,

	on_rightclick = function(pos, node, clicker)
		if not clicker or not clicker:is_player() then return end
		local name = clicker:get_player_name()
		-- Remember which beacon this player is looking at so the button
		-- handlers can act on it.
		open_beacon_ui[name] = pos
		local meta = core.get_meta(pos)
		local owner = meta:get_string("owner")
		if owner == "" then owner = "Unclaimed" end
		local sname = meta:get_string("name")
		if sname == "" then sname = name .. "'s Outpost" end

		local patron = meta:get_string("patron")

		-- Tribute availability (every 120s; free right after adoption).
		local tribute_ready = true
		local last = tonumber(meta:get_string("tribute_time")) or 0
		local wait = 0
		if patron ~= "" and last > 0 then
			wait = 120 - (os.time() - last)
			tribute_ready = wait <= 0
		end

		local form = "size[8,9]"
			.. "label[0.5,0.3;Co-op Settlement Beacon]"
			.. ("label[0.5,1.1;Settlement: %s]"):format(
				core.formspec_escape(sname))
			.. ("label[0.5,1.7;Owner: %s]"):format(
				core.formspec_escape(owner))
			.. ("label[0.5,2.3;Patron: %s]"):format(
				core.formspec_escape(patron ~= "" and patron or "none"))

		if patron == name then
			form = form .. (("button[4.2,2.1;3.6,1;tribute;Collect Patron Tribute (%s)]"):
				format(tribute_ready and "ready"
					or (wait .. "s left")))
		end

		if patron == "" then
			form = form
				.. "button[0.5,3.0;4.0,1;adopt;Adopt Village (Become Patron)]"
		else
			form = form
				.. ("label[0.5,3.2;%s has adopted this village.]"):format(
					core.formspec_escape(patron))
		end

		form = form
			.. "button[0.5,4.5;4.0,1;guard;Assign Companion to Guard]"
			.. "button[0.5,6.0;4.0,1;raid;Trigger Raider Wave]"

		-- Claim button only for the player whose cleared wave is pending.
		if meta:get_string("wave_cleared") == name then
			form = form
				.. "button[4.5,6.0;3.2,1;claim;Claim Defense Reward (+150 XP)]"
		end

		core.show_formspec(name, "craftler_settlements:ui", form)
	end,
})

core.register_on_leaveplayer(function(player)
	open_beacon_ui[player:get_player_name()] = nil
end)

-- Crafting ---------------------------------------------------------------------

core.register_craft({
	output = BEACON_NODE,
	recipe = {
		{"craftler_structures:concrete", "craftler_core:scrap",
			"craftler_structures:concrete"},
		{"craftler_core:scrap", "craftler_structures:glow_core",
			"craftler_core:scrap"},
		{"craftler_structures:concrete", "craftler_core:scrap",
			"craftler_structures:concrete"},
	},
})

-- Helpers ------------------------------------------------------------------------

-- Content id cache (nodes referenced from VoxelManip builds).
local content_ids = {}
local function cid(name)
	local id = content_ids[name]
	if not id then
		id = core.get_content_id(name)
		content_ids[name] = id
	end
	return id
end

-- Find the topmost solid surface y in a column around (x, z), scanning down
-- from `from_y`. Uses a temporary VoxelManip. Returns nil when not found.
local function find_surface_y(x, z, from_y)
	local p1 = {x = x - 2, y = math.max(from_y - 128, -30912), z = z - 2}
	local p2 = {x = x + 2, y = from_y, z = z + 2}
	local vm = VoxelManip()
	local vminp, vmaxp = vm:read_from_map(p1, p2)
	if not vminp then return nil end
	local data = vm:get_data()
	local area = VoxelArea:new({MinEdge = vminp, MaxEdge = vmaxp})
	local air = cid("air")
	local ign = cid("ignore")
	for y = math.min(vmaxp.y, from_y), vminp.y, -1 do
		if area:contains(x, y, z) then
			local here = data[area:index(x, y, z)]
			local above = (y + 1 <= vmaxp.y)
				and data[area:index(x, y + 1, z)] or air
			if here ~= air and here ~= ign and above == air then
				return y
			end
		end
	end
	return nil
end

-- Settlement defense actions ------------------------------------------------------

local function assign_companion(player_name, beacon_pos)
	local assigned = {}
	for _, obj in ipairs(core.get_objects_inside_radius(beacon_pos, 20)) do
		local ent = obj:get_luaentity()
		if ent and ent.persona and ent.object then
			local is_owned = (ent.following == player_name)
				or (ent._guard_for == player_name)
			if is_owned then
				ent.guard_pos = vector.new(beacon_pos)
				ent.following = nil
				assigned[#assigned + 1] = ent.persona.name or "companion"
			end
		end
	end
	if #assigned > 0 then
		core.chat_send_player(player_name, ("Assigned %s to guard the outpost.")
			:format(table.concat(assigned, ", ")))
	else
		core.chat_send_player(player_name,
			"No companions nearby to assign as guards (they must follow you).")
	end
end

-- Village adoption: become the settlement's Hero Patron.
local function adopt_village(player_name, beacon_pos)
	local meta = core.get_meta(beacon_pos)
	if meta:get_string("patron") ~= "" then return false end
	meta:set_string("patron", player_name)
	-- Tribute is claimable immediately on adoption.
	meta:set_string("tribute_time", tostring(os.time() - 120))

	local sname = meta:get_string("name")
	if sname == "" then sname = player_name .. "'s Outpost" end
	core.chat_send_all(("%s adopts %s as their Hero Patron!")
		:format(sname, player_name))

	-- +10 faction reputation with every world power, if factions are loaded.
	if craftler_lore and craftler_factions then
		local world = craftler_lore.get_world()
		for _, fac in ipairs(world.factions or {}) do
			craftler_factions.add_rep(player_name, fac.id, 10)
		end
	end
	return true
end

-- Patron tribute: every 120s (or immediately after adoption).
local function collect_tribute(player_name, beacon_pos)
	local player = core.get_player_by_name(player_name)
	if not player then return false end
	local meta = core.get_meta(beacon_pos)
	if meta:get_string("patron") ~= player_name then return false end
	local last = tonumber(meta:get_string("tribute_time")) or 0
	if os.time() - last < 120 then return false end
	meta:set_string("tribute_time", tostring(os.time()))

	local inv = player:get_inventory()
	inv:add_item("main", "craftler_core:scrap 4")
	if core.registered_items["craftler_rpg:stimpak"] then
		inv:add_item("main", "craftler_rpg:stimpak 1")
	end
	inv:add_item("main", "craftler_structures:stone_brick 8")
	return true
end

-- Claim the defense reward for a just-cleared wave.
local function claim_defense_reward(player_name, beacon_pos)
	local meta = core.get_meta(beacon_pos)
	if meta:get_string("wave_cleared") ~= player_name then return false end
	meta:set_string("wave_cleared", "")
	meta:set_int("defenses_won", meta:get_int("defenses_won") + 1)

	if craftler_rpg and craftler_rpg.add_xp then
		craftler_rpg.add_xp(player_name, 150)
	end
	local sname = meta:get_string("name")
	if sname == "" then sname = "Outpost" end
	core.chat_send_all(("%s is hailed as Protector of %s! (+150 XP)")
		:format(player_name, sname))
	return true
end

local function trigger_raider_wave(player_name, beacon_pos)
	local spawned = 0
	for _ = 1, 3 do
		local ang = math.random() * 2 * math.pi
		local rx = math.floor(beacon_pos.x + math.cos(ang) * 16 + 0.5)
		local rz = math.floor(beacon_pos.z + math.sin(ang) * 16 + 0.5)
		local sy = find_surface_y(rx, rz, beacon_pos.y + 8)
			or (beacon_pos.y - 1)
		local pos = {x = rx + 0.5, y = sy + 1, z = rz + 0.5}
		if core.registered_entities["craftler_rpg:wasteland_raider"] then
			core.add_entity(pos, "craftler_rpg:wasteland_raider")
			spawned = spawned + 1
		end
	end
	if spawned > 0 then
		active_waves[pos_key(beacon_pos)] = {
			pos = beacon_pos,
			trigger = player_name,
		}
	end
	core.chat_send_all(("Raider wave incoming! (%s's beacon is under attack)")
		:format(player_name))
	return spawned
end

-- Watch active waves; when every raider around a beacon is gone, mark the
-- wave cleared for whoever triggered it (they claim the reward).
core.register_globalstep(function(dtime)
	wave_timer = wave_timer + dtime
	if wave_timer < 2 then return end
	wave_timer = 0

	for key, wave in pairs(active_waves) do
		local raiders = 0
		for _, obj in ipairs(core.get_objects_inside_radius(wave.pos, 32)) do
			local ent = obj:get_luaentity()
			if ent and ent.name == "craftler_rpg:wasteland_raider" then
				raiders = raiders + 1
			end
		end
		if raiders == 0 then
			local meta = core.get_meta(wave.pos)
			meta:set_string("wave_cleared", wave.trigger or "")
			local sname = meta:get_string("name")
			if sname == "" then sname = "Outpost" end
			core.chat_send_all(("The raider wave at %s has been beaten back!")
				:format(sname))
			if wave.trigger and wave.trigger ~= ""
					and core.get_player_by_name(wave.trigger) then
				core.chat_send_player(wave.trigger,
					"Wave cleared! Claim your defense reward at the settlement beacon.")
			end
			active_waves[key] = nil
		end
	end
end)

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_settlements:ui" then return end
	local name = player:get_player_name()
	local pos = open_beacon_ui[name]
	if not pos then return end
	if fields.guard then
		assign_companion(name, pos)
	elseif fields.raid then
		trigger_raider_wave(name, pos)
	elseif fields.adopt then
		if adopt_village(name, pos) then
			core.show_formspec(name, "craftler_settlements:ui",
				"size[8,9]label[0.5,0.3;Co-op Settlement Beacon]"
				.. "label[0.5,2.5;You are now the village's Hero Patron!]")
		end
	elseif fields.tribute then
		if collect_tribute(name, pos) then
			core.chat_send_player(name, "Patron tribute collected!")
		else
			core.chat_send_player(name, "Tribute not ready yet (every 120s).")
		end
	elseif fields.claim then
		claim_defense_reward(name, pos)
	end
end)

-- Procedural outposts -----------------------------------------------------------------

-- Build one small wooden/concrete hut around `base` (ground block under the
-- floor). Returns nothing; operates on the vm data buffer via closure-free
-- local helpers below.
local function build_hut(ctx, base)
	local wood = cid("craftler_core:wood")
	local concrete = cid("craftler_structures:concrete")
	local air_id = cid("air")

	local ox, oz, y0 = base.x, base.z, base.y + 1

	-- Concrete foundation, wooden walls (5x5, three courses), wooden roof.
	for x = -2, 2 do
		for z = -2, 2 do
			ctx.data[ctx.area:index(ox + x, base.y, oz + z)] = concrete
		end
	end
	for y = 0, 2 do
		for x = -2, 2 do
			for z = -2, 2 do
				local edge = (x == -2 or x == 2 or z == -2 or z == 2)
				ctx.data[ctx.area:index(ox + x, y0 + y, oz + z)] =
					edge and wood or air_id
			end
		end
	end
	for x = -2, 2 do
		for z = -2, 2 do
			ctx.data[ctx.area:index(ox + x, y0 + 3, oz + z)] = wood
		end
	end

	-- Doorway on the -z face.
	ctx.data[ctx.area:index(ox, y0, oz - 2)] = air_id
	ctx.data[ctx.area:index(ox, y0 + 1, oz - 2)] = air_id
end

local function inside_area(ctx, pos)
	return ctx.area:contains(pos.x, pos.y, pos.z)
end

local generate_outpost

-- Generate a full wasteland outpost at `pos` (the ground block under the
-- settlement center). Flattens a 19x19 platform, builds two huts plus the
-- central beacon and a loot crate, then seeds inhabitants. When `existing_ctx`
-- is passed (from register_on_generated), writes directly into the mapgen VM.
generate_outpost = function(pos, existing_ctx)
	local ctx = existing_ctx
	local vm
	if not ctx then
		local p1 = {x = pos.x - 32, y = math.max(pos.y - 64, -30912), z = pos.z - 32}
		local p2 = {x = pos.x + 32, y = pos.y + 48, z = pos.z + 32}
		vm = VoxelManip()
		local vminp, vmaxp = vm:read_from_map(p1, p2)
		if not vminp then return false end
		ctx = {
			vm = vm,
			minp = vminp,
			maxp = vmaxp,
			data = vm:get_data(),
			area = VoxelArea:new({MinEdge = vminp, MaxEdge = vmaxp}),
		}
	else
		vm = ctx.vm
	end
	local cobble = cid("craftler_core:cobble")
	local dirt = cid("craftler_core:dirt")
	local air_id = cid("air")

	-- Flatten a 19x19 platform: cobble surface over a dirt sub-base, cleared
	-- to air above.
	for x = pos.x - 9, pos.x + 9 do
		for z = pos.z - 9, pos.z + 9 do
			if inside_area(ctx, {x = x, y = pos.y, z = z}) then
				for y = math.max(ctx.minp.y, pos.y - 3), pos.y - 1 do
					if inside_area(ctx, {x = x, y = y, z = z}) then
						ctx.data[ctx.area:index(x, y, z)] = dirt
					end
				end
				ctx.data[ctx.area:index(x, pos.y, z)] = cobble
				for y = pos.y + 1, math.min(pos.y + 8, ctx.maxp.y) do
					ctx.data[ctx.area:index(x, y, z)] = air_id
				end
			end
		end
	end

	-- Two small huts flanking the settlement center.
	if inside_area(ctx, {x = pos.x - 8, y = pos.y + 4, z = pos.z - 7})
			and inside_area(ctx, {x = pos.x + 7, y = pos.y, z = pos.z + 8}) then
		build_hut(ctx, {x = pos.x - 6, y = pos.y, z = pos.z - 5})
		build_hut(ctx, {x = pos.x + 5, y = pos.y, z = pos.z + 6})
	end

	vm:set_data(ctx.data)
	vm:calc_lighting()
	if existing_ctx then
		vm:write_to_map()
	else
		vm:write_to_map(true)
	end

	-- Beacon at the center of the platform (via set_node so meta works),
	-- then inhabitants and a loot crate shortly after.
	core.after(0.1, function()
		local bpos = {x = pos.x, y = pos.y + 1, z = pos.z}
		core.set_node(bpos, {name = BEACON_NODE})
		local meta = core.get_meta(bpos)
		meta:set_string("owner", "Settlers")
		meta:set_string("name", "Wasteland Outpost")

		if core.registered_nodes["craftler_rpg:loot_crate"] then
			core.set_node({x = pos.x + 2, y = pos.y + 1, z = pos.z},
				{name = "craftler_rpg:loot_crate", param2 = math.random(1, 3)})
		end

		if core.registered_entities["craftler_npc:villager"] then
			core.add_entity({x = pos.x - 6 + 0.5, y = pos.y + 2, z = pos.z - 5 + 0.5},
				"craftler_npc:villager") -- luacheck: ignore
			core.add_entity({x = pos.x + 5 + 0.5, y = pos.y + 2, z = pos.z + 6 + 0.5},
				"craftler_npc:villager") -- luacheck: ignore
		end
	end)

	return true
end

-- Mapgen hook ---------------------------------------------------------------

local OUTPOST_CHANCE = 12

core.register_on_generated(function(minp, maxp, blockseed)
	if maxp.y < 2 or minp.y > 35 then return end
	local rng = PseudoRandom(blockseed + 7)
	if rng:next(1, OUTPOST_CHANCE) ~= 1 then return end

	-- Don't overwrite the Sanctuary Estate around (0, 0).
	local cx = math.floor((minp.x + maxp.x) / 2)
	local cz = math.floor((minp.z + maxp.z) / 2)
	if math.abs(cx) < 52 and math.abs(cz) < 52 then return end

	local vm, emin, emax = core.get_mapgen_object("voxelmanip")
	if not vm then return end
	local data = vm:get_data()
	local area = VoxelArea:new({MinEdge = emin, MaxEdge = emax})

	-- Only build outposts on gentle surface levels in [2, 30].
	local air_id = cid("air")
	local sy = nil
	for y = emax.y, emin.y, -1 do
		local here = data[area:index(cx, y, cz)]
		local above = (y + 1 <= emax.y) and data[area:index(cx, y + 1, cz)] or air_id
		if here ~= air_id and above == air_id then
			sy = y
			break
		end
	end
	if not sy or sy < 2 or sy > 30 then return end

	generate_outpost({x = cx, y = sy, z = cz}, {
		vm = vm, minp = emin, maxp = emax, data = data, area = area,
	})
end)

-- Chat command -------------------------------------------------------------------

core.register_chatcommand("spawn_outpost", {
	description = "Spawn a wasteland outpost near you.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local p = player:get_pos()
		local dir = player:get_look_horizontal() or 0
		local tx = math.floor(p.x + math.sin(-dir) * 16 + 0.5)
		local tz = math.floor(p.z + math.cos(-dir) * 16 + 0.5)
		local sy = find_surface_y(tx, tz, math.floor(p.y) + 8)
			or math.floor(p.y)
		if not generate_outpost({x = tx, y = sy, z = tz}) then
			return false, "No map around you to build on."
		end
		return true, ("Outpost raised at (%d, %d)."):format(tx, sy)
	end,
})

core.log("action", "craftler_settlements loaded")