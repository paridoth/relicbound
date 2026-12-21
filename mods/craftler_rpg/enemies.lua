-- craftler_rpg/enemies.lua: hostile enemies built on mobs_redo (the "mobs"
-- mod). Kills award XP via craftler_rpg.add_xp and occasionally drop rolled
-- loot. Includes the /spawn_enemy chat command.

local rpg = craftler_rpg

local ENEMY_DEFS = {
	vault_bot = {
		xp = 25, hp_max = 20, damage = 3, loot_chance = 4,
		desc = "Vault Bot",
	},
	stone_guardian = {
		xp = 40, hp_max = 35, damage = 5, loot_chance = 3,
		desc = "Stone Guardian",
	},
	wasteland_raider = {
		xp = 30, hp_max = 25, damage = 4, loot_chance = 4,
		desc = "Wasteland Raider",
	},
	-- Milestone 14 unique hostile mobs ------------------------------------
	ash_stalker = {
		xp = 45, hp_min = 28, hp_max = 35, damage = 4, loot_chance = 4,
		desc = "Ash Stalker",
		run_velocity = 3.0, walk_velocity = 1.6,
	},
	arcane_wisp = {
		xp = 50, hp_min = 22, hp_max = 28, damage = 4, loot_chance = 4,
		desc = "Arcane Wisp",
		visual = "cube",
		visual_size = {x = 0.55, y = 0.55, z = 0.55},
		glow = 10,
		fly = true,
		run_velocity = 2.6, walk_velocity = 1.8,
	},
	clockwork_sentinel = {
		xp = 75, hp_min = 50, hp_max = 60, damage = 6, loot_chance = 3,
		desc = "Clockwork Sentinel",
		visual_size = {x = 1.2, y = 1.3, z = 1.2},
	},
	raider_captain = {
		xp = 90, hp_min = 60, hp_max = 70, damage = 7,
		loot_chance = 1, -- always drops rolled loot on death
		desc = "Raider Captain",
		drops = {
			{name = "craftler_core:scrap", chance = 3, min = 1, max = 2},
			-- Milestone 33: opens sealed vault doors (50% drop).
			{name = "craftler_rpg:vault_keycard", chance = 2, min = 1, max = 1},
		},
	},
	-- Named bosses: ranged HP pool and a guaranteed relic-token drop.
	boss_overseer = {
		xp = 250, hp_min = 110, hp_max = 130, damage = 8, loot_chance = 2,
		desc = "Overseer Mk-IX",
		drops = {
			{name = "craftler_rpg:relic_token", chance = 1, min = 1, max = 1},
			-- Milestone 33: opens sealed vault doors (50% drop).
			{name = "craftler_rpg:vault_keycard", chance = 2, min = 1, max = 1},
		},
	},
	boss_colossus = {
		xp = 250, hp_min = 130, hp_max = 150, damage = 9, loot_chance = 2,
		desc = "Runed Colossus",
		drops = {
			{name = "craftler_rpg:relic_token", chance = 1, min = 1, max = 1},
			-- Milestone 33: opens sealed vault doors (50% drop).
			{name = "craftler_rpg:vault_keycard", chance = 2, min = 1, max = 1},
		},
	},
}

---Award XP (and sometimes loot) to the nearest player when an enemy dies.
local function on_enemy_die(key, def, self)
	local pos = self.object:get_pos()
	if not pos then return end

	-- Find the nearest player and credit them for the kill.
	local nearest, nearest_dist = nil, 16
	for _, player in ipairs(core.get_connected_players()) do
		local dist = vector.distance(player:get_pos(), pos)
		if dist < nearest_dist then
			nearest, nearest_dist = player, dist
		end
	end

	if nearest then
		local name = nearest:get_player_name()
		rpg.add_xp(name, def.xp)
		-- Feed the kill into procedural faction quests, if loaded.
		if craftler_quests and craftler_quests.on_enemy_killed then
			craftler_quests.on_enemy_killed(name, "craftler_rpg:" .. key)
		end
		-- Scavenger's Fortitude set bonus (Scrap 3/3): +15% chance for an
		-- extra scrap drop on kill.
		if rpg.get_active_set_bonus then
			local set_bonus = rpg.get_active_set_bonus(nearest)
			if set_bonus and (set_bonus.scrap_bonus_pct or 0) > 0
					and math.random(100) < set_bonus.scrap_bonus_pct then
				core.add_item(pos, "craftler_core:scrap") -- luacheck: ignore
			end
		end
	end

	-- Occasionally drop rolled loot, socketable runes, or a Monster Core.
	if math.random(def.loot_chance) == 1 then
		local stack = rpg.roll_loot(2)
		if stack then
			core.add_item(pos, stack) -- luacheck: ignore
		end
	end
	if math.random(7) == 1 then
		local runes = {"rune_vampiric", "rune_shock", "rune_frost", "rune_arcane"}
		local rname = "craftler_rpg:" .. runes[math.random(#runes)]
		if core.registered_items[rname] then
			core.add_item(pos, rname)
		end
	end
	if math.random(6) == 1 and core.registered_items["craftler_ranch:monster_core"] then
		core.add_item(pos, "craftler_ranch:monster_core")
	end
end

local MOB_TEXTURES = {
	vault_bot = "craftler_vault_bot.png",
	stone_guardian = "craftler_stone_guardian.png",
	wasteland_raider = "craftler_wasteland_raider.png",
	boss_overseer = "craftler_boss_overseer.png",
	boss_colossus = "craftler_boss_colossus.png",
	ash_stalker = "craftler_ash_stalker.png",
	arcane_wisp = "craftler_arcane_wisp.png",
	clockwork_sentinel = "craftler_clockwork_sentinel.png",
	raider_captain = "craftler_raider_captain.png",
}

for key, def in pairs(ENEMY_DEFS) do
	local tex = MOB_TEXTURES[key]
	local tex_list = (def.visual == "cube")
		and {tex, tex, tex, tex, tex, tex}
		or {tex}
	mobs:register_mob("craftler_rpg:" .. key, {
		type = "monster",
		attack_type = "dogfight",
		description = def.desc,
		hp_min = def.hp_min or def.hp_max,
		hp_max = def.hp_max,
		damage = def.damage,
		visual = def.visual or "mesh",
		mesh = def.mesh or "character.b3d",
		textures = tex_list,
		visual_size = def.visual_size or {x = 1.0, y = 1.0},
		glow = def.glow,
		fly = def.fly,
		collisionbox = {-0.3, 0.0, -0.3, 0.3, 1.8, 0.3},
		makes_footstep_sound = true,
		view_range = 12,
		walk_velocity = def.walk_velocity or 1.0,
		run_velocity = def.run_velocity or 2.2,
		jump_height = 4,
		reach = 2,
		knock_back = 1.0,
		drops = def.drops or {
			{name = "craftler_core:scrap", chance = 3, min = 1, max = 2},
		},
		on_die = function(self)
			on_enemy_die(key, def, self)
		end,
	})
end

-- ---------------------------------------------------------------------------
-- /spawn_enemy [bot|guardian|raider|overseer|colossus|stalker|wisp|
--               sentinel|captain] command
-- ---------------------------------------------------------------------------

local SPAWN_ALIASES = {
	bot = "craftler_rpg:vault_bot",
	guardian = "craftler_rpg:stone_guardian",
	raider = "craftler_rpg:wasteland_raider",
	overseer = "craftler_rpg:boss_overseer",
	colossus = "craftler_rpg:boss_colossus",
	stalker = "craftler_rpg:ash_stalker",
	wisp = "craftler_rpg:arcane_wisp",
	sentinel = "craftler_rpg:clockwork_sentinel",
	captain = "craftler_rpg:raider_captain",
}

core.register_chatcommand("spawn_enemy", {
	description = "Spawn an enemy in front of you "
		.. "(bot|guardian|raider|overseer|colossus|stalker|wisp"
		.. "|sentinel|captain)",
	params = "<bot|guardian|raider|overseer|colossus"
		.. "|stalker|wisp|sentinel|captain>",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local mob_name = SPAWN_ALIASES[(param or ""):lower()]
		if not mob_name then
			return false,
				"Usage: /spawn_enemy bot|guardian|raider|overseer"
			.. "|colossus|stalker|wisp|sentinel|captain"
		end

		local pos = player:get_pos()
		local dir = player:get_look_horizontal() or 0
		pos = vector.add(pos, {
			x = -math.sin(dir) * 3, y = 0.5, z = math.cos(dir) * 3,
		})

		local ok = mobs:add_mob(pos, {name = mob_name})
		if not ok then return false, "Spawn failed." end
		return true, ("Spawned a %s!"):format(mob_name:sub(mob_name:find(":") + 1))
	end,
})

core.log("action", "craftler_rpg enemies subsystem loaded")