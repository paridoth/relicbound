-- craftler_rpg/skills.lua: Diablo-style active skills. Three skill items can
-- be cast from the hotbar (right-click / use) or via /skill <name>. Each has
-- a per-player cooldown; area damage is applied with punch() so mobs_redo
-- enemies take knockback + damage naturally.

local rpg = craftler_rpg

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

local function now_seconds()
	if core.get_us_time then
		return core.get_us_time() / 1e6
	end
	return os.time()
end

-- [player name] = { [skill key] = ready-at time }
local cooldowns = {}

local SKILLS = {
	slam = {label = "Power Slam", item = "craftler_rpg:skill_slam", cd = 6},
	emp = {label = "EMP Pulse", item = "craftler_rpg:skill_emp", cd = 8},
	nova = {label = "Arcane Nova", item = "craftler_rpg:skill_nova", cd = 10},
}

---True if the object is a mobs_redo entity named `entity_name`.
local function is_entity(obj, entity_name)
	local ok, ent = pcall(function() return obj:get_luaentity() end)
	return ok and ent ~= nil and ent.name == entity_name
end

---Damage every mob within `radius` of the player. dmg_fn(obj) returns the
---fleshy damage dealt to that specific mob. Returns the number of hits.
local function damage_mobs_aoe(player, radius, dmg_fn)
	local pos = player:get_pos()
	if not pos then return 0 end
	local hits = 0
	for _, obj in ipairs(core.get_objects_inside_radius(pos, radius)) do
		if obj ~= player and not obj:is_player() then
			local hp = obj:get_hp()
			if hp and hp > 0 then
				obj:punch(player, 1.0, {
					full_punch_interval = 1.0,
					damage_groups = {fleshy = dmg_fn(obj)},
				})
				hits = hits + 1
			end
		end
	end
	return hits
end

-- Distinct particle burst look per skill (one-shot colored sparkle puff).
local BURST_FX = {
	slam = {texture = "fx_dust_orange.png", spread = 1.0},
	emp = {texture = "fx_burst_cyan.png", spread = 1.6},
	nova = {texture = "fx_burst_violet.png", spread = 1.2},
}

---Spawn a brief, distinct-colored particle burst around the player.
local function cast_burst(player, key)
	local fx = BURST_FX[key]
	local pos = player:get_pos()
	if not fx or not pos then return end
	core.add_particlespawner({
		amount = 36,
		time = 0.25,
		minpos = {x = pos.x - 0.4, y = pos.y, z = pos.z - 0.4},
		maxpos = {x = pos.x + 0.4, y = pos.y + 1.6, z = pos.z + 0.4},
		minvel = {x = -fx.spread * 2, y = 1.0, z = -fx.spread * 2},
		maxvel = {x = fx.spread * 2, y = fx.spread * 3, z = fx.spread * 2},
		minexptime = 0.4, maxexptime = 0.9,
		minsize = 3, maxsize = 6,
		collisiondetection = false,
		texture = fx.texture,
		glow = 6,
	})
end

---Cast a skill for a player; returns success and a message.
local function cast_skill(key, player)
	local skill = SKILLS[key]
	if not skill then return false, "Unknown skill." end

	local name = player:get_player_name()
	if craftler_core and craftler_core.is_ghost(name) then
		return false, "Ghosts cannot harm creatures!"
	end
	local now = now_seconds()
	cooldowns[name] = cooldowns[name] or {}
	local until_time = cooldowns[name][key] or 0
	if now < until_time then
		return false, ("On cooldown: %.1fs remaining."):format(until_time - now)
	end
	-- Aether Regeneration set bonus (Rune 3/3): -2s skill cooldowns.
	local cd = skill.cd
	if rpg.get_active_set_bonus then
		local set_bonus = rpg.get_active_set_bonus(player)
		if set_bonus and set_bonus.cooldown_reduction and set_bonus.cooldown_reduction > 0 then
			cd = math.max(1, cd - set_bonus.cooldown_reduction)
		end
	end
	cooldowns[name][key] = now + cd
	core.sound_play("craftler_skill", {pos = player:get_pos(), gain = 0.6,
		max_hear_distance = 16}, true)
	cast_burst(player, key)

	local stats = rpg.get_stats(player)
	local hits = 0

	if key == "slam" then
		-- Power Slam: heavy blow to everything adjacent.
		hits = damage_mobs_aoe(player, 4.5, function()
			return 8 + stats.might * 2
		end)
	elseif key == "emp" then
		-- EMP Pulse: tech shockwave; double damage vs Vault Bots.
		hits = damage_mobs_aoe(player, 6, function(obj)
			local dmg = 6 + stats.tech * 2.5
			if is_entity(obj, "craftler_rpg:vault_bot") then
				dmg = dmg * 2
			end
			return dmg
		end)
	elseif key == "nova" then
		-- Arcane Nova: heal self, then burst arcane damage outward.
		local heal = 4 + stats.arcane
		local props = player:get_properties()
		local max_hp = (props and props.hp_max) or 20
		player:set_hp(math.min(player:get_hp() + heal, max_hp))
		-- Arcane Capacitor buff: +4 AoE lightning splash on magic skills.
		local splash = (rpg.get_magic_splash and rpg.get_magic_splash(name)) or 0
		hits = damage_mobs_aoe(player, 5, function()
			return 5 + stats.arcane * 2 + splash
		end)
	end

	-- Vampiric Rune on the wielded weapon: +2 HP per enemy struck.
	if hits > 0 and rpg.vampiric_heal then
		rpg.vampiric_heal(name, hits)
	end

	core.chat_send_player(name, ("[Skill] %s hits %d target(s)."):format(
		skill.label, hits))
	return true, ("%s! (%d hits)"):format(skill.label, hits)
end

core.register_on_leaveplayer(function(player)
	cooldowns[player:get_player_name()] = nil
end)

-- ---------------------------------------------------------------------------
-- Skill items (use from hotbar or right-click in inventory)
-- ---------------------------------------------------------------------------

for key, skill in pairs(SKILLS) do
	local texture = skill.item:sub(#"craftler_rpg:" + 1) .. ".png"
	core.register_craftitem(skill.item, {
		description = skill.label .. " Scroll (CD " .. skill.cd .. "s)",
		inventory_image = texture,
		on_use = function(itemstack, user)
			cast_skill(key, user)
			return itemstack
		end,
		on_secondary_use = function(itemstack, user)
			cast_skill(key, user)
			return itemstack
		end,
	})
end

-- ---------------------------------------------------------------------------
-- Chat commands
-- ---------------------------------------------------------------------------

local CAST_ALIASES = {
	cleave = "slam",
	turret = "emp",
	ward = "nova",
}

local function run_skill_cmd(name, param)
	local player = core.get_player_by_name(name)
	if not player then return false, "Player not found." end
	local key = ((param or ""):match("^(%a+)") or ""):lower()
	key = CAST_ALIASES[key] or key
	return cast_skill(key, player)
end

core.register_chatcommand("skill", {
	description = "Cast an active skill (slam, emp, nova)",
	params = "<slam|emp|nova>",
	func = run_skill_cmd,
})

core.register_chatcommand("cast", {
	description = "Alias for /skill (slam, emp, nova)",
	params = "<slam|emp|nova>",
	func = run_skill_cmd,
})

core.register_chatcommand("give_skills", {
	description = "Receive all three skill scrolls for testing",
	func = function(name, _)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		for _, skill in pairs(SKILLS) do
			player:get_inventory():add_item("main", make_stack(skill.item))
		end
		return true, "Skill scrolls added to your inventory."
	end,
})

core.log("action", "craftler_rpg skills subsystem loaded")