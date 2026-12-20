-- craftler_rpg/armor.lua: equippable armor (3 tiers x 3 slots). Pieces live
-- in a per-player detached inventory (one slot each) keyed "head", "chest",
-- "boots". Right-clicking / using an armor item swaps it into its slot,
-- returning the previously equipped piece to the main inventory. Incoming
-- damage is reduced by up to 60% based on total armor.

local rpg = craftler_rpg

local SLOTS = {"head", "chest", "boots"}

-- Base armor per piece; each tier stays inside its advertised range:
-- scrap 4..8, vault 8..14 (+Tech bonus), rune 10..16 (+Arcane bonus).
local ARMOR_DEFS = {
	["craftler_rpg:armor_scrap_helmet"] =
		{slot = "head", armor = 5, tier = "Scrap", desc = "Scrap Helmet"},
	["craftler_rpg:armor_scrap_chest"] =
		{slot = "chest", armor = 7, tier = "Scrap", desc = "Scrap Chestplate"},
	["craftler_rpg:armor_scrap_boots"] =
		{slot = "boots", armor = 4, tier = "Scrap", desc = "Scrap Boots"},

	["craftler_rpg:armor_vault_helmet"] =
		{slot = "head", armor = 9, tier = "Vault", desc = "Vault Tech Helmet"},
	["craftler_rpg:armor_vault_chest"] =
		{slot = "chest", armor = 14, tier = "Vault", desc = "Vault Tech Plate"},
	["craftler_rpg:armor_vault_boots"] =
		{slot = "boots", armor = 8, tier = "Vault", desc = "Vault Servo Boots"},

	["craftler_rpg:armor_rune_helmet"] =
		{slot = "head", armor = 11, tier = "Rune", desc = "Rune Hood"},
	["craftler_rpg:armor_rune_chest"] =
		{slot = "chest", armor = 16, tier = "Rune", desc = "Rune Robe"},
	["craftler_rpg:armor_rune_boots"] =
		{slot = "boots", armor = 10, tier = "Rune", desc = "Rune Walker Boots"},
}

-- ---------------------------------------------------------------------------
-- Detached equipment inventories (persist across sessions)
-- ---------------------------------------------------------------------------

---Return (creating if needed) the detached inventory holding this player's
---equipped armor. Each slot list is exactly one ItemStack.
local function get_equip_inv(player)
	local inv = core.get_detached_inventory(
		"craftler_rpg_equip_" .. player:get_player_name())
	for _, slot in ipairs(SLOTS) do
		if inv:get_size(slot) < 1 then
			inv:set_size(slot, 1)
		end
	end
	return inv
end

rpg.get_equip_inv = get_equip_inv

---Return a table {head = ItemStack|nil, chest = ..., boots = ...} with the
---currently equipped armor pieces (or nil when a slot is empty).
function rpg.get_equipped(player)
	local inv = get_equip_inv(player)
	local equipped = {}
	for _, slot in ipairs(SLOTS) do
		local stack = inv:get_stack(slot, 1)
		equipped[slot] = (stack and not stack:is_empty()) and stack or nil
	end
	return equipped
end

-- ---------------------------------------------------------------------------
-- Equipping
-- ---------------------------------------------------------------------------

---Consume one instance of `name` from the player (wielded stack first when
---the item is in hand, otherwise the main inventory). Returns true on success.
local function consume_one(user, name)
	if user:get_wielded_item():get_name() == name then
		user:set_wielded_item("")
		return true
	end
	local inv = user:get_inventory()
	if inv:contains_item("main", name) then
		inv:remove_item("main", name)
		return true
	end
	return false
end

---Equip the used armor piece into its slot, swapping the previously equipped
---piece back into the main inventory.
local function equip(user, itemstack)
	local name = itemstack and itemstack:get_name()
	local def = ARMOR_DEFS[name]
	if not def or not user then return itemstack end

	local inv = user:get_inventory()
	if not consume_one(user, name) then
		core.chat_send_player(user:get_player_name(),
			"[RPG] You need the armor in hand or in your inventory to equip it.")
		return itemstack
	end

	local eqinv = get_equip_inv(user)
	local old = eqinv:get_stack(def.slot, 1)
	eqinv:set_stack(def.slot, 1, core.ItemStack(name))

	if old and not old:is_empty() then
		inv:add_item("main", old)
	end

	core.chat_send_player(user:get_player_name(),
		("[RPG] Equipped %s (+%d armor)."):format(def.desc, def.armor))
	return itemstack
end

-- ---------------------------------------------------------------------------
-- Armor totals and damage reduction
-- ---------------------------------------------------------------------------

---Total armor of a player: base piece values + rarity bonuses ("bonus_armor"
---meta on loot-dropped pieces) + stat synergies (+1 per 4 Tech for Vault
---gear, +1 per 4 Arcane for Rune gear).
function rpg.get_total_armor(player)
	local stats = rpg.get_stats(player)
	local total = 0
	for _, stack in pairs(rpg.get_equipped(player)) do
		local def = ARMOR_DEFS[stack:get_name()]
		if def then
			local armor = def.armor
			armor = armor + (stack:get_meta():get_int("bonus_armor") or 0)
			if def.tier == "Vault" then
				armor = armor + math.floor(stats.tech / 4)
			elseif def.tier == "Rune" then
				armor = armor + math.floor(stats.arcane / 4)
			end
			total = total + armor
		end
	end
	return total
end

-- Incoming damage is mitigated by up to 60% (3% per armor point); hits also
-- consume one rarity charge of each equipped piece (shattering at zero).
core.register_on_player_hpchange(function(player, hp_change)
	if not player or hp_change >= 0 then return end
	local eqinv = rpg.get_equip_inv(player)
	for slot, stack in pairs(rpg.get_equipped(player)) do
		if rpg.consume_charge(stack) then
			eqinv:set_stack(slot, "")
			local reg = core.registered_items[stack:get_name()]
			core.chat_send_player(player:get_player_name(),
				("[RPG] Your %s shattered!")
				:format((reg and reg.description) or stack:get_name()))
		else
			eqinv:set_stack(slot, stack)
		end
	end
	local total = rpg.get_total_armor(player)
	if total <= 0 then return end
	local reduction = math.min(0.6, total * 0.03)
	return hp_change - hp_change * reduction
end, true)

-- ---------------------------------------------------------------------------
-- Item registration (right-click / use to equip)
-- ---------------------------------------------------------------------------

for item_name, def in pairs(ARMOR_DEFS) do
	local texture = item_name:sub(#"craftler_rpg:" + 1) .. ".png"
	core.register_craftitem(item_name, {
		description = def.desc,
		inventory_image = texture,
		on_use = function(itemstack, user)
			return equip(user, itemstack)
		end,
		on_secondary_use = function(itemstack, user)
			return equip(user, itemstack)
		end,
	})
end

core.log("action", "craftler_rpg armor subsystem loaded")