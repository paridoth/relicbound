-- craftler_structures/shrines.lua — Milestone M40: Wilderness Shrines.
-- Four glowing interactive shrine nodes granting 45s co-op aura buffs on
-- right-click (clicker + teammates within 16 blocks), with a 120s per-node
-- recharge cooldown. Shrine buffs are read by craftler_rpg (XP/damage) and
-- craftler_structures' globalstep (regen); enemy kills cash in Fortune.

craftler_structures = rawget(_G, "craftler_structures") or {}
local S = craftler_structures

local BUFF_TIME = 45      -- seconds the blessing lasts
local RECHARGE_TIME = 120 -- per-node recharge cooldown (seconds)
local AURA_RADIUS = 16    -- co-op aura radius in blocks

-- Buff definitions consumed by craftler_rpg / regen globalstep.
local SHRINE_DEFS = {
	combat = {label = "Shrine of Fury", dmg_bonus = 4},
	xp = {label = "Shrine of Wisdom", xp_mult = 1.5},
	regen = {label = "Shrine of Vitality", regen = true},
	fortune = {label = "Shrine of Fortune", fortune = true},
}

-- player name -> {type = shrine_type, expires_at = expiry timestamp}
local active_buffs = {}
-- "shrine_type|(x,y,z)" -> last activation timestamp (per-node recharge)
local node_recharge = {}

---Returns the player's active shrine buff table or nil when expired/none.
function S.get_shrine_buff(player_name)
	local buff = active_buffs[player_name]
	if not buff then return nil end
	if buff.expires_at <= os.time() then
		active_buffs[player_name] = nil
		return nil
	end
	return buff
end

---Grant a shrine blessing: buffs the clicking player and any co-op
---teammates within 16 blocks for 45s. `pos`, when given, enforces the
---120s per-node recharge cooldown. Returns ok, message.
function S.activate_shrine(shrine_type, player, pos)
	local def = SHRINE_DEFS[shrine_type]
	if not def or type(player) ~= "table" then return false, "Unknown shrine." end

	-- Per-node 120s recharge gate (direct API calls without a position skip
	-- the gate so tests/commands can bless freely).
	local recharge_msg
	if pos then
		local key = shrine_type .. "|" .. core.pos_to_string(pos)
		local last = node_recharge[key]
		if last and os.time() - last < RECHARGE_TIME then
			recharge_msg = ("This %s is recharging — back in %ds.")
				:format(def.label, RECHARGE_TIME - (os.time() - last))
		else
			node_recharge[key] = os.time()
		end
	end
	if recharge_msg then return false, recharge_msg end

	-- Bless the clicker plus co-op teammates within the aura radius.
	local blessed = {player}
	if craftler_core and craftler_core.get_coop_allies then
		for _, ally in ipairs(
				craftler_core.get_coop_allies(player:get_player_name(),
					AURA_RADIUS)) do
			blessed[#blessed + 1] = ally
		end
	end
	local expiry = os.time() + BUFF_TIME
	for _, p in ipairs(blessed) do
		if p and p.get_player_name then
			active_buffs[p:get_player_name()] = {
				type = shrine_type,
				expires_at = expiry,
				dmg_bonus = def.dmg_bonus,
				xp_mult = def.xp_mult,
				regen = def.regen,
				fortune = def.fortune,
			}
		end
	end

	core.chat_send_all(("%s blazes to life! Its blessing lasts %ds.")
		:format(def.label, BUFF_TIME))
	return true, ("%s — blessed for %ds!")
end

-- Shrine nodes ----------------------------------------------------------------

local SHRINE_TYPES = {
	shrine_combat = "combat",
	shrine_xp = "xp",
	shrine_regen = "regen",
	shrine_fortune = "fortune",
}

for node_name, shrine_type in pairs(SHRINE_TYPES) do
	local def = SHRINE_DEFS[shrine_type]
	core.register_node("craftler_structures:" .. node_name, {
		description = def.label,
		-- Rune pillar facade crowned by a glowing reactor core.
		tiles = {"craftler_rune_pillar.png", "craftler_rune_pillar.png",
			"craftler_glow_core.png"},
		light_source = 13,
		paramtype = "light",
		groups = {cracky = 3, stone = 1, oddly_breakable_by_hand = 2,
			shrine = 1},
		on_rightclick = function(pos, _node, clicker)
			if not clicker or not clicker.get_player_name then return end
			local ok, msg = S.activate_shrine(shrine_type, clicker, pos)
			core.chat_send_player(clicker:get_player_name(), msg or "")
			if ok then
				core.sound_play("craftler_levelup", {pos = pos, gain = 0.5,
					max_hear_distance = 24}, true)
			end
		end,
	})
end

-- Shrine of Vitality regen tick: +1 HP every 3s while the buff lasts.
local next_regen_tick = {} -- player name -> next heal timestamp

core.register_globalstep(function(_dtime)
	local now = os.time()
	for _, p in ipairs(core.get_connected_players()) do
		local name = p:get_player_name()
		local buff = S.get_shrine_buff(name)
		if buff and buff.regen and p.get_hp then
			if not next_regen_tick[name] then
				next_regen_tick[name] = now + 3
			elseif now >= next_regen_tick[name] then
				next_regen_tick[name] = now + 3
				local hp = p:get_hp()
				if type(hp) == "number" and hp > 0 then
					p:set_hp(hp + 1)
				end
			end
		else
			next_regen_tick[name] = nil
		end
	end
end)

-- Wilderness mapgen: shrines occasionally rise from the wilds ---------------

local SHRINE_BIOMES = {"craftler_grassland", "craftler_pine_forest",
	"craftler_highlands"}

for node_name in pairs(SHRINE_TYPES) do
	core.register_decoration({
		name = "craftler_structures:wilds_" .. node_name,
		deco_type = "simple",
		shape = "single",
		height = 1,
		decoration = "craftler_structures:" .. node_name,
		place_on = {"craftler_core:grass", "craftler_core:dirt"},
		y_min = 2,
		y_max = 30000,
		biomes = SHRINE_BIOMES,
		fill_ratio = 0.0015, -- rare: roughly one shrine per ~650 chunks
	})
end

core.log("action", "craftler_structures wilderness shrines loaded")