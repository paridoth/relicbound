-- craftler_structures/traps.lua — M42: Vault Traps & Locked Relic Chests.
-- Neverwinter Nights-style pressure-plate Shock/Dart Traps plus Locked
-- Relic Chests opened via Trap Sense, a Tech >= 4 check, or a Scrap Lockpick.

craftler_structures = rawget(_G, "craftler_structures") or {}

local TRAP_DAMAGE = {shock = 4, dart = 3}
local TRAP_COOLDOWN_S = 3 -- per-player per-trap-type retrigger lockout
local PLATE_INTERVAL = 0.5

-- Per-player last-trigger timestamps (seconds), keyed "name.type".
local last_trigger = {}

local function now_s()
	return core.get_us_time() / 1e6
end

-- Normalize "shock"/"dart"/"shock_trap"/"dart_trap" -> "shock"|"dart"|nil.
local function normalize_trap_type(trap_type)
	local t = tostring(trap_type or ""):gsub("_trap$", "")
	if TRAP_DAMAGE[t] then return t end
	return nil
end

local function give_rewards(player, xp_amount, scrap_count)
	local inv = player:get_inventory()
	if inv and scrap_count > 0 then
		inv:add_item("main", "craftler_core:scrap " .. tostring(scrap_count))
	end
	if craftler_rpg and craftler_rpg.add_xp then
		craftler_rpg.add_xp(player:get_player_name(), xp_amount)
	end
end

-- Remove the trap node at `pos` (used when a trap is safely disarmed).
local function remove_trap_node(pos)
	core.swap_node(pos, {name = "air"})
end

---Trigger the pressure-plate trap at `pos` against `player`.
---Returns (triggered:bool, tag_or_msg:string).
function craftler_structures.trigger_trap(pos, player, trap_type)
	local ttype = normalize_trap_type(trap_type)
	if not ttype or not player or not pos then
		return false, "Unknown trap."
	end

	-- Ghost Mode explorers are never hurt.
	local name = player:get_player_name()
	if craftler_core and craftler_core.is_ghost
			and craftler_core.is_ghost(name) then
		return false, "ghost"
	end

	-- Trap Sense: detect the plate and disarm it safely for XP + scrap.
	if craftler_rpg and craftler_rpg.has_feat
			and craftler_rpg.has_feat(player, "trap_sense") then
		remove_trap_node(pos)
		give_rewards(player, 15, 1)
		core.chat_send_player(name,
			("[Trap Sense] You spot and disarm a %s Trap! +15 XP, +1 scrap.")
			:format(TRAP_DAMAGE[ttype] == 4 and "Shock" or "Dart"))
		return false, "disarmed"
	end

	-- Per-player cooldown so one plate can't shred the same player twice in
	-- 3 seconds while it re-arms.
	local key = name .. "." .. ttype
	if last_trigger[key] and now_s() - last_trigger[key] < TRAP_COOLDOWN_S then
		return false, "cooldown"
	end
	last_trigger[key] = now_s()

	-- Springs the trap: deal its damage.
	local dmg = TRAP_DAMAGE[ttype]
	local hp = (player.get_hp and player:get_hp()) or 20
	if player.set_hp then
		player:set_hp(math.max(0, hp - dmg))
	end
	core.sound_play("craftler_bolt", {pos = pos, gain = 0.8}, true)
	core.chat_send_player(name, ("A %s Trap crackles — you take %d damage!")
		:format(ttype == "shock" and "Shock" or "Dart", dmg))
	return true, "triggered"
end

---Disarm a trap cleanly via right-click with a Scrap Lockpick (consumes 1)
---or the Trap Sense feat. Returns ok, msg.
function craftler_structures.disarm_trap(pos, player, node)
	if not player then return false, "No player." end
	local name = player:get_player_name()

	local used_pick = false
	local wielded = (player.get_wielded_item ~= nil)
		and player:get_wielded_item()
	if wielded and wielded:get_name() == "craftler_structures:scrap_lockpick"
			and wielded:get_count() >= 1 then
		wielded:set_count(wielded:get_count() - 1)
		player:set_wielded_item(wielded)
		used_pick = true
	elseif craftler_rpg and craftler_rpg.has_feat
			and craftler_rpg.has_feat(player, "trap_sense") then
		used_pick = false -- Trap Sense disarms for free
	end
	if not (used_pick or (craftler_rpg and craftler_rpg.has_feat
			and craftler_rpg.has_feat(player, "trap_sense"))) then
		core.chat_send_player(name,
			"You need a Scrap Lockpick or the Trap Sense feat to disarm this.")
		return false, "no tools"
	end

	remove_trap_node(pos)
	give_rewards(player, 15, 1)
	core.chat_send_player(name,
		("Trap disarmed with %s! +15 XP, +1 scrap.")
		:format(used_pick and "a Scrap Lockpick" or "Trap Sense"))
	return true, "disarmed"
end

-- Pressure-plate traps --------------------------------------------------------

local function register_trap(name_suffix, trap_type)
	local desc = (trap_type == "shock") and "Shock Trap" or "Dart Trap"
	core.register_node("craftler_structures:" .. name_suffix, {
		description = desc,
		tiles = {trap_type == "shock" and "craftler_rusted_metal.png"
			or "craftler_grate.png"},
		drawtype = "nodebox",
		node_box = {
			type = "fixed",
			fixed = {-0.5, -0.5, -0.5, 0.5, -0.3125, 0.5}, -- floor plate
		},
		walkable = true,
		pointable = true,
		diggable = true,
		groups = {cracky = 2, oddly_breakable_by_hand = 2,
			craftler_trap = 1},
		-- Periodic plate check: any player standing on it springs the trap.
		on_construct = function(pos)
			core.get_node_timer(pos):start(PLATE_INTERVAL)
		end,
		on_timer = function(pos)
			for _, obj in ipairs(core.get_objects_inside_radius(pos, 1)) do
				if obj.is_player and obj:is_player() then
					craftler_structures.trigger_trap(pos, obj, trap_type)
				end
			end
			return true -- keep ticking while the plate exists
		end,
		on_rightclick = function(pos, node, clicker)
			craftler_structures.disarm_trap(pos, clicker, node)
		end,
	})
end

register_trap("shock_trap", "shock")
register_trap("dart_trap", "dart")

-- Scrap Lockpick ----------------------------------------------------------------

core.register_craftitem("craftler_structures:scrap_lockpick", {
	description = "Scrap Lockpick",
	inventory_image = "craftler_pick_scrap.png",
	on_place = function() end, -- never place it; use on chests/traps
})

core.register_craft({
	type = "shapeless",
	output = "craftler_structures:scrap_lockpick 1",
	recipe = {"craftler_core:scrap", "craftler_core:scrap"},
})

-- Locked Relic Chest --------------------------------------------------------------

local function has_lockpick(player)
	local inv = player:get_inventory()
	return inv and inv:remove_item("main",
		"craftler_structures:scrap_lockpick 1") ~= nil
end

---Unlock the Locked Relic Chest at `pos`. Returns ok, msg.
function craftler_structures.open_locked_chest(pos, player)
	if not player then return false, "No player." end
	local name = player:get_player_name()

	-- Already looted?
	local nd = core.get_node and core.get_node(pos)
	if nd and nd.param2 == 1 then
		core.chat_send_player(name, "This relic chest is already empty.")
		return false, "opened"
	end

	local can_open = craftler_rpg and craftler_rpg.has_feat
		and craftler_rpg.has_feat(player, "trap_sense")
	if not can_open and craftler_rpg and craftler_rpg.get_stats then
		can_open = (craftler_rpg.get_stats(player).tech or 0) >= 4
	end

	local used_pick = false
	if not can_open then
		-- Fall back to burning one Scrap Lockpick.
		if has_lockpick(player) then
			used_pick = true
			can_open = true
		end
	end

	if not can_open then
		core.chat_send_player(name,
			"This Locked Relic Chest is warded — you need Trap Sense, "
			.. "Tech >= 4, or a Scrap Lockpick.")
		return false, "locked"
	end

	-- Guaranteed weapon prize: tier-2 (Rare-ish) rarity roll, re-rolled if
	-- roll_loot happens to hand out an armor piece instead.
	local loot = craftler_rpg and craftler_rpg.roll_loot and craftler_rpg.roll_loot(2)
	for _ = 1, 8 do
		local n = loot and loot:get_name() or ""
		if loot and not n:find("armor", 1, true) then break end
		loot = craftler_rpg.roll_loot(2)
	end
	local inv = player:get_inventory()
	if loot and inv then
		inv:add_item("main", loot)
	end
	give_rewards(player, 35, 4)

	core.swap_node(pos, {name = "craftler_structures:locked_relic_chest",
		param2 = 1}) -- mark opened (still stands there, now empty)
	core.chat_send_player(name, ("The %s lock yields — the relic chest pops "
		.. "open! +%d XP%s."):format(used_pick and "Scrap Lockpick" or "ward",
		35, loot and ", rare prize claimed!" or ""))
	return true, "opened"
end

core.register_node("craftler_structures:locked_relic_chest", {
	description = "Locked Relic Chest",
	tiles = {"craftler_stash_vault.png"},
	drawtype = "nodebox",
	node_box = {
		type = "fixed",
		fixed = {-0.45, -0.5, -0.45, 0.45, 0.1875, 0.45},
	},
	groups = {cracky = 2, oddly_breakable_by_hand = 2, craftler_chest = 1},
	on_rightclick = function(pos, _node, clicker)
		craftler_structures.open_locked_chest(pos, clicker)
	end,
})

core.log("action", "craftler_structures: vault traps & relic chests loaded")