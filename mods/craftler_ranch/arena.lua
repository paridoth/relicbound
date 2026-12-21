-- craftler_ranch/arena.lua — M54 Monster Rancher Arena & Tournaments.
-- Scaled sparring waves: hatch at the shrine, train your companion, then
-- enter one-click tournament tiers from a placeable Sparring Ring Bell for
-- bonus companion/player XP, item rewards, and evolution badges.

local ranch = craftler_ranch
assert(ranch ~= nil, "arena.lua must load after craftler_ranch init")

local SCRAP = "craftler_core:scrap"
local MONSTER_CORE = "craftler_ranch:monster_core"
local RELIC_TOKEN = "craftler_structures:relic_token"

-- ---------------------------------------------------------------------------
-- Tournament tiers (three scaled Monster Rancher waves)
-- ---------------------------------------------------------------------------

ranch.ARENA_TIERS = {
	bronze = {
		label = "Bronze Sparring Cup",
		rating = 12,
		rewards = {
			companion_xp = 40, player_xp = 35,
			items = {SCRAP .. " 3"},
			badge = "Bronze Cup",
		},
	},
	silver = {
		label = "Silver Gauntlet",
		rating = 24,
		rewards = {
			companion_xp = 70, player_xp = 60,
			items = {MONSTER_CORE .. " 1"},
			badge = "Silver Cup",
		},
	},
	gold = {
		label = "Grand Rancher Championship",
		rating = 38,
		rewards = {
			companion_xp = 120, player_xp = 100,
			items = {MONSTER_CORE .. " 1", RELIC_TOKEN .. " 1"},
			badge = "Gold Champion",
		},
	},
}

ranch.ARENA_ORDER = {"bronze", "silver", "gold"}

-- ---------------------------------------------------------------------------
-- Helpers: player resolution, companion persistence, badges
-- ---------------------------------------------------------------------------

local function resolve_name(player)
	if type(player) == "string" then return player end
	if player and player.get_player_name then
		return player:get_player_name()
	end
	return nil
end

local function get_player_meta(pname)
	local p = core.get_player_by_name(pname)
	if not p or not p.get_meta then return nil end
	return p:get_meta()
end

---The arena mirrors the shrine-raised companion in player meta key
---"ranch_companion" (written by init.lua after hatch/train), so a bell can
---run matches without knowing which shrine raised the companion.
local function load_companion(pname)
	local meta = get_player_meta(pname)
	if not meta then return nil end
	local raw = meta:get_string("ranch_companion")
	if raw == "" then return nil end
	local ok, data = pcall(core.deserialize, raw)
	if not ok or type(data) ~= "table" or not ranch.SPECIES[data.species] then
		return nil
	end
	data.level = math.max(1, tonumber(data.level) or 1)
	data.xp = math.max(0, tonumber(data.xp) or 0)
	data.power = tonumber(data.power) or 0
	data.hp_bonus = tonumber(data.hp_bonus) or 0
	data.speed_bonus = tonumber(data.speed_bonus) or 0
	return data
end

local function persist_companion(pname, companion)
	local meta = get_player_meta(pname)
	if not meta then return end
	meta:set_string("ranch_companion", core.serialize({
		species = companion.species, name = companion.name,
		level = companion.level, xp = companion.xp,
		power = companion.power, hp_bonus = companion.hp_bonus,
		speed_bonus = companion.speed_bonus,
	}))
end

---Award companion XP in-place and level it up when the threshold is crossed.
local function award_companion_xp(pname, companion, amount)
	companion.xp = (companion.xp or 0) + amount
	local new_level = ranch.level_for_xp(companion.xp)
	if new_level > (companion.level or 1) then
		companion.level = new_level
		if pname then
			core.chat_send_player(pname,
				("%s evolved to Lv %d after arena training!"):format(
					tostring(companion.name), companion.level))
		end
	end
	persist_companion(pname, companion)
end

local function read_badge_list(pname)
	local meta = get_player_meta(pname)
	if not meta then return {} end
	local raw = meta:get_string("ranch_badges")
	if raw == "" then return {} end
	local ok, list = pcall(core.deserialize, raw)
	if ok and type(list) == "table" then return list end
	return {}
end

local function record_badge(pname, badge)
	if not pname or not badge then return end
	local badges = read_badge_list(pname)
	for _, b in ipairs(badges) do
		if b == badge then return end -- already earned
	end
	badges[#badges + 1] = badge
	local meta = get_player_meta(pname)
	if meta then meta:set_string("ranch_badges", core.serialize(badges)) end
end

-- ---------------------------------------------------------------------------
-- Public API: rating, match running, badges
-- ---------------------------------------------------------------------------

---Combat score from companion stats (higher wins the wave).
function ranch.companion_rating(c)
	c = type(c) == "table" and c or {}
	return (c.level or 1) * 5 + (c.power or 0) * 3
		+ (c.hp_bonus or 0) * 2 + (c.speed_bonus or 0) * 2
end

---Enter one arena wave. `player` is a player object (or name), `companion`
---is a companion stats table, `tier_id` indexes ranch.ARENA_TIERS.
function ranch.run_arena_match(player, companion, tier_id)
	local pname = resolve_name(player)
	local tier = ranch.ARENA_TIERS[tier_id]
	if not tier then return false, "Unknown tournament tier." end
	if type(companion) ~= "table" then
		return false, "You need a raised companion to spar!"
	end

	local won = ranch.companion_rating(companion) >= tier.rating
	if not won then
		-- Consolation sparring XP even on a loss.
		award_companion_xp(pname, companion, 15)
		return false, "Good practice! Train more and try again."
	end

	local rewards = tier.rewards
	award_companion_xp(pname, companion, rewards.companion_xp)
	if pname and craftler_rpg and craftler_rpg.add_xp then
		craftler_rpg.add_xp(pname, rewards.player_xp)
	end
	local p = pname and core.get_player_by_name(pname)
	local inv = p and p.get_inventory and p:get_inventory()
	for _, item in ipairs(rewards.items or {}) do
		if inv then inv:add_item("main", item) end
	end
	record_badge(pname, rewards.badge)

	return true, ("%s won the %s!"):format(
		tostring(companion.name or "Your companion"), tier.label), {
		companion_xp = rewards.companion_xp,
		player_xp = rewards.player_xp,
		items = rewards.items,
		badge = rewards.badge,
	}
end

---List of tournament badges this player has earned.
function ranch.get_badges(player)
	local pname = resolve_name(player)
	if not pname then return {} end
	return read_badge_list(pname)
end

-- ---------------------------------------------------------------------------
-- Sparring Ring Bell node + one-click arena formspec UI
-- ---------------------------------------------------------------------------

local ARENA_FORMSPEC = "craftler_ranch:arena"

local function arena_formspec(c)
	local fs = "size[7.5,6.4]"
		.. "label[0.3,0.2;Monster Rancher Arena]\n"
	if c then
		local rating = ranch.companion_rating(c)
		fs = fs .. ("label[0.3,0.9;%s — Lv %d · Rating %d]\n"):format(
			core.formspec_escape(tostring(c.name or "Buddy")),
			c.level or 1, rating)
	else
		fs = fs .. "label[0.3,0.9;No companion raised yet — hatch one first!]\n"
	end
	for i, tier_id in ipairs(ranch.ARENA_ORDER) do
		local tier = ranch.ARENA_TIERS[tier_id]
		fs = fs .. ("button[0.5,%.1f;6.5,0.9;arena_%s;%s (Rating %d)]\n")
			:format(1.7 + i * 1.1, tier_id, tier.label, tier.rating)
	end
	return fs
end

function ranch.open_arena_ui(player)
	local pname = resolve_name(player)
	if not pname then return end
	core.show_formspec(pname, ARENA_FORMSPEC, arena_formspec(load_companion(pname)))
end

core.register_node("craftler_ranch:arena_bell", {
	description = "Rancher Sparring Ring Bell — Right-Click to Enter Tournament",
	tiles = {"ranch_core.png"},
	light_source = 6,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
	on_rightclick = function(pos, _, clicker)
		if not clicker or not clicker.get_player_name then return end
		ranch.open_arena_ui(clicker:get_player_name())
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= ARENA_FORMSPEC or not fields then return end
	local pname = player and player.get_player_name and player:get_player_name()
	if not pname then return end
	if fields.quit or fields.close then return end
	for _, tier_id in ipairs(ranch.ARENA_ORDER) do
		if fields["arena_" .. tier_id] then
			local companion = load_companion(pname)
			if not companion then
				core.chat_send_player(pname,
					"You need a raised companion — hatch one at your shrine!")
				return
			end
			local won, msg = ranch.run_arena_match(player, companion, tier_id)
			core.chat_send_player(pname, msg)
			if won then
				companion = load_companion(pname) or companion
				core.show_formspec(pname, ARENA_FORMSPEC, arena_formspec(companion))
			end
			return
		end
	end
end)