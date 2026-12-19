-- craftler_lore: procedural world pre-history and chronicle for Craftler
-- Generates a one-time, per-world deterministic history (persisted in mod
-- storage) and exposes it via Lua API, an sfinv page, and a chat command.

local storage = core.get_mod_storage()

craftler_lore = {}

-- ---------------------------------------------------------------------------
-- Deterministic generation helpers
-- ---------------------------------------------------------------------------

local NAME_PREFIXES = {
	"Ashen", "Iron", "Gloom", "Ember", "Hollow", "Rust", "Vitrified",
	"Sunken", "Frozen", "Scorched", "Verdant", "Storm", "Deep", "Pale",
}

local NAME_SUFFIXES = {
	"Reach", "Vale", "Basin", "Vault", "Expanse", "Hollows", "Terrace",
	"Deepworks", "Marches", "Hinterland", "Redoubt", "Sprawl", "Sink",
}

local FACTION_IDEologies = {
	{ id = "tech_preservation", ideology = "Tech-Preservation",
		ethos = "Every working machine is a saint; every schematic, scripture." },
	{ id = "arcane_guardians", ideology = "Arcane-Guardians",
		ethos = "Old knowledge sleeps in the walls, and we are its keepers." },
	{ id = "wasteland_trade", ideology = "Wasteland-Trade",
		ethos = "Nothing is sacred but the caravan; every debt is paid in water." },
	{ id = "iron_reclamation", ideology = "Iron-Reclamation",
		ethos = "The fortress was built from the ruins, and from ruin it shall rise again." },
}

local FACTION_NAMES = {
	{ "The Cobalt Chapter", "The Gearholt Compact", "Order of the Sealed Circuit" },
	{ "The Umbral Sanctum", "Keepers of the Pale Archive", "The Silent Vigil" },
	{ "The Dustline Consortium", "The Saltbarrow Guild", "Caravaneers of the Long Waste" },
	{ "The Reforged Legion", "The Anvil Covenant", "Brotherhood of the Second Forge" },
}

local FACTION_COLORS = { "#3f6fb5", "#7a4fa3", "#b58a3f", "#8a3f3f" }

local HOME_TYPES = { "vault", "shrine", "bunker" }

local NAME_A = { "Vesk", "Mora", "Halvard", "Ilsabeth", "Tarn", "Gurra", "Odo",
	"Kestrel", "Bram", "Ysolde", "Cael", "Duff", "Nara", "Egon" }

local NAME_B = { "Ironhand", "Emberwake", "Deepdelver", "Ashwalker", "Stoneoath",
	"Sprocket", "Voidwhisper", "Gearturn", "Rustveil", "Lightbringer",
	"Scrapwright", "Hollowborn", "Vaultkeeper", "Dunedigger" }

local CATAclySM_ADJ = { "Severing", "Silencing", "Unmaking", "Sundering", "Darkening" }
local CATAclySM_NOUN = { "Fall", "Collapse", "Event", "Hush", "Fracture" }

local function pick(rng, list)
	return list[rng:next(1, #list)]
end

local function gen_person_name(rng)
	return pick(rng, NAME_A) .. " " .. pick(rng, NAME_B)
end

local function gen_world_name(rng)
	return pick(rng, NAME_PREFIXES) .. " " .. pick(rng, NAME_SUFFIXES)
end

-- Returns a person name not already present in `used` (marks it used).
local function gen_person_name_unique(rng, used)
	for _ = 1, 16 do
		local n = gen_person_name(rng)
		if not used[n] then
			used[n] = true
			return n
		end
	end
	return gen_person_name(rng)
end

local function generate_world()
	-- Seed the PRNG deterministically from the world seed when available.
	local seed = tonumber(core.get_mapgen_setting("seed")) or os.time()
	local rng = PseudoRandom(seed % 2147483647 + 1)

	-- Factions -----------------------------------------------------------
	local used_names = {}
	local factions = {}
	for i = 1, 4 do
		local names = FACTION_NAMES[i]
		factions[i] = {
			id = FACTION_IDEologies[i].id,
			name = names[rng:next(1, #names)],
			ideology = FACTION_IDEologies[i].ideology,
			ethos = FACTION_IDEologies[i].ethos,
			leader = gen_person_name_unique(rng, used_names),
			color = FACTION_COLORS[i],
			home_type = HOME_TYPES[rng:next(1, #HOME_TYPES)],
		}
	end

	-- Cataclysm ----------------------------------------------------------
	local cataclysm_year = rng(110, 165)
	local cataclysm_name = "The " .. pick(rng, CATAclySM_ADJ) .. " "
		.. pick(rng, CATAclySM_NOUN)
	local cataclysm = {
		name = cataclysm_name,
		year = cataclysm_year,
		summary = ("When the old defenses failed in year %d, the sky burned for "
			.. "nine days and the great vault seals cracked one by one; what "
			.. "survived crawled back into the dark."):format(cataclysm_year),
	}

	-- Historical events across years 1..200 ------------------------------
	local f = factions
	local war_faction = f[1]
	local rival_faction = f[3]
	local founder_name = gen_person_name_unique(rng, used_names)
	local riot_outcast = gen_person_name_unique(rng, used_names)
	local truce_signer = gen_person_name_unique(rng, used_names)

	local events = {
		{ year = rng(5, 25), title = "Founding of the First Settlement",
			text = ("Survivors of the collapse-era shelters gather beneath the "
				.. "ridgeline; %s raises the first bulkhead of what will become "
				.. "%s.")
				:format(founder_name, war_faction.name) },
		{ year = rng(60, 85), title = "The Scrap Riots",
			text = ("A decade of famine over salvaged tech sparks riots in the "
				.. "lower works; %s is blamed and exiles into the wastes.")
				:format(riot_outcast) },
		{ year = rng(90, 105), title = "The Long Caravan Age",
			text = ("%s opens trade routes through the ash flats, growing rich "
				.. "on filters, seeds, and pre-collapse alloys.")
				:format(rival_faction.name) },
		{ year = rng(95, math.max(96, cataclysm_year - 1)),
			title = "The War of the Broken Seal",
			text = ("%s breaks the old water-accord and marches on the terraces; %s answers "
				.. "with sealed-door siegecraft. Two generations grow up in "
				.. "the siren-light.")
				:format(war_faction.name, rival_faction.name) },
		{ year = cataclysm_year, title = cataclysm_name,
			text = cataclysm.summary },
		{ year = math.min(cataclysm_year + rng(1, 8), 190),
			title = "The Truce of Dimmed Lamps",
			text = ("Exhausted and plague-stricken, %s signs the Truce of Dimmed "
				.. "Lamps, ending the war and founding the shared watch.")
				:format(truce_signer) },
		{ year = rng(math.min(cataclysm_year + 20, 175), 195),
			title = "The Loss of the Keystone Relic",
			text = ("During a border raid gone wrong, the keystone relic that once "
				.. "stabilized the deep shelters vanishes; its faction denies it "
				.. "ever existed.") },
	}

	table.sort(events, function(a, b) return a.year < b.year end)

	-- Legendary relics -------------------------------------------------------
	local function relic_home()
		return HOME_TYPES[rng:next(1, #HOME_TYPES)]
	end

	local relics = {
		{ name = "The Sovereign Core", origin_faction = f[1].name,
			lost_in = relic_home(),
			lore = "A self-repairing intelligence core said to hold the mapped minds of the old engineers." },
		{ name = "The Verdant Seedvault", origin_faction = f[2].name,
			lost_in = relic_home(),
			lore = "The last sealed archive of unmutated seeds; whoever opens it decides what grows next." },
		{ name = "The Oath-Anvil of the Deep Forge", origin_faction = f[4].name,
			lost_in = relic_home(),
			lore = "A founder's hammer that still rings softly when legitimate oaths are sworn near it." },
	}

	return {
		version = 1,
		world_name = gen_world_name(rng),
		cataclysm = cataclysm,
		factions = factions,
		events = events,
		relics = relics,
	}
end

-- ---------------------------------------------------------------------------
-- Persistence: load or generate once per world
-- ---------------------------------------------------------------------------

local function get_world()
	local raw = storage:get_string("chronicle")
	if raw and raw ~= "" then
		local ok, data = pcall(core.deserialize, raw)
		if ok and type(data) == "table" and data.world_name then
			return data
		end
	end

	local world = generate_world()
	storage:set_string("chronicle", core.serialize(world))
	return world
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

--- Returns the world chronicle table.
function craftler_lore.get_world()
	return get_world()
end

--- Returns a concise plain-text summary suitable for LLM NPC system prompts.
function craftler_lore.get_prompt_summary()
	local w = get_world()
	local faction_names = {}
	for _, fac in ipairs(w.factions) do
		faction_names[#faction_names + 1] = ("%s (%s, led by %s)")
			:format(fac.name, fac.ideology, fac.leader)
	end
	local relic_names = {}
	for _, rel in ipairs(w.relics) do
		relic_names[#relic_names + 1] = ("%s (lost in a %s)"):format(rel.name, rel.lost_in)
	end

	return table.concat({
		("The world of %s was shaped by %s in year %d: %s")
			:format(w.world_name, w.cataclysm.name, w.cataclysm.year, w.cataclysm.summary),
		"Four powers endure: " .. table.concat(faction_names, "; ") .. ".",
		"Three legendary relics remain lost to this day: " .. table.concat(relic_names, ", ") .. ".",
		"All present day-folk live in the long shadow of that collapse.",
	}, " ")
end

-- ---------------------------------------------------------------------------
-- sfinv page: Chronicle
-- ---------------------------------------------------------------------------

sfinv.register_page("craftler_lore:chronicle", {
	title = "Chronicle",
	get = function(self, player, context)
		local w = get_world()

		local lines = {}
		lines[#lines + 1] = "== World: " .. w.world_name .. " =="
		lines[#lines + 1] = ""
		lines[#lines + 1] = ("Cataclysm: %s (Year %d)")
			:format(w.cataclysm.name, w.cataclysm.year)
		lines[#lines + 1] = w.cataclysm.summary
		lines[#lines + 1] = ""
		lines[#lines + 1] = "== Factions =="
		for _, fac in ipairs(w.factions) do
			lines[#lines + 1] = ("• %s — %s")
				:format(fac.name, fac.ideology)
			lines[#lines + 1] = ("  Ethos: %s"):format(fac.ethos)
			lines[#lines + 1] = ("  Leader: %s   Home: %s [%s]")
				:format(fac.leader, fac.home_type, fac.color)
			lines[#lines + 1] = ""
		end
		lines[#lines + 1] = "== Timeline =="
		for _, ev in ipairs(w.events) do
			lines[#lines + 1] = ("Year %3d — %s"):format(ev.year, ev.title)
			lines[#lines + 1] = "   " .. ev.text
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "== Lost Relics =="
		for _, rel in ipairs(w.relics) do
			lines[#lines + 1] = ("• %s")
				:format(rel.name)
			lines[#lines + 1] = ("  Origin: %s — lost in a %s"):format(
				rel.origin_faction, rel.lost_in)
			lines[#lines + 1] = "  " .. rel.lore
		end

		local text = table.concat(lines, "\n")
		-- formspec_escape so user-visible text cannot break the formspec.
		return sfinv.make_formspec(player, context,
			"textarea[0.3,0.4;9.4,8.6;;Chronicle;"
			.. core.formspec_escape(text) .. "]", false)
	end,
})

-- ---------------------------------------------------------------------------
-- Chat command
-- ---------------------------------------------------------------------------

core.register_chatcommand("lore", {
	description = "Print a summary of this world's chronicle, or open the full Chronicle.",
	params = "[full]",
	func = function(name, param)
		if param == "full" then
			local player = core.get_player_by_name(name)
			if player then
				sfinv.set_player_inventory_formspec(player,
					"craftler_lore:chronicle")
				return true, "Opening the Chronicle…"
			end
		end
		return true, craftler_lore.get_prompt_summary()
	end,
})

core.log("action", "craftler_lore loaded: " .. get_world().world_name)