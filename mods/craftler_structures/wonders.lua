-- wonders.lua — Milestone M48: World Wonders at the Sanctuary Estate (Civ 4).
-- Three monumental, snap-built Sanctuary Wonders. Each costs a hefty pile of
-- Salvaged Scrap plus one Legendary Relic Token (FREE while in Ghost Mode),
-- and grants a permanent server-wide co-op buff:
--   * Aether Lighthouse: +15% movement speed & +1 HP every 8s for everyone.
--   * Great Archive Dome: +15% XP gain for everyone (wired into rpg.add_xp).
--   * Grand Foundry Spire: +2 weapon damage for everyone (rpg.weapon_damage).

craftler_structures = rawget(_G, "craftler_structures") or {}
local S = craftler_structures

local storage = core.get_mod_storage()

-- Wonder definitions ---------------------------------------------------------

S.WONDERS = {
	aether_lighthouse = {
		id = "aether_lighthouse",
		label = "The Aether Lighthouse",
		desc = "A tall glowing stone-and-lantern spire. Grants permanent "
			.. "server-wide +15% movement speed & +1 HP regen every 8s.",
	},
	great_archive = {
		id = "great_archive",
		label = "Great Archive Dome",
		desc = "A monumental glass-and-rune dome of living knowledge. Grants "
			.. "permanent server-wide +15% XP gain.",
	},
	grand_foundry = {
		id = "grand_foundry",
		label = "Grand Foundry Spire",
		desc = "A towering industrial forge spire belching rune-fire. Grants "
			.. "permanent server-wide +2 bonus weapon damage.",
	},
}

S.WONDER_ORDER = {"aether_lighthouse", "great_archive", "grand_foundry"}

local SCRAP_COST = 20
local TOKEN_COST = 1

-- Legendary Relic Tokens accepted as a wonder keystone (the RPG mod drops
-- "Lost Legendary Relics" under its own name — either works).
local TOKEN_NAMES = {
	["craftler_structures:relic_token"] = true,
	["craftler_rpg:relic_token"] = true,
}

-- Persistence (mod storage, with a clean in-memory fallback) -----------------

local built_cache -- lazily loaded set of built wonder ids

local function load_built()
	if built_cache then return built_cache end
	local raw = storage:get_string("wonders_built")
	local built = {}
	if type(raw) == "string" and raw ~= "" then
		local list = core.deserialize(raw)
		if type(list) == "table" then
			for _, id in ipairs(list) do built[id] = true end
		end
	end
	built_cache = built
	return built
end

local function save_built(built)
	local list = {}
	for id in pairs(built) do list[#list + 1] = id end
	table.sort(list)
	storage:set_string("wonders_built", core.serialize(list))
end

---True when the named world wonder has been built this server life.
function S.has_wonder(wonder_id)
	return (load_built()[wonder_id]) == true
end

---Returns a fresh set { [wonder_id] = true } of all built wonders.
function S.get_built_wonders()
	local out = {}
	for id in pairs(load_built()) do out[id] = true end
	return out
end

-- Monument builders (one VoxelManip-free core.set_node pass each) ------------

local function set_guarded(pos, node)
	if core.set_node then pcall(core.set_node, pos, node) end
end

local MONUMENT_BUILDERS = {
	aether_lighthouse = function(base)
		-- Tall glowing stone-and-lantern lighthouse spire (north-west corner).
		for y = 0, 9 do
			set_guarded({x = base.x - 24, y = base.y + y, z = base.z + 16},
				{name = "craftler_structures:stone_brick"})
		end
		set_guarded({x = base.x - 24, y = base.y + 10, z = base.z + 16},
			{name = "craftler_structures:rune_pillar"})
		set_guarded({x = base.x - 24, y = base.y + 11, z = base.z + 16},
			{name = "craftler_structures:lantern"})
		set_guarded({x = base.x - 24, y = base.y + 12, z = base.z + 16},
			{name = "craftler_structures:glow_core"})
		set_guarded({x = base.x - 25, y = base.y, z = base.z + 17},
			{name = "craftler_structures:rune_pillar"})
		set_guarded({x = base.x - 23, y = base.y, z = base.z + 15},
			{name = "craftler_structures:rune_pillar"})
	end,
	great_archive = function(base)
		-- Monumental glass-and-rune dome (west lawn).
		for dx = -2, 2 do
			for dz = -2, 2 do
				set_guarded({x = base.x + dx, y = base.y, z = base.z + 14 + dz},
					{name = "craftler_structures:stone_brick"})
				if math.abs(dx) == 2 or math.abs(dz) == 2 then
					for dy = 1, 3 do
						set_guarded(
							{x = base.x + dx, y = base.y + dy,
								z = base.z + 14 + dz},
							{name = "craftler_structures:vault_glass"})
					end
				end
			end
		end
		for dx = -1, 1 do -- glass dome crown.
			for dz = -1, 1 do
				set_guarded({x = base.x + dx, y = base.y + 4,
					z = base.z + 14 + dz},
					{name = "craftler_structures:vault_glass"})
			end
		end
		set_guarded({x = base.x, y = base.y + 5, z = base.z + 14},
			{name = "craftler_structures:rune_pillar"})
		for _, off in ipairs({{-2, 16}, {2, 12}}) do
			set_guarded({x = base.x + off[1], y = base.y + 2,
				z = base.z + off[2]},
				{name = "craftler_structures:rune_pillar"})
		end
	end,
	grand_foundry = function(base)
		-- Towering industrial forge spire (east courtyard strip).
		for y = 0, 7 do
			set_guarded({x = base.x + 24, y = base.y + y, z = base.z},
				{name = "craftler_structures:rusted_metal"})
		end
		set_guarded({x = base.x + 24, y = base.y + 8, z = base.z},
			{name = "craftler_structures:forge"})
		set_guarded({x = base.x + 25, y = base.y + 1, z = base.z},
			{name = "craftler_structures:vent"})
		for _, off in ipairs({{23, -1}, {23, 1}, {25, -1}, {25, 1}}) do
			set_guarded({x = base.x + off[1], y = base.y, z = base.z + off[2]},
				{name = "craftler_structures:rusted_pillar"})
		end
		set_guarded({x = base.x + 24, y = base.y + 9, z = base.z},
			{name = "craftler_structures:glow_core"})
	end,
}

-- Materials -------------------------------------------------------------------

local function count_in_lists(inv, listname, match)
	local total = 0
	local list = inv.get_list and inv:get_list(listname) or nil
	if not list then return 0 end
	for _, stack in ipairs(list) do
		if match(stack:get_name()) then total = total + stack:get_count() end
	end
	return total
end

---Count matching items across the main + craft lists.
local function count_items(player, match)
	local inv = player.get_inventory and player:get_inventory()
	if not inv then return 0 end
	return count_in_lists(inv, "main", match)
		+ count_in_lists(inv, "craft", match)
end

---Remove up to `count` items named `item_name` (main list first, then
---craft). Returns true when the full amount was taken.
local function take_of(player, item_name, count)
	if not player.get_inventory then return false end
	local inv = player:get_inventory()
	if not inv or not inv.contains_item then return false end
	for _, listname in ipairs({"main", "craft"}) do
		while count > 0 and inv:contains_item(listname, item_name .. " 1") do
			local removed = inv:remove_item(listname,
				item_name .. " " .. tostring(count))
			if not removed then break end
			count = count - ((removed.get_count and removed:get_count()) or 0)
		end
	end
	return count <= 0
end

-- Public build entry -----------------------------------------------------------

---Build a World Wonder: verifies the definition, rejects duplicates, takes
---20 scrap + 1 Legendary Relic Token (free in Ghost Mode), raises the
---monument at a fixed Sanctuary Estate perimeter anchor, persists the
---wonder, and announces it server-wide. Returns ok, message.
function S.build_wonder(player, wonder_id)
	local name = player
	if type(player) ~= "string" and player and player.get_player_name then
		name = player:get_player_name()
	end
	if not name or name == "" then return false, "No builder here." end

	local def = S.WONDERS[wonder_id]
	if not def then return false, "Unknown wonder: " .. tostring(wonder_id) end
	if S.has_wonder(wonder_id) then
		return false, ("The %s already crowns the estate!")
			:format(def.label)
	end

	-- Materials (or ghost-builder discount).
	local ghost = craftler_core and craftler_core.is_ghost
		and craftler_core.is_ghost(name)
	if not ghost then
		if count_items(player, function(n) return n == "craftler_core:scrap" end)
				< SCRAP_COST then
			return false, ("The %s needs %d craftler_core:scrap — bring more scrap!")
				:format(def.label, SCRAP_COST)
		end
		if count_items(player, function(n) return TOKEN_NAMES[n] end)
				< TOKEN_COST then
			return false, ("The %s needs 1 Legendary Relic Token!")
				:format(def.label)
		end
		if not take_of(player, "craftler_core:scrap", SCRAP_COST) then
			return false, ("The %s needs %d craftler_core:scrap — bring more scrap!")
				:format(def.label, SCRAP_COST)
		end
		local token_taken = false
		for token_name in pairs(TOKEN_NAMES) do
			if take_of(player, token_name, TOKEN_COST) then
				token_taken = true
				break
			end
		end
		if not token_taken then
			return false, ("The %s needs 1 Legendary Relic Token!")
				:format(def.label)
		end
	end

	-- Snap-build the monument at the estate perimeter.
	local builder = MONUMENT_BUILDERS[wonder_id]
	if builder then
		local spos = craftler_core.get_sanctuary_pos and craftler_core.get_sanctuary_pos()
		builder(spos or {x = 0, y = 1, z = 0})
	end

	-- Persist + announce.
	local built = load_built()
	built[wonder_id] = true
	save_built(built)
	core.chat_send_all(("%s has raised the %s over the Sanctuary Estate! "
		.. "Its blessing lasts forever."):format(name, def.label))
	return true, ("The %s rises over the Sanctuary Estate!")
		:format(def.label)
end

-- Zero-typing UI -----------------------------------------------------------------

local function wonders_formspec(name)
	local built = S.get_built_wonders()
	local fs = "formspec_version[4]size[8,7.5]"
		.. "label[0.4,0.3;World Wonders of the Sanctuary Estate]"
	local ghost = craftler_core and craftler_core.is_ghost
		and craftler_core.is_ghost(name)
	fs = fs .. "label[0.4,0.75;" .. core.formspec_escape(
		ghost and "Ghost Mode — wonders are FREE!"
		or ("Each wonder: %d Scrap + 1 Legendary Relic Token")
			:format(SCRAP_COST)) .. "]"
	local y = 1.2
	for _, id in ipairs(S.WONDER_ORDER) do
		local def = S.WONDERS[id]
		fs = fs .. ("label[0.4,%.2f;%s]"):format(y, core.formspec_escape(def.label))
		if built[id] then
			fs = fs .. "label[5.6," .. ("%.2f"):format(y) .. ";[BUILT]]"
		else
			fs = fs .. ("button[0.4,%.2f;7.2,0.8;wonder_%s;%s]")
				:format(y + 0.35, id, core.formspec_escape(
					("Build the %s (%d scrap + 1 token)"):format(def.label, SCRAP_COST)))
			y = y + 0.4
		end
		fs = fs .. "label[0.6," .. ("%.2f"):format(y) .. ";"
			.. core.formspec_escape(def.desc) .. "]"
		y = y + 1.05
	end
	return fs
end

---Open the World Wonders formspec (no typing required).
function S.open_wonders_ui(name)
	core.show_formspec(name, "craftler_structures:wonders_ui",
		wonders_formspec(name))
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_structures:wonders_ui" then return end
	local name = player:get_player_name()
	for id in pairs(S.WONDERS) do
		if fields["wonder_" .. id] then
			local ok, msg = S.build_wonder(name, id)
			core.chat_send_player(name, msg or "")
			if ok then
				core.sound_play("craftler_levelup", {gain = 0.6}, true)
			end
		elseif fields["wonders_close"] then
			core.close_formspec(name, "craftler_structures:wonders_ui")
		end
	end
	return true
end)

-- The plinth kiosk: right-click opens the one-click wonders UI. ----------------

core.register_node("craftler_structures:wonder_plinth", {
	description = "Sanctuary Wonder Monument Plinth",
	tiles = {"craftler_rune_pillar.png", "craftler_rune_pillar.png",
		"craftler_glow_core.png"},
	paramtype = "light",
	light_source = 8,
	sunlight_propagates = true,
	drop = "craftler_structures:wonder_plinth",
	groups = {choppy = 2, oddly_breakable_by_hand = 1, stone = 1},
	on_rightclick = function(_pos, _node, clicker)
		if not clicker or not clicker.is_player then return end
		if not clicker:is_player() then return end
		S.open_wonders_ui(clicker:get_player_name())
	end,
})

-- Add a "World Wonders" button to the Architect Table (sanctuary mansion UI).
core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_structures:mansion_ui" then return end
	if fields.open_wonders_ui then
		S.open_wonders_ui(player:get_player_name())
	end
end)

-- Legendary Relic Token ---------------------------------------------------------

core.register_craftitem("craftler_structures:relic_token", {
	description = "Legendary Relic Token",
	inventory_image = "craftler_glow_core.png",
	stack_max = 8,
})

-- Aether Lighthouse server-wide aura: +15% move speed & +1 HP / 8s --------------

local next_lighthouse_heal = {} -- player name -> next heal timestamp

local function lighthouse_tick(player)
	local name = player:get_player_name()
	if S.has_wonder("aether_lighthouse") then
		if player.set_physics_override then
			player:set_physics_override({speed = 1.15})
		end
		if player.get_hp then
			local now = os.time()
			if not next_lighthouse_heal[name] then
				next_lighthouse_heal[name] = now + 8
			elseif now >= next_lighthouse_heal[name] then
				next_lighthouse_heal[name] = now + 8
				local hp = player:get_hp()
				if type(hp) == "number" and hp > 0 then
					player:set_hp(hp + 1)
				end
			end
		end
	else
		next_lighthouse_heal[name] = nil
	end
end

core.register_globalstep(function()
	for _, p in ipairs(core.get_connected_players()) do
		lighthouse_tick(p)
	end
end)

core.register_on_joinplayer(function(player)
	core.after(0.5, function() lighthouse_tick(player) end)
end)

core.log("action", "craftler_structures world wonders loaded")