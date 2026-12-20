-- craftler_homestead: peaceful gardening, crops, and animal raising for
-- Relicbound. Irrigated garden soil, aether herbs that brew into stimpaks and
-- elixirs, berry harvests, and friendly livestock that reward milk and
-- fertilizer.

craftler_homestead = {}
local hs = craftler_homestead

local GARDEN_SOIL = "craftler_homestead:garden_soil"

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- Drops item stacks at `pos` (mock-friendly).
local function drop_items(pos, entries)
	for _, e in ipairs(entries) do
		if core.ItemStack and core.add_item then
			pcall(function()
				core.add_item(pos, core.ItemStack(e.name .. " " .. e.count))
			end)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Nodes: irrigated garden soil
-- ---------------------------------------------------------------------------

core.register_node("craftler_homestead:garden_soil", {
	description = "Irrigated Garden Soil",
	tiles = {"hs_soil.png"},
	drop = "craftler_homestead:garden_soil",
	groups = {crumbly = 2, soil = 1, garden_soil = 1},
})

-- ---------------------------------------------------------------------------
-- Nodes: aether herb crop (3 stages, grows every 10s on garden soil)
-- ---------------------------------------------------------------------------

local HERB_NEXT = {
	["craftler_homestead:herb_1"] = "craftler_homestead:herb_2",
	["craftler_homestead:herb_2"] = "craftler_homestead:herb_3",
}

--- Fertilizer right-click: instantly matures herb_1/herb_2 into herb_3.
local function fertilize_crop(itemstack)
	if not itemstack or itemstack:get_name() ~= "craftler_homestead:fertilizer" then
		return nil
	end
	return itemstack
end

local function register_herb(name, tile, next_stage)
	core.register_node("craftler_homestead:" .. name, {
		description = "Aether Herb (" .. name .. ")",
		drawtype = "plantlike",
		visual_scale = 1.4,
		tiles = {tile},
		inventory_image = tile,
		wield_image = tile,
		paramtype = "light",
		walkable = false,
		selection_box = {type = "fixed", fixed = {-0.3, -0.5, -0.3, 0.3, 0.4, 0.3}},
		groups = {snappy = 3, herb = 1},
		on_timer = function(pos)
			if not next_stage then return end
			-- Only grow while planted on irrigated soil.
			local below = core.get_node({x = pos.x, y = pos.y - 1, z = pos.z})
			if below and below.name == GARDEN_SOIL then
				core.swap_node(pos, {name = next_stage})
				return 10
			end
		end,
		on_rightclick = function(pos, _, clicker, itemstack)
			if next_stage and fertilize_crop(itemstack) then
				local inv = clicker and clicker.get_inventory
					and clicker:get_inventory()
				if inv and inv:contains_item("main", "craftler_homestead:fertilizer") then
					inv:remove_item("main", "craftler_homestead:fertilizer 1")
					core.swap_node(pos, {name = next_stage})
					return itemstack
				end
			end
			return itemstack
		end,
		after_dig_node = function(pos, _, _, digger)
			if name == "herb_3" then
				-- Harvest: 2 healing herbs + 2 seed packets!
				drop_items(pos, {
					{name = "craftler_homestead:healing_herb", count = 2},
					{name = "craftler_homestead:herb_seeds", count = 2},
				})
			end
		end,
	})
end

register_herb("herb_1", "hs_herb_1.png", HERB_NEXT["craftler_homestead:herb_1"])
register_herb("herb_2", "hs_herb_2.png", HERB_NEXT["craftler_homestead:herb_2"])
register_herb("herb_3", "hs_herb_3.png", nil)

-- ---------------------------------------------------------------------------
-- Items: seed packet (plants herbs on garden soil)
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_homestead:herb_seeds", {
	description = "Aether Herb Seeds",
	inventory_image = "hs_herb_1.png",
	on_place = function(itemstack, placer, pointed_thing)
		if not placer or pointed_thing.type ~= "node" then return itemstack end
		local pos = pointed_thing.under
		local node = core.get_node(pos)
		if not node or node.name ~= GARDEN_SOIL then return itemstack end
		local above = {x = pos.x, y = pos.y + 1, z = pos.z}
		local here = core.get_node(above)
		if here and here.name == "air" then
			core.swap_node(above, {name = "craftler_homestead:herb_1"})
			itemstack:take_item(1)
		end
		return itemstack
	end,
})

-- ---------------------------------------------------------------------------
-- Items: aether berries (craftable from a mature herb harvest; edible)
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_homestead:aether_berry", {
	description = "Aether Berry",
	inventory_image = "hs_berry.png",
	on_use = function(itemstack, user)
		if user and user.get_hp then
			local hp = user:get_hp() or 0
			if hp > 0 then user:set_hp(hp + 2) end
		end
		return itemstack:take_item(1)
	end,
})

core.register_craft({
	type = "shapeless",
	output = "craftler_homestead:aether_berry 2",
	recipe = {"craftler_homestead:healing_herb", "craftler_homestead:herb_3"},
})

-- ---------------------------------------------------------------------------
-- Items: healing herb (medicine stock), milk, fertilizer, animal feed
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_homestead:healing_herb", {
	description = "Healing Herb",
	inventory_image = "hs_herb_3.png",
})

core.register_craftitem("craftler_homestead:milk_bottle", {
	description = "Bottle of Fresh Milk",
	inventory_image = "hs_milk.png",
	on_use = function(itemstack, user)
		if user and user.get_hp then
			local hp = user:get_hp() or 0
			if hp > 0 then user:set_hp(hp + 4) end
		end
		return itemstack:take_item(1)
	end,
})

core.register_craftitem("craftler_homestead:fertilizer", {
	description = "Fertilizer (right-click young herbs to mature them)",
	inventory_image = "hs_fertilizer.png",
})

core.register_craftitem("craftler_homestead:animal_feed", {
	description = "Animal Feed (right-click livestock with it in hand)",
	inventory_image = "hs_feed.png",
})

-- ---------------------------------------------------------------------------
-- Tool: gardener's trowel (right-click dirt/grass to till garden soil)
-- ---------------------------------------------------------------------------

core.register_tool("craftler_homestead:trowel", {
	description = "Gardener's Trowel",
	inventory_image = "hs_trowel.png",
	stack_max = 1,
	on_use = function(itemstack, user)
		if user then
			core.chat_send_player(user:get_player_name(),
				"Right-click dirt or grass to till an irrigated planter bed.")
		end
		return itemstack
	end,
})

--- Step a short ray from the player's eyes; return the first solid pos.
local function raycast_node(user, max_dist)
	if not user then return nil end
	local eye = {x = user:get_pos().x, y = user:get_pos().y + 1.5,
		z = user:get_pos().z}
	local dir = user:get_look_dir()
	local step = 0.25
	for d = 0, (max_dist or 5), step do
		local p = {x = eye.x + dir.x * d, y = eye.y + dir.y * d, z = eye.z + dir.z * d}
		local n = core.get_node({x = math.floor(p.x), y = math.floor(p.y),
			z = math.floor(p.z)})
		if n and n.name ~= "air" then
			return {x = math.floor(p.x), y = math.floor(p.y), z = math.floor(p.z)}
		end
	end
end

local TILLABLE = {
	["craftler_core:dirt"] = true,
	["craftler_core:grass"] = true,
}

--- Shared trowel behavior for the soil nodes we override.
local function trowel_on_place(itemstack, placer, pointed_thing)
	if not itemstack or itemstack:get_name() ~= "craftler_homestead:trowel" then
		return nil -- fall through to normal placement
	end
	local pos = (pointed_thing and pointed_thing.under)
		or raycast_node(placer, 5)
	if pos then
		local node = core.get_node(pos)
		if node and TILLABLE[node.name] then
			core.swap_node(pos, {name = GARDEN_SOIL})
			if placer then
				core.chat_send_player(placer:get_player_name(),
					"You till a neat irrigated planter bed.")
			end
			return itemstack
		end
	end
	return nil -- not tillable: let the engine fall back to normal use
end

-- Override the starter soil nodes so the trowel tills them.
for _, soil_node in ipairs({
	"craftler_core:dirt", "craftler_core:grass", "default:dirt", "default:dirt_with_grass",
}) do
	if core.registered_nodes[soil_node] and core.override_item then
		core.override_item(soil_node, {on_place = trowel_on_place})
	end
end

-- ---------------------------------------------------------------------------
-- Animal raising: right-click livestock for milk / fertilizer (+15 XP)
-- ---------------------------------------------------------------------------

local HEART_TEXTURE = "mobs_heart_particle.png"

--- Heal the animal a little and pop hearts above it.
local function soothe_animal(self_obj, ent)
	if ent.hp and ent.hp_max then
		ent.hp = math.min(ent.hp + 6, ent.hp_max)
	end
	local pos = ent.object and ent.object:get_pos()
	if pos then
		pcall(function()
			core.add_particle({
				pos = {x = pos.x, y = pos.y + 0.8, z = pos.z},
				velocity = {x = 0, y = 0.6, z = 0},
				expirationtime = 1.2,
				size = 3,
				collisiondetection = false,
				texture = HEART_TEXTURE,
			})
		end)
	end
end

local function make_animal_handler()
	return function(self_obj, clicker, itemstack)
		if not clicker or not clicker.is_player or not clicker:is_player() then
			return itemstack
		end
		local name = clicker:get_player_name()
		local inv = clicker.get_inventory and clicker:get_inventory()
		local held = (itemstack and itemstack.get_name and itemstack:get_name()) or ""

		soothe_animal(nil, self_obj)

		if held == "craftler_homestead:animal_feed" then
			-- Feed the animal: it showers you with fertilizer.
			if inv and inv.contains_item
					and inv:contains_item("main", "craftler_homestead:animal_feed") then
				inv:remove_item("main", "craftler_homestead:animal_feed 1")
				inv:add_item("main", "craftler_homestead:fertilizer 1")
				if craftler_rpg and craftler_rpg.add_xp then craftler_rpg.add_xp(name, 15) end
				core.chat_send_player(name,
					"The animal is delighted — you bag 1 fertilizer (+15 XP).")
				return itemstack
			end
			return itemstack
		end

		if held == "craftler_homestead:trowel" or held == "" then
			-- Gentle empty-hand / trowel pat: milk the animal (cooldown 20s).
			local now = core.get_game_time and core.get_game_time() or os.clock()
			self_obj.hs_milk_at = self_obj.hs_milk_at or -1e9
			if now - self_obj.hs_milk_at >= 20 then
				self_obj.hs_milk_at = now
				if inv then inv:add_item("main", "craftler_homestead:milk_bottle 1") end
				if craftler_rpg and craftler_rpg.add_xp then craftler_rpg.add_xp(name, 15) end
				core.chat_send_player(name,
					"You milk your friend — 1 milk bottle (+15 XP).")
			end
		end
		return itemstack
	end
end

for _, mob in ipairs({
	"mobs_animal:cow", "mobs_animal:sheep", "mobs_animal:chicken", "mobs_animal:bunny",
}) do
	local def = mobs and mobs.registered_entities and mobs.registered_entities[mob]
	if def then
		def.on_rightclick = make_animal_handler()
	end
end

-- ---------------------------------------------------------------------------
-- Crafting recipes
-- ---------------------------------------------------------------------------

core.register_craft({
	type = "shapeless",
	output = "craftler_rpg:stimpak",
	recipe = {"craftler_homestead:healing_herb", "craftler_homestead:healing_herb"},
})

core.register_craft({
	type = "shapeless",
	output = "craftler_rpg:xp_elixir",
	recipe = {
		"craftler_homestead:healing_herb", "craftler_homestead:healing_herb",
		"craftler_core:rad_crystal",
	},
})

core.register_craft({
	type = "shapeless",
	output = "craftler_homestead:animal_feed 4",
	recipe = {
		"craftler_homestead:healing_herb", "craftler_homestead:healing_herb",
		"craftler_core:wood",
	},
})

-- ---------------------------------------------------------------------------
-- /give_homestead
-- ---------------------------------------------------------------------------

core.register_chatcommand("give_homestead", {
	description = "Receive the homesteader starter kit (trowel, seeds, feed, fertilizer).",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local inv = player.get_inventory and player:get_inventory()
		if not inv or not inv.add_item then return false, "Inventory unavailable." end
		inv:add_item("main", "craftler_homestead:trowel")
		inv:add_item("main", "craftler_homestead:herb_seeds 6")
		inv:add_item("main", "craftler_homestead:animal_feed 6")
		inv:add_item("main", "craftler_homestead:fertilizer 2")
		return true, "Homesteader kit delivered — till some soil and raise some friends!"
	end,
})

hs.MOB_HANDLER = make_animal_handler -- exposed for tests/other mods.