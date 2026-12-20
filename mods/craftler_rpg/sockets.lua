-- craftler_rpg/sockets.lua: weapon rune socketing (Milestone 33). Socketable
-- runes are embedded into the wielded weapon's item_meta, granting permanent
-- bonuses. The /socket chat command performs the embedding; /give_runes hands
-- out all four runes for testing. The Vampiric Rune heals +2 HP on hit via
-- rpg.vampiric_heal(), which init.lua (bolt entity) and skills.lua call.

local rpg = craftler_rpg

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

-- Socketable rune catalogue, keyed by item short name.
local SOCKETABLE = {
	rune_vampiric = {label = "Vampiric Rune", bonus_dmg = 0, heal_on_hit = 2},
	rune_shock    = {label = "Tesla Core",     bonus_dmg = 3},
	rune_frost    = {label = "Frost Rune",     bonus_dmg = 2},
	rune_arcane   = {label = "Aether Core",    bonus_dmg = 3,
		repair_charges = 10},
}

for key, def in pairs(SOCKETABLE) do
	core.register_craftitem("craftler_rpg:" .. key, {
		description = def.label,
		inventory_image = key .. ".png",
	})
end

core.register_craftitem("craftler_rpg:vault_keycard", {
	description = "Vault Master Keycard",
	inventory_image = "craftler_keycard.png",
})

-- Vampiric lifesteal: heals the player when their wielded weapon carries the
-- socketed Vampiric Rune. `hits` lets skills heal per enemy struck (default 1).
function rpg.vampiric_heal(name, hits)
	local player = core.get_player_by_name(name)
	if not player then return end
	local wielded = player:get_wielded_item()
	if not wielded or wielded:is_empty() then return end
	local meta = wielded:get_meta()
	if meta:get_string("socket_rune") ~= "rune_vampiric" then return end
	local def = SOCKETABLE.rune_vampiric
	local heal = (def.heal_on_hit or 2) * math.max(hits or 1, 0)
	if heal < 1 then return end
	local props = player:get_properties()
	local max_hp = (props and props.hp_max) or 20
	player:set_hp(math.min(player:get_hp() + heal, max_hp))
end

-- ---------------------------------------------------------------------------
-- Socket embedding
-- ---------------------------------------------------------------------------

local function apply_socket_description(wielded, weapon_name, rune_label)
	local meta = wielded:get_meta()
	local def = core.registered_items[weapon_name]
	local current = meta:get_string("description")
	if current == "" then
		current = (def and def.description) or weapon_name
	end
	current = current:gsub("\n%[Socket: [^\n]+%]", "")
	meta:set_string("description", ("%s\n[Socket: %s]"):format(current, rune_label))
end

---Embed a rune into the wielded weapon: writes socket_rune + bonus_dmg into
---the item meta, refreshes the description with '[Socket: <Rune>]', repairs
---charges for Aether Cores, and consumes one rune. Returns ok, message.
local function embed_rune(player_name)
	local player = core.get_player_by_name(player_name)
	if not player then return false, "Player not found." end

	local wielded = player:get_wielded_item()
	if not wielded or wielded:get_name() == "" then
		return false, "Wield a weapon first (then use /socket)."
	end
	local weapon = wielded:get_name()
	if SOCKETABLE[weapon:match("^craftler_rpg:(.+)$") or ""] then
		return false, "Wield your weapon in hand (keep the rune in your inventory), then run /socket."
	end

	-- Find the first socketable rune in the main inventory.
	local inv = player:get_inventory()
	local list = (inv and inv:get_list("main")) or {}
	local rune_name
	for _, stack in ipairs(list) do
		if stack then
			local short = stack:get_name():match("^craftler_rpg:(.+)$")
			if short and SOCKETABLE[short] then
				rune_name = stack:get_name()
				break
			end
		end
	end
	if not rune_name then
		return false, "No socketable rune in your inventory!"
	end

	local rune_key = rune_name:match("^craftler_rpg:(.+)$")
	local def = SOCKETABLE[rune_key]

	-- Consume exactly one rune (remove_item returns the removed ItemStack!).
	local removed = inv:remove_item("main", rune_name .. " 1")
	if not removed or (removed.is_empty and removed:is_empty()) then
		return false, "Could not take the rune from your inventory."
	end

	-- Embed into the weapon's meta and apply the damage bonus.
	local meta = wielded:get_meta()
	local prev_rune = meta:get_string("socket_rune")
	if prev_rune ~= "" and SOCKETABLE[prev_rune] then
		local prev_bonus = SOCKETABLE[prev_rune].bonus_dmg or 0
		if prev_bonus > 0 then
			meta:set_int("bonus_dmg", math.max(0, meta:get_int("bonus_dmg") - prev_bonus))
		end
	end
	meta:set_string("socket_rune", rune_key)
	local bonus = def.bonus_dmg or 0
	if bonus > 0 then
		meta:set_int("bonus_dmg", meta:get_int("bonus_dmg") + bonus)
	end
	-- Aether Core: restores charges by reducing weapon wear.
	if def.repair_charges and def.repair_charges > 0 then
		local max_uses = meta:get_int("max_uses")
		if max_uses < 1 and rpg.max_uses_for then
			max_uses = rpg.max_uses_for(meta:get_string("rarity")) or 80
		end
		if max_uses > 0 then
			local wear_per_use = math.floor(65535 / max_uses)
			if wielded.get_wear and wielded.set_wear then
				wielded:set_wear(math.max(0,
					wielded:get_wear() - wear_per_use * def.repair_charges))
			elseif wielded.add_wear then
				wielded:add_wear(-wear_per_use * def.repair_charges)
			end
		end
	end

	apply_socket_description(wielded, weapon, def.label)
	player:set_wielded_item(wielded)

	local note = bonus > 0 and (" +%d DMG"):format(bonus) or ""
	if def.heal_on_hit and def.heal_on_hit > 0 then
		note = note .. (" (heals +%d HP on hit)")
			:format(def.heal_on_hit)
	end
	if def.repair_charges then
		note = note .. (" (restores %d charges)")
			:format(def.repair_charges)
	end
	return true, ("Socketed %s into your %s%s!"):format(def.label,
		weapon, note)
end

core.register_chatcommand("socket", {
	description = "Embed a socketable rune into your wielded weapon.",
	func = function(name)
		return embed_rune(name)
	end,
})

core.register_chatcommand("give_runes", {
	description = "Receive all four socketable runes for testing.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		for key in pairs(SOCKETABLE) do
			player:get_inventory():add_item("main",
				make_stack("craftler_rpg:" .. key))
		end
		return true, ("Runes added: %s. Wield a weapon and use /socket!")
			:format(table.concat((function()
				local labels = {}
				for _, def in pairs(SOCKETABLE) do
					labels[#labels + 1] = def.label
				end
				return labels
			end)(), ", "))
	end,
})

core.log("action", "craftler_rpg sockets subsystem loaded")