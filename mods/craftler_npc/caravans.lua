-- craftler_npc/caravans.lua — Wandering Trade Caravans & Escort Events (M49).
-- Loaded via dofile() from init.lua (after the craftler_npc table exists).
-- Spawns armed merchant caravans (Merchant NPC + Pack Guard) that sell rare
-- wares for scrap and offer timed escort-defense events.

local CURRENCY = "craftler_core:scrap"
local ESCORT_DURATION = 60 -- seconds
local ESCORT_XP = 80
local ESCORT_SCRAP = 10
local ESCORT_REP = 10

-- ---------------------------------------------------------------------------
-- Caravan wares (rare goods, priced in scrap)
-- ---------------------------------------------------------------------------

craftler_npc.CARAVAN_STOCK = {
	rune_aether = {
		label = "Aether Rune",
		item = "craftler_rpg:rune_arcane", -- "Aether Core" socketable rune
		count = 1,
		scrap = 8,
	},
	lockpick_bundle = {
		label = "Bundle of Scrap Lockpicks",
		item = "craftler_structures:scrap_lockpick",
		count = 3,
		scrap = 5,
	},
	rad_pack = {
		label = "Rad-Away Pack",
		item = "craftler_core:rad_away",
		count = 2,
		scrap = 6,
	},
	relic_token = {
		label = "Relic Token",
		item = "craftler_structures:relic_token",
		count = 1,
		scrap = 18,
	},
}

-- Player name -> {expires_at = os.time() + duration} while escorting.
local active_escorts = {}

local function resolve_player(player)
	if type(player) == "string" then
		return core.get_player_by_name(player)
	end
	return player
end

-- ---------------------------------------------------------------------------
-- Public API: shopping & escorts
-- ---------------------------------------------------------------------------

---Buys a caravan ware with scrap. Accepts a player object or name.
function craftler_npc.caravan_buy(player, item_key)
	player = resolve_player(player)
	if not player then return false, "Player not found." end
	local stock = craftler_npc.CARAVAN_STOCK[item_key]
	if not stock then return false, "The caravan does not sell that." end

	local inv = player:get_inventory()
	if not inv:contains_item("main", CURRENCY .. " " .. stock.scrap) then
		return false, ("Not enough scrap (%d needed)."):format(stock.scrap)
	end
	if not inv:room_for_item("main", stock.item .. " " .. stock.count) then
		return false, "Your inventory is full."
	end

	local removed = inv:remove_item("main", CURRENCY .. " " .. stock.scrap)
	if not removed then return false, "Not enough scrap." end
	-- add_item returns any overflow stack (nil when everything fit).
	local leftover = inv:add_item("main", stock.item .. " " .. stock.count)
	if leftover and not leftover:is_empty() then
		inv:remove_item("main", stock.item .. " " .. stock.count)
		inv:add_item("main", CURRENCY .. " " .. stock.scrap) -- refund
		return false, "Could not deliver the goods."
	end
	return true, ("Bought %d× %s for %d scrap.")
		:format(stock.count, stock.label, stock.scrap)
end

---Starts a 60-second timed escort event for the player.
function craftler_npc.start_escort(player)
	player = resolve_player(player)
	if not player then return false, "Player not found." end
	local pname = player:get_player_name()
	if active_escorts[pname] then
		return false, "You are already escorting a caravan!"
	end
	active_escorts[pname] = {expires_at = os.time() + ESCORT_DURATION}
	return true, ("Escort started! Protect the caravan merchant for %d "
		.. "seconds, then run /escort_complete."):format(ESCORT_DURATION)
end

---Completes an active escort: +80 XP, +10 scrap, +10 faction rep.
function craftler_npc.complete_escort(player)
	player = resolve_player(player)
	if not player then return false, "Player not found." end
	local pname = player:get_player_name()
	local escort = active_escorts[pname]
	if not escort then
		return false, "You are not escorting a caravan right now."
	end
	active_escorts[pname] = nil

	if craftler_rpg and craftler_rpg.add_xp then
		craftler_rpg.add_xp(pname, ESCORT_XP)
	end
	player:get_inventory():add_item("main", CURRENCY .. " " .. ESCORT_SCRAP)
	if craftler_factions and craftler_factions.add_rep then
		craftler_factions.add_rep(pname, "neutral", ESCORT_REP)
	end

	return true, ("Escort complete! +%d XP, +%d scrap, +%d faction rep."):format(
		ESCORT_XP, ESCORT_SCRAP, ESCORT_REP)
end

-- Expire escort events whose window has lapsed (never fires under mocks).
if core.register_globalstep then
	core.register_globalstep(function()
		local now = os.time()
		for pname, escort in pairs(active_escorts) do
			if escort.expires_at <= now then
				active_escorts[pname] = nil
				core.chat_send_player(pname,
					"The caravan slipped away — escort window expired.")
			end
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Entities: Caravan Merchant & Caravan Pack Guard
-- ---------------------------------------------------------------------------

local MERCHANT_TEXTURES = {"npc_skin_wanderer.png^[colorize:#c8a24b:60"}
local GUARD_TEXTURES = {"npc_skin_knight.png^[colorize:#7a8ba0:60"}

core.register_entity("craftler_npc:caravan_merchant", {
	initial_properties = {
		visual = "mesh",
		mesh = "character.b3d",
		visual_size = {x = 1, y = 1, z = 1},
		textures = MERCHANT_TEXTURES,
		hp_max = 30,
		physical = true,
		stepheight = 1.1,
		collisionbox = {-0.3, 0.0, -0.3, 0.3, 1.7, 0.3},
		pointable = true,
		nametag = "Caravan Merchant",
	},

	on_activate = function(self) -- luacheck: ignore self
		if self.object and self.object.set_properties then
			self.object:set_properties({textures = MERCHANT_TEXTURES})
			self.object:set_acceleration({x = 0, y = -9.81, z = 0})
		end
	end,

	on_rightclick = function(self, clicker) -- luacheck: ignore self
		if not clicker or not clicker:is_player() then return end
		local pname = clicker:get_player_name()
		-- 1-click shop: buy buttons only, no typing.
		local lines = {"size[7.5,6.2]",
			("label[0.3,0.2;%s — Rare Wares (1-click)]"):format(
				core.formspec_escape(self.nametag or "Caravan Merchant"))}
		local order = {"rune_aether", "lockpick_bundle", "rad_pack", "relic_token"}
		for i, key in ipairs(order) do
			local s = craftler_npc.CARAVAN_STOCK[key]
			lines[#lines + 1] = ("button[0.4,%f;6.7,1;%s;%s — %d scrap]")
				:format(0.8 + (i - 1) * 1.1, key,
					core.formspec_escape(s.label), s.scrap)
		end
		lines[#lines + 1] = "button[0.4,5.3;6.7,1;escort;Start Escort Event]"
		core.show_formspec(pname, "craftler_npc:caravan",
			table.concat(lines, "\n"))
	end,
})

core.register_entity("craftler_npc:caravan_guard", {
	initial_properties = {
		visual = "mesh",
		mesh = "character.b3d",
		visual_size = {x = 1, y = 1, z = 1},
		textures = GUARD_TEXTURES,
		hp_max = 50,
		physical = true,
		stepheight = 1.1,
		collisionbox = {-0.3, 0.0, -0.3, 0.3, 1.7, 0.3},
		pointable = true,
		nametag = "Caravan Pack Guard",
	},

	on_activate = function(self) -- luacheck: ignore self
		if self.object and self.object.set_properties then
			self.object:set_properties({textures = GUARD_TEXTURES})
			self.object:set_acceleration({x = 0, y = -9.81, z = 0})
		end
	end,

	-- Follows the nearest Caravan Merchant (or nearby player if no merchant).
	on_step = function(self, dtime) -- luacheck: ignore self dtime
		local obj = self.object
		if not obj or not obj.get_pos then return end
		local pos = obj:get_pos()
		if not pos then return end

		local master
		for _, o in ipairs(core.get_objects_inside_radius(pos, 40)) do
			if not (o.is_player and o:is_player())
					and o.get_name and o:get_name()
					== "craftler_npc:caravan_merchant" then
				master = o
				break
			end
		end
		if not master then return end

		local delta = vector.subtract(master:get_pos(), pos)
		delta.y = 0
		local dist = math.sqrt(delta.x * delta.x + delta.z * delta.z)
		local vel = obj:get_velocity() or {x = 0, y = 0, z = 0}
		if dist > 3 then
			local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
			obj:set_yaw(math.atan2(dir.x, dir.z))
			obj:set_velocity({x = dir.x * 1.5, y = vel.y, z = dir.z * 1.5})
			if obj.set_animation then
				obj:set_animation({x = 168, y = 187}, 30, 0, true)
			end
		else
			obj:set_velocity({x = 0, y = vel.y, z = 0})
			if obj.set_animation then
				obj:set_animation({x = 0, y = 79}, 30, 0, true)
			end
		end
	end,
})

-- Caravan shop + escort button handling (all 1-click, zero typing).
core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_npc:caravan" then return end
	local pname = player:get_player_name()

	for key in pairs(craftler_npc.CARAVAN_STOCK) do
		if fields[key] then
			local _, msg = craftler_npc.caravan_buy(player, key)
			core.chat_send_player(pname, msg)
			return
		end
	end

	if fields.escort then
		local ok, msg = craftler_npc.start_escort(player)
		core.chat_send_player(pname, msg or "")
		if ok then
			core.close_formspec(pname, "craftler_npc:caravan")
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Public spawn helper + admin shortcut
-- ---------------------------------------------------------------------------

---Spawns 1 Caravan Merchant + 1 Caravan Pack Guard at pos.
function craftler_npc.spawn_caravan(pos)
	if not pos then return nil end
	local guard_pos = {x = (pos.x or 0) + 1.5, y = pos.y or 0, z = pos.z or 0}
	local merchant = core.add_entity(pos, "craftler_npc:caravan_merchant", "")
	local guard = core.add_entity(guard_pos, "craftler_npc:caravan_guard", "")
	return {merchant = merchant, guard = guard}
end

core.register_chatcommand("spawn_caravan", {
	description = "Spawn a wandering trade caravan (merchant + guard).",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local pos = player:get_pos()
		if not pos then return false, "Could not find your position." end
		local dir = player:get_look_horizontal() or 0
		local front = vector.add(pos, vector.multiply({
			x = math.sin(-dir), y = 0, z = math.cos(-dir)
		}, 2))
		craftler_npc.spawn_caravan(front)
		return true, "A trade caravan has arrived!"
	end,
})

return {active_escorts = active_escorts}