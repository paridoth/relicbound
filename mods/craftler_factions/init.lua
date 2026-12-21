-- craftler_factions: faction diplomacy and reputation for Relicbound
-- Tracks per-player reputation (-100..100) with each world faction,
-- simulates inter-faction diplomacy over time (persisted in mod storage),
-- shares rep gains/losses with nearby co-op allies, hunts bounty patrols
-- after deeply hostile players, and adds an sfinv diplomacy page.

craftler_factions = {}

local META_PREFIX = "rep_"
local fstorage = core.get_mod_storage()

local DIPLO_INTERVAL = 180   -- seconds between simulated diplomacy turns
local BOUNTY_INTERVAL = 90   -- seconds between bounty-patrol checks
local GIFT_REP_DELTA = 15    -- reputation granted per scrap gift
local GIFT_SCRAP_COST = 5    -- scrap consumed per gift

-- Re-entrancy guard so ally rep-sharing does not recurse indefinitely.
local sharing = {}

-- ---------------------------------------------------------------------------
-- Reputation API
-- ---------------------------------------------------------------------------

---Returns the player's reputation with a faction (-100..100, default 0).
function craftler_factions.get_rep(player_name, faction_id)
	local player = core.get_player_by_name(player_name)
	if not player then return 0 end
	return player:get_meta():get_int(META_PREFIX .. faction_id)
end

---Adjusts the player's reputation with a faction. Clamps to [-100, 100]
---and returns the new reputation value. Half of the delta is also shared
---with nearby co-op allies (when craftler_core's coop helpers are loaded).
function craftler_factions.add_rep(player_name, faction_id, delta)
	local player = core.get_player_by_name(player_name)
	if not player then return nil end
	local meta = player:get_meta()
	local rep = meta:get_int(META_PREFIX .. faction_id) + (delta or 0)
	if rep < -100 then rep = -100 end
	if rep > 100 then rep = 100 end
	meta:set_int(META_PREFIX .. faction_id, rep)

	-- Share a portion of the change with nearby co-op allies. The `sharing`
	-- guard prevents infinite recursion when allies are near each other.
	if delta and delta ~= 0 and not sharing[player_name]
			and type(craftler_core) == "table"
			and craftler_core.get_coop_allies then
		sharing[player_name] = true
		local share = math.floor(delta * 0.5)
		if share ~= 0 then
			for _, ally in ipairs(craftler_core.get_coop_allies(player_name)) do
				craftler_factions.add_rep(ally:get_player_name(), faction_id, share)
			end
		end
		sharing[player_name] = nil
	end

	return rep
end

-- Seed new players' starting reputation from each faction's narrative archetype.
core.register_on_newplayer(function(player)
	if not player or not craftler_lore or not craftler_lore.get_world then return end
	local meta = player:get_meta()
	if meta:get_int("factions_seeded") == 1 then return end
	meta:set_int("factions_seeded", 1)
	local world = craftler_lore.get_world()
	for _, fac in ipairs(world.factions or {}) do
		local disp = tonumber(fac.starting_disposition) or 0
		if disp ~= 0 then
			meta:set_int(META_PREFIX .. fac.id, disp)
		end
	end
end)

---Maps a reputation score to a diplomatic stance.
function craftler_factions.get_stance(rep)
	if rep < -25 then return "Hostile" end
	if rep < 10 then return "Wary" end
	if rep < 50 then return "Friendly" end
	return "Allied"
end

-- ---------------------------------------------------------------------------
-- Inter-faction relations (persisted in mod storage)
-- ---------------------------------------------------------------------------

---Deterministic storage key for an unordered faction pair.
local function rel_key(id_a, id_b)
	if id_a <= id_b then return id_a .. ":" .. id_b end
	return id_b .. ":" .. id_a
end

---Returns the serialized map 'f1:f2' -> relation ('War'|'Neutral'|'Alliance').
function craftler_factions.get_relations()
	local raw = fstorage:get_string("faction_relations")
	if raw and raw ~= "" then
		local ok, data = pcall(core.deserialize, raw)
		if ok and type(data) == "table" then return data end
	end
	return {}
end

function craftler_factions.set_relation(id_a, id_b, state)
	local rel = craftler_factions.get_relations()
	rel[rel_key(id_a, id_b)] = state
	fstorage:set_string("faction_relations", core.serialize(rel))
end

function craftler_factions.get_relation(id_a, id_b)
	return craftler_factions.get_relations()[rel_key(id_a, id_b)] or "Neutral"
end

-- ---------------------------------------------------------------------------
-- Diplomacy simulation
-- ---------------------------------------------------------------------------

---Simulates one turn of inter-faction diplomacy: picks two factions, shifts
---their relation, records a dated chronicle event, and announces it in chat.
function craftler_factions.simulate_turn()
	local world = craftler_lore.get_world()
	local factions = world.factions or {}
	if #factions < 2 then return end

	local i = math.random(#factions)
	local j = math.random(#factions)
	while j == i do j = math.random(#factions) end
	local fa, fb = factions[i], factions[j]

	local current = craftler_factions.get_relation(fa.id, fb.id)
	local next_state
	if current == "War" then
		next_state = "Neutral"
	elseif current == "Alliance" then
		next_state = "Neutral"
	else
		next_state = (math.random(2) == 1) and "War" or "Alliance"
	end
	craftler_factions.set_relation(fa.id, fb.id, next_state)

	local headline
	if next_state == "War" then
		headline = ("[Diplomacy] %s and %s tear up their treaties — WAR is declared!")
			:format(fa.name, fb.name)
	elseif next_state == "Alliance" then
		headline = ("[Diplomacy] %s and %s sign a sworn pact of alliance!")
			:format(fa.name, fb.name)
	else
		headline = ("[Diplomacy] %s and %s lay down their arms — a neutral peace holds.")
			:format(fa.name, fb.name)
	end

	local ev = {
		year = 200 + #world.events,
		date = os.date("%Y-%m-%d"),
		epoch = "Wasteland Age",
		title = headline,
		text = ("Relations between %s and %s shift to %s."):format(
			fa.name, fb.name, next_state),
	}
	if craftler_lore.append_event and craftler_lore.get_world() ~= world then
		craftler_lore.append_event(ev)
	else
		world.events[#world.events + 1] = ev
		if craftler_lore.append_event then
			-- Persist if backed by mod_storage without duplicating in-place table.
			local check = craftler_lore.get_world()
			if check ~= world then
				craftler_lore.append_event(ev)
			end
		end
	end

	core.chat_send_all(headline)
end

-- Periodic diplomacy turn via globalstep timer ---------------------------------

local diplo_timer = 0.0

core.register_globalstep(function(dtime)
	diplo_timer = diplo_timer + (dtime or 0)
	if diplo_timer >= DIPLO_INTERVAL then
		diplo_timer = 0.0
		craftler_factions.simulate_turn()
	end
end)

core.register_chatcommand("faction_tick", {
	description = "Simulate one diplomacy turn immediately (test hook).",
	func = function(name)
		craftler_factions.simulate_turn()
		return true, "Diplomacy turn simulated."
	end,
})

-- ---------------------------------------------------------------------------
-- Bounty patrols
-- ---------------------------------------------------------------------------

---Every ~90s, hostile players (any faction rep < -25) outside the Sanctuary
---get announced and hounded by a wasteland raider.
local function bounty_patrol_tick()
	if type(craftler_core) ~= "table" then return end
	local world = craftler_lore.get_world()
	for _, player in ipairs(core.get_connected_players()) do
		local name = player:get_player_name()
		if not craftler_core.is_ghost(name) then
			local pos = player.get_pos and player:get_pos()
			if pos and not craftler_core.is_in_sanctuary(pos) then
				for _, fac in ipairs(world.factions or {}) do
					if craftler_factions.get_rep(name, fac.id) < -25 then
						core.chat_send_player(name,
							("A %s bounty patrol has spotted you!"):format(fac.name))
						local angle = math.random() * 2 * math.pi
						local spawn = {
							x = pos.x + math.cos(angle) * 14,
							y = pos.y,
							z = pos.z + math.sin(angle) * 14,
						}
						core.add_entity(spawn, "craftler_rpg:wasteland_raider")
						break -- one patrol is enough per check cycle
					end
				end
			end
		end
	end
end

local bounty_timer = 0.0

core.register_globalstep(function(dtime)
	bounty_timer = bounty_timer + (dtime or 0)
	if bounty_timer >= BOUNTY_INTERVAL then
		bounty_timer = 0.0
		local ok, err = pcall(bounty_patrol_tick)
		if not ok then core.log("warning", "bounty patrol failed: " .. tostring(err)) end
	end
end)

-- ---------------------------------------------------------------------------
-- sfinv page: Diplomacy
-- ---------------------------------------------------------------------------

---Collects the active War/Alliance entries for the formspec header.
local function active_wars_alliances()
	local rel = craftler_factions.get_relations()
	local names = {}
	for _, fac in ipairs(craftler_lore.get_world().factions or {}) do
		names[fac.id] = fac.name
	end
	local lines = {}
	for key, state in pairs(rel) do
		if state == "War" or state == "Alliance" then
			local id_a, id_b = key:match("^([^:]+):(.+)$")
			lines[#lines + 1] = ("⚔ %s ⟷ %s — %s"):format(
				names[id_a] or id_a, names[id_b] or id_b, state)
		end
	end
	return lines
end

---Gift handler: spends scrap for reputation with a faction.
local function gift_faction(player, faction_id)
	local inv = player:get_inventory()
	if not inv or not inv.contains_item or not inv.remove_item then return false end
	local cost_stack = "craftler_core:scrap " .. GIFT_SCRAP_COST
	if not inv:contains_item("main", cost_stack) then
		core.chat_send_player(player:get_player_name(),
			("You need %d Salvaged Scrap to send a diplomatic gift."):format(GIFT_SCRAP_COST))
		return false
	end
	local removed = inv:remove_item("main", cost_stack)
	if removed and (not removed.is_empty or not removed:is_empty()) then
		local new_rep = craftler_factions.add_rep(
			player:get_player_name(), faction_id, GIFT_REP_DELTA)
		core.chat_send_player(player:get_player_name(),
			("Diplomatic gift accepted! Standing is now %d (%s).")
			:format(new_rep or 0, craftler_factions.get_stance(new_rep or 0)))
		return true
	end
	return false
end

sfinv.register_page("craftler_factions:diplomacy", {
	title = "Factions",
	get = function(self, player, context)
		local world = craftler_lore.get_world()
		local player_name = player:get_player_name()

		local lines = {
			"== Active Diplomacy ==",
		}
		local active = active_wars_alliances()
		if #active == 0 then
			lines[#lines + 1] = "No wars or alliances at present."
		else
			for _, line in ipairs(active) do
				lines[#lines + 1] = line
			end
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "== Faction Contacts =="

		local buttons = {}
		for idx, fac in ipairs(world.factions) do
			local rep = craftler_factions.get_rep(player_name, fac.id)
			local stance = craftler_factions.get_stance(rep)
			lines[#lines + 1] = ("[%d] %s — %s"):format(idx, fac.name, fac.ideology)
			lines[#lines + 1] = ("  Leader: %s | Archetype: %s"):format(
				fac.leader, fac.archetype or "faction")
			lines[#lines + 1] = ("  Ethos: %s"):format(fac.ethos)
			lines[#lines + 1] = ("  Your reputation: %d (%s)"):format(rep, stance)

			-- M47: list currently signed treaties with this faction.
			local signed_names = {}
			for _, tid in ipairs(craftler_factions.TREATY_ORDER) do
				if craftler_factions.has_treaty(player_name, fac.id, tid) then
					signed_names[#signed_names + 1] =
						craftler_factions.TREATIES[tid].name
				end
			end
			lines[#lines + 1] = ("  Treaties: %s")
				:format(#signed_names > 0 and table.concat(signed_names, ", ") or "none")
			lines[#lines + 1] = ""

			local y = 0.6 + (idx - 1) * 1.85
			buttons[#buttons + 1] = ("button[5.35,%.2f;2.55,0.85;gift_%s;Gift [%d] (%d Scrap)]")
				:format(y, fac.id, idx, GIFT_SCRAP_COST)
			-- M47: one-click treaty buttons (sign/cancel toggle) per faction.
			for tidx, tid in ipairs(craftler_factions.TREATY_ORDER) do
				local x = 5.35 + (tidx - 1) * 1.32
				local check = craftler_factions.has_treaty(player_name, fac.id, tid)
				buttons[#buttons + 1] = ("button[%.2f,%.2f;1.28,0.75;treaty_%s:%s;%s%s]")
					:format(x, y + 0.92, fac.id, tid,
						check and "✓ " or "", craftler_factions.TREATIES[tid].name)
			end
		end

		local text = table.concat(lines, "\n")
		return sfinv.make_formspec(player, context,
			"textarea[0.25,0.35;5.15,8.0;;Factions;"
			.. core.formspec_escape(text) .. "]"
			.. table.concat(buttons), false)
	end,
	on_player_receive_fields = function(self, player, context, fields)
		for field in pairs(fields or {}) do
			local faction_id = field:match("^gift_(.+)$")
			if faction_id then
				gift_faction(player, faction_id)
				sfinv.set_player_inventory_formspec(player, context)
				return
			end
			-- M47: treaty buttons sign/cancel with one click — no typing.
			local fac_id, tid = field:match("^treaty_([^:]+):([%w_]+)$")
			if fac_id and tid then
				local name = player:get_player_name()
				if craftler_factions.has_treaty(name, fac_id, tid) then
					craftler_factions.cancel_treaty(name, fac_id, tid)
				else
					craftler_factions.sign_treaty(player, fac_id, tid)
				end
				sfinv.set_player_inventory_formspec(player, context)
				return
			end
		end
	end,
})

-- M47: Diplomatic Treaties (treaties.lua dofiled from here so the API is
-- available anywhere craftler_factions is loaded).
dofile(core.get_modpath("craftler_factions") .. "/treaties.lua")

core.log("action", "craftler_factions loaded")