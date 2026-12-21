-- radiation.lua — M45: Radiation & Chems (Fallout).
-- Standing on irradiated Ashlands ground or near Rad Crystals builds a 0-100
-- rad meter (HUD readout + effective-HP cap). Craftable Rad-Away clears 50
-- rads; Rad-X grants a 2-minute radiation shield.

craftler_core = rawget(_G, "craftler_core") or {}

-- Per-player HUD element ids for the RAD readout.
local rad_hud = {}

-- Accepts either a player object or a player name.
local function resolve_player(player)
	if type(player) == "string" then
		return core.get_player_by_name(player)
	end
	if player and player.get_meta then return player end
	return nil
end

---Current radiation level of `player` (integer 0..100).
function craftler_core.get_rad(player)
	local p = resolve_player(player)
	if not p then return 0 end
	local rad = p:get_meta():get_int("rad_level") or 0
	return math.max(0, math.min(100, rad))
end

---True while the player's Rad-X shield (player meta "rad_x_until") holds.
function craftler_core.has_rad_x(player)
	local p = resolve_player(player)
	if not p then return false end
	local until_ts = tonumber(p:get_meta():get_string("rad_x_until")) or 0
	return os.time() < until_ts
end

-- Clamp HP down to the radiation-imposed effective-HP cap: high rads hurt.
local function apply_rad_hp_cap(p, rad)
	if not p.get_hp or not p.set_hp then return end
	local cap = math.max(6, 20 - math.floor(rad / 10))
	if p:get_hp() > cap then
		p:set_hp(cap)
	end
end

---Change the player's radiation by `delta` (clamped to 0..100).
---Positive gains are skipped while in Ghost Mode or under an active Rad-X.
---Returns the new rad level.
function craftler_core.add_rad(player, delta)
	local p = resolve_player(player)
	if not p then return 0 end
	delta = math.floor(tonumber(delta) or 0)
	local meta = p:get_meta()
	local name = p.get_player_name and p:get_player_name() or ""
	local rad = craftler_core.get_rad(p)
	if delta > 0 then
		if (name ~= "" and craftler_core.is_ghost
				and craftler_core.is_ghost(name))
				or craftler_core.has_rad_x(p) then
			return rad
		end
	end
	rad = math.max(0, math.min(100, rad + delta))
	meta:set_int("rad_level", rad)
	apply_rad_hp_cap(p, rad)
	return rad
end

---Rad-Away chem effect: clears 50 rads. Returns the new rad level.
function craftler_core.use_rad_away(player)
	return craftler_core.add_rad(player, -50)
end

---Rad-X chem effect: grants 120s of radiation immunity. Returns expiry ts.
function craftler_core.use_rad_x(player)
	local p = resolve_player(player)
	if not p then return nil end
	local until_ts = os.time() + 120
	p:get_meta():set_string("rad_x_until", tostring(until_ts))
	return until_ts
end

-- Environmental exposure -----------------------------------------------------------------

local RAD_GROUND = {
	["craftler_core:ash"] = true,
	["craftler_core:ash_dirt"] = true,
}

---True if the player is standing on irradiated ash ground.
local function standing_on_ash(p)
	local pos = p.get_pos and p:get_pos()
	if not pos then return false end
	local below = {x = math.floor(pos.x), y = math.floor(pos.y) - 1,
		z = math.floor(pos.z)}
	local node = core.get_node_or_nil and core.get_node_or_nil(below)
		or core.get_node(below)
	return node ~= nil and RAD_GROUND[node.name] == true
end

---True if a rad_crystal sits within 4 blocks of the player.
local function near_rad_crystal(p)
	local pos = p.get_pos and p:get_pos()
	if not pos then return false end
	local r = 2
	local nodes = core.find_nodes_in_area(
		{x = math.floor(pos.x) - r, y = math.floor(pos.y) - r,
			z = math.floor(pos.z) - r},
		{x = math.floor(pos.x) + r, y = math.floor(pos.y) + r,
			z = math.floor(pos.z) + r},
		{"craftler_core:rad_crystal"})
	for _, np in ipairs(nodes or {}) do
		if vector.distance(pos, np) <= 4 then return true end
	end
	return false
end

---True if `p` is inside the Sanctuary safe zone (when coop.lua provides it).
local function in_safe_zone(p)
	local pos = p.get_pos and p:get_pos()
	return craftler_core.is_in_sanctuary ~= nil
		and craftler_core.is_in_sanctuary(pos) == true
end

-- HUD readout ----------------------------------------------------------------------------

local function update_hud(p, rad)
	local name = p:get_player_name()
	if rad > 0 then
		if not rad_hud[name] then
			rad_hud[name] = p:hud_add({
				hud_elem_type = "text",
				position = {x = 1, y = 0.5},
				offset = {x = -40, y = 0},
				text = ("RAD: %d/100"):format(rad),
				number = 0x7FDB33, -- irradiated green
				scale = {x = 0, y = 0},
				alignment = {x = 1, y = 1},
			})
		else
			p:hud_change(rad_hud[name], "text", ("RAD: %d/100"):format(rad))
		end
	elseif rad_hud[name] then
		if p.hud_remove then p:hud_remove(rad_hud[name]) end
		rad_hud[name] = nil
	end
end

-- Throttled globalstep (every 3s): irradiated ground / crystals add +4 rads,
-- and the HUD readout tracks each player's meter.
local rad_timer = 0.0

core.register_globalstep(function(dtime)
	rad_timer = rad_timer + (dtime or 0)
	if rad_timer < 3 then return end
	rad_timer = 0
	for _, p in ipairs(core.get_connected_players()) do
		local name = p:get_player_name()
		if not (name ~= "" and craftler_core.is_ghost
				and craftler_core.is_ghost(name))
				and not in_safe_zone(p) then
			if standing_on_ash(p) or near_rad_crystal(p) then
				craftler_core.add_rad(p, 4)
			end
		end
		update_hud(p, craftler_core.get_rad(p))
	end
end)

core.register_on_leaveplayer(function(player)
	rad_hud[player:get_player_name()] = nil
end)

-- Craftable Chems (zero-typing use: left- or right-click in hand) --------------------------

local function use_chem(apply_fn, effect_msg)
	return function(itemstack, player)
		if not player then return itemstack end
		if player:get_player_name() == "" then return itemstack end
		if itemstack then itemstack:take_item(1) end
		local rad = apply_fn(player)
		core.chat_send_player(player:get_player_name(),
			(effect_msg):format(rad))
		return itemstack
	end
end

core.register_craftitem("craftler_core:rad_away", {
	description = "Rad-Away — Clears 50 RADs",
	inventory_image = "craftler_rad_away.png",
	on_use = use_chem(craftler_core.use_rad_away,
		"You chug a Rad-Away. RADs purged! (%d/100)"),
	on_secondary_use = use_chem(craftler_core.use_rad_away,
		"You chug a Rad-Away. RADs purged! (%d/100)"),
})

core.register_craftitem("craftler_core:rad_x", {
	description = "Rad-X — 2m Radiation Shield",
	inventory_image = "craftler_rad_x.png",
	on_use = function(itemstack, player)
		if not player then return itemstack end
		if player:get_player_name() == "" then return itemstack end
		if itemstack then itemstack:take_item(1) end
		craftler_core.use_rad_x(player)
		core.chat_send_player(player:get_player_name(),
			"You inject Rad-X — radiation immune for 2 minutes!")
		return itemstack
	end,
	on_secondary_use = function(itemstack, player)
		if not player then return itemstack end
		if player:get_player_name() == "" then return itemstack end
		if itemstack then itemstack:take_item(1) end
		craftler_core.use_rad_x(player)
		core.chat_send_player(player:get_player_name(),
			"You inject Rad-X — radiation immune for 2 minutes!")
		return itemstack
	end,
})

-- Recipes (core items only so they always resolve) ---------------------------------------

core.register_craft({
	type = "shapeless",
	output = "craftler_core:rad_away",
	recipe = {"craftler_core:scrap", "craftler_core:scrap",
		"craftler_structures:glow_core"},
})

core.register_craft({
	type = "shapeless",
	output = "craftler_core:rad_x",
	recipe = {"craftler_core:scrap", "craftler_core:scrap",
		"craftler_core:rad_crystal"},
})

core.log("action", "M45 radiation & chems registered")