-- craftler_rpg/armor.lua: equippable armor (3 tiers x 3 slots). Pieces live
-- in a per-player detached inventory (one slot each) keyed "head", "chest",
-- "boots". Right-clicking / using an armor item swaps it into its slot,
-- returning the previously equipped piece to the main inventory. Incoming
-- damage is reduced by up to 60% based on total armor.

local rpg = craftler_rpg

local SLOTS = {"head", "chest", "boots"}

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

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
-- Per-player equipment persistence (stored directly in player meta)
-- ---------------------------------------------------------------------------

local function slot_meta_key(slot)
	return "rpg_eq_" .. slot
end

local function get_slot_stack(player, slot)
	local raw = player:get_meta():get_string(slot_meta_key(slot))
	if not raw or raw == "" then return nil end
	local stack = make_stack(raw)
	if not stack or (stack.is_empty and stack:is_empty()) or stack:get_name() == "" then
		return nil
	end
	return stack
end

local function set_slot_stack(player, slot, stack)
	if not stack or (stack.is_empty and stack:is_empty()) or stack == "" then
		player:get_meta():set_string(slot_meta_key(slot), "")
		return
	end
	if type(stack) == "string" then
		player:get_meta():set_string(slot_meta_key(slot), stack)
		return
	end
	local str = stack.to_string and stack:to_string() or stack:get_name()
	player:get_meta():set_string(slot_meta_key(slot), str)
end

---Return a lightweight equipment accessor compatible with get_equipped/tests.
local function get_equip_inv(player)
	return {
		get_size = function() return 1 end,
		set_size = function() return true end,
		get_stack = function(_, slot)
			return get_slot_stack(player, slot) or make_stack("")
		end,
		set_stack = function(_, slot, idx_or_stack, maybe_stack)
			local st = maybe_stack ~= nil and maybe_stack or idx_or_stack
			set_slot_stack(player, slot, st)
		end,
	}
end

rpg.get_equip_inv = get_equip_inv

---Return a table {head = ItemStack|nil, chest = ..., boots = ...} with the
---currently equipped armor pieces (or nil when a slot is empty).
function rpg.get_equipped(player)
	local equipped = {}
	for _, slot in ipairs(SLOTS) do
		equipped[slot] = get_slot_stack(player, slot)
	end
	return equipped
end

-- ---------------------------------------------------------------------------
-- Equipping
-- ---------------------------------------------------------------------------

---Equip the used armor piece into its slot, swapping the previously equipped
---piece back into the main inventory (preserving rarity metadata & wear).
local function equip(user, itemstack)
	local name = itemstack and itemstack:get_name()
	local def = ARMOR_DEFS[name]
	if not def or not user then return itemstack end

	local inv = user:get_inventory()
	local old = get_slot_stack(user, def.slot)

	-- Clone 1 piece from the held stack so rarity bonuses & wear carry over.
	local equipped_copy = itemstack.peek_item and itemstack:peek_item(1)
		or make_stack(itemstack.to_string and itemstack:to_string() or name)
	if equipped_copy and equipped_copy.set_count then
		equipped_copy:set_count(1)
	end
	itemstack:take_item(1)
	set_slot_stack(user, def.slot, equipped_copy)

	if old and (not old.is_empty or not old:is_empty()) and inv then
		local leftover = inv:add_item("main", old)
		if leftover and leftover.is_empty and not leftover:is_empty() then
			local pos = user:get_pos()
			if pos then core.add_item(pos, leftover) end
		end
	end

	local bonus = (equipped_copy and equipped_copy.get_meta
		and equipped_copy:get_meta():get_int("bonus_armor")) or 0
	core.chat_send_player(user:get_player_name(),
		("[RPG] Equipped %s (+%d armor)."):format(def.desc, def.armor + bonus))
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
	if not player or hp_change >= 0 then return hp_change end
	for slot, stack in pairs(rpg.get_equipped(player)) do
		local broken_name = stack:get_name()
		if rpg.consume_charge(stack) then
			set_slot_stack(player, slot, nil)
			local reg = core.registered_items[broken_name]
			core.chat_send_player(player:get_player_name(),
				("[RPG] Your %s shattered!")
				:format((reg and reg.description) or broken_name))
		else
			set_slot_stack(player, slot, stack)
		end
	end
	local total = rpg.get_total_armor(player)
	if total <= 0 then return hp_change end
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