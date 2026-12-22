-- craftler_core/quickmenu.lua — Zero-typing Z quick-action menu (M39.5).
-- Pressing the zoom key (default: Z) opens a 3-column formspec of one-click
-- buttons that dispatch to the real underlying chat commands / mod APIs, so
-- combat and common features never require typing a /command.

local function button_row(x, y, btn, label)
	return ("button[%.2f,%.2f;3.30,0.85;%s;%s]"):format(x, y, btn, label)
end

local QUICKMENU_FORMSPEC = (
	"formspec_version[3]"
	.. "size[11.1,8.4]"
	.. "label[0.4,0.3;Combat Skills]"
	.. button_row(0.4, 0.8, "btn_slam", "Cast Slam")
	.. button_row(0.4, 1.8, "btn_emp", "Cast EMP")
	.. button_row(0.4, 2.8, "btn_nova", "Cast Nova")
	.. button_row(0.4, 3.8, "btn_cycle", "Cycle Active Skill")
	.. "label[4.0,0.3;Explore & Gear]"
	.. button_row(4.0, 0.8, "btn_recall", "Recall Home")
	.. button_row(4.0, 1.8, "btn_frontier", "Warp to Wilds")
	.. button_row(4.0, 2.8, "btn_stash", "Auto-Stash")
	.. button_row(4.0, 3.8, "btn_nv", "Night Vision")
	.. button_row(4.0, 4.8, "btn_forge", "Relic Forge")
	.. button_row(4.0, 5.8, "btn_socket", "Socket Rune")
	.. button_row(4.0, 6.8, "btn_dim", "Dimensions")
	.. "label[7.6,0.3;Sanctuary & Co-op]"
	.. button_row(7.6, 0.8, "btn_ghost", "Ghost Mode")
	.. button_row(7.6, 1.8, "btn_wardrobe", "Wardrobe")
	.. button_row(7.6, 2.8, "btn_wings", "Mansion Wings")
	.. button_row(7.6, 3.8, "btn_pet", "Summon Pet")
	.. button_row(7.6, 4.8, "btn_obby", "Sky Obby")
)

---Run a chat command safely; returns (ok, message). Never errors when the
---command or its owning mod is absent.
local function run_command(name, cmd, param)
	local registry = core.registered_chatcommands
	local def = registry and registry[cmd]
	if not def or type(def.func) ~= "function" then
		return false, ("/%s is not available here."):format(cmd)
	end
	local ok, result_ok, msg = pcall(def.func, name, param or "")
	if not ok then
		return false, ("The /%s action fizzled. Try again."):format(cmd)
	end
	if type(msg) ~= "string" or msg == "" then
		msg = result_ok and ("/%s done."):format(cmd)
			or ("/%s failed — try typing it for details."):format(cmd)
	end
	return result_ok and true or false, msg
end

---Button -> {cmd, param} dispatch table (order = evaluation order).
local BUTTON_COMMANDS = {
	{btn = "btn_slam",     cmd = "skill",         param = "slam"},
	{btn = "btn_emp",      cmd = "skill",         param = "emp"},
	{btn = "btn_nova",     cmd = "skill",         param = "nova"},
	{btn = "btn_cycle",    cmd = "__cycle__",     param = ""},
	{btn = "btn_recall",   cmd = "recall",        param = ""},
	-- M55: direct API dispatch (no chat command) to warp_to_frontier.
	{btn = "btn_frontier", cmd = "__frontier__",  param = ""},
	{btn = "btn_stash",    cmd = "stash",         param = ""},
	{btn = "btn_nv",       cmd = "nv",            param = ""},
	{btn = "btn_forge",    cmd = "forge",         param = ""},
	{btn = "btn_socket",   cmd = "socket",        param = ""},
	{btn = "btn_dim",      cmd = "dim",           param = ""},
	{btn = "btn_ghost",    cmd = "ghost",         param = ""},
	{btn = "btn_wardrobe", cmd = "wardrobe",      param = ""},
	{btn = "btn_wings",    cmd = "mansion_build", param = "help"},
	{btn = "btn_pet",      cmd = "spawn_pet",     param = ""},
	{btn = "btn_obby",     cmd = "spawn_obby",    param = ""},
	{btn = "btn_radio",    cmd = "radio",         param = ""},
}

---Open the Z quick-action menu for a player.
function craftler_core.open_quickmenu(player)
	if not player or type(player.get_player_name) ~= "function" then return end
	core.show_formspec(player:get_player_name(),
		"craftler_core:quickmenu", QUICKMENU_FORMSPEC)
end

---Dispatch quickmenu button clicks; each action is guarded so a missing mod
---or command can never break the handler.
function craftler_core.handle_quickmenu_fields(player, fields)
	if not player or type(player.get_player_name) ~= "function" then return end
	if type(fields) ~= "table" then return end
	local name = player:get_player_name()
	for _, entry in ipairs(BUTTON_COMMANDS) do
		if fields[entry.btn] ~= nil then
			local msg
			if entry.btn == "btn_cycle" then
				local id = (craftler_rpg
					and type(craftler_rpg.cycle_active_skill) == "function")
					and craftler_rpg.cycle_active_skill(player)
				if id then
					msg = ("Active skill: %s — cast it with Skill Focus!")
						:format(id)
				else
					msg = "Skill cycling is unavailable."
				end
			elseif entry.btn == "btn_frontier" then
				-- M55: one-click Frontier warp straight into the API.
				if craftler_structures
					and type(craftler_structures.warp_to_frontier) == "function"
					and craftler_structures.warp_to_frontier(player) then
					msg = nil -- warp_to_frontier already messaged the player.
				else
					msg = "The Frontier Barrier is silent right now."
				end
			else
				_, msg = run_command(name, entry.cmd, entry.param)
			end
			if msg then core.chat_send_player(name, msg) end
		end
	end
end

-- Formspec plumbing: route craftler_core:quickmenu form events to the
-- dispatcher above.
core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_core:quickmenu" then return end
	craftler_core.handle_quickmenu_fields(player, fields)
	return true
end)

-- One-key access: pressing Z (the zoom key) pops the menu open on a rising
-- edge, so holding Z doesn't spam formspecs.
local prev_zoom = {}

core.register_globalstep(function(_dtime)
	for _, player in ipairs(core.get_connected_players()) do
		local name = player:get_player_name()
		local ctrl = (player.get_player_control and player:get_player_control()) or {}
		local zoomed = ctrl.zoom and true or false
		if zoomed and not prev_zoom[name] then
			craftler_core.open_quickmenu(player)
		end
		prev_zoom[name] = zoomed
	end
end)

core.register_on_leaveplayer(function(player)
	prev_zoom[player:get_player_name()] = nil
end)