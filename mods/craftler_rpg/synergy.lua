-- craftler_rpg/synergy.lua: Tech x Magic synergy subsystem.
--   * Arcane Altar node: right-click formspec that crafts magic-leaning gear
--     (Arcane Staff, Tome of Aether Flight, Lore Elixir, Overcharge Aura)
--     with scrap / rad_crystal costs.
--   * Tesla Defense Turret node: every 2s zaps the nearest hostile mob within
--     12 blocks for 5 damage (8 while an Overcharge Aura is active).
--   * Two synergy items (+ /give_synergy): "Overcharge Spell" (20s buff
--     boosting Tech weapons & turrets) and "Arcane Capacitor" (20s buff
--     adding +4 AoE lightning splash to Magic staffs/skills), both applied
--     to the user and nearby co-op allies.

local rpg = craftler_rpg

local SCRAP = "craftler_core:scrap"
local RAD_CRYSTAL = "craftler_core:rad_crystal"
local BUFF_TIME = 20 -- seconds

local function make_stack(s)
	local ctor = rawget(_G, "ItemStack") or core.ItemStack
	return ctor(s)
end

local HOSTILE_PREFIXES = {"craftler_rpg:", "mobs_monster:"}

local function is_hostile_obj(obj)
	if not obj or obj:is_player() then return false end
	local ent = obj.get_luaentity and obj:get_luaentity()
	local name = ent and ent.name
	if type(name) ~= "string" then return false end
	for _, p in ipairs(HOSTILE_PREFIXES) do
		if name:sub(1, #p) == p then return true end
	end
	return false
end

-- ---------------------------------------------------------------------------
-- Buff bookkeeping (player name -> expiry timestamp)
-- ---------------------------------------------------------------------------

local overcharge_until = {}
local capacitor_until = {}

---True while the player's Overcharge Aura buff is still active.
function rpg.is_overcharged(name)
	return (overcharge_until[name] or 0) > os.time()
end

---Extra AoE lightning damage from the Arcane Capacitor buff (0 or +4).
function rpg.get_magic_splash(name)
	if (capacitor_until[name] or 0) > os.time() then
		return 4
	end
	return 0
end

---Apply a timed buff to `user` and nearby co-op allies.
local function aura_buff(store, user)
	local name = user:get_player_name()
	store[name] = os.time() + BUFF_TIME
	if craftler_core and craftler_core.get_coop_allies then
		for _, ally in ipairs(craftler_core.get_coop_allies(name)) do
			store[ally:get_player_name()] = os.time() + BUFF_TIME
		end
	end
end

-- ---------------------------------------------------------------------------
-- Synergy items
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_rpg:spell_overcharge", {
	description = "Overcharge Spell",
	inventory_image = "craftler_overcharge.png",
	on_use = function(itemstack, user)
		if not user then return itemstack end
		aura_buff(overcharge_until, user)
		core.chat_send_player(user:get_player_name(),
			"[Synergy] Overcharge Aura! Tech weapons & turrets surge for 20s.")
		itemstack:take_item(1)
		return itemstack
	end,
	on_secondary_use = function(itemstack, user)
		if not user then return itemstack end
		aura_buff(overcharge_until, user)
		core.chat_send_player(user:get_player_name(),
			"[Synergy] Overcharge Aura! Tech weapons & turrets surge for 20s.")
		itemstack:take_item(1)
		return itemstack
	end,
})

core.register_craftitem("craftler_rpg:tech_capacitor", {
	description = "Arcane Capacitor",
	inventory_image = "craftler_capacitor.png",
	on_use = function(itemstack, user)
		if not user then return itemstack end
		aura_buff(capacitor_until, user)
		core.chat_send_player(user:get_player_name(),
			"[Synergy] Arcane Capacitor! Magic staffs & skills splash "
			.. "+4 lightning for 20s.")
		itemstack:take_item(1)
		return itemstack
	end,
	on_secondary_use = function(itemstack, user)
		if not user then return itemstack end
		aura_buff(capacitor_until, user)
		core.chat_send_player(user:get_player_name(),
			"[Synergy] Arcane Capacitor! Magic staffs & skills splash "
			.. "+4 lightning for 20s.")
		itemstack:take_item(1)
		return itemstack
	end,
})

core.register_chatcommand("give_synergy", {
	description = "Receive Tech x Magic synergy items (Overcharge Spell + "
		.. "Arcane Capacitor)",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		player:get_inventory():add_item("main",
			"craftler_rpg:spell_overcharge")
		player:get_inventory():add_item("main",
			"craftler_rpg:tech_capacitor")
		return true, "Synergy items added to your inventory."
	end,
})

-- ---------------------------------------------------------------------------
-- Arcane Altar (magic crafting node)
-- ---------------------------------------------------------------------------

---Counts one material in the player's main inventory.
local function count_item(player, name)
	local inv = player:get_inventory()
	if not inv then return 0 end
	local n = 0
	for _, stack in ipairs(inv:get_list("main") or {}) do
		if stack:get_name() == name then
			n = n + stack:get_count()
		end
	end
	return n
end

---Removes `cost` of a material from the player's main inventory.
local function take_item(player, name, cost)
	if cost <= 0 then return true end
	local inv = player:get_inventory()
	if not inv or not inv:contains_item("main", name .. " " .. cost) then
		return false
	end
	inv:remove_item("main", name .. " " .. cost)
	return true
end

-- Altar recipes: {label, scrap cost, rad_crystal cost, item to give}.
local ALTAR_RECIPES = {
	altar_staff = {label = "Arcane Staff", scrap = 6, crystal = 1,
		give = "craftler_rpg:arcane_staff"},
	altar_tome = {label = "Tome of Aether Flight", scrap = 3, crystal = 2,
		give = "craftler_travel:tome_flight"},
	altar_elixir = {label = "Lore Elixir", scrap = 4, crystal = 0,
		give = "craftler_rpg:xp_elixir"},
	altar_overcharge = {label = "Overcharge Aura (spell)", scrap = 5,
		crystal = 2, give = "craftler_rpg:spell_overcharge"},
	altar_capacitor = {label = "Arcane Capacitor", scrap = 5,
		crystal = 2, give = "craftler_rpg:tech_capacitor"},
}

local function altar_formspec(player)
	return ("size[8,8]" ..
		"style_type[label;textcolor=#B48CE2]" ..
		"label[0.5,0.3;Arcane Altar — Tech x Magic Synthesis]" ..
		("label[0.5,1.1;Scrap: %d  Rad Crystal: %d]")
			:format(count_item(player, SCRAP),
				count_item(player, RAD_CRYSTAL)) ..
		"button[0.5,1.9;6.5,0.95;altar_staff;Arcane Staff (6 scrap + 1 crystal)]" ..
		"button[0.5,3.0;6.5,0.95;altar_tome;Tome of Aether Flight (3 scrap + 2 crystal)]" ..
		"button[0.5,4.1;6.5,0.95;altar_elixir;Lore Elixir (4 scrap)]" ..
		"button[0.5,5.2;6.5,0.95;altar_overcharge;Overcharge Aura spell (5 scrap + 2 crystal)]" ..
		"button[0.5,6.3;6.5,0.95;altar_capacitor;Arcane Capacitor (5 scrap + 2 crystal)]")
end

core.register_node("craftler_rpg:arcane_altar", {
	description = "Arcane Altar",
	tiles = {"craftler_arcane_altar.png"},
	is_ground_content = false,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
	light_source = 7,

	on_rightclick = function(_pos, _node, clicker)
		if clicker and clicker:is_player() then
			core.show_formspec(clicker:get_player_name(),
				"craftler_rpg:altar", altar_formspec(clicker))
		end
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_rpg:altar" then return end
	if not player or not player:is_player() then return end
	local name = player:get_player_name()
	local refreshed = false
	for field, recipe in pairs(ALTAR_RECIPES) do
		if fields[field] then
			local inv = player:get_inventory()
			if count_item(player, SCRAP) < recipe.scrap
					or count_item(player, RAD_CRYSTAL) < recipe.crystal then
				core.chat_send_player(name,
					"The altar flickers — not enough materials!")
			elseif not core.registered_items[recipe.give] then
				core.chat_send_player(name,
					"The altar refuses: item module not loaded!")
			else
				local stack = make_stack(recipe.give)
				if not stack or not inv:room_for_item("main", stack) then
					core.chat_send_player(name,
						"The altar refuses: your pack is full!")
				elseif take_item(player, SCRAP, recipe.scrap)
						and take_item(player, RAD_CRYSTAL, recipe.crystal) then
					inv:add_item("main", stack)
					core.chat_send_player(name,
						("The altar hums; you receive a %s.")
						:format(recipe.label))
				end
			end
			refreshed = true
		end
	end
	if refreshed then
		core.show_formspec(name, "craftler_rpg:altar",
			altar_formspec(player))
	end
end)

-- ---------------------------------------------------------------------------
-- Tesla Defense Turret (zaps hostiles every 2s via node timer + ABM)
-- ---------------------------------------------------------------------------

local function turret_zap(pos)
	if not pos then return end
	if core.get_node_or_nil(pos) and core.get_node(pos).name ~= "craftler_rpg:tech_turret" then
		return
	end

	-- Nearest hostile mob within 12 blocks (never zaps friendly villagers/pets/livestock).
	local best, best_dist
	for _, obj in ipairs(core.get_objects_inside_radius(pos, 12)) do
		if is_hostile_obj(obj) and (obj:get_hp() or 0) > 0 then
			local opos = obj:get_pos()
			if opos then
				local dist = vector.distance(pos, opos)
				if not best_dist or dist < best_dist then
					best, best_dist = obj, dist
				end
			end
		end
	end
	if not best then return end

	-- 8 damage while an Overcharge Aura is active near the turret, else 5.
	local dmg = 5
	local nearest_player
	for _, p in ipairs(core.get_connected_players()) do
		nearest_player = nearest_player or p
		if rpg.is_overcharged and rpg.is_overcharged(p:get_player_name()) then
			local ppos = p:get_pos()
			if ppos and vector.distance(pos, ppos) <= 24 then
				dmg = 8
				nearest_player = p
				break
			end
		end
	end

	best:punch(nearest_player or best, 1.0, {full_punch_interval = 1.0,
		damage_groups = {fleshy = dmg}})
	core.add_particle({
		pos = vector.add(pos, {x = 0, y = 0.5, z = 0}),
		velocity = {x = 0, y = 0, z = 0},
		expirationtime = 0.4,
		size = 3,
		collisiondetection = false,
		texture = "craftler_bolt.png",
	})
end

core.register_node("craftler_rpg:tech_turret", {
	description = "Tesla Defense Turret",
	tiles = {"craftler_tech_turret.png"},
	is_ground_content = false,
	groups = {cracky = 2, oddly_breakable_by_hand = 1},
	light_source = 5,

	after_place_node = function(pos)
		core.get_node_timer(pos):start(2)
	end,

	on_timer = function(pos)
		turret_zap(pos)
		return true -- repeat every 2s
	end,
})

-- Re-arm turret timers after chunk reloads / server restarts.
core.register_abm({
	label = "craftler_rpg:tech_turret_timer",
	nodenames = {"craftler_rpg:tech_turret"},
	interval = 10,
	chance = 2,
	action = function(pos)
		core.get_node_timer(pos):start(2)
	end,
})

-- Crafting recipes for the synergy nodes.
core.register_craft({
	output = "craftler_rpg:arcane_altar",
	recipe = {
		{"craftler_core:rad_crystal", "craftler_core:scrap",
			"craftler_core:rad_crystal"},
		{"craftler_core:scrap", "craftler_core:cobble", "craftler_core:scrap"},
		{"craftler_core:cobble", "craftler_core:cobble", "craftler_core:cobble"},
	},
})

core.register_craft({
	output = "craftler_rpg:tech_turret",
	recipe = {
		{"craftler_core:scrap", "craftler_core:rad_crystal", "craftler_core:scrap"},
		{"craftler_core:scrap", "craftler_core:cobble", "craftler_core:scrap"},
		{"craftler_core:cobble", "craftler_structures:glow_core", "craftler_core:cobble"},
	},
})

core.log("action", "craftler_rpg synergy subsystem loaded")