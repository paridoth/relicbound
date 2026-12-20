-- craftler_pets: talking animal companions for Relicbound.
-- Pets follow their owner, wander when alone, and chat via the shared
-- LLM client used by craftler_npc (falls back to cute sounds offline).

-- Reuse craftler_npc's OpenAI-compatible LLM client and settings ----------

local http_api = core.request_http_api()
if not http_api and type(rawget(_G, "craftler_npc")) == "table" then
	http_api = craftler_npc.http_api
end
if not http_api then
	core.log("warning", "craftler_pets: no HTTP API! Add 'craftler_npc' to "
		.. "secure.http_mods in minetest.conf; pets will talk in sounds only.")
end

local LLM = dofile(core.get_modpath("craftler_npc") .. "/llm.lua")

local llm_client = (type(rawget(_G, "craftler_npc")) == "table"
	and craftler_npc.llm_client) or LLM.new(http_api, {
	url = core.settings:get("craftler_npc.llm_url"),
	model = core.settings:get("craftler_npc.llm_model") or "llama-3.1-8b-instruct",
	api_key = core.settings:get("craftler_npc.llm_api_key") or "",
})

local function cube_tex(tex)
	return {tex, tex, tex, tex, tex, tex}
end

-- Species definitions ------------------------------------------------------

local ANIMAL_SOUNDS = "(*woof*, *meow*, *chirp*, *ribbit*, *hiss*)"

local SPECIES = {
	dog = {
		label = "dog",
		visual_size = {x = 0.6, y = 0.5, z = 0.8},
		names = {"Rex", "Biscuit", "Luna", "Marley", "Pepper", "Bruno"},
		sounds = {"*woof*", "*arf arf*", "*boof*", "*yip*"},
		speed = 2.2, -- quick little trot
	},
	cat = {
		label = "cat",
		visual_size = {x = 0.5, y = 0.45, z = 0.7},
		names = {"Mochi", "Whiskers", "Soot", "Pumpkin", "Nala", "Pixel"},
		sounds = {"*meow*", "*purr*", "*mrrp*", "*hisstely-woo*"},
		speed = 1.6, -- graceful stroll
	},
	bird = {
		label = "bird",
		visual_size = {x = 0.35, y = 0.35, z = 0.35},
		names = {"Kiwi", "Skye", "Peaches", "Mango", "Bluebell"},
		sounds = {"*chirp*", "*tweet*", "*cheep cheep*", "*warble*"},
		speed = 1.8, hover = true, -- flutters along slightly airborne
	},
	frog = {
		label = "frog",
		visual_size = {x = 0.4, y = 0.3, z = 0.4},
		names = {"Ribbons", "Mossy", "Puddles", "Croakwell", "Lily"},
		sounds = {"*ribbit*", "*ribbit ribbit*", "*croak*", "*blorp*"},
		speed = 1.2, -- optimistic hops
	},
	snake = {
		label = "snake",
		visual_size = {x = 0.35, y = 0.2, z = 0.9},
		names = {"Noodle", "Slinky", "Cocoa", "Ziggy", "Medina"},
		sounds = {"*hiss*", "*sliiither*", "*sssss*", "*friendly hiss*"},
		speed = 1.4, -- smooth slither
	},
}

local SPECIES_ORDER = {"dog", "cat", "bird", "frog", "snake"}

---Build the LLM system prompt for a pet.
local function pet_system_prompt(species, name)
	return ("You are %s, a talking %s. Speak simply like a cute %s using "
		.. "short animal sounds %s and simple 1-sentence thoughts.")
		:format(name, species, species, ANIMAL_SOUNDS)
end

-- Entity helpers -----------------------------------------------------------

local HISTORY_CAP = 6

---'Name (species)' nametag.
local function pet_nametag(self)
	return ("%s (%s)"):format(self.name, SPECIES[self.species].label)
end

---Serialize everything worth keeping so it survives unload/save cycles.
local function pet_staticdata(self)
	return core.serialize({
		species = self.species,
		name = self.name,
		owner = self.owner,
		history = self.history or {},
	})
end

local function append_history(self, role, text)
	self.history[#self.history + 1] = {role = role, content = text}
	while #self.history > HISTORY_CAP do
		table.remove(self.history, 1)
	end
end

---Step a moving object toward a target with simple per-step motion.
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

---Drop the pet until it rests on a support (or water surface).
local function apply_gravity(self, dtime)
	local obj = self.object
	local pos = obj:get_pos()
	if not pos then return end
	self._vy = (self._vy or 0) + 9.81 * dtime
	local below = core.get_node_or_nil({
		x = math.floor(pos.x), y = math.floor(pos.y) - 1, z = math.floor(pos.z),
	})
	if below and not below.name:find("air") and not below.name:find("fire")
			and not below.name:find("water") then
		self._vy = 0
	end
	if self._vy > 0 then
		obj:move_to({x = pos.x, y = pos.y - self._vy * dtime, z = pos.z}, true)
	end
end

-- Chat formspec ------------------------------------------------------------

---Recent conversation as readable lines for the chat textarea.
local function transcript(self)
	local lines = {}
	for _, msg in ipairs(self.history or {}) do
		lines[#lines + 1] = ((msg.role == "user" and "You") or self.name)
			.. ": " .. tostring(msg.content)
	end
	return table.concat(lines, "\n")
end

local function chat_formspec(self, status_line)
	return ("size[7,5.5]"
		.. "label[0.2,0.2;%s]"):format(core.formspec_escape(pet_nametag(self)))
		.. (status_line and ("label[0.2,0.65;%s]"):format(
			core.formspec_escape(status_line)) or "")
		.. "field_close_on_enter[msg;false]"
		.. "textarea[0.2,1.1;6.6,3.4;;;"
		.. core.formspec_escape(transcript(self)) .. "]"
		.. "field[0.4,5;5.4,0.8;msg;Say;]"
		.. "button[5.9,4.62;1,0.9;send;Speak!]"
end

-- Chat plumbing -------------------------------------------------------------

-- player name -> pet luaentity while a chat formspec is open
local pending_chats = {}

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_pets:chat" then return end
	local name = player:get_player_name()
	if fields.close then
		pending_chats[name] = nil
		return
	end
	local self = pending_chats[name]
	if not self then return end

	local sent_by_button = fields.send
	local sent_by_enter = fields.key_enter or (fields.key_enter_field == "msg")
	if not (sent_by_button or sent_by_enter) then return end

	local text = fields.msg
	if type(text) ~= "string" or text == "" then return end
	append_history(self, "user", text)

	-- Cute offline fallback: the pet just makes its animal sounds.
	if not http_api then
		local sp = SPECIES[self.species]
		local reply = sp.sounds[math.random(1, #sp.sounds)] .. " *wags happily*"
		append_history(self, "assistant", reply)
		core.show_formspec(name, "craftler_pets:chat",
			chat_formspec(self))
		return
	end

	local messages = {{role = "system",
		content = pet_system_prompt(self.species, self.name)}}
	for _, msg in ipairs(self.history) do
		table.insert(messages, msg)
	end
	llm_client:chat("pet_" .. self.name, messages, function(reply, err)
		if pending_chats[name] ~= self then return end -- closed meanwhile
		local status_line
		if reply then
			append_history(self, "assistant", reply)
		else
			local sp = SPECIES[self.species]
			status_line = tostring(err or "the pet is sleepy")
			append_history(self, "assistant",
				sp.sounds[math.random(1, #sp.sounds)])
		end
		core.show_formspec(name, "craftler_pets:chat",
			chat_formspec(self, status_line))
	end)
end)

-- Spawning -------------------------------------------------------------------

local rng = PseudoRandom(os.time())

---Spawn a pet of `species` in front of the player; returns obj + pet table.
local function spawn_pet(player_name, species)
	local player = core.get_player_by_name(player_name)
	if not player then return nil end
	local sp = SPECIES[species]
	if not sp then return nil end
	local pos = player:get_pos()
	if not pos then return nil end
	local dir = player:get_look_horizontal() or 0
	local front = vector.add(pos, vector.multiply({
		x = math.sin(-dir), y = 1, z = math.cos(-dir)
	}, 2))
	front.y = front.y + 1

	local pet = {
		species = species,
		name = sp.names[rng:next(1, #sp.names)],
		owner = player_name,
		history = {},
	}
	local obj = core.add_entity(front, "craftler_pets:pet",
		core.serialize(pet))
	if not obj then return nil end
	if obj.set_yaw then obj:set_yaw(dir) end
	return obj, pet
end

core.register_chatcommand("spawn_pet", {
	description = "Spawn a talking animal companion.",
	params = "<dog|cat|bird|frog|snake>",
	func = function(name, param)
		local species = (param or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if not SPECIES[species] then
			return false, "Usage: /spawn_pet <dog|cat|bird|frog|snake>"
		end
		local obj, pet = spawn_pet(name, species)
		if not obj then
			return false, "Couldn't spawn a pet here."
		end
		return true, ("%s the %s bounds up to you!"):format(pet.name, species)
	end,
})

-- Pet Summon Whistle ---------------------------------------------------------

core.register_craftitem("craftler_pets:pet_whistle", {
	description = "Pet Summon Whistle",
	inventory_image = "pet_collar.png",
	on_use = function(itemstack, user, _pointed)
		if not user or not user.get_player_name then return itemstack end
		local species = SPECIES_ORDER[rng:next(1, #SPECIES_ORDER)]
		local obj, pet = spawn_pet(user:get_player_name(), species)
		if not obj then
			return itemstack
		end
		core.chat_send_player(user:get_player_name(),
			("Your whistle echoes... %s the %s appears!")
			:format(pet.name, species))
		itemstack:take_item(1)
		return itemstack
	end,
})

core.register_craft({
	output = "craftler_pets:pet_whistle",
	recipe = {
		{"", "craftler_core:scrap", ""},
		{"craftler_core:scrap", "craftler_core:wood", "craftler_core:scrap"},
	},
})

-- Entity registration ------------------------------------------------------

core.register_entity("craftler_pets:pet", {
	initial_properties = {
		visual = "cube",
		textures = cube_tex("pet_dog.png"),
		hp_max = 20,
		physical = false, -- gravity handled manually in on_step
		collisionbox = {-0.25, -0.25, -0.25, 0.25, 0.25, 0.25},
		pointable = true,
	},

	on_activate = function(self, staticdata)
		local ok, data = pcall(core.deserialize, staticdata or "")
		if ok and type(data) == "table" then
			self.species = SPECIES[data.species] and data.species or "dog"
			self.name = data.name or "Pet"
			self.owner = data.owner or ""
			self.history = data.history or {}
		else
			self.species, self.name, self.owner, self.history =
				"dog", "Pet", "", {}
		end
		local sp = SPECIES[self.species]
		self.object:set_properties({
			textures = cube_tex("pet_" .. self.species .. ".png"),
			visual_size = sp.visual_size,
			nametag = pet_nametag(self),
		})
	end,

	get_staticdata = function(self)
		return pet_staticdata(self)
	end,

	on_step = function(self, dtime)
		if not self.object then return end
		local pos = self.object:get_pos()
		if not pos then return end
		local sp = SPECIES[self.species]

		apply_gravity(self, dtime)
		pos = self.object:get_pos() or pos

		local owner = self.owner ~= "" and core.get_player_by_name(self.owner)
			or nil
		if owner then
			local opos = owner:get_pos()
			if opos then
				local dist = vector.distance(pos, opos)
				if dist > 3 then
					-- Follow the owner; birds flutter in with a little hover.
					local target_y = opos.y + (sp.hover and 0.6 or 0)
					step_towards(self, {x = opos.x, y = pos.y, z = opos.z},
						sp.speed, dtime)
					if sp.hover then
						self.object:move_to({
							x = pos.x,
							y = math.max(pos.y, target_y - 0.5),
							z = pos.z,
						}, true)
					end
				elseif dist > 1.5 and not sp.hover then
					step_towards(self, opos, sp.speed * 0.6, dtime)
				end
			end
		else
			-- Owner offline or nowhere nearby: wander gently on the spot.
			if not self._wander_pos
					or vector.distance(pos, self._wander_pos) < 0.5 then
				self._wander_pos = {
					x = pos.x + math.random(-6, 6), y = pos.y,
					z = pos.z + math.random(-6, 6),
				}
			end
			self._wander_t = (self._wander_t or 5) - dtime
			if self._wander_t <= 0 then
				self._wander_pos = nil -- re-pick a new spot lazily next step
				self._wander_t = math.random(4, 10)
			end
			step_towards(self, self._wander_pos, sp.speed * 0.4, dtime)
		end
	end,

	on_rightclick = function(self, clicker)
		if not clicker or not clicker.get_player_name then return end
		local name = clicker:get_player_name()
		pending_chats[name] = self
		core.show_formspec(name, "craftler_pets:chat",
			chat_formspec(self))
	end,
})