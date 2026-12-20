-- craftler_fashion: clothing designer wall + player outfit recoloring.
-- A wardrobe wall node opens a formspec that layers colorized UV masks over
-- the base character skin, and the chosen composite is saved to player meta
-- ('fashion_outfit') so it survives relogs.
-- luacheck: globals player_api

local COLOR_PRESETS = {
	{label = "Crimson", hex = "#c0392b"},
	{label = "Cobalt", hex = "#2980b9"},
	{label = "Emerald", hex = "#27ae60"},
	{label = "Gold", hex = "#f1c40f"},
	{label = "Violet", hex = "#8e44ad"},
	{label = "Charcoal", hex = "#2c3e50"},
	{label = "Ivory", hex = "#ecf0f1"},
	{label = "Amber", hex = "#e67e22"},
}

-- Base skins: the plain character texture plus the 6 npc_skin_* presets
-- shipped by craftler_npc.
local BASE_SKINS = {
	"character.png",
	"npc_skin_acolyte.png",
	"npc_skin_knight.png",
	"npc_skin_scavenger.png",
	"npc_skin_tinker.png",
	"npc_skin_vault.png",
	"npc_skin_wanderer.png",
}

local HEX_BY_LABEL = {}
for _, preset in ipairs(COLOR_PRESETS) do
	HEX_BY_LABEL[preset.label] = preset.hex
end

-- ---------------------------------------------------------------------------
-- Outfit helpers
-- ---------------------------------------------------------------------------

---Compose the layered texture string for an outfit choice.
local function build_skin_texture(base, shirt_hex, pants_hex, visor_hex)
	return base .. "^(fashion_shirt.png^[multiply:" .. shirt_hex .. ")"
		.. "^(fashion_pants.png^[multiply:" .. pants_hex .. ")"
		.. "^(fashion_visor.png^[multiply:" .. visor_hex .. ")"
end

local function set_player_texture(player, tex)
	if player_api and player_api.set_textures then
		player_api.set_textures(player, {tex})
	else
		player:set_properties({textures = {tex}})
	end
end

---Apply (and persist) an outfit choice to a player.
local function apply_outfit(player, base, shirt_hex, pants_hex, visor_hex)
	local tex = build_skin_texture(base, shirt_hex, pants_hex, visor_hex)
	player:get_meta():set_string("fashion_outfit", tex)
	set_player_texture(player, tex)
end

local SKIN_BY_LABEL = {}
local SKIN_LABELS = {}
for _, skin in ipairs(BASE_SKINS) do
	local pretty = skin:gsub("%.png$", ""):gsub("^npc_skin_", "")
	pretty = pretty:sub(1, 1):upper() .. pretty:sub(2)
	SKIN_BY_LABEL[pretty] = skin
	SKIN_BY_LABEL[skin] = skin
	SKIN_LABELS[#SKIN_LABELS + 1] = pretty
end

---Resolve a chosen outfit (dropdown fields) into hex colors + skin file.
local function resolve_choice(fields)
	local base = SKIN_BY_LABEL[fields.base_style or ""] or BASE_SKINS[1]
	return base,
		HEX_BY_LABEL[fields.shirt] or "#c0392b",
		HEX_BY_LABEL[fields.pants] or "#2c3e50",
		HEX_BY_LABEL[fields.visor] or "#f1c40f"
end

-- ---------------------------------------------------------------------------
-- Designer formspec
-- ---------------------------------------------------------------------------

local function base_items()
	local out = {}
	for _, pretty in ipairs(SKIN_LABELS) do
		out[#out + 1] = core.formspec_escape(pretty)
	end
	return table.concat(out, ",")
end

local function color_dropdown(x, y, name, selected)
	local items = {}
	for _, preset in ipairs(COLOR_PRESETS) do
		items[#items + 1] = core.formspec_escape(preset.label)
	end
	return ("dropdown[%.2f,%.2f;3.0,0.8;%s;%s;%d]"):format(
		x, y, name, table.concat(items, ","), selected or 1)
end

local FORMSPEC_NAME = "craftler_fashion:designer"

local function designer_formspec()
	return "formspec_version[3]"
		.. "size[7.4,5.8]"
		.. "label[0.4,0.4;Wardrobe Designer — pick your Relicbound look]"
		.. "label[0.4,0.95;Base Style]"
		.. "dropdown[0.4,1.2;3.0,0.8;base_style;" .. base_items() .. ";1]"
		.. "label[3.9,0.95;Visor Accent]"
		.. color_dropdown(3.9, 1.2, "visor", 4)
		.. "label[0.4,2.45;Shirt Color]"
		.. color_dropdown(0.4, 2.7, "shirt", 1)
		.. "label[3.9,2.45;Pants Color]"
		.. color_dropdown(3.9, 2.7, "pants", 6)
		.. "button[1.95,4.3;3.5,1.0;apply;Apply Outfit]"
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= FORMSPEC_NAME then return end
	if not fields.apply then return end
	local base, shirt, pants, visor = resolve_choice(fields)
	apply_outfit(player, base, shirt, pants, visor)
	core.close_formspec(player:get_player_name(), FORMSPEC_NAME)
	core.chat_send_player(player:get_player_name(), "Outfit applied. Looking sharp!")
end)

local function open_designer(name)
	local player = core.get_player_by_name(name)
	if not player then return end
	core.show_formspec(name, FORMSPEC_NAME, designer_formspec())
end

-- ---------------------------------------------------------------------------
-- Wardrobe wall node + chat command
-- ---------------------------------------------------------------------------

core.register_node("craftler_fashion:wardrobe_wall", {
	description = "Clothing Design Wall",
	tiles = {"fashion_wall.png"},
	paramtype2 = "facedir",
	groups = {choppy = 2, oddly_breakable_by_hand = 2},
	on_rightclick = function(_, _, clicker)
		if clicker and clicker:is_player() then
			open_designer(clicker:get_player_name())
		end
	end,
})

core.register_craft({
	output = "craftler_fashion:wardrobe_wall",
	recipe = {
		{"craftler_core:wood", "craftler_structures:carpet", "craftler_core:wood"},
		{"craftler_structures:carpet", "craftler_core:wood", "craftler_structures:carpet"},
	},
})

core.register_chatcommand("wardrobe", {
	description = "Open the clothing designer wall.",
	func = function(name)
		if not core.registered_nodes["craftler_fashion:wardrobe_wall"] then
			return false, "The wardrobe mods are not loaded."
		end
		open_designer(name)
		return true, "Opening the wardrobe..."
	end,
})

-- ---------------------------------------------------------------------------
-- Persist outfits across relogs
-- ---------------------------------------------------------------------------

core.register_on_joinplayer(function(player)
	local saved = player:get_meta():get_string("fashion_outfit")
	if not saved or saved == "" then return end
	core.after(0.5, function()
		if player and player:is_player() then
			set_player_texture(player, saved)
		end
	end)
end)