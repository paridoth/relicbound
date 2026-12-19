-- craft.lua: consumable craftitems (Wasteland Stimpak, Ancient Lore Elixir)
-- and the Tech Workbench node with a scrap-based crafting formspec.

local SCRAP = "craftler_core:scrap"
local MAX_HP = 20

-- ---------------------------------------------------------------------------
-- Consumables
-- ---------------------------------------------------------------------------

---Heals the player by +10 HP (capped at 20) and notifies them. Returns the
---itemstack with 1 consumed.
local function use_stimpak(itemstack, player)
	if not player then return itemstack end
	local name = player:get_player_name()
	if name == "" then return itemstack end
	local hp = player:get_hp()
	player:set_hp(math.min(MAX_HP, hp + 10))
	core.chat_send_player(name, "You chug a Wasteland Stimpak. (+10 HP)")
	if itemstack then
		itemstack:take_item(1)
	end
	return itemstack
end

core.register_craftitem("craftler_rpg:stimpak", {
	description = "Wasteland Stimpak",
	inventory_image = "craftler_stimpak.png",
	on_use = use_stimpak,
	on_secondary_use = function(itemstack, player)
		if not player then return itemstack end
		local inv = player:get_inventory()
		if not inv then return itemstack end
		if inv:remove_item("main", "craftler_rpg:stimpak 1") then
			return use_stimpak(nil, player)
		end
		return itemstack
	end,
})

core.register_craftitem("craftler_rpg:xp_elixir", {
	description = "Ancient Lore Elixir",
	inventory_image = "craftler_xp_elixir.png",
	on_use = function(itemstack, player)
		if not player then return itemstack end
		local name = player:get_player_name()
		if name == "" then return itemstack end
		craftler_rpg.add_xp(name, 75)
		itemstack:take_item(1)
		return itemstack
	end,
	on_secondary_use = function(itemstack, player)
		if not player then return itemstack end
		local inv = player:get_inventory()
		if not inv then return itemstack end
		if inv:remove_item("main", "craftler_rpg:xp_elixir 1") then
			craftler_rpg.add_xp(player:get_player_name(), 75)
		end
		return itemstack
	end,
})

-- ---------------------------------------------------------------------------
-- Tech Workbench
-- ---------------------------------------------------------------------------

---Counts a player's scrap in the main inventory.
local function count_scrap(player)
	local inv = player:get_inventory()
	if not inv then return 0 end
	local n = 0
	for _, stack in ipairs(inv:get_main_list()) do
		if stack:get_name() == SCRAP then
			n = n + stack:get_count()
		end
	end
	return n
end

---Removes up to `n` scrap from the player's main inventory. Returns true if
---all `n` were removed.
local function take_scrap(player, n)
	local inv = player:get_inventory()
	if not inv then return false end
	local left = n
	for i = 1, inv:get_size("main") do
		if left <= 0 then break end
		local stack = inv:get_stack("main", i)
		if stack:get_name() == SCRAP then
			local have = stack:get_count()
			local use = math.min(have, left)
			stack:set_count(have - use)
			inv:set_stack("main", i, stack)
			left = left - use
		end
	end
	return left == 0
end

---Removes `cost` scrap and gives the player the item returned by `give`.
---Returns true on success.
local function craft_for_scrap(player, cost, give)
	if count_scrap(player) < cost then return false end
	if not take_scrap(player, cost) then return false end
	local stack = give()
	if stack then
		player:get_inventory():add_item("main", stack)
	end
	return true
end

local function bench_formspec(scrap_count)
	return ("size[8,8]" ..
		"style_type[label;textcolor=#C8B482]" ..
		"label[0.5,0.3;Tech Workbench]" ..
		("label[0.5,1.1;Scrap available: %d]"):format(scrap_count) ..
		"item_image_button[6.0,1.9;1,1;craftler_rpg:stimpak;noop]" ..
		"button[0.5,2.0;5,1;craft_stimpak;Craft Stimpak (2 scrap)]" ..
		"item_image_button[6.0,3.1;1,1;craftler_rpg:xp_elixir;noop]" ..
		"button[0.5,3.2;5,1;craft_elixir;Craft Lore Elixir (3 scrap)]" ..
		"button[0.5,4.4;5,1;craft_scrap_armor;Forge Scrap Armor (4 scrap)]" ..
		"button[0.5,5.6;5,1;craft_vault_armor;Forge Vault Armor (7 scrap)]" ..
		"button[0.5,6.8;5,1;fabricate_weapon;Fabricate Rarity Weapon (8 scrap)]")
end

local ARMOR_PIECES = {"helmet", "chest", "boots"}

local BENCH_ACTIONS = {
	craft_stimpak = {cost = 2, give = function()
		return core.ItemStack("craftler_rpg:stimpak")
	end},
	craft_elixir = {cost = 3, give = function()
		return core.ItemStack("craftler_rpg:xp_elixir")
	end},
	craft_scrap_armor = {cost = 4, give = function()
		return core.ItemStack("craftler_rpg:armor_scrap_" ..
			ARMOR_PIECES[math.random(#ARMOR_PIECES)])
	end},
	craft_vault_armor = {cost = 7, give = function()
		return core.ItemStack("craftler_rpg:armor_vault_" ..
			ARMOR_PIECES[math.random(#ARMOR_PIECES)])
	end},
	fabricate_weapon = {cost = 8, give = function()
		return craftler_rpg.roll_loot(2)
	end},
}

core.register_node("craftler_rpg:tech_bench", {
	description = "Tech Workbench",
	tiles = {"craftler_tech_bench.png"},
	is_ground_content = false,
	groups = {cracky = 2, choppy = 2},
	light_source = 4,

	on_rightclick = function(pos, node, clicker)
		if clicker and clicker:is_player() then
			core.show_formspec(clicker:get_player_name(),
				"craftler_rpg:bench", bench_formspec(count_scrap(clicker)))
		end
	end,

	on_receive_fields = function(pos, node, formname, fields, player)
		if formname ~= "craftler_rpg:bench" then return end
		if not player or not player:is_player() then return end
		local name = player:get_player_name()
		local refreshed = false
		for field, action in pairs(BENCH_ACTIONS) do
			if fields[field] then
				if craft_for_scrap(player, action.cost, action.give) then
					core.chat_send_player(name, "The workbench hums; fabrication complete.")
				else
					core.chat_send_player(name, "Not enough scrap!")
				end
				refreshed = true
			end
		end
		if refreshed then
			-- Re-show the formspec with updated scrap count after a click.
			core.show_formspec(name, "craftler_rpg:bench",
				bench_formspec(count_scrap(player)))
		end
	end,
})

core.register_craft({
	output = "craftler_rpg:tech_bench",
	recipe = {
		{"craftler_core:wood", "craftler_core:wood", "craftler_core:wood"},
		{"craftler_core:scrap", "craftler_core:scrap", "craftler_core:cobble"},
		{"craftler_core:cobble", "craftler_core:cobble", "craftler_core:cobble"},
	},
})