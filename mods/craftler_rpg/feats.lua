-- craftler_rpg/feats.lua: M41 — Passive Class Feats (Neverwinter Nights).
-- One Feat Point is unlocked every 3 levels; players spend them on any of
-- six passive feats from the sfinv Character tab. Learned feats persist in
-- player meta "feats" as a comma-separated id list.

local rpg = craftler_rpg

-- ---------------------------------------------------------------------------
-- Feat catalog
-- ---------------------------------------------------------------------------

rpg.FEATS = {
	dual_strike = {name = "Dual-Strike",
		desc = "15% chance for double weapon damage on hit."},
	trap_sense = {name = "Trap Sense",
		desc = "Detect & safely disarm vault traps; pick locked chests."},
	arcane_shield = {name = "Arcane Shield",
		desc = "Periodic 4-HP ward (every 15s) absorbs incoming damage."},
	master_scavenger = {name = "Master Scavenger",
		desc = "+2 bonus scrap when opening loot crates."},
	pack_mule = {name = "Pack Mule",
		desc = "+25% loot rarity luck from crates."},
	battle_medic = {name = "Battle Medic",
		desc = "Stimpaks also heal co-op allies within 12 blocks (+6 HP)."},
}

-- Stable display order for the Character tab.
rpg.FEAT_ORDER = {"dual_strike", "trap_sense", "arcane_shield",
	"master_scavenger", "pack_mule", "battle_medic"}

-- Arcane Shield tuning.
local WARD_HP_PER_TICK = 4
local WARD_TICK_SECONDS = 15
local WARD_HP_CAP = 20

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

---Learned feats as a {feat_id = true} set (persisted, comma-separated).
function rpg.get_feats(player)
	local learned = {}
	if not player or type(player.get_meta) ~= "function" then return learned end
	for id in player:get_meta():get_string("feats"):gmatch("[^,]+") do
		learned[id] = true
	end
	return learned
end

local function save_feats(player, learned)
	local ids = {}
	for id in pairs(learned) do
		if rpg.FEATS[id] then ids[#ids + 1] = id end
	end
	table.sort(ids)
	player:get_meta():set_string("feats", table.concat(ids, ","))
end

---Unspent feat points: one per 3 levels minus feats already learned.
function rpg.get_feat_points(player)
	local stats = rpg.get_stats(player)
	local learned_count = 0
	for _ in pairs(rpg.get_feats(player)) do
		learned_count = learned_count + 1
	end
	return math.max(0, math.floor(stats.level / 3) - learned_count)
end

---True when the player has learned `feat_id`.
function rpg.has_feat(player, feat_id)
	if not player or type(player.get_meta) ~= "function" then return false end
	return rpg.get_feats(player)[feat_id] == true
end

---Spend one point to learn a passive feat. Returns (true, msg) / (false, err).
function rpg.learn_feat(player, feat_id)
	if type(player) ~= "table" or type(player.get_meta) ~= "function" then
		return false, "Player not found."
	end
	local def = rpg.FEATS[feat_id]
	if not def then return false, "Unknown feat." end
	if rpg.has_feat(player, feat_id) then
		return false, def.name .. " is already learned."
	end
	if rpg.get_feat_points(player) < 1 then
		return false, "No feat points left (earn one every 3 levels)."
	end
	local learned = rpg.get_feats(player)
	learned[feat_id] = true
	save_feats(player, learned)
	return true, ("Feat learned: %s — %s"):format(def.name, def.desc)
end

---True when the player's Trap Sense lets them disarm vault traps & chests.
function rpg.can_disarm_traps(player)
	return rpg.has_feat(player, "trap_sense")
end

-- ---------------------------------------------------------------------------
-- Passive hooks: Dual-Strike
-- ---------------------------------------------------------------------------

-- Wrap rpg.weapon_damage so Dual-Strike players have a 15% chance to deal
-- double damage on every hit (bolt projectiles route through this helper).
local base_weapon_damage = rpg.weapon_damage
function rpg.weapon_damage(itemstack, player)
	local dmg = base_weapon_damage(itemstack, player)
	if dmg and dmg > 0 and rpg.has_feat(player, "dual_strike")
			and math.random(100) <= 15 then
		return dmg * 2
	end
	return dmg
end

-- ---------------------------------------------------------------------------
-- Passive hooks: Battle Medic (Stimpak ally heal)
-- ---------------------------------------------------------------------------

local stimpak_def = core.registered_items["craftler_rpg:stimpak"]
if stimpak_def then
	local orig_use = stimpak_def.on_use
	local function patched_use(itemstack, player)
		local result = orig_use(itemstack, player)
		if rpg.has_feat(player, "battle_medic") and player:get_pos() then
			for _, obj in ipairs(core.get_objects_inside_radius(
					player:get_pos(), 12)) do
				if obj ~= player and obj:is_player() then
					local props = obj:get_properties()
					local max_hp = (props and props.hp_max) or 20
					obj:set_hp(math.min(max_hp, obj:get_hp() + 6))
				end
			end
		end
		return result
	end
	if core.override_item then
		core.override_item("craftler_rpg:stimpak", {
			on_use = patched_use,
			on_secondary_use = patched_use,
		})
	else
		rawset(stimpak_def, "on_use", patched_use)
		rawset(stimpak_def, "on_secondary_use", patched_use)
	end
end

-- ---------------------------------------------------------------------------
-- Passive hooks: Master Scavenger & Pack Mule (loot crate wrap)
-- ---------------------------------------------------------------------------

local crate_def = core.registered_nodes["craftler_rpg:loot_crate"]
if crate_def then
	local orig_open = crate_def.on_rightclick
	local function patched_open(pos, node, clicker)
		if not clicker or not clicker.get_player_name then
			return orig_open(pos, node, clicker)
		end
		-- Pack Mule: +25% luck shifts the crate one rarity tier up.
		local saved_tier = node.param2
		if rpg.has_feat(clicker, "pack_mule")
				and math.random(100) <= 25 then
			node.param2 = math.min(3, (node.param2 or 1) + 1)
		end
		orig_open(pos, node, clicker)
		node.param2 = saved_tier
		-- Master Scavenger: +2 bonus scrap straight into the inventory.
		if rpg.has_feat(clicker, "master_scavenger") then
			local inv = clicker:get_inventory()
			if inv and inv:room_for_item("main", "craftler_core:scrap 2") then
				inv:add_item("main", ItemStack("craftler_core:scrap 2"))
			end
		end
	end
	if core.override_node then
		core.override_node("craftler_rpg:loot_crate",
			{on_rightclick = patched_open})
	else
		rawset(crate_def, "on_rightclick", patched_open)
	end
end

-- ---------------------------------------------------------------------------
-- Passive hooks: Arcane Shield (periodic ward + damage absorption)
-- ---------------------------------------------------------------------------

local ward_accum = {} -- player name -> seconds until the next ward tick

core.register_globalstep(function(dtime)
	for _, player in ipairs(core.get_connected_players()) do
		local name = player:get_player_name()
		if rpg.has_feat(player, "arcane_shield") then
			local t = (ward_accum[name] or 0) + dtime
			if t >= WARD_TICK_SECONDS then
				t = 0
				local meta = player:get_meta()
				local ward = math.min(WARD_HP_CAP,
					meta:get_int("ward_hp") + WARD_HP_PER_TICK)
				meta:set_int("ward_hp", ward)
				core.chat_send_player(name,
					("[Feat] Arcane Shield flares up (ward %d HP)."):format(ward))
			end
			ward_accum[name] = t
		else
			ward_accum[name] = nil
		end
	end
end)

core.register_on_leaveplayer(function(player)
	ward_accum[player:get_player_name()] = nil
end)

-- Arcane ward soaks incoming damage before health is touched (chains after
-- armor.lua's mitigation handler, which runs first).
core.register_on_player_hpchange(function(player, hp_change)
	if not player or hp_change >= 0 then return hp_change end
	if not rpg.has_feat(player, "arcane_shield") then return hp_change end
	local meta = player:get_meta()
	local ward = meta:get_int("ward_hp")
	if ward <= 0 then return hp_change end
	local absorbed = math.min(ward, -hp_change)
	meta:set_int("ward_hp", ward - absorbed)
	core.chat_send_player(player:get_player_name(),
		("[Feat] Arcane Shield absorbs %d damage!"):format(absorbed))
	return hp_change + absorbed
end)

-- Fresh wards for Battle Medic-less shield users start empty; the first tick
-- grants 4 HP within 15s of joining. Nothing else to do on join.

core.log("action", "craftler_rpg feats subsystem loaded")