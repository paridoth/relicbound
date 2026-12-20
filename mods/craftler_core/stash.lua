-- stash.lua — Sanctuary Auto-Stash Vault: a per-player, restart-proof storage
-- vault with categorized browsing, one-click loot dumping, and inventory tidying.

local STASH_SIZE = 48
local META_KEY = "stash_data"

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

local function has_custom_meta(stack)
	if stack.get_wear and stack:get_wear() > 0 then return true end
	if stack.get_meta then
		local m = stack:get_meta()
		if m and m.to_table then
			local t = m:to_table()
			if t and t.fields and next(t.fields) ~= nil then return true end
		end
	end
	return false
end

-- Live detached inventories for the current session (name -> InvRef).
local live_stashes = {}

-- ---------------------------------------------------------------------------
-- Persistence: stash contents are serialized into the player's meta so they
-- survive restarts even while the detached inventory is only in memory.
-- ---------------------------------------------------------------------------

local function stash_inv_name(name)
	return "craftler_stash_" .. name
end

local function save_stash(name)
	local inv = live_stashes[stash_inv_name(name)]
	if not inv then return end
	local player = core.get_player_by_name(name)
	if not player then return end
	local stacks = {}
	for i = 1, STASH_SIZE do
		stacks[#stacks + 1] = inv:get_stack("main", i):to_string()
	end
	player:get_meta():set_string(META_KEY, core.serialize(stacks))
end

local function load_stash(name)
	local player = core.get_player_by_name(name)
	if not player then return end
	local key = stash_inv_name(name)
	if live_stashes[key] then return end
	local inv = core.create_detached_inventory(key, {
		allow_take = function() return 0 end, -- taken via UI code, not drag
	}, name)
	if inv.set_size then inv:set_size("main", STASH_SIZE) end
	live_stashes[key] = inv
	local raw = player:get_meta():get_string(META_KEY) or ""
	if raw ~= "" then
		local ok, stacks = pcall(core.deserialize, raw)
		if ok and type(stacks) == "table" then
			for i = 1, math.min(STASH_SIZE, #stacks) do
				if type(stacks[i]) == "string" and stacks[i] ~= "" then
					inv:set_stack("main", i, make_stack(stacks[i]))
				end
			end
		end
	end
end

-- Stack `stack` into the vault of player `name`. Returns leftover ItemStack
-- (empty when everything fit).
local function stash_add_to(name, stack)
	local key = stash_inv_name(name)
	if not live_stashes[key] then return stack end
	-- First: top up existing matching plain stacks.
	if not has_custom_meta(stack) then
		for i = 1, STASH_SIZE do
			local existing = live_stashes[key]:get_stack("main", i)
			if not existing:is_empty() and existing:get_name() == stack:get_name()
					and not has_custom_meta(existing)
					and existing:get_count() < existing:get_stack_max() then
				local free = existing:get_stack_max() - existing:get_count()
				local move = math.min(free, stack:get_count())
				if move > 0 then
					existing:set_count(existing:get_count() + move)
					live_stashes[key]:set_stack("main", i, existing)
					stack:take_item(move)
					if stack:is_empty() then
						save_stash(name)
						return make_stack("")
					end
				end
			end
		end
	end
	-- Then: drop into the first free slot.
	for i = 1, STASH_SIZE do
		if live_stashes[key]:get_stack("main", i):is_empty() then
			live_stashes[key]:set_stack("main", i, stack)
			save_stash(name)
			return make_stack("")
		end
	end
	return stack -- vault full
end

-- ---------------------------------------------------------------------------
-- Categorization for the UI filter tabs.
-- ---------------------------------------------------------------------------

local function classify(name)
	local n = tostring(name):lower()
	if n:find("book", 1, true) or n:find("relic_token", 1, true)
			or n:match("_key$") then
		return "Relics"
	end
	if n:find("homestead", 1, true) or n:find("pets", 1, true)
			or n:find("ranch", 1, true) then
		return "Homestead"
	end
	if n:find("craftler_rpg:", 1, true) or n:find("craftler_travel:", 1, true)
			or n:find("_pick") or n:find("_axe") or n:find("_sword")
			or n:find("armor") or n:find("tool", 1, true) then
		return "Gear"
	end
	if n:find("scrap", 1, true) or n:find("stone", 1, true)
			or n:find("wood", 1, true) or n:find("concrete", 1, true) then
		return "Materials"
	end
	return nil -- Other (shown under the "All" tab only)
end

local TABS = {"All", "Gear", "Materials", "Homestead", "Relics"}

-- ---------------------------------------------------------------------------
-- UI form rendering & state.
-- ---------------------------------------------------------------------------

local views = {} -- player name -> {tab = "All"}

local function stash_formspec(name)
	local view = views[name] or {tab = "All"}
	views[name] = view
	local inv = live_stashes[stash_inv_name(name)]

	-- Display only the slots matching the active filter tab; remember the
	-- list-row -> stash-slot mapping so Take buttons can find them.
	local lines = {}
	view.rows = {}
	if inv then
		for i = 1, STASH_SIZE do
			local stack = inv:get_stack("main", i)
			if not stack:is_empty()
					and (view.tab == "All" or classify(stack:get_name()) == view.tab) then
				view.rows[#view.rows + 1] = i
				local meta_desc = stack.get_meta and stack:get_meta():get_string("description") or ""
				local item = core.registered_items[stack:get_name()]
				local label = (meta_desc ~= "" and meta_desc:match("^([^\n]+)"))
					or (item and item.description) or stack:get_name()
				lines[#lines + 1] = core.formspec_escape(("%s  x%d"):format(label, stack:get_count()))
			end
		end
	end
	local sel = math.min(math.max(1, view.selected or 1), math.max(1, #lines))
	view.selected = sel

	local fs = "formspec_version[3]size[8,9.2]"
		.. "label[0.4,0.3;Sanctuary Auto-Stash Vault — " .. core.formspec_escape(view.tab) .. "]"
	local x = 0.4
	for _, tab in ipairs(TABS) do
		fs = fs .. ("button[%.2f,0.55;1.35,0.7;tab_%s;%s]"):format(
			x, tab:lower(), core.formspec_escape(tab))
		x = x + 1.45
	end
	local joined = table.concat(lines, ",")
	fs = fs .. ("textlist[0.4,1.45;7.2,5.5;stash_list;%s;%d]"):format(joined, sel)
		.. "button[0.4,7.25;2.2,0.8;take_one;Take 1]"
		.. "button[2.8,7.25;2.4,0.8;take_stack;Take Stack]"
		.. "button[5.4,7.25;2.2,0.8;autostash;Auto-Stash Loot]"
		.. "button[0.4,8.25;2.6,0.7;sort_inv;Sort Inventory]"
		.. "label[3.2,8.6;Select an item above, or dump/tidy below.]"
	return fs
end

local function open_stash(name)
	load_stash(name)
	views[name] = views[name] or {tab = "All"}
	core.show_formspec(name, "craftler_core:stash_ui", stash_formspec(name))
end

-- ---------------------------------------------------------------------------
-- Actions.
-- ---------------------------------------------------------------------------

local function parse_row(raw, fallback)
	if type(raw) == "number" then return raw end
	if type(raw) == "string" then
		if core.explode_textlist_event then
			local ev = core.explode_textlist_event(raw)
			if ev and (ev.type == "CHG" or ev.type == "DCL") and ev.index then
				return ev.index, ev.type == "DCL"
			end
		end
		local idx = tonumber(raw:match("(%d+)$"))
		if idx then return idx, raw:sub(1, 4) == "DCL:" end
	end
	return fallback
end

local function take_from_vault(player, count_fn)
	local name = player:get_player_name()
	return function(fields)
		local view = views[name]
		if not view then return end
		local row = parse_row(fields.stash_list, view.selected or 1)
		if not row or row < 1 then return end
		local slot = view.rows and view.rows[row]
		if not slot then return end
		local inv = live_stashes[stash_inv_name(name)]
		if not inv then return end
		local stack = inv:get_stack("main", slot)
		if stack:is_empty() then return end
		local taken = stack:take_item(count_fn(stack))
		if not taken or taken:is_empty() then return end
		inv:set_stack("main", slot, stack)
		local player_inv = player:get_inventory()
		if player_inv and player_inv:room_for_item("main", taken) then
			player_inv:add_item("main", taken)
		else
			stash_add_to(name, taken) -- vault overflow stays in the vault
		end
		save_stash(name)
		core.show_formspec(name, "craftler_core:stash_ui", stash_formspec(name))
	end
end

-- Move all non-hotbar loot (slots 9..32), except books/wayfinder/rift_tuner,
-- into the vault with automatic stacking.
local function auto_stash(player)
	local name = player:get_player_name()
	load_stash(name)
	local inv = player:get_inventory()
	if not inv then return end
	local main_size = inv:get_size("main")
	local moved, kept = 0, {}
	for slot = 9, math.min(32, main_size) do
		local stack = inv:get_stack("main", slot)
		if not stack:is_empty() then
			local itemname = stack:get_name():lower()
			local protected = itemname:find("book", 1, true)
				or itemname:find("wayfinder", 1, true)
				or itemname:find("rift_tuner", 1, true)
			if not protected then
				local leftover = stash_add_to(name, stack)
				if leftover:is_empty() then
					inv:set_stack("main", slot, make_stack(""))
					moved = moved + 1
				else
					stack = leftover -- keep whatever didn't fit
					kept[#kept + 1] = {slot, stack}
				end
			end
		end
	end
	for _, entry in ipairs(kept) do
		inv:set_stack("main", entry[1], entry[2])
	end
	core.chat_send_player(name, ("Auto-Stash moved %d stack(s) into your vault!")
		:format(moved))
	core.show_formspec(name, "craftler_core:stash_ui", stash_formspec(name))
end

-- Consolidate duplicate plain stacks and sort the non-hotbar or full inventory neatly.
local function sort_inventory(player)
	local inv = player:get_inventory()
	if not inv then return end
	local size = inv:get_size("main")
	local plain_counts, plain_max, specials, names = {}, {}, {}, {}
	for slot = 1, size do
		local stack = inv:get_stack("main", slot)
		if not stack:is_empty() then
			local n = stack:get_name()
			if has_custom_meta(stack) or stack:get_stack_max() <= 1 then
				specials[#specials + 1] = stack
			else
				if not plain_counts[n] then
					plain_counts[n] = 0
					plain_max[n] = math.max(1, stack:get_stack_max())
					names[#names + 1] = n
				end
				plain_counts[n] = plain_counts[n] + stack:get_count()
			end
		end
	end
	table.sort(specials, function(a, b) return a:get_name() < b:get_name() end)
	table.sort(names)
	local out = {}
	for _, st in ipairs(specials) do
		out[#out + 1] = st
	end
	for _, n in ipairs(names) do
		local rem = plain_counts[n]
		local mx = plain_max[n]
		while rem > 0 do
			local take = math.min(rem, mx)
			local st = make_stack(n)
			st:set_count(take)
			out[#out + 1] = st
			rem = rem - take
		end
	end
	for slot = 1, size do
		if out[slot] then
			inv:set_stack("main", slot, out[slot])
		else
			inv:set_stack("main", slot, make_stack(""))
		end
	end
	core.chat_send_player(player:get_player_name(),
		"Inventory consolidated and sorted — tidy as a relic!")
end

-- ---------------------------------------------------------------------------
-- Hooks & node.
-- ---------------------------------------------------------------------------

core.register_on_joinplayer(function(player)
	load_stash(player:get_player_name())
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	save_stash(name)
	live_stashes[stash_inv_name(name)] = nil
end)

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_core:stash_ui" then return end
	local name = player:get_player_name()
	views[name] = views[name] or {tab = "All", selected = 1}
	if fields.stash_list then
		local idx, dcl = parse_row(fields.stash_list, views[name].selected)
		if idx then views[name].selected = idx end
		if dcl then
			take_from_vault(player, function(stack) return stack:get_count() end)(fields)
			return
		end
	end
	for _, tab in ipairs(TABS) do
		if fields["tab_" .. tab:lower()] then
			views[name].tab = tab
			views[name].selected = 1
			core.show_formspec(name, "craftler_core:stash_ui", stash_formspec(name))
			return
		end
	end
	if fields.take_one then
		take_from_vault(player, function() return 1 end)(fields)
		return
	end
	if fields.take_stack then
		take_from_vault(player, function(stack)
			return stack:get_count()
		end)(fields)
		return
	end
	if fields.autostash then
		auto_stash(player)
		return
	end
	if fields.sort_inv then
		sort_inventory(player)
		return
	end
end)

core.register_node("craftler_core:stash_vault", {
	description = "Sanctuary Auto-Stash Vault",
	tiles = {"craftler_stash_vault.png"},
	light_source = 5,
	groups = {cracky = 2, stone = 1},
	drop = "craftler_core:stash_vault",
	on_rightclick = function(_, _, clicker)
		if not clicker or not clicker:is_player() then return end
		open_stash(clicker:get_player_name())
	end,
})

core.register_craft({
	output = "craftler_core:stash_vault",
	recipe = {
		{"craftler_structures:concrete"},
		{"craftler_structures:rusted_metal"},
		{"craftler_structures:crate"},
	},
})

core.register_chatcommand("stash", {
	description = "Open your personal Sanctuary Auto-Stash Vault.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		open_stash(name)
		return true, "Your stash vault hums open."
	end,
})

core.register_chatcommand("sort", {
	description = "Consolidate and sort your main inventory neatly.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		sort_inventory(player)
		return true
	end,
})

-- Cross-mod hook: other mods can stash items for a player programmatically.
craftler_core.stash_add_item = function(name, stackstring)
	load_stash(name)
	if not live_stashes[stash_inv_name(name)] then return false end
	local left = stash_add_to(name, make_stack(stackstring))
	return left:is_empty()
end

craftler_core.stash_get_inventory = function(name)
	load_stash(name)
	return live_stashes[stash_inv_name(name)]
end