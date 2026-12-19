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

	return {
		id = "npc_" .. tostring(math.floor(seed)),
		name = pick(rng, first_names) .. " " .. pick(rng, epithets),
		role = pick(rng, roles),
		traits = {t1, t2},
		speech_style = pick(rng, speech_styles),
		quirk = pick(rng, quirks),
		color = hex_color(rng),
	}
end

---Build a concise in-character system prompt for the LLM.
function Generator.build_system_prompt(persona)
	return table.concat({
		("You are %s, a %s in the world of Craftler.")
			:format(persona.name, persona.role or "villager"),
		("Personality: you are %s and %s.")
			:format(persona.traits[1], persona.traits[2]),
		"Speech style: you " .. (persona.speech_style or "speak plainly") .. ".",
		"Quirk: " .. (persona.quirk or "you have no particular quirk") .. ".",
		"Stay in character at all times. Never mention being an AI, a language model, or a program.",
		"Keep replies brief: 1-3 sentences.",
	}, " ")
end

return Generator