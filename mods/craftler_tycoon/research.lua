-- craftler_tycoon: Sanctuary Research Lab & Tech Tree (MoO2/SMAC style).
-- A persistent, world-wide 3-branch tech tree (Engineering / Arcana /
-- Homestead) funded by scrap, unlocked through the interactive
-- Sanctuary Research Console. Unlocks are stored in mod storage so the
-- whole co-op settlement benefits immediately.

local tycoon = craftler_tycoon
local SCRAP = "craftler_core:scrap"

tycoon.TECH_TREE = {
	-- Engineering branch ------------------------------------------------------
	overclocked_extractors = {
		title = "Overclocked Extractors",
		branch = "Engineering",
		cost = 8,
		desc = "+50% Workshop Extractor output speed.",
	},
	modular_wings = {
		title = "Modular Architecture",
		branch = "Engineering",
		cost = 10,
		desc = "Mansion Wings cost 3 scrap instead of 6.",
	},
	-- Arcana branch -----------------------------------------------------------
	aether_tempering = {
		title = "Aether Tempering",
		branch = "Arcana",
		cost = 10,
		desc = "+20% bonus charges on newly rolled loot/weapons.",
	},
	rune_resonance = {
		title = "Rune Resonance",
		branch = "Arcana",
		cost = 12,
		desc = "+1 bonus skill damage for all co-op players.",
	},
	-- Homestead branch --------------------------------------------------------
	hydroponic_beds = {
		title = "Hydroponic Soil",
		branch = "Homestead",
		cost = 8,
		desc = "Faster herb harvests & +1 bonus herb yield.",
	},
	rancher_nutrition = {
		title = "Rancher Nutrition",
		branch = "Homestead",
		cost = 10,
		desc = "+20% XP for Monster Rancher training drills.",
	},
}

local BRANCH_ORDER = {"Engineering", "Arcana", "Homestead"}

-- ---------------------------------------------------------------------------
-- Persistence (mod storage with clean in-memory fallback)
-- ---------------------------------------------------------------------------

local unlocked_cache -- lazy-loaded set of unlocked tech ids -> true

local function research_storage()
	if core.get_mod_storage then
		local ok, s = pcall(core.get_mod_storage)
		if ok and type(s) == "table" and s.get_string and s.set_string then
			return s
		end
	end
	return nil -- unit tests / headless contexts: fall back to memory only
end

local function load_unlocked()
	if unlocked_cache then return unlocked_cache end
	unlocked_cache = {}
	local st = research_storage()
	if st then
		local ok, raw = pcall(st.get_string, st, "unlocked_techs")
		if ok and type(raw) == "string" and raw ~= "" then
			local okr, t = pcall(core.deserialize, raw)
			if okr and type(t) == "table" then unlocked_cache = t end
		end
	end
	return unlocked_cache
end

local function save_unlocked()
	local st = research_storage()
	if not st then return end
	pcall(st.set_string, st, "unlocked_techs", core.serialize(unlocked_cache))
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function tycoon.has_tech(tech_id)
	if not tech_id or not tycoon.TECH_TREE[tech_id] then return false end
	return load_unlocked()[tech_id] == true
end

function tycoon.get_unlocked_techs()
	local set = {}
	for id in pairs(load_unlocked()) do set[id] = true end
	return set
end

--- Research a tech: consumes scrap from the player (free for ghost-mode
-- builders), persists the unlock world-wide, and announces it to co-op.
function tycoon.research_tech(player, tech_id)
	if not player or not player.get_player_name then
		return false, "Research requires a player."
	end
	local def = tech_id and tycoon.TECH_TREE[tech_id]
	if not def then return false, "Unknown technology." end
	if tycoon.has_tech(tech_id) then
		return false, ("%s is already researched."):format(def.title)
	end
	local name = player:get_player_name()
	local free = craftler_core and craftler_core.is_ghost
		and craftler_core.is_ghost(name)
	if not free then
		local inv = player.get_inventory and player:get_inventory()
		if not inv or not inv.contains_item
				or not inv:contains_item("main", SCRAP .. " " .. def.cost) then
			return false, ("%s costs %d %s — bring more scrap!"):format(
				def.title, def.cost, SCRAP)
		end
		inv:remove_item("main", SCRAP .. " " .. def.cost)
	end
	local set = load_unlocked()
	set[tech_id] = true
	save_unlocked()
	local msg = ("Sanctuary research complete: %s!"):format(def.title)
	if free then msg = msg .. " (ghost builder grant — free!)" end
	-- Announce the milestone to every co-op player.
	local announced = false
	if core.get_connected_players then
		for _, p in ipairs(core.get_connected_players()) do
			if p.get_player_name then
				core.chat_send_player(p:get_player_name(), msg)
				announced = true
			end
		end
	end
	if not announced then core.chat_send_all(msg) end
	return true, msg
end

-- ---------------------------------------------------------------------------
-- Interactive Research Console (zero-typing 3-column tech tree UI)
-- ---------------------------------------------------------------------------

local open_research_ui_players = {} -- player name -> true while UI is open

local function research_formspec()
	local fs = "size[10.5,7.2]"
		.. "label[0.3,0.2;Sanctuary Research Lab — World Tech Tree]"
		.. "label[0.3,0.7;Funded by scrap. Unlocks benefit the whole co-op.]"
	local col_x = {0.3, 3.7, 7.1}
	for ci, branch in ipairs(BRANCH_ORDER) do
		fs = fs .. ("label[%.2f,1.2;%s]"):format(col_x[ci], branch)
		local y = 1.6
		for tech_id, def in pairs(tycoon.TECH_TREE) do
			if def.branch == branch then
				local unlocked = tycoon.has_tech(tech_id)
				fs = fs .. ("label[%.2f,%.2f;%s]"):format(col_x[ci], y,
					core.formspec_escape(def.title))
				fs = fs .. ("label[%.2f,%.2f;%d scrap]"):format(
					col_x[ci], y + 0.35, def.cost)
				if unlocked then
					fs = fs .. ("label[%.2f,%.2f;[UNLOCKED]]"):format(
						col_x[ci], y + 0.7)
				else
					fs = fs .. ("button[%.2f,%.2f;3,0.8;research_%s;Research]"):format(
						col_x[ci], y + 0.7, tech_id)
				end
				y = y + 1.5
			end
		end
	end
	return fs
end

function tycoon.open_research_ui(pname)
	if type(pname) == "table" and pname.get_player_name then
		pname = pname:get_player_name()
	end
	open_research_ui_players[pname] = true
	core.show_formspec(pname, "craftler_tycoon:research",
		research_formspec())
end

core.register_node("craftler_tycoon:research_console", {
	description = "Sanctuary Research Console",
	tiles = {"craftler_console.png"},
	light_source = 6,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
	on_rightclick = function(_, _, clicker)
		if not clicker or not clicker.get_player_name then return end
		tycoon.open_research_ui(clicker)
	end,
})

core.register_craft({
	output = "craftler_tycoon:research_console",
	recipe = {
		{"craftler_structures:rusted_metal", "craftler_core:scrap",
			"craftler_structures:rusted_metal"},
		{"craftler_core:scrap", "default:glass", "craftler_core:scrap"},
		{"craftler_structures:concrete", "craftler_structures:glow_core",
			"craftler_structures:concrete"},
	},
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_tycoon:research" or not fields then return end
	local pname = player:get_player_name()
	if not open_research_ui_players[pname] and not fields.quit then return end
	if fields.quit then
		open_research_ui_players[pname] = nil
		return
	end
	for tech_id in pairs(tycoon.TECH_TREE) do
		if fields["research_" .. tech_id] then
			tycoon.research_tech(player, tech_id)
			core.show_formspec(pname, "craftler_tycoon:research",
				research_formspec())
			return
		end
	end
end)

core.register_on_leaveplayer(function(player)
	if player and player.get_player_name then
		open_research_ui_players[player:get_player_name()] = nil
	end
end)

tycoon.BRANCH_ORDER = BRANCH_ORDER