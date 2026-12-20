-- craftler_rpg/loot.lua: Diablo-style rarity loot, weapons with rolled
-- bonuses, loot crates, and the /give_loot command.

local rpg = craftler_rpg

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

local WEAPONS = {
	"craftler_rpg:rune_blade",
	"craftler_rpg:power_sledge",
	"craftler_rpg:scrap_rifle",
	"craftler_rpg:energy_blaster",
	"craftler_rpg:arcane_staff",
}

-- Equippable armor pieces (see armor.lua); ~35% of crate/loot drops are one
-- of these, rolled with a rarity-based "bonus_armor" meta.
local ARMOR = {
	"craftler_rpg:armor_scrap_helmet",
	"craftler_rpg:armor_scrap_chest",
	"craftler_rpg:armor_scrap_boots",
	"craftler_rpg:armor_vault_helmet",
	"craftler_rpg:armor_vault_chest",
	"craftler_rpg:armor_vault_boots",
	"craftler_rpg:armor_rune_helmet",
	"craftler_rpg:armor_rune_chest",
	"craftler_rpg:armor_rune_boots",
}

-- Rarity tiers, bonus damage ranges (min, max), and base drop weights for
-- crate tiers 1-3. Higher crate tiers shift odds toward better rarities.
local RARITIES = {
	{name = "Common", bonus = {0, 1}},
	{name = "Uncommon", bonus = {1, 2}},
	{name = "Rare", bonus = {2, 4}},
	{name = "Legendary", bonus = {4, 7}},
}

local CRATE_WEIGHTS = {
	{60, 35, 18, 7}, -- tier 1: mostly common
	{35, 40, 20, 5}, -- tier 2: better odds
	{15, 35, 35, 15}, -- tier 3: legendary hunting grounds
}

---Pick a rarity index (1..4) using tier-dependent weights.
local function roll_rarity(tier)
	local w = CRATE_WEIGHTS[tier] or CRATE_WEIGHTS[1]
	local total = 0
	for _, v in ipairs(w) do total = total + v end
	local roll = math.random(total)
	local acc = 0
	for i, v in ipairs(w) do
		acc = acc + v
		if roll <= acc then
			return i
		end
	end
	return #w
end

---Returns an ItemStack: ~35% of the time a rarity-rolled armor piece (with
---"bonus_armor" meta), otherwise one of the RPG weapons with rarity metadata
---set: rarity name ("Common"|"Uncommon"|"Rare"|"Legendary"), a colorized-style
---description (e.g. "[Rare] Overclocked Scrap Rifle (+4 DMG)"), and a
---"bonus_dmg" meta int.
function rpg.roll_loot(tier)
	tier = math.max(1, math.min(3, tier or 1))
	local rarity = RARITIES[roll_rarity(tier)]
	local bonus = math.random(rarity.bonus[1], rarity.bonus[2])

	-- ~35% of drops are armor pieces instead of weapons.
	if math.random(100) <= 35 then
		local stack = make_stack(ARMOR[math.random(#ARMOR)])
		if not stack then return nil end
		local reg = core.registered_items[stack:get_name()]
		local meta = stack:get_meta()
		local uses = (rpg.max_uses_for and rpg.max_uses_for(rarity.name)) or 80
		meta:set_string("rarity", rarity.name)
		meta:set_int("max_uses", uses)
		meta:set_int("bonus_armor", bonus)
		meta:set_string("description",
			("[%s] %s (+%d ARM, %d charges)"):format(rarity.name,
				(reg and reg.description) or "Armor", bonus, uses))
		return stack
	end

	local name = WEAPONS[math.random(#WEAPONS)]
	local stack = make_stack(name)
	if not stack then return nil end

	local reg = core.registered_items[name]
	local base_desc = (reg and reg.description) or "Weapon"

	local meta = stack:get_meta()
	local uses = (rpg.max_uses_for and rpg.max_uses_for(rarity.name)) or 80
	meta:set_string("rarity", rarity.name)
	meta:set_int("max_uses", uses)
	meta:set_int("bonus_dmg", bonus)
	meta:set_string("description",
		("[%s] %s (+%d DMG, %d charges)"):format(rarity.name, base_desc, bonus, uses))

	return stack
end

-- ---------------------------------------------------------------------------
-- Loot crate node
-- ---------------------------------------------------------------------------

core.register_node("craftler_rpg:loot_crate", {
	description = "Loot Crate",
	tiles = {"craftler_loot_crate.png"},
	groups = {choppy = 2, oddly_breakable_by_hand = 1},

	after_place_node = function(pos)
		core.swap_node(pos, {name = "craftler_rpg:loot_crate",
			param2 = math.random(1, 3)})
	end,

	on_rightclick = function(pos, node, clicker)
		local name = clicker:get_player_name()
		local stack = rpg.roll_loot(node.param2 or 1)
		if not stack then return end
		if not clicker:get_inventory():room_for_item("main", stack) then
			core.chat_send_player(name, "[RPG] Your inventory is full!")
			return
		end
		clicker:get_inventory():add_item("main", stack)
		local meta = stack:get_meta()
		core.chat_send_player(name, ("Received: %s"):format(
			meta:get_string("description")))
		core.swap_node(pos, {name = "air"})
	end,
})

-- ---------------------------------------------------------------------------
-- Lost Legendary Relic token
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_rpg:relic_token", {
	description = "Lost Legendary Relic",
	inventory_image = "craftler_relic_token.png",
	stack_max = 1,
	on_use = function(itemstack, user, pointed)
		local name = user:get_player_name()
		craftler_rpg.add_xp(name, 300)

		-- If the lore/factions mods are loaded, tie the relic into world lore.
		if craftler_lore and craftler_factions then
			local world = craftler_lore.get_world()
			local relics = world and world.relics
			if relics and #relics > 0 then
				local relic = relics[math.random(#relics)]
				for _, fac in ipairs(world.factions) do
					if fac.name == relic.origin_faction then
						craftler_factions.add_rep(name, fac.id, 25)
						break
					end
				end
				core.chat_send_player(name,
					("[RPG] You recovered a lost legendary relic: %s! "
					.. "%s welcomes you back (+25 reputation).")
					:format(relic.name, relic.origin_faction))
			else
				core.chat_send_player(name,
					"[RPG] The Lost Legendary Relic hums softly. (+300 XP)")
			end
		else
			core.chat_send_player(name,
				"[RPG] The Lost Legendary Relic hums softly. (+300 XP)")
		end

		itemstack:take_item()
		return itemstack
	end,
	on_secondary_use = function(itemstack, user, pointed)
		local name = user:get_player_name()
		craftler_rpg.add_xp(name, 300)

		if craftler_lore and craftler_factions then
			local world = craftler_lore.get_world()
			local relics = world and world.relics
			if relics and #relics > 0 then
				local relic = relics[math.random(#relics)]
				for _, fac in ipairs(world.factions) do
					if fac.name == relic.origin_faction then
						craftler_factions.add_rep(name, fac.id, 25)
						break
					end
				end
				core.chat_send_player(name,
					("[RPG] You recovered a lost legendary relic: %s! "
					.. "%s welcomes you back (+25 reputation).")
					:format(relic.name, relic.origin_faction))
			else
				core.chat_send_player(name,
					"[RPG] The Lost Legendary Relic hums softly. (+300 XP)")
			end
		else
			core.chat_send_player(name,
				"[RPG] The Lost Legendary Relic hums softly. (+300 XP)")
		end

		itemstack:take_item()
		return itemstack
	end,
})

-- ---------------------------------------------------------------------------
-- /give_loot [1|2|3] command
-- ---------------------------------------------------------------------------

core.register_chatcommand("give_loot", {
	description = "Receive a rolled rarity weapon (tier 1-3)",
	params = "<1|2|3>",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local tier = tonumber(param) or 1
		tier = math.max(1, math.min(3, math.floor(tier)))
		local stack = rpg.roll_loot(tier)
		if not stack then return false, "Loot roll failed." end
		player:get_inventory():add_item("main", stack)
		return true, "Received: " .. stack:get_name()
	end,
})

core.log("action", "craftler_rpg loot subsystem loaded")