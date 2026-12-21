-- craftler_rpg/forge.lua: M39 — Relic Forge (Horadric Cube Transmuter).
--   * Placeable craftler_rpg:relic_forge node with a right-click formspec.
--   * /forge <reforge|recharge|fuse> chat command for quick testing.
--   * Public API on craftler_rpg:
--       rpg.forge_reforge(player)  — reroll rarity/affixes (6 scrap)
--       rpg.forge_recharge(player) — halve weapon wear (4 scrap + 1 crystal)
--       rpg.forge_fuse(player)     — 3 Common weapons -> 1 Rare+ weapon

local rpg = craftler_rpg

local SCRAP = "craftler_core:scrap"
local RAD_CRYSTAL = "craftler_core:rad_crystal"

-- The five Relicbound RPG weapons (see init.lua / loot.lua).
local WEAPONS = {
	["craftler_rpg:rune_blade"] = true,
	["craftler_rpg:power_sledge"] = true,
	["craftler_rpg:scrap_rifle"] = true,
	["craftler_rpg:energy_blaster"] = true,
	["craftler_rpg:arcane_staff"] = true,
}

-- Rarity tiers with bonus-damage ranges, mirroring loot.lua.
local RARITY_TIERS = {
	{name = "Common", bonus = {0, 1}},
	{name = "Uncommon", bonus = {1, 2}},
	{name = "Rare", bonus = {2, 4}},
	{name = "Legendary", bonus = {4, 7}},
}

local function pick(list)
	return list[math.random(#list)]
end

---Counts one material in the player's main inventory.
local function count_item(player, name)
	local inv = player:get_inventory()
	if not inv then return 0 end
	local n = 0
	for _, stack in ipairs(inv:get_list("main") or {}) do
		if stack:get_name() == name then
			n = n + stack:get_count()
		end
	end
	return n
end

---Removes `cost` of a material from the player's main inventory.
local function take_item(player, name, cost)
	if cost <= 0 then return true end
	local inv = player:get_inventory()
	if not inv or not inv:contains_item("main", name .. " " .. cost) then
		return false
	end
	inv:remove_item("main", name .. " " .. cost)
	return true
end

---True when the wielded stack is a Relicbound weapon (registered RPG weapon
---or one carrying rarity metadata).
local function wielded_weapon(player)
	local stack = player:get_wielded_item()
	if not stack or stack:is_empty() then return nil end
	local meta = stack:get_meta()
	if WEAPONS[stack:get_name()] or meta:get_string("rarity") ~= "" then
		return stack
	end
	return nil
end

---Builds the loot-style description for a freshly rolled weapon.
local function describe(stack, rarity_name)
	local reg = core.registered_items[stack:get_name()]
	local name_part = (reg and reg.description) or "Weapon"
	local meta = stack:get_meta()
	local prefix = meta:get_string("affix_prefix")
	local suffix = meta:get_string("affix_suffix")
	if prefix ~= "" then name_part = prefix .. " " .. name_part end
	if suffix ~= "" then name_part = name_part .. " " .. suffix end
	local bonus_dmg = meta:get_int("bonus_dmg")
	local max_uses = meta:get_int("max_uses") + meta:get_int("bonus_max_uses")
	return ("[%s] %s (+%d DMG, %d charges)"):format(
		rarity_name, name_part, bonus_dmg, max_uses)
end

---Rerolls the rarity/affixes of a weapon itemstack in place (same item name,
---so it stays a valid wieldable weapon). Returns the new rarity name.
local function reroll_rarity(stack)
	local meta = stack:get_meta()
	local tier = RARITY_TIERS[math.random(#RARITY_TIERS)]
	local bonus = math.random(tier.bonus[1], tier.bonus[2])
	local affixed = tier.name == "Rare" or tier.name == "Legendary"
	local prefix = affixed and pick(rpg.AFFIX_PREFIXES) or nil
	local suffix = affixed and pick(rpg.AFFIX_SUFFIXES) or nil

	local bonus_dmg = bonus
	local extra_uses = 0
	if prefix then
		bonus_dmg = bonus_dmg + (prefix.dmg or 0)
		extra_uses = extra_uses + (prefix.uses or 0)
	end
	if suffix then
		bonus_dmg = bonus_dmg + (suffix.dmg or 0)
		extra_uses = extra_uses + (suffix.uses or 0)
	end

	meta:set_string("rarity", tier.name)
	meta:set_int("max_uses", rpg.max_uses_for(tier.name))
	if extra_uses > 0 then meta:set_int("bonus_max_uses", extra_uses) end
	meta:set_int("bonus_dmg", bonus_dmg)
	if prefix then
		meta:set_string("affix_prefix", prefix.name)
	else
		meta:set_string("affix_prefix", "")
	end
	if suffix then
		meta:set_string("affix_suffix", suffix.name)
	else
		meta:set_string("affix_suffix", "")
	end
	local lifesteal = (prefix and prefix.lifesteal or 0)
		+ (suffix and suffix.lifesteal or 0)
	if lifesteal > 0 then meta:set_int("affix_lifesteal", lifesteal) end
	meta:set_string("description", describe(stack, tier.name))
	return tier.name
end

---True when a stack is a Common-rarity Relicbound weapon.
local function is_common_weapon(stack)
	if not stack or stack:is_empty() then return false end
	if not WEAPONS[stack:get_name()] then return false end
	return stack:get_meta():get_string("rarity") == "Common"
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

---Reforge Rarity: rerolls the wielded weapon's rarity/affixes for 6 scrap.
function rpg.forge_reforge(player)
	if not player then return false, "No player." end
	local stack = wielded_weapon(player)
	if not stack then
		return false, "Wield a Relicbound weapon to reforge."
	end
	if count_item(player, SCRAP) < 6 then
		return false, "Reforge needs 6 scrap (you have "
			.. count_item(player, SCRAP) .. ")."
	end
	if not take_item(player, SCRAP, 6) then
		return false, "Reforge needs 6 scrap."
	end
	reroll_rarity(stack)
	player:set_wielded_item(stack)
	core.sound_play("craftler_levelup", {to_player = player:get_player_name(),
		gain = 0.4}, true)
	return true, ("The Relic Forge crackles! Your weapon is reforged: %s.")
		:format(stack:get_meta():get_string("description"):match("^[^\n]+"))
end

---Recharge Relic: halves the wielded weapon's wear for 4 scrap + 1 rad crystal.
function rpg.forge_recharge(player)
	if not player then return false, "No player." end
	local stack = wielded_weapon(player)
	if not stack then
		return false, "Wield a Relicbound weapon to recharge."
	end
	if count_item(player, SCRAP) < 4 then
		return false, "Recharge needs 4 scrap (you have "
			.. count_item(player, SCRAP) .. ")."
	end
	if count_item(player, RAD_CRYSTAL) < 1 then
		return false, "Recharge needs 1 rad crystal."
	end
	local wear = stack:get_wear() or 0
	if wear <= 0 then
		return false, "That weapon is already fully charged."
	end
	if not take_item(player, SCRAP, 4) or not take_item(player, RAD_CRYSTAL, 1) then
		return false, "Recharge needs 4 scrap + 1 rad crystal."
	end
	stack:set_wear(math.floor(wear / 2))
	player:set_wielded_item(stack)
	core.sound_play("craftler_levelup", {to_player = player:get_player_name(),
		gain = 0.4}, true)
	return true, ("The rad crystal hums — charges restored (%d wear remaining).")
		:format(stack:get_wear())
end

---Fuse 3 Common weapons -> 1 guaranteed Rare or Legendary weapon (affixed).
function rpg.forge_fuse(player)
	if not player then return false, "No player." end
	local inv = player:get_inventory()
	if not inv then return false, "No inventory." end
	local fused = 0
	for _, stack in ipairs(inv:get_list("main") or {}) do
		while is_common_weapon(stack) and fused < 3 do
			inv:remove_item("main", stack:get_name() .. " 1")
			fused = fused + 1
		end
	end
	if fused < 3 then
		return false, ("Fusion needs 3 Common weapons (found %d).")
			:format(fused)
	end

	-- Guaranteed Rare+: reroll tier-3 loot until we get Rare or Legendary.
	local relic
	for _ = 1, 500 do
		local candidate = rpg.roll_loot(3)
		if candidate and WEAPONS[candidate:get_name()] then
			local rarity = candidate:get_meta():get_string("rarity")
			if rarity == "Rare" or rarity == "Legendary" then
				relic = candidate
				break
			end
		end
	end
	if not relic then
		return false, "The forge sputters — the relics refuse to merge."
	end
	if not inv:room_for_item("main", relic) then
		return false, "Your pack is full — the fused relic burns in the forge!"
	end
	inv:add_item("main", relic)
	core.sound_play("craftler_levelup", {to_player = player:get_player_name(),
		gain = 0.6}, true)
	return true, ("Three weapons melt into one: %s")
		:format(relic:get_meta():get_string("description"):match("^[^\n]+"))
end

-- ---------------------------------------------------------------------------
-- Relic Forge node + formspec UI
-- ---------------------------------------------------------------------------

local FORGE_ACTIONS = {
	reforge = function(player) return rpg.forge_reforge(player) end,
	recharge = function(player) return rpg.forge_recharge(player) end,
	fuse = function(player) return rpg.forge_fuse(player) end,
}

local function forge_formspec(player)
	return ("size[7,6.2]"
		.. "label[0.4,0.3;== Relic Forge (Horadric Cube) ==]"
		.. ("label[0.4,1.0;Scrap: %d  Rad Crystal: %d]")
			:format(count_item(player, SCRAP), count_item(player, RAD_CRYSTAL))
		.. "button[0.5,1.8;6,0.9;forge_reforge;Reforge Rarity (wield weapon; 6 scrap)]"
		.. "button[0.5,2.9;6,0.9;forge_recharge;Recharge Relic (wield weapon; 4 scrap + 1 crystal)]"
		.. "button[0.5,4.0;6,0.9;forge_fuse;Fuse 3 Common Weapons -> Rare+]")
end

core.register_node("craftler_rpg:relic_forge", {
	description = "Relic Forge",
	tiles = {"craftler_tech_bench.png"},
	is_ground_content = false,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
	light_source = 7,

	on_rightclick = function(_pos, _node, clicker)
		if clicker and clicker:is_player() then
			core.show_formspec(clicker:get_player_name(),
				"craftler_rpg:forge", forge_formspec(clicker))
		end
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_rpg:forge" then return end
	if not player or not player:is_player() then return end
	local name = player:get_player_name()
	for action, fn in pairs(FORGE_ACTIONS) do
		if fields["forge_" .. action] then
			local ok, msg = fn(player)
			core.chat_send_player(name, (ok and "[Forge] " or "[Forge] ")
				.. tostring(msg))
		end
	end
end)

-- ---------------------------------------------------------------------------
-- /forge command + crafting recipe
-- ---------------------------------------------------------------------------

core.register_chatcommand("forge", {
	description = "Use the Relic Forge: /forge <reforge|recharge|fuse>",
	params = "<reforge|recharge|fuse>",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local action = (param or ""):match("%S+")
		local fn = action and FORGE_ACTIONS[action:lower()]
		if not fn then
			return true, "Relic Forge uses: /forge reforge | recharge | fuse"
		end
		local ok, msg = fn(player)
		return ok, tostring(msg)
	end,
})

core.register_craft({
	output = "craftler_rpg:relic_forge",
	recipe = {
		{"craftler_core:scrap", "craftler_core:rad_crystal",
			"craftler_core:scrap"},
		{"craftler_core:cobble", "craftler_core:scrap",
			"craftler_core:cobble"},
		{"craftler_core:cobble", "craftler_core:cobble", "craftler_core:cobble"},
	},
})

core.log("action", "craftler_rpg relic forge subsystem loaded")