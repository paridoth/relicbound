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

	-- Refresh the M38 set-bonus speed boost immediately (globalstep also
	-- re-syncs it) so equip/unequip changes apply without lag.
	rpg.refresh_set_speed(user)
	return itemstack
end

-- ---------------------------------------------------------------------------
-- Milestone M38: 3-piece armor set bonuses
-- ---------------------------------------------------------------------------

---Set bonus definitions, keyed by armor set id. A set activates when the
---player wears all 3 matching pieces (head/chest/boots).
rpg.ARMOR_SET_BONUSES = {
	scrap = {
		id = "scrap",
		name = "Scavenger's Fortitude",
		desc = "+4 armor & +15% scrap drops",
		bonus_armor = 4,
		scrap_bonus_pct = 15,
	},
	vault = {
		id = "vault",
		name = "Servo Overdrive",
		desc = "+20% movement speed & +2 ranged damage",
		speed_mult = 1.2,
		ranged_dmg_bonus = 2,
	},
	rune = {
		id = "rune",
		name = "Aether Regeneration",
		desc = "+1 HP every 5s & -2s skill cooldowns",
		regen_hp = 1,
		cooldown_reduction = 2,
	},
}

---Set id ("scrap"/"vault"/"rune") for an armor item name, or nil.
---(Lua 5.1 patterns lack alternation, so match against the set keys.)
local function set_of_item(item_name)
	local n = tostring(item_name)
	for set in pairs(rpg.ARMOR_SET_BONUSES) do
		if n:find("^craftler_rpg:armor_" .. set .. "_") then return set end
	end
	return nil
end

---Returns the active 3-piece set bonus for a player (a copy of the matching
---rpg.ARMOR_SET_BONUSES entry) or nil when no set is complete.
function rpg.get_active_set_bonus(player)
	local counts = {}
	for _, stack in pairs(rpg.get_equipped(player)) do
		if stack and not (stack.is_empty and stack:is_empty())
				and stack:get_name() ~= "" then
			local set = set_of_item(stack:get_name())
			if set then counts[set] = (counts[set] or 0) + 1 end
		end
	end
	for set, n in pairs(counts) do
		local def = rpg.ARMOR_SET_BONUSES[set]
		if n >= 3 and def then return def end
	end
	return nil
end

-- ---------------------------------------------------------------------------
-- Set-bonus globalsteps: speed boost (Vault), HP regen (Rune)
-- ---------------------------------------------------------------------------

-- Per-player session state of the physics_override speed boost we applied,
-- so re-syncing never compounds and other boosts (sprint 1.6, tycoon ramp
-- 2.5, flight) are left untouched while they are active.
local set_speed_applied = {}

---Re-apply (or clear) the Vault set's movement-speed boost for a player.
---Applies multiplicatively on top of the player's base override; never
---clobbers a stronger concurrent boost, and skips ghost-mode players so it
---cannot fight ghost/sprint physics.
function rpg.refresh_set_speed(player)
	local name = player:get_player_name()
	local bonus = rpg.get_active_set_bonus(player)
	local override = (player.get_physics_override
		and player:get_physics_override()) or {}
	local cur = tonumber(override.speed) or 1.0

	if bonus and bonus.speed_mult then
		if craftler_core and craftler_core.is_ghost(name) then return end
		local st = set_speed_applied[name]
		if not st then
			-- First activation: stack the multiplier on the current base.
			local base = (cur > 0.01) and cur or 1.0
			st = {mult = bonus.speed_mult, base = base}
			set_speed_applied[name] = st
			player:set_physics_override({speed = base * bonus.speed_mult})
		else
			-- Someone reset/clobbered our boost (sprint end, unequip mix,
			-- ghost toggle): re-sync to the recorded base multiplicatively.
			local target = st.base * bonus.speed_mult
			if cur < target - 0.01 then
				player:set_physics_override({speed = target})
			end
		end
	elseif set_speed_applied[name] then
		-- Set no longer complete: remove the boost, restoring base speed.
		local st = set_speed_applied[name]
		set_speed_applied[name] = nil
		if cur >= st.base - 0.01 and cur <= st.base * st.mult + 0.01 then
			player:set_physics_override({speed = st.base})
		end
	end
end

core.register_on_leaveplayer(function(player)
	set_speed_applied[player:get_player_name()] = nil
end)

local set_regen_timer = 0
local set_speed_timer = 0

core.register_globalstep(function(dtime)
	set_regen_timer = set_regen_timer + dtime
	set_speed_timer = set_speed_timer + dtime
	local do_regen = set_regen_timer >= 5
	if do_regen then set_regen_timer = 0 end
	local do_speed = set_speed_timer >= 0.5
	if do_speed then set_speed_timer = 0 end

	for _, player in ipairs(core.get_connected_players()) do
		if do_speed then rpg.refresh_set_speed(player) end
		if do_regen then
			local bonus = rpg.get_active_set_bonus(player)
			if bonus and bonus.regen_hp and bonus.regen_hp > 0 then
				local hp = player:get_hp()
				local props = player.get_properties
					and player:get_properties()
				local max_hp = (props and props.hp_max) or 20
				if hp and hp > 0 and hp < max_hp then
					player:set_hp(math.min(hp + bonus.regen_hp, max_hp))
				end
			end
		end
	end
end)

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
	-- M38: complete 3-piece sets grant flat bonus armor (e.g. Scrap +4).
	local set_bonus = rpg.get_active_set_bonus(player)
	if set_bonus and set_bonus.bonus_armor then
		total = total + set_bonus.bonus_armor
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