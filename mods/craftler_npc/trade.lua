-- craftler_npc/trade.lua: scrap-powered goods & services sold by NPCs.
-- Loaded via dofile() from init.lua; returns a small Trade module.

local Trade = {}

local CURRENCY = "craftler_core:scrap"
local MEMORY_CAP = 5

-- Player name -> NPC entity reference while that player has the trade
-- formspec open.
local sessions = {}

local esc = core.formspec_escape

-- Base prices (before faction discounts).
local BASE_PRICES = {
	gear = 6,
	pick = 4,
	upgrade = 5,
	tonic = 2,
	reveal = 2,
}

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function add_memory(npc, line)
	if type(npc) ~= "table" then return end
	npc.memory = npc.memory or {}
	table.insert(npc.memory, line)
	while #npc.memory > MEMORY_CAP do
		table.remove(npc.memory, 1)
	end
end

local function count_scrap(player)
	local n = 0
	for _, stack in ipairs(player:get_inventory():get_list("main")) do
		if stack:get_name() == CURRENCY then
			n = n + stack:get_count()
		end
	end
	return n
end

---Removes up to `n` scrap from the player's main inventory. Returns true
---only if the full amount was available (nothing is taken on failure).
local function take_scrap(player, n)
	local inv = player:get_inventory()
	if count_scrap(player) < n then return false end
	local left = n
	for i = 1, inv:get_size("main") do
		if left <= 0 then break end
		local stack = inv:get_stack("main", i)
		if stack:get_name() == CURRENCY then
			local have = stack:get_count()
			local take = math.min(have, left)
			stack:set_count(have - take)
			inv:set_stack("main", i, stack)
			left = left - take
		end
	end
	return left == 0
end

---Price of a service for this player, after the NPC's faction discount.
local function price_for(player_name, persona, key)
	local base = BASE_PRICES[key] or 1
	if craftler_factions and persona.faction_id then
		local rep = craftler_factions.get_rep(player_name, persona.faction_id)
		if rep >= 50 then -- Allied: 35% off
			return math.max(1, math.floor(base * 0.65 + 0.5))
		elseif rep >= 10 then -- Friendly: 20% off
			return math.max(1, math.floor(base * 0.8 + 0.5))
		end
	end
	return base
end

---Returns a refusal line if the player's faction standing is Hostile.
local function hostile_refusal(player_name, persona)
	if craftler_factions and persona.faction_id then
		local rep = craftler_factions.get_rep(player_name, persona.faction_id)
		if rep < -25 then
			return "My faction does not trade with enemies."
		end
	end
	return nil
end

---Nearest craftler_structures node within `range` blocks of the player.
local function find_nearby_structure(player_pos, range)
	local names = {}
	for name in pairs(core.registered_nodes) do
		if name:sub(1, #"craftler_structures:") == "craftler_structures:" then
			names[#names + 1] = name
		end
	end
	if #names == 0 then return nil, nil end
	local found = core.find_nodes_in_area({
		x = player_pos.x - range, y = player_pos.y - 60, z = player_pos.z - range,
	}, {
		x = player_pos.x + range, y = player_pos.y + 30, z = player_pos.z + range,
	}, names)
	if not found or #found == 0 then return nil, nil end
	local best, best_dist
	for _, pos in ipairs(found) do
		local d = vector.distance(player_pos, pos)
		if not best_dist or d < best_dist then
			best, best_dist = pos, d
		end
	end
	return best, best_dist
end

---8-way compass bearing from a delta vector ({x, z} used).
local function compass_bearing(delta)
	local ang = math.atan2(delta.x, delta.z) + math.pi -- 0 => -z (north)
	local dirs = {"north", "northeast", "east", "southeast",
		"south", "southwest", "west", "northwest"}
	local idx = math.floor(ang / (math.pi / 4)) % 8 + 1
	return dirs[idx]
end

-- ---------------------------------------------------------------------------
-- Service implementations
-- ---------------------------------------------------------------------------

local function give_gear(player)
	if craftler_rpg and craftler_rpg.roll_loot then
		local stack = craftler_rpg.roll_loot(2)
		if stack then
			player:get_inventory():add_item("main", stack)
			return true, stack:get_name()
		end
	end
	if player:get_inventory():add_item("main", "craftler_core:sword_scrap") then
		return true, "craftler_core:sword_scrap"
	end
	return false
end

local function upgrade_wielded(player)
	local stack = player:get_wielded_item()
	if not stack or stack:is_empty() then return nil, "wield nothing" end
	local meta = stack:get_meta()
	local bonus = meta:get_int("bonus_dmg") + 2
	meta:set_int("bonus_dmg", bonus)
	local reg = core.registered_items[stack:get_name()]
	local existing = meta:get_string("description")
	local base_desc = (existing ~= "" and existing)
		or (reg and reg.description) or "Weapon"
	-- Strip any pre-existing "(+N DMG)" suffix on the first line before re-annotating.
	local first, rest = base_desc:match("^([^\n]+)(.*)$")
	first = (first or base_desc):gsub("%s*%(%+%d+ DMG%)", "")
	meta:set_string("description", ("%s (+%d DMG)%s"):format(first, bonus, rest or ""))
	player:set_wielded_item(stack)
	return stack:get_name(), bonus
end

-- ---------------------------------------------------------------------------
-- Formspec + event handling
-- ---------------------------------------------------------------------------

local function show_trade_formspec(player_name, npc)
	local player = core.get_player_by_name(player_name)
	if not player then return end
	local p = npc.persona or {}
	local scrap = count_scrap(player)

	local lines = {
		"size[8,7.6]",
		("label[0.3,0.2;%s — %s]"):format(esc(p.name or "?"), esc(p.role or "villager")),
		("label[0.3,0.9;Your scrap: %d]"):format(scrap),
	}

	local function button(x, y, name, label)
		lines[#lines + 1] = ("button[%f,%f;%f,%f;%s;%s]")
			:format(x, y, 3.6, 1, name, esc(label))
	end

	button(0.4, 1.7, "buy_gear",
		("Buy Rolled Gear (%d scrap)"):format(price_for(player_name, p, "gear")))
	button(0.4, 2.8, "buy_pick",
		("Buy Scrap Pickaxe (%d scrap)"):format(price_for(player_name, p, "pick")))
	if p.role == "Blacksmith" then
		button(4.2, 1.7, "upgrade_weapon",
			("Upgrade Wielded Weapon +2 DMG (%d scrap)"):format(
				price_for(player_name, p, "upgrade")))
	end
	if p.role == "Herbalist" then
		button(4.2, 2.8, "tonic",
			("Healing Tonic: Full HP (%d scrap)"):format(
				price_for(player_name, p, "tonic")))
	end
	if p.role == "Scout" or p.role == "Wanderer" then
		button(0.4, 3.9, "reveal",
			("Reveal Nearby Ruin/Vault (%d scrap)"):format(
				price_for(player_name, p, "reveal")))
	end

	lines[#lines + 1] = "button[0.4,6.4;3.6,1;back;Back to Chat]"
	core.show_formspec(player_name, "craftler_npc:trade", table.concat(lines, "\n"))
end

---Opens the trade formspec (unless the player's faction is Hostile).
function Trade.show(player_name, npc)
	if not npc or type(npc.persona) ~= "table" then return end
	local refusal = hostile_refusal(player_name, npc.persona)
	if refusal then
		core.chat_send_player(player_name,
			("%s says: \"%s\""):format(npc.persona.name or "The NPC", refusal))
		return
	end
	sessions[player_name] = npc
	show_trade_formspec(player_name, npc)
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_npc:trade" then return end
	local name = player:get_player_name()
	local npc = sessions[name]
	if not npc or type(npc.persona) ~= "table" then return end
	local p = npc.persona

	if fields.back then
		sessions[name] = nil
		craftler_npc_show_dialog(name, npc)
		return
	end

	local action
	if fields.buy_gear then action = "gear"
	elseif fields.buy_pick then action = "pick"
	elseif fields.upgrade_weapon then action = "upgrade"
	elseif fields.tonic then action = "tonic"
	elseif fields.reveal then action = "reveal"
	else return end

	local cost = price_for(name, p, action)
	if count_scrap(player) < cost then
		core.chat_send_player(name, ("Not enough scrap (%d needed)."):format(cost))
		return
	end

	if action == "gear" then
		if not take_scrap(player, cost) then return end
		local ok, item = give_gear(player)
		if ok then
			core.chat_send_player(name, ("%s hands you %s."):format(
				p.name or "The merchant", tostring(item)))
			add_memory(npc, ("Traded gear with %s"):format(name))
		else
			-- Inventory full: refund.
			player:get_inventory():add_item("main", CURRENCY)
			core.chat_send_player(name, "Your inventory is full!")
		end
	elseif action == "pick" then
		if not player:get_inventory():room_for_item("main",
			"craftler_core:pick_scrap") then
			core.chat_send_player(name, "Your inventory is full!")
			return
		end
		if not take_scrap(player, cost) then return end
		player:get_inventory():add_item("main", "craftler_core:pick_scrap")
		core.chat_send_player(name, ("%s sells you a Scrap Pickaxe."):format(p.name))
		add_memory(npc, ("Sold a pickaxe to %s"):format(name))
	elseif action == "upgrade" then
		local wielded = player:get_wielded_item()
		if not wielded or wielded:is_empty() then
			core.chat_send_player(name, "Wield the weapon you want upgraded first!")
			return
		end
		if not take_scrap(player, cost) then return end
		local _, bonus = upgrade_wielded(player)
		core.chat_send_player(name, ("%s upgrades your weapon! Total bonus: +%d DMG."):format(
			p.name or "The smith", bonus))
		add_memory(npc, ("Upgraded %s's weapon"):format(name))
	elseif action == "tonic" then
		if not take_scrap(player, cost) then return end
		player:set_hp(20)
		core.chat_send_player(name, ("%s pours a Healing Tonic down your throat."):format(
			p.name or "The herbalist"))
		add_memory(npc, ("Healed %s with a tonic"):format(name))
	elseif action == "reveal" then
		local pos = player:get_pos()
		if not pos then return end
		if not take_scrap(player, cost) then return end
		local found, dist = find_nearby_structure(pos, 48)
		if not found then
			core.chat_send_player(name,
				"There are no ruins or vaults within 48 blocks of here.")
			return
		end
		local delta = vector.subtract(found, pos)
		core.chat_send_player(name, ("%s points the way: a ruin lies about %d "
			.. "blocks to the %s."):format(
			p.name or "The scout", math.floor(dist + 0.5), compass_bearing(delta)))
		add_memory(npc, ("Guided %s to a ruin"):format(name))
	end

	show_trade_formspec(name, npc)
end)

return Trade