-- craftler_structures/hacking.lua — M44: Terminal Hacking & Field Radio
-- (Fallout). Interactive Vault-Terminal word-lock mini-game: right-click any
-- Salvaged Console Terminal to open a formspec of 4 candidate 5-letter
-- passwords; exact letter-position matches are reported as "likeness" hints,
-- and a Tech >= 3 character can one-click bypass the lock entirely.

craftler_structures = rawget(_G, "craftler_structures") or {}

-- The four Vault candidate passwords shown on every terminal.
local WORDS = {"RELIC", "VAULT", "SPARK", "RUNES"}
local MAX_GUESSES = 3       -- wrong guesses before the terminal locks out
local LOCKOUT_S = 120       -- lockout duration after exhausting guesses
local HACK_XP = 45          -- reward XP on a successful hack
local HACK_SCRAP = 4        -- reward scrap on a successful hack
local TRAP_RADIUS = 12      -- disable shock/dart traps within this range

local function now_s()
	return core.get_us_time() / 1e6
end

-- Per-player terminal session tracking (which console each player last used).
local open_terminals = {}

core.register_on_leaveplayer(function(player)
	open_terminals[player:get_player_name()] = nil
end)

---Fallout-style "likeness" readout: for each letter slot, show the secret's
---letter when it matches the guess position, else "?". E.g. "R?L?S".
local function likeness(secret, guess)
	local out = {}
	for i = 1, 5 do
		out[i] = (secret:sub(i, i) == guess:sub(i, i)) and secret:sub(i, i) or "?"
	end
	return table.concat(out)
end

---Disable every shock/dart trap within TRAP_RADIUS blocks of `pos`.
---Returns the number of traps disabled.
local function disable_nearby_traps(pos)
	local count = 0
	if not core.find_nodes_in_area then return count end
	local minp = {x = pos.x - TRAP_RADIUS, y = pos.y - TRAP_RADIUS,
		z = pos.z - TRAP_RADIUS}
	local maxp = {x = pos.x + TRAP_RADIUS, y = pos.y + TRAP_RADIUS,
		z = pos.z + TRAP_RADIUS}
	local found = core.find_nodes_in_area(minp, maxp, {
		"craftler_structures:shock_trap",
		"craftler_structures:dart_trap",
	}) or {}
	for _, trap_pos in ipairs(found) do
		core.swap_node(trap_pos, {name = "air"})
		count = count + 1
	end
	return count
end

---Shared unlock path: mark the terminal hacked, disarm nearby traps, reveal a
---Chronicle secret, and pay out XP + scrap. Returns (true, reward_msg).
local function unlock_terminal(pos, player, how)
	local name = player:get_player_name()
	local meta = core.get_meta(pos)
	meta:set_string("hacked", "1")

	local traps = disable_nearby_traps(pos)
	if traps > 0 then
		core.chat_send_player(name, ("Hack surge disarmed %d nearby trap%s!")
			:format(traps, traps == 1 and "" or "s"))
	end

	-- Reveal one Chronicle secret from craftler_lore when it is loaded.
	local secret_line = ""
	if craftler_lore and craftler_lore.get_world then
		local ok, world = pcall(craftler_lore.get_world)
		if ok and type(world) == "table" and world.secrets
				and #world.secrets > 0 then
			local sec = world.secrets[math.random(#world.secrets)]
			secret_line = (" Chronicle decrypt: \"%s\" — last seen at the %s.")
				:format(sec.secret, sec.site)
		end
	end

	local inv = player:get_inventory()
	if inv and HACK_SCRAP > 0 then
		inv:add_item("main", "craftler_core:scrap " .. tostring(HACK_SCRAP))
	end
	if craftler_rpg and craftler_rpg.add_xp then
		craftler_rpg.add_xp(name, HACK_XP)
	end

	local msg = ("[Terminal %s] ACCESS GRANTED — +%d XP, +%d scrap.%s")
		:format(how, HACK_XP, HACK_SCRAP, secret_line)
	core.chat_send_player(name, msg)
	return true, msg
end

---Attempt to hack the terminal at `pos` by guessing one of the candidate
---Vault passwords. Returns (true, reward_msg) on unlock or (false, hint).
function craftler_structures.hack_terminal(pos, player, guess)
	if not pos or not player then return false, "No terminal or player." end
	guess = tostring(guess or ""):gsub("%s", ""):upper()

	local meta = core.get_meta(pos)
	if meta:get_string("hacked") == "1" then
		return false, "This terminal has already been cracked."
	end

	local locked_until = meta:get_int("hack_lock_until")
	if locked_until > 0 and now_s() < locked_until then
		return false, ("Terminal lockout — retry in %ds.")
			:format(math.ceil(locked_until - now_s()))
	end

	local valid = false
	for _, w in ipairs(WORDS) do
		if guess == w then valid = true break end
	end
	if not valid then
		return false, "Unknown password — pick one of the listed words."
	end

	-- Lazily assign this terminal's secret password (persisted in node meta).
	local secret = meta:get_string("hack_secret")
	if secret == "" or #secret ~= 5 then
		secret = WORDS[math.random(#WORDS)]
		meta:set_string("hack_secret", secret)
	end

	if guess == secret then
		return unlock_terminal(pos, player, "word-lock: " .. guess)
	end

	local guesses = meta:get_int("hack_guesses") + 1
	meta:set_int("hack_guesses", guesses)
	if guesses >= MAX_GUESSES then
		meta:set_int("hack_lock_until", math.floor(now_s() + LOCKOUT_S))
		meta:set_int("hack_guesses", 0)
		core.chat_send_player(player:get_player_name(),
			("Wrong password %d times — the terminal locks out for %ds!")
			:format(MAX_GUESSES, LOCKOUT_S))
		return false, ("Likeness %s — lockout! Retry in %ds.")
			:format(likeness(secret, guess), LOCKOUT_S)
	end

	core.chat_send_player(player:get_player_name(),
		("Access denied (%d/%d attempts). Likeness: %s")
		:format(guesses, MAX_GUESSES, likeness(secret, guess)))
	return false, ("Likeness %s — access denied (%d/%d).")
		:format(likeness(secret, guess), guesses, MAX_GUESSES)
end

---One-click Tech bypass: characters with Tech >= 3 crack the lock instantly.
function craftler_structures.bypass_terminal(pos, player)
	if not pos or not player then return false, "No terminal or player." end
	local meta = core.get_meta(pos)
	if meta:get_string("hacked") == "1" then
		return false, "This terminal has already been cracked."
	end
	local tech = 0
	if craftler_rpg and craftler_rpg.get_stats then
		tech = (craftler_rpg.get_stats(player).tech or 0)
	end
	if tech < 3 then
		return false, ("Tech %d — you need Tech >= 3 to bypass this lock.")
			:format(tech)
	end
	return unlock_terminal(pos, player, "Tech Bypass")
end

-- Formspec & node wiring ------------------------------------------------------

---Open the Fallout-style terminal hacking formspec for `player`.
function craftler_structures.open_terminal(pos, player)
	if not pos or not player then return end
	local name = player:get_player_name()
	open_terminals[name] = pos

	local meta = core.get_meta(pos)
	local status
	if meta:get_string("hacked") == "1" then
		status = "STATUS: ONLINE — terminal already cracked."
	else
		local guesses = meta:get_int("hack_guesses")
		status = ("STATUS: LOCKED — guess %d of %d."):format(
			guesses + 1, MAX_GUESSES)
	end

	local fs = "formspec_version[3]"
		.. "size[8.4,6.2]"
		.. "style_type[label,textcolor=#7CFC00]"
		.. ("label[0.4,0.3;VAULT-TEC TERMINAL — %s]"):format(status)
		.. "label[0.4,1.0;ENTER PASSWORD (click a candidate):]"

	local y = 1.7
	for idx, word in ipairs(WORDS) do
		fs = fs .. ("button[0.4,%.2f;2.2,0.9;hack_%s;%s]")
			:format(y, word, word)
		if idx % 2 == 0 then y = y + 1.0 end
	end

	local tech = 0
	if craftler_rpg and craftler_rpg.get_stats then
		tech = (craftler_rpg.get_stats(player).tech or 0)
	end
	local bypass_label = (tech >= 3) and "Tech Bypass (Tech >= 3)"
		or ("Tech Bypass — needs Tech 3 (you: %d)"):format(tech)
	fs = fs
		.. ("button[5.4,1.7;2.6,0.9;bypass;%s]"):format(bypass_label)
		.. "button[5.4,2.8,2.6,0.9;close;Close Terminal]"

	core.show_formspec(name, "craftler_structures:terminal", fs)
end

-- Route terminal formspec events back into the hack/bypass APIs.
core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_structures:terminal" then return end
	local pos = open_terminals[player:get_player_name()]
	if not pos then return true end
	for word in pairs(fields or {}) do
		local guess = word:match("^hack_(.+)$")
		if guess then
			craftler_structures.hack_terminal(pos, player, guess)
			return true
		end
	end
	if fields.bypass then
		craftler_structures.bypass_terminal(pos, player)
		return true
	end
end)

-- Wire the interactive right-click onto the existing console node.
local function wire_console()
	local handler = function(pos, _node, clicker)
		craftler_structures.open_terminal(pos, clicker)
	end
	if core.override_item then
		core.override_item("craftler_structures:console",
			{on_rightclick = handler})
	elseif core.registered_nodes
		and core.registered_nodes["craftler_structures:console"] then
		local def = core.registered_nodes["craftler_structures:console"]
		def.on_rightclick = handler -- luacheck: ignore 122
	end
end
wire_console()

core.log("action", "craftler_structures: terminal hacking loaded (M44)")