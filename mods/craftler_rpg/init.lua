-- craftler_rpg: Diablo-style RPG progression, rarity loot, weapons, enemies.
-- init.lua: global table, player stats (meta), XP/leveling, sfinv character
-- page, HUD readout, weapon registration, and the projectile bolt entity.

craftler_rpg = {}
local rpg = craftler_rpg

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)

local STAT_KEYS = {"might", "tech", "arcane"}
local DEFAULT_STATS = {level = 1, xp = 0, stat_points = 0,
	might = 1, tech = 1, arcane = 1}

-- Weapons whose left-click fires a bolt projectile (by item name).
local RANGED_WEAPONS = {
	["craftler_rpg:scrap_rifle"] = true,
	["craftler_rpg:energy_blaster"] = true,
	["craftler_rpg:arcane_staff"] = true,
}

-- ---------------------------------------------------------------------------
-- Per-player stats (stored in player meta)
-- ---------------------------------------------------------------------------

---Read a player's RPG stats from their meta, applying defaults.
local function get_stats(player)
	local meta = player:get_meta()
	local stats = {}
	for key, default in pairs(DEFAULT_STATS) do
		stats[key] = meta:get_int(key)
		if stats[key] == 0 and default ~= 0 then
			stats[key] = default
			meta:set_int(key, default)
		end
	end
	return stats
end

---XP required to advance from the given level.
local function xp_for_level(level)
	return level * 100
end

rpg.get_stats = get_stats
rpg.xp_for_level = xp_for_level

---Adds XP to a player, leveling up while xp >= level*100 (granting +3 stat
---points per level) and notifying the player.
function rpg.add_xp(player_name, amount)
	local player = core.get_player_by_name(player_name)
	if not player then return end
	local meta = player:get_meta()
	local stats = get_stats(player)

	stats.xp = stats.xp + math.floor(amount or 0)
	local leveled_up = false
	while stats.xp >= xp_for_level(stats.level) do
		stats.xp = stats.xp - xp_for_level(stats.level)
		stats.level = stats.level + 1
		stats.stat_points = stats.stat_points + 3
		leveled_up = true
	end

	for key, value in pairs(stats) do
		meta:set_int(key, value)
	end

	if leveled_up then
		core.chat_send_player(player_name,
			("[RPG] Level up! You are now level %d (+3 stat points)."):format(
				stats.level))
	end
end

-- ---------------------------------------------------------------------------
-- HUD: top-left "Lv <L> | XP <x>/<next>" readout
-- ---------------------------------------------------------------------------

local hud_ids = {} -- player name -> hud id

local function update_hud(player)
	local name = player:get_player_name()
	if not hud_ids[name] then
		hud_ids[name] = player:hud_add({
			hud_elem_type = "text",
			position = {x = 0, y = 0},
			offset = {x = 40, y = 20},
			alignment = {x = 0, y = 0},
			text = "",
			scale = {x = 1, y = 1},
			number = 0xFFFFFF,
			shadow = 1,
		})
	end
	local stats = get_stats(player)
	player:hud_change(hud_ids[name], "text", ("Lv %d | XP %d/%d"):format(
		stats.level, stats.xp, xp_for_level(stats.level)))
end

core.register_on_joinplayer(function(player)
	update_hud(player)
end)

-- Keep HUDs fresh (covers level changes from other mods / meta edits).
local hud_timer = 0
core.register_globalstep(function(dtime)
	hud_timer = hud_timer + dtime
	if hud_timer < 1 then return end
	hud_timer = 0
	for _, player in ipairs(core.get_connected_players()) do
		update_hud(player)
	end
end)

-- ---------------------------------------------------------------------------
-- sfinv character page
-- ---------------------------------------------------------------------------

local STAT_LABELS = {might = "Might", tech = "Tech", arcane = "Arcane"}

sfinv.register_page("craftler_rpg:character", {
	title = "Character",

	get = function(self, player, context)
		local stats = get_stats(player)
		local fs = table.concat({
			"label[0.5,0.3;== Character ==]",
			"label[0.5,1.2;Level: " .. stats.level .. "]",
			("label[0.5,2.0;XP: %d / %d]"):format(stats.xp,
				xp_for_level(stats.level)),
			("label[0.5,2.8;Stat Points: %d]"):format(stats.stat_points),
		}, "\n")

		local y = 3.6
		for _, key in ipairs(STAT_KEYS) do
			fs = fs .. ("\nlabel[0.5,%.1f;%s: %d]button[4.2,%.1f;1.2,0.8;"
				.. "rpg_plus_%s;+1]"):format(y, STAT_LABELS[key], stats[key],
				y, key)
			y = y + 1.0
		end

		-- Equipment readout (provided by armor.lua).
		if rpg.get_equipped and rpg.get_total_armor then
			local eq = rpg.get_equipped(player)
			local function equip_label(slot)
				local stack = eq[slot]
				if not stack then return "(none)" end
				local reg = core.registered_items[stack:get_name()]
				return (reg and reg.description) or stack:get_name()
			end
			fs = fs .. ("\nlabel[0.5,%.1f;== Equipment ==]"
				.. "\nlabel[0.5,%.1f;Head: %s]"
				.. "\nlabel[0.5,%.1f;Chest: %s]"
				.. "\nlabel[0.5,%.1f;Boots: %s]"
				.. "\nlabel[0.5,%.1f;Total Armor: %d]"):format(
				7.2,
				8.0, equip_label("head"),
				8.8, equip_label("chest"),
				9.6, equip_label("boots"),
				10.4, rpg.get_total_armor(player))
		end

		return sfinv.make_formspec(player, context, fs, false)
	end,

	on_player_receive_fields = function(self, player, context, fields)
		for _, key in ipairs(STAT_KEYS) do
			if fields["rpg_plus_" .. key] then
				local meta = player:get_meta()
				local stats = get_stats(player)
				if stats.stat_points > 0 then
					stats[key] = stats[key] + 1
					stats.stat_points = stats.stat_points - 1
					for k, v in pairs(stats) do
						meta:set_int(k, v)
					end
					core.chat_send_player(player:get_player_name(),
						("[RPG] %s increased to %d."):format(
							STAT_LABELS[key], stats[key]))
				else
					core.chat_send_player(player:get_player_name(),
						"[RPG] No stat points left.")
				end
				sfinv.set_page(player, "craftler_rpg:character")
				return
			end
		end
	end,
})

-- ---------------------------------------------------------------------------
-- Weapon damage helper (base + loot bonus + player stats)
-- ---------------------------------------------------------------------------

local BASE_DAMAGE = {
	["craftler_rpg:rune_blade"] = 5,
	["craftler_rpg:power_sledge"] = 7,
	["craftler_rpg:scrap_rifle"] = 4,
	["craftler_rpg:energy_blaster"] = 6,
	["craftler_rpg:arcane_staff"] = 5,
}

---Compute shot/melee damage from an itemstack wielded by a player.
function rpg.weapon_damage(itemstack, player)
	local name = itemstack and itemstack:get_name()
	local dmg = BASE_DAMAGE[name] or 3
	if itemstack then
		dmg = dmg + itemstack:get_meta():get_int("bonus_dmg")
	end
	if player then
		local stats = get_stats(player)
		-- Ranged shots scale with Tech/Arcane; melee with Might.
		if RANGED_WEAPONS[name] then
			dmg = dmg + math.max(stats.tech, stats.arcane) - 1
		else
			dmg = dmg + stats.might - 1
		end
	end
	return dmg
end

-- ---------------------------------------------------------------------------
-- Projectile bolt entity
-- ---------------------------------------------------------------------------

local BOLT_SPEED = 24

core.register_entity("craftler_rpg:bolt", {
	initial_properties = {
		visual = "sprite",
		visual_size = {x = 0.5, y = 0.5},
		textures = {"craftler_bolt.png"},
		physical = false,
		collisionbox = {0, 0, 0, 0, 0, 0},
		glow = 5,
	},

	on_activate = function(self, staticdata)
		self.vel = nil
		self.life = 0
		if type(staticdata) == "string" then
			return
		end
		local sd = self._staticdata
		self.owner = (sd and sd.owner) or nil
		self.dmg = (sd and sd.dmg) or 3
		self._dir = (sd and sd.dir) or {x = 0, y = 0, z = 1}
		-- Launch: velocity is applied per-step in on_step.
		self.vel = true
	end,

	on_step = function(self, dtime)
		if not self.vel then return end
		local obj = self.object
		local pos = obj:get_pos()
		if not pos then return end

		self.life = self.life + dtime
		if self.life > 3 then
			obj:remove()
			return
		end

		-- Travel forward in small steps, checking for mobs along the way.
		local step_dist = BOLT_SPEED * dtime / 3
		for _ = 1, 3 do
			pos = vector.add(pos, vector.multiply(self._dir or {0, 0, 1},
				step_dist))
			obj:set_pos(pos)

			for _, hit in ipairs(core.get_objects_inside_radius(pos, 0.6)) do
				if hit ~= obj and not hit:is_player() then
					local hp = hit:get_hp()
					if hp and hp > 0 then
						hit:punch(obj, 1.0, {full_punch_interval = 1.0,
							damage_groups = {fleshy = self.dmg}}, nil)
					end
					obj:remove()
					return
				end
			end

			-- Stop on solid (walkable) nodes.
			local node = core.get_node_or_nil(pos)
			if node and core.registered_nodes[node.name]
					and core.registered_nodes[node.name].walkable then
				core.add_particle({
					pos = pos,
					velocity = {x = 0, y = 0, z = 0},
					expirationtime = 0.3,
					size = 2,
					collisiondetection = false,
					texture = "craftler_bolt.png",
				})
				obj:remove()
				return
			end
		end
	end,
})

-- ---------------------------------------------------------------------------
-- Weapon registration
-- ---------------------------------------------------------------------------

---Spawn the bolt projectile in front of a player and wear the weapon.
local function fire_bolt(itemstack, player)
	local pos = player:get_eye_position()
	local dir = player:get_look_dir()
	pos = vector.add(pos, vector.multiply(dir, 0.6))
	core.add_entity(pos, "craftler_rpg:bolt", {
		owner = player:get_player_name(),
		dmg = rpg.weapon_damage(itemstack, player),
		dir = dir,
	})
	if itemstack then
		itemstack:add_wear(25)
	end
	return itemstack
end

-- Melee weapons -------------------------------------------------------------------

core.register_tool("craftler_rpg:rune_blade", {
	description = "Rune Blade",
	inventory_image = "craftler_rune_blade.png",
	sound = {breaks = "default_tool_breaks"},
	tool_capabilities = {
		full_punch_interval = 1.0,
		max_drop_level = 1,
		groupcaps = {fleshy = {times = {[1] = 1.2, [2] = 0.9}, uses = 120}},
		damage_groups = {fleshy = 5},
	},
})

core.register_tool("craftler_rpg:power_sledge", {
	description = "Power Sledge",
	inventory_image = "craftler_power_sledge.png",
	sound = {breaks = "default_tool_breaks"},
	tool_capabilities = {
		full_punch_interval = 1.6,
		max_drop_level = 1,
		groupcaps = {crumbly = {times = {[1] = 1.0}, uses = 150},
			fleshy = {times = {[1] = 1.4, [2] = 1.1}, uses = 150}},
		damage_groups = {fleshy = 7},
	},
})

-- Ranged weapons -------------------------------------------------------------------

local ranged_defs = {
	scrap_rifle = {"Overclocked Scrap Rifle", "craftler_scrap_rifle.png"},
	energy_blaster = {"Energy Blaster", "craftler_energy_blaster.png"},
	arcane_staff = {"Arcane Staff", "craftler_arcane_staff.png"},
}

for name, def in pairs(ranged_defs) do
	core.register_tool("craftler_rpg:" .. name, {
		description = def[1],
		inventory_image = def[2],
		on_use = function(itemstack, player, pointed)
			return fire_bolt(itemstack, player)
		end,
		tool_capabilities = {
			full_punch_interval = 0.5,
			max_drop_level = 0,
			groupcaps = {fleshy = {times = {[1] = 2.0}, uses = 80}},
			damage_groups = {fleshy = 2},
		},
	})
end

dofile(modpath .. "/armor.lua")
dofile(modpath .. "/craft.lua")
dofile(modpath .. "/skills.lua")
dofile(modpath .. "/loot.lua")
dofile(modpath .. "/enemies.lua")

core.log("action", "craftler_rpg loaded from " .. modpath)