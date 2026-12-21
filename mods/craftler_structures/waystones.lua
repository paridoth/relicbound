-- waystones.lua — M52: Waystone Fast-Travel Network.
-- Craftable craftler_structures:waystone nodes register themselves in mod
-- storage; right-clicking one opens a zero-typing formspec listing the
-- Sanctuary Estate plus every registered Waystone as a 1-click destination,
-- with an inline Rename field.

local storage = core.get_mod_storage()

-- In-memory fallback so unit tests (and any headless harness without mod
-- storage) still get clean persistence semantics.
if type(storage) ~= "table" or not storage.get_string
		or not storage.set_string then
	local mem = {}
	storage = {
		get_string = function(_, k) return mem[k] end,
		set_string = function(_, k, v) mem[k] = v end,
	}
end

local STORE_KEY = "waystones"

-- Stable id for a position: "x,y,z" of the floored, centered coords.
local function pos_id(pos)
	return ("%d,%d,%d"):format(
		math.floor((pos.x or 0) + 0.5),
		math.floor((pos.y or 0) + 0.5),
		math.floor((pos.z or 0) + 0.5))
end

-- Load the persisted waystone list (always returns an array table).
local function load_list()
	local raw = storage:get_string(STORE_KEY)
	local list = raw and raw ~= "" and core.deserialize(raw) or nil
	if type(list) ~= "table" then list = {} end
	return list
end

local function save_list(list)
	storage:set_string(STORE_KEY, core.serialize(list))
end

-- Public API -----------------------------------------------------------------

--- Create or update the waystone at `pos`, labeled `label`. Returns entry.
function craftler_structures.register_waystone(pos, label)
	if type(pos) ~= "table" then return nil end
	local id = pos_id(pos)
	local list = load_list()
	local name = label and #label > 0 and label
		or ("Waystone (%d,%d)"):format(
			math.floor((pos.x or 0) + 0.5), math.floor((pos.z or 0) + 0.5))
	for _, entry in ipairs(list) do
		if entry.id == id then
			entry.name = name
			save_list(list)
			return entry
		end
	end
	local entry = {
		id = id,
		name = name,
		pos = {
			x = math.floor((pos.x or 0) + 0.5),
			y = math.floor((pos.y or 0) + 0.5),
			z = math.floor((pos.z or 0) + 0.5),
		},
	}
	list[#list + 1] = entry
	save_list(list)
	return entry
end

--- Unregister the waystone at `pos` (called from after_dig_node).
function craftler_structures.remove_waystone(pos)
	if type(pos) ~= "table" then return end
	local id = pos_id(pos)
	local list, changed = load_list(), false
	for i, entry in ipairs(list) do
		if entry.id == id then
			table.remove(list, i)
			changed = true
			break
		end
	end
	if changed then save_list(list) end
end

--- Ordered array of {id, name, pos} entries.
function craftler_structures.list_waystones()
	return load_list()
end

--- Teleport `player` (object or player name) to a waystone — or to the
--- Sanctuary Estate when waystone_id == "sanctuary". Returns ok, message.
function craftler_structures.travel_to_waystone(player, waystone_id)
	if type(player) == "string" then
		player = core.get_player_by_name(player)
	end
	if not player or not player.move_to then
		return false, "No player to travel."
	end

	local target, label
	if waystone_id == "sanctuary" then
		label = "Sanctuary Estate"
		local spos = craftler_core.get_sanctuary_pos
			and craftler_core.get_sanctuary_pos()
		if spos then
			target = {x = spos.x, y = spos.y + 1, z = spos.z}
		end
	else
		for _, entry in ipairs(load_list()) do
			if entry.id == tostring(waystone_id) then
				label = entry.name
				target = {x = entry.pos.x, y = entry.pos.y + 1,
					z = entry.pos.z}
				break
			end
		end
	end

	if not target then
		return false, "That waystone is no longer attuned."
	end
	player:move_to(target)
	return true, ("The waystone flares — welcome to %s.")
		:format(label or "the destination")
end

-- Waystone UI ------------------------------------------------------------------

local FORMNAME = "craftler_structures:waystone_ui"

--- Open the fast-travel formspec for the waystone at `pos`: a Rename field
--- plus one-click destination buttons. Zero typing to travel.
function craftler_structures.open_waystone_ui(pos, player)
	if not player or not player.get_player_name then return end
	local name = player:get_player_name()

	-- Remember which waystone this UI belongs to (for the rename field).
	local self_entry
	for _, entry in ipairs(load_list()) do
		if entry.id == pos_id(pos) then self_entry = entry break end
	end
	if player.get_meta then
		player:get_meta():set_string("craftler_waystone_ui_pos",
			self_entry and self_entry.id or "")
	end

	local fs = ("formspec_version[4]size[6.5,%.2f]")
		:format(3.1 + 0.85 * (#craftler_structures.list_waystones() + 2))
		.. "label[0.4,0.3;Waystone Fast-Travel Network]"

	-- Rename (the only text field — travel itself needs zero typing).
	local current = self_entry and self_entry.name or ("Waystone (%d,%d)")
		:format(math.floor(pos.x + 0.5), math.floor(pos.z + 0.5))
	fs = fs .. "field[0.4,0.9;4.2,0.8;rename_field;;"
		.. core.formspec_escape(current) .. "]"
		.. "button[4.8,0.7;1.3,0.9;do_rename;Rename]"

	-- Destination buttons: Sanctuary Estate first, then every waystone.
	local y = 1.8
	fs = fs .. ("button[0.4,%.2f;5.7,0.8;goto_sanctuary;Sanctuary Estate]")
		:format(y)
	y = y + 0.85
	for _, entry in ipairs(craftler_structures.list_waystones()) do
		if entry.id ~= pos_id(pos) then
			local safe_id = (entry.id:gsub(",", "_"))
			fs = fs .. ("button[0.4,%.2f;5.7,0.8;goto_%s;%s]")
				:format(y, safe_id, core.formspec_escape(entry.name))
			y = y + 0.85
		end
	end

	core.show_formspec(name, FORMNAME, fs)
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= FORMNAME then return false end
	local name = player:get_player_name()
	local stored_id = player:get_meta():get_string("craftler_waystone_ui_pos")

	-- Rename field submit.
	if fields.do_rename then
		local newname = (fields.rename_field or ""):gsub("^%s+", "")
			:gsub("%s+$", "")
		if #newname == 0 then
			core.chat_send_player(name, "Give the waystone a name first!")
			return true
		end
		if stored_id ~= nil and stored_id ~= "" then
			local list = load_list()
			for _, entry in ipairs(list) do
				if entry.id == stored_id then entry.name = newname end
			end
			save_list(list)
			core.chat_send_player(name,
				("Waystone renamed to \13\10%s!"):format(newname))
		end
		return true
	end

	-- 1-click travel buttons.
	for key in pairs(fields) do
		local dest = tostring(key):match("^goto_(.+)$")
		if dest then
			local id = dest:gsub("_", ",")
			local ok, msg = craftler_structures.travel_to_waystone(player, id)
			core.chat_send_player(name, msg or (ok and "" or "Travel failed."))
			core.close_formspec(name, FORMNAME)
			return true
		end
	end
	return false
end)

-- Node ------------------------------------------------------------------------

core.register_node("craftler_structures:waystone", {
	description = "Waystone — Right-Click to Fast-Travel",
	tiles = {"craftler_rune_pillar.png"},
	light_source = 9,
	paramtype = "light",
	sunlight_propagates = true,
	drop = "craftler_structures:waystone",
	groups = {cracky = 2, stone = 1, oddly_breakable_by_hand = 1},
	after_place_node = function(pos)
		craftler_structures.register_waystone(pos)
	end,
	after_dig_node = function(pos)
		craftler_structures.remove_waystone(pos)
	end,
	on_rightclick = function(pos, _node, clicker)
		if not clicker or not clicker:is_player() then return end
		craftler_structures.open_waystone_ui(pos, clicker)
	end,
})

core.register_craft({
	output = "craftler_structures:waystone",
	recipe = {
		{"", "craftler_core:stone", ""},
		{"craftler_core:stone", "craftler_structures:glow_core",
			"craftler_core:stone"},
		{"", "craftler_core:stone", ""},
	},
})