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

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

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

---Grants XP directly (no co-op broadcast), leveling while xp >= level*100
---(granting +3 stat points per level) and notifying the player.
local function grant_xp(player_name, amount)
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
		core.sound_play("craftler_levelup",
			{pos = player:get_pos(), gain = 0.6, max_hear_distance = 16}, true)
		core.chat_send_player(player_name,
			("[RPG] Level up! You are now level %d (+3 stat points)."):format(
				stats.level))
		-- Celebratory golden sparkle burst around the player.
		local pos = player:get_pos()
		if pos then
			core.add_particlespawner({
				amount = 30,
				time = 0.6,
				minpos = {x = pos.x - 0.5, y = pos.y, z = pos.z - 0.5},
				maxpos = {x = pos.x + 0.5, y = pos.y + 1.6, z = pos.z + 0.5},
				minvel = {x = -0.8, y = 1.2, z = -0.8},
				maxvel = {x = 0.8, y = 3.0, z = 0.8},
				mingravity = -4, maxgravity = -2,
				minexptime = 0.5, maxexptime = 1.2,
				minsize = 2, maxsize = 4,
				collisiondetection = false,
				texture = "fx_sparkle_gold.png",
				glow = 5,
			})
		end
	end
end

---Adds XP to a player; when craftler_core is available, nearby co-op allies
---also receive a 50% share of the XP. Shrine of Wisdom (M40) buffs grant
---+50% XP while active.
function rpg.add_xp(player_name, amount)
	if craftler_structures and craftler_structures.get_shrine_buff then
		local shrine_buff = craftler_structures.get_shrine_buff(player_name)
		if shrine_buff and shrine_buff.xp_mult then
			amount = math.floor((amount or 0) * shrine_buff.xp_mult)
		end
	end
	-- M43: Well-Rested campfire buff grants +15% XP for 5 minutes.
	if craftler_core and craftler_core.get_well_rested then
		local rested = craftler_core.get_well_rested(player_name)
		if rested and rested.xp_mult then
			amount = math.floor((amount or 0) * rested.xp_mult)
		end
	end
	-- M47: Research Pact treaty grants a +20% XP bonus while signed.
	if type(craftler_factions) == "table" and craftler_factions.has_any_treaty
			and craftler_factions.has_any_treaty(player_name, "research_pact") then
		amount = math.floor((amount or 0) * 1.20)
	end
	-- M48: the Great Archive Dome World Wonder grants +15% XP server-wide.
	if craftler_structures and craftler_structures.has_wonder
			and craftler_structures.has_wonder("great_archive") then
		amount = math.floor((amount or 0) * 1.15)
	end
	grant_xp(player_name, amount)
	if craftler_core and craftler_core.get_coop_allies then
		local share = math.floor((amount or 0) * 0.5)
		if share > 0 then
			for _, ally in ipairs(craftler_core.get_coop_allies(player_name)) do
				grant_xp(ally:get_player_name(), share)
			end
		end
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
			type = "text",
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

core.register_on_leaveplayer(function(player)
	hud_ids[player:get_player_name()] = nil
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
		local fs = "size[9.4,15.6]"
		local stats = get_stats(player)
		fs = fs .. table.concat({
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

		-- Equipment readout (provided by armor.lua), positioned in right column.
		if rpg.get_equipped and rpg.get_total_armor then
			local eq = rpg.get_equipped(player)
			local function equip_label(slot)
				local stack = eq[slot]
				if not stack then return "(none)" end
				local meta_desc = stack.get_meta and stack:get_meta():get_string("description") or ""
				local reg = core.registered_items[stack:get_name()]
				return (meta_desc ~= "" and meta_desc:match("^([^\n]+)"))
					or (reg and reg.description) or stack:get_name()
			end
			local set_bonus = rpg.get_active_set_bonus
				and rpg.get_active_set_bonus(player)
			local set_text = set_bonus
				and (set_bonus.name .. " — " .. set_bonus.desc) or "(none)"
			fs = fs .. ("\nlabel[4.3,1.2;== Equipment ==]"
				.. "\nlabel[4.3,2.0;Head: %s]"
				.. "\nlabel[4.3,2.8;Chest: %s]"
				.. "\nlabel[4.3,3.6;Boots: %s]"
				.. "\nlabel[4.3,4.4;Total Armor: %d]"
				.. "\nlabel[4.3,5.2;Set Bonus: %s]"
				.. "\nlabel[0.5,6.9;Active Skills: /skill slam | emp | nova]"
				.. "\nlabel[0.5,7.5;Rune Socketing: wield weapon + /socket]"):format(
				core.formspec_escape(equip_label("head")),
				core.formspec_escape(equip_label("chest")),
				core.formspec_escape(equip_label("boots")),
				rpg.get_total_armor(player),
				core.formspec_escape(set_text))
		end

		-- M41: passive feats (Neverwinter Nights style), one point / 3 levels.
		local feat_points = (rpg.get_feat_points and rpg.get_feat_points(player)) or 0
		local learned = (rpg.get_feats and rpg.get_feats(player)) or {}
		fs = fs .. ("\nlabel[0.5,8.4;== Feats ==]")
			.. ("\nlabel[0.5,9.2;Feat Points: %d]"):format(feat_points)
		local fy = 10.0
		for _, id in ipairs(rpg.FEAT_ORDER or {}) do
			local def = rpg.FEATS[id]
			if def then
				local state
				if learned[id] then
					state = "[learned]"
				elseif feat_points >= 1 then
					state = "[Learn -1 pt]"
				else
					state = "[locked]"
				end
				fs = fs .. ("\nbutton[0.5,%.1f;2.4,0.9;rpg_feat_%s;%s]")
					:format(fy, id, def.name)
					.. ("\nlabel[3.0,%.1f;%s]"):format(fy + 0.15, state)
				fy = fy + 1.0
			end
		end

		return sfinv.make_formspec(player, context, fs, false)
	end,

	on_player_receive_fields = function(self, player, context, fields)
		-- M41: one-click passive feat learning.
		for field in pairs(fields or {}) do
			local feat_id = field:match("^rpg_feat_(.+)$")
			if feat_id and rpg.FEATS[feat_id] then
				local ok, msg = rpg.learn_feat(player, feat_id)
				local _ = ok
				core.chat_send_player(player:get_player_name(),
					"[Feat] " .. tostring(msg))
				sfinv.set_page(player, "craftler_rpg:character")
				return
			end
		end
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
	-- Shrine of Fury (M40): +4 bonus damage while the buff is active.
	if player and craftler_structures and craftler_structures.get_shrine_buff then
		local shrine_buff =
			craftler_structures.get_shrine_buff(player:get_player_name())
		if shrine_buff and shrine_buff.dmg_bonus then
			dmg = dmg + shrine_buff.dmg_bonus
		end
	end
	-- M48: the Grand Foundry Spire World Wonder grants +2 damage server-wide.
	if craftler_structures and craftler_structures.has_wonder
			and craftler_structures.has_wonder("grand_foundry") then
		dmg = dmg + 2
	end
	return dmg
end

-- ---------------------------------------------------------------------------
-- Scarce-charge durability (rarity-based)
-- ---------------------------------------------------------------------------

-- Uses per item before it breaks, by rarity tier.
local RARITY_USES = {Common = 120, Uncommon = 60, Rare = 32, Legendary = 18}
local DEFAULT_USES = 80

---Max charges for a rarity name (default 80 for unrolled items).
function rpg.max_uses_for(rarity)
	return RARITY_USES[rarity] or DEFAULT_USES
end

---Consumes one charge from an itemstack: reads the "max_uses" meta (falling
---back to the rarity default) and applies wear of floor(65535 / max_uses).
---Returns true when the item just broke.
function rpg.consume_charge(itemstack)
	if not itemstack then return false end
	local meta = itemstack:get_meta()
	local max_uses = meta:get_int("max_uses")
	if max_uses < 1 then
		max_uses = rpg.max_uses_for(meta:get_string("rarity"))
	end
	-- Affix bonus charges (e.g. "Overclocked" +10 / "of Endurance" +15):
	-- stored separately so the rarity's base max_uses stays canonical.
	max_uses = max_uses + meta:get_int("bonus_max_uses")
	local step = math.max(1, math.floor(65535 / max_uses))
	if itemstack.add_wear then
		itemstack:add_wear(step)
	end
	if itemstack.is_empty and itemstack:is_empty() then
		return true
	end
	if itemstack.get_name and itemstack:get_name() == "" then
		return true
	end
	return false
end

-- Tech weapons that the Overcharge Aura buff empowers.
local TECH_WEAPONS = {
	["craftler_rpg:scrap_rifle"] = true,
	["craftler_rpg:energy_blaster"] = true,
}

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
		local sd = nil
		if type(staticdata) == "string" and staticdata ~= "" then
			local ok, parsed = pcall(core.deserialize, staticdata)
			if ok and type(parsed) == "table" then sd = parsed end
		elseif type(staticdata) == "table" then
			sd = staticdata
		end
		sd = sd or self._staticdata
		if not sd then return end
		self.owner = sd.owner or nil
		self.dmg = sd.dmg or 3
		self.splash = sd.splash or 0
		self._dir = sd.dir or {x = 0, y = 0, z = 1}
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
			pos = vector.add(pos, vector.multiply(self._dir or {x = 0, y = 0, z = 1},
				step_dist))
			obj:set_pos(pos)

			for _, hit in ipairs(core.get_objects_inside_radius(pos, 0.6)) do
				if hit ~= obj and not hit:is_player() then
					-- Ghosts cannot harm creatures: their bolts fizzle out.
					local ghost = self.owner and craftler_core
						and craftler_core.is_ghost(self.owner)
					if not ghost then
						local hp = hit:get_hp()
						if hp and hp > 0 then
							hit:punch(obj, 1.0, {full_punch_interval = 1.0,
								damage_groups = {fleshy = self.dmg}}, nil)
							-- Vampiric Rune: lifesteal heal for the shooter.
							if rpg.vampiric_heal and self.owner then
								rpg.vampiric_heal(self.owner)
							end
						end
						-- Arcane Capacitor: lightning splash on impact.
						if (self.splash or 0) > 0 then
							for _, victim in ipairs(
								core.get_objects_inside_radius(pos, 3)) do
								if victim ~= hit and not victim:is_player()
										and (victim:get_hp() or 0) > 0 then
									victim:punch(obj, 1.0,
										{full_punch_interval = 1.0,
											damage_groups = {
												fleshy = self.splash}})
								end
							end
						end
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
	if craftler_core and craftler_core.is_ghost(player:get_player_name()) then
		core.chat_send_player(player:get_player_name(),
			"[RPG] Ghosts cannot harm creatures!")
		return itemstack
	end
	local base_pos = player:get_pos()
	if not base_pos then return itemstack end
	local props = player.get_properties and player:get_properties()
	local eye_h = (props and props.eye_height) or 1.5
	local pos = {x = base_pos.x, y = base_pos.y + eye_h, z = base_pos.z}
	local dir = player:get_look_dir()
	pos = vector.add(pos, vector.multiply(dir, 0.6))

	local name = player:get_player_name()
	local dmg = rpg.weapon_damage(itemstack, player)
	-- Overcharge Aura: Tech weapons hit +3 harder while buffed.
	if itemstack and TECH_WEAPONS[itemstack:get_name()]
			and rpg.is_overcharged and rpg.is_overcharged(name) then
		dmg = dmg + 3
	end
	-- Servo Overdrive set bonus (Vault Tech 3/3): +2 ranged damage.
	if itemstack and RANGED_WEAPONS[itemstack:get_name()]
			and rpg.get_active_set_bonus then
		local set_bonus = rpg.get_active_set_bonus(player)
		if set_bonus and set_bonus.ranged_dmg_bonus then
			dmg = dmg + set_bonus.ranged_dmg_bonus
		end
	end
	-- Arcane Capacitor: magic shots splash lightning on impact.
	local splash = (rpg.get_magic_splash and rpg.get_magic_splash(name)) or 0

	core.sound_play("craftler_bolt", {pos = pos, gain = 0.6, max_hear_distance = 16}, true)
	core.add_entity(pos, "craftler_rpg:bolt", core.serialize({
		owner = name,
		dmg = dmg,
		dir = dir,
		splash = splash,
	}))
	if rpg.consume_charge(itemstack) then
		core.chat_send_player(name, "[RPG] Your weapon ran out of charges and shattered!")
		return make_stack("")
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
dofile(modpath .. "/titans.lua")
dofile(modpath .. "/sockets.lua")
dofile(modpath .. "/synergy.lua")
dofile(modpath .. "/forge.lua")
dofile(modpath .. "/feats.lua")

core.log("action", "craftler_rpg loaded from " .. modpath)