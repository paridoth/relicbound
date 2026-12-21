-- craftler_tycoon: Sanctuary workshop tycoon (upgradeable passive scrap
-- extractors) plus courtyard obby / speed-run trials with checkpoints,
-- bounce pads, speed ramps, timed finish rewards, and a /spawn_obby course
-- generator.

craftler_tycoon = {}
local tycoon = craftler_tycoon

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)

local SCRAP = "craftler_core:scrap"
local MAX_TIER = 5

local function now_seconds()
	if core.get_us_time then
		return core.get_us_time() / 1e6
	end
	return os.time()
end

local function extractor_meta(pos, node)
	if core.get_meta then
		local m = core.get_meta(pos)
		if m then return m end
	end
	return node and node.metadata or nil
end

local open_extractor_ui = {} -- player name -> extractor pos

-- ---------------------------------------------------------------------------
-- Workshop Tycoon Extractor
-- ---------------------------------------------------------------------------

--- Passive scrap per second by tier (faster at higher tiers).
local TIER_RATE = {[1] = 0.02, [2] = 0.05, [3] = 0.1, [4] = 0.18, [5] = 0.3}

---Upgrade cost (scrap) for the given tier -> next tier.
local function upgrade_cost(tier)
	return (tier + 1) * 6
end

function tycoon.extractor_formspec(meta)
	local tier = math.max(1, meta:get_int("tier"))
	local stored_scrap = meta:get_int("stored_scrap")
	local stored_item = meta:get_string("stored_item")
	local stored_count = meta:get_int("stored_count")
	return ("size[7,5.6]"
		.. "label[0.3,0.3;Workshop Tycoon Extractor — Tier %d/%d]\n"
		.. "label[0.3,1.0;Stored output: %d scrap%s]\n"
		.. "button[0.4,1.8;3,0.9;collect;Collect Output]\n"
		.. "button[3.6,1.8;3,0.9;upgrade;Upgrade Tier (%d scrap)]\n")
		:format(tier, MAX_TIER, stored_scrap,
			stored_count > 0 and (" + " .. stored_count .. " " .. stored_item) or "",
			tier >= MAX_TIER and 0 or upgrade_cost(tier))
end

local function handle_extractor_fields(pos, meta, fields, clicker)
	if not fields or not meta or not clicker then return end
	if fields.upgrade then
		local tier = math.max(1, meta:get_int("tier"))
		if tier >= MAX_TIER then
			core.chat_send_player(clicker:get_player_name(),
				"Extractor is already at max tier.")
			return
		end
		local cost = upgrade_cost(tier)
		local inv = clicker.get_inventory and clicker:get_inventory()
		if not inv or not inv.contains_item
				or not inv:contains_item("main", SCRAP .. " " .. cost) then
			core.chat_send_player(clicker:get_player_name(),
				("Upgrade costs %d scrap."):format(cost))
			return
		end
		inv:remove_item("main", SCRAP .. " " .. cost)
		meta:set_int("tier", tier + 1)
		core.chat_send_player(clicker:get_player_name(),
			("Extractor upgraded to Tier %d!"):format(tier + 1))
		core.show_formspec(clicker:get_player_name(),
			"craftler_tycoon:extractor",
			tycoon.extractor_formspec(meta))
		return
	end

	if fields.collect then
		local inv = clicker.get_inventory and clicker:get_inventory()
		local scrap = meta:get_int("stored_scrap")
		local item = meta:get_string("stored_item")
		local count = meta:get_int("stored_count")
		if inv and (scrap > 0 or count > 0) then
			if scrap > 0 then
				inv:add_item("main", {name = SCRAP, count = scrap})
			end
			if count > 0 and item ~= "" then
				inv:add_item("main", {name = item, count = count})
			end
		end
		meta:set_int("stored_scrap", 0)
		meta:set_int("stored_count", 0)
		meta:set_string("stored_item", "")
		core.chat_send_player(clicker:get_player_name(),
			"Collected the extractor's stored output.")
		core.show_formspec(clicker:get_player_name(),
			"craftler_tycoon:extractor",
			tycoon.extractor_formspec(meta))
		return
	end
end

core.register_node("craftler_tycoon:extractor", {
	description = "Workshop Tycoon Extractor",
	tiles = {"tycoon_extractor.png"},
	light_source = 4,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
	on_construct = function(pos)
		tycoon.track_extractor(pos)
	end,
	on_rightclick = function(pos, _, clicker)
		if not clicker or not clicker.get_player_name then return end
		local node = core.get_node_or_nil(pos)
		if not node or node.name ~= "craftler_tycoon:extractor" then return end
		local meta = extractor_meta(pos, node)
		if not meta then return end
		local pname = clicker:get_player_name()
		open_extractor_ui[pname] = {x = pos.x, y = pos.y, z = pos.z}
		tycoon.track_extractor(pos)
		core.show_formspec(pname,
			"craftler_tycoon:extractor",
			tycoon.extractor_formspec(meta))
	end,
	on_receive_fields = function(pos, _, fields, clicker)
		if not fields then return end
		local node = core.get_node_or_nil(pos)
		if not node or node.name ~= "craftler_tycoon:extractor" then return end
		handle_extractor_fields(pos, extractor_meta(pos, node), fields, clicker)
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_tycoon:extractor" then return end
	local pname = player:get_player_name()
	local pos = open_extractor_ui[pname]
	if not pos then return end
	if fields.quit then
		open_extractor_ui[pname] = nil
		return
	end
	local node = core.get_node_or_nil(pos)
	if not node or node.name ~= "craftler_tycoon:extractor" then return end
	handle_extractor_fields(pos, extractor_meta(pos, node), fields, player)
end)

core.register_on_leaveplayer(function(player)
	open_extractor_ui[player:get_player_name()] = nil
end)

core.register_craft({
	output = "craftler_tycoon:extractor",
	recipe = {
		{"craftler_structures:rusted_metal", "craftler_core:scrap",
			"craftler_structures:rusted_metal"},
		{"craftler_core:scrap", "craftler_structures:glow_core",
			"craftler_core:scrap"},
		{"craftler_structures:concrete", "craftler_structures:concrete",
			"craftler_structures:concrete"},
	},
})

-- Auto-track extractors placed via VoxelManip (e.g. Sanctuary Estate) or reloaded chunks.
core.register_abm({
	label = "craftler_tycoon:track_extractors",
	nodenames = {"craftler_tycoon:extractor"},
	interval = 10,
	chance = 1,
	action = function(pos)
		tycoon.track_extractor(pos)
	end,
})

--- Passive output tick: called every EXTRACTOR_TICK seconds for each nearby
-- extractor via the throttled globalstep below (scan radius keeps it cheap).
local EXTRACTOR_TICK = 10

function tycoon.tick_extractor(pos)
	local node = core.get_node_or_nil(pos)
	if not node or node.name ~= "craftler_tycoon:extractor" then return end
	local meta = extractor_meta(pos, node)
	if not meta then return end
	local tier = math.max(1, meta:get_int("tier"))
	-- Tech perk: Overclocked Extractors gives all extractors a 1.5x output.
	local rate_mult = tycoon.has_tech and tycoon.has_tech("overclocked_extractors")
		and 1.5 or 1.0
	meta:set_int("stored_scrap",
		meta:get_int("stored_scrap") + math.floor(
			EXTRACTOR_TICK * (TIER_RATE[tier] or 0.02) * rate_mult + math.random()))
	-- Every 6th tick a higher tier sometimes banks a bonus item.
	meta:set_int("gen_count", meta:get_int("gen_count") + 1)
	if meta:get_int("gen_count") % 6 == 0 and tier >= 3 then
		meta:set_string("stored_item", "craftler_rpg:stimpak")
		meta:set_int("stored_count", 1)
	end
end

-- Track extractors registered near players so the globalstep can tick them.
local tracked_extractors = {} -- keyed by "x,y,z"
tycoon.tracked_extractors = tracked_extractors

function tycoon.track_extractor(pos)
	tracked_extractors[pos.x .. "," .. pos.y .. "," .. pos.z] = {
		x = pos.x, y = pos.y, z = pos.z,
	}
end

-- ---------------------------------------------------------------------------
-- Obby / Speed-Run nodes
-- ---------------------------------------------------------------------------

local OBBY_NODES = {
	checkpoint = "craftler_tycoon:obby_checkpoint",
	jump = "craftler_tycoon:obby_jump",
	speed = "craftler_tycoon:obby_speed",
	finish = "craftler_tycoon:obby_finish",
}

core.register_node("craftler_tycoon:obby_checkpoint", {
	description = "Obby Checkpoint",
	tiles = {"obby_checkpoint.png"},
	groups = {oddly_breakable_by_hand = 2},
	-- Checkpoint saving happens in the throttled globalstep below.
})

core.register_node("craftler_tycoon:obby_jump", {
	description = "Obby Bounce Pad",
	tiles = {"obby_jump.png"},
	groups = {bouncy = 1, oddly_breakable_by_hand = 2},
})

core.register_node("craftler_tycoon:obby_speed", {
	description = "Obby Speed Ramp",
	tiles = {"obby_speed.png"},
	groups = {oddly_breakable_by_hand = 2},
})

core.register_node("craftler_tycoon:obby_finish", {
	description = "Obby Finish Line",
	tiles = {"obby_finish.png"},
	groups = {oddly_breakable_by_hand = 2},
})

-- Throttled globalstep: obby pad reactions + extractor ticks -----------------

local STEP_INTERVAL = 0.5
local elapsed = 0
local extractor_elapsed = 0

local function on_node_below(player, name)
	if not player.get_pos then return false end
	local pos = player:get_pos()
	if not pos then return false end
	local here = core.get_node_or_nil({
		x = math.floor(pos.x + 0.5), y = math.floor(pos.y + 0.2), z = math.floor(pos.z + 0.5),
	})
	if here and here.name == name then return true end
	local below = core.get_node_or_nil({
		x = math.floor(pos.x + 0.5), y = math.floor(pos.y) - 1, z = math.floor(pos.z + 0.5),
	})
	return below ~= nil and below.name == name
end

local function handle_obby(globalstep_player, now)
	local name = globalstep_player:get_player_name()
	local meta = globalstep_player:get_meta()
	if not meta then return end

	-- Checkpoint: save respawn position + start the run timer.
	if on_node_below(globalstep_player, OBBY_NODES.checkpoint) then
		meta:set_string("obby_checkpoint", core.serialize({
			x = globalstep_player:get_pos().x,
			y = globalstep_player:get_pos().y,
			z = globalstep_player:get_pos().z,
		}))
		if meta:get_int("obby_run_start") == 0 then
			meta:set_int("obby_run_start", math.floor(now))
		end
	end

	-- Bounce pad: launch the player upward.
	if on_node_below(globalstep_player, OBBY_NODES.jump) then
		local vel = globalstep_player:get_velocity() or {x = 0, y = 0, z = 0}
		if (vel.y or 0) < 6 then
			globalstep_player:set_velocity({x = vel.x, y = 12, z = vel.z})
		end
	end

	-- Speed ramp: boost physics_override speed up to 2.5x for 6 seconds.
	if on_node_below(globalstep_player, OBBY_NODES.speed) then
		meta:set_int("obby_boost_until", math.floor(now + 6))
	end
	local boost_until = meta:get_int("obby_boost_until")
	if boost_until > 0 then
		if now <= boost_until then
			globalstep_player:set_physics_override({speed = 2.5, jump = 1.2})
		else
			meta:set_int("obby_boost_until", 0)
			globalstep_player:set_physics_override({speed = 1.0, jump = 1.0})
		end
	end

	-- Checkpoint fall-recovery: if an active obby runner falls >8 blocks below
	-- their saved checkpoint, warp them back onto the checkpoint pad!
	if meta:get_int("obby_run_start") > 0 and globalstep_player.get_pos then
		local raw_cp = meta:get_string("obby_checkpoint")
		if raw_cp and raw_cp ~= "" then
			local ok, cp = pcall(core.deserialize, raw_cp)
			local ppos = globalstep_player:get_pos()
			if ok and type(cp) == "table" and ppos and ppos.y < (cp.y - 8) then
				globalstep_player:set_pos({x = cp.x, y = cp.y + 0.5, z = cp.z})
				core.chat_send_player(name, "Returned to your last Obby Checkpoint!")
			end
		end
	end

	-- Finish: award +60 XP and 5 scrap (90s cooldown), print the run time.
	if on_node_below(globalstep_player, OBBY_NODES.finish) then
		local last = meta:get_int("obby_finish_at")
		if now - last >= 90 then
			meta:set_int("obby_finish_at", math.floor(now))
			local start = meta:get_int("obby_run_start")
			local elapsed_run = start > 0 and (math.floor(now) - start) or nil
			if craftler_rpg and craftler_rpg.add_xp then
				craftler_rpg.add_xp(name, 60)
			end
			local inv = globalstep_player.get_inventory
				and globalstep_player:get_inventory()
			if inv then inv:add_item("main", {name = SCRAP, count = 5}) end
			core.chat_send_player(name, elapsed_run
				 and ("Obby complete in %ds! +60 XP, +5 scrap.")
					:format(elapsed_run)
				or "Obby complete! +60 XP, +5 scrap.")
			meta:set_int("obby_run_start", 0)
		end
	end
end

core.register_globalstep(function(dtime)
	elapsed = elapsed + dtime
	extractor_elapsed = extractor_elapsed + dtime
	if elapsed < STEP_INTERVAL then return end
	local now = now_seconds()
	elapsed = 0

	for _, player in ipairs(core.get_connected_players()) do
		handle_obby(player, now)
	end

	-- Tick extractors around players every EXTRACTOR_TICK seconds.
	if extractor_elapsed >= EXTRACTOR_TICK then
		extractor_elapsed = 0
		for key, pos in pairs(tracked_extractors) do
			local node = core.get_node_or_nil(pos)
			if node and node.name ~= "craftler_tycoon:extractor"
					and node.name ~= "ignore" then
				tracked_extractors[key] = nil
			else
				local near = false
				for _, player in ipairs(core.get_connected_players()) do
					local ppos = player.get_pos and player:get_pos()
					if ppos and vector.distance(pos, ppos) <= 40 then
						near = true
						break
					end
				end
				if near then tycoon.tick_extractor(pos) end
			end
		end
	end
end)

-- ---------------------------------------------------------------------------
-- /spawn_obby — build a 14-platform sky obby & speed-run near the player
-- ---------------------------------------------------------------------------

local function place(pos, name)
	pcall(function() core.set_node(pos, {name = name}) end)
end

function tycoon.build_obby(origin)
	local base = {x = math.floor(origin.x), y = math.floor(origin.y), z = math.floor(origin.z)}
	-- 14 floating platforms heading +x, alternating jump pads and ramps.
	local layout = {
		{dx = 0, dy = 0, node = "stone"},          -- launch pad
		{dx = 3, dy = 0},                          -- plain
		{dx = 6, dy = 1, pad = OBBY_NODES.jump},
		{dx = 9, dy = 2},
		{dx = 12, dy = 2, pad = OBBY_NODES.speed},
		{dx = 15, dy = 3},
		{dx = 18, dy = 3, pad = OBBY_NODES.checkpoint}, -- mid checkpoint island
		{dx = 21, dy = 4},
		{dx = 24, dy = 4, pad = OBBY_NODES.jump},
		{dx = 27, dy = 5},
		{dx = 30, dy = 5, pad = OBBY_NODES.speed},
		{dx = 33, dy = 6},
		{dx = 36, dy = 6},
		{dx = 39, dy = 6, pad = OBBY_NODES.finish},     -- finish platform
	}
	for i, step in ipairs(layout) do
		local px = base.x + (step.dx or (i - 1) * 3)
		local py = base.y + (step.dy or 0)
		place({x = px, y = py, z = base.z}, "craftler_structures:stone_brick")
		if step.pad then
			place({x = px, y = py + 1, z = base.z}, step.pad)
		end
	end
	return {x = base.x + 39, y = base.y + 7, z = base.z}
end

core.register_chatcommand("spawn_obby", {
	description = "Build a 14-platform sky obby & speed-run course near you.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local pos = player:get_pos()
		if not pos then return false, "Could not locate you." end
		tycoon.build_obby({x = pos.x + 6, y = math.max(pos.y, 1) - 1, z = pos.z})
		core.chat_send_player(name,
			"Sky Obby raised! Reach the finish line for +60 XP and 5 scrap.")
		return true, "Obby built."
	end,
})

tycoon.upgrade_cost = upgrade_cost
tycoon.OBBY_NODES = OBBY_NODES

-- Sanctuary Research Lab & Tech Tree (M46).
dofile(modpath .. "/research.lua")