-- craftler_ranch: Monster Rancher raising, training, and combat companions
-- for Relicbound. Hatch Monster Cores at a Rancher Shrine, train them with
-- scrap or homestead produce, then summon them as loyal companions that
-- follow you and fight nearby hostiles (evolving at Lv 3 and Lv 5).

craftler_ranch = {}
local ranch = craftler_ranch

local SCRAP = "craftler_core:scrap"
local MONSTER_CORE = "craftler_ranch:monster_core"
local SHRINE_NODE = "craftler_ranch:shrine"
local COMPANION_ENT = "craftler_ranch:companion"

-- ---------------------------------------------------------------------------
-- Species definitions
-- ---------------------------------------------------------------------------

local SPECIES = {
	bot = {label = "Mini Vault-Bot", texture = "ranch_bot.png", hp = 24},
	construct = {label = "Runed Construct", texture = "ranch_construct.png", hp = 32},
	hound = {label = "Ash Hound", texture = "ranch_hound.png", hp = 26},
	wisp = {label = "Aether Wisp", texture = "ranch_wisp.png", hp = 18},
}
local SPECIES_ORDER = {"bot", "construct", "hound", "wisp"}

-- Companion levels at which it visibly evolves (bigger + tougher).
local EVOLVE_LEVELS = {[3] = true, [5] = true}

---XP needed to be at/above level n (level 1 starts free).
local function xp_for_level(level)
	if level <= 1 then return 0 end
	return (level - 1) * 60
end

---Companion level derived from stored XP.
local function level_for_xp(xp)
	local level = 1
	while level < 8 and xp >= xp_for_level(level + 1) do
		level = level + 1
	end
	return level
end

local function cube_tex(tex)
	return {tex, tex, tex, tex, tex, tex}
end

---Mirror the shrine-raised companion into player meta (key "ranch_companion")
---so arena bells / tournaments can find it without knowing the shrine pos.
local function mirror_to_player_meta(clicker, c)
	if not clicker or not clicker.get_player_name then return end
	local p = core.get_player_by_name(clicker:get_player_name())
	if not p or not p.get_meta then return end
	p:get_meta():set_string("ranch_companion", core.serialize({
		species = c.species, name = c.name, level = c.level, xp = c.xp,
		power = c.power, hp_bonus = c.hp_bonus, speed_bonus = c.speed_bonus,
	}))
end

local function shrine_meta(pos, node)
	if core.get_meta then
		local m = core.get_meta(pos)
		if m then return m end
	end
	return node and node.metadata or nil
end

-- ---------------------------------------------------------------------------
-- Items & the /give_ranch command
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_ranch:monster_core", {
	description = "Monster Core",
	inventory_image = "ranch_core.png",
})

core.register_chatcommand("give_ranch", {
	description = "Receive a Monster Rancher Shrine and 2 Monster Cores.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local inv = player:get_inventory()
		if not inv then return false, "No inventory." end
		inv:add_item("main", {name = SHRINE_NODE, count = 1})
		inv:add_item("main", {name = MONSTER_CORE, count = 2})
		return true, "Ranch kit delivered: 1 shrine + 2 monster cores."
	end,
})

-- ---------------------------------------------------------------------------
-- Shrine node metadata (the raised companion lives here until summoned)
-- ---------------------------------------------------------------------------

local function read_companion(meta)
	local species = meta:get_string("species")
	if SPECIES[species] == nil then return nil end
	return {
		species = species,
		name = meta:get_string("mon_name"),
		level = math.max(1, meta:get_int("level")),
		xp = meta:get_int("xp"),
		power = meta:get_int("power"),
		hp_bonus = meta:get_int("hp_bonus"),
		speed_bonus = meta:get_int("speed_bonus"),
	}
end

local function write_companion(meta, c)
	meta:set_string("species", c.species)
	meta:set_string("mon_name", c.name)
	meta:set_int("level", c.level)
	meta:set_int("xp", c.xp)
	meta:set_int("power", c.power)
	meta:set_int("hp_bonus", c.hp_bonus)
	meta:set_int("speed_bonus", c.speed_bonus)
end

-- ---------------------------------------------------------------------------
-- Shrine node + Rancher UI formspec
-- ---------------------------------------------------------------------------

local FORMSPEC_NAME = "craftler_ranch:ui"
-- player name -> shrine pos while a Rancher UI is open.
local ui_open_at = {}

local function formspec_for(c)
	if not c then
		local fs = "size[8,7.4]"
			.. "label[0.4,0.3;Monster Rancher Shrine]\n"
			.. "label[0.4,1.1;No companion yet — hatch one from a Monster Core!]\n"
			.. "field[0.5,1.9;6,0.8;mon_name;Companion name;]\n"
			.. "label[0.4,2.9;Hatch a Monster Core into:]\n"
		for i, key in ipairs(SPECIES_ORDER) do
			local col = (i - 1) % 2
			local row = math.floor((i - 1) / 2)
			fs = fs .. ("button[%.1f,%.1f;3.4,0.9;hatch_%s;%s]\n")
				:format(0.4 + col * 3.7, 3.4 + row * 1.1, key, SPECIES[key].label)
		end
		return fs
	end
	local sp = SPECIES[c.species]
	local fs = "size[8,7.4]"
		.. ("label[0.4,0.3;%s]\n"):format(core.formspec_escape(sp.label))
		.. ("label[0.4,1.1;%s — Lv %d (%s)]\n")
			:format(core.formspec_escape(c.name), c.level, core.formspec_escape(sp.label))
		.. ("label[0.4,1.7;Power +%d · HP +%d · Speed +%.1f]\n")
			:format(c.power, c.hp_bonus, 1.0 + c.speed_bonus * 0.1)
		.. "button[0.4,2.5;3.4,0.9;train_power;Train +Power (3 scrap)]\n"
		.. "button[4.1,2.5;3.4,0.9;train_hp;Train +HP (milk/herb)]\n"
		.. "button[0.4,3.6;3.4,0.9;train_speed;Train +Speed (3 scrap)]\n"
		.. "button[4.1,3.6;3.4,0.9;summon;Summon!]\n"
		.. "button[0.4,4.7;3.4,0.9;rename;Rename]\n"
		.. "button[4.1,4.7;3.4,0.9;arena;Sparring Arena]\n"
		.. ("field[4.1,5.6;3.6,0.8;mon_name;New name;%s]")
			:format(core.formspec_escape(c.name))
	return fs
end

local function open_shrine_ui(pos, clicker)
	local node = core.get_node_or_nil(pos)
	if not node or node.name ~= SHRINE_NODE then return end
	local meta = shrine_meta(pos, node)
	if not meta then return end
	local c = read_companion(meta)
	local player_name = clicker:get_player_name()
	ui_open_at[player_name] = {x = pos.x, y = pos.y, z = pos.z}
	core.show_formspec(player_name, FORMSPEC_NAME, formspec_for(c))
end

core.register_node("craftler_ranch:shrine", {
	description = "Monster Rancher Shrine",
	tiles = {"ranch_shrine.png"},
	light_source = 7,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
	on_rightclick = function(pos, _, clicker)
		if not clicker or not clicker.get_player_name then return end
		open_shrine_ui(pos, clicker)
	end,
	on_receive_fields = function(pos, _, fields, clicker)
		if not fields then return end
		local node = core.get_node_or_nil(pos)
		if not node or node.name ~= SHRINE_NODE then return end
		local meta = shrine_meta(pos, node)
		if not meta then return end
		ranch.handle_shrine_fields(meta, pos, fields, clicker)
	end,
})

core.register_craft({
	output = "craftler_ranch:shrine",
	recipe = {
		{"craftler_structures:stone_brick", "craftler_structures:glow_core",
			"craftler_structures:stone_brick"},
		{"craftler_structures:stone_brick", "craftler_core:rad_crystal",
			"craftler_structures:stone_brick"},
		{"craftler_structures:stone_brick", "craftler_structures:stone_brick",
			"craftler_structures:stone_brick"},
	},
})

-- Shrine action handlers (also exposed for tests). ---------------------------

local function consume_from(clicker, item_name, count)
	local inv = clicker and clicker.get_inventory and clicker:get_inventory()
	if not inv or not inv.contains_item then return false end
	if not inv:contains_item("main", item_name .. " " .. count) then
		return false
	end
	inv:remove_item("main", item_name .. " " .. count)
	return true
end

---Train stat with 3 scrap; milk/herb also works (as a bond treat).
local function train_stat(clicker, companion, stat)
	if consume_from(clicker, SCRAP, 3) then
		companion[stat] = companion[stat] + 2
		return "+2"
	end
	if consume_from(clicker, "craftler_homestead:milk_bottle", 1)
			or consume_from(clicker, "craftler_homestead:healing_herb", 1) then
		companion[stat] = companion[stat] + 1
		return "+1"
	end
	return nil
end

function ranch.handle_shrine_fields(meta, pos, fields, clicker)
	local c = read_companion(meta)

	-- Hatch: consume a Monster Core and start raising a new companion.
	for _, key in ipairs(SPECIES_ORDER) do
		if fields["hatch_" .. key] then
			if not consume_from(clicker, MONSTER_CORE, 1) then
				core.chat_send_player(clicker:get_player_name(),
					"You need a Monster Core to hatch one!")
				return
			end
			c = {
				species = key,
				name = fields.mon_name ~= "" and fields.mon_name or "Buddy",
				level = 1, xp = 0, power = 1, hp_bonus = 0, speed_bonus = 0,
			}
			write_companion(meta, c)
			mirror_to_player_meta(clicker, c)
			core.chat_send_player(clicker:get_player_name(),
				("%s hatched a %s named %s!"):format("The shrine glows",
					SPECIES[key].label, c.name))
			core.show_formspec(clicker:get_player_name(), FORMSPEC_NAME,
				formspec_for(c))
			return
		end
	end

	if not c then return end

	if fields.mon_name ~= nil and fields.mon_name ~= "" then
		c.name = fields.mon_name
		write_companion(meta, c)
		mirror_to_player_meta(clicker, c)
	end

	if fields.arena then
		if ranch.open_arena_ui and clicker and clicker.get_player_name then
			ranch.open_arena_ui(clicker:get_player_name())
		end
		return
	end

	if fields.rename then
		core.show_formspec(clicker:get_player_name(), FORMSPEC_NAME,
			formspec_for(c))
		return
	end

	for _, action in ipairs({"train_power", "train_hp", "train_speed"}) do
		if fields[action] then
			local stat = action == "train_power" and "power"
				or action == "train_hp" and "hp_bonus" or "speed_bonus"
			local gained = train_stat(clicker, c, stat)
			if not gained then
				core.chat_send_player(clicker:get_player_name(),
					"Training needs 3 scrap (or a milk bottle / healing herb).")
				return
			end
			write_companion(meta, c)
			mirror_to_player_meta(clicker, c)
			core.show_formspec(clicker:get_player_name(), FORMSPEC_NAME,
				formspec_for(c))
			return
		end
	end

	if fields.summon then
		local owner = clicker and clicker.get_player_name and clicker:get_player_name()
		if not owner then return end
		local spawn_pos = {x = pos.x + 1.5, y = pos.y + 1, z = pos.z + 0.5}
		pcall(function()
			core.add_entity(spawn_pos, COMPANION_ENT, core.serialize({
				species = c.species, name = c.name, owner = owner,
				level = c.level, xp = c.xp, power = c.power,
				hp_bonus = c.hp_bonus, speed_bonus = c.speed_bonus,
			}))
		end)
		core.chat_send_player(owner, ("%s answers the call!"):format(c.name))
	end
end

ranch.formspec_for = formspec_for
ranch.level_for_xp = level_for_xp

-- ---------------------------------------------------------------------------
-- UI plumbing (shrine node may also route via register_on_player_receive_fields)
-- ---------------------------------------------------------------------------

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= FORMSPEC_NAME then return end
	local name = player:get_player_name()
	local entry = ui_open_at[name]
	if not entry then return end
	if fields.quit then
		ui_open_at[name] = nil
		return
	end
	local node = core.get_node_or_nil(entry)
	if node and node.name == SHRINE_NODE then
		local meta = shrine_meta(entry, node)
		if meta then
			ranch.handle_shrine_fields(meta, entry, fields, player)
		end
	end
end)

core.register_on_leaveplayer(function(player)
	ui_open_at[player:get_player_name()] = nil
end)

-- ---------------------------------------------------------------------------
-- Companion entity
-- ---------------------------------------------------------------------------

local HOSTILE_PREFIXES = {"mobs_monster:", "craftler_rpg:"}

---True when the object is a hostile mob this companion should fight.
local function is_hostile(obj_name)
	for _, prefix in ipairs(HOSTILE_PREFIXES) do
		if obj_name:sub(1, #prefix) == prefix then return true end
	end
	return false
end

local function companion_staticdata(self)
	return core.serialize({
		species = self.species, name = self.name, owner = self.owner,
		level = self.level, xp = self.xp, power = self.power,
		hp_bonus = self.hp_bonus, speed_bonus = self.speed_bonus,
	})
end

local function update_appearance(self)
	local sp = SPECIES[self.species] or SPECIES.bot
	-- Evolve visually at each EVOLVE_LEVELS threshold (Lv 3 / Lv 5).
	local scale = 1.0
	for lvl in pairs(EVOLVE_LEVELS) do
		if self.level >= lvl then scale = scale + 0.25 end
	end
	self.object:set_properties({
		textures = cube_tex(sp.texture),
		visual_size = {x = scale, y = scale, z = scale},
		nametag = ("%s Lv%d"):format(self.name, self.level),
		hp_max = sp.hp + self.hp_bonus * 4 + self.power,
	})
end

local function step_towards(self, target_pos, speed, dtime)
	local pos = self.object:get_pos()
	if not pos or not target_pos then return end
	local dx = target_pos.x - pos.x
	local dz = target_pos.z - pos.z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist < 0.25 then return end
	local step = math.min(speed * dtime, dist)
	self.object:move_to({
		x = pos.x + dx / dist * step,
		y = pos.y,
		z = pos.z + dz / dist * step,
	}, true)
end

local function apply_companion_gravity(self, dtime)
	local obj = self.object
	local pos = obj and obj:get_pos()
	if not pos then return end
	self._vy = (self._vy or 0) + 9.81 * dtime
	local below = core.get_node_or_nil({
		x = math.floor(pos.x + 0.5),
		y = math.floor(pos.y) - 1,
		z = math.floor(pos.z + 0.5),
	})
	if below and not below.name:find("air") and not below.name:find("water") then
		self._vy = 0
	end
	if self._vy > 0 then
		obj:move_to({x = pos.x, y = pos.y - self._vy * dtime, z = pos.z}, true)
	end
end

core.register_entity("craftler_ranch:companion", {
	initial_properties = {
		visual = "cube",
		textures = cube_tex("ranch_bot.png"),
		hp_max = 24,
		physical = false, -- gravity handled manually in on_step
		collisionbox = {-0.3, -0.1, -0.3, 0.3, 0.5, 0.3},
		pointable = true,
	},

	on_activate = function(self, staticdata)
		local ok, data = pcall(core.deserialize, staticdata or "")
		if ok and type(data) == "table" then
			self.species = SPECIES[data.species] and data.species or "bot"
			self.name = data.name or "Buddy"
			self.owner = data.owner or ""
			self.level = math.max(1, data.level or 1)
			self.xp = data.xp or 0
			self.power = data.power or 1
			self.hp_bonus = data.hp_bonus or 0
			self.speed_bonus = data.speed_bonus or 0
		else
			self.species, self.name, self.owner = "bot", "Buddy", ""
			self.level, self.xp, self.power = 1, 0, 1
			self.hp_bonus, self.speed_bonus = 0, 0
		end
		if self.object then update_appearance(self) end
	end,

	get_staticdata = companion_staticdata,

	on_step = function(self, dtime)
		if not self.object then return end
		apply_companion_gravity(self, dtime)
		local pos = self.object:get_pos()
		if not pos then return end
		self._atk_cd = math.max(0, (self._atk_cd or 0) - dtime)

		-- Fight nearby hostiles first.
		local finder = core.get_objects_inside_radius or core.get_objects_in_range
		if finder then
			local ok, objs = pcall(finder, pos, 10)
			if ok and objs then
				for _, obj in ipairs(objs) do
					local ent = obj.get_luaentity and obj:get_luaentity()
					local ename = (ent and ent.name) or obj.name
					if self._atk_cd <= 0 and obj ~= self.object
							and type(ename) == "string" and is_hostile(ename) then
						local opos = obj:get_pos()
						if opos and vector.distance(pos, opos) <= 10 then
							step_towards(self, opos,
								2.5 + self.speed_bonus * 0.3, dtime)
							pcall(function()
								obj:punch(self.object, 1.0, {
									full_punch_interval = 1.0,
									max_drop_level = 0,
									damage_groups = {fleshy = 2 + self.power * 2},
								})
							end)
							self._atk_cd = 1.5
							-- Combat XP for the owner.
							if craftler_rpg and craftler_rpg.add_xp
									and self.owner ~= "" then
								craftler_rpg.add_xp(self.owner, 4)
								self.xp = self.xp + 6
								local new_level = level_for_xp(self.xp)
								if new_level > self.level then
									self.level = new_level
									if self.object.set_properties then
										update_appearance(self)
									end
									core.chat_send_player(self.owner,
										("%s evolved to Lv %d!"):format(
											self.name, self.level))
								end
							end
						end
					end
				end
			end
		end

		-- Otherwise follow the owner.
		local owner = self.owner ~= "" and core.get_player_by_name(self.owner)
			or nil
		if owner and owner.get_pos then
			local opos = owner:get_pos()
			if opos and vector.distance(pos, opos) > 3 then
				step_towards(self, opos, 3.0 + self.speed_bonus * 0.4, dtime)
			end
		end
	end,

	on_rightclick = function(self, clicker)
		if not clicker or not clicker.get_player_name then return end
		local name = clicker:get_player_name()
		core.chat_send_player(name, ("%s (Lv %d %s) — Power +%d, HP +%d!"):format(
			self.name, self.level, SPECIES[self.species].label,
			self.power, self.hp_bonus))
	end,
})

ranch.SPECIES = SPECIES

-- M54: Monster Rancher Arena & Tournaments (defines ARENA_TIERS, the sparring
-- bell node, and ranch.run_arena_match / companion_rating / get_badges).
dofile(core.get_modpath(core.get_current_modname()) .. "/arena.lua")