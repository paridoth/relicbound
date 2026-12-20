-- craftler_npc: LLM-powered NPCs for Craftler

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

local DEFAULT_URL = "http://100.83.48.106:8080/v1/chat/completions"
local DEFAULT_MODEL = "qwen4-35b-a3b"

local llm_client = LLM.new(http_api, {
	url = core.settings:get("craftler_npc.llm_url") or DEFAULT_URL,
	model = core.settings:get("craftler_npc.llm_model") or DEFAULT_MODEL,
	api_key = core.settings:get("craftler_npc.llm_api_key") or "",
	timeout = tonumber(core.settings:get("craftler_npc.llm_timeout")) or 30,
	max_tokens = tonumber(core.settings:get("craftler_npc.llm_max_tokens")) or 180,
})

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

-- Fight behaviour while following / guarding / delving. Returns true when the
-- NPC is actively engaged with a hostile mob this step.
local function npc_combat_step(self, dtime)
	if not (self.following or self.guard_pos or self.mode == "delve") then
		return false
	end
	local obj = self.object
	if not obj then return false end

	-- Resolve the previous target if it just died or vanished.
	if self._combat_target and not target_alive(self._combat_target) then
		self._combat_target = nil
		npc_on_kill(self)
	end

	local target = self._combat_target
	if not target_alive(target) then
		target = find_hostile(obj:get_pos(), obj, 10)
		self._combat_target = target
	end
	if not target then return false end

	-- Close in on the target and punch it every ~1.1 seconds.
	local delta = vector.subtract(target:get_pos(), obj:get_pos())
	delta.y = 0
	local dist = math.sqrt(delta.x * delta.x + delta.z * delta.z)
	if dist > 1.6 then
		local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
		obj:set_yaw(math.atan2(dir.x, dir.z))
		local vel = obj:get_velocity() or {x = 0, y = 0, z = 0}
		obj:set_velocity({x = dir.x * WALK_SPEED, y = vel.y,
			z = dir.z * WALK_SPEED})
		set_anim(self, "walk")
	elseif dist > 2.6 then
		-- In melee range but still backing off? just face the target.
		local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
		obj:set_yaw(math.atan2(dir.x, dir.z))
	end
	self._atk_cd = (self._atk_cd or 0) + dtime
	if dist <= 2.6 and self._atk_cd >= 1.1 then
		self._atk_cd = 0
		local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
		obj:punch(self.object, 1.0, {full_punch_interval = 1.0,
			damage_groups = {fleshy = self.stats.atk_dmg}}, dir)
	end
	return true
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
		self._anim_state = nil
		set_anim(self, "idle")
		-- Fall under gravity and settle on the ground.
		self.object:set_acceleration({x = 0, y = -9.81, z = 0})
	end,

	get_staticdata = function(self)
		return core.serialize({persona = self.persona, history = self.history,
			memory = self.memory, following = self.following,
			guard_pos = self.guard_pos, mode = self.mode, stats = self.stats})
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

		-- Follow behavior: walk toward the followed player when they get away.
	if self.following and self.following ~= "" then
		local follower = core.get_player_by_name(self.following)
		if follower then
			local fvel = obj:get_velocity() or {x = 0, y = 0, z = 0}
			local to_player = vector.distance(obj:get_pos(), follower:get_pos())
			if to_player > 4 then
				local delta = vector.subtract(follower:get_pos(), obj:get_pos())
				local dir = vector.normalize({x = delta.x, y = 0, z = delta.z})
				obj:set_yaw(math.atan2(dir.x, dir.z))
				obj:set_velocity({
					x = dir.x * WALK_SPEED,
					y = fvel.y,
					z = dir.z * WALK_SPEED,
				})
				set_anim(self, "walk")
			elseif to_player <= 3 then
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
		"size[11,8.4]",
		("label[0.3,0.1;%s — %s]"):format(esc(p.name), esc(p.role)),
		("textarea[0.5,0.8;7.6,5.4;;Dialogue;%s]"):format(esc(format_dialog_log(self.history))),
		"field_close_on_enter[msg;false]",
		"field[0.5,6.6;5.6,1;msg;Say something:;]",
		"button[6.3,6.4;1.8,1;send;Send]",
		"button[8.3,6.4;2.5,1;trade;Trade / Services]",
	}
	if status_text and status_text ~= "" then
		lines[#lines + 1] = ("label[0.3,7.6;%s]"):format(esc(status_text))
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
	if next(ctx) == nil then return nil end
	return ctx
end

local function send_to_llm(player_name, self, user_text)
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

core.log("action", "craftler_npc loaded")