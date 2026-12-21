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

-- ---------------------------------------------------------------------------
-- M37: Diablo-style prefix & suffix affixes
-- ---------------------------------------------------------------------------

-- Prefix table: each entry may add flat "dmg", flat "armor", a lifesteal
-- flag, or bonus "uses" (extra charges granted via the bonus_max_uses meta).
rpg.AFFIX_PREFIXES = {
	{name = "Voltaic", dmg = 2},
	{name = "Vampiric", lifesteal = 1},
	{name = "Overclocked", dmg = 1, uses = 10},
	{name = "Runeforged", dmg = 2, armor = 2},
	{name = "Aetherial", dmg = 2, armor = 2},
}

rpg.AFFIX_SUFFIXES = {
	{name = "of Leeching", lifesteal = 1},
	{name = "of the Titan", dmg = 2, armor = 2},
	{name = "of Haste", dmg = 1},
	{name = "of Warding", armor = 2},
	{name = "of Endurance", uses = 15},
}

---Roll a random affix (table entry) from an affix list.
local function roll_affix(list)
	return list[math.random(#list)]
end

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

---Dwarf Fortress-style one-line provenance for legendary artifacts:
---"Forged by <leader> of <faction> during the <epoch>." Pulls maker and era
---straight out of craftler_lore's chronicle when available.
local function make_provenance()
	if not (craftler_lore and craftler_lore.get_world) then return nil end
	local ok, world = pcall(craftler_lore.get_world)
	if not ok or type(world) ~= "table" then return nil end
	local factions = world.factions
	if type(factions) ~= "table" or #factions == 0 then return nil end
	local fac = factions[math.random(#factions)]
	local epoch = "Wasteland Age"
	if type(world.epochs) == "table" and #world.epochs > 0 then
		epoch = world.epochs[math.random(#world.epochs)].name or epoch
	end
	-- "during the The Collapse" reads badly; drop a leading "The ".
	epoch = tostring(epoch):gsub("^The ", "")
	return ("Forged by %s of %s during the %s."):format(
		tostring(fac.leader or "an unknown smith"), tostring(fac.name), epoch)
end

---Returns an ItemStack: ~35% of the time a rarity-rolled armor piece (with
---"bonus_armor" meta), otherwise one of the RPG weapons with rarity metadata
---set: rarity name ("Common"|"Uncommon"|"Rare"|"Legendary"), a colorized-style
---description (e.g. "[Rare] Voltaic Rune Blade of Haste (+6 DMG, 32 charges)"),
---and a "bonus_dmg" meta int. Rare/Legendary drops also roll Diablo-style
---prefix/suffix affixes (AFFIX_PREFIXES / AFFIX_SUFFIXES); Legendaries carry
---a Dwarf Fortress-style "provenance" lore line.
function rpg.roll_loot(tier)
	tier = math.max(1, math.min(3, tier or 1))
	local rarity = RARITIES[roll_rarity(tier)]
	local bonus = math.random(rarity.bonus[1], rarity.bonus[2])

	-- M37: Rare+ drops get a prefix and suffix rolled onto the item.
	local affixed = rarity.name == "Rare" or rarity.name == "Legendary"
	local prefix = affixed and roll_affix(rpg.AFFIX_PREFIXES) or nil
	local suffix = affixed and roll_affix(rpg.AFFIX_SUFFIXES) or nil

	-- ~35% of drops are armor pieces instead of weapons.
	if math.random(100) <= 35 then
		local stack = make_stack(ARMOR[math.random(#ARMOR)])
		if not stack then return nil end
		local reg = core.registered_items[stack:get_name()]
		local meta = stack:get_meta()
		local uses = (rpg.max_uses_for and rpg.max_uses_for(rarity.name)) or 80
		local bonus_armor = bonus
		local bonus_dmg = 0
		local extra_uses = 0
		if prefix then
			bonus_armor = bonus_armor + (prefix.armor or 0)
			bonus_dmg = bonus_dmg + (prefix.dmg or 0)
			extra_uses = extra_uses + (prefix.uses or 0)
		end
		if suffix then
			bonus_armor = bonus_armor + (suffix.armor or 0)
			bonus_dmg = bonus_dmg + (suffix.dmg or 0)
			extra_uses = extra_uses + (suffix.uses or 0)
		end
		meta:set_string("rarity", rarity.name)
		meta:set_int("max_uses", uses)
		if extra_uses > 0 then meta:set_int("bonus_max_uses", extra_uses) end
		meta:set_int("bonus_armor", bonus_armor)
		if bonus_dmg > 0 then meta:set_int("bonus_dmg", bonus_dmg) end
		local name_part = (reg and reg.description) or "Armor"
		if prefix then
			meta:set_string("affix_prefix", prefix.name)
			name_part = prefix.name .. " " .. name_part
		end
		if suffix then meta:set_string("affix_suffix", suffix.name) end
		local lifesteal = (prefix and prefix.lifesteal or 0)
			+ (suffix and suffix.lifesteal or 0)
		if lifesteal > 0 then meta:set_int("affix_lifesteal", lifesteal) end
		local desc = ("[%s] %s%s (+%d ARM, %d charges)"):format(
				rarity.name, name_part,
				suffix and (" " .. suffix.name) or "", bonus_armor,
				uses + extra_uses)
		meta:set_string("description", desc)
		return stack
	end

	local name = WEAPONS[math.random(#WEAPONS)]
	local stack = make_stack(name)
	if not stack then return nil end

	local reg = core.registered_items[name]
	local base_desc = (reg and reg.description) or "Weapon"

	local meta = stack:get_meta()
	local uses = (rpg.max_uses_for and rpg.max_uses_for(rarity.name)) or 80
	local bonus_dmg = bonus
	local bonus_armor = 0
	local extra_uses = 0
	if prefix then
		bonus_dmg = bonus_dmg + (prefix.dmg or 0)
		bonus_armor = bonus_armor + (prefix.armor or 0)
		extra_uses = extra_uses + (prefix.uses or 0)
	end
	if suffix then
		bonus_dmg = bonus_dmg + (suffix.dmg or 0)
		bonus_armor = bonus_armor + (suffix.armor or 0)
		extra_uses = extra_uses + (suffix.uses or 0)
	end
	meta:set_string("rarity", rarity.name)
	meta:set_int("max_uses", uses)
	if extra_uses > 0 then meta:set_int("bonus_max_uses", extra_uses) end
	meta:set_int("bonus_dmg", bonus_dmg)
	if bonus_armor > 0 then meta:set_int("bonus_armor", bonus_armor) end
	local name_part = base_desc
	if prefix then
		meta:set_string("affix_prefix", prefix.name)
		name_part = prefix.name .. " " .. name_part
	end
	if suffix then meta:set_string("affix_suffix", suffix.name) end
	local lifesteal = (prefix and prefix.lifesteal or 0)
		+ (suffix and suffix.lifesteal or 0)
	if lifesteal > 0 then meta:set_int("affix_lifesteal", lifesteal) end

	local desc = ("[%s] %s%s (+%d DMG, %d charges)"):format(
		rarity.name, name_part,
			suffix and (" " .. suffix.name) or "", bonus_dmg,
			uses + extra_uses)

	-- M37: legendary artifacts get Dwarf Fortress-style provenance lore.
	if rarity.name == "Legendary" then
		local prov = make_provenance()
		if prov then
			meta:set_string("provenance", prov)
			desc = desc .. "\n" .. prov
		end
	end

	meta:set_string("description", desc)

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