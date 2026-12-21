-- craftler_core/recall.lua — M36: Recall Stone & Town Portal Scrolls.
-- Craftable recall_stone (wilderness waypoint + /recall with 60s cooldown) and
-- consumable town_portal_scroll that opens a temporary 30s glowing Sanctuary
-- return portal in the wilds.

local RECALL_COOLDOWN = 60 -- seconds (wall clock)

--- Wall-clock seconds, using core.get_us_time() when available and falling
--- back to os.time().
local function now_seconds()
	local ok, us = pcall(core.get_us_time)
	if ok and type(us) == "number" then
		return us / 1e6
	end
	return os.time()
end

-- One-shot violet particle burst marking a teleport (shared by both items).
local function recall_burst(pos)
	if not pos then return end
	core.sound_play("craftler_portal", {pos = pos, gain = 0.6,
		max_hear_distance = 24}, true)
	core.add_particlespawner({
		amount = 50,
		time = 1,
		minpos = {x = pos.x - 0.5, y = pos.y, z = pos.z - 0.5},
		maxpos = {x = pos.x + 0.5, y = pos.y + 2, z = pos.z + 0.5},
		minvel = {x = -1.4, y = 0.5, z = -1.4},
		maxvel = {x = 1.4, y = 3.2, z = 1.4},
		mingravity = -2, maxgravity = -0.5,
		minexptime = 0.6, maxexptime = 1.3,
		minsize = 3, maxsize = 6,
		collisiondetection = false,
		texture = "fx_burst_violet.png",
		glow = 6,
	})
end

-- Recall Stone -------------------------------------------------------------------

core.register_craftitem("craftler_core:recall_stone", {
	description = "Recall Stone",
	inventory_image = "craftler_rad_crystal.png",
	stack_max = 1,
	on_use = function(itemstack, user)
		if user then
			craftler_core.set_recall(user)
		end
		return itemstack
	end,
	on_secondary_use = function(itemstack, user)
		if user then
			craftler_core.use_recall(user)
		end
		return itemstack
	end,
})

core.register_craft({
	type = "shaped",
	output = "craftler_core:recall_stone",
	recipe = {
		{"craftler_structures:stone_brick", "craftler_structures:stone_brick",
			"craftler_structures:stone_brick"},
		{"craftler_structures:stone_brick", "craftler_core:rad_crystal",
			"craftler_structures:stone_brick"},
		{"craftler_core:scrap", "craftler_core:scrap", "craftler_core:scrap"},
	},
})

--- Save the player's current position as their recall waypoint.
function craftler_core.set_recall(player)
	if not player then return false end
	local pos = player:get_pos()
	if not pos then return false end
	player:get_meta():set_string("recall_pos", core.pos_to_string(pos))
	if player.chat_send_player or (core and core.chat_send_player) then
		core.chat_send_player(player:get_player_name(),
			"Recall Stone attuned to (" .. tostring(math.floor(pos.x + 0.5))
			.. ", " .. tostring(math.floor(pos.y + 0.5)) .. ", "
			.. tostring(math.floor(pos.z + 0.5))
			.. "). Use it (right-click) or /recall to return.")
	end
	return true
end

--- Teleport the player to their saved recall waypoint. Honours a 60s
--- wall-clock cooldown stored in player meta. Returns true on success.
function craftler_core.use_recall(player)
	if not player then return false end
	local raw = player:get_meta():get_string("recall_pos") or ""
	if raw == "" then
		core.chat_send_player(player:get_player_name(),
			"Your Recall Stone is not attuned yet — right-click it in the "
			.. "wilds to save a waypoint first.")
		return false
	end
	local pos = core.string_to_pos(raw)
	if not pos then
		core.chat_send_player(player:get_player_name(),
			"Your recall waypoint is corrupted. Re-attune your Recall Stone.")
		return false
	end

	local now = now_seconds()
	local last = tonumber(player:get_meta():get_string("recall_cd")) or 0
	local elapsed = now - last
	if elapsed < RECALL_COOLDOWN then
		core.chat_send_player(player:get_player_name(),
			("Recall Stone recharging — %d s left."):format(
				math.ceil(RECALL_COOLDOWN - elapsed)))
		return false
	end

	player:get_meta():set_string("recall_cd", ("%.3f"):format(now))
	if player.set_pos then
		player:set_pos(pos)
	end
	recall_burst(pos)
	core.chat_send_player(player:get_player_name(),
		"The Recall Stone flares violet — you step through the aether.")
	return true
end

core.register_chatcommand("recall", {
	description = "Teleport to your Recall Stone waypoint (60s cooldown).",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		if craftler_core.use_recall(player) then
			return true, "Recalled!"
		end
		return false, "Recall failed (no waypoint or still on cooldown)."
	end,
})

-- Town Portal Scroll -----------------------------------------------------------------

core.register_craftitem("craftler_core:town_portal_scroll", {
	description = "Town Portal Scroll",
	inventory_image = "craftler_lore_book.png",
	on_use = function(itemstack, user)
		if not user then return itemstack end
		local pos = user:get_pos()
		if not pos then return itemstack end

		-- Open the portal a couple of blocks in front of the player.
		local dir = (user.get_look_dir and user:get_look_dir())
			or {x = 0, y = 0, z = 1}
		local fpos = {
			x = pos.x + dir.x * 2,
			y = pos.y,
			z = pos.z + dir.z * 2,
		}

		core.set_node(fpos, {name = "craftler_core:town_portal"})
		local timer = core.get_node_timer(fpos)
		if timer and timer.start then
			timer:start(30) -- portal collapses after 30s
		end

		recall_burst(fpos)
		itemstack:take_item(1)
		core.chat_send_player(user:get_player_name(),
			"You tear open a flickering town portal to Sanctuary!")
		return itemstack
	end,
})

core.register_craft({
	type = "shapeless",
	output = "craftler_core:town_portal_scroll",
	recipe = {
		"craftler_core:scrap",
		"craftler_core:rad_crystal",
		"craftler_core:wood",
	},
})

--- Warp a player safely to the Sanctuary estate (used by the portal node).
local function warp_to_sanctuary(player)
	if not player then return false end
	local spos = craftler_core.get_sanctuary_pos()
	if not spos then
		core.chat_send_player(player:get_player_name(),
			"The portal sputters — no Sanctuary has been established yet.")
		return false
	end
	if player.set_pos then
		player:set_pos(spos)
	end
	recall_burst(spos)
	core.chat_send_player(player:get_player_name(),
		"The town portal folds around you and releases you in Sanctuary.")
	return true
end

core.register_node("craftler_core:town_portal", {
	description = "Town Portal",
	drawtype = "glasslike",
	tiles = {"dim_portal.png"},
	walkable = false,
	light_source = 12,
	visual_scale = 1.5,
	groups = {oddly_breakable_by_hand = 1, not_in_creative_inventory = 1},
	drop = "",
	on_rightclick = function(_pos, _node, clicker)
		warp_to_sanctuary(clicker)
	end,
	-- Stepping into the portal warps the player too (moving_object may be nil).
	on_step = function(_self_or_pos, _a, _b, moving_object)
		if moving_object and moving_object.get_player_name then
			warp_to_sanctuary(moving_object)
		end
	end,
	on_timer = function(pos)
		if core.remove_node then
			core.remove_node(pos)
		else
			core.set_node(pos, {name = "air"})
		end
	end,
})