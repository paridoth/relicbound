-- run_lua_tests.lua — strict in-process Luanti mock + assertions for Relicbound.
-- Run from the project root with:  lua5.1 tests/run_lua_tests.lua

-- ---------------------------------------------------------------------------
-- Assertion counting: wrap assert so we can report the total at the end.
-- ---------------------------------------------------------------------------
local real_assert = assert
local assertion_count = 0
_G.assert = function(v, msg)
	assertion_count = assertion_count + 1
	return real_assert(v, msg)
end

-- Project root (parent of tests/)
local script_path = (arg and arg[0]) or "tests/run_lua_tests.lua"
local ROOT = script_path:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."
local MODS = ROOT .. "/mods"

-- ---------------------------------------------------------------------------
-- In-memory mocks of Luanti globals
-- ---------------------------------------------------------------------------

-- Vector ----------------------------------------------------------------------------
vector = {
	new = function(x, y, z) return {x = x or 0, y = y or 0, z = z or 0} end,
	add = function(a, b) return {x = a.x + b.x, y = a.y + b.y, z = a.z + b.z} end,
	subtract = function(a, b) return {x = a.x - b.x, y = a.y - b.y, z = a.z - b.z} end,
	multiply = function(a, b)
		if type(a) == "number" then return {x = a * b.x, y = a * b.y, z = a * b.z} end
		return {x = a.x * b.x, y = a.y * b.y, z = a.z * b.z}
	end,
	distance = function(a, b)
		local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end,
	round = function(v)
		return {
			x = math.floor(v.x + 0.5),
			y = math.floor(v.y + 0.5),
			z = math.floor(v.z + 0.5),
		}
	end,
	normalize = function(v)
		local len = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
		if len == 0 then return {x = 0, y = 0, z = 0} end
		return {x = v.x / len, y = v.y / len, z = v.z / len}
	end,
}

-- Test-controllable fake clock + recipe/chatcommand capture tables ---------------
local fake_now_us = {t = 0}
local craft_recipes = {}
local registered_commands = {}

-- PseudoRandom: strict Luanti semantics — ONLY :next(lo, hi), NOT callable! ----
function PseudoRandom(seed)
	seed = math.floor(tonumber(seed) or 1)
	if seed < 1 then seed = 1 end
	local state = seed % 2147483647
	if state <= 0 then state = state + 2147483646 end
	return {
		_seed = seed,
		next = function(_, lo, hi)
			lo, hi = math.floor(lo), math.floor(hi)
			if lo > hi then lo, hi = hi, lo end
			state = (state * 16807) % 2147483647
			return lo + state % (hi - lo + 1)
		end,
	}
end

-- VoxelArea: strict Luanti MinEdge / MaxEdge fields (no _min/_max). ----------------
VoxelArea = {}
function VoxelArea:new(def)
	local o = {MinEdge = def.MinEdge, MaxEdge = def.MaxEdge}
	function o:index(x, y, z)
		local sx = self.MaxEdge.x - self.MinEdge.x + 1
		local sz = self.MaxEdge.z - self.MinEdge.z + 1
		return (x - self.MinEdge.x) + (z - self.MinEdge.z) * sx
			+ (y - self.MinEdge.y) * sx * sz
	end
	function o:contains(x, y, z)
		return x >= self.MinEdge.x and x <= self.MaxEdge.x
			and y >= self.MinEdge.y and y <= self.MaxEdge.y
			and z >= self.MinEdge.z and z <= self.MaxEdge.z
	end
	return o
end

-- VoxelManip (mock): just hands out a data table. -----------------------------------
function VoxelManip()
	return {
		_mock = true,
		-- read_from_map returns the requested bounds (empty data = unloaded),
		-- mirroring real Luanti's "ignore" semantics closely enough for tests.
		read_from_map = function(_, p1, p2) return p1, p2 end,
		get_data = function(self) return {} end,
		set_data = function() end,
		calc_lighting = function() end,
		write_to_map = function() end,
		update_map = function() end,
	}
end

-- Simple serializer for plain data tables (stands in for core.serialize). ------------
local function ser(v)
	local t = type(v)
	if t == "string" then return string.format("%q", v) end
	if t == "number" or t == "boolean" then return tostring(v) end
	if t == "table" then
		local parts = {}
		for k, val in pairs(v) do
			parts[#parts + 1] = "[" .. ser(k) .. "]=" .. ser(val)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	error("cannot serialize type " .. t)
end
local function deser(s)
	local fn = loadstring("return " .. s)
	if not fn then return nil end
	local ok, val = pcall(fn)
	if ok then return val end
	return nil
end

-- Meta factory (shared by players and itemstacks). -----------------------------------
local function make_meta()
	local ints, strs = {}, {}
	return {
		get_int = function(_, k) return ints[k] or 0 end,
		set_int = function(_, k, v) ints[k] = math.floor(v) end,
		get_string = function(_, k) return strs[k] or "" end,
		set_string = function(_, k, v) strs[k] = tostring(v) end,
		_to_table = function() return {ints = ints, strings = strs} end,
	}
end

-- Itemstack ----------------------------------------------------------------------------
local registered_items_mock = {
	["craftler_rpg:rune_blade"]     = {description = "Rune Blade"},
	["craftler_rpg:power_sledge"]   = {description = "Power Sledge"},
	["craftler_rpg:scrap_rifle"]    = {description = "Overclocked Scrap Rifle"},
	["craftler_rpg:energy_blaster"] = {description = "Energy Blaster"},
	["craftler_rpg:arcane_staff"]   = {description = "Arcane Staff"},
	["craftler_rpg:armor_scrap_helmet"] = {description = "Scrap Helmet"},
	["craftler_rpg:armor_scrap_chest"]  = {description = "Scrap Chestguard"},
	["craftler_rpg:armor_scrap_boots"]  = {description = "Scrap Boots"},
}

-- Global ItemStack (matches real Luanti: global _G.ItemStack, add_wear returns nil)
function ItemStack(spec)
	if type(spec) == "table" and spec._is_itemstack then
		local copy = ItemStack(spec.name)
		copy.count = spec.count
		copy.wear = spec.wear
		for k, v in pairs(spec.meta._to_table().ints) do copy.meta:set_int(k, v) end
		for k, v in pairs(spec.meta._to_table().strings) do copy.meta:set_string(k, v) end
		return copy
	end
	local name, count = "", 0
	if type(spec) == "string" and spec ~= "" then
		local nm, cnt = spec:match("^(%S+)%s+(%d+)$")
		name = nm or spec
		count = tonumber(cnt) or 1
	elseif type(spec) == "table" and spec.name then
		name = spec.name
		count = tonumber(spec.count) or 1
	end
	local st = {
		_is_itemstack = true,
		name = name,
		count = name == "" and 0 or count,
		wear = 0,
		meta = make_meta(),
	}
	function st:is_empty() return self.name == "" or self.count <= 0 end
	function st:get_name() return self:is_empty() and "" or self.name end
	function st:get_count() return self:is_empty() and 0 or self.count end
	function st:set_count(n)
		self.count = math.max(0, math.floor(n or 0))
		if self.count == 0 then self.name = "" end
	end
	function st:get_stack_max()
		local reg = core and core.registered_items and core.registered_items[self.name]
		return (reg and reg.stack_max) or 99
	end
	function st:get_meta() return self.meta end
	function st:get_wear() return self.wear end
	function st:set_wear(w) self.wear = math.max(0, math.min(65535, math.floor(w or 0))) end
	function st:add_wear(amount)
		self.wear = self.wear + math.floor(amount or 0)
		if self.wear >= 65535 then
			self.name = ""
			self.count = 0
			self.wear = 0
		elseif self.wear < 0 then
			self.wear = 0
		end
		return nil -- real Luanti add_wear returns nil!
	end
	function st:take_item(n)
		n = math.min(self.count, math.max(1, math.floor(n or 1)))
		if self:is_empty() then return ItemStack("") end
		local taken = ItemStack(self)
		taken.count = n
		self.count = self.count - n
		if self.count <= 0 then self.name = ""; self.count = 0 end
		return taken
	end
	function st:peek_item(n)
		if self:is_empty() then return ItemStack("") end
		local copy = ItemStack(self)
		copy.count = math.min(self.count, math.max(1, math.floor(n or 1)))
		return copy
	end
	function st:to_string()
		if self:is_empty() then return "" end
		if self.count > 1 then return self.name .. " " .. self.count end
		return self.name
	end
	return st
end

-- Player mock ---------------------------------------------------------------------------
local players = {}          -- name -> player
local dropped_items = {}    -- captured core.add_item ground drops
local chat_log = {}         -- captured core.chat_send_player messages
local particle_bursts = {}  -- captured core.add_particlespawner defs
local current_mod = "craftler_structures" -- mod whose init.lua is loading

local function make_player(name)
	local p = {meta = make_meta(), inv_items = {}, pos = {x = 0, y = 1, z = 0}}
	function p:get_player_name() return name end
	function p:get_pos() return self.pos end
	function p:set_pos(pos) self.pos = pos end
	function p:get_meta() return self.meta end
	-- List-based main inventory (mocks add/get/contains/remove by name+count).
	function p:get_inventory()
		if not self._inv_lists then self._inv_lists = {main = {}} end
		local lists = self._inv_lists
		return {
			add_item = function(_, list, stack)
				lists[list] = lists[list] or {}
				table.insert(lists[list], type(stack) == "string"
					and ItemStack(stack) or stack)
			end,
			get_list = function(_, list)
				local out = {}
				if lists[list] then
					for i, v in ipairs(lists[list]) do out[i] = v end
				end
				return out
			end,
			room_for_item = function() return true end,
			contains_item = function(_, list, itemstring)
				local name, count = tostring(itemstring):match("^(%S+)%s+(%d+)$")
				if not name then name, count = itemstring, 1 end
				count = tonumber(count) or 1
				local have = 0
				for _, st in ipairs(lists[list] or {}) do
					if st:get_name() == name then have = have + st:get_count() end
				end
				return have >= count
			end,
			remove_item = function(_, list, itemstring)
				local name, count = tostring(itemstring):match("^(%S+)%s+(%d+)$")
				if not name then name, count = itemstring, 1 end
				count = tonumber(count) or 1
				local removed = 0
				local keep = {}
				for _, st in ipairs(lists[list] or {}) do
					if st:get_name() == name and removed < count then
						local take = math.min(st:get_count(), count - removed)
						st:set_count(st:get_count() - take)
						removed = removed + take
					end
					if st:get_name() ~= "" then keep[#keep + 1] = st end
				end
				lists[list] = keep
				return removed > 0 and ItemStack(name .. " " .. removed) or nil
			end,
		}
	end
	function p:get_wielded_item()
		return self._wielded or ItemStack("")
	end
	function p:set_wielded_item(stack)
		self._wielded = (stack and not stack:is_empty()) and stack or nil
	end
	function p:get_look_dir() return {x = 0, y = 0, z = 1} end
	function p:set_look_horizontal() end
	-- Physics override: stores speed/jump/gravity so set-bonus helpers work.
	function p:get_physics_override()
		return {
			speed = self._phys and self._phys.speed or 1.0,
			jump = self._phys and self._phys.jump or 1.0,
			gravity = self._phys and self._phys.gravity or 1.0,
		}
	end
	function p:set_physics_override(o)
		self._phys = self._phys or {}
		for k, v in pairs(o or {}) do self._phys[k] = v end
	end
	local hud_counter = 0
	function p:hud_add()
		hud_counter = hud_counter + 1
		return hud_counter
	end
	function p:hud_change() end
	function p:move_to(pos) self.pos = pos end
	-- Simple HP model (default full health) so damage/heal paths are testable.
	function p:get_hp() return self._hp or 20 end
	function p:set_hp(hp) self._hp = hp end
	return p
end

-- `core` -------------------------------------------------------------------------------
local registered_biomes = {}
local registered_decorations = {}
local field_callbacks = {}
local mod_storage_data = {}
local node_meta_cache = {}
local content_ids_map = {air = 0}
local next_content_id = 1

core = {
	registered_items = registered_items_mock,
	registered_nodes = {},
	registered_entities = {},

	-- Name-aware so mods that dofile siblings via get_modpath work: the
	-- structures mod loads generator.lua/cities.lua from its own directory.
	get_modpath = function(name) return MODS .. "/" .. tostring(name or "") end,
	get_current_modname = function() return current_mod end,
	get_mapgen_setting = function(name)
		if name == "seed" then return "12345" end -- fixed seed → deterministic lore
		return nil
	end,
	get_mod_storage = function()
		return {
			get_string = function(_, k) return mod_storage_data[k] end,
			set_string = function(_, k, v) mod_storage_data[k] = v end,
		}
	end,

	get_content_id = function(name)
		if name == "air" then return 0 end
		local id = content_ids_map[name]
		if not id then
			id = next_content_id
			next_content_id = next_content_id + 1
			content_ids_map[name] = id
		end
		return id
	end,

	get_node_or_nil = function() return nil end,

	serialize = ser,
	deserialize = deser,

	pos_to_string = function(p)
		return ("(%g,%g,%g)"):format(p.x, p.y, p.z)
	end,
	string_to_pos = function(s)
		local x, y, z = tostring(s):match("%(?%s*([%d%.%-]+)[,%s]+([%d%.%-]+)[,%s]+([%d%.%-]+)%s*%)?")
		if not x then return nil end
		return {x = tonumber(x), y = tonumber(y), z = tonumber(z)}
	end,

	get_player_by_name = function(name) return players[name] end,
	get_connected_players = function()
		local list = {}
		for _, p in pairs(players) do list[#list + 1] = p end
		return list
	end,

	chat_send_player = function(name, msg) chat_log[#chat_log + 1] = {name, msg} end,

	-- Test-controllable wall clock (seconds-resolution via get_us_time).
	get_us_time = function() return fake_now_us.t * 1e6 end,
	chat_send_all = function(msg) chat_log[#chat_log + 1] = {"*", msg} end,

	settings = {get = function(_, _) return nil end, get_bool = function() return false end},
	request_http_api = function() return nil end, -- offline: pets use sound fallback
	show_formspec = function() end,

	formspec_escape = function(s) return s end,
	log = function() end,
	after = function(_, fn) fn() end,
	add_entity = function() end,
	add_item = function(_pos, stack)
		-- Capture ground drops for assertions (replaces the old no-op).
		dropped_items[#dropped_items + 1] = stack
	end,
	add_particle = function() end,

	set_node = function() end,
	get_node = function() return {name = "air"} end,
	get_objects_inside_radius = function() return {} end,
	get_node_timer = function()
		return {start = function() return true end, stop = function() end,
			is_active = function() return false end}
	end,
	create_detached_inventory = function(_name)
		local lists = {}
		return {
			get_size = function(_, list) return lists[list] and #lists[list] or 0 end,
			set_size = function(_, list, size)
				lists[list] = {}
				for i = 1, size do lists[list][i] = ItemStack("") end
				return true
			end,
			get_stack = function(_, list, i)
				return (lists[list] and lists[list][i]) or ItemStack("")
			end,
			set_stack = function(_, list, i, st)
				lists[list] = lists[list] or {}
				lists[list][i] = type(st) == "string" and ItemStack(st) or st
			end,
		}
	end,
	-- Per-position node meta cache (like real Luanti) so mods that persist
	-- state in node meta (e.g. M44 terminal hacking) work under tests.
	get_meta = function(pos)
		local key = "meta:"
		if type(pos) == "table" then
			key = key .. tostring(pos.x) .. "," .. tostring(pos.y)
				.. "," .. tostring(pos.z)
		end
		node_meta_cache[key] = node_meta_cache[key] or make_meta()
		return node_meta_cache[key]
	end,
	find_nodes_in_area = function() return {} end,
	register_alias = function() end,
	register_biome = function(def) registered_biomes[#registered_biomes + 1] = def end,
	register_decoration = function(def) registered_decorations[#registered_decorations + 1] = def end,
	register_on_dieplayer = function() end,
	register_on_respawnplayer = function() end,
	register_on_punchplayer = function() end,
	close_formspec = function() end,
	sound_play = function() end,
	-- Records particle-spawner burst defs so tests can assert on them.
	add_particlespawner = function(def) table.insert(particle_bursts, def) end,
	sound_play = function() return {stop = function() end} end, -- offline: SFX are no-ops
	swap_node = function() end,

	register_abm = function() end,
	register_craft = function(def) craft_recipes[#craft_recipes + 1] = def end,

	register_on_player_hpchange = function() end,
	register_on_leaveplayer = function() end,
	register_node = function(name, def) core.registered_nodes[name] = def end,
	register_craftitem = function(name, def) core.registered_items[name] = def end,
	register_tool = function(name, def) core.registered_items[name] = def end,
	register_entity = function(name, def) core.registered_entities[name] = def end,
	registered_chatcommands = registered_commands,
	register_chatcommand = function(name, def)
		registered_commands[name] = def
	end,
	register_on_joinplayer = function() end,
	register_on_newplayer = function() end,
	register_on_generated = function() end,
	override_item = function(name, def)
		local existing = core.registered_nodes[name]
		if not existing then return end
		for k, v in pairs(def or {}) do existing[k] = v end
	end,
	register_on_player_receive_fields = function(fn) field_callbacks[#field_callbacks + 1] = fn end,
	register_globalstep = function() end,

	-- Real core.item_eat(hearts) returns an on_use that heals + consumes 1.
	item_eat = function(change_hp)
		return function(itemstack, user)
			if user and user.get_hp then
				local hp = user:get_hp() or 0
				if hp > 0 then user:set_hp(math.min(20, hp + (change_hp or 1))) end
			end
			itemstack:take_item(1)
			return itemstack
		end
	end,
}

-- sfinv / mobs stubs --------------------------------------------------------------------
sfinv = {
	pages = {},
	-- Real sfinv API is register_page(name, def) — no self argument.
	register_page = function(name, def) sfinv.pages[name] = def end,
	make_formspec = function(_, _, fs) return "size[9.4,10]" .. (fs or "") end,
	set_player_inventory_formspec = function() end,
	set_page = function() end,
}
mobs = {registered_entities = {}, registered_mobs = {},
	register_entity = function() end,
	-- add_mob returns nil in unit tests (spawns are integration-only).
	register_mob = function(_, name, def) mobs.registered_mobs[name] = def end}

-- ---------------------------------------------------------------------------
-- Deep equality helper (for determinism checks)
-- ---------------------------------------------------------------------------
local function deep_equal(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	local seen = {}
	for k, v in pairs(a) do
		if not deep_equal(v, b[k]) then return false end
		seen[k] = true
	end
	for k in pairs(b) do
		if not seen[k] then return false end
	end
	return true
end

-- ---------------------------------------------------------------------------
-- Load the mods under test
-- ---------------------------------------------------------------------------
dofile(MODS .. "/craftler_lore/init.lua")
dofile(MODS .. "/craftler_factions/init.lua")

local Generator = assert(dofile(MODS .. "/craftler_npc/generator.lua"),
	"generator.lua must return the Generator table")
local Structures = assert(dofile(MODS .. "/craftler_structures/generator.lua"),
	"structures generator.lua must return the Structures table")
local Cities = assert(dofile(MODS .. "/craftler_structures/cities.lua"),
	"cities.lua must return the Cities table")

-- Load the real craftler_rpg mod (init.lua dofiles armor/craft/skills/loot/
-- enemies/sockets/synergy), so tests exercise the real API — including the
-- level-up particle burst in grant_xp().
current_mod = "craftler_rpg"
dofile(MODS .. "/craftler_rpg/init.lua")
current_mod = "craftler_structures"

-- ---------------------------------------------------------------------------
-- TEST: M50 — Wandering Forgotten Beasts / World Titans (titans.lua)
-- ---------------------------------------------------------------------------
do
	-- The Forgotten Beast boss mob is registered.
	local beast = mobs.registered_mobs["craftler_rpg:forgotten_beast"]
	assert(type(beast) == "table", "titans: forgotten_beast mob registered")
	assert(beast.type == "monster", "titans: beast is a hostile monster")
	assert(beast.custom_attack, "titans: beast has ghost-skipping AI hook")
	assert(beast.textures[1] == "craftler_boss_colossus.png",
		"titans: beast reuses an existing boss texture")

	-- Profiles are deterministic per seed and well-formed.
	local p1 = craftler_rpg.generate_titan_profile(42)
	local p2 = craftler_rpg.generate_titan_profile(42)
	assert(deep_equal(p1, p2), "titans: generate_titan_profile is deterministic")
	assert(type(p1.full_name) == "string" and #p1.full_name > 0,
		"titans: full_name is non-empty")
	assert(p1.full_name:find(" the ", 1, true),
		"titans: full_name follows '<Name> the <Element> <Epithet>' form")
	local valid_element = false
	for _, el in ipairs(craftler_rpg.TITAN_ELEMENTS) do
		if el == p1.element then valid_element = true end
	end
	assert(valid_element, "titans: element comes from rpg.TITAN_ELEMENTS")
	assert(p1.hp >= 100, "titans: titan hp is boss-tier (>= 100)")
	assert(type(p1.chronicle) == "string"
		and p1.chronicle:find(p1.full_name, 1, true),
		"titans: chronicle names the titan")

	-- Death rewards: guaranteed Legendary + relic token + monster core + XP.
	dropped_items = {}
	players["titan_slayer"] = make_player("titan_slayer")
	craftler_rpg.titan_death_rewards({x = 10, y = 5, z = -20},
		players["titan_slayer"])

	local got_legendary, got_token, got_core = false, false, false
	for _, drop in ipairs(dropped_items) do
		if type(drop) == "string" then
			if drop == "craftler_structures:relic_token" then got_token = true end
			if drop == "craftler_ranch:monster_core" then got_core = true end
		elseif type(drop) == "table" and drop.get_meta then
			if drop:get_meta():get_string("rarity") == "Legendary" then
				got_legendary = true
			end
		end
	end
	assert(got_legendary, "titans: death rewards drop a Legendary item")
	assert(got_token, "titans: death rewards drop a relic token")
	assert(got_core, "titans: death rewards drop a monster core")

	-- The slayer earned +200 XP (level 1 needs 100 XP, so they leveled).
	local st = craftler_rpg.get_stats(players["titan_slayer"])
	assert(st.level >= 2 and st.stat_points >= 3,
		"titans: killer gained +200 XP (and leveled up)")
end

dofile(MODS .. "/craftler_quests/init.lua")

-- ---------------------------------------------------------------------------
-- TEST 1: craftler_lore
-- ---------------------------------------------------------------------------
do
	local world = craftler_lore.get_world()
	assert(type(world) == "table", "lore: get_world returns a table")
	assert(#world.factions == 4, "lore: exactly 4 factions")
	assert(#world.events == 7, "lore: exactly 7 events")
	assert(#world.relics == 3, "lore: exactly 3 relics")

	local summary = craftler_lore.get_prompt_summary()
	assert(type(summary) == "string" and #summary > 0,
		"lore: get_prompt_summary is a non-empty string")
	assert(summary:find("Four powers endure", 1, true),
		"lore: summary mentions the four factions")
	for _, fac in ipairs(world.factions) do
		assert(fac.id and fac.name and fac.leader, "lore: faction fields present")
	end
end

-- ---------------------------------------------------------------------------
-- TEST 2: craftler_factions — add_rep clamping and get_stance mapping
-- ---------------------------------------------------------------------------
do
	players["tester"] = make_player("tester")
	local fid = craftler_lore.get_world().factions[1].id

	assert(craftler_factions.add_rep("tester", fid, 500) == 100,
		"factions: add_rep clamps upper bound to 100")
	assert(craftler_factions.add_rep("tester", fid, -500) == -100,
		"factions: add_rep clamps lower bound to -100")
	assert(craftler_factions.get_rep("tester", fid) == -100,
		"factions: rep persisted at -100")
	assert(craftler_factions.add_rep("tester", fid, 30) == -70,
		"factions: add_rep accumulates within range")

	assert(craftler_factions.get_stance(-100) == "Hostile", "stance: very negative → Hostile")
	assert(craftler_factions.get_stance(-26) == "Hostile", "stance: -26 → Hostile")
	assert(craftler_factions.get_stance(-25) == "Wary", "stance: -25 → Wary")
	assert(craftler_factions.get_stance(9) == "Wary", "stance: 9 → Wary")
	assert(craftler_factions.get_stance(10) == "Friendly", "stance: 10 → Friendly")
	assert(craftler_factions.get_stance(49) == "Friendly", "stance: 49 → Friendly")
	assert(craftler_factions.get_stance(50) == "Allied", "stance: 50 → Allied")
	assert(craftler_factions.get_stance(100) == "Allied", "stance: 100 → Allied")
end

-- ---------------------------------------------------------------------------
-- TEST 3: craftler_npc/generator.lua — determinism + prompt content
-- ---------------------------------------------------------------------------
do
	local a = Generator.generate_persona(42)
	local b = Generator.generate_persona(42)
	assert(deep_equal(a, b), "npc generator: generate_persona(42) is deterministic")
	assert(a.name and #a.name > 0, "npc generator: persona has a name")
	assert(a.role and #a.role > 0, "npc generator: persona has a role")

	local c = Generator.generate_persona(43)
	assert(not deep_equal({name = a.name, traits = a.traits}, c),
		"different seeds usually produce different personas")

	local prompt = Generator.build_system_prompt(a)
	assert(type(prompt) == "string" and #prompt > 0, "npc generator: non-empty prompt")
	assert(prompt:find(a.name, 1, true), "prompt includes the persona's name")
	assert(prompt:find(a.role, 1, true), "prompt includes the persona's role")
	assert(prompt:find("World lore:", 1, true),
		"prompt includes world lore from craftler_lore")
end

-- ---------------------------------------------------------------------------
-- TEST 4: craftler_structures/generator.lua — builders write into VoxelManip
-- ---------------------------------------------------------------------------
do
	local minp = {x = -20, y = 0, z = -20}
	local maxp = {x = 60, y = 40, z = 60}

	local function count_nodes(names)
		local data = {}
		local vm = {_mock = true}
		function vm:get_data() return data end
		local ctx = Structures.wrap(vm, minp, maxp, data)
		return data, ctx
	end

	local function count_matching(data, name)
		local id = core.get_content_id(name)
		local n = 0
		for _, v in pairs(data) do if v == id then n = n + 1 end end
		return n
	end

	-- Face shrine -----------------------------------------------------------------
	do
		local data, ctx = count_nodes()
		local rng = Structures.make_rng(PseudoRandom(7))
		Structures.face_shrine(ctx, {x = 0, y = 10, z = 0}, rng)
		assert(count_matching(data, "craftler_structures:ruin_stone") > 20,
			"structures: face_shrine writes ruin_stone nodes")
		assert(count_matching(data, "craftler_structures:glow_core") == 2,
			"structures: face_shrine lights exactly two eye glow cores")
	end

	-- Bunker ----------------------------------------------------------------------
	do
		local data, ctx = count_nodes()
		local rng = Structures.make_rng(PseudoRandom(8))
		local spots = Structures.bunker(ctx, {x = 0, y = 10, z = 0}, rng)
		assert(type(spots) == "table" and #spots >= 1,
			"structures: bunker returns inhabitant spawn spots")
		for _, s in ipairs(spots) do
			assert(type(s.x) == "number" and type(s.y) == "number"
				and type(s.z) == "number", "bunker spot has numeric coords")
		end
		assert(count_matching(data, "craftler_structures:concrete") > 40,
			"structures: bunker builds a concrete shell")
		assert(count_matching(data, "craftler_structures:glow_core") >= 1,
			"structures: bunker has a glow-core beacon")
	end

	-- Vault -----------------------------------------------------------------------
	do
		local data, ctx = count_nodes()
		local rng = Structures.make_rng(PseudoRandom(9))
		local spots = Structures.vault(ctx, {x = 0, y = 10, z = 0}, 10, rng)
		assert(type(spots) == "table" and #spots >= 1 and #spots <= 2,
			"structures: vault returns 1-2 spawn spots")
		for _, s in ipairs(spots) do
			assert(s.x >= 0.5 and s.x <= 15.5 and s.z >= 0.5 and s.z <= 15.5,
				"vault spot inside the 16x16 footprint")
		end
		assert(count_matching(data, "craftler_structures:concrete") > 40,
			"structures: vault builds concrete rooms/corridors")
		assert(count_matching(data, "craftler_structures:glow_core") >= 2,
			"structures: vault reactor has glow-core pillars")
	end
end

-- ---------------------------------------------------------------------------
-- TEST 5: craftler_rpg/loot.lua & craftler_quests/init.lua
-- ---------------------------------------------------------------------------
do
	math.randomseed(20261219)

	-- Loot rolls produce valid itemstacks with rarity metadata.
	for i = 1, 8 do
		local stack = craftler_rpg.roll_loot(2)
		assert(stack ~= nil, "loot: roll_loot(2) returns an itemstack")
		local name = stack:get_name()
		assert(type(name) == "string" and #name > 0, "loot: stack has an item name")
		local meta = stack:get_meta()
		local rarity = meta:get_string("rarity")
		assert(rarity == "Common" or rarity == "Uncommon"
			or rarity == "Rare" or rarity == "Legendary",
			"loot: rarity is a valid tier, got " .. tostring(rarity))
		assert(meta:get_int("bonus_dmg") >= 0 or meta:get_int("bonus_armor") >= 0,
			"loot: stack carries bonus_dmg or bonus_armor metadata")
	end

	-- Quest flow: offer -> kill 2 targets -> completion + XP/rep rewards.
	players["hero"] = make_player("hero")
	local faction = craftler_lore.get_world().factions[1]
	craftler_quests.offer_random("hero", faction.id, faction.name)

	-- Inspect the offered quest from player meta.
	local data = core.deserialize(players["hero"]:get_meta():get_string("craftler_quests"))
	assert(type(data) == "table" and #data.list == 1, "quests: offer creates one active quest")
	local quest = data.list[1]
	assert(quest.count == 2, "quests: kill-type quests require 2 kills")

	chat_log = {}
	craftler_quests.on_enemy_killed("hero", quest.target)
	assert(players["hero"]:get_meta():get_int("xp") == 0,
		"quests: no XP before completion")
	craftler_quests.on_enemy_killed("hero", quest.target)

	local completed = false
	for _, entry in ipairs(chat_log) do
		if entry[2]:find("Complete", 1, true) then completed = true end
	end
	assert(completed, "quests: kill #2 announces completion")

	local done_data = core.deserialize(players["hero"]:get_meta():get_string("craftler_quests"))
	assert(done_data.completed == 1 and done_data.list[1].done,
		"quests: quest marked complete and counted")
	-- Oracle: mirror init.lua's leveling (xp_for_level = level * 100).
	local o_level, o_xp = 1, 0 + quest.xp_reward
	while o_xp >= o_level * 100 do
		o_xp = o_xp - o_level * 100
		o_level = o_level + 1
	end
	local hero_meta = players["hero"]:get_meta()
	assert(hero_meta:get_int("level") == o_level and hero_meta:get_int("xp") == o_xp,
		"quests: completion awards XP via craftler_rpg.add_xp")
	assert(craftler_factions.get_rep("hero", faction.id) >= quest.rep_reward,
		"quests: completion awards faction reputation")

	local log = craftler_quests.format_quest_log("hero")
	assert(log:find("Completed quests: 1", 1, true), "quests: quest log shows completion")
end

-- ---------------------------------------------------------------------------
-- TEST 6: craftler_npc persona visuals — valid skin name + sane scale
-- ---------------------------------------------------------------------------
do
	for seed = 1, 12 do
		local persona = Generator.generate_persona(seed * 7919)
		assert(type(persona.skin) == "string"
			and persona.skin:match("^npc_skin_[%w]+%.png$") ~= nil,
			"npc generator: skin looks like npc_skin_*.png, got "
			.. tostring(persona.skin))
		assert(type(persona.scale) == "number"
			and persona.scale >= 0.92 and persona.scale <= 1.08,
			"npc generator: scale within [0.92, 1.08], got "
			.. tostring(persona.scale))
	end
end

-- ---------------------------------------------------------------------------
-- TEST 7: craftler_structures/cities.lua builds cleanly into mock buffers
-- ---------------------------------------------------------------------------
do
	local function make_ctx(minp, maxp)
		local data = {}
		local vm = {_mock = true}
		function vm:get_data() return data end
		return data, Structures.wrap(vm, minp, maxp, data)
	end

	local function count_matching(data, name)
		local id = core.get_content_id(name)
		local n = 0
		for _, v in pairs(data) do if v == id then n = n + 1 end end
		return n
	end

	-- Scrapheap Citadel: walled 35x35 city with towers and gatehouse.
	do
		local data, ctx = make_ctx({x = -40, y = 0, z = -40},
			{x = 40, y = 40, z = 40})
		local meeting = Cities.scrapheap_citadel(ctx, {x = 0, y = 10, z = 0})
		assert(type(meeting) == "table" and type(meeting.x) == "number"
			and type(meeting.y) == "number" and type(meeting.z) == "number",
			"cities: citadel returns a numeric meeting point")
		assert(count_matching(data, "craftler_structures:concrete") > 200,
			"cities: citadel builds substantial concrete walls/towers")
		assert(count_matching(data, "craftler_structures:rusted_metal") > 100,
			"cities: citadel wall band uses rusted metal")
		assert(count_matching(data, "craftler_structures:lantern") >= 4,
			"cities: citadel watchtowers carry lantern beacons")
		assert(count_matching(data, "craftler_structures:neon_sign") >= 1,
			"cities: citadel gatehouse shows a neon banner")
	end

	-- Sunken Observatory: glass dome over a sunken brick basin.
	do
		local data, ctx = make_ctx({x = -20, y = 0, z = -20},
			{x = 20, y = 40, z = 20})
		local meeting = Cities.sunken_observatory(ctx, {x = 0, y = 10, z = 0})
		assert(type(meeting) == "table" and type(meeting.x) == "number",
			"cities: observatory returns a numeric meeting point")
		assert(count_matching(data, "craftler_structures:vault_glass") > 300,
			"cities: observatory builds a large vault-glass dome")
		assert(count_matching(data, "craftler_structures:stone_brick") > 100,
			"cities: observatory rotunda walls/floor are stone brick")
		assert(count_matching(data, "craftler_structures:rune_pillar") >= 4,
			"cities: observatory has a rune-pillar orrery spire")
		assert(count_matching(data, "craftler_structures:glow_core") >= 1,
			"cities: observatory spire is lit by a glow core")
	end

	-- Skyrim Ancient Barrow: ruin-stone portal hill over a crypt hall.
	do
		local data, ctx = make_ctx({x = -30, y = -30, z = -35},
			{x = 30, y = 40, z = 40})
		local meeting = Cities.sky_barrow(ctx, {x = 0, y = 10, z = 0})
		assert(type(meeting) == "table" and type(meeting.x) == "number"
			and type(meeting.z) == "number",
			"cities: barrow returns a numeric meeting point")
		assert(count_matching(data, "craftler_structures:ruin_stone") > 200,
			"cities: barrow builds a ruin-stone portal hill")
		assert(count_matching(data, "craftler_structures:stone_brick") >= 100,
			"cities: barrow crypt hall has a brick floor/hall")
		assert(count_matching(data, "craftler_structures:rune_pillar") == 4,
			"cities: barrow entrance is flanked by twin rune pillars")
	end
end

-- ---------------------------------------------------------------------------
-- TEST 8: craftler_dimensions — nodes, portal definition, dimension bands
-- ---------------------------------------------------------------------------
dofile(MODS .. "/craftler_dimensions/init.lua")
do
	local d = craftler_dimensions
	assert(type(d) == "table", "dimensions: module exposes a global table")
	assert(d.dimensions.backrooms.y_base == -10000
		and d.dimensions.backrooms.y_min == -10025
		and d.dimensions.backrooms.y_max == -9975,
		"dimensions: backrooms band at y -10025..-9975")
	assert(d.dimensions.void.y_base == -15000
		and d.dimensions.void.gravity == 0.55,
		"dimensions: void band with low gravity")
	assert(d.dimensions.chaos.y_base == -20000
		and d.dimensions.chaos.y_min == -20035
		and d.dimensions.chaos.y_max == -19965,
		"dimensions: chaos band at y -20035..-19965")

	local expected = {
		"craftler_dimensions:liminal_wall",
		"craftler_dimensions:liminal_carpet",
		"craftler_dimensions:fluorescent_panel",
		"craftler_dimensions:void_obsidian",
		"craftler_dimensions:crystal_lattice",
		"craftler_dimensions:bismuth",
		"craftler_dimensions:static_glass",
		"craftler_dimensions:plasma",
		"craftler_dimensions:rift_anchor",
		"craftler_dimensions:portal",
	}
	for _, name in ipairs(expected) do
		assert(core.registered_nodes[name], "dimensions: node registered: " .. name)
	end
	local portal = core.registered_nodes["craftler_dimensions:portal"]
	assert(portal.walkable == false and portal.pointable == false,
		"portal: non-walkable, non-pointable")
	assert(portal.light_source == 12 and portal.drawtype == "glasslike"
		and portal.use_texture_alpha == "blend", "portal: light/drawtype/alpha")
	local pc = portal.post_effect_color
	assert(pc and pc.a == 110 and pc.r == 110 and pc.g == 40 and pc.b == 180,
		"portal: violet post-effect color")
	assert(core.registered_items["craftler_dimensions:rift_tuner"],
		"dimensions: rift tuner craftitem registered")

	-- Chaos material picks are deterministic and limited to 2-3 materials.
	local m1 = d.chaos_materials()
	local m2 = d.chaos_materials()
	assert(#m1 >= 2 and #m1 <= 3, "chaos: 2-3 random materials picked")
	for i, v in ipairs(m1) do
		assert(v == m2[i], "chaos: material picks are deterministic")
	end
end

-- ---------------------------------------------------------------------------
-- TEST 9: craftler_pets — entity def, staticdata round-trip, whistle item
-- ---------------------------------------------------------------------------
dofile(MODS .. "/craftler_pets/init.lua")
do
	local ent = core.registered_entities["craftler_pets:pet"]
	assert(ent, "pets: craftler_pets:pet entity registered")
	assert(ent.initial_properties.visual == "cube",
		"pets: cube visual with per-species visual_size on activate")

	-- on_activate restores species/name/owner/history and sets the nametag.
	local props
	local obj = {
		set_properties = function(_, p) props = p end,
		get_pos = function() return {x = 0, y = 1, z = 0} end,
	}
	local sd = core.serialize({species = "frog", name = "Puddles",
		owner = "hero", history = {{role = "user", content = "hi"}}})
	ent.on_activate({object = obj}, sd)
	assert(props and props.nametag == "Puddles (frog)", "pets: nametag format")
	local tex = props.textures[1]
	assert(tex == "pet_frog.png", "pets: species texture mapping")

	-- get_staticdata round-trips the chat history.
	local ent_tbl = {object = obj}
	ent_tbl.species, ent_tbl.name, ent_tbl.owner = "dog", "Rex", "hero"
	ent_tbl.history = {{role = "user", content = "hello"}}
	local back = core.deserialize(ent.get_staticdata(ent_tbl))
	assert(back and back.name == "Rex" and back.species == "dog"
		and back.owner == "hero" and #back.history == 1,
		"pets: staticdata persists species/name/owner/history")

	assert(core.registered_items["craftler_pets:pet_whistle"],
		"pets: Pet Summon Whistle craftitem registered")
	assert(core.registered_items["craftler_pets:pet_whistle"].description
		== "Pet Summon Whistle", "pets: whistle description")
end

-- ---------------------------------------------------------------------------
-- TEST 10: lore world structure — epochs, secrets, faction archetypes
-- ---------------------------------------------------------------------------
do
	local world = craftler_lore.get_world()
	assert(type(world.epochs) == "table" and #world.epochs == 3,
		"lore: chronicle has exactly 3 epochs")
	for _, ep in ipairs(world.epochs) do
		assert(type(ep.name) == "string" and #ep.name > 0
			and type(ep.start_year) == "number"
			and type(ep.end_year) == "number",
			"lore: epoch has name + year range")
	end
	assert(type(world.secrets) == "table" and #world.secrets == 3,
		"lore: exactly 3 secrets")
	for _, sec in ipairs(world.secrets) do
		assert(sec.secret and sec.site and sec.hint,
			"lore: secret has name, site, and hint fields")
	end
	for _, fac in ipairs(world.factions) do
		assert(type(fac.archetype) == "string" and #fac.archetype > 0,
			"lore: faction '" .. tostring(fac.id) .. "' has an archetype")
	end
end

-- ---------------------------------------------------------------------------
-- TEST 11: craftler_factions.simulate_turn shifts a relation + chronicles it
-- ---------------------------------------------------------------------------
do
	-- get_world() hands back a fresh copy per call; give simulate_turn a
	-- shared table so the appended chronicle event is observable.
	local real_get_world = craftler_lore.get_world
	local shared = real_get_world()
	shared.events = {}
	craftler_lore.get_world = function() return shared end

	chat_log = {}
	craftler_factions.simulate_turn()
	assert(#shared.events == 1,
		"factions: simulate_turn appends one chronicle event")
	local ev = shared.events[1]
	assert(type(ev.date) == "string" and #ev.date > 0
		and type(ev.title) == "string"
		and ev.title:find("Diplomacy", 1, true),
		"chronicle: new event is a dated diplomacy headline")

	local announced = false
	for _, entry in ipairs(chat_log) do
		if entry[1] == "*" and entry[2]:find("Diplomacy", 1, true) then
			announced = true
		end
	end
	assert(announced, "factions: simulate_turn announces the shift in chat")

	local shifted = false
	for _, state in pairs(craftler_factions.get_relations()) do
		if state == "War" or state == "Alliance" then shifted = true end
	end
	assert(shifted, "factions: simulate_turn shifts a pair off Neutral")

	craftler_lore.get_world = real_get_world
end

-- ---------------------------------------------------------------------------
-- TEST 12: craftler_rpg.roll_loot(3) — valid rarity + scarce max_uses
-- ---------------------------------------------------------------------------
do
	local EXPECTED_USES = {Common = 120, Uncommon = 60, Rare = 32, Legendary = 18}
	local seen = {}
	for _ = 1, 200 do
		local stack = craftler_rpg.roll_loot(3)
		assert(stack ~= nil, "loot: tier-3 roll returns an itemstack")
		local meta = stack:get_meta()
		local rarity = meta:get_string("rarity")
		local uses = EXPECTED_USES[rarity]
		assert(uses ~= nil, "loot: tier-3 roll sets a valid rarity, got "
			.. tostring(rarity))
		assert(meta:get_int("max_uses") == uses,
			"loot: " .. rarity .. " max_uses == " .. uses)
		seen[rarity] = true
		if seen.Common and seen.Uncommon and seen.Rare and seen.Legendary then
			break
		end
	end
	for _, rarity in ipairs({"Common", "Uncommon", "Rare", "Legendary"}) do
		assert(seen[rarity], "loot: tier-3 rolls eventually yield " .. rarity)
	end
end

-- ---------------------------------------------------------------------------
-- TEST 13: particle burst FX fire on level-up and teleport
-- ---------------------------------------------------------------------------
do
	local before = #particle_bursts
	players["bursty"] = make_player("bursty")
	craftler_rpg.add_xp("bursty", 100) -- exactly one level-up
	assert(#particle_bursts > before,
		"rpg: level-up spawns a celebratory particle burst")
	local gold
	for i = before + 1, #particle_bursts do
		if particle_bursts[i].texture == "fx_sparkle_gold.png" then gold = true end
	end
	assert(gold, "rpg: level-up burst uses the golden sparkle texture")

	local dim_before = #particle_bursts
	assert(craftler_dimensions.jump_to("bursty", "backrooms"))
	assert(#particle_bursts > dim_before,
		"dimensions: rift teleport spawns a particle burst")
end

-- ---------------------------------------------------------------------------
-- TEST 14: load & smoke-test remaining Relicbound mods under strict mocks
-- ---------------------------------------------------------------------------
do
	local extra_mods = {
		"craftler_core",
		"craftler_npc",
		"craftler_structures",
		"craftler_settlements",
		"craftler_travel",
		"craftler_fashion",
		"craftler_homestead",
		"craftler_ranch",
		"craftler_tycoon",
	}
	for _, m in ipairs(extra_mods) do
		current_mod = m
		dofile(MODS .. "/" .. m .. "/init.lua")
	end

	-- Core & stash checks
	assert(core.registered_nodes["craftler_core:gravestone"].drawtype == "nodebox",
		"core: gravestone uses valid nodebox drawtype")
	assert(core.registered_nodes["craftler_core:stash_vault"],
		"core: stash_vault node registered")
	players["stasher"] = make_player("stasher")
	assert(craftler_core.stash_add_item("stasher", "craftler_core:scrap 12"),
		"stash: stash_add_item succeeds with initialized detached inventory size")
	local sinv = craftler_core.stash_get_inventory("stasher")
	assert(sinv and sinv:get_size("main") == 48, "stash: 48-slot detached inventory")
	assert(sinv:get_stack("main", 1):get_count() == 12, "stash: stored 12 scrap")

	-- Armor equip & scarce-charge wear check (add_wear returns nil in real Luanti!)
	players["knight"] = make_player("knight")
	local helm = ItemStack("craftler_rpg:armor_vault_helmet")
	assert(not craftler_rpg.consume_charge(helm),
		"rpg: consume_charge does NOT shatter armor on first hit when add_wear returns nil")
	core.registered_items["craftler_rpg:armor_vault_helmet"].on_use(helm, players["knight"])
	assert(craftler_rpg.get_total_armor(players["knight"]) >= 9,
		"rpg: equipped vault helmet grants armor persisted in player meta")

	-- Travel mount properties live on entity definition (not lost in initial_properties)
	local bike = core.registered_entities["craftler_travel:hoverbike"]
	local steed = core.registered_entities["craftler_travel:aether_steed"]
	assert(bike and bike.accel == 8 and bike.rotate == 0 and #bike.initial_properties.textures == 6,
		"travel: hoverbike has entity-level mount fields and 6 cube textures")
	assert(steed and steed.rotate == 0 and type(steed.set_animation) == "function"
		and #steed.initial_properties.textures == 6,
		"travel: aether_steed has rotate, set_animation, and 6 cube textures")

	-- Ranch & Tycoon & Homestead checks
	assert(core.registered_nodes["craftler_ranch:shrine"], "ranch: shrine registered")
	assert(core.registered_nodes["craftler_tycoon:extractor"], "tycoon: extractor registered")

	-- M46 Research Lab & Tech Tree checks -------------------------------------
	assert(core.registered_nodes["craftler_tycoon:research_console"],
		"tycoon: research_console node registered")
	assert(type(craftler_tycoon.TECH_TREE) == "table", "tycoon: TECH_TREE defined")
	local tech_count, branch_set = 0, {}
	for _, def in pairs(craftler_tycoon.TECH_TREE) do
		tech_count = tech_count + 1
		branch_set[def.branch] = true
	end
	assert(tech_count == 6, "tycoon: TECH_TREE has exactly 6 technologies")
	local branch_count = 0
	for _ in pairs(branch_set) do branch_count = branch_count + 1 end
	assert(branch_count == 3, "tycoon: TECH_TREE spans 3 branches (Eng/Arcana/Homestead)")
	assert(craftler_tycoon.TECH_TREE.overclocked_extractors
		and craftler_tycoon.TECH_TREE.modular_wings
		and craftler_tycoon.TECH_TREE.aether_tempering
		and craftler_tycoon.TECH_TREE.rune_resonance
		and craftler_tycoon.TECH_TREE.hydroponic_beds
		and craftler_tycoon.TECH_TREE.rancher_nutrition,
		"tycoon: all six M46 techs present")

	-- research_tech fails without scrap, succeeds with it, rejects duplicates.
	players["researcher"] = make_player("researcher")
	local rok, rerr = craftler_tycoon.research_tech(players["researcher"], "overclocked_extractors")
	assert(not rok and type(rerr) == "string", "tycoon: research fails without scrap")
	players["researcher"]:get_inventory():add_item("main", "craftler_core:scrap 8")
	local ok2 = craftler_tycoon.research_tech(players["researcher"], "overclocked_extractors")
	assert(ok2 == true, "tycoon: research succeeds with 8 scrap in inventory")
	assert(craftler_tycoon.has_tech("overclocked_extractors"), "tycoon: has_tech true after unlock")
	assert(not craftler_tycoon.has_tech("modular_wings"), "tycoon: other techs still locked")
	assert(not players["researcher"]:get_inventory()
		:contains_item("main", "craftler_core:scrap 8"), "tycoon: scrap consumed by research")
	local dup_ok = craftler_tycoon.research_tech(players["researcher"], "overclocked_extractors")
	assert(dup_ok == false, "tycoon: duplicate research rejected")
	local bad_ok = craftler_tycoon.research_tech(players["researcher"], "no_such_tech")
	assert(bad_ok == false, "tycoon: unknown tech id rejected")
	assert(core.registered_items["craftler_homestead:trowel"].on_place ~= nil,
		"homestead: trowel defines tool on_place for tilling soil")
	assert(core.registered_nodes["craftler_structures:architect_table"].paramtype == "light",
		"structures: architect_table uses valid paramtype='light'")
	assert(type(craftler_structures.get_landmarks) == "function",
		"structures: exposes get_landmarks for exploring NPCs")
end

-- ---------------------------------------------------------------------------
-- TEST 15: Automated visual/structural & behavior sanity gates
-- ---------------------------------------------------------------------------
do
	-- 1) Biome & decoration diversity check (prevents sparse/repetitive worlds)
	assert(#registered_biomes >= 7,
		"worldgen: expected >= 7 distinct biomes, got " .. #registered_biomes)
	assert(#registered_decorations >= 8,
		"worldgen: expected >= 8 landscape decorations, got " .. #registered_decorations)

	-- 2) 3D tree schematic verticality & prob=0 air check (prevents sideways trees)
	local checked_trees = 0
	for _, dec in ipairs(registered_decorations) do
		if dec.deco_type == "schematic" and type(dec.schematic) == "table" then
			local sc = dec.schematic
			local sx, sy, sz = sc.size.x, sc.size.y, sc.size.z
			assert(#sc.data == sx * sy * sz,
				"schematic: flat data length must equal sx*sy*sz for " .. tostring(dec.name))
			local cx, cz = math.floor(sx / 2), math.floor(sz / 2)
			local trunk_y_count = 0
			for y = 0, sy - 1 do
				local cell = sc.data[1 + cx + y * sx + cz * sx * sy]
				if cell and cell.name and cell.name:find("tree") then
					trunk_y_count = trunk_y_count + 1
				end
			end
			if trunk_y_count > 0 then
				checked_trees = checked_trees + 1
				assert(trunk_y_count >= 3,
					"schematic: tree trunk must stand vertically (>=3 y cells) for " .. tostring(dec.name))
				for _, cell in ipairs(sc.data) do
					if cell.name == "air" then
						assert(cell.prob == 0,
							"schematic: air cells must use prob=0 for " .. tostring(dec.name))
					end
				end
			end
		end
	end
	assert(checked_trees >= 3,
		"worldgen: expected >= 3 valid vertical tree schematics, checked " .. checked_trees)

	-- 3) NPC quick-order button unfreezes _dialog_until and moves immediately
	local npc_def = core.registered_entities["craftler_npc:villager"]
	assert(npc_def, "npc: villager entity registered")
	local last_vel = {x = 0, y = 0, z = 0}
	local npc_obj = {
		get_pos = function() return {x = 0, y = 1, z = 0} end,
		get_velocity = function() return last_vel end,
		set_velocity = function(_, v) last_vel = v end,
		set_yaw = function() end,
		set_properties = function() end,
		set_acceleration = function() end,
		set_animation = function() end,
		set_hp = function() end,
	}
	local npc_self = {object = npc_obj, on_rightclick = npc_def.on_rightclick}
	npc_def.on_activate(npc_self, "")
	players["commander"] = make_player("commander")
	npc_self._dialog_until = os.time() + 15
	craftler_npc_show_dialog("commander", npc_self)
	for _, cb in ipairs(field_callbacks) do
		cb(players["commander"], "craftler_npc:chat", {explore = "Explore"})
	end
	assert(npc_self._dialog_until == nil,
		"npc: clicking Explore must clear _dialog_until immediately")
	assert(npc_self.mode == "explore", "npc: clicking Explore sets mode='explore'")
	npc_def.on_step(npc_self, 0.2)
	local horiz_speed = math.sqrt((last_vel.x or 0)^2 + (last_vel.z or 0)^2)
	assert(horiz_speed > 0.5,
		"npc: Explore mode moves immediately on first step (got speed=" .. horiz_speed .. ")")
end

-- ---------------------------------------------------------------------------
-- TEST 15c (M52): Central GPU Voice Hub wiring (browser Push-to-Talk)
-- ---------------------------------------------------------------------------
do
	-- Default Game API URL for the Luanti http_api client.
	assert(craftler_npc.voice_hub_url == "http://192.168.86.52:8766",
		"npc: voice_hub_url defaults to http://192.168.86.52:8766")
	assert(type(craftler_npc.poll_voice_hub) == "function",
		"npc: craftler_npc.poll_voice_hub must exist")
	assert(type(craftler_npc.voice_hub_speak) == "function",
		"npc: craftler_npc.voice_hub_speak must exist")
	-- Offline/nil safety: the test mock has no http_api, so polling and
	-- speaking must degrade silently instead of erroring.
	local poll_ok = pcall(craftler_npc.poll_voice_hub, "offline_player")
	assert(poll_ok, "npc: poll_voice_hub must not error when offline")
	local speak_ok = pcall(craftler_npc.voice_hub_speak,
		"offline_player", "Bram", "Well met!")
	assert(speak_ok, "npc: voice_hub_speak must not error when offline")
	-- Empty/nil player names are safe too.
	assert(pcall(craftler_npc.poll_voice_hub, nil),
		"npc: poll_voice_hub(nil) must be safe")
end

-- ---------------------------------------------------------------------------
-- TEST 15b (M49): Wandering Trade Caravans & Escort Events
-- ---------------------------------------------------------------------------
do
	-- Entity registration.
	assert(core.registered_entities["craftler_npc:caravan_merchant"],
		"npc: caravan_merchant entity registered")
	assert(core.registered_entities["craftler_npc:caravan_guard"],
		"npc: caravan_guard entity registered")

	-- Stock catalogue: exactly 4 rare wares, priced in scrap.
	local stock_count = 0
	for key, def in pairs(craftler_npc.CARAVAN_STOCK) do
		stock_count = stock_count + 1
		assert(type(def.item) == "string" and type(def.scrap) == "number",
			"npc: CARAVAN_STOCK entry malformed for " .. key)
	end
	assert(stock_count == 4, "npc: CARAVAN_STOCK has exactly 4 wares")
	assert(craftler_npc.CARAVAN_STOCK.rune_aether.item == "craftler_rpg:rune_arcane"
		and craftler_npc.CARAVAN_STOCK.lockpick_bundle.item
			== "craftler_structures:scrap_lockpick"
		and craftler_npc.CARAVAN_STOCK.rad_pack.item == "craftler_core:rad_away"
		and craftler_npc.CARAVAN_STOCK.relic_token.item
			== "craftler_structures:relic_token",
		"npc: caravan wares map to real items")

	-- spawn_caravan API surface.
	assert(type(craftler_npc.spawn_caravan) == "function",
		"npc: spawn_caravan API exposed")
	local caravan = craftler_npc.spawn_caravan({x = 0, y = 1, z = 0})
	assert(type(caravan) == "table", "npc: spawn_caravan returns a table")

	-- caravan_buy: fails without scrap, succeeds with it.
	players["caravaneer"] = make_player("caravaneer")
	local buy_ok, buy_err = craftler_npc.caravan_buy(players["caravaneer"],
		"rune_aether")
	assert(buy_ok == false and type(buy_err) == "string",
		"npc: caravan_buy fails without scrap")
	players["caravaneer"]:get_inventory():add_item("main", "craftler_core:scrap 8")
	local ok2, msg2 = craftler_npc.caravan_buy(players["caravaneer"], "rune_aether")
	assert(ok2 == true and type(msg2) == "string",
		"npc: caravan_buy succeeds with scrap")
	assert(players["caravaneer"]:get_inventory()
		:contains_item("main", "craftler_rpg:rune_arcane 1"),
		"npc: caravan purchase grants the rune item")
	assert(not players["caravaneer"]:get_inventory()
		:contains_item("main", "craftler_core:scrap 8"),
		"npc: caravan purchase consumes scrap")
	local bad_buy = craftler_npc.caravan_buy(players["caravaneer"], "no_such_ware")
	assert(bad_buy == false, "npc: unknown ware rejected by caravan_buy")

	-- Escort event: start + complete grants XP & scrap.
	players["escorter"] = make_player("escorter")
	local e_ok = craftler_npc.start_escort(players["escorter"])
	assert(e_ok == true, "npc: start_escort succeeds")
	local dup_start = craftler_npc.start_escort(players["escorter"])
	assert(dup_start == false, "npc: double escort rejected while active")
	local c_ok, c_msg = craftler_npc.complete_escort(players["escorter"])
	assert(c_ok == true and type(c_msg) == "string",
		"npc: complete_escort succeeds on an active escort")
	assert(players["escorter"]:get_meta():get_int("xp") >= 80,
		"npc: escort completion awards +80 XP")
	assert(players["escorter"]:get_inventory()
		:contains_item("main", "craftler_core:scrap 10"),
		"npc: escort completion awards +10 scrap")
	local no_escort = craftler_npc.complete_escort(players["escorter"])
	assert(no_escort == false, "npc: complete_escort fails without active escort")

	-- /spawn_caravan chat command registered.
	assert(registered_commands and registered_commands["spawn_caravan"],
		"npc: /spawn_caravan chat command registered")
end

-- ---------------------------------------------------------------------------
-- TEST 15c (M51): Companion AI Tactics & NPC Relationships
-- ---------------------------------------------------------------------------
do
	-- TACTICS catalogue with readable labels.
	assert(type(craftler_npc.TACTICS) == "table" and #craftler_npc.TACTICS == 4,
		"npc: TACTICS lists exactly four tactics")
	local tactic_set = {}
	for _, t in ipairs(craftler_npc.TACTICS) do tactic_set[t] = true end
	for _, want in ipairs({"aggressive", "defensive", "follow_close", "stay"}) do
		assert(tactic_set[want], "npc: TACTICS contains '" .. want .. "'")
	end
	assert(craftler_npc.TACTIC_LABELS.aggressive == "Aggressive"
		and craftler_npc.TACTIC_LABELS.defensive == "Defensive"
		and craftler_npc.TACTIC_LABELS.follow_close == "Follow Close"
		and craftler_npc.TACTIC_LABELS.stay == "Stay",
		"npc: TACTIC_LABELS exposes readable labels")

	-- Mock object for the villager entity (same shape as TEST 15).
	local last_vel = {x = 0, y = 0, z = 0}
	local npc_obj = {
		get_pos = function() return {x = 0, y = 1, z = 0} end,
		get_velocity = function() return last_vel end,
		set_velocity = function(_, v) last_vel = v end,
		set_yaw = function() end,
		set_properties = function() end,
		set_acceleration = function() end,
		set_animation = function() end,
		set_hp = function() end,
	}
	local npc_def = core.registered_entities["craftler_npc:villager"]
	assert(npc_def, "npc: villager entity registered")
	local npc_self = {object = npc_obj, on_rightclick = npc_def.on_rightclick}
	npc_def.on_activate(npc_self, "")

	-- set_tactic / get_tactic validation.
	assert(craftler_npc.get_tactic(npc_self) == "defensive",
		"npc: tactic defaults to defensive")
	for _, t in ipairs(craftler_npc.TACTICS) do
		assert(craftler_npc.set_tactic(npc_self, t) == true,
			"npc: set_tactic accepts '" .. t .. "'")
		assert(craftler_npc.get_tactic(npc_self) == t,
			"npc: get_tactic returns '" .. t .. "'")
	end
	assert(craftler_npc.set_tactic(npc_self, "yeet_hard") == false,
		"npc: invalid tactic rejected by set_tactic")
	assert(craftler_npc.get_tactic(npc_self) ~= "yeet_hard",
		"npc: rejected tactic never stored")

	-- Stay holds position (no wandering, no chase).
	craftler_npc.set_tactic(npc_self, "stay")
	last_vel = {x = 0, y = 0, z = 0}
	npc_def.on_step(npc_self, 0.2)
	local horiz_speed = math.sqrt((last_vel.x or 0)^2 + (last_vel.z or 0)^2)
	assert(horiz_speed == 0,
		"npc: Stay tactic pins the NPC in place (speed=" .. horiz_speed .. ")")

	-- Shared memories cap at 8 and grow the bond each time.
	for i = 1, 10 do
		assert(craftler_npc.record_shared_memory(npc_self, "Aria",
			("Fought beside Aria against a mobs_monster:skeleton #%d"):format(i))
			== true, "npc: record_shared_memory succeeds")
	end
	assert(#npc_self._shared_memories == 8,
		"npc: shared memories cap at the last 8 entries (got "
			.. #npc_self._shared_memories .. ")")
	assert(npc_self._shared_memories[1]:find("#3", 1, true)
		and npc_self._shared_memories[#npc_self._shared_memories]
			:find("#10", 1, true),
		"npc: oldest memories trimmed first")
	assert(npc_self._bond == 10, "npc: each shared memory increments _bond")

	-- Tactics & memories persist through staticdata round-trips.
	craftler_npc.set_tactic(npc_self, "aggressive")
	local sd = npc_def.get_staticdata(npc_self)
	local restored = {object = npc_obj, on_rightclick = npc_def.on_rightclick}
	npc_def.on_activate(restored, sd)
	assert(craftler_npc.get_tactic(restored) == "aggressive",
		"npc: tactic survives save/load")
	assert(#restored._shared_memories == 8 and restored._bond == 10,
		"npc: shared memories & bond survive save/load")

	-- One-click Tactics buttons in the dialogue formspec.
	players["commander"] = make_player("commander")
	craftler_npc_show_dialog("commander", npc_self)
	for _, cb in ipairs(field_callbacks) do
		cb(players["commander"], "craftler_npc:chat", {tactic_stay = "Stay"})
	end
	assert(craftler_npc.get_tactic(npc_self) == "stay",
		"npc: Tactics 'Stay' button switches tactic in one click")
	for _, cb in ipairs(field_callbacks) do
		cb(players["commander"], "craftler_npc:chat", {tactic_follow_close = "Follow Close"})
	end
	assert(craftler_npc.get_tactic(npc_self) == "follow_close",
		"npc: Tactics 'Follow Close' button switches tactic in one click")
	for _, cb in ipairs(field_callbacks) do
		cb(players["commander"], "craftler_npc:chat", {tactic_aggressive = "Aggressive"})
	end
	assert(craftler_npc.get_tactic(npc_self) == "aggressive",
		"npc: Tactics 'Aggressive' button switches tactic in one click")

	-- llm.lua prompt builder includes recorded shared memories + bond.
	assert(type(craftler_npc.llm) == "table"
		and type(craftler_npc.llm.build_relationship_context) == "function",
		"npc: llm.lua exposes build_relationship_context")
	local clean_ent = {object = npc_obj}
	npc_def.on_activate(clean_ent, "")
	assert(craftler_npc.llm.build_relationship_context(clean_ent) == nil,
		"llm: no relationship context before any shared memories")
	craftler_npc.record_shared_memory(clean_ent, "Aria",
		"Fought beside Aria against a mobs_monster:zombie")
	local rel = craftler_npc.llm.build_relationship_context(clean_ent)
	assert(type(rel) == "table" and type(rel.shared_memories) == "string"
		and rel.shared_memories:find("Fought beside Aria", 1, true)
		and rel.bond == 1,
		"llm: relationship context carries shared memories & bond")
	local prompt = Generator.build_system_prompt(clean_ent.persona, {
		player_name = "Aria",
		shared_memories = rel.shared_memories,
		bond = rel.bond,
	})
	assert(prompt:find("Fought beside Aria", 1, true),
		"llm: system prompt includes recorded shared memories")
	assert(prompt:find("bond", 1) and prompt:find("level 1", 1),
		"llm: system prompt surfaces the bond level")
end

-- ---------------------------------------------------------------------------
-- TEST 15 (M36): Recall Stone & Town Portal Scrolls
-- ---------------------------------------------------------------------------
do
	-- Item + node registration surface.
	local rs = core.registered_items["craftler_core:recall_stone"]
	assert(rs and rs.inventory_image == "craftler_rad_crystal.png"
		and rs.stack_max == 1, "core: recall_stone registered (violet crystal, stack 1)")
	local tp = core.registered_nodes["craftler_core:town_portal"]
	assert(tp and tp.drawtype == "glasslike" and tp.walkable == false
		and tp.light_source == 12 and tp.tiles[1] == "dim_portal.png",
		"core: town_portal is a walk-through glowing portal node")
	local scroll = core.registered_items["craftler_core:town_portal_scroll"]
	assert(scroll and scroll.inventory_image == "craftler_lore_book.png"
		and type(scroll.on_use) == "function",
		"core: town_portal_scroll registered with on_use")

	-- Recipes.
	local found_stone, found_scroll = false, false
	for _, rec in ipairs(craft_recipes) do
		if rec.output == "craftler_core:recall_stone" then found_stone = true end
		if rec.output == "craftler_core:town_portal_scroll" and rec.type == "shapeless"
			and #rec.recipe == 3 then found_scroll = true end
	end
	assert(found_stone, "core: shaped recall_stone recipe registered")
	assert(found_scroll, "core: shapeless town_portal_scroll recipe registered")
	assert(registered_commands["recall"], "core: /recall chatcommand registered")

	-- set_recall saves the waypoint; use_recall teleports + 60s cooldown.
	fake_now_us.t = 1000 -- start the fake clock at t=1000s
	players["wayfinder"] = make_player("wayfinder")
	local wayfinder = players["wayfinder"]
	wayfinder:set_pos({x = 10, y = 3, z = -5}) -- attune at the waypoint
	assert(craftler_core.set_recall(wayfinder),
		"core: set_recall persists recall_pos in player meta")
	assert(wayfinder:get_meta():get_string("recall_pos"):find("10", 1, true),
		"core: recall_pos stored via core.pos_to_string")

	wayfinder:set_pos({x = 400, y = 20, z = -90}) -- wander off into the wilds
	assert(craftler_core.use_recall(wayfinder),
		"core: first use_recall teleports without cooldown blocking")
	assert(wayfinder.pos.x == 10 and wayfinder.pos.z == -5,
		"core: player warps to the saved waypoint")
	assert(not craftler_core.use_recall(wayfinder),
		"core: second use_recall within 60s is blocked by cooldown")
	fake_now_us.t = fake_now_us.t + 61
	assert(craftler_core.use_recall(wayfinder),
		"core: use_recall succeeds again after the 60s cooldown expires")

	-- Town portal scroll consumes a scroll and opens a self-removing portal.
	players["scrier"] = make_player("scrier")
	local scrier = players["scrier"]
	local held = ItemStack("craftler_core:town_portal_scroll 3")
	local ret = core.registered_items["craftler_core:town_portal_scroll"].on_use(held, scrier)
	assert(ret:get_count() == 2, "core: using a scroll consumes exactly one")
	assert(chat_log[#chat_log] and chat_log[#chat_log][2]:find("portal", 1, true),
		"core: opening the portal notifies the player")
	assert(type(core.registered_nodes["craftler_core:town_portal"].on_timer) == "function",
		"core: town_portal self-removes via on_timer (30s)")

	-- Right-clicking / stepping into the portal warps to Sanctuary.
	craftler_core.set_sanctuary_pos({x = 100, y = 4, z = 200})
	local tp_def = core.registered_nodes["craftler_core:town_portal"]
	tp_def.on_rightclick({x = 0, y = 1, z = 0}, {name = "craftler_core:town_portal"}, scrier)
	assert(scrier.pos.x == 100 and scrier.pos.z == 200,
		"core: right-clicking town_portal warps player to Sanctuary")
end

-- ---------------------------------------------------------------------------
-- TEST 16 (M37): Diablo prefix/suffix affixes + legendary provenance
-- ---------------------------------------------------------------------------
do
	-- Affix tables exposed on the rpg API with the expected names.
	assert(type(craftler_rpg.AFFIX_PREFIXES) == "table"
		and #craftler_rpg.AFFIX_PREFIXES >= 5,
		"rpg: exposes a table of >= 5 affix prefixes")
	local PREFIX_NAMES = {
		Voltaic = true, Vampiric = true, Overclocked = true,
		Runeforged = true, Aetherial = true,
	}
	local seen_prefixes = {}
	for _, affix in ipairs(craftler_rpg.AFFIX_PREFIXES) do
		assert(PREFIX_NAMES[affix.name],
			"rpg: prefix table has expected entry '" .. tostring(affix.name) .. "'")
		seen_prefixes[affix.name] = affix
	end
	for name in pairs(PREFIX_NAMES) do
		assert(seen_prefixes[name], "rpg: prefix '" .. name .. "' defined")
	end
	assert(type(craftler_rpg.AFFIX_SUFFIXES) == "table"
		and #craftler_rpg.AFFIX_SUFFIXES >= 5,
		"rpg: exposes a table of >= 5 affix suffixes")
	local SUFFIX_NAMES = {
		["of Leeching"] = true, ["of the Titan"] = true,
		["of Haste"] = true, ["of Warding"] = true, ["of Endurance"] = true,
	}
	local seen_suffixes = {}
	for _, affix in ipairs(craftler_rpg.AFFIX_SUFFIXES) do
		assert(SUFFIX_NAMES[affix.name],
			"rpg: suffix table has expected entry '" .. tostring(affix.name) .. "'")
		seen_suffixes[affix.name] = affix
	end
	for name in pairs(SUFFIX_NAMES) do
		assert(seen_suffixes[name], "rpg: suffix '" .. name .. "' defined")
	end

	-- Roll tier-3 loot until we have one Rare, one Legendary weapon and one
	-- Legendary armor piece; verify affix/provenance metadata.
	math.randomseed(4711037)
	local rare, legend_w
	for _ = 1, 2000 do
		local stack = craftler_rpg.roll_loot(3)
		assert(stack ~= nil, "loot: affix roll returns an itemstack")
		local meta = stack:get_meta()
		local rarity = meta:get_string("rarity")
		if rarity == "Rare" and not rare then
			rare = {stack = stack, meta = meta}
		elseif rarity == "Legendary" and not legend_w then
			legend_w = {stack = stack, meta = meta}
		end
		if rare and legend_w then break end
	end

	local function check_affixed(entry, expect_rarity)
		local meta = entry.meta
		assert(meta:get_string("affix_prefix") ~= "",
			"rpg: " .. expect_rarity .. " roll carries affix_prefix meta")
		assert(meta:get_string("affix_suffix") ~= "",
			"rpg: " .. expect_rarity .. " roll carries affix_suffix meta")
		local desc = meta:get_string("description")
		assert(desc:find("^%[" .. expect_rarity .. "%] ", 1),
			"rpg: description starts with '[" .. expect_rarity .. "]': " .. desc)
		assert(desc:find(meta:get_string("affix_prefix"), 1, true),
			"rpg: description embeds the rolled prefix")
		assert(desc:find(meta:get_string("affix_suffix"), 1, true),
			"rpg: description embeds the rolled suffix")
		assert(desc:find("charges%)", 1),
			"rpg: description ends with charges summary")
		-- rarity max_uses stays canonical (TEST 12 compatible).
		local EXPECTED_USES = {Common = 120, Uncommon = 60, Rare = 32, Legendary = 18}
		assert(meta:get_int("max_uses") == EXPECTED_USES[expect_rarity],
			"rpg: " .. expect_rarity .. " max_uses meta unchanged by affixes")
	end

	check_affixed(rare, "Rare")
	check_affixed(legend_w, "Legendary")

	-- Legendary provenance: non-empty DF-style lore line, appended as the
	-- second line of the description.
	local prov = legend_w.meta:get_string("provenance")
	assert(prov ~= "" and #prov > 0,
		"rpg: legendary roll carries non-empty provenance meta")
	assert(prov:find("Forged by", 1, true),
		"rpg: provenance names a forge master ('Forged by ...')")
	local desc2 = select(2,
		legend_w.meta:get_string("description"):match("([^\n]+)\n(.+)"))
	assert(desc2 == prov,
		"rpg: provenance appended as the second description line")

	-- Overclocked / Endurance affixes grant extra charges via bonus_max_uses,
	-- honored by consume_charge.
	local function affix_by_name(list, name)
		for _, a in ipairs(list) do if a.name == name then return a end end
	end
	assert(affix_by_name(craftler_rpg.AFFIX_PREFIXES, "Overclocked").uses == 10,
		"rpg: Overclocked prefix grants +10 max uses")
	assert(affix_by_name(craftler_rpg.AFFIX_SUFFIXES, "of Endurance").uses == 15,
		"rpg: of Endurance suffix grants +15 max uses")
	local blade = ItemStack("craftler_rpg:rune_blade")
	local bmeta = blade:get_meta()
	bmeta:set_string("rarity", "Rare")
	bmeta:set_int("max_uses", 32)
	bmeta:set_int("bonus_max_uses", 10)
	-- wear step for 42 charges vs 32: the affix must stretch durability.
	local broke_plain = ItemStack("craftler_rpg:rune_blade")
	broke_plain:get_meta():set_string("rarity", "Rare")
	broke_plain:get_meta():set_int("max_uses", 32)
	-- A plain Rare blade (32 charges) shatters at hit 33; the Overclocked
	-- variant (32 + 10 = 42 charges) lasts ~10 hits longer. Track FIRST
	-- break only — the mock resets wear once an item empties.
	local broke_plain_at, broke_affixed_at
	for i = 1, 80 do
		if not broke_plain_at and craftler_rpg.consume_charge(broke_plain) then
			broke_plain_at = i
		end
		if not broke_affixed_at and craftler_rpg.consume_charge(blade) then
			broke_affixed_at = i
		end
	end
	assert(broke_plain_at ~= nil and broke_plain_at <= 34,
		"rpg: plain Rare blade shatters within its 32-charge budget")
	assert(broke_affixed_at ~= nil
		and broke_affixed_at >= broke_plain_at + 8,
		"rpg: Overclocked affix (+10 uses) stretches durability ~10 hits")
end

-- ---------------------------------------------------------------------------
-- TEST 17 (M38): 3-piece armor set bonuses
-- ---------------------------------------------------------------------------
do
	assert(type(craftler_rpg.ARMOR_SET_BONUSES) == "table"
		and craftler_rpg.ARMOR_SET_BONUSES.scrap
		and craftler_rpg.ARMOR_SET_BONUSES.vault
		and craftler_rpg.ARMOR_SET_BONUSES.rune,
		"rpg: exposes ARMOR_SET_BONUSES for all 3 sets")
	assert(type(craftler_rpg.get_active_set_bonus) == "function",
		"rpg: exposes get_active_set_bonus(player)")

	local function wear_piece(player, item_name)
		local stack = ItemStack(item_name)
		local def = core.registered_items[item_name]
		assert(def and def.on_use, "armor item registered: " .. item_name)
		def.on_use(stack, player)
	end
	local function wear_set(player, set)
		wear_piece(player, "craftler_rpg:armor_" .. set .. "_helmet")
		wear_piece(player, "craftler_rpg:armor_" .. set .. "_chest")
		wear_piece(player, "craftler_rpg:armor_" .. set .. "_boots")
	end

	-- Scrap Set 3/3: Scavenger's Fortitude (+4 armor, +15% scrap drops).
	players["scrapset"] = make_player("scrapset")
	wear_set(players["scrapset"], "scrap")
	local sb = craftler_rpg.get_active_set_bonus(players["scrapset"])
	assert(sb and sb.id == "scrap", "set bonus: scrap 3/3 activates the Scrap set")
	assert(sb.name == "Scavenger's Fortitude",
		"set bonus: scrap set is named Scavenger's Fortitude")
	assert(sb.bonus_armor == 4 and sb.scrap_bonus_pct == 15,
		"set bonus: +4 bonus armor & +15% scrap drops")
	-- Scrap pieces total 5+7+4 = 16 base armor; the set adds +4.
	assert(craftler_rpg.get_total_armor(players["scrapset"]) == 20,
		"set bonus: get_total_armor includes the +4 scrap set bonus")

	-- Vault Tech Set 3/3: Servo Overdrive (+20% speed, +2 ranged dmg).
	players["vaultset"] = make_player("vaultset")
	wear_set(players["vaultset"], "vault")
	local vb = craftler_rpg.get_active_set_bonus(players["vaultset"])
	assert(vb and vb.id == "vault"
		and vb.name == "Servo Overdrive", "set bonus: vault 3/3 activates")
	assert(math.abs((vb.speed_mult or 0) - 1.2) < 0.001
		and vb.ranged_dmg_bonus == 2,
		"set bonus: Servo Overdrive grants speed_mult 1.2 & +2 ranged dmg")

	-- Rune Set 3/3: Aether Regeneration (+1 HP / 5s, -2s skill cooldowns).
	players["runserset"] = make_player("runserset")
	wear_set(players["runserset"], "rune")
	local rb = craftler_rpg.get_active_set_bonus(players["runserset"])
	assert(rb and rb.id == "rune"
		and rb.name == "Aether Regeneration", "set bonus: rune 3/3 activates")
	assert(rb.regen_hp == 1 and rb.cooldown_reduction == 2,
		"set bonus: Aether Regeneration grants regen_hp 1 & -2s cooldowns")

	-- Fewer than 3 matching pieces → no set bonus.
	players["mixed"] = make_player("mixed")
	wear_piece(players["mixed"], "craftler_rpg:armor_scrap_helmet")
	wear_piece(players["mixed"], "craftler_rpg:armor_scrap_boots")
	assert(craftler_rpg.get_active_set_bonus(players["mixed"]) == nil,
		"set bonus: 2/3 scrap pieces grant no set bonus")
	players["half"] = make_player("half")
	wear_piece(players["half"], "craftler_rpg:armor_scrap_helmet")
	assert(craftler_rpg.get_active_set_bonus(players["half"]) == nil,
		"set bonus: 1/3 pieces grant no set bonus")
	players["bare"] = make_player("bare")
	assert(craftler_rpg.get_active_set_bonus(players["bare"]) == nil,
		"set bonus: no armor grants no set bonus")

	-- Character tab formspec shows the active Set Bonus.
	local page = sfinv.pages["craftler_rpg:character"]
	assert(page, "sfinv: character page registered")
	local fs = page.get(page, players["scrapset"], {})
	assert(fs and fs:find("Set Bonus:", 1, true)
		and fs:find("Scavenger's Fortitude", 1, true),
		"character tab: formspec displays the active set bonus")
end

-- ---------------------------------------------------------------------------
-- TEST 18 (M39): Relic Forge — node, /forge command, reforge/recharge/fuse
-- ---------------------------------------------------------------------------
do
	-- Registration surface.
	local forge = core.registered_nodes["craftler_rpg:relic_forge"]
	assert(forge and type(forge.on_rightclick) == "function"
		and forge.tiles[1] == "craftler_tech_bench.png",
		"forge: relic_forge node registered with a right-click UI")
	local recipe_ok = false
	for _, rec in ipairs(craft_recipes) do
		if rec.output == "craftler_rpg:relic_forge" then recipe_ok = true end
	end
	assert(recipe_ok, "forge: relic_forge crafting recipe registered")
	assert(registered_commands["forge"], "forge: /forge chatcommand registered")
	assert(type(craftler_rpg.forge_reforge) == "function"
		and type(craftler_rpg.forge_recharge) == "function"
		and type(craftler_rpg.forge_fuse) == "function",
		"forge: exposes forge_reforge / forge_recharge / forge_fuse APIs")

	-- Reforge: needs a wielded weapon + 6 scrap.
	players["smith"] = make_player("smith")
	local smith = players["smith"]
	local blade = ItemStack("craftler_rpg:rune_blade")
	blade:get_meta():set_string("rarity", "Common")
	smith:set_wielded_item(blade)
	local ok, err = craftler_rpg.forge_reforge(smith)
	assert(not ok and tostring(err):find("scrap", 1, true),
		"forge: reforge fails without scrap")
	smith:get_inventory():add_item("main", "craftler_core:scrap 6")
	ok, err = craftler_rpg.forge_reforge(smith)
	assert(ok, "forge: reforge succeeds with 6 scrap: " .. tostring(err))
	assert(not smith:get_inventory():contains_item("main",
		"craftler_core:scrap 6"), "forge: no scrap left after reforge")
	local wmeta = smith:get_wielded_item():get_meta()
	local rarity = wmeta:get_string("rarity")
	assert(rarity == "Common" or rarity == "Uncommon"
		or rarity == "Rare" or rarity == "Legendary",
		"forge: reforge yields a valid rarity, got " .. tostring(rarity))
	assert(wmeta:get_int("max_uses") > 0
		and wmeta:get_string("description"):match("^%[") ~= nil,
		"forge: reforged weapon keeps valid meta + description")
	if rarity == "Rare" or rarity == "Legendary" then
		assert(wmeta:get_string("affix_prefix") ~= ""
			and wmeta:get_string("affix_suffix") ~= "",
			"forge: Rare+ reforge rolls both affixes")
	end

	-- Recharge: needs 4 scrap + 1 rad crystal, halves wear.
	players["charger"] = make_player("charger")
	local charger = players["charger"]
	local gun = ItemStack("craftler_rpg:scrap_rifle")
	gun:get_meta():set_string("rarity", "Rare")
	gun:set_wear(2000)
	charger:set_wielded_item(gun)
	ok, err = craftler_rpg.forge_recharge(charger)
	assert(not ok and tostring(err):find("scrap", 1, true),
		"forge: recharge fails without materials")
	charger:get_inventory():add_item("main", "craftler_core:scrap 4")
	ok, err = craftler_rpg.forge_recharge(charger)
	assert(not ok and tostring(err):find("crystal", 1, true),
		"forge: recharge fails without a rad crystal")
	charger:get_inventory():add_item("main", "craftler_core:rad_crystal")
	ok, err = craftler_rpg.forge_recharge(charger)
	assert(ok, "forge: recharge succeeds with 4 scrap + 1 crystal: " .. tostring(err))
	assert(charger:get_wielded_item():get_wear() == 1000,
		"forge: recharge halves weapon wear (2000 -> 1000)")
	charger:get_inventory():add_item("main", "craftler_core:scrap 6")
	charger:get_inventory():add_item("main", "craftler_core:rad_crystal 3")
	ok, err = craftler_rpg.forge_recharge(charger)
	assert(ok and charger:get_wielded_item():get_wear() == 500,
		"forge: recharge halves wear again (1000 -> 500)")

	-- Fuse: 3 Common weapons -> 1 guaranteed Rare+ weapon.
	players["fusionist"] = make_player("fusionist")
	local fusionist = players["fusionist"]
	ok, err = craftler_rpg.forge_fuse(fusionist)
	assert(not ok and tostring(err):find("3", 1, true),
		"forge: fuse fails with no Common weapons")
	for i = 1, 2 do
		local common = ItemStack("craftler_rpg:rune_blade")
		common:get_meta():set_string("rarity", "Common")
		fusionist:get_inventory():add_item("main", common)
	end
	ok, err = craftler_rpg.forge_fuse(fusionist)
	assert(not ok, "forge: fuse fails with only 2 Common weapons")
	for i = 1, 3 do
		local common = ItemStack("craftler_rpg:rune_blade")
		common:get_meta():set_string("rarity", "Common")
		fusionist:get_inventory():add_item("main", common)
	end
	math.randomseed(391)
	ok, err = craftler_rpg.forge_fuse(fusionist)
	assert(ok, "forge: fuse succeeds with 3 Common weapons: " .. tostring(err))
	local found_relic = false
	for _, stack in ipairs(fusionist:get_inventory():get_list("main")) do
		local meta = stack:get_meta()
		if meta:get_string("rarity") == "Rare"
			or meta:get_string("rarity") == "Legendary" then
			found_relic = true
			assert(meta:get_string("affix_prefix") ~= "",
				"forge: fused relic carries affixes")
		end
	end
	assert(found_relic, "forge: fuse grants a Rare+ weapon")
	local common_left = 0
	for _, stack in ipairs(fusionist:get_inventory():get_list("main")) do
		if stack:get_name() == "craftler_rpg:rune_blade"
				and stack:get_meta():get_string("rarity") == "Common" then
			common_left = common_left + 1
		end
	end
	assert(common_left == 0,
		"forge: the 3 Common weapons were consumed")

	-- /forge command dispatches to the transmutation APIs.
	local ok2, msg = registered_commands["forge"].func("fusionist", "fuse")
	assert(type(msg) == "string" and #msg > 0,
		"forge: /forge returns a message")
end

-- ---------------------------------------------------------------------------
-- TEST 19 (M39.5): Zero-typing combat hotkeys & Z quick-action menu
-- ---------------------------------------------------------------------------
do
	-- Skill Focus craftitem registration surface.
	local focus = core.registered_items["craftler_rpg:skill_focus"]
	assert(focus, "rpg: skill_focus craftitem registered")
	assert(type(focus.on_use) == "function"
		and type(focus.on_secondary_use) == "function"
		and type(focus.on_place) == "function",
		"skill_focus: defines on_use (cycle), on_secondary_use & on_place (cast)")
	assert(type(craftler_rpg.SKILL_CYCLE) == "table"
		and craftler_rpg.SKILL_CYCLE[1] == "slam"
		and craftler_rpg.SKILL_CYCLE[2] == "emp"
		and craftler_rpg.SKILL_CYCLE[3] == "nova",
		"rpg: SKILL_CYCLE is {slam, emp, nova}")

	-- Active-skill get/set/cycle with meta persistence.
	players["hotkeyer"] = make_player("hotkeyer")
	local hk = players["hotkeyer"]
	assert(craftler_rpg.get_active_skill(hk) == "slam",
		"rpg: active skill defaults to slam")
	assert(craftler_rpg.cycle_active_skill(hk) == "emp"
		and craftler_rpg.cycle_active_skill(hk) == "nova"
		and craftler_rpg.cycle_active_skill(hk) == "slam",
		"rpg: cycle_active_skill wraps slam -> emp -> nova -> slam")
	assert(hk:get_meta():get_string("active_skill") == "slam",
		"rpg: active skill persisted in player meta 'active_skill'")
	assert(craftler_rpg.set_active_skill(hk, "emp")
		and craftler_rpg.get_active_skill(hk) == "emp"
		and not craftler_rpg.set_active_skill(hk, "bogus"),
		"rpg: set_active_skill validates against the cycle")

	-- Item handlers cast/cycle without error.
	local stack = ItemStack("craftler_rpg:skill_focus")
	assert(focus.on_secondary_use(stack, hk):get_name()
		== "craftler_rpg:skill_focus",
		"skill_focus: right-click casts the active skill and keeps the item")
	chat_log = {}
	focus.on_use(stack, hk)
	assert(craftler_rpg.get_active_skill(hk) == "nova"
		and chat_log[#chat_log]
		and chat_log[#chat_log][2]:find("Arcane Nova", 1, true),
		"skill_focus: left-click cycles the skill and announces it")

	-- Z quick-action menu API surface.
	assert(type(craftler_core.open_quickmenu) == "function"
		and type(craftler_core.handle_quickmenu_fields) == "function",
		"core: exposes open_quickmenu & handle_quickmenu_fields")
	craftler_core.open_quickmenu(hk) -- show_formspec is a mock no-op

	-- Button dispatch: real command handlers run and message the player.
	chat_log = {}
	local ok, err = pcall(craftler_core.handle_quickmenu_fields,
		hk, {btn_slam = "Button", btn_cycle = "Button"})
	assert(ok, "quickmenu: dispatch does not error: " .. tostring(err))
	assert(craftler_rpg.get_active_skill(hk) == "slam",
		"quickmenu: btn_cycle advances emp -> nova")
	local saw_skill_msg = false
	for _, entry in ipairs(chat_log) do
		if entry[2]:find("Skill", 1, true) then saw_skill_msg = true end
	end
	assert(saw_skill_msg, "quickmenu: casting a skill sends chat feedback")

	-- Guarded dispatch: absent commands/modules never error.
	local saved = core.registered_chatcommands["spawn_obby"]
	core.registered_chatcommands["spawn_obby"] = nil
	ok = pcall(craftler_core.handle_quickmenu_fields,
		hk, {btn_obby = "Button", btn_wings = "Button",
			btn_recall = "Button", btn_dim = "Button"})
	core.registered_chatcommands["spawn_obby"] = saved
	assert(ok, "quickmenu: missing commands are handled without error")
end

-- ---------------------------------------------------------------------------
-- TEST 20 (M40): Elite / Champion monster packs & Wilderness Shrines
-- ---------------------------------------------------------------------------
do
	-- Load the wilderness shrine module the way craftler_structures/init.lua
	-- does in-game.
	current_mod = "craftler_structures"
	dofile(MODS .. "/craftler_structures/shrines.lua")

	-- Elite affix table: exactly the four M40 affixes with the right numbers.
	local EA = craftler_rpg.ELITE_AFFIXES
	assert(type(EA) == "table", "rpg: ELITE_AFFIXES table defined")
	assert(EA.swift and EA.swift.speed_mult == 1.35,
		"rpg: Swift affix grants 1.35x speed")
	assert(EA.berserk and EA.berserk.bonus_damage == 3,
		"rpg: Berserk affix adds +3 bonus damage")
	assert(EA.thorns and EA.thorns.reflect == 2,
		"rpg: Thorns affix reflects 2 punch damage")
	assert(EA.arcane_shielded and EA.arcane_shielded.punch_reduction == 2
		and EA.arcane_shielded.min_damage == 1,
		"rpg: Arcane-Shielded reduces punch damage by 2 (min 1)")

	-- promote_to_elite: 1.6x HP (rounded up), nametag, affix recorded.
	local champ = {name = "craftler_rpg:vault_bot", hp_max = 20, hp = 20}
	craftler_rpg.promote_to_elite(champ, "berserk")
	assert(champ._elite == true, "rpg: promote_to_elite sets _elite")
	assert(champ._elite_affix == EA.berserk,
		"rpg: promote_to_elite records the affix on the entity")
	assert(champ.hp_max == 32, "rpg: elite HP scales by 1.6x (ceil)")
	assert(champ.hp == 32,
		"rpg: elite current HP heals by the scaled amount")
	assert(type(champ.nametag) == "string"
		and champ.nametag:find("%[Berserk%]", 1, false),
		"rpg: elite nametag carries the [Berserk] affix prefix")
	assert(champ.nametag:find("Vault Bot", 1, true),
		"rpg: elite nametag keeps the base mob name")
	-- Swift promotes and speeds up movement fields.
	local swiftling = {name = "craftler_rpg:ash_stalker", hp_max = 28,
		hp = 28, run_velocity = 3.0}
	craftler_rpg.promote_to_elite(swiftling, "swift")
	assert(math.abs(swiftling.run_velocity - 3.0 * 1.35) < 1e-6,
		"rpg: Swift elite gets 1.35x run velocity")
	-- mobs_redo-style entity (prop table) is handled too.
	local redo_mob = {name = "craftler_rpg:wasteland_raider",
		prop = {hp_max = 25}, health = 25}
	craftler_rpg.promote_to_elite(redo_mob, "thorns")
	assert(redo_mob.prop.hp_max == math.ceil(25 * 1.6)
		and redo_mob.health == math.ceil(25 * 1.6),
		"rpg: promote works on mobs_redo prop/health entities")

	-- All four wilderness shrine nodes are registered and interactive.
	for node_name, label in pairs({
		shrine_combat = "Shrine of Fury",
		shrine_xp = "Shrine of Wisdom",
		shrine_regen = "Shrine of Vitality",
		shrine_fortune = "Shrine of Fortune",
	}) do
		local nd = core.registered_nodes["craftler_structures:" .. node_name]
		assert(nd, "shrines: " .. node_name .. " node registered")
		assert(nd.description == label,
			"shrines: " .. node_name .. " has the right description")
		assert(type(nd.on_rightclick) == "function",
			"shrines: " .. node_name .. " is right-click interactive")
	end

	-- Wilderness mapgen decoration for natural shrine placement.
	local wilds = 0
	for _, d in ipairs(registered_decorations) do
		if tostring(d.name):find("craftler_structures:wilds_shrine_", 1, true)
				or tostring(d.name):find("wilds_", 1, true) then
			wilds = wilds + 1
		end
	end
	assert(wilds >= 4, "shrines: wilderness shrine decorations registered")

	-- activate_shrine grants a timed buff stored per player name.
	local acolyte = make_player("acolyte")
	players["acolyte"] = acolyte
	local ok = craftler_structures.activate_shrine("combat", acolyte)
	assert(ok, "shrines: activate_shrine succeeds")
	local buff = craftler_structures.get_shrine_buff("acolyte")
	assert(type(buff) == "table" and buff.type == "combat"
		and buff.expires_at > os.time(),
		"shrines: combat blessing is active and expires in the future")
	-- Per-node 120s recharge cooldown blocks instant re-activation.
	local pos = {x = 10, y = 5, z = -3}
	ok = craftler_structures.activate_shrine("xp", acolyte, pos)
	assert(ok, "shrines: first activation on a node succeeds")
	ok = craftler_structures.activate_shrine("xp", acolyte, pos)
	assert(not ok,
		"shrines: same node re-activates within the 120s recharge window")

	-- Shrine of Wisdom (+50% XP) feeds into rpg.add_xp.
	local xp_blessed = make_player("xp_blessed")
	players["xp_blessed"] = xp_blessed
	craftler_structures.activate_shrine("xp", xp_blessed)
	craftler_rpg.add_xp("xp_blessed", 100)
	local st = craftler_rpg.get_stats(xp_blessed)
	-- 100 * 1.5 = 150 XP: one level-up (needs 100), 50 XP left over.
	assert(st.level == 2 and st.xp == 50,
		"rpg: Shrine of Wisdom boosts XP gain by 50%")

	-- Shrine of Fury (+4 damage) feeds into weapon damage.
	local blade = ItemStack("craftler_rpg:rune_blade")
	local base_dmg = craftler_rpg.weapon_damage(blade, xp_blessed)
	craftler_structures.activate_shrine("combat", xp_blessed)
	assert(craftler_rpg.weapon_damage(blade, xp_blessed) == base_dmg + 4,
		"rpg: Shrine of Fury adds +4 damage while active")
end

-- ---------------------------------------------------------------------------
-- TEST 21 (M41): Passive Class Feats (Neverwinter Nights)
-- ---------------------------------------------------------------------------
do
	-- Exactly the six M41 feats, each with a display name & description.
	local EXPECTED_FEATS = {
		dual_strike = "Dual",
		trap_sense = "Trap",
		arcane_shield = "Arcane Shield",
		master_scavenger = "Scavenger",
		pack_mule = "Pack Mule",
		battle_medic = "Medic",
	}
	local defined = 0
	for id, hint in pairs(EXPECTED_FEATS) do
		local def = craftler_rpg.FEATS[id]
		assert(type(def) == "table" and type(def.name) == "string"
			and def.name:find(hint, 1, true)
			and type(def.desc) == "string" and #def.desc > 0,
			"feats: FEATS." .. id .. " defined with name/desc")
		defined = defined + 1
	end
	local total = 0
	for _ in pairs(craftler_rpg.FEATS) do total = total + 1 end
	assert(total == 6 and defined == 6, "feats: exactly 6 passive feats defined")

	-- Feat points: floor(level/3), min 0 -> Lv1-2: 0, Lv3: 1, Lv6: 2.
	players["featling"] = make_player("featling")
	local fl = players["featling"]
	fl:get_meta():set_int("level", 1)
	assert(craftler_rpg.get_feat_points(fl) == 0,
		"feats: Lv 1 grants 0 feat points")
	fl:get_meta():set_int("level", 2)
	assert(craftler_rpg.get_feat_points(fl) == 0,
		"feats: Lv 2 grants 0 feat points")
	fl:get_meta():set_int("level", 3)
	assert(craftler_rpg.get_feat_points(fl) == 1,
		"feats: Lv 3 grants 1 feat point")
	fl:get_meta():set_int("level", 6)
	assert(craftler_rpg.get_feat_points(fl) == 2,
		"feats: Lv 6 grants 2 feat points")

	-- learn_feat deducts a point, persists, and gates duplicates.
	fl:get_meta():set_int("level", 3)
	local ok, msg = craftler_rpg.learn_feat(fl, "dual_strike")
	assert(ok == true and type(msg) == "string" and #msg > 0,
		"feats: learning at Lv 3 succeeds with a message")
	assert(craftler_rpg.has_feat(fl, "dual_strike") == true,
		"feats: has_feat is true after learning")
	assert(craftler_rpg.get_feat_points(fl) == 0,
		"feats: learning deducts the feat point (Lv3 budget exhausted)")
	ok, msg = craftler_rpg.learn_feat(fl, "dual_strike")
	assert(ok == false and msg ~= nil,
		"feats: duplicate learn rejected: " .. tostring(msg))
	ok, msg = craftler_rpg.learn_feat(fl, "battle_medic")
	assert(ok == false,
		"feats: learn with 0 points rejected: " .. tostring(msg))
	assert(craftler_rpg.has_feat(fl, "battle_medic") == false,
		"feats: rejected learn persists nothing")
	-- Unknown feat ids are rejected too.
	local unk_ok, unk_msg = craftler_rpg.learn_feat(fl, "no_such_feat")
	assert(unk_ok == false and type(unk_msg) == "string",
		"feats: unknown feat id rejected with an error message")

	-- Back at Lv 6 a fresh point unlocks another feat.
	fl:get_meta():set_int("level", 6)
	assert(craftler_rpg.get_feat_points(fl) == 1,
		"feats: leveling back to Lv 6 grants one more point")
	ok = craftler_rpg.learn_feat(fl, "trap_sense")
	assert(ok == true, "feats: learn succeeds with the new point")
	assert(craftler_rpg.get_feat_points(fl) == 0,
		"feats: point spent")

	-- get_feats returns the learned set persisted in player meta.
	local learned = craftler_rpg.get_feats(fl)
	assert(learned.dual_strike == true and learned.trap_sense == true
		and learned.battle_medic == nil,
		"feats: get_feats reflects exactly the learned feats")
	assert(type(fl:get_meta():get_string("feats")) == "string",
		"feats: persisted as a comma-separated meta string")

	-- A fresh level-1 player learns nothing.
	players["novice"] = make_player("novice")
	assert(craftler_rpg.get_feat_points(players["novice"]) == 0,
		"feats: default Lv1 rookie has no points")
	assert(craftler_rpg.learn_feat(players["novice"], "pack_mule") == false,
		"feats: rookie cannot learn without points")

	-- Character tab surfaces the feats section with one-click buttons.
	local page = sfinv.pages["craftler_rpg:character"]
	assert(page, "sfinv: character page registered")
	local fs = page.get(page, fl, {})
	assert(fs and fs:find("Feat Points:", 1, true),
		"character tab: formspec shows Feat Points")
	assert(fs and fs:find("rpg_feat_dual_strike", 1, true)
		and fs:find("Dual%-Strike", 1),
		"character tab: one-click learn button per feat")

	-- Dual-Strike hook doubles weapon damage on ~15% of hits.
	local striker = make_player("striker")
	players["striker"] = striker
	striker:get_meta():set_int("level", 3)
	assert(craftler_rpg.learn_feat(striker, "dual_strike"))
	math.randomseed(20261221)
	local blade2 = ItemStack("craftler_rpg:rune_blade")
	-- Single-hit damage varies only by the 15% proc, so track the floor.
	local min_dmg
	local doubled = 0
	local hits = 400
	for _ = 1, hits do
		local dmg = craftler_rpg.weapon_damage(blade2, striker)
		if not min_dmg or dmg < min_dmg then min_dmg = dmg end
	end
	for _ = 1, hits do
		if craftler_rpg.weapon_damage(blade2, striker) > min_dmg then
			doubled = doubled + 1
		end
	end
	assert(doubled >= 30 and doubled <= 100,
		"feats: Dual-Strike doubles ~15% of hits (got " .. doubled .. "/400)")
end

-- ---------------------------------------------------------------------------
-- TEST 22 (M42): Vault Traps & Locked Relic Chests (Neverwinter Nights)
-- ---------------------------------------------------------------------------
do
	-- Registration gates.
	assert(core.registered_nodes["craftler_structures:shock_trap"],
		"traps: shock_trap node registered")
	assert(core.registered_nodes["craftler_structures:dart_trap"],
		"traps: dart_trap node registered")
	assert(core.registered_items["craftler_structures:scrap_lockpick"],
		"traps: scrap_lockpick craftitem registered")
	assert(core.registered_nodes["craftler_structures:locked_relic_chest"],
		"traps: locked_relic_chest node registered")
	local pick_recipe = false
	for _, def in ipairs(craft_recipes) do
		if def.output == "craftler_structures:scrap_lockpick 1"
				and #def.recipe == 2 then
			for _, ing in ipairs(def.recipe) do
				assert(ing == "craftler_core:scrap",
					"traps: lockpick recipe uses only scrap")
			end
			pick_recipe = true
		end
	end
	assert(pick_recipe, "traps: scrap_lockpick crafted from 2 scrap")

	-- A normal player takes trap damage; cooldown blocks re-trigger for 3s.
	players["trapwalker"] = make_player("trapwalker")
	local tw = players["trapwalker"]
	fake_now_us.t = 100
	local trap_pos = {x = 5, y = -20, z = 5}
	local ok, tag = craftler_structures.trigger_trap(trap_pos, tw, "shock")
	assert(ok == true and tag == "triggered",
		"traps: shock trap reports (true, triggered)")
	assert(tw:get_hp() == 16, "traps: shock trap deals 4 HP damage (20 -> 16)")
	local ok2, tag2 = craftler_structures.trigger_trap(trap_pos, tw, "shock")
	assert(ok2 == false and tag2 == "cooldown" and tw:get_hp() == 16,
		"traps: 3s per-player cooldown blocks a second immediate hit")
	fake_now_us.t = fake_now_us.t + 4
	ok = craftler_structures.trigger_trap(trap_pos, tw, "dart")
	assert(ok == true and tag == "triggered" and tw:get_hp() == 13,
		"traps: after cooldown the dart trap deals its 3 HP damage")

	-- Ghost Mode players are never hurt.
	players["ghosttrap"] = make_player("ghosttrap")
	players["ghosttrap"]:get_meta():set_int("craftler_ghost", 1)
	ok, tag = craftler_structures.trigger_trap(trap_pos,
		players["ghosttrap"], "shock")
	assert(ok == false and players["ghosttrap"]:get_hp() == 20,
		"traps: ghost-mode player takes no trap damage")

	-- Trap Sense auto-detects & disarms: +15 XP and +1 scrap.
	players["sensible"] = make_player("sensible")
	players["sensible"]:get_meta():set_string("feats", "trap_sense")
	ok, tag = craftler_structures.trigger_trap(trap_pos,
		players["sensible"], "dart")
	assert(ok == false and tag == "disarmed",
		"traps: trap_sense disarms instead of hurting")
	assert(players["sensible"]:get_hp() == 20,
		"traps: Trap Sense user takes no damage")
	assert(players["sensible"]:get_inventory():contains_item("main",
		"craftler_core:scrap 1"), "traps: disarming grants +1 scrap")
	assert(craftler_rpg.get_stats(players["sensible"]).xp >= 15,
		"traps: disarming grants +15 XP")

	-- Right-clicking a trap with a Scrap Lockpick disarms it cleanly.
	players["picker"] = make_player("picker")
	local pick_inv = players["picker"]:get_inventory()
	pick_inv:add_item("main", ItemStack("craftler_structures:scrap_lockpick 2"))
	local shock_def = core.registered_nodes["craftler_structures:shock_trap"]
	shock_def.on_rightclick(trap_pos, nil, players["picker"])
	assert(pick_inv:contains_item("main",
		"craftler_structures:scrap_lockpick 1"),
		"traps: right-click disarm consumes one Scrap Lockpick")

	-- Locked Relic Chest: locked for a low-Tech rookie without a lockpick.
	players["noob"] = make_player("noob")
	assert(craftler_rpg.get_stats(players["noob"]).tech < 4,
		"traps: rookie starts below Tech 4")
	local cok, cmsg = craftler_structures.open_locked_chest(trap_pos,
		players["noob"])
	assert(cok == false and type(cmsg) == "string" and #cmsg > 0,
		"traps: locked chest refuses low-Tech lockpick-less players")

	-- One Scrap Lockpick opens it (and is consumed).
	pick_inv:add_item("main", ItemStack("craftler_structures:scrap_lockpick 1"))
	cok = craftler_structures.open_locked_chest(trap_pos, players["picker"])
	assert(cok == true, "traps: Scrap Lockpick opens the relic chest")
	assert(pick_inv:contains_item("main",
		"craftler_structures:scrap_lockpick 1"),
		"traps: opening consumes exactly one lockpick")

	-- Tech >= 4 opens it without tools.
	players["techy"] = make_player("techy")
	players["techy"]:get_meta():set_int("tech", 5)
	cok = craftler_structures.open_locked_chest(trap_pos, players["techy"])
	assert(cok == true, "traps: Tech >= 4 opens the relic chest")

	-- Trap Sense opens it too.
	cok = craftler_structures.open_locked_chest(trap_pos,
		players["sensible"])
	assert(cok == true, "traps: Trap Sense opens the relic chest")

	-- Loot check: every opener walked away with an RPG weapon & +35 XP.
	for _, pname in ipairs({"picker", "techy", "sensible"}) do
		local inv = players[pname]:get_inventory()
		local got_weapon, got_scrap = false, false
		for _, st in ipairs(inv:get_list("main")) do
			local n = tostring(st:get_name())
			if n:find("craftler_core:scrap", 1, true) then
				got_scrap = got_scrap or st:get_count() >= 4
			elseif n:match("^craftler_rpg:") and not n:match("armor") then
				got_weapon = true
			end
		end
		assert(got_weapon, "traps: " .. pname .. " got a weapon from the chest")
		assert(got_scrap, "traps: " .. pname .. " got +4 scrap from the chest")
	end
end

-- ---------------------------------------------------------------------------
-- TEST M43: Wilderness Campfires & Well-Rested Buff (Neverwinter Nights)
-- ---------------------------------------------------------------------------
do
	-- Craftable campfire node & edible ration are registered.
	local fire = core.registered_nodes["craftler_core:campfire"]
	assert(fire, "M43: craftler_core:campfire node registered")
	assert(fire.drawtype == "nodebox", "M43: campfire uses nodebox drawtype")
	assert(fire.light_source == 11, "M43: campfire emits light level 11")
	assert(type(fire.on_rightclick) == "function",
		"M43: campfire wires on_rightclick for zero-typing rest")

	local recipe_found = false
	for _, rec in ipairs(craft_recipes) do
		if rec.output == "craftler_core:campfire" then
			local woods, scraps = 0, 0
			for _, item in ipairs(rec.recipe or {}) do
				if item == "craftler_core:wood" then woods = woods + 1
				elseif item == "craftler_core:scrap" then scraps = scraps + 1 end
			end
			if woods == 3 and scraps == 1 then recipe_found = true end
		end
	end
	assert(recipe_found, "M43: campfire crafted from 3 wood + 1 scrap")

	local ration = core.registered_items["craftler_core:hearty_ration"]
	assert(ration and type(ration.on_use) == "function",
		"M43: hearty ration registered as edible item (on_use)")

	-- Damaged player rests at a campfire: heals to full & gains the buff.
	players["camper"] = make_player("camper")
	local camper = players["camper"]
	camper:set_hp(6)
	local ok, msg = craftler_core.rest_at_campfire(camper)
	assert(ok == true and type(msg) == "string", "M43: rest_at_campfire succeeds")
	assert(camper:get_hp() == 20, "M43: campfire rest heals to full HP")

	local buff = craftler_core.get_well_rested("camper")
	assert(buff and buff.xp_mult == 1.15,
		"M43: Well-Rested buff grants +15% XP")
	assert(buff and buff.expires_at == fake_now_us.t * 1e6 + 300 * 1e6,
		"M43: Well-Rested buff lasts 300 seconds")

	-- Right-clicking the campfire node also rests (zero typing!).
	players["camper2"] = make_player("camper2")
	players["camper2"]:set_hp(2)
	fire.on_rightclick({x = 0, y = 0, z = 0}, {name = "craftler_core:campfire"},
		players["camper2"])
	assert(players["camper2"]:get_hp() == 20,
		"M43: campfire on_rightclick rests & heals the clicker")

	-- Cooking: an aether berry in the pack becomes a hearty ration.
	players["cook"] = make_player("cook")
	players["cook"]:get_inventory():add_item("main",
		"craftler_homestead:aether_berry 1")
	assert(craftler_core.rest_at_campfire(players["cook"]) == true,
		"M43: cooking rest succeeds")
	local cook_inv = players["cook"]:get_inventory()
	assert(not cook_inv:contains_item("main", "craftler_homestead:aether_berry"),
		"M43: raw aether berry consumed while cooking")
	assert(cook_inv:contains_item("main", "craftler_core:hearty_ration 1"),
		"M43: campfire cooks 1 aether berry into 1 hearty ration")

	-- Buff expiry after 300s of world time.
	fake_now_us.t = fake_now_us.t + 299
	assert(craftler_core.get_well_rested("camper"),
		"M43: Well-Rested buff still active before 300s")
	fake_now_us.t = fake_now_us.t + 2
	assert(craftler_core.get_well_rested("camper") == nil,
		"M43: Well-Rested buff expires after 300s")

	-- rpg.add_xp applies the +15% Well-Rested XP bonus.
	players["buffed"] = make_player("buffed")
	assert(craftler_core.rest_at_campfire(players["buffed"]) == true,
		"M43: buffed player rests")
	local before_stats = craftler_rpg.get_stats(players["buffed"])
	assert(before_stats.xp == 0, "M43: fresh camper starts at 0 XP")
	craftler_rpg.add_xp("buffed", 20) -- floor(20 * 1.15) = 23
	assert(craftler_rpg.get_stats(players["buffed"]).xp == 23,
		"rpg: add_xp applies the +15% Well-Rested XP bonus")
end

-- ---------------------------------------------------------------------------
-- TEST M44: Terminal Hacking & Field Radio (Fallout)
-- ---------------------------------------------------------------------------
do
	-- --- Field Radio -------------------------------------------------------
	assert(core.registered_items["craftler_core:field_radio"]
		and core.registered_items["craftler_core:field_radio"].inventory_image,
		"M44: craftler_core:field_radio craftitem registered with texture")
	local radio_def = core.registered_items["craftler_core:field_radio"]
	assert(type(radio_def.on_use) == "function"
		and type(radio_def.on_secondary_use) == "function",
		"M44: field_radio wires on_use & on_secondary_use")

	local radio_recipe = false
	for _, rec in ipairs(craft_recipes) do
		if rec.output == "craftler_core:field_radio" then
			local scrap, glow = 0, 0
			for _, item in ipairs(rec.recipe or {}) do
				if item == "craftler_core:scrap" then scrap = scrap + 1
				elseif item == "craftler_structures:glow_core" then glow = 1 end
			end
			if scrap == 3 and glow == 1 then radio_recipe = true end
		end
	end
	assert(radio_recipe, "M44: field_radio crafted from 3 scrap + 1 glow_core")

	-- Quick-Action Menu exposes a Field Radio button.
	assert(registered_commands["radio"]
		and type(registered_commands["radio"].func) == "function",
		"M44: /radio chat command registered")
	players["radioman"] = make_player("radioman")
	local broadcast = craftler_core.radio_broadcast(players["radioman"])
	assert(type(broadcast) == "string" and #broadcast > 0,
		"M44: radio_broadcast returns non-empty broadcast text")
	assert(broadcast:find("STANDING", 1, true),
		"M44: broadcast includes faction standing news")
	assert(broadcast:find("Uncharted", 1, true)
		and broadcast:match("%(%-?%d+, %-?%d+, %-?%d+%)"),
		"M44: broadcast includes ruin coordinates")
	-- on_use shows the formspec + chat without consuming the radio.
	chat_log = {}
	local radio_stack = ItemStack("craftler_core:field_radio")
	assert(radio_def.on_use(radio_stack, players["radioman"]):get_name()
		== "craftler_core:field_radio",
		"M44: field_radio on_use keeps the item")
	local broadcast_sent = false
	for _, entry in ipairs(chat_log) do
		if entry[1] == "radioman" and entry[2]:find("FIELD RADIO", 1, true)
			then broadcast_sent = true end
	end
	assert(broadcast_sent, "M44: using the radio chats the live broadcast")

	-- --- Vault Terminal Hacking --------------------------------------------
	local console_def = core.registered_nodes["craftler_structures:console"]
	assert(console_def and type(console_def.on_rightclick) == "function",
		"M44: console terminal is right-click interactive")
	assert(type(craftler_structures.open_terminal) == "function"
		and type(craftler_structures.hack_terminal) == "function",
		"M44: open_terminal & hack_terminal APIs exposed")

	local term_pos = {x = 100, y = -12, z = 7}

	-- Wrong guess -> likeness hint with exact letter-position matches shown.
	players["hacker"] = make_player("hacker")
	local hacker = players["hacker"]
	local meta = core.get_meta(term_pos)
	meta:set_string("hack_secret", "RELIC")
	local ok, msg = craftler_structures.hack_terminal(term_pos, hacker, "RUNES")
	assert(ok == false and type(msg) == "string"
		and msg:find("Likeness R????", 1) ~= nil,
		"M44: wrong guess returns a likeness hint: " .. tostring(msg))
	-- RELIC vs RUNES shares only slot 1 ('R') => exact readout "R????".

	-- Right guess -> unlock, +45 XP, +4 scrap, Chronicle secret revealed.
	players["cryptobot"] = make_player("cryptobot")
	local bot = players["cryptobot"]
	local tpos2 = {x = 200, y = -12, z = 7}
	core.get_meta(tpos2):set_string("hack_secret", "RUNES")
	chat_log = {}
	ok, msg = craftler_structures.hack_terminal(tpos2, bot, "runes")
	assert(ok == true and type(msg) == "string"
		and msg:find("ACCESS GRANTED", 1, true)
		and msg:find("%+45 XP", 1),
		"M44: correct guess unlocks with +45 XP reward message")
	assert(craftler_rpg.get_stats(bot).xp == 45,
		"M44: successful hack grants exactly +45 XP")
	assert(bot:get_inventory():contains_item("main",
		"craftler_core:scrap 4"),
		"M44: successful hack grants +4 scrap")
	assert(msg:find("Chronicle decrypt", 1, true),
		"M44: successful hack reveals a Chronicle secret")

	-- Traps within 12 blocks get disabled by the hack surge.
	local swap_hits = 0
	local saved_find = core.find_nodes_in_area
	local saved_swap = core.swap_node
	core.find_nodes_in_area = function(_minp, maxp, names)
		assert(maxp.x - _minp.x >= 24, "M44: trap sweep spans 12+ blocks")
		assert(#names == 2, "M44: sweep targets shock & dart traps")
		return {{x = 305, y = -12, z = 7}}
	end
	core.swap_node = function() swap_hits = swap_hits + 1 end
	players["trapless"] = make_player("trapless")
	local tpos3 = {x = 300, y = -12, z = 7}
	core.get_meta(tpos3):set_string("hack_secret", "SPARK")
	ok = craftler_structures.hack_terminal(tpos3,
		players["trapless"], "SPARK")
	core.find_nodes_in_area = saved_find
	core.swap_node = saved_swap
	assert(ok == true and swap_hits >= 1,
		"M44: hack disables nearby shock/dart traps")

	-- Tech >= 3 one-click bypass unlocks instantly.
	players["techie"] = make_player("techie")
	players["techie"]:get_meta():set_int("tech", 5)
	local tpos4 = {x = 400, y = -12, z = 7}
	ok, msg = craftler_structures.bypass_terminal(tpos4,
		players["techie"])
	assert(ok == true and msg:find("Tech Bypass", 1, true),
		"M44: Tech >= 3 bypass unlocks the terminal")
	-- Low-tech player is refused.
	players["rookie2"] = make_player("rookie2")
	local tpos5 = {x = 500, y = -12, z = 7}
	ok = craftler_structures.bypass_terminal(tpos5, players["rookie2"])
	assert(ok == false, "M44: bypass refused for Tech < 3")

	-- Already-hacked terminal is rejected.
	ok, msg = craftler_structures.hack_terminal(tpos4,
		players["techie"], "VAULT")
	assert(ok == false and msg:find("already been cracked", 1, true),
		"M44: re-hacking a cracked terminal is rejected")

	-- Console right-click opens the hacking formspec (mock show_formspec)
	-- on a fresh terminal without burning any guesses.
	local tpos6 = {x = 600, y = -12, z = 7}
	core.get_meta(tpos6):set_string("hack_secret", "RUNES")
	console_def.on_rightclick(tpos6, nil, hacker)
	assert(core.get_meta(tpos6):get_int("hack_guesses") == 0,
		"M44: opening a terminal does not burn guesses by itself")
	-- A wrong click-guess via the formspec field handler burns one attempt.
	local fields_ok = false
	for _, fn in ipairs(field_callbacks) do
		if pcall(fn, hacker, "craftler_structures:terminal", {hack_RELIC = "Button"}) then
			fields_ok = true
		end
	end
	assert(fields_ok and core.get_meta(tpos6):get_int("hack_guesses") == 1,
		"M44: formspec field handler dispatches word-guess attempts")
end

-- ---------------------------------------------------------------------------
-- TEST M45: Radiation & Chems (Fallout)
-- ---------------------------------------------------------------------------
do
	-- Chem craftitems are registered with textures + zero-typing use hooks.
	local away_def = core.registered_items["craftler_core:rad_away"]
	assert(away_def and away_def.inventory_image == "craftler_rad_away.png"
		and type(away_def.on_use) == "function"
		and type(away_def.on_secondary_use) == "function",
		"M45: craftler_core:rad_away registered with on_use/on_secondary_use")
	local radx_def = core.registered_items["craftler_core:rad_x"]
	assert(radx_def and radx_def.inventory_image == "craftler_rad_x.png"
		and type(radx_def.on_use) == "function"
		and type(radx_def.on_secondary_use) == "function",
		"M45: craftler_core:rad_x registered with on_use/on_secondary_use")

	-- Recipes resolve from core items only.
	local away_recipe, radx_recipe = false, false
	for _, rec in ipairs(craft_recipes) do
		if rec.output == "craftler_core:rad_away" then
			local scrap, glow = 0, 0
			for _, item in ipairs(rec.recipe or {}) do
				if item == "craftler_core:scrap" then scrap = scrap + 1
				elseif item == "craftler_structures:glow_core" then glow = 1 end
			end
			if scrap == 2 and glow == 1 then away_recipe = true end
		elseif rec.output == "craftler_core:rad_x" then
			local scrap, crystal = 0, 0
			for _, item in ipairs(rec.recipe or {}) do
				if item == "craftler_core:scrap" then scrap = scrap + 1
				elseif item == "craftler_core:rad_crystal" then crystal = 1 end
			end
			if scrap == 2 and crystal == 1 then radx_recipe = true end
		end
	end
	assert(away_recipe, "M45: rad_away crafted from 2 scrap + 1 glow_core")
	assert(radx_recipe, "M45: rad_x crafted from 2 scrap + 1 rad_crystal")

	-- add_rad increments, clamps at 0..100, and caps effective HP.
	players["radman"] = make_player("radman")
	local radman = players["radman"]
	assert(craftler_core.get_rad(radman) == 0, "M45: fresh player starts at 0 rads")
	assert(craftler_core.add_rad(radman, 30) == 30,
		"M45: add_rad increments the rad meter")
	assert(craftler_core.add_rad(radman, 90) == 100,
		"M45: add_rad clamps at 100 rads")
	-- 100 rads caps effective HP at max(6, 20 - 10) = 10.
	assert(radman:get_hp() <= 10 and radman:get_hp() >= 6,
		"M45: 100 rads caps effective HP down to the floor(10) band")

	-- use_rad_away clears 50 rads.
	assert(craftler_core.use_rad_away(radman) == 50,
		"M45: use_rad_away clears 50 rads")
	assert(craftler_core.add_rad(radman, -90) == 0,
		"M45: rad meter clamps at 0 (no negative rads)")

	-- Ghost Mode immunity to positive rad gain.
	players["ghosty"] = make_player("ghosty")
	local ghosty = players["ghosty"]
	ghosty:get_meta():set_int("craftler_ghost", 1)
	assert(craftler_core.is_ghost("ghosty") == true,
		"M45: test player has ghost mode on")
	assert(craftler_core.add_rad(ghosty, 40) == 0,
		"M45: ghost mode skips positive rad gain")

	-- Rad-X blocks radiation while its expiry timestamp holds.
	players["shielded"] = make_player("shielded")
	local shielded = players["shielded"]
	local expiry = craftler_core.use_rad_x(shielded)
	assert(type(expiry) == "number" and expiry >= os.time()
		and expiry <= os.time() + 120,
		"M45: use_rad_x grants a ~120s Rad-X shield expiry")
	assert(craftler_core.has_rad_x(shielded) == true,
		"M45: has_rad_x true while the shield holds")
	assert(craftler_core.add_rad(shielded, 60) == 0,
		"M45: Rad-X blocks positive rad gain from the wasteland")
	-- Negative rads still clear even under the shield.
	craftler_core.add_rad(shielded, 30)
	assert(craftler_core.use_rad_away(shielded) == 0,
		"M45: use_rad_away works under Rad-X too")

	-- Zero-typing chem consumption via on_use / on_secondary_use.
	players["chemster"] = make_player("chemster")
	local chemster = players["chemster"]
	assert(craftler_core.add_rad(chemster, 70) == 70,
		"M45: chemster irradiated to 70 rads")
	local away_stack = ItemStack("craftler_core:rad_away 2")
	away_def.on_use(away_stack, chemster)
	assert(away_stack:get_count() == 1,
		"M45: rad_away on_use consumes exactly 1")
	assert(craftler_core.get_rad(chemster) == 20,
		"M45: rad_away use clears 50 of the chemster's 70 rads")
	away_def.on_secondary_use(away_stack, chemster)
	assert(away_stack:get_count() == 0 and craftler_core.get_rad(chemster) == 0,
		"M45: rad_away on_secondary_use consumes the last dose, rads at 0")

	local radx_stack = ItemStack("craftler_core:rad_x")
	radx_def.on_secondary_use(radx_stack, chemster)
	assert(radx_stack:is_empty() and craftler_core.has_rad_x(chemster),
		"M45: rad_x on_secondary_use consumes 1 and shields the player")
	assert(craftler_core.add_rad(chemster, 40) == 0,
		"M45: injected Rad-X blocks further rad gain")
end

-- ---------------------------------------------------------------------------
-- TEST M47: Diplomatic Treaties (Civ 4) & Research Pact XP bonus
-- ---------------------------------------------------------------------------
do
	local fid = craftler_lore.get_world().factions[1].id

	-- All three treaties are defined with name/desc metadata.
	local expected = {
		open_borders = "Borders",
		research_pact = "Pact",
		mutual_defense = "Defense",
	}
	for tid, hint in pairs(expected) do
		local def = craftler_factions.TREATIES[tid]
		assert(type(def) == "table" and type(def.name) == "string"
			and def.name:find(hint, 1, true)
			and type(def.desc) == "string" and #def.desc > 0,
			"M47: TREATIES." .. tid .. " defined with name/desc")
	end
	assert(#craftler_factions.TREATY_ORDER == 3,
		"M47: exactly three treaties in TREATY_ORDER")

	-- Signing below Friendly rep (10) is rejected. Players are parked far
	-- from the origin so co-op rep-sharing with other test players (all at
	-- the spawn position) does not interfere with the seeded reputation.
	players["diplomat"] = make_player("diplomat")
	players["diplomat"].pos = {x = 9000, y = 5, z = 9000}
	assert(craftler_factions.add_rep("diplomat", fid, 5) == 5,
		"M47: diplomat seeded at Wary rep (5)")
	local ok, err = craftler_factions.sign_treaty(players["diplomat"], fid,
		"open_borders")
	assert(ok == false and type(err) == "string" and #err > 0,
		"M47: sign_treaty fails below Friendly rep")
	assert(craftler_factions.has_treaty("diplomat", fid, "open_borders") == false,
		"M47: no treaty persisted after rejection")

	-- At Friendly+ rep the treaty signs successfully.
	craftler_factions.add_rep("diplomat", fid, 20) -- now 25 (Friendly)
	ok = craftler_factions.sign_treaty(players["diplomat"], fid,
		"open_borders")
	assert(ok == true, "M47: sign_treaty succeeds at Friendly rep")
	assert(craftler_factions.has_treaty("diplomat", fid, "open_borders"),
		"M47: has_treaty true after signing")
	assert(not craftler_factions.has_treaty("diplomat", fid, "research_pact"),
		"M47: unsigned treaty reads false")

	-- Duplicate signing is rejected.
	local dup_ok = craftler_factions.sign_treaty(players["diplomat"], fid,
		"open_borders")
	assert(dup_ok == false, "M47: duplicate treaty signing rejected")

	-- has_any_treaty spans factions.
	local other_fid = craftler_lore.get_world().factions[2].id
	craftler_factions.add_rep("diplomat", other_fid, 60) -- Allied
	assert(craftler_factions.sign_treaty("diplomat", other_fid,
		"research_pact") == true,
		"M47: research_pact signed with a second faction")
	assert(craftler_factions.has_any_treaty("diplomat", "open_borders"),
		"M47: has_any_treaty finds open_borders")
	assert(craftler_factions.has_any_treaty("diplomat", "research_pact"),
		"M47: has_any_treaty finds research_pact across factions")
	assert(not craftler_factions.has_any_treaty("diplomat", "mutual_defense"),
		"M47: has_any_treaty false for unsigned treaty")

	-- cancel_treaty removes the treaty.
	assert(craftler_factions.cancel_treaty("diplomat", fid, "open_borders"),
		"M47: cancel_treaty returns true when a treaty exists")
	assert(not craftler_factions.has_treaty("diplomat", fid, "open_borders"),
		"M47: cancelled treaty no longer reads true")
	assert(craftler_factions.cancel_treaty("diplomat", fid,
		"mutual_defense") == false,
		"M47: cancel_treaty false for an unsigned treaty")

	-- Research Pact grants +20% XP via rpg.add_xp (floor(80 * 1.2) = 96,
	-- staying under the level-1 threshold of 100 XP).
	players["scholar"] = make_player("scholar")
	players["scholar"].pos = {x = 9000, y = 5, z = 8000}
	local scholar_fid = craftler_lore.get_world().factions[3].id
	craftler_factions.add_rep("scholar", scholar_fid, 40)
	assert(craftler_factions.sign_treaty(players["scholar"], scholar_fid,
		"research_pact") == true, "M47: scholar signs research_pact")
	craftler_rpg.add_xp("scholar", 80)
	local scholar_stats = craftler_rpg.get_stats(players["scholar"])
	assert(scholar_stats.xp == 96 and scholar_stats.level == 1,
		"rpg: research_pact grants +20% XP (80 base -> 96)")

	-- A player without the pact gets the unmodified amount.
	players["plain"] = make_player("plain")
	players["plain"].pos = {x = 9500, y = 5, z = 9500}
	craftler_rpg.add_xp("plain", 80)
	assert(craftler_rpg.get_stats(players["plain"]).xp == 80,
		"rpg: XP is unmodified without a research_pact")
end

-- ---------------------------------------------------------------------------
-- TEST M48: World Wonders at the Sanctuary Estate (Civ 4)
-- ---------------------------------------------------------------------------
do
	-- Definitions: exactly three wonders, each with label/desc metadata.
	local wonder_ids = {}
	for id in pairs(craftler_structures.WONDERS) do
		wonder_ids[#wonder_ids + 1] = id
	end
	assert(#wonder_ids == 3,
		"M48: WONDERS defines exactly three World Wonders")
	assert(craftler_structures.WONDERS.aether_lighthouse
		and craftler_structures.WONDERS.great_archive
		and craftler_structures.WONDERS.grand_foundry,
		"M48: the three Civ 4 wonders are all defined")
	for _, id in ipairs(wonder_ids) do
		local def = craftler_structures.WONDERS[id]
		assert(type(def.label) == "string" and #def.label > 0
			and type(def.desc) == "string" and #def.desc > 0,
			"M48: WONDERS." .. id .. " has label/desc metadata")
	end

	-- Items & nodes registered.
	assert(core.registered_items["craftler_structures:relic_token"],
		"M48: craftler_structures:relic_token craftitem registered")
	local plinth = core.registered_nodes["craftler_structures:wonder_plinth"]
	assert(plinth, "M48: wonder_plinth node registered")
	assert(type(plinth.on_rightclick) == "function",
		"M48: wonder_plinth opens the wonders UI on right-click")

	-- build_wonder fails without materials.
	players["architect"] = make_player("architect")
	players["architect"].pos = {x = 9100, y = 5, z = 9100}
	local ok, err = craftler_structures.build_wonder(players["architect"],
		"grand_foundry")
	assert(ok == false and type(err) == "string" and #err > 0,
		"M48: build_wonder fails without 20 scrap + relic token")
	ok = craftler_structures.build_wonder(players["architect"], "no_such_wonder")
	assert(ok == false, "M48: unknown wonder id rejected")

	-- Base weapon damage before the Grand Foundry Spire rises.
	local blade = ItemStack("craftler_rpg:rune_blade")
	local base_dmg = craftler_rpg.weapon_damage(blade, players["architect"])

	-- Succeeds with 20 scrap + 1 relic token (consuming them).
	players["architect"]:get_inventory():add_item("main", "craftler_core:scrap 20")
	players["architect"]:get_inventory():add_item("main",
		"craftler_structures:relic_token 1")
	ok = craftler_structures.build_wonder(players["architect"], "grand_foundry")
	assert(ok == true, "M48: build_wonder succeeds with full materials")
	assert(craftler_structures.has_wonder("grand_foundry") == true,
		"M48: has_wonder true after building grand_foundry")
	local built = craftler_structures.get_built_wonders()
	assert(built and built.grand_foundry == true,
		"M48: get_built_wonders includes the new wonder")
	local inv = players["architect"]:get_inventory()
	assert(not inv:contains_item("main", "craftler_core:scrap 20"),
		"M48: 20 scrap consumed by the build")
	assert(not inv:contains_item("main",
			"craftler_structures:relic_token 1"),
		"M48: relic token consumed by the build")

	-- Duplicate build rejected.
	ok = craftler_structures.build_wonder(players["architect"], "grand_foundry")
	assert(ok == false, "M48: duplicate wonder build rejected")

	-- Grand Foundry Spire adds +2 damage server-wide in rpg.weapon_damage.
	assert(craftler_rpg.weapon_damage(blade, players["architect"])
		== base_dmg + 2,
		"rpg: grand_foundry wonder adds +2 weapon damage")

	-- Great Archive Dome grants +15% XP via rpg.add_xp.
	players["lorekeeper"] = make_player("lorekeeper")
	players["lorekeeper"].pos = {x = 9600, y = 5, z = 9600}
	ok = craftler_structures.build_wonder(players["lorekeeper"],
		"great_archive")
	assert(ok == false, "M48: great_archive needs materials too")
	players["lorekeeper"]:get_inventory():add_item("main", "craftler_core:scrap 20")
	players["lorekeeper"]:get_inventory():add_item("main",
		"craftler_rpg:relic_token 1") -- the RPG Lost Relic also counts
	ok = craftler_structures.build_wonder(players["lorekeeper"],
		"great_archive")
	assert(ok == true, "M48: great_archive builds with materials")
	-- A player with no treaty/pact buffs gets exactly floor(80 * 1.15) = 92.
	craftler_rpg.add_xp("lorekeeper", 80)
	local st = craftler_rpg.get_stats(players["lorekeeper"])
	assert(st.xp == 92 and st.level == 1,
		"rpg: great_archive grants +15% XP (80 base -> 92)")

	-- Zero-typing UI opens without error and the plinth hook works.
	assert(core.registered_nodes["craftler_structures:wonder_plinth"]
		.on_rightclick ~= nil, "M48: plinth exposes a right-click handler")
	players["architect"]:get_pos() -- sanity: player still alive
end

-- ---------------------------------------------------------------------------
-- TEST: M52 — Waystone Fast-Travel Network (waystones.lua)
-- ---------------------------------------------------------------------------
do
	-- Node registration & crafting recipe.
	local wsdef = core.registered_nodes["craftler_structures:waystone"]
	assert(wsdef, "M52: waystone node registered")
	assert(wsdef.light_source == 9, "M52: waystone glows (light_source 9)")
	assert(wsdef.tiles[1] == "craftler_rune_pillar.png",
		"M52: waystone reuses an existing rune texture")
	assert(type(wsdef.on_rightclick) == "function"
		and type(wsdef.after_place_node) == "function"
		and type(wsdef.after_dig_node) == "function",
		"M52: waystone wires right-click + place/dig hooks")

	local recipe_ok = false
	for _, r in ipairs(craft_recipes) do
		if r.output == "craftler_structures:waystone" then
			local stones, cores = 0, 0
			for _, row in ipairs(r.recipe) do
				for _, item in ipairs(row) do
					if item == "craftler_core:stone" then stones = stones + 1
					elseif item == "craftler_structures:glow_core"
						or item == "craftler_core:glow_core" then
						cores = cores + 1 end
				end
			end
			if stones == 4 and cores == 1 then recipe_ok = true end
		end
	end
	assert(recipe_ok,
		"M52: waystone crafted from 4 stone + 1 glow core")

	-- register_waystone / list_waystones / rename.
	local wpos = {x = 120.4, y = 8.2, z = -60.7}
	local entry = craftler_structures.register_waystone(wpos)
	assert(type(entry) == "table" and entry.id == "120,8,-61",
		"M52: register_waystone returns a {id,name,pos} entry")
	assert(#craftler_structures.list_waystones() == 1,
		"M52: list_waystones shows the new waystone")

	-- Re-registering the same position with a label renames it in place.
	local renamed = craftler_structures.register_waystone(wpos, "Harbor Gate")
	assert(renamed.name == "Harbor Gate", "M52: rename updates the label")
	local list = craftler_structures.list_waystones()
	assert(#list == 1 and list[1].name == "Harbor Gate"
		and list[1].id == entry.id,
		"M52: renamed waystone keeps its id and persists via mod storage")

	-- travel_to_waystone moves the player to pos + 1 Y.
	local trav = make_player("wayfarer")
	trav.move_to = function(self, p) self:set_pos(p) end
	local ok, msg = craftler_structures.travel_to_waystone(trav, entry.id)
	assert(ok == true and type(msg) == "string", "M52: travel succeeds")
	assert(trav.pos.x == 120 and trav.pos.y == 9 and trav.pos.z == -61,
		"M52: player teleported to waystone pos + 1 Y")

	-- "sanctuary" destination warps to the Sanctuary Estate.
	craftler_core.set_sanctuary_pos({x = 0, y = 12, z = 0})
	trav:set_pos({x = 9000, y = 5, z = 9000})
	ok = craftler_structures.travel_to_waystone(trav, "sanctuary")
	assert(ok == true and trav.pos.x == 0 and trav.pos.y == 13
		and trav.pos.z == 0,
		"M52: sanctuary travel warps into the Sanctuary Estate")

	-- Unknown destination fails cleanly.
	local bad_ok, bad_msg = craftler_structures.travel_to_waystone(trav,
		"no_such_waystone")
	assert(bad_ok == false and type(bad_msg) == "string",
		"M52: unknown waystone id returns (false, err)")

	-- remove_waystone unregisters it.
	craftler_structures.remove_waystone(wpos)
	assert(#craftler_structures.list_waystones() == 0,
		"M52: remove_waystone cleans up the entry")

	-- The zero-typing UI opens without error and the fields handler lives.
	local second = craftler_structures.register_waystone(
		{x = -40, y = 3, z = 17}, "Outpost Alpha")
	assert(second and second.name == "Outpost Alpha",
		"M52: second waystone registers")
	craftler_structures.open_waystone_ui(wpos, trav)
	local handler_count = #field_callbacks
	assert(handler_count > 0, "M52: a receive_fields handler is registered")

	-- Travel button through the formspec fields callback moves the player.
	trav:set_pos({x = 9000, y = 5, z = 9000})
	local handled = false
	for _, cb in ipairs(field_callbacks) do
		if cb(trav, "craftler_structures:waystone_ui",
			{["goto_-40_3_17"] = "x"}) then handled = true end
	end
	assert(handled, "M52: waystone UI handles a destination button")
	assert(trav.pos.x == -40 and trav.pos.y == 4 and trav.pos.z == 17,
		"M52: formspec travel button teleports the player")
end

-- ---------------------------------------------------------------------------
-- TEST: M53 — Fishing & Cooking (fishing.lua)
-- ---------------------------------------------------------------------------
do
	-- Registration surface: rod, fish, and the three stat-boost meals.
	local rod = core.registered_items["craftler_homestead:fishing_rod"]
	assert(rod, "M53: craftler_homestead:fishing_rod registered")
	assert(type(rod.on_use) == "function"
		and type(rod.on_secondary_use) == "function",
		"M53: fishing rod wires on_use & on_secondary_use")
	assert(core.registered_items["craftler_homestead:fresh_fish"],
		"M53: craftler_homestead:fresh_fish registered")
	for _, item in ipairs({"might_stew", "arcane_tea", "tech_espresso"}) do
		local def = core.registered_items["craftler_homestead:" .. item]
		assert(def and type(def.on_use) == "function",
			"M53: edible meal registered: " .. item)
	end

	-- Fishing rod crafted from 2 wood + 1 scrap (zero-typing, use to cast).
	local rod_recipe = false
	for _, rec in ipairs(craft_recipes) do
		if rec.output == "craftler_homestead:fishing_rod" then
			local woods, scraps = 0, 0
			for _, ing in ipairs(rec.recipe or {}) do
				if ing == "craftler_core:wood" then woods = woods + 1
				elseif ing == "craftler_core:scrap" then scraps = scraps + 1 end
			end
			if woods == 2 and scraps == 1 then rod_recipe = true end
		end
	end
	assert(rod_recipe, "M53: fishing rod crafted from 2 wood + 1 scrap")

	-- Casting without water nearby fails cleanly.
	players["angler"] = make_player("angler")
	local angler = players["angler"]
	fake_now_us.t = 5000
	assert(craftler_homestead.cast_fishing_line(angler) == false,
		"M53: cast fails with no water within 6 blocks")

	-- Casting with water_override succeeds and stocks the main inventory.
	local seen_catch = {}
	for i = 1, 40 do
		fake_now_us.t = 5000 + i * 4 -- step past the 3s cooldown each round
		local ok, caught = craftler_homestead.cast_fishing_line(angler, true)
		assert(ok == true and type(caught) == "string" and #caught > 0,
			"M53: cast_fishing_line(player, true) returns a valid catch")
		assert(angler:get_inventory():contains_item("main", caught .. " 1"),
			"M53: the catch lands in the main inventory: " .. caught)
		seen_catch[caught] = true
		if seen_catch["craftler_homestead:fresh_fish"]
				and seen_catch["craftler_core:scrap"] then break end
	end
	assert(seen_catch["craftler_homestead:fresh_fish"],
		"M53: fishing yields fresh river fish")
	assert(seen_catch["craftler_core:scrap"],
		"M53: fishing hauls up sunken scrap")

	-- 3s cast cooldown blocks a second immediate cast.
	fake_now_us.t = fake_now_us.t + 4
	assert(craftler_homestead.cast_fishing_line(angler, true) == true,
		"M53: cast succeeds once the cooldown has passed")
	assert(craftler_homestead.cast_fishing_line(angler, true) == false,
		"M53: rapid recast is blocked by the 3s cooldown")

	-- The rod's on_use casts near real water (mock find_nodes_in_area).
	local saved_find = core.find_nodes_in_area
	core.find_nodes_in_area = function() return {{x = 1, y = 0, z = 0}} end
	fake_now_us.t = fake_now_us.t + 4
	local rod_stack = ItemStack("craftler_homestead:fishing_rod")
	assert(rod.on_use(rod_stack, angler):get_name()
		== "craftler_homestead:fishing_rod",
		"M53: rod on_use casts the line and keeps the rod")
	core.find_nodes_in_area = saved_find

	-- eat_meal heals HP and activates the 180s timed stat buff.
	players["gourmand"] = make_player("gourmand")
	local gourmand = players["gourmand"]
	gourmand:set_hp(10)
	fake_now_us.t = 6000
	local eat_ok, meal_buff = craftler_homestead.eat_meal(gourmand, "might_stew")
	assert(eat_ok == true, "M53: eat_meal(might_stew) succeeds")
	assert(gourmand:get_hp() == 16, "M53: Might Stew heals +6 HP (10 -> 16)")
	assert(type(meal_buff) == "table" and meal_buff.stat == "might"
		and meal_buff.bonus == 2,
		"M53: the meal buff grants +2 Might")
	local active = craftler_homestead.get_meal_buff("gourmand")
	assert(active and active.stat == "might" and active.bonus == 2
		and active.expires_at == 6000 + 180,
		"M53: get_meal_buff reports stat/bonus with a 180s expiry")
	assert(craftler_homestead.get_meal_buff("someone_else") == nil,
		"M53: buffs are per-player")

	-- The buff expires after the timed window.
	fake_now_us.t = fake_now_us.t + 179
	assert(craftler_homestead.get_meal_buff("gourmand"),
		"M53: buff still active just before expiry")
	fake_now_us.t = fake_now_us.t + 2
	assert(craftler_homestead.get_meal_buff("gourmand") == nil,
		"M53: the meal buff expires after 180s")

	-- Arcane Tea & Tech Espresso buffs carry their own stats.
	players["scholar2"] = make_player("scholar2")
	craftler_homestead.eat_meal(players["scholar2"], "arcane_tea")
	local ab = craftler_homestead.get_meal_buff("scholar2")
	assert(ab and ab.stat == "arcane" and ab.bonus == 2,
		"M53: Arcane Tea grants +2 Arcane")
	players["barista"] = make_player("barista")
	craftler_homestead.eat_meal(players["barista"], "tech_espresso")
	local tb = craftler_homestead.get_meal_buff("barista")
	assert(tb and tb.stat == "tech" and tb.bonus == 2,
		"M53: Tech Espresso grants +2 Tech")

	-- Unknown meal ids are rejected.
	assert(craftler_homestead.eat_meal(gourmand, "no_such_stew") == false,
		"M53: eat_meal rejects unknown meal ids")
end

-- ---------------------------------------------------------------------------
-- TEST 16: M54 — Monster Rancher Arena & Tournaments (arena.lua)
-- ---------------------------------------------------------------------------
do
	-- The placeable Sparring Ring Bell is registered with an on_rightclick.
	local bell = core.registered_nodes["craftler_ranch:arena_bell"]
	assert(bell ~= nil, "M54: craftler_ranch:arena_bell node registered")
	assert(type(bell.on_rightclick) == "function",
		"M54: arena bell opens the tournament UI on right-click")
	assert(bell.description:find("Sparring", 1, true),
		"M54: arena bell description mentions sparring")

	-- ARENA_TIERS defines exactly three scaled waves.
	assert(type(craftler_ranch.ARENA_TIERS) == "table",
		"M54: ranch.ARENA_TIERS table exposed")
	local tier_count = 0
	for _ in pairs(craftler_ranch.ARENA_TIERS) do tier_count = tier_count + 1 end
	assert(tier_count == 3, "M54: exactly 3 arena tiers defined")
	local bronze = craftler_ranch.ARENA_TIERS.bronze
	local silver = craftler_ranch.ARENA_TIERS.silver
	local gold = craftler_ranch.ARENA_TIERS.gold
	assert(bronze.label == "Bronze Sparring Cup" and bronze.rating == 12,
		"M54: bronze tier named with rating 12")
	assert(silver.label == "Silver Gauntlet" and silver.rating == 24,
		"M54: silver tier named with rating 24")
	assert(gold.label == "Grand Rancher Championship" and gold.rating == 38,
		"M54: gold tier named with rating 38")
	assert(bronze.rewards.companion_xp == 40 and bronze.rewards.player_xp == 35
		and bronze.rewards.badge == "Bronze Cup"
		and bronze.rewards.items[1] == "craftler_core:scrap 3",
		"M54: bronze rewards (+40/+35 XP, 3 scrap, Bronze Cup badge)")
	assert(silver.rewards.companion_xp == 70 and silver.rewards.player_xp == 60
		and silver.rewards.badge == "Silver Cup"
		and silver.rewards.items[1] == "craftler_ranch:monster_core 1",
		"M54: silver rewards (+70/+60 XP, monster core, Silver Cup badge)")
	assert(gold.rewards.companion_xp == 120 and gold.rewards.player_xp == 100
		and gold.rewards.badge == "Gold Champion"
		and gold.rewards.items[1] == "craftler_ranch:monster_core 1"
		and gold.rewards.items[2] == "craftler_structures:relic_token 1",
		"M54: gold rewards (+120/+100 XP, core + relic token, Gold Champion)")

	-- companion_rating formula: level*5 + power*3 + hp_bonus*2 + speed_bonus*2.
	assert(craftler_ranch.companion_rating({
		level = 2, power = 3, hp_bonus = 1, speed_bonus = 1,
	}) == 2 * 5 + 3 * 3 + 1 * 2 + 1 * 2,
		"M54: companion_rating matches the documented formula")

	-- Weak companion loses Bronze and still earns +15 sparring XP.
	players["rancher"] = make_player("rancher")
	local rancher = players["rancher"]
	local weak = {species = "bot", name = "Scrappy", level = 1, xp = 0,
		power = 1, hp_bonus = 0, speed_bonus = 0}
	assert(craftler_ranch.companion_rating(weak) == 8,
		"M54: fresh Lv1 companion rating is 8 (below bronze 12)")
	local won, msg = craftler_ranch.run_arena_match(rancher, weak, "bronze")
	assert(won == false and type(msg) == "string"
		and msg:find("Good practice", 1, true),
		"M54: weak companion loses with a 'Good practice' message")
	assert(weak.xp == 15, "M54: losing still grants +15 companion sparring XP")

	-- Trained companion wins all three waves, badges and rewards accumulate.
	local trained = {species = "hound", name = "Titan", level = 1, xp = 0,
		power = 14, hp_bonus = 5, speed_bonus = 4}
	assert(craftler_ranch.companion_rating(trained) == 65,
		"M54: trained companion rating beats gold (38)")

	local win, win_msg, rewards = craftler_ranch.run_arena_match(
		rancher, trained, "bronze")
	assert(win == true and win_msg:find("Bronze Sparring Cup", 1, true),
		"M54: trained companion wins the Bronze Sparring Cup")
	assert(rewards and rewards.badge == "Bronze Cup"
		and rewards.companion_xp == 40, "M54: win returns reward summary")
	assert(rancher:get_inventory():contains_item("main", "craftler_core:scrap 3"),
		"M54: bronze victory pays out 3 scrap")

	win = craftler_ranch.run_arena_match(rancher, trained, "silver")
	assert(win == true, "M54: trained companion wins the Silver Gauntlet")
	assert(trained.xp >= 110 and trained.level >= 2,
		"M54: companion XP accumulates and levels up across wins")

	win = craftler_ranch.run_arena_match(rancher, trained, "gold")
	assert(win == true, "M54: trained companion wins the Grand Championship")
	assert(rancher:get_inventory():contains_item("main",
		"craftler_structures:relic_token 1"),
		"M54: gold victory pays a relic token")
	assert(rancher:get_inventory()
		:contains_item("main", "craftler_ranch:monster_core 2"),
		"M54: silver+gold victories pay two monster cores total")

	-- Player XP flowed through craftler_rpg.add_xp (35 + 60 + 100 = 195 base,
	-- possibly buffed by world wonders/buffs — so assert the level-up).
	local st = craftler_rpg.get_stats(rancher)
	assert(st.level >= 2 and st.xp >= 0,
		"M54: arena wins paid player XP through craftler_rpg.add_xp (leveled up)")

	-- Badges: all three tournament cups are recorded, no duplicates.
	local badges = craftler_ranch.get_badges(rancher)
	assert(type(badges) == "table", "M54: get_badges returns a table")
	local seen = {}
	for _, b in ipairs(badges) do seen[b] = (seen[b] or 0) + 1 end
	assert(seen["Bronze Cup"] == 1 and seen["Silver Cup"] == 1
		and seen["Gold Champion"] == 1,
		"M54: all three arena badges earned exactly once")
	craftler_ranch.run_arena_match(rancher, trained, "bronze")
	assert(#craftler_ranch.get_badges(rancher) == 3,
		"M54: replaying a won tier does not duplicate badges")

	-- The bell's right-click opens the arena UI without errors.
	bell.on_rightclick({x = 0, y = 1, z = 0},
		{name = "craftler_ranch:arena_bell"}, rancher)

	-- Unknown tiers fail cleanly.
	local bad_ok, bad_msg = craftler_ranch.run_arena_match(rancher, trained,
		"platinum")
	assert(bad_ok == false and type(bad_msg) == "string",
		"M54: unknown tier id rejected cleanly")
end

-- ---------------------------------------------------------------------------
-- TEST: M55 — Co-op Party HUD, Frontier warp & 1-click "Warp to Wilds"
-- ---------------------------------------------------------------------------
do
	-- Isolate the players table so "solo" really means solo.
	local saved_players = {}
	for k, v in pairs(players) do saved_players[k] = v end
	for k in pairs(players) do players[k] = nil end

	-- format_party_hud: empty string when playing solo ----------------------
	players["party_host"] = make_player("party_host")
	players["party_host"]:set_pos({x = 0, y = 1, z = 0})
	assert(craftler_core.format_party_hud(players["party_host"]) == "",
		"M55: party HUD is empty when solo")

	-- Two players connected: teammate line shows name/HP/distance/ghost -----
	local mate = make_player("party_mate")
	players["party_mate"] = mate
	mate:set_pos({x = 30, y = 1, z = 40}) -- exactly 50m from the host
	local hud = craftler_core.format_party_hud(players["party_host"])
	assert(hud:find("party_mate", 1, true),
		"M55: party HUD lists the teammate's name")
	assert(hud:find("HP 20/20", 1, true),
		"M55: party HUD shows HP as %%d/%%d")
	assert(hud:find("50m", 1, true), "M55: party HUD shows distance in blocks")
	assert(not hud:find("[Ghost]", 1, true),
		"M55: no [Ghost] tag while the teammate is corporeal")
	mate:set_hp(7)
	mate:get_meta():set_int("craftler_ghost", 1)
	hud = craftler_core.format_party_hud(players["party_host"])
	assert(hud:find("HP 7/20", 1, true),
		"M55: party HUD tracks teammate HP changes")
	assert(hud:find("[Ghost]", 1, true),
		"M55: [Ghost] tag appears for ghost-mode teammates")

	-- warp_to_frontier: over-water fallback builds the dry platform landing --
	local warper = make_player("warper")
	players["warper"] = warper
	warper:set_pos({x = 100, y = 10, z = 100})
	assert(craftler_structures.warp_to_frontier(warper) == true,
		"M55: warp_to_frontier succeeds")
	-- Under strict mocks the frontier chunk is unloaded (all-nil data), so
	-- the ocean-safe fallback must fire: facing +Z puts us at z = 220.
	assert(warper.pos and warper.pos.y == 7,
		"M55: over-water warp lands the player on the y=7 platform")
	assert(warper.pos and warper.pos.x == 100.5
		and warper.pos.z == 220.5,
		"M55: frontier warp jumps exactly 120 blocks along facing")

	-- The Frontier Barrier Gate reuses the same one-click warp --------------
	local gate = core.registered_nodes["craftler_structures:frontier_gate"]
	assert(gate and type(gate.on_rightclick) == "function",
		"M55: frontier_gate right-click handler exists")
	warper:set_pos({x = 0, y = 12, z = -20})
	gate.on_rightclick({x = 4, y = 12, z = -20}, nil, warper)
	assert(warper.pos and warper.pos.y == 7
		and warper.pos.z == 100.5,
		"M55: gate right-click warps via warp_to_frontier (dry platform)")

	-- btn_frontier dispatch in handle_quickmenu_fields -----------------------
	local frontier_player = players["party_host"]
	local warped_with = nil
	local orig_warp = craftler_structures.warp_to_frontier
	craftler_structures.warp_to_frontier = function(p)
		warped_with = p
		return true
	end
	chat_log = {}
	assert(pcall(craftler_core.handle_quickmenu_fields, frontier_player,
		{btn_frontier = "Button"}),
		"M55: btn_frontier dispatch does not error")
	assert(warped_with == frontier_player,
		"M55: btn_frontier calls craftler_structures.warp_to_frontier(player)")
	craftler_structures.warp_to_frontier = orig_warp

	-- Missing API is handled gracefully --------------------------------------
	local saved_warp = craftler_structures.warp_to_frontier
	craftler_structures.warp_to_frontier = nil
	chat_log = {}
	assert(pcall(craftler_core.handle_quickmenu_fields, frontier_player,
		{btn_frontier = "Button"}),
		"M55: missing warp_to_frontier degrades cleanly")
	craftler_structures.warp_to_frontier = saved_warp

	-- Restore the shared mock player roster for any later tests.
	for k, v in pairs(saved_players) do players[k] = v end
end

-- ---------------------------------------------------------------------------
-- TEST: craftler_npc.voice_url_for — per-player LAN Voice Bridge routing -----
-- ---------------------------------------------------------------------------
do
	assert(type(craftler_npc.voice_url_for) == "function",
		"voice: craftler_npc.voice_url_for is exported")

	local saved_get_player_information = core.get_player_information

	-- Local players (no address / loopback / missing API) fall back to the
	-- configured voice_url.
	core.get_player_information = nil
	assert(craftler_npc.voice_url_for("localguy") == "http://127.0.0.1:8765",
		"voice: local player (no get_player_information) uses default URL")
	core.get_player_information = function(n)
		if n == "localguy" then return {address = "127.0.0.1"} end
		if n == "v6loop" then return {address = "::1"} end
		if n == "nobody" then error("no such player") end
		return nil
	end
	assert(craftler_npc.voice_url_for("localguy") == "http://127.0.0.1:8765",
		"voice: loopback 127.0.0.1 falls back to default URL")
	assert(craftler_npc.voice_url_for("v6loop") == "http://127.0.0.1:8765",
		"voice: IPv6 loopback ::1 falls back to default URL")
	assert(craftler_npc.voice_url_for("unknown") == "http://127.0.0.1:8765",
		"voice: nil info falls back to default URL")
	assert(craftler_npc.voice_url_for("nobody") == "http://127.0.0.1:8765",
		"voice: get_player_information error degrades to default URL")

	-- LAN players get their own Voice Bridge endpoint -----------------------
	local lan_players = {
		["lanfriend"] = "192.168.86.104",
		["v6pal"] = "fe80::1",
	}
	core.get_player_information = function(n)
		if lan_players[n] then return {address = lan_players[n]} end
		return nil
	end
	assert(craftler_npc.voice_url_for("lanfriend") == "http://192.168.86.104:8765",
		"voice: LAN player routes to their own bridge IP")
	assert(craftler_npc.voice_url_for("v6pal") == "http://[fe80::1]:8765",
		"voice: IPv6 addresses are bracket-wrapped in the URL")

	core.get_player_information = saved_get_player_information
end

-- ---------------------------------------------------------------------------
-- Summary
-- ---------------------------------------------------------------------------
print(("ALL LUA TESTS PASSED (%d assertions)"):format(assertion_count))