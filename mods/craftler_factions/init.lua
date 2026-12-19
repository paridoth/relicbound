-- craftler_factions: faction diplomacy and reputation for Craftler
-- Tracks per-player reputation (-100..100) with each world faction,
-- exposes an API for other mods (e.g. craftler_npc), and adds an sfinv
-- diplomacy page to the player inventory.

craftler_factions = {}

local META_PREFIX = "rep_"

-- ---------------------------------------------------------------------------
-- Reputation API
-- ---------------------------------------------------------------------------

---Returns the player's reputation with a faction (-100..100, default 0).
function craftler_factions.get_rep(player_name, faction_id)
	local player = core.get_player_by_name(player_name)
	if not player then return 0 end
	return player:get_meta():get_int(META_PREFIX .. faction_id)
end

---Adjusts the player's reputation with a faction. Clamps to [-100, 100]
---and returns the new reputation value.
function craftler_factions.add_rep(player_name, faction_id, delta)
	local player = core.get_player_by_name(player_name)
	if not player then return nil end
	local meta = player:get_meta()
	local rep = meta:get_int(META_PREFIX .. faction_id) + (delta or 0)
	if rep < -100 then rep = -100 end
	if rep > 100 then rep = 100 end
	meta:set_int(META_PREFIX .. faction_id, rep)
	return rep
end

---Maps a reputation score to a diplomatic stance.
function craftler_factions.get_stance(rep)
	if rep < -25 then return "Hostile" end
	if rep < 10 then return "Wary" end
	if rep < 50 then return "Friendly" end
	return "Allied"
end

-- ---------------------------------------------------------------------------
-- sfinv page: Diplomacy
-- ---------------------------------------------------------------------------

sfinv.register_page("craftler_factions:diplomacy", {
	title = "Factions",
	get = function(self, player, context)
		local world = craftler_lore.get_world()
		local player_name = player:get_player_name()

		local lines = {
			"== Faction Diplomacy ==",
			"",
		}
		for _, fac in ipairs(world.factions) do
			local rep = craftler_factions.get_rep(player_name, fac.id)
			local stance = craftler_factions.get_stance(rep)
			lines[#lines + 1] = ("• %s — %s"):format(fac.name, fac.ideology)
			lines[#lines + 1] = ("  Leader: %s"):format(fac.leader)
			lines[#lines + 1] = ("  Ethos: %s"):format(fac.ethos)
			lines[#lines + 1] = ("  Your reputation: %d (%s)"):format(rep, stance)
			lines[#lines + 1] = ""
		end

		local text = table.concat(lines, "\n")
		return sfinv.make_formspec(player, context,
			"textarea[0.3,0.4;9.4,8.6;;Factions;"
			.. core.formspec_escape(text) .. "]", false)
	end,
})

core.log("action", "craftler_factions loaded")