-- craftler_homestead:fishing.lua — M53 Fishing & Cooking (Minecraft/Homestead).
-- Loaded via dofile from init.lua: a castable fishing rod with random catches,
-- plus stat-boost meals (zero typing — just eat them!) with timed buffs.

local hs = craftler_homestead or {}
craftler_homestead = hs

local CAST_COOLDOWN = 3 -- seconds between casts
local MEAL_DURATION = 180 -- seconds a meal buff lasts

-- Per-player cast cooldown tracker: player_name -> last cast (seconds).
local cast_cooldowns = {}
-- Active meal buffs: player_name -> {stat, bonus, expires_at}.
local meal_buffs = {}

hs.CAST_COOLDOWN = CAST_COOLDOWN
hs.MEAL_DURATION = MEAL_DURATION

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

--- Current world time in seconds (mock-friendly via core.get_us_time).
local function now_sec()
	if core.get_us_time then
		return core.get_us_time() / 1e6
	end
	return os.time()
end

--- Water node names to scan for: known sources plus any registered node whose
--- groups include `water`.
local KNOWN_WATER = {
	"craftler_core:water_source",
	"default:water_source",
	"default:river_water_source",
	"default:water_flowing",
}

local function water_scan_names()
	local names = {}
	for _, n in ipairs(KNOWN_WATER) do names[#names + 1] = n end
	for name, def in pairs(core.registered_nodes or {}) do
		if def and def.groups and def.groups.water then
			names[#names + 1] = name
		end
	end
	return names
end

--- Returns the first water node pos within 6 blocks of `pos`, or nil.
local function find_nearby_water(pos)
	if not pos or not core.find_nodes_in_area then return nil end
	local found = core.find_nodes_in_area({x = pos.x - 6, y = pos.y - 3, z = pos.z - 6},
		{x = pos.x + 6, y = pos.y + 3, z = pos.z + 6}, water_scan_names())
	if found and #found > 0 then return found[1] end
	return nil
end

--- Sunken treasure pick: glow core / aether rune if registered, else scrap.
local function sunken_treasure()
	local candidates = {
		{"craftler_core:glow_core", "nodes"},
		{"craftler_rpg:rune_aether", "items"},
		{"craftler_structures:glow_core", "nodes"},
	}
	for _, c in ipairs(candidates) do
		local reg = c[2] == "items" and core.registered_items or core.registered_nodes
		if reg and reg[c[1]] then return c[1], 1 end
	end
	return "craftler_core:scrap", 3
end

-- ---------------------------------------------------------------------------
-- Fishing rod: right-click / use near water to cast a line
-- ---------------------------------------------------------------------------

--- Cast the fishing line. `water_override == true` skips the water scan
--- (used by unit tests). Returns (true, item_name) on a catch.
function hs.cast_fishing_line(player, water_override)
	if not player or not player.get_player_name then return false, "no player" end
	local pname = player:get_player_name()

	-- Short 3s cast cooldown per player.
	local now = now_sec()
	local last = cast_cooldowns[pname]
	if last and (now - last) < CAST_COOLDOWN then
		return false, "The line is still settling — wait a moment."
	end

	if not water_override then
		local pos = player.get_pos and player:get_pos()
		if not find_nearby_water(pos) then
			return false, "You need water within 6 blocks to fish here."
		end
	end
	cast_cooldowns[pname] = now

	-- Roll the catch: 60% fresh fish, 25% scrap, 15% sunken treasure.
	local roll = math.random()
	local item_name, count
	if roll < 0.60 then
		item_name, count = "craftler_homestead:fresh_fish", 1
	elseif roll < 0.85 then
		item_name, count = "craftler_core:scrap", 2
	else
		item_name, count = sunken_treasure()
	end

	local inv = player.get_inventory and player:get_inventory()
	if inv and inv.add_item then
		inv:add_item("main", item_name .. " " .. count)
	end
	if craftler_rpg and craftler_rpg.add_xp then
		craftler_rpg.add_xp(pname, 10)
	end
	if core.chat_send_player then
		core.chat_send_player(pname, ("You reeled in %d x %s (+10 XP)!")
			:format(count, item_name))
	end
	return true, item_name
end

core.register_craftitem("craftler_homestead:fishing_rod", {
	description = "Angler's Fishing Rod — Right-Click/Use near Water",
	inventory_image = "hs_fishing_rod.png",
	on_use = function(itemstack, user)
		hs.cast_fishing_line(user)
		return itemstack
	end,
	on_secondary_use = function(itemstack, user)
		hs.cast_fishing_line(user)
		return itemstack
	end,
})

core.register_craft({
	type = "shapeless",
	output = "craftler_homestead:fishing_rod",
	recipe = {"craftler_core:wood", "craftler_core:wood", "craftler_core:scrap"},
})

-- ---------------------------------------------------------------------------
-- Fresh river fish (edible, +3 HP)
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_homestead:fresh_fish", {
	description = "Fresh River Fish (edible, +3 HP)",
	inventory_image = "hs_fish.png",
	on_use = function(itemstack, user)
		if user and user.get_hp then
			local hp = user:get_hp() or 0
			if hp > 0 then user:set_hp(math.min(20, hp + 3)) end
		end
		itemstack:take_item(1)
		return itemstack
	end,
})

-- ---------------------------------------------------------------------------
-- Stat-boost meals (timed buffs, zero typing — just eat them!)
-- ---------------------------------------------------------------------------

hs.MEALS = {
	might_stew = {label = "Might Stew — +6 HP & +2 Might for 180s",
		short = "Might Stew", stat = "Might", heal = 6},
	arcane_tea = {label = "Arcane Tea — +5 HP & +2 Arcane for 180s",
		short = "Arcane Tea", stat = "Arcane", heal = 5},
	tech_espresso = {label = "Tech Espresso — +5 HP & +2 Tech for 180s",
		short = "Tech Espresso", stat = "Tech", heal = 5},
}

--- Active meal buff for a player: {stat, bonus = 2, expires_at} or nil.
function hs.get_meal_buff(player_name)
	local buff = meal_buffs[player_name]
	if not buff then return nil end
	if now_sec() >= buff.expires_at then
		meal_buffs[player_name] = nil
		return nil
	end
	return buff
end

--- Eat a stat-boost meal: heals HP and activates the 180s timed buff.
function hs.eat_meal(player, meal_id)
	if not player or not player.get_player_name then return false, "no player" end
	local def = hs.MEALS[meal_id]
	if not def then return false, "Unknown meal: " .. tostring(meal_id) end

	if player.get_hp and player.set_hp then
		local hp = player:get_hp() or 0
		if hp > 0 then
			player:set_hp(math.min(20, hp + def.heal))
		end
	end

	local buff = {stat = string.lower(def.stat), bonus = 2,
		expires_at = now_sec() + MEAL_DURATION}
	meal_buffs[player:get_player_name()] = buff

	if core.chat_send_player then
		core.chat_send_player(player:get_player_name(),
			("You savor a %s — +%d HP and +2 %s for %ds!")
			:format(def.short, def.heal, def.stat, MEAL_DURATION))
	end
	return true, buff
end

--- Build an edible item def that consumes 1 and activates the meal buff.
local function register_meal(item_name, meal_id, texture)
	core.register_craftitem("craftler_homestead:" .. item_name, {
		description = hs.MEALS[meal_id].label,
		inventory_image = texture,
		on_use = function(itemstack, user)
			if user then
				hs.eat_meal(user, meal_id)
			end
			itemstack:take_item(1)
			return itemstack
		end,
	})
end

register_meal("might_stew", "might_stew", "hs_stew.png")
register_meal("arcane_tea", "arcane_tea", "hs_tea.png")
register_meal("tech_espresso", "tech_espresso", "hs_espresso.png")

-- ---------------------------------------------------------------------------
-- Meal recipes
-- ---------------------------------------------------------------------------

core.register_craft({
	type = "shapeless",
	output = "craftler_homestead:might_stew",
	recipe = {"craftler_homestead:fresh_fish", "craftler_homestead:aether_berry"},
})

core.register_craft({
	type = "shapeless",
	output = "craftler_homestead:arcane_tea",
	recipe = {"craftler_homestead:healing_herb", "craftler_homestead:milk_bottle"},
})

core.register_craft({
	type = "shapeless",
	output = "craftler_homestead:tech_espresso",
	recipe = {"craftler_homestead:aether_berry", "craftler_core:scrap"},
})