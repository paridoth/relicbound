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
	-- Named bosses: ranged HP pool and a guaranteed relic-token drop.
	boss_overseer = {
		xp = 250, hp_min = 110, hp_max = 130, damage = 8, loot_chance = 2,
		desc = "Overseer Mk-IX",
		drops = {
			{name = "craftler_rpg:relic_token", chance = 1, min = 1, max = 1},
		},
	},
	boss_colossus = {
		xp = 250, hp_min = 130, hp_max = 150, damage = 9, loot_chance = 2,
		desc = "Runed Colossus",
		drops = {
			{name = "craftler_rpg:relic_token", chance = 1, min = 1, max = 1},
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
	end

	-- Occasionally drop rolled loot at the death spot.
	if math.random(def.loot_chance) == 1 then
		local stack = rpg.roll_loot(2)
		if stack then
			core.add_item(pos, stack) -- luacheck: ignore
		end
	end
end

local MOB_TEXTURES = {
	vault_bot = "craftler_vault_bot.png",
	stone_guardian = "craftler_stone_guardian.png",
	wasteland_raider = "craftler_wasteland_raider.png",
	boss_overseer = "craftler_boss_overseer.png",
	boss_colossus = "craftler_boss_colossus.png",
}

for key, def in pairs(ENEMY_DEFS) do
	mobs:register_mob("craftler_rpg:" .. key, {
		type = "monster",
		attack_type = "dogfight",
		description = def.desc,
		hp_max = def.hp_max,
		damage = def.damage,
		visual = "mesh",
		mesh = "character.b3d",
		textures = {MOB_TEXTURES[key]},
		visual_size = {x = 1.0, y = 1.0},
		collisionbox = {-0.3, 0.0, -0.3, 0.3, 1.8, 0.3},
		makes_footstep_sound = true,
		view_range = 12,
		walk_velocity = 1.0,
		run_velocity = 2.2,
		jump_height = 4,
		reach = 2,
		knock_back = 1.0,
		hp_min = def.hp_min,
		drops = def.drops or {
			{name = "craftler_core:scrap", chance = 3, min = 1, max = 2},
		},
		on_die = function(self)
			on_enemy_die(key, def, self)
		end,
	})
end

-- ---------------------------------------------------------------------------
-- /spawn_enemy [bot|guardian|raider|overseer|colossus] command
-- ---------------------------------------------------------------------------

local SPAWN_ALIASES = {
	bot = "craftler_rpg:vault_bot",
	guardian = "craftler_rpg:stone_guardian",
	raider = "craftler_rpg:wasteland_raider",
	overseer = "craftler_rpg:boss_overseer",
	colossus = "craftler_rpg:boss_colossus",
}

core.register_chatcommand("spawn_enemy", {
	description = "Spawn an enemy in front of you "
		.. "(bot|guardian|raider|overseer|colossus)",
	params = "<bot|guardian|raider|overseer|colossus>",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local mob_name = SPAWN_ALIASES[(param or ""):lower()]
		if not mob_name then
			return false,
				"Usage: /spawn_enemy bot|guardian|raider|overseer|colossus"
		end

		local pos = player:get_pos()
		local dir = player:get_look_horizontal()
		pos = vector.add(pos, {
			x = -math.sin(dir) * 3, y = 0.5, z = -math.cos(dir) * 3,
		})

		local ok = mobs:add_mob(pos, {name = mob_name})
		if not ok then return false, "Spawn failed." end
		return true, ("Spawned a %s!"):format(mob_name:sub(mob_name:find(":") + 1))
	end,
})

core.log("action", "craftler_rpg enemies subsystem loaded")