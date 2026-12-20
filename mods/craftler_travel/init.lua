-- craftler_travel: asymmetric Tech vs Magic flight, vehicles, and mounts.
--   Tech  -> Scrap Jetpack (scales with the Tech stat)
--   Magic -> Tome of Aether Flight (scales with the Arcane stat)
-- Vehicles/mounts reuse mobs' mount helpers (mobs.attach/drive/fly).

craftler_travel = {}
local travel = craftler_travel

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)

core.log("action", "craftler_travel loaded from " .. modpath)

-- ---------------------------------------------------------------------------
-- Asymmetric personal flight
-- ---------------------------------------------------------------------------

-- Per-player flight state: {expires = os.clock(), warned = bool, stat = n}.
local flight_state = {}

---Read a stat ("tech" or "arcane") from a player's RPG stats, defaulting to 1.
local function get_stat(player, stat_name)
	if craftler_rpg and craftler_rpg.get_stats then
		local stats = craftler_rpg.get_stats(player)
		local v = tonumber(stats[stat_name])
		if v and v > 0 then return v end
	end
	return 1
end

---Start (or extend) a timed flight for the player: grant the fly priv plus a
---physics_override speed/jump boost that scales with their stat.
function travel.start_flight(player, stat_name)
	if not player or not player:is_player() then return end
	local stat = get_stat(player, stat_name)
	local duration = 35 + stat * 2

	flight_state[player:get_player_name()] = {
		expires = os.clock() + duration,
		warned = false,
	}

	if player.grant_player_privilege then
		player.grant_player_privilege(player, {fly = true})
	end
	if player.set_physics_override then
		player:set_physics_override({
			speed = 1.0 + stat * 0.05,
			jump = 1.0 + stat * 0.05,
		})
	end
	return duration, stat
end

---End a flight: revoke the fly priv and reset physics to defaults.
function travel.end_flight(name)
	local player = core.get_player_by_name(name)
	if not player then return end
	if player.revoke_player_privilege then
		player:revoke_player_privilege({fly = true})
	end
	if player.set_physics_override then
		player:set_physics_override({speed = 1.0, jump = 1.0})
	end
end

-- Globalstep: particle trail while flying, expiry warning at 5s, auto-end.
local trail_timer = 0.0

core.register_globalstep(function(dtime)
	trail_timer = trail_timer + dtime
	local do_trail = trail_timer >= 0.2
	if do_trail then trail_timer = 0 end

	for name, st in pairs(flight_state) do
		local player = core.get_player_by_name(name)
		if not player then
			flight_state[name] = nil
		else
			local remaining = st.expires - os.clock()
			if remaining <= 5 and not st.warned then
				st.warned = true
				core.chat_send_player(name,
					("Your flight is failing! %d seconds left."):format(
						math.max(0, math.ceil(remaining))))
			end
			if remaining <= 0 then
				flight_state[name] = nil
				travel.end_flight(name)
				core.chat_send_player(name, "Your flight sputters out.")
			elseif do_trail then
				local pos = player:get_pos()
				if pos then
					core.add_particle({
						pos = {x = pos.x, y = pos.y - 0.6, z = pos.z},
						velocity = {x = 0, y = -1.5, z = 0},
						expirationtime = 0.7,
						size = 3,
						collisiondetection = false,
						glow = 4,
					})
				end
			end
		end
	end
end)

---Register a flight grant item (craftitem on_use starts the flight).
local function register_flight_item(name, description, inventory_image, stat_name, hand_image)
	core.register_craftitem(name, {
		description = description,
		inventory_image = inventory_image,
		wield_image = hand_image or inventory_image,
		on_use = function(itemstack, user, pointed_thing)
			if not user then return itemstack end
			local duration, stat = travel.start_flight(user, stat_name)
			core.chat_send_player(user:get_player_name(),
				("Flight engaged for %d seconds (stat %d)."):format(
					duration, stat))
			return itemstack
		end,
	})
end

register_flight_item("craftler_travel:jetpack", "Scrap Jetpack",
	"travel_jetpack.png", "tech")
register_flight_item("craftler_travel:tome_flight", "Tome of Aether Flight",
	"travel_tome_flight.png", "arcane")

-- Tech flight is crafted from salvaged scrap, a glow core, and rusted metal.
core.register_craft({
	output = "craftler_travel:jetpack",
	recipe = {
		{"craftler_core:scrap", "", "craftler_structures:rusted_metal"},
		{"craftler_structures:glow_core", "craftler_core:scrap",
			"craftler_structures:rusted_metal"},
		{"craftler_core:scrap", "craftler_core:scrap", ""},
	}
})

-- Magic flight is crafted from a bookshelf, rad crystal, and ruin stone.
core.register_craft({
	output = "craftler_travel:tome_flight",
	recipe = {
		{"craftler_structures:bookshelf", "", ""},
		{"craftler_core:rad_crystal", "craftler_structures:ruin_stone", ""},
		{"", "craftler_structures:ruin_stone", ""},
	}
})

-- ---------------------------------------------------------------------------
-- Vehicles / mounts (reusing mobs.attach / mobs.drive / mobs.fly)
-- ---------------------------------------------------------------------------

---Shallow-merge helper (Lua 5.1 has no stdlib equivalent).
local function merge(t1, t2)
	local out = {}
	for k, v in pairs(t1) do out[k] = v end
	for k, v in pairs(t2) do out[k] = v end
	return out
end

local RIDE_BASE = {
	visual = "cube",
	hp_max = 20,
	physical = true,
	collisionbox = {-0.5, -0.5, -1.0, 0.5, 0.5, 1.0},
	pointable = true,
}

core.register_entity("craftler_travel:hoverbike", {
	initial_properties = merge(RIDE_BASE, {
		textures = {"travel_hoverbike.png"},
		visual_size = {x = 1.4, y = 0.6, z = 2.2},
		stepheight = 1.6,
		driver_attach_at = {x = 0, y = 1.1, z = 0},
		max_speed_forward = 14,
		max_speed_reverse = 5,
		accel = 8,
		jump_height = 4,
		fall_speed = -9.81,
		v = 0,
	}),
	on_activate = function(self)
		self.object:set_acceleration({x = 0, y = -9.81, z = 0})
	end,
	on_rightclick = function(self, clicker)
		if not clicker or not clicker:is_player() then return end
		if clicker:get_attach() == self.object then
			mobs.detach(clicker)
			return
		end
		mobs.attach(self, clicker)
	end,
	on_step = function(self, dtime)
		mobs.drive(self, nil, nil, false, dtime)
	end,
})

core.register_entity("craftler_travel:aether_steed", {
	initial_properties = merge(RIDE_BASE, {
		textures = {"travel_aether_steed.png"},
		visual_size = {x = 1.0, y = 1.2, z = 2.0},
		stepheight = 1.6,
		driver_attach_at = {x = 0, y = 1.3, z = 0},
		max_speed_forward = 14,
		v = 0,
	}),
	on_rightclick = function(self, clicker)
		if not clicker or not clicker:is_player() then return end
		if clicker:get_attach() == self.object then
			mobs.detach(clicker)
			return
		end
		mobs.attach(self, clicker)
	end,
	on_step = function(self, dtime)
		-- Flying mount: speed passed straight through to mobs.fly.
		mobs.fly(self, dtime, 14, nil, nil, nil, nil)
	end,
})

-- Summon items: right-click use drops the vehicle/mount where you stand.
core.register_craftitem("craftler_travel:hoverbike_key", {
	description = "Hoverbike Ignition Key",
	inventory_image = "travel_hoverbike.png",
	on_use = function(itemstack, user, pointed_thing)
		if not user then return itemstack end
		local pos = user:get_pos()
		pos.y = pos.y + 0.5
		core.add_entity(pos, "craftler_travel:hoverbike")
		return itemstack
	end,
})

core.register_craftitem("craftler_travel:steed_sigil", {
	description = "Aether Steed Sigil",
	inventory_image = "travel_aether_steed.png",
	on_use = function(itemstack, user, pointed_thing)
		if not user then return itemstack end
		local pos = user:get_pos()
		pos.y = pos.y + 1.0
		core.add_entity(pos, "craftler_travel:aether_steed")
		return itemstack
	end,
})

-- ---------------------------------------------------------------------------
-- Commands
-- ---------------------------------------------------------------------------

core.register_chatcommand("give_travel", {
	description = "Give all Craftler travel items (flight gear, keys, sigils).",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local inv = player:get_inventory()
		if not inv then return false, "No inventory." end
		inv:add_item("main", {name = "craftler_travel:jetpack", count = 1})
		inv:add_item("main", {name = "craftler_travel:tome_flight", count = 1})
		inv:add_item("main", {name = "craftler_travel:hoverbike_key", count = 1})
		inv:add_item("main", {name = "craftler_travel:steed_sigil", count = 1})
		return true, "Travel kit added to your inventory."
	end,
})

core.log("action", "registered flight gear, vehicles, and /give_travel")