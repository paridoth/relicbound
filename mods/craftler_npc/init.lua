-- craftler_npc: LLM-powered 3D NPCs for Relicbound

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)

local Generator = dofile(modpath .. "/generator.lua")
local LLM = dofile(modpath .. "/llm.lua")
local Trade = dofile(modpath .. "/trade.lua")

-- HTTP API ------------------------------------------------------------------

local http_api = core.request_http_api()
if not http_api then
	core.log("warning", "craftler_npc: no HTTP API! Add 'craftler_npc' to "
		.. "secure.http_mods in minetest.conf to enable LLM chat.")
end

local DEFAULT_URL = "http://192.168.86.52:8080/v1/chat/completions"
local DEFAULT_MODEL = "qwen3-8b"

local llm_client = LLM.new(http_api, {
	url = core.settings:get("craftler_npc.llm_url") or DEFAULT_URL,
	model = core.settings:get("craftler_npc.llm_model") or DEFAULT_MODEL,
	api_key = core.settings:get("craftler_npc.llm_api_key") or "",
	timeout = tonumber(core.settings:get("craftler_npc.llm_timeout")) or 30,
	max_tokens = tonumber(core.settings:get("craftler_npc.llm_max_tokens")) or 180,
})

craftler_npc = {
	llm_client = llm_client,
	llm = LLM,
	http_api = http_api,
}

-- M51: Companion AI tactics & NPC relationships (NWN/DF-style).

craftler_npc.TACTICS = {"aggressive", "defensive", "follow_close", "stay"}
craftler_npc.TACTIC_LABELS = {
	aggressive = "Aggressive",
	defensive = "Defensive",
	follow_close = "Follow Close",
	stay = "Stay",
}

-- Hostile detection/engagement radius per tactic (blocks).
local TACTIC_ENGAGE_RANGE = {
	aggressive = 14,
	defensive = 7,
	follow_close = 10,
	stay = 3,
}

local SHARED_MEMORY_CAP = 8

-- Resolve an ObjectRef or a luaentity-style table to its entity table.
local function resolve_ent(ent_or_obj)
	if type(ent_or_obj) ~= "table" then return nil end
	if ent_or_obj.persona or ent_or_obj.on_step then return ent_or_obj end
	if type(ent_or_obj.get_luaentity) == "function" then
		local ok, e = pcall(ent_or_obj.get_luaentity)
		if ok and type(e) == "table" then return e end
	end
	return nil
end

---Switch a companion's tactic. Returns true on success.
function craftler_npc.set_tactic(npc_ent, tactic)
	local ent = resolve_ent(npc_ent)
	if not ent or type(tactic) ~= "string" then return false end
	for _, t in ipairs(craftler_npc.TACTICS) do
		if t == tactic then
			ent._tactic = tactic
			return true
		end
	end
	return false
end

---Current tactic of a companion (defaults to "defensive").
function craftler_npc.get_tactic(npc_ent)
	local ent = resolve_ent(npc_ent)
	local t = ent and ent._tactic or nil
	if type(t) == "string" then
		for _, v in ipairs(craftler_npc.TACTICS) do
			if v == t then return t end
		end
	end
	return "defensive"
end

---Record a shared adventure memory with a player (caps at the last 8
-- entries and grows the NPC's bond with them by 1).
function craftler_npc.record_shared_memory(npc_ent, player_name, summary)
	local ent = resolve_ent(npc_ent)
	if not ent or type(summary) ~= "string" or summary == "" then return false end
	if type(ent._shared_memories) ~= "table" then ent._shared_memories = {} end
	table.insert(ent._shared_memories, summary)
	while #ent._shared_memories > SHARED_MEMORY_CAP do
		table.remove(ent._shared_memories, 1)
	end
	ent._bond = (ent._bond or 0) + 1
	return true
end

-- M49: wandering trade caravans & escort events (adds CARAVAN_STOCK,
-- caravan entities, and the spawn/buy/escort API on craftler_npc).
dofile(modpath .. "/caravans.lua")

-- Voice bridge (local TTS/STT) -------------------------------------------------

local voice_enabled = core.settings:get_bool("craftler_npc.voice_enabled", false)
local voice_url = core.settings:get("craftler_npc.voice_url")
	or "http://127.0.0.1:8765"

-- Central GPU Voice Hub (tools/voice_hub.py): browser Push-to-Talk UI + game API.
craftler_npc.voice_hub_url = core.settings:get("craftler_npc.voice_hub_url")
	or "http://192.168.86.52:8766"
craftler_npc.voice_hub_ui_url = core.settings:get("craftler_npc.voice_hub_ui_url")
	or "https://192.168.86.52:8765"

-- Per-player LAN routing: each player runs their own Voice Bridge on their
-- machine, so route /speak & /listen to the IP of the player who triggered it.
function craftler_npc.voice_url_for(player_name)
	local base = voice_url or "http://127.0.0.1:8765"
	local port = tostring(base:match(":(%d+)/?$") or "8765")
	if core.get_player_information and player_name then
		local ok, info = pcall(core.get_player_information, player_name)
		if ok and type(info) == "table" and type(info.address) == "string"
				and info.address ~= ""
				and info.address ~= "127.0.0.1"
				and info.address ~= "::1"
				and info.address ~= "localhost" then
			local host = info.address
			if host:find(":", 1, true) then
				host = "[" .. host .. "]" -- wrap IPv6 in brackets
			end
			return "http://" .. host .. ":" .. port
		end
	end
	return base
end

-- Speak text aloud through the player's Voice Bridge (async; never breaks gameplay).
local function voice_speak(player_name, persona, text)
	if not voice_enabled or not http_api or not text then return end
	http_api.fetch({
		url = craftler_npc.voice_url_for(player_name) .. "/speak",
		method = "POST",
		extra_headers = {"Content-Type: application/json"},
		data = core.write_json({
			npc_id = (persona and persona.id) or "player",
			name = (persona and persona.name) or "",
			text = text,
		}),
	}, function(_) end) -- ignore connection errors silently
end

-- Entity registration --------------------------------------------------------

local HISTORY_CAP = 10
local WALK_SPEED = 1.5
local STATE_MIN = 3
local STATE_MAX = 6
local DIALOG_LOOK_TIMEOUT = 15

-- Dialog plumbing (forward-declared so NPC on_step can inspect it) ------------
local pending_dialogs = {} -- player name -> {entity = ref}

-- character.b3d faces +z at yaw=0 (same convention as the player model).
local NPC_TEXTURES_BASE = "character.png"

-- Default RPG stats for every NPC; persisted in staticdata and growable.
local DEFAULT_STATS = {
	level = 1, xp = 0, max_hp = 25, hp = 25, atk_dmg = 4, kills = 0,
}

local function npc_textures(hex, skin)
	local base = (type(skin) == "string" and skin ~= "") and skin
		or NPC_TEXTURES_BASE
	return {base .. "^[colorize:" .. (hex or "#ffffff") .. ":80"}
end

local function copy_stats(src)
	local stats = {}
	for k, v in pairs(DEFAULT_STATS) do stats[k] = v end
	if type(src) == "table" then
		for k in pairs(DEFAULT_STATS) do
			if type(src[k]) == "number" then stats[k] = src[k] end
		end
	end
	return stats
end

-- 'Name Lv.<level> (Role | Faction) [<hp>/<max_hp> HP]'
local function npc_label(self)
	local p, s = self.persona, self.stats
	local role_faction = p.role or "villager"
	if p.faction_name then
		role_faction = ("%s | %s"):format(p.role or "villager", p.faction_name)
	end
	return ("%s Lv.%d (%s) [%d/%d HP]"):format(
		p.name, s.level, role_faction,
		math.floor(s.hp), s.max_hp)
end

local function refresh_nametag(self)
	if self.object and self.object.set_properties then
		self.object:set_properties({nametag = npc_label(self)})
	end
end

-- Announce a message in nearby chat (players within 30 nodes).
local function announce_nearby(pos, msg)
	for _, o in ipairs(core.get_objects_inside_radius(pos or {x=0,y=0,z=0}, 30)) do
		if o:is_player() then core.chat_send_player(o:get_player_name(), msg) end
	end
end

-- Only touch the animation when the state actually changes.
local ANIMS = {
	idle = {range = {x = 0, y = 79}, speed = 30},
	chatting = {range = {x = 0, y = 79}, speed = 30},
	walk = {range = {x = 168, y = 187}, speed = 30},
}

local function set_anim(self, state)
	if self._anim_state == state then return end
	self._anim_state = state
	local anim = ANIMS[state] or ANIMS.idle
	if self.object and self.object.set_animation then
		self.object:set_animation(anim.range, anim.speed, 0, true)
	end
end

-- Dungeon combat ---------------------------------------------------------------

local HOSTILE_PREFIXES = {"craftler_rpg:", "mobs_monster:"}

local function is_hostile_name(name)
	if type(name) ~= "string" then return false end
	for _, prefix in ipairs(HOSTILE_PREFIXES) do
		if name:sub(1, #prefix) == prefix then return true end
	end
	return false
end

local function target_alive(ref)
	if not ref then return false end
	local ok, hp = pcall(function() return ref:get_hp() end)
	return ok and type(hp) == "number" and hp > 0
end

-- Nearest player within radius (for shared combat memories).
local function find_nearby_player(pos, radius)
	local best, best_d
	for _, o in ipairs(core.get_objects_inside_radius(
			pos or {x = 0, y = 0, z = 0}, radius or 15)) do
		if o:is_player() then
			local d = vector.distance(pos, o:get_pos())
			if not best_d or d < best_d then best, best_d = o, d end
		end
	end
	return best
end

-- Nearest living hostile mob (craftler_rpg:* / mobs_monster:*) within range.
local function find_hostile(pos, self_obj, radius)
	local best, best_dist
	for _, o in ipairs(core.get_objects_inside_radius(pos, radius or 10)) do
		if o ~= self_obj then
			local ent = o:get_luaentity()
			if ent and is_hostile_name(ent.name) and target_alive(o) then
				local d = vector.distance(pos, o:get_pos())
				if not best_dist or d < best_dist then
					best, best_dist = o, d
				end
			end
		end
	end
	return best
end

-- Award kills + XP; level up at level*60 XP with stat growth and full heal.
local function npc_on_kill(self)
	self.stats.kills = (self.stats.kills or 0) + 1
	self.stats.xp = (self.stats.xp or 0) + 40
	while self.stats.level * 60 <= self.stats.xp do
		self.stats.xp = self.stats.xp - self.stats.level * 60
		self.stats.level = self.stats.level + 1
		self.stats.max_hp = self.stats.max_hp + 5
		self.stats.atk_dmg = self.stats.atk_dmg + 1
		self.stats.hp = self.stats.max_hp
		if self.object then
			self.object:set_properties({hp_max = self.stats.max_hp})
			if self.object.set_hp then
				self.object:set_hp(self.stats.hp)
			end
			refresh_nametag(self)
		end
		announce_nearby(self.object and self.object:get_pos(),
			("%s reached Lv.%d!"):format(
			self.persona.name or "Someone", self.stats.level))
	end
	refresh_nametag(self)
end

-- Fight behaviour while following / guarding / delving / exploring. Returns
-- true when the NPC is actively engaged with a hostile mob this step.
local function npc_combat_step(self, dtime)
	if not (self.following or self.guard_pos or self.mode == "delve"
		or self.mode == "explore" or self.mode == "guard") then
		return false
	end
	local obj = self.object
	if not obj then return false end

	-- Resolve the previous target if it just died or vanished.
	if self._combat_target and not target_alive(self._combat_target) then
		self._combat_target = nil
		npc_on_kill(self)
	end

	local tactic = craftler_npc.get_tactic(self)
	local target = self._combat_target
	if not target_alive(target) then
		target = find_hostile(obj:get_pos(), obj,
			TACTIC_ENGAGE_RANGE[tactic] or 10)
		self._combat_target = target
	end
	if not target then return false end

	-- Shared combat memory: remember fighting a player's side, once per foe.
	if target ~= self._last_mem_target then
		self._last_mem_target = target
		local mate = find_nearby_player(obj:get_pos(), 15)
		if mate then
			craftler_npc.record_shared_memory(self,
				mate:get_player_name(),
				("Fought beside %s against a %s")
					:format(mate:get_player_name(),
						tostring(target:get_name())))
		end
	end

	-- Close in on the target and punch it every ~1.1 seconds.
	local tpos = target:get_pos()
	local opos = obj:get_pos()
	if not tpos or not opos then
		self._combat_target = nil
		return false
	end
	local delta = vector.subtract(tpos, opos)
	delta.y = 0
	local dist = math.sqrt(delta.x * delta.x + delta.z * delta.z)
	if dist > 1.6 and tactic ~= "stay" then
		local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
		obj:set_yaw(math.atan2(dir.x, dir.z))
		local vel = obj:get_velocity() or {x = 0, y = 0, z = 0}
		obj:set_velocity({x = dir.x * WALK_SPEED, y = vel.y,
			z = dir.z * WALK_SPEED})
		set_anim(self, "walk")
	elseif dist > 1.6 then
		-- Stay tactic: hold ground, just face the hostile.
		local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
		obj:set_yaw(math.atan2(dir.x, dir.z))
	elseif dist > 2.6 then
		-- In melee range but still backing off? just face the target.
		local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
		obj:set_yaw(math.atan2(dir.x, dir.z))
	end
	self._atk_cd = (self._atk_cd or 0) + dtime
	if dist <= 2.6 and self._atk_cd >= 1.1 then
		self._atk_cd = 0
		local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
		target:punch(self.object, 1.0, {full_punch_interval = 1.0,
			damage_groups = {fleshy = self.stats.atk_dmg}}, dir)
	end
	return true
end

-- Behaviour modes ---------------------------------------------------------------

---Pick a target for explore mode: the nearest charted landmark (if
-- craftler_structures exposes one) at least 15 blocks away, else a random
-- point 25-40 blocks from the NPC.
local function pick_explore_target(self)
	local obj = self.object
	if not obj then return nil end
	local pos = obj:get_pos()
	if not pos then return nil end

	-- Prefer the nearest landmark charted by craftler_structures, if any.
	local structures = _G["craftler_structures"]
	if type(structures) == "table" and type(structures.get_landmarks)
			== "function" then
		local ok, list = pcall(structures.get_landmarks)
		if ok and type(list) == "table" then
			local best, best_d
			for _, lm in ipairs(list) do
				if type(lm) == "table" and lm.x and lm.z then
					local d = vector.distance(pos, {x = lm.x, y = lm.y or 0,
						z = lm.z})
					if d >= 15 and (not best_d or d < best_d) then
						best, best_d = {x = lm.x, y = lm.y or pos.y,
							z = lm.z}, d
					end
				end
			end
			if best then return best end
		end
	end

	-- Fallback: a random point 25-40 blocks away.
	local ang = math.random() * 2 * math.pi
	local dist = 25 + math.random() * 15
	return {x = pos.x + math.sin(ang) * dist, y = pos.y,
		z = pos.z + math.cos(ang) * dist}
end

-- Mode switches (used by LLM tags and quick-order buttons alike).
local function set_mode_explore(self)
	self.mode = "explore"
	self.guard_pos = nil
	self.explore_target = pick_explore_target(self)
	announce_nearby(self.object and self.object:get_pos(),
		("%s sets out to explore!"):format(
		(self.persona and self.persona.name) or "Someone"))
end

local function set_mode_delve(self, player_name)
	self.mode = "delve"
	self.following = player_name
	announce_nearby(self.object and self.object:get_pos(),
		("%s is delving with you!"):format(
		(self.persona and self.persona.name) or "Someone"))
end

local function set_mode_guard(self)
	if not self.object then return end
	self.mode = "guard"
	self.guard_pos = vector.round(self.object:get_pos())
	self.following = nil
end

local function set_mode_rest(self)
	self.mode = "rest"
	self.following = nil
end

core.register_entity("craftler_npc:villager", {
	initial_properties = {
		visual = "mesh",
		mesh = "character.b3d",
		visual_size = {x = 1, y = 1, z = 1},
		textures = npc_textures("#ffffff"),
		hp_max = 20,
		physical = true,
		stepheight = 1.1,
		collisionbox = {-0.3, 0.0, -0.3, 0.3, 1.7, 0.3},
		pointable = true,
	},

	on_activate = function(self, staticdata)
		self.persona = nil
		self.history = {}
		self.memory = {}
		self.stats = copy_stats(nil)
		local data = nil
		if staticdata and staticdata ~= "" then
			data = core.deserialize(staticdata)
			if type(data) == "table" then
				self.persona = data.persona
				self.history = type(data.history) == "table" and data.history or {}
				self.memory = type(data.memory) == "table" and data.memory or {}
				self.stats = copy_stats(data.stats)
			end
		end
		if not self.persona then
			self.persona = Generator.generate_persona(math.random(1, 2147483646))
		end
		if type(data) == "table" then
			self.following = data.following or nil
			self.guard_pos = data.guard_pos or nil
			self.mode = data.mode or nil
		else
			self.following = nil
		end
		-- M51: tactics, shared memories & bond persist with the NPC.
		self._shared_memories = (type(data) == "table"
			and type(data.shared_memories) == "table")
			and data.shared_memories or {}
		while #self._shared_memories > SHARED_MEMORY_CAP do
			table.remove(self._shared_memories, 1)
		end
		self._bond = (type(data) == "table" and tonumber(data.bond)) or 0
		if type(data) == "table" and data.tactic then
			craftler_npc.set_tactic(self, data.tactic)
		else
			self._tactic = nil
		end
		local p = self.persona
		local scale = tonumber(p.scale) or 1
		if scale < 0.5 or scale > 2 then scale = 1 end
		self.object:set_properties({
			textures = npc_textures(p.color, p.skin),
			nametag = npc_label(self),
			stepheight = 1.1,
			visual_size = {x = scale, y = scale, z = scale},
			hp_max = self.stats.max_hp,
		})
		if self.object.set_hp then
			self.object:set_hp(math.max(1, math.floor(self.stats.hp)))
		end
		self._anim_state = nil
		set_anim(self, "idle")
		-- Fall under gravity and settle on the ground.
		self.object:set_acceleration({x = 0, y = -9.81, z = 0})
	end,

	get_staticdata = function(self)
		return core.serialize({persona = self.persona, history = self.history,
			memory = self.memory, following = self.following,
			guard_pos = self.guard_pos, mode = self.mode, stats = self.stats,
		tactic = craftler_npc.get_tactic(self),
		shared_memories = self._shared_memories, bond = self._bond})
	end,

	-- Wander/idle state machine -------------------------------------------------
	on_step = function(self, dtime)
		local obj = self.object
		if not obj then return end

		-- While chatting with a player, stand still and face them.
		if self._dialog_until and os.time() < self._dialog_until then
			self.state = "idle"
			set_anim(self, "chatting")
			self.timer = 0
			local pending = pending_dialogs
			for name in pairs(pending) do
				if pending[name] and pending[name].entity == self then
					local player = core.get_player_by_name(name)
					if player then
						local to_player = vector.subtract(player:get_pos(), obj:get_pos())
						-- character.b3d faces +z at yaw=0, so flip by pi.
						obj:set_yaw(math.atan2(-to_player.x, -to_player.z) + math.pi)
					end
					break
				end
			end
			local vel = obj:get_velocity()
			if vel then
				obj:set_velocity({x = 0, y = vel.y, z = 0})
			end
			return
		end
		self._dialog_until = nil

		-- Dungeon combat takes priority over follow/wander behaviour.
		if npc_combat_step(self, dtime) then return end

		local vel_now = obj:get_velocity() or {x = 0, y = 0, z = 0}

		-- Rest: stand still and recover +1 HP every 1.5s up to max_hp.
		if self.mode == "rest" then
			obj:set_velocity({x = 0, y = vel_now.y, z = 0})
			set_anim(self, "idle")
			self._rest_timer = (self._rest_timer or 0) + dtime
			while self._rest_timer >= 1.5 do
				self._rest_timer = self._rest_timer - 1.5
				if self.stats.hp < self.stats.max_hp then
					self.stats.hp = math.min(self.stats.max_hp,
						self.stats.hp + 1)
					if obj.set_hp then obj:set_hp(self.stats.hp) end
					refresh_nametag(self)
				end
			end
			return
		end

		-- Guard: hold position (combat above already handles hostiles).
		if self.mode == "guard" then
			obj:set_velocity({x = 0, y = vel_now.y, z = 0})
			set_anim(self, "idle")
			return
		end

		-- Explore: walk toward the chosen target; on arrival, guard it.
		if self.mode == "explore" then
			if not self.explore_target then
				self.explore_target = pick_explore_target(self)
			end
			local target = self.explore_target
			if target then
				local delta = vector.subtract(target, obj:get_pos())
				delta.y = 0
				local dist = math.sqrt(delta.x * delta.x + delta.z * delta.z)
				if dist <= 4 then
					announce_nearby(obj:get_pos(), ("%s has arrived — "
						.. "standing watch here!"):format(
						(self.persona and self.persona.name) or "Someone"))
					self.explore_target = nil
					set_mode_guard(self)
					return
				end
				local dir = vector.normalize(delta)
				obj:set_yaw(math.atan2(dir.x, dir.z))
				obj:set_velocity({x = dir.x * WALK_SPEED, y = vel_now.y,
					z = dir.z * WALK_SPEED})
				set_anim(self, "walk")
				return
			end
			-- No target obtainable: settle into guard mode.
			self.mode = "guard"
		end

		-- Stay tactic: hold position — no wandering, chasing or following.
	if craftler_npc.get_tactic(self) == "stay" then
		obj:set_velocity({x = 0, y = vel_now.y, z = 0})
		set_anim(self, "idle")
		return
	end

	-- Follow behavior: walk toward the followed player when they get away.
if self.following and self.following ~= "" then
		local follower = core.get_player_by_name(self.following)
		if follower then
			local fvel = obj:get_velocity() or {x = 0, y = 0, z = 0}
			-- Follow Close keeps a tight ~2.5 block gap around the player.
			local tight = craftler_npc.get_tactic(self) == "follow_close"
			local chase_gap = tight and 3 or 4
			local stop_gap = tight and 2.5 or 3
			local to_player = vector.distance(obj:get_pos(), follower:get_pos())
			if to_player > chase_gap then
				local delta = vector.subtract(follower:get_pos(), obj:get_pos())
				local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
				obj:set_yaw(math.atan2(dir.x, dir.z))
				obj:set_velocity({
					x = dir.x * WALK_SPEED,
					y = fvel.y,
					z = dir.z * WALK_SPEED,
				})
				set_anim(self, "walk")
			elseif to_player <= stop_gap then
				obj:set_velocity({x = 0, y = fvel.y, z = 0})
				set_anim(self, "idle")
			end
			return
		end
	end

	-- Alternate between idle and walk every 3-6 seconds.
		self.timer = (self.timer or 0) + dtime
		if self.timer >= (self.state_time or STATE_MAX) then
			self.timer = 0
			self.state_time = math.random(STATE_MIN * 10, STATE_MAX * 10) / 10
			if self.state == "walk" then
				self.state = "idle"
			else
				self.state = "walk"
				local yaw = math.random() * 2 * math.pi
				-- +z-facing model: forward at yaw is {sin(yaw), cos(yaw)}.
				self.move_dir = {x = math.sin(yaw), z = math.cos(yaw)}
				obj:set_yaw(yaw)
			end
		end

		-- Apply horizontal velocity when walking, preserve vertical (gravity).
		local vel = obj:get_velocity()
		if not vel then return end
		set_anim(self, (self.state == "walk" and self.move_dir) and "walk" or "idle")
		if self.state == "walk" and self.move_dir then
			obj:set_velocity({
				x = self.move_dir.x * WALK_SPEED,
				y = vel.y,
				z = self.move_dir.z * WALK_SPEED,
			})
		else
			obj:set_velocity({x = 0, y = vel.y, z = 0})
		end
	end,

	on_rightclick = function(self, clicker)
		if not clicker or not clicker:is_player() then return end
		local name = clicker:get_player_name()
		self._dialog_until = os.time() + DIALOG_LOOK_TIMEOUT
		craftler_npc_show_dialog(name, self)
	end,

	on_punch = function(self)
		if self.object and self.object.get_hp then
			core.after(0, function()
				if self.object and self.object.get_hp then
					local hp = self.object:get_hp()
					if type(hp) == "number" and hp > 0 then
						self.stats.hp = hp
						refresh_nametag(self)
					end
				end
			end)
		end
	end,

	on_death = function(self, killer) -- luacheck: ignore killer
		local p = self.persona or {}
		core.chat_send_all(("%s (Lv.%d) has fallen in battle!"):format(
			p.name or "An NPC", (self.stats and self.stats.level) or 1))
		if self.object then
			local pos = self.object:get_pos()
			for _ = 1, 3 do
				core.add_item(pos, {name = "craftler_core:scrap", count = 1})
			end
		end
	end,
})

-- Dialog formspec + chat plumbing -------------------------------------------

function craftler_npc_append_history(self, role, content)
	table.insert(self.history, {role = role, content = content})
	while #self.history > HISTORY_CAP do
		table.remove(self.history, 1)
	end
end

local function format_dialog_log(history)
	local lines = {}
	for _, msg in ipairs(history) do
		lines[#lines + 1] = ("[%s] %s"):format(
			msg.role == "user" and "You" or "NPC", msg.content)
	end
	return table.concat(lines, "\n")
end

local function dialog_formspec(self, status_text)
	local p = self.persona
	local esc = core.formspec_escape
	local lines = {
		"size[11,10.9]",
		("label[0.3,0.1;%s — %s]"):format(esc(p.name), esc(p.role)),
		("textarea[0.5,0.8;7.6,5.4;;Dialogue;%s]"):format(esc(format_dialog_log(self.history))),
		"field_close_on_enter[msg;false]",
		"field[0.5,6.6;5.4,1;msg;Say something:;]",
		"button[5.9,6.4;1.5,1;send;Send]",
		"button[7.5,6.4;2.2,1;trade;Trade / Services]",
		"button[9.8,6.4;0.9,1;mic;Mic]",
		"tooltip[mic;Speak (Voice Bridge)]",
		-- Quick orders: switch mode immediately, no LLM round-trip.
		"button[0.5,7.7;2.5,0.9;explore;Explore]",
		"button[3.1,7.7;2.5,0.9;delve;Delve]",
		"button[5.7,7.7;2.5,0.9;guard;Guard]",
		"button[8.3,7.7;2.5,0.9;rest;Rest]",
	}
	-- M51: one-click companion tactic toggles (NWN-style party commands).
	lines[#lines + 1] = "label[0.5,8.65;Tactics:]"
	lines[#lines + 1] = "button[0.5,8.95;2.5,0.9;tactic_aggressive;Aggressive]"
	lines[#lines + 1] = "button[3.1,8.95;2.5,0.9;tactic_defensive;Defensive]"
	lines[#lines + 1] = "button[5.7,8.95;2.5,0.9;tactic_follow_close;Follow Close]"
	lines[#lines + 1] = "button[8.3,8.95;2.5,0.9;tactic_stay;Stay]"
	if status_text and status_text ~= "" then
		lines[#lines + 1] = ("label[0.3,9.95;%s]"):format(esc(status_text))
	end
	return table.concat(lines, "\n")
end

function craftler_npc_show_dialog(player_name, self, status_text)
	-- Keep wandering paused while this player is in dialogue with the NPC.
	if type(self) == "table" and self.on_rightclick then
		self._dialog_until = os.time() + DIALOG_LOOK_TIMEOUT
	end
	local formspec = dialog_formspec(self, status_text)
	core.show_formspec(player_name, "craftler_npc:chat", formspec)
	-- Keep the entity around briefly so async LLM replies can update the formspec.
	pending_dialogs[player_name] = {entity = self}
end

-- Applies any action tags ([REP +/-N], [SHARE_LORE], [RECRUIT]) emitted by the
-- LLM. Strips tags from the reply and returns the cleaned text.
local function apply_action_tags(reply, player_name, self)
	if not reply then return reply end

	-- [REP +5] / [REP -5]
	for delta in reply:gmatch("%[REP%s+([%+%-]%d+)%]") do
		reply = reply:gsub("%[REP%s+[%+%-]%d+]", "")
		if craftler_factions and self.persona.faction_id then
			local new_rep = craftler_factions.add_rep(
				player_name, self.persona.faction_id, tonumber(delta))
			core.chat_send_player(player_name, ("%s's standing with your faction: %+d (%d — %s)")
				:format(self.persona.name, tonumber(delta), new_rep or 0,
					craftler_factions.get_stance(new_rep or 0)))
		end
	end

	-- [SHARE_LORE]
	if reply:find("%[SHARE_LORE%]") then
		reply = reply:gsub("%[SHARE_LORE%]", "")
		if craftler_lore and craftler_lore.get_prompt_summary then
			core.chat_send_player(player_name, craftler_lore.get_prompt_summary())
		end
	end

	-- [OFFER_QUEST] — offers a procedural faction hunt quest.
	if reply:find("%[OFFER_QUEST%]") then
		reply = reply:gsub("%[OFFER_QUEST%]", "")
		if craftler_quests and craftler_quests.offer_random then
			local p = self.persona
			craftler_quests.offer_random(player_name,
				p.faction_id or "neutral", p.faction_name or "Wastelanders")
		end
	end

	-- [RECRUIT] — only succeeds when the player is Friendly/Allied to the NPC.
	if reply:find("%[RECRUIT%]") then
		reply = reply:gsub("%[RECRUIT%]", "")
		local stance = nil
		if craftler_factions and self.persona.faction_id then
			local rep = craftler_factions.get_rep(
				player_name, self.persona.faction_id)
			stance = craftler_factions.get_stance(rep)
		end
		if stance == "Friendly" or stance == "Allied" then
			self.following = player_name
			core.chat_send_player(player_name, ("%s will follow you from now on!")
				:format(self.persona.name))
		end
	end

	-- Movement/goal tags: [EXPLORE], [DELVE], [GUARD], [REST].
	if reply:find("%[EXPLORE%]") then
		reply = reply:gsub("%[EXPLORE%]", "")
		set_mode_explore(self)
	end
	if reply:find("%[DELVE%]") then
		reply = reply:gsub("%[DELVE%]", "")
		set_mode_delve(self, player_name)
	end
	if reply:find("%[GUARD%]") then
		reply = reply:gsub("%[GUARD%]", "")
		set_mode_guard(self)
	end
	if reply:find("%[REST%]") then
		reply = reply:gsub("%[REST%]", "")
		set_mode_rest(self)
	end

	reply = (reply:gsub("%s+$", ""))
	return reply
end

-- Builds the extra context (player reputation per faction + NPC memories)
-- for prompts.
local function build_extra_ctx(player_name, self)
	local ctx = {}
	if self and type(self.memory) == "table" and #self.memory > 0 then
		ctx.memories = self.memory
	end
	if craftler_factions and craftler_lore then
		local reps = {}
		for _, fac in ipairs(craftler_lore.get_world().factions) do
			reps[fac.id] = craftler_factions.get_rep(player_name, fac.id)
		end
		ctx.player_name = player_name
		ctx.reps = reps
	end
	-- Live RPG status so the NPC can act on its own condition.
	if self and type(self.stats) == "table" then
		local s = self.stats
		ctx.stats_summary = ("Level %d, %d/%d HP, %d kills, mode: %s"):format(
			s.level or 1, math.floor(s.hp or 0), s.max_hp or 1,
			s.kills or 0, self.mode or "idle")
	end
	-- M51: shared adventure memories & bond with this player (llm.lua builds it).
	local rel = LLM.build_relationship_context(self)
	if rel then
		ctx.shared_memories = rel.shared_memories
		ctx.bond = rel.bond
		if not ctx.player_name then ctx.player_name = player_name end
	end
	if next(ctx) == nil then return nil end
	return ctx
end

-- Central Voice Hub integration ---------------------------------------------

local send_to_llm -- forward-declared; voice-hub polls feed open dialogues.
local voice_hub_inflight = {} -- guard against overlapping async /poll fetches

---Speak an NPC reply aloud in the player's browser tab (Voice Hub /speak).
function craftler_npc.voice_hub_speak(player_name, npc_name, text)
	if not http_api or not craftler_npc.voice_hub_url
			or craftler_npc.voice_hub_url == "" or not text then return end
	http_api.fetch({
		url = craftler_npc.voice_hub_url .. "/speak",
		method = "POST",
		extra_headers = {"Content-Type: application/json"},
		data = core.write_json({player = player_name,
			name = npc_name or "", text = text}),
	}, function(_) end) -- ignore connection errors silently
end

-- Private LAN server auto-broadcast: hosted multiplayer worlds announce
-- themselves every 15s to the LAN hub (/lan_announce) so family/friends see
-- them automatically in Join Game without typing IP addresses.
local lan_announce_accum = 14.0
function craftler_npc.announce_lan_server()
	if not http_api or not craftler_npc.voice_hub_url
			or craftler_npc.voice_hub_url == "" then return end
	if core.is_singleplayer and core.is_singleplayer() then return end
	local players = core.get_connected_players and core.get_connected_players() or {}
	local sname = core.settings:get("server_name")
	if not sname or sname == "" then
		local wp = core.get_worldpath and core.get_worldpath() or "Relicbound LAN"
		sname = "Relicbound: " .. (wp:match("([^/\\]+)$") or "LAN World")
	end
	http_api.fetch({
		url = craftler_npc.voice_hub_url .. "/lan_announce",
		method = "POST",
		extra_headers = {"Content-Type: application/json"},
		data = core.write_json({
			name = sname,
			description = "Relicbound LAN Co-op (click to join!)",
			port = tonumber(core.settings:get("port")) or 30000,
			clients = #players,
			clients_max = tonumber(core.settings:get("max_users")) or 15,
		}),
	}, function(_) end)
end

core.register_globalstep(function(dtime)
	lan_announce_accum = lan_announce_accum + dtime
	if lan_announce_accum < 15.0 then return end
	lan_announce_accum = 0
	craftler_npc.announce_lan_server()
end)

---Poll the Voice Hub for a browser PTT transcript; on hit, auto-submit it to
-- the player's currently open NPC dialogue. Safe with nil/offline http_api.
function craftler_npc.poll_voice_hub(player_name)
	if not http_api or not craftler_npc.voice_hub_url
			or craftler_npc.voice_hub_url == "" then
		return false
	end
	if voice_hub_inflight[player_name] then return true end
	voice_hub_inflight[player_name] = true
	local url = craftler_npc.voice_hub_url .. "/poll?player="
		.. core.urlencode(player_name or "")
	local ok = pcall(function()
		http_api.fetch({url = url, timeout = 5}, function(res)
			voice_hub_inflight[player_name] = nil
			local pending_now = pending_dialogs[player_name]
			if not (res and res.succeeded) or not pending_now then return end
			local parsed_ok, data = pcall(core.parse_json, res.data)
			if parsed_ok and type(data) == "table" and data.ok
					and type(data.text) == "string" and data.text ~= "" then
				send_to_llm(player_name, pending_now.entity, data.text)
			end
		end)
	end)
	return ok
end

send_to_llm = function(player_name, self, user_text)
	local p = self.persona
	craftler_npc_append_history(self, "user", user_text)
	craftler_npc_show_dialog(player_name, self, p.name .. " is thinking...")

	-- Build message list from persona + recent history.
	local extra_ctx = build_extra_ctx(player_name, self)
	local messages = {{role = "system",
		content = Generator.build_system_prompt(p, extra_ctx)}}
	for _, msg in ipairs(self.history) do
		table.insert(messages, msg)
	end

	llm_client:chat(p.id, messages, function(reply, err)
		-- Only update the player's formspec if it's still the same NPC.
		local pending = pending_dialogs[player_name]
		if not pending or pending.entity ~= self then return end
		if reply then
			reply = apply_action_tags(reply, player_name, self)
			craftler_npc_append_history(self, "assistant", reply)
			voice_speak(player_name, p, reply)
			craftler_npc.voice_hub_speak(player_name, p.name, reply)
			core.show_formspec(player_name, "craftler_npc:chat",
				dialog_formspec(self, ""))
		else
			core.show_formspec(player_name, "craftler_npc:chat",
				dialog_formspec(self, "Error: " .. tostring(err)))
		end
	end)
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_npc:chat" then return end
	local name = player:get_player_name()
	local pending = pending_dialogs[name]
	if not pending then return end
	local sent_by_button = fields.send
	local sent_by_enter = fields.key_enter or (fields.key_enter_field == "msg")
	if fields.trade then
		Trade.show(name, pending.entity)
		return
	end
	-- One-click companion tactic buttons (M51).
	local TACTIC_BUTTONS = {
		tactic_aggressive = "aggressive",
		tactic_defensive = "defensive",
		tactic_follow_close = "follow_close",
		tactic_stay = "stay",
	}
	for field_name, tactic in pairs(TACTIC_BUTTONS) do
		if fields[field_name] then
			craftler_npc.set_tactic(pending.entity, tactic)
			craftler_npc_show_dialog(name, pending.entity,
				"Tactics set: " .. craftler_npc.TACTIC_LABELS[tactic])
			return
		end
	end
	if fields.mic then
		-- Browser Push-to-Talk via the Central Voice Hub: point the player at
		-- the HTTPS PTT page and immediately poll for their first transcript.
		craftler_npc_show_dialog(name, pending.entity,
			("Open %s/?player=%s in your browser for Push-to-Talk!")
				:format(craftler_npc.voice_hub_ui_url, name))
		craftler_npc.poll_voice_hub(name)
		return
	end
	if fields.quit then
		pending.entity._dialog_until = nil
		pending_dialogs[name] = nil
		return
	end
	-- Quick-order buttons: unfreeze NPC immediately and close dialog so it moves right away.
	if fields.explore then
		pending.entity._dialog_until = nil
		pending_dialogs[name] = nil
		set_mode_explore(pending.entity)
		core.close_formspec(name, "craftler_npc:chat")
		return
	end
	if fields.delve then
		pending.entity._dialog_until = nil
		pending_dialogs[name] = nil
		set_mode_delve(pending.entity, name)
		core.close_formspec(name, "craftler_npc:chat")
		return
	end
	if fields.guard then
		pending.entity._dialog_until = nil
		pending_dialogs[name] = nil
		set_mode_guard(pending.entity)
		core.close_formspec(name, "craftler_npc:chat")
		return
	end
	if fields.rest then
		pending.entity._dialog_until = nil
		pending_dialogs[name] = nil
		set_mode_rest(pending.entity)
		core.close_formspec(name, "craftler_npc:chat")
		return
	end
	if (sent_by_button or sent_by_enter) and fields.msg and fields.msg ~= "" then
		send_to_llm(name, pending.entity, fields.msg)
	end
end)

-- Chat commands ---------------------------------------------------------------

local function spawn_npc(player_name)
	local player = core.get_player_by_name(player_name)
	if not player then return nil end
	local persona = Generator.generate_persona(math.random(1, 2147483646))
	local pos = player:get_pos()
	if not pos then return nil end
	local dir = player:get_look_horizontal() or 0
	local front = vector.add(pos, vector.multiply({
		x = math.sin(-dir), y = 0, z = math.cos(-dir)
	}, 2))
	local staticdata = core.serialize({persona = persona, history = {}})
	local obj = core.add_entity(front, "craftler_npc:villager", staticdata)
	if not obj then return nil end
	obj:set_yaw(dir + math.pi)
	core.chat_send_player(player_name, ("Spawned %s the %s!"):format(
		persona.name, persona.role))
	return obj
end

core.register_chatcommand("spawn_npc", {
	description = "Spawn a randomly generated NPC in front of you.",
	func = function(name)
		local obj = spawn_npc(name)
		if not obj then
			return false, "Could not spawn an NPC here."
		end
		return true, ""
	end,
})

local test_counter = 0

core.register_chatcommand("npc_test", {
	description = "Send a quick test message to a temporary NPC persona.",
	params = "[message]",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end

		test_counter = test_counter + 1
		local persona = Generator.generate_persona(
			os.time() % 2147483646 + test_counter)
		local prompt = param ~= "" and param or "Hello, who are you?"
		local messages = {
			{role = "system", content = Generator.build_system_prompt(persona)},
			{role = "user", content = prompt},
		}

		llm_client:chat("test_" .. name, messages, function(reply, err)
			if reply then
				core.chat_send_player(name, ("[%s]: %s")
					:format(persona.name, reply))
			else
				core.chat_send_player(name,
					("NPC test failed (%s): %s")
						:format(persona.name, tostring(err)))
			end
		end)
		return true, ("Asking %s the %s..."):format(persona.name, persona.role)
	end,
})

-- /npc_think: relay a message to the nearest NPC's LLM and let it act.
core.register_chatcommand("npc_think", {
	description = "Ask the nearest NPC to think (and act) on your behalf.",
	params = "<message>",
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local pos = player:get_pos()
		if not pos then return false, "Could not find your position." end

		-- Find the nearest craftler_npc:villager within 15 blocks.
		local npc_ent, best_d
		for _, o in ipairs(core.get_objects_inside_radius(pos, 15)) do
			if not (o.is_player and o:is_player())
					and o.get_name and o:get_name()
					== "craftler_npc:villager" then
				local ent = o:get_luaentity()
				if ent then
					local d = vector.distance(pos, o:get_pos())
					if not best_d or d < best_d then
						npc_ent, best_d = ent, d
					end
				end
			end
		end
		if not npc_ent or not npc_ent.persona then
			return false, "No NPC is near enough to think."
		end

		-- Count nearby hostiles and charted landmarks for the LLM.
		local enemy_count = 0
		for _, o in ipairs(core.get_objects_inside_radius(pos, 15)) do
			local ent = o:get_luaentity()
			if ent and is_hostile_name(ent.name) and target_alive(o) then
				enemy_count = enemy_count + 1
			end
		end
		local landmark_count = nil
		local structures = _G["craftler_structures"]
		if type(structures) == "table" and type(structures.get_landmarks)
				== "function" then
			local ok, list = pcall(structures.get_landmarks)
			if ok and type(list) == "table" then landmark_count = #list end
		end

		local stats = npc_ent.stats or {}
		local user_msg = ("[status: %d/%d HP, mode: %s, nearby enemies: %d, "
			.. "charted landmarks: %s] %s"):format(
			math.floor(stats.hp or 0), stats.max_hp or DEFAULT_STATS.max_hp,
			npc_ent.mode or "idle", enemy_count,
			tostring(landmark_count or "unknown"),
			param ~= "" and param or "What do you make of this place?")

		local messages = {
			{role = "system", content = Generator.build_system_prompt(
				npc_ent.persona, build_extra_ctx(name, npc_ent))},
			{role = "user", content = user_msg},
		}
		llm_client:chat(npc_ent.persona.id or ("npc_" .. name), messages,
			function(reply, err)
				if not reply then
					core.chat_send_player(name, ("The NPC could not think "
						.. "(%s)."):format(tostring(err)))
					return
				end
				-- Execute any tags the LLM chose ([EXPLORE] etc.).
				reply = apply_action_tags(reply, name, npc_ent)
				core.chat_send_player(name, ("[%s]: %s")
					:format(npc_ent.persona.name, reply))
			end)
		return true, ("%s ponders your words..."):format(npc_ent.persona.name
			or "The NPC")
	end,
})

-- /npc_voice: toggle local TTS/STT voice at runtime for testing.
core.register_chatcommand("npc_voice", {
	description = "Toggle local TTS/STT voice (Voice Bridge) at runtime.",
	func = function(name)
		voice_enabled = not voice_enabled
		if voice_enabled then
			return true, ("Voice enabled — speaking via %s "
				.. "(run tools/voice_bridge.py if it isn't running).")
				:format(voice_url)
		end
		return true, "Voice disabled."
	end,
})

-- Central Voice Hub PTT polling: only while at least one NPC dialogue is open.
local voice_hub_poll_timer = 0
core.register_globalstep(function(dtime)
	if not http_api or next(pending_dialogs) == nil then return end
	voice_hub_poll_timer = (voice_hub_poll_timer or 0) + dtime
	if voice_hub_poll_timer < 1.5 then return end
	voice_hub_poll_timer = 0
	for pname in pairs(pending_dialogs) do
		craftler_npc.poll_voice_hub(pname)
	end
end)

core.log("action", "craftler_npc loaded")