-- stash.lua — Sanctuary Auto-Stash Vault: a per-player, restart-proof storage
-- vault with categorized browsing, one-click loot dumping, and inventory tidying.

local STASH_SIZE = 48
local META_KEY = "stash_data"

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
		allow_take = function() return "" end,  -- taken via UI code, not players
	})
	live_stashes[key] = inv
	local raw = player:get_meta():get_string(META_KEY) or ""
	if raw ~= "" then
		local ok, stacks = pcall(core.deserialize, raw)
		if ok and type(stacks) == "table" then
			for i = 1, math.min(STASH_SIZE, #stacks) do
				if type(stacks[i]) == "string" and stacks[i] ~= "" then
					inv:set_stack("main", i, core.ItemStack(stacks[i]))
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
	-- First: top up existing matching stacks.
	for i = 1, STASH_SIZE do
		local existing = live_stashes[key]:get_stack("main", i)
		if not existing:is_empty() and existing:get_name() == stack:get_name()
				and existing:get_count() < existing:get_stack_max() then
			local free = existing:get_stack_max() - existing:get_count()
			local move = math.min(free, stack:get_count())
			if move > 0 then
				existing:set_count(existing:get_count() + move)
				live_stashes[key]:set_stack("main", i, existing)
				stack:take_item(move)
				if stack:is_empty() then
					save_stash(name)
					return core.ItemStack("")
				end
			end
		end
	end
	-- Then: drop into the first free slot.
	for i = 1, STASH_SIZE do
		if live_stashes[key]:get_stack("main", i):is_empty() then
			live_stashes[key]:set_stack("main", i, stack)
			save_stash(name)
			return core.ItemStack("")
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
				local item = core.registered_items[stack:get_name()]
				local label = (item and item.description) or stack:get_name()
				lines[#lines + 1] = ("%s  x%d"):format(label, stack:get_count())
			end
		end
	end

	local fs = "formspec_version[3]size[8,9]"
		.. "label[0.4,0.15,Sanctuary Auto-Stash Vault — " .. core.formspec_escape(view.tab) .. "]"
	local x = 0.4
	for _, tab in ipairs(TABS) do
		fs = fs .. ("button[%.2f,0.5;1.35,0.7;tab_%s;%s]"):format(
			x, tab:lower(), core.formspec_escape(tab))
		x = x + 1.45
	end
	local joined = table.concat(lines, ",")
	fs = fs .. "textlist[0.4,1.4;7.2,5.6;stash_list;" .. core.formspec_escape(joined) .. "]"
		.. "button[0.4,7.3;2.2,0.8;take_one;Take 1]"
		.. "button[2.8,7.3;2.4,0.8;take_stack;Take Stack]"
		.. "button[5.4,7.3;2.2,0.8;autostash;Auto-Stash Loot]"
		.. "button[0.4,8.2;2.6,0.7;sort_inv;Sort Inventory]"
		.. "label[3.2,8.35,Take from the list above, or dump/tidy below.]"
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

local function take_from_vault(player, count_fn)
	local name = player:get_player_name()
	return function(fields)
		local view = views[name]
		local row = tonumber(fields.stash_list)
		if not view or not row or row < 1 then return end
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
					inv:set_stack("main", slot, core.ItemStack(""))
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

-- Consolidate duplicate stacks and sort the main inventory neatly by item name.
local function sort_inventory(player)
	local inv = player:get_inventory()
	if not inv then return end
	local size = inv:get_size("main")
	-- Gather: name -> {stacks...} preserving counts.
	local by_name, order = {}, {}
	for slot = 1, size do
		local stack = inv:get_stack("main", slot)
		if not stack:is_empty() then
			local n = stack:get_name()
			if not by_name[n] then
				by_name[n] = {}
				order[#order + 1] = n
			end
			by_name[n][#by_name[n] + 1] = stack
		end
	end
	table.sort(order)
	local out, overflow = {}, {}
	for _, n in ipairs(order) do
		for _, stack in ipairs(by_name[n]) do
			while not stack:is_empty() do
				out[#out + 1] = stack
				local count = stack:get_count()
				local max = stack:get_stack_max()
				if count > max then
					stack:set_count(max)
					overflow[#overflow + 1] = stack
				else
					break
				end
			end
		end
	end
	for _, stack in ipairs(overflow) do
		out[#out + 1] = stack
	end
	for slot = 1, size do
		if out[slot] then
			inv:set_stack("main", slot, out[slot])
		else
			inv:set_stack("main", slot, core.ItemStack(""))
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
	views[name] = views[name] or {tab = "All"}
	for _, tab in ipairs(TABS) do
		if fields["tab_" .. tab:lower()] then
			views[name].tab = tab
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

-- Cross-mod hook: other mods can stash items for a player programmatically.
craftler_core.stash_add_item = function(name, stackstring)
	load_stash(name)
	if not live_stashes[stash_inv_name(name)] then return false end
	local left = stash_add_to(name, core.ItemStack(stackstring))
	return left:is_empty()
end

craftler_core.stash_get_inventory = function(name)
	load_stash(name)
	return live_stashes[stash_inv_name(name)]
end