-- craftler_core/radio.lua — M44: Field Radio (Fallout).
-- Craftable Field Radio that broadcasts live faction diplomacy news, Chronicle
-- world info, and nearby uncharted-ruin / bounty-patrol alerts. Zero-typing:
-- right-click the item in hand, press the quickmenu button, or use /radio.

craftler_core = rawget(_G, "craftler_core") or {}

---Build a formatted multi-line broadcast string for `player`. Includes live
---faction diplomacy status (when craftler_factions is loaded), the Chronicle
---world name & current epoch (when craftler_lore is loaded), and a nearby
---uncharted ruin or radiant bounty alert with coordinates.
function craftler_core.radio_broadcast(player)
	local lines = {"=== PIP-BOY FIELD RADIO — VAULT-NET 76.4 ==="}

	-- Faction diplomacy news & standing (craftler_factions).
	if craftler_factions and craftler_factions.get_relations then
		local rel = craftler_factions.get_relations() or {}
		local world = craftler_lore and craftler_lore.get_world
			and craftler_lore.get_world()
		local names = {}
		for _, fac in ipairs(world and world.factions or {}) do
			names[fac.id] = fac.name
		end
		local found = false
		for key, state in pairs(rel) do
			if state == "War" or state == "Alliance" then
				local id_a, id_b = key:match("^([^:]+):(.+)$")
				lines[#lines + 1] = ("[NEWS] %s <-> %s: %s!"):format(
					names[id_a] or id_a or "?",
					names[id_b] or id_b or "?", state)
				found = true
			end
		end
		if not found then
			lines[#lines + 1] = "[NEWS] Truces hold — no active wars "
				.. "or alliances on the wire."
		end
		if player and craftler_factions.get_rep then
			for _, fac in ipairs(world and world.factions or {}) do
				local rep = craftler_factions.get_rep(
					player:get_player_name(), fac.id)
				lines[#lines + 1] = ("[STANDING] %s: %d (%s)"):format(
					fac.name, rep, craftler_factions.get_stance(rep))
			end
		end
	end

	-- Chronicle world name & current epoch (craftler_lore).
	if craftler_lore and craftler_lore.get_world then
		local ok, w = pcall(craftler_lore.get_world)
		if ok and type(w) == "table" and w.world_name then
			local epoch = "Wasteland Age"
			for _, ep in ipairs(w.epochs or {}) do
				epoch = ep.name -- last defined epoch = the present day
			end
			lines[#lines + 1] = ("[CHRONICLE] Broadcasting from %s — "
				.. "the %s of the wasteland."):format(w.world_name, epoch)
		end
	end

	-- Nearby uncharted ruin alert (coordinates), from tracked landmarks.
	local ruin_line = nil
	if craftler_structures and craftler_structures.get_landmarks then
		local here = player and player.get_pos and player:get_pos()
		local best, best_dist
		for _, lm in ipairs(craftler_structures.get_landmarks() or {}) do
			if lm.kind == "ruin" or lm.kind == "bunker"
					or lm.kind == "vault" then
				local d = here and math.max(
					math.abs((lm.x or 0) - here.x),
					math.abs((lm.z or 0) - here.z)) or math.abs(lm.x or 0)
				if not best_dist or d < best_dist then
					best, best_dist = lm, d
				end
			end
		end
		if best then
			if best_dist then
				ruin_line = ("[SCAN] Uncharted %s detected at (%d, %d, %d)"
					.. " — ~%d blocks away"):format(
					best.kind, best.x or 0, best.y or 0, best.z or 0,
					best_dist)
			else
				ruin_line = ("[SCAN] Uncharted %s detected at (%d, %d, %d)")
				:format(best.kind, best.x or 0, best.y or 0, best.z or 0)
			end
		end
	end
	if not ruin_line then
		-- No landmarks yet: sweep with a deterministic pseudo-offset so the
		-- radio always has something to report.
		local rng = PseudoRandom(76)
		local base = (player and player.get_pos and player:get_pos())
			or {x = 0, y = 0, z = 0}
		ruin_line = ("[SCAN] Uncharted ruin signature at (%d, %d, %d)")
			:format(
				math.floor(base.x) + rng:next(40, 160),
				math.floor(base.y or 0),
				math.floor(base.z) + rng:next(-80, 80))
	end
	lines[#lines + 1] = ruin_line

	-- Radiant bounty alert for deeply hostile players.
	if player and craftler_factions and craftler_factions.get_rep
			and craftler_lore and craftler_lore.get_world then
		local ok, world = pcall(craftler_lore.get_world)
		if ok and type(world) == "table" then
			for _, fac in ipairs(world.factions or {}) do
				if craftler_factions.get_rep(
						player:get_player_name(), fac.id) < -25 then
					lines[#lines + 1] = ("[BOUNTY] %s patrols have a radiant "
						.. "bounty on YOUR head — keep your head down!")
						:format(fac.name)
					break
				end
			end
		end
	end

	lines[#lines + 1] = "--- END TRANSMISSION ---"
	return table.concat(lines, "\n")
end

---Show the live broadcast to a player: chat message + clean formspec.
function craftler_core.show_radio(player)
	if not player then return end
	local name = player:get_player_name()
	local msg = craftler_core.radio_broadcast(player)
	core.chat_send_player(name, msg)
	core.show_formspec(name, "craftler_core:radio",
		"formspec_version[3]"
		.. "size[9.6,5.6]"
		.. "label[0.4,0.3;Field Radio — Vault-Net 76.4]"
		.. "textarea[0.4,1.0;9.0,4.2;;broadcast;"
		.. core.formspec_escape(msg) .. "]"
		.. "button[3.8,5.0;2.0,0.7;;Close]")
end

-- Item -----------------------------------------------------------------------

core.register_craftitem("craftler_core:field_radio", {
	description = "Field Radio — Right-Click for Broadcast",
	inventory_image = "craftler_scrap.png",
	on_use = function(itemstack, player)
		craftler_core.show_radio(player)
		return itemstack
	end,
	on_secondary_use = function(itemstack, player)
		craftler_core.show_radio(player)
		return itemstack
	end,
})

-- Recipe: 3 scrap + 1 glow core (node).
core.register_craft({
	type = "shapeless",
	output = "craftler_core:field_radio",
	recipe = {
		"craftler_structures:glow_core",
		"craftler_core:scrap",
		"craftler_core:scrap",
		"craftler_core:scrap",
	},
})

-- /radio chat shortcut.
core.register_chatcommand("radio", {
	description = "Tune the Field Radio for live faction & ruin broadcasts",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		craftler_core.show_radio(player)
		return true, "Radio tuned — check your chat & pip-boy screen."
	end,
})

-- The radio formspec has a Close button; just swallow its events.
core.register_on_player_receive_fields(function(_player, formname, _fields)
	if formname ~= "craftler_core:radio" then return end
	return true
end)

core.log("action", "craftler_core: field radio loaded (M44)")