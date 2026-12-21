-- craftler_rpg/titans.lua — Milestone M50: Wandering Forgotten Beasts /
-- World Titans (Dwarf Fortress style). Every 15 minutes a procedurally
-- named Forgotten Beast spawns in the Wilderness Frontier (outside the
-- Sanctuary safe zone); /spawn_titan summons one on demand. Killing a
-- titan drops a guaranteed Legendary item, a relic token and a monster
-- core, and its appearance is written into the craftler_lore chronicle.

local rpg = craftler_rpg

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

-- ---------------------------------------------------------------------------
-- Procedural titan profiles
-- ---------------------------------------------------------------------------

rpg.TITAN_ELEMENTS = {"Ash", "Aether", "Voltaic", "Obsidian", "Void"}

-- Dwarf Fortress-esque consonant-heavy name pool and beastly epithets.
local TITAN_NAMES = {
	"Zorath", "Ghurmak", "Sethys", "Ularic", "Vexmar",
	"Thargoon", "Ymmelia", "Kazraak", "Oolpan", "Snagrath",
}
local TITAN_EPITHETS = {
	"Colossus", "Devourer", "Harrower", "Leviathan",
	"Behemoth", "Tyrant", "Ravager", "Abomination",
}

---Deterministically build a Forgotten Beast profile from an integer seed.
---Returns {name, title, full_name, element, hp, dmg, chronicle}.
function rpg.generate_titan_profile(seed)
	seed = math.floor(tonumber(seed) or 1)
	local rng = PseudoRandom(seed % 2147483647 + 1)

	local name = TITAN_NAMES[rng:next(1, #TITAN_NAMES)]
	local epithet = TITAN_EPITHETS[rng:next(1, #TITAN_EPITHETS)]
	local element = rpg.TITAN_ELEMENTS[rng:next(1, #rpg.TITAN_ELEMENTS)]

	-- e.g. "Zorath the Ash Colossus"
	local title = ("%s %s"):format(element, epithet)
	local full_name = ("%s the %s"):format(name, title)

	local hp = 100 + rng:next(0, 60)   -- always a boss-tier HP pool (>= 100)
	local dmg = 6 + rng:next(0, 3)     -- 6-9 fleshy damage per blow

	local chronicle = ("%s emerged from the wastes of the Wilderness "
		.. "Frontier — a %s-touched titan of ruin whose glowing hide "
		.. "turns the ash to glass; settlements within sight speak of "
		.. "it in hushed tones."):format(full_name, element)

	return {
		name = name,
		title = title,
		full_name = full_name,
		element = element,
		hp = hp,
		dmg = dmg,
		chronicle = chronicle,
	}
end

-- ---------------------------------------------------------------------------
-- Forgotten Beast entity (oversized glowing boss mob on mobs_redo)
-- ---------------------------------------------------------------------------

mobs:register_mob("craftler_rpg:forgotten_beast", {
	type = "monster",
	attack_type = "dogfight",
	description = "Forgotten Beast",
	nametag = "Forgotten Beast",
	hp_min = 140,
	hp_max = 200,
	damage = 7,
	visual = "mesh",
	mesh = "character.b3d",
	textures = {"craftler_boss_colossus.png"},
	-- Oversized, glowing world-titan silhouette.
	visual_size = {x = 2.2, y = 2.4, z = 2.2},
	glow = 10,
	makes_footstep_sound = true,
	view_range = 24,
	walk_velocity = 1.2,
	run_velocity = 3.0,
	jump_height = 5,
	reach = 3,
	knock_back = 1.5,
	collisionbox = {-0.45, 0.0, -0.45, 0.45, 2.6, 0.45},
	selectionbox = {-0.45, 0.0, -0.45, 0.45, 2.6, 0.45},

	-- Hostile AI that skips Ghost players: custom_attack runs right before
	-- the melee punch; returning false suppresses the blow against ghosts
	-- (who otherwise take no damage anyway via craftler_core's hpchange
	-- guard). Returning true lets the normal dogfight hit proceed.
	custom_attack = function(self)
		local target = self.attack and (self.attack.get_attach
			and self.attack:get_attach() or self.attack) or nil
		if target and craftler_core and craftler_core.is_ghost
				and target.get_player_name then
			if craftler_core.is_ghost(target:get_player_name()) then
				return false -- ghosts are skipped: no punch this cycle
			end
		end
		return true
	end,

	on_die = function(self)
		local pos = self.object and self.object:get_pos()
		if not pos then return end
		-- Credit an online player as the slayer.
		rpg.titan_death_rewards(pos, core.get_connected_players()[1])
		core.chat_send_all("[Frontier] A Forgotten Beast has been slain! "
			.. "Its remains mark the spot.")
	end,
})

-- ---------------------------------------------------------------------------
-- Spawning & rewards
-- ---------------------------------------------------------------------------

---Spawn a Forgotten Beast at `pos` from a deterministic profile seed.
---Applies the profile's HP/damage/nametag to the mob entity, records the
---appearance in the chronicle, and returns (obj, profile).
function rpg.spawn_titan(pos, seed)
	local profile = rpg.generate_titan_profile(seed or os.time())

	local ent = nil
	if mobs and mobs.add_mob then
		ent = mobs:add_mob(pos, {
			name = "craftler_rpg:forgotten_beast",
			ignore_count = true,
			nametag = profile.full_name,
		})
	end
	if ent then
		-- Apply the procedural HP pool and damage to the live mob.
		if type(ent.prop) == "table" then
			ent.prop.hp_max = profile.hp
		end
		if ent.object and ent.object.set_properties then
			ent.object:set_properties({
				nametag = profile.full_name, hp_max = profile.hp})
		end
		ent.health = profile.hp
		ent.damage = profile.dmg
		if core.sound_play then
			core.sound_play("craftler_levelup", {pos = pos, gain = 0.8,
				max_hear_distance = 48}, true)
		end
	end

	-- Write the titan's emergence into the living chronicle.
	local ok, world = pcall(function()
		return craftler_lore and craftler_lore.get_world
			and craftler_lore.get_world()
	end)
	if ok and type(world) == "table" then
		local ev = {
			year = 200 + #world.events,
			date = os.date("%Y-%m-%d"),
			epoch = "Wasteland Age",
			title = ("The Return of %s"):format(profile.full_name),
			text = profile.chronicle,
		}
		if craftler_lore.append_event then
			craftler_lore.append_event(ev)
		end
	end

	core.chat_send_all(("[Frontier] %s, a wandering Forgotten Beast, "
		.. "stalks the Wilderness Frontier!")
		:format(profile.full_name))

	return (ent and ent.object) or nil, profile
end

---Death bounty for a slain Forgotten Beast at `pos`: a guaranteed
---Legendary item, a relic token, a monster core, and +200 XP to the killer.
function rpg.titan_death_rewards(pos, killer_player)
	if not pos then return end

	-- Guaranteed Legendary: roll top-tier loot, then force the rarity meta.
	local stack = (rpg.roll_loot and rpg.roll_loot(4))
		or make_stack("craftler_rpg:rune_blade")
	if stack then
		local meta = stack:get_meta()
		meta:set_string("rarity", "Legendary")
		meta:set_int("max_uses",
			(rpg.max_uses_for and rpg.max_uses_for("Legendary")) or 18)
		core.add_item(pos, stack)
	end

	core.add_item(pos, "craftler_structures:relic_token")
	core.add_item(pos, "craftler_ranch:monster_core")

	-- +200 XP for the killer (or nearest online player if unknown).
	local name = killer_player and killer_player.get_player_name
		and killer_player:get_player_name() or nil
	if not name or not core.get_player_by_name(name) then
		local fallback = core.get_connected_players()[1]
		if fallback then name = fallback:get_player_name() end
	end
	if name and rpg.add_xp then
		rpg.add_xp(name, 200)
	end
end

-- ---------------------------------------------------------------------------
-- Wandering beast globalstep: one titan every 900s while players are online
-- ---------------------------------------------------------------------------

local TITAN_PERIOD = 900 -- 15 minutes
local titan_timer = 0
local last_titan_pos = nil

---True when a Forgotten Beast already lurks within `radius` of `pos`.
local function titan_exists_near(pos, radius)
	for _, obj in ipairs(core.get_objects_inside_radius(pos, radius or 24)) do
		local ent = obj.get_luaentity and obj:get_luaentity()
		if ent and ent.name == "craftler_rpg:forgotten_beast" then
			return true
		end
	end
	return false
end

---Scan down a column for a clean walkable surface (2 air nodes on top).
local function find_surface_xz(pos)
	for y = 63, -10, -1 do
		local here = core.get_node_or_nil({x = pos.x, y = y, z = pos.z})
		if here and here.name ~= "air" and here.name ~= "ignore" then
			local a1 = core.get_node_or_nil({x = pos.x, y = y + 1, z = pos.z})
			local a2 = core.get_node_or_nil({x = pos.x, y = y + 2, z = pos.z})
			if a1 and a1.name == "air" and a2 and a2.name == "air" then
				return y + 1
			end
		end
	end
	return nil
end

---Drop a titan somewhere in the Wilderness Frontier: 60-140 blocks from
---the Sanctuary (always beyond the 45-block safe zone).
local function spawn_wilderness_titan()
	local center = {x = 0, y = 0, z = 0}
	if craftler_core and craftler_core.get_sanctuary_pos then
		local spos = craftler_core.get_sanctuary_pos()
		if spos then center = spos end
	end

	local ang = math.random() * 2 * math.pi
	local dist = 60 + math.random(0, 80)
	local pos = {
		x = math.floor(center.x + math.cos(ang) * dist + 0.5),
		y = center.y or 0,
		z = math.floor(center.z + math.sin(ang) * dist + 0.5),
	}

	if last_titan_pos and titan_exists_near(last_titan_pos, 32) then
		return -- the previous beast still roams; wait it out
	end

	local function drop_beast(surf_y)
		last_titan_pos = {x = pos.x + 0.5, y = (surf_y or 12) + 1,
			z = pos.z + 0.5}
		rpg.spawn_titan(last_titan_pos)
	end

	if core.emerge_area then
		core.emerge_area({x = pos.x - 2, y = -40, z = pos.z - 2},
			{x = pos.x + 2, y = 96, z = pos.z + 2},
			function(_blockpos, _action, calls_remaining)
				if calls_remaining ~= 0 then return end
				drop_beast(find_surface_xz(pos))
			end)
	else
		drop_beast(find_surface_xz(pos))
	end
end

core.register_globalstep(function(dtime)
	if not core.get_connected_players()[1] then
		return -- nobody online: hold the timer until a player logs in
	end
	titan_timer = titan_timer + dtime
	if titan_timer < TITAN_PERIOD then return end
	titan_timer = 0
	spawn_wilderness_titan()
end)

-- ---------------------------------------------------------------------------
-- /spawn_titan [seed] — on-demand summon
-- ---------------------------------------------------------------------------

core.register_chatcommand("spawn_titan", {
	description = "Summon a wandering Forgotten Beast in front of you",
	params = "[seed]",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local pos = player:get_pos()
		local dir = player.get_look_horizontal
			and player:get_look_horizontal() or 0
		pos = vector.add(pos, {x = -math.sin(dir) * 3, y = 0.5,
			z = math.cos(dir) * 3})
		local seed = tonumber(param) -- optional deterministic seed
		local obj, profile = rpg.spawn_titan(pos, seed)
		if not obj then
			return false, "The beast failed to manifest."
		end
		return true, ("%s answers the summon!"):format(profile.full_name)
	end,
})

core.log("action", "craftler_rpg titans (M50 forgotten beasts) loaded")