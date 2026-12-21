-- M43 — Wilderness Campfires & Well-Rested Buff (Neverwinter Nights).
--
-- Craftable `craftler_core:campfire` node: right-click it to rest, heal to
-- full HP (plus nearby co-op teammates), cook berries/raw meat into hearty
-- rations, and gain the 5-minute Well-Rested (+15% XP) buff.

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)
core.log("action", "craftler_core: campfire subsystem loading from " .. modpath)

local CAMPFIRE_REST_SECONDS = 300 -- 5 minutes
local WELL_RESTEDED_XP_MULT = 1.15
local TEAMMATE_RADIUS = 10

-- Per-player Well-Rested buff: name -> {expires_at = us, xp_mult = float}.
local well_rested = {}

---Returns the active Well-Rested buff for a player or nil when expired:
---{expires_at = <us timestamp>, xp_mult = 1.15}.
function craftler_core.get_well_rested(player_name)
	local buff = well_rested[player_name]
	if not buff then return nil end
	if core.get_us_time() >= buff.expires_at then
		well_rested[player_name] = nil
		return nil
	end
	return {expires_at = buff.expires_at, xp_mult = buff.xp_mult}
end

-- Grub to cook at the campfire (1 -> 1 hearty ration).
local COOKABLE_FOODS = {
	"craftler_homestead:aether_berry",
	"mobs:meat_raw",
}

---Rest at a wilderness campfire: heals the player (and nearby co-op
---teammates) to full HP, cooks one raw food item into a hearty ration, and
---grants the Well-Rested (+15% XP for 5 minutes) buff. Returns (true, msg).
function craftler_core.rest_at_campfire(player)
	if not player or not player.get_hp then return false, "No restor." end
	local name = player:get_player_name()

	-- Heal to full.
	player:set_hp(20)

	-- Co-op campfire healing: raise everyone huddled around the flames.
	local pos = player:get_pos()
	if pos then
		for _, obj in ipairs(core.get_objects_inside_radius(pos, TEAMMATE_RADIUS) or {}) do
			if obj and obj.get_player_name and obj.set_hp then
				local oname = obj:get_player_name()
				if oname ~= name then
					obj:set_hp(20)
				end
			end
		end
	end

	-- Cook raw grub into a hearty campfire ration (1 -> 1).
	local inv = player:get_inventory()
	local cooked = nil
	if inv then
		for _, food in ipairs(COOKABLE_FOODS) do
			if core.registered_items[food] and inv:contains_item("main", food .. " 1") then
				inv:remove_item("main", food .. " 1")
				inv:add_item("main", "craftler_core:hearty_ration 1")
				cooked = food
				break
			end
		end
	end

	-- Well-Rested buff.
	well_rested[name] = {
		expires_at = core.get_us_time() + CAMPFIRE_REST_SECONDS * 1e6,
		xp_mult = WELL_RESTEDED_XP_MULT,
	}

	local msg = "You rest by the campfire, fully restored. Well-Rested: +15% XP for 5 minutes."
	if cooked then
		msg = msg .. " You cook a hearty ration over the flames."
	end
	core.chat_send_player(name, msg)
	return true, msg
end

-- Wilderness Campfire: lit nodebox with fire glow & particles. -------------

core.register_node("craftler_core:campfire", {
	description = "Wilderness Campfire",
	tiles = {{
		name = "craftler_campfire.png",
		animation = {
			type = "vertical_frames",
			aspect_w = 16,
			aspect_h = 16,
			length = 1.5,
		},
	}},
	drawtype = "nodebox",
	paramtype = "light",
	sunlight_propagates = true,
	light_source = 11,
	damage_per_second = 2,
	node_box = {
		type = "fixed",
		fixed = {
			{-0.45, -0.5, -0.12, 0.45, -0.32, 0.12}, -- base log (x)
			{-0.12, -0.5, -0.45, 0.12, -0.32, 0.45}, -- base log (z)
			{-0.35, -0.42, -0.35, 0.35, -0.25, 0.35}, -- ember bed
			{-0.12, -0.32, -0.12, 0.12, 0.18, 0.12},  -- flame core
		},
	},
	selection_box = {type = "fixed", fixed = {-0.5, -0.5, -0.5, 0.5, 0.3}},
	drop = "",
	groups = {dig_immediate = 3, fire = 1, campfire = 1},
	on_rightclick = function(_pos, _node, clicker)
		if not clicker or not clicker.get_hp then return end
		craftler_core.rest_at_campfire(clicker)
	end,
})

-- Crackling flame particles above placed campfires.
local function campfire_flames(pos)
	if not pos or not core.add_particlespawner then return end
	core.add_particlespawner({
		amount = 12,
		time = 2,
		minpos = {x = pos.x - 0.15, y = pos.y + 0.1, z = pos.z - 0.15},
		maxpos = {x = pos.x + 0.15, y = pos.y + 0.3, z = pos.z + 0.15},
		minvel = {x = -0.2, y = 0.8, z = -0.2},
		maxvel = {x = 0.2, y = 1.6, z = 0.2},
		mingravity = 0.5, maxgravity = 1.5,
		minexptime = 0.4, maxexptime = 1.0,
		minsize = 3, maxsize = 6,
		collisiondetection = false,
		texture = "craftler_campfire.png",
		glow = 10,
	})
end

-- Crackling flame particles drift from every placed campfire.
core.register_abm({
	label = "campfire flames",
	nodes = {"craftler_core:campfire"},
	interval = 3,
	chance = 1,
	action = function(pos, _node)
		campfire_flames(pos)
	end,
})

-- Hearty Campfire Ration: edible campfire cooking. --------------------------

core.register_craftitem("craftler_core:hearty_ration", {
	description = "Hearty Campfire Ration",
	inventory_image = "craftler_hearty_ration.png",
	on_use = core.item_eat(8),
})

-- Crafting: 3 wood + 1 scrap builds a campfire. ------------------------------

core.register_craft({
	type = "shapeless",
	output = "craftler_core:campfire",
	recipe = {"craftler_core:wood", "craftler_core:wood", "craftler_core:wood",
		"craftler_core:scrap"},
})