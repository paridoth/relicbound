-- craftler_npc: procedural NPC persona generator

local Generator = {}

-- Curated name tables ------------------------------------------------------

local first_names = {
	"Ada", "Bram", "Celia", "Dorn", "Elara", "Finn", "Greta", "Hob",
	"Ilsa", "Jasper", "Kestrel", "Lira", "Milo", "Nessa", "Osric",
	"Perrin", "Quinn", "Rowan", "Sable", "Tobin", "Uma", "Vance",
}

local epithets = {
	"the Bold", "Ironhand", "of the Vale", "the Swift", "Two-Coins",
	"the Grey", "Emberfoot", "the Quiet", "Stormborn", "the Elder",
	"Halfmoon", "the Wanderer", "Oakshield", "the Mender",
}

local roles = {
	"Blacksmith", "Herbalist", "Miner", "Scout", "Merchant",
	"Tinkerer", "Wanderer",
}

local traits = {
	"curious", "gruff but kind", "superstitious", "cheerful",
	"paranoid about thieves", "generous", "taciturn", "witty",
	"nostalgic", "easily distracted", "loyal to a fault", "pragmatic",
}

local speech_styles = {
	"speaks in short, clipped sentences", "uses old-fashioned rural idioms",
	"rambles pleasantly and forgets the point", "answers every question with a riddle",
	"speaks formally, as if from another century", "uses lots of nautical metaphors",
	"whispers, even in a crowd", "exclaims often and enthusiastically",
}

local quirks = {
	"hums constantly under their breath", "collects bottle caps obsessively",
	"is convinced the moon watches them", "keeps a pet chicken named Gerald",
	"insists every story ends with a moral", "never stands still while talking",
	"counts everything in fours", "refuses to say the word 'weather'",
}

-- Small deterministic RNG from an integer seed ------------------------------

local function make_rng(seed)
	-- Simple xorshift32 so seeds produce stable, varied personas.
	seed = math.abs(math.floor(seed or 1)) % 2147483647
	if seed == 0 then seed = 1 end
	return function()
		seed = (seed * 16807) % 2147483647
		return (seed - 1) / 2147483646
	end
end

local function pick(rng, tbl)
	return tbl[math.floor(rng() * #tbl) + 1]
end

local function hex_color(rng)
	local function byte() return math.floor(rng() * 256) end
	return string.format("#%02x%02x%02x", byte(), byte(), byte())
end

---Generate a random NPC persona deterministically from an integer seed.
function Generator.generate_persona(seed)
	seed = tonumber(seed) or math.random(1, 2147483646)
	local rng = make_rng(seed)

	-- Two distinct traits.
	local t1 = pick(rng, traits)
	local t2 = t1
	while t2 == t1 do t2 = pick(rng, traits) end

	local persona = {
		id = "npc_" .. tostring(math.floor(seed)),
		name = pick(rng, first_names) .. " " .. pick(rng, epithets),
		role = pick(rng, roles),
		traits = {t1, t2},
		speech_style = pick(rng, speech_styles),
		quirk = pick(rng, quirks),
		color = hex_color(rng),
	}

	-- Tie the NPC to a random world faction when craftler_lore is available.
	if craftler_lore and craftler_lore.get_world then
		local ok, world = pcall(craftler_lore.get_world)
		if ok and type(world) == "table" and world.factions
				and #world.factions > 0 then
			local fac = pick(rng, world.factions)
			if not persona.faction_id then
				persona.faction_id = fac.id
				persona.faction_name = fac.name
				persona.faction_ideology = fac.ideology
				-- Tint the NPC with the faction's color.
				persona.color = fac.color
			end
		end
	end

	return persona
end

---Build a concise in-character system prompt for the LLM.
-- extra_ctx (optional table): {reps = {faction_id -> reputation},
-- memories = {"Traded gear with <player>", ...}} so the NPC knows how the
-- player is regarded by their faction and remembers past favors/trades.
function Generator.build_system_prompt(persona, extra_ctx)
	local parts = {
		("You are %s, a %s in the world of Craftler.")
			:format(persona.name, persona.role or "villager"),
		("Personality: you are %s and %s.")
			:format(persona.traits[1], persona.traits[2]),
		"Speech style: you " .. (persona.speech_style or "speak plainly") .. ".",
		"Quirk: " .. (persona.quirk or "you have no particular quirk") .. ".",
	}

	-- World lore summary from craftler_lore.
	if craftler_lore and craftler_lore.get_prompt_summary then
		local ok, summary = pcall(craftler_lore.get_prompt_summary)
		if ok and type(summary) == "string" then
			parts[#parts + 1] = "World lore: " .. summary
		end
	end

	-- NPC faction identity.
	if persona.faction_name then
		parts[#parts + 1] = ("You belong to the faction %s, an ideology of %s.")
			:format(persona.faction_name, persona.faction_ideology or "unknown ideals")
	end

	-- Past favors/trades recorded via craftler_npc (self.memory).
	if extra_ctx and type(extra_ctx.memories) == "table" and #extra_ctx.memories > 0 then
		parts[#parts + 1] = ("You remember these past encounters with the person "
			.. "you speak with: %s."):format(table.concat(extra_ctx.memories, "; "))
	end

	-- Player reputation & stance with the NPC's faction.
	if extra_ctx and type(extra_ctx.reps) == "table" and persona.faction_id then
		local rep = extra_ctx.reps[persona.faction_id]
		if type(rep) == "number" then
			local stance
			if rep < -25 then stance = "Hostile"
			elseif rep < 10 then stance = "Wary"
			elseif rep < 50 then stance = "Friendly"
			else stance = "Allied" end
			parts[#parts + 1] = ("The person you speak with has a reputation of %d "
				.. "with your faction, making them %s toward you.")
				:format(rep, stance)
		end
	end

	parts[#parts + 1] = "Stay in character at all times. Never mention being an AI, a language model, or a program."
	parts[#parts + 1] = "Keep replies brief: 1-3 sentences."
	parts[#parts + 1] = "You may optionally append exactly one action tag at the very end "
		.. "of a reply when appropriate: [REP +5] or [REP -5] to adjust the player's "
		.. "standing with your faction, [SHARE_LORE] to share a piece of world lore, or "
		.. "[RECRUIT] only if the player asks you to team up and their stance toward "
		.. "you is Friendly or Allied. Use a tag at most once per reply, never otherwise, "
		.. "and never mention the tags."

	return table.concat(parts, " ")
end

return Generator