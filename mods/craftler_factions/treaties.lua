-- craftler_factions/treaties.lua — M47: Diplomatic Treaties (Civ 4).
-- Friendly+ standing unlocks per-faction treaties: Open Borders (free
-- fast-travel to faction outposts), Research Pact (+20% XP while signed),
-- and Mutual Defense (allied guards rally during raids). Signed treaties are
-- persisted in mod storage with a clean in-memory mirror so tests without
-- real storage still work.

local fstorage = core.get_mod_storage()

---The three M47 treaties, keyed by treaty id (ordered list below keeps the
---UI deterministic).
craftler_factions.TREATIES = {
	open_borders = {
		name = "Open Borders",
		desc = "Free fast-travel to this faction's outpost gates.",
	},
	research_pact = {
		name = "Research Pact",
		desc = "Shared science grants +20% XP while the pact holds.",
	},
	mutual_defense = {
		name = "Mutual Defense",
		desc = "Allied faction guards rally to defend you during raids.",
	},
}

craftler_factions.TREATY_ORDER = {
	"open_borders", "research_pact", "mutual_defense",
}

-- Friendly stance starts at 10 rep (see craftler_factions.get_stance).
local function is_friendly_plus(rep)
	local stance = craftler_factions.get_stance(rep or 0)
	return stance == "Friendly" or stance == "Allied"
end

-- In-memory mirror of signed treaties: player_name -> faction_id -> {treaty=true}.
local in_memory = nil

---Loads the full treaty table (memory mirror first, then mod storage).
local function load_treaties()
	if in_memory then return in_memory end
	local raw = fstorage:get_string("signed_treaties")
	if raw and raw ~= "" then
		local ok, data = pcall(core.deserialize, raw)
		if ok and type(data) == "table" then
			in_memory = data
			return data
		end
	end
	in_memory = {}
	return in_memory
end

---Persists the in-memory treaty table into mod storage.
local function save_treaties()
	fstorage:set_string("signed_treaties", core.serialize(load_treaties()))
end

-- ---------------------------------------------------------------------------
-- Public treaty API
-- ---------------------------------------------------------------------------

---Returns true if the player has signed a specific treaty with a faction.
function craftler_factions.has_treaty(player_name, faction_id, treaty_id)
	local by_faction = load_treaties()[player_name]
	return not not (by_faction and by_faction[faction_id]
		and by_faction[faction_id][treaty_id])
end

---Returns true if the player has signed a specific treaty with ANY faction.
function craftler_factions.has_any_treaty(player_name, treaty_id)
	local by_faction = load_treaties()[player_name]
	if not by_faction then return false end
	for _, signed in pairs(by_faction) do
		if signed[treaty_id] then return true end
	end
	return false
end

---Signs a treaty. `player` may be a player object or a player name. Verifies
---the faction & treaty exist, requires Friendly+ reputation, rejects
---duplicates, persists the treaty, and announces it in chat.
---Returns (true, msg) on success or (false, err) on rejection.
function craftler_factions.sign_treaty(player, faction_id, treaty_id)
	local name = player
	if type(name) ~= "string" and type(player) == "table"
			and player.get_player_name then
		name = player:get_player_name()
	end
	if type(name) ~= "string" or name == "" then
		return false, "Invalid player."
	end

	local def = craftler_factions.TREATIES[treaty_id]
	if not def then return false, "Unknown treaty." end

	local faction
	for _, fac in ipairs((craftler_lore.get_world().factions) or {}) do
		if fac.id == faction_id then faction = fac break end
	end
	if not faction then return false, "Unknown faction." end

	local rep = craftler_factions.get_rep(name, faction_id)
	if not is_friendly_plus(rep) then
		return false, ("Requires Friendly standing with %s (you are at %d rep).")
			:format(faction.name, rep or 0)
	end

	local treaties = load_treaties()
	treaties[name] = treaties[name] or {}
	treaties[name][faction_id] = treaties[name][faction_id] or {}
	if treaties[name][faction_id][treaty_id] then
		return false, ("You already have a %s treaty with %s.")
			:format(def.name, faction.name)
	end

	treaties[name][faction_id][treaty_id] = true
	save_treaties()
	core.chat_send_player(name,
		("[Diplomacy] You signed the %s treaty with %s!"):format(
			def.name, faction.name))
	return true, ("Signed the %s treaty with %s."):format(def.name, faction.name)
end

---Cancels (removes) a signed treaty. Returns true if a treaty was removed.
function craftler_factions.cancel_treaty(player_name, faction_id, treaty_id)
	local treaties = load_treaties()
	local by_faction = treaties[player_name]
	if not by_faction or not by_faction[faction_id]
			or not by_faction[faction_id][treaty_id] then
		return false
	end
	by_faction[faction_id][treaty_id] = nil
	if not next(by_faction[faction_id]) then
		by_faction[faction_id] = nil
	end
	save_treaties()
	local def = craftler_factions.TREATIES[treaty_id]
	core.chat_send_player(player_name,
		("[Diplomacy] The %s treaty was cancelled."):format(
			(def and def.name) or treaty_id))
	return true
end