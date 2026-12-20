-- Luanti 5.8+ luacheck configuration for Relicbound
std = "lua51"
max_line_length = false

read_globals = {
	"core",
	"minetest",
	"vector",
	"ItemStack",
	"PseudoRandom",
	"VoxelArea",
	"VoxelManip",
	"PerlinNoise",
	"PerlinNoiseMap",
	"SecureRandom",
	"Settings",
	"sfinv",
	"mobs",
	"player_api",
	"hb",
}

globals = {
	"default",
	"craftler_core",
	"craftler_lore",
	"craftler_factions",
	"craftler_npc",
	"craftler_npc_show_dialog",
	"craftler_npc_append_history",
	"craftler_quests",
	"craftler_rpg",
	"craftler_structures",
	"craftler_dimensions",
	"craftler_travel",
	"craftler_homestead",
	"craftler_ranch",
	"craftler_tycoon",
}

ignore = {
	"212", -- unused callback arguments in Luanti hooks
}
