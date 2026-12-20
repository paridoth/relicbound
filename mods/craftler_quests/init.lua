-- craftler_quests: procedural faction quests for Relicbound.
-- Factions offer hunt-style quests (kill N of an enemy). Progress is tracked
-- in player meta, rewards flow through craftler_rpg (XP) and
-- craftler_factions (reputation), and a sfinv page + /quests command let the
-- player check their log.

craftler_quests = {}
local quests_api = craftler_quests

local META_KEY = "craftler_quests"

-- Quest templates offered by factions.
local QUEST_TEMPLATES = {
	{title = "Clear Vault Bots", target = "craftler_rpg:vault_bot"},
	{title = "Purge Stone Guardians", target = "craftler_rpg:stone_guardian"},
	{title = "Drive Back Raiders", target = "craftler_rpg:wasteland_raider"},
}

local QUEST_COUNT = 2
local XP_REWARD = 120
local REP_REWARD = 15

-- ---------------------------------------------------------------------------
-- Persistence helpers (quests stored as a serialized table in player meta)
-- ---------------------------------------------------------------------------

---Returns the player's quest list ({list = {...}, completed = n}).
local function load_quest_data(player_name)
	local player = core.get_player_by_name(player_name)
	if not player then return nil end
	local raw = player:get_meta():get_string(META_KEY)
	local data = nil
	if raw and raw ~= "" then
		data = core.deserialize(raw)
	end
	if type(data) ~= "table" then
		data = {list = {}, completed = 0}
	end
	if type(data.list) ~= "table" then data.list = {} end
	data.completed = tonumber(data.completed) or 0
	return data
end

---Persists the quest data back into player meta.
local function save_quest_data(player_name, data)
	local player = core.get_player_by_name(player_name)
	if not player then return end
	player:get_meta():set_string(META_KEY, core.serialize(data))
end

-- ---------------------------------------------------------------------------
-- API
-- ---------------------------------------------------------------------------

---Generates a procedural quest for a faction and notifies the player.
function quests_api.offer_random(player_name, faction_id, faction_name)
	local data = load_quest_data(player_name)
	if not data then return end

	local template = QUEST_TEMPLATES[math.random(#QUEST_TEMPLATES)]
	local quest = {
		title = template.title,
		target = template.target,
		faction_id = faction_id or "neutral",
		faction_name = faction_name or "Wastelanders",
		count = QUEST_COUNT,
		progress = 0,
		done = false,
		xp_reward = XP_REWARD,
		rep_reward = REP_REWARD,
	}

	table.insert(data.list, quest)
	save_quest_data(player_name, data)

	core.chat_send_player(player_name, ("[Quest] %s asks you to: %s — kill %d x %s "
		.. "(Reward: %d XP, +%d rep with %s). /quests to review."):format(
		faction_name or "The Wastelanders", quest.title, quest.count,
		quest.target, quest.xp_reward, quest.rep_reward, quest.faction_name))
end

---Increments progress on any active quest matching the killed mob; completes
---quests that reach their target count and pays out rewards.
function quests_api.on_enemy_killed(player_name, mob_name)
	local data = load_quest_data(player_name)
	if not data then return end

	local changed = false
	for _, quest in ipairs(data.list) do
		if not quest.done and quest.target == mob_name then
			quest.progress = (quest.progress or 0) + 1
			changed = true
			if quest.progress >= quest.count then
				quest.done = true
				data.completed = data.completed + 1
				core.chat_send_player(player_name, ("[Quest] Complete: %s!"):format(
					quest.title))
				if craftler_rpg and craftler_rpg.add_xp then
					craftler_rpg.add_xp(player_name, quest.xp_reward)
				end
				if craftler_factions and craftler_factions.add_rep then
					craftler_factions.add_rep(player_name,
						quest.faction_id or "neutral", quest.rep_reward)
				end
			else
				core.chat_send_player(player_name, ("[Quest] %s: %d/%d"):format(
					quest.title, quest.progress, quest.count))
			end
		end
	end

	if changed then
		save_quest_data(player_name, data)
	end
end

---Renders a human-readable list of the player's quests.
function quests_api.format_quest_log(player_name)
	local data = load_quest_data(player_name)
	if not data then return "No quest log." end

	local lines = {"== Quest Log =="}
	local active = 0
	for _, quest in ipairs(data.list) do
		if not quest.done then
			active = active + 1
			lines[#lines + 1] = ("• %s [%s]: %d/%d %s"):format(
				quest.title, quest.faction_name or "?", quest.progress or 0,
				quest.count, quest.target)
			lines[#lines + 1] = ("  Reward: %d XP, +%d rep"):format(
				quest.xp_reward, quest.rep_reward)
		end
	end
	lines[#lines + 1] = ("Completed quests: %d"):format(data.completed)
	if active == 0 then
		lines[#lines + 1] = "(no active quests — ask a faction NPC for work)"
	end
	return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------------
-- sfinv page: Quest log
-- ---------------------------------------------------------------------------

sfinv.register_page("craftler_quests:log", {
	title = "Quests",

	get = function(self, player, context)
		local text = quests_api.format_quest_log(player:get_player_name())
		return sfinv.make_formspec(player, context,
			"textarea[0.3,0.3;7.8,8.0;;Quests;"
			.. core.formspec_escape(text) .. "]", false)
	end,
})

-- ---------------------------------------------------------------------------
-- /quests chat command
-- ---------------------------------------------------------------------------

core.register_chatcommand("quests", {
	description = "Show your active quests and completed count.",
	params = "",
	func = function(name)
		return true, quests_api.format_quest_log(name)
	end,
})

core.log("action", "craftler_quests loaded")