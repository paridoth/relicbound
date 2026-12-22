-- coop.lua — Builder/Ghost mode (/ghost) and co-op sharing helpers.

local core_storage = core.get_mod_storage()

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor and ctor(s) or nil
end

-- Sanctuary position bookkeeping (used by craftler_structures/sanctuary.lua).
function craftler_core.set_sanctuary_pos(pos)
	if not pos then return end
	core_storage:set_string("sanctuary_pos",
		("%d,%d,%d"):format(math.floor(pos.x + 0.5), math.floor(pos.y + 0.5),
			math.floor(pos.z + 0.5)))
end

function craftler_core.get_sanctuary_pos()
	local raw = core_storage:get_string("sanctuary_pos")
	if not raw or raw == "" then return nil end
	local x, y, z = raw:match("^%s*(-?%d+)%s*,%s*(-?%d+)%s*,%s*(-?%d+)")
	if not x then return nil end
	return {x = tonumber(x), y = tonumber(y), z = tonumber(z)}
end

-- Ghost / Builder mode -----------------------------------------------------------------

--- True if the named player currently has ghost mode toggled on.
function craftler_core.is_ghost(player_name)
	local p = core.get_player_by_name(player_name)
	if not p then return false end
	return p:get_meta():get_int("craftler_ghost") == 1
end

local function apply_ghost_visuals(player, on)
	if on then
		player:set_properties({nametag = "[Ghost] " .. player:get_player_name()})
		-- Floaty builder feel: lighter jumps/fall so decorating is easier.
		player:set_physics_override({speed = 1.0, jump = 1.3, gravity = 0.8})
	else
		player:set_properties({nametag = ""})
		player:set_physics_override({speed = 1.0, jump = 1.0, gravity = 1.0})
	end
end

core.register_chatcommand("ghost", {
	description = "Toggle Ghost Mode: invulnerable explorer/decorator.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local meta = player:get_meta()
		local on = meta:get_int("craftler_ghost") ~= 1
		meta:set_int("craftler_ghost", on and 1 or 0)
		apply_ghost_visuals(player, on)
		if on then
			return true, "Ghost Mode ON — monsters cannot touch you. Build freely!"
		end
		return true, "Ghost Mode OFF — back to the mortal coil."
	end,
})

-- Re-apply ghost visuals when a ghost player rejoins.
core.register_on_joinplayer(function(player)
	if player and craftler_core.is_ghost(player:get_player_name()) then
		apply_ghost_visuals(player, true)
	end
end)

-- Ghosts (and everyone inside the Sanctuary) take no damage ---------------------------

core.register_on_player_hpchange(function(player, hp_change)
	if not player or hp_change >= 0 then return hp_change end
	local name = player:get_player_name()
	if craftler_core.is_ghost(name) then return 0 end
	if craftler_core.is_in_sanctuary(player:get_pos()) then return 0 end
	return hp_change
end, true)

-- Ghosts cannot punch: their blows pass through players -------------------------------

core.register_on_punchplayer(function(player, hitter)
	if not hitter or not hitter.is_player then return end
	if hitter:is_player() and craftler_core.is_ghost(hitter:get_player_name()) then
		-- Cancel the damage; the victim keeps full HP.
		return true
	end
end)

-- Co-op helpers ------------------------------------------------------------------------

--- Nearby online, non-ghost players within `radius` blocks (excluding self).
function craftler_core.get_coop_allies(player_name, radius)
	radius = radius or 48
	local me = core.get_player_by_name(player_name)
	if not me then return {} end
	local mypos = me:get_pos()
	if not mypos then return {} end
	local allies = {}
	for _, p in ipairs(core.get_connected_players()) do
		local n = p:get_player_name()
		if n ~= player_name and not craftler_core.is_ghost(n) then
			local pos = p:get_pos()
			if pos and vector.distance(mypos, pos) <= radius then
				allies[#allies + 1] = p
			end
		end
	end
	return allies
end

--- True if `pos` lies inside the Sanctuary Estate grounds (radius 28),
-- covering the entire 43x43 walled estate.
function craftler_core.is_in_sanctuary(pos)
	if not pos then return false end
	local spos = craftler_core.get_sanctuary_pos()
	if not spos then return false end
	return vector.distance(pos, spos) <= 28
end

-- Co-op Party HUD (M55) -------------------------------------------------------------------------

--- Compact multi-line party list for the top-right HUD: one line per other
-- connected player with their name, HP (%d/%d), distance in blocks (%dm),
-- and a [Ghost] tag while ghost builder mode is on. Returns "" when solo.
function craftler_core.format_party_hud(player)
	if not player or type(player.get_player_name) ~= "function" then return "" end
	local myname = player:get_player_name()
	local mypos = player.get_pos and player:get_pos()
	local lines = {}
	for _, other in ipairs(core.get_connected_players()) do
		local oname = other:get_player_name()
		if oname ~= myname then
			local maxhp = core.PLAYER_MAX_HP_DEFAULT or 20
			local hp = (other.get_hp and other:get_hp()) or maxhp
			local opos = other.get_pos and other:get_pos()
			local dist = (mypos and opos)
				and math.floor(vector.distance(mypos, opos) + 0.5) or 0
			local ghost = craftler_core.is_ghost(oname) and " [Ghost]" or ""
			lines[#lines + 1] = ("%s  HP %d/%d  %dm%s")
				:format(tostring(oname), hp, maxhp, dist, ghost)
		end
	end
	return table.concat(lines, "\n")
end

-- Lightweight (~1s) globalstep that keeps a top-right text HUD element in
-- sync with the party list; the element is dropped when a player leaves.
local party_hud_ids = {}
local party_hud_acc = 0.0

local function refresh_party_hud(player)
	local name = player:get_player_name()
	local text = craftler_core.format_party_hud(player)
	local hud_id = party_hud_ids[name]
	if hud_id then
		player:hud_change(hud_id, "text", text)
	else
		party_hud_ids[name] = player:hud_add({
			hud_elem_type = "text",
			position = {x = 0.98, y = 0.08},
			alignment = {x = -1, y = 1},
			text = text,
		})
	end
end

core.register_globalstep(function(dtime)
	party_hud_acc = party_hud_acc + (tonumber(dtime) or 0)
	if party_hud_acc < 1.0 then return end
	party_hud_acc = 0.0
	for _, player in ipairs(core.get_connected_players()) do
		local ok, err = pcall(refresh_party_hud, player)
		if not ok then core.log("action", "party HUD: " .. tostring(err)) end
	end
end)

core.register_on_joinplayer(function(player)
	if not player then return end
	local ok, err = pcall(refresh_party_hud, player)
	if not ok then core.log("action", "party HUD: " .. tostring(err)) end
end)

core.register_on_leaveplayer(function(player)
	if player and player.get_player_name then
		party_hud_ids[player:get_player_name()] = nil
	end
end)

-- Adventurer Gravestones ----------------------------------------------------------------

--Items that always stay in the player's pack even through death.
local KEEP_ON_DEATH = {
	["craftler_structures:wayfinder"] = true,
	["craftler_dimensions:rift_tuner"] = true,
	["craftler_core:guide_book"] = true,
	["craftler_core:lore_book"] = true,
}

local function keep_stack(stack)
	if not stack or not stack.get_name or stack:get_name() == "" then
		return false
	end
	local n = stack:get_name()
	if KEEP_ON_DEATH[n] then return true end
	-- Keep every book (field guides / chronicles).
	if core.registered_items[n] and core.registered_items[n].is_book then
		return true
	end
	if n:find("book", 1, true) and core.registered_items[n]
			and core.registered_items[n].type == "craft" then

		return true
	end
	return false
end

-- Find a solid, air-crowned spot for the gravestone at/under `pos`.
local function grave_spot(pos)
	local p = vector.round(pos)
	for i = 0, 12 do
		local probe = {x = p.x, y = p.y - i, z = p.z}
		local node = core.get_node_or_nil(probe)
		if node and node.name ~= "ignore"
				and node.name ~= "air" and not node.name:find("water") then
			local above = {x = probe.x, y = probe.y + 1, z = probe.z}
			local anode = core.get_node_or_nil(above)
			if not anode or anode.name == "air" or anode.name:find("water") then
				return above
			end
		end
	end
	return p
end

--- Death handler backing init.lua's on_dieplayer. Buries the player's gear
-- (everything except books/wayfinders) in a gravestone at the death spot.
-- Returns true when the death was handled via gravestone.
function craftler_core.on_dieplayer_gravestone(player)
	if not player or not player.is_player then return false end
	local name = player:get_player_name()
	if craftler_core.is_ghost(name) then return false end
	local pos = player:get_pos()
	if not pos or craftler_core.is_in_sanctuary(pos) then return false end

	-- Bury the gear: serialize every non-book/non-wayfinder stack.
	local inv = player:get_inventory()
	if not inv then return false end
	local stored = {}
	for _, listname in ipairs({"main", "craft"}) do
		for i = 1, inv:get_size(listname) do
			local stack = inv:get_stack(listname, i)
			if not keep_stack(stack) and stack:get_name() ~= "" then
				stored[#stored + 1] = stack:to_string()
				stack:take_item(stack:get_count())
				inv:set_stack(listname, i, stack)
			end
		end
	end

	-- Place the gravestone at the death spot and bind it to the player.
	local gpos = grave_spot(pos)
	core.set_node(gpos, {name = "craftler_core:gravestone"})
	local node = core.get_node(gpos)
	if node and node.name == "craftler_core:gravestone"
			and core.get_meta then
		local meta = core.get_meta(gpos)
		meta:set_string("owner", name)
		meta:set_string("items", core.serialize(stored))
	end

	-- Flag the respawn teleport so on_respawnplayer warps them home safely.
	core_storage:set_string("grave_pending_" .. name, "1")
	local coords = core.pos_to_string and core.pos_to_string(gpos) or string.format(
		"(%d, %d, %d)", gpos.x, gpos.y, gpos.z)
	core.chat_send_player(name,
		("You died! Your gear rests at your Adventurer Gravestone: %s. ")
			:format(coords)
		.. "Right-click it to recover everything.")
	return true
end

-- Safe respawn home: players who left a gravestone wake up in the Sanctuary.
core.register_on_respawnplayer(function(player)
	if not player or not player.is_player then return end
	local name = player:get_player_name()
	if core_storage:get_string("grave_pending_" .. name) == "" then return end
	core_storage:set_string("grave_pending_" .. name, "")
	local spos = craftler_core.get_sanctuary_pos()
	if not spos then return end
	player:move_to({x = spos.x, y = spos.y + 1, z = spos.z - 18})
end)

--- Right-click handler for the gravestone node: give everything back.
function craftler_core.gravestone_restore(pos, clicker)
	if not clicker or not clicker.is_player then return false end
	local node = core.get_node(pos)
	if not node or node.name ~= "craftler_core:gravestone" then return false end
	local meta = core.get_meta and core.get_meta(pos) or node.meta
	if not meta then return false end
	local owner = meta:get_string("owner")
	if owner ~= "" and owner ~= clicker:get_player_name() then
		return false, "This gravestone belongs to " .. owner .. "."
	end
	local stored = core.deserialize(meta:get_string("items")) or {}
	local inv = clicker:get_inventory()
	if inv then
		for _, itemstring in ipairs(stored) do
			local ok, stack = pcall(make_stack, itemstring)
			if not ok or not stack or (stack.is_empty and stack:is_empty()) then
				local nm, cnt = itemstring:match("^(.-)%s+(%d+)$")
				stack = make_stack(nm or itemstring)
				if stack and cnt and stack.set_count then
					stack:set_count(tonumber(cnt) or 1)
				end
			end
			if stack and (not stack.is_empty or not stack:is_empty()) then
				local leftover = inv:add_item("main", stack)
				if leftover and leftover.is_empty and not leftover:is_empty() then
					core.add_item(pos, leftover)
				end
			end
		end
	end
	-- The gravestone serves its last purpose and crumbles.
	core.set_node(pos, {name = "air"})
	meta:set_string("items", "")
	return true, "Your gear is returned. The gravestone crumbles to dust."
end