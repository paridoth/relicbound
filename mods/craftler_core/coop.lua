-- coop.lua — Builder/Ghost mode (/ghost) and co-op sharing helpers.

local core_storage = core.get_mod_storage()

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

-- Ghosts (and everyone inside the Sanctuary) take no damage ---------------------------

core.register_on_player_hpchange(function(player, hp_change)
	if not player or hp_change >= 0 then return end
	local name = player:get_player_name()
	if craftler_core.is_ghost(name) then return 0 end
	if craftler_core.is_in_sanctuary(player:get_pos()) then return 0 end
end)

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