-- craftler_structures: handcrafted named cities (Milestone 13).
--
-- Loaded via dofile from init.lua. Builders take the same ctx wrapper as
-- generator.lua so they serve both mapgen and /spawn_area alike.

local modname = core.get_current_modname()
local S = dofile(core.get_modpath(modname) .. "/generator.lua")
local NPCGen = dofile(core.get_modpath("craftler_npc") .. "/generator.lua")

local Cities = {}

-- Node aliases (rich block palette) ------------------------------------------

local CONCRETE  = "craftler_structures:concrete"
local RUSTED    = "craftler_structures:rusted_metal"
local PILLAR    = "craftler_structures:rusted_pillar"
local TRIM      = "craftler_structures:metal_trim"
local BRICK     = "craftler_structures:stone_brick"
local GLASS     = "craftler_structures:vault_glass"
local NEON      = "craftler_structures:neon_sign"
local LANTERN   = "craftler_structures:lantern"
local BOOKS     = "craftler_structures:bookshelf"
local FORGE     = "craftler_structures:forge"
local CARPET    = "craftler_structures:carpet"
local VENT      = "craftler_structures:vent"
local CRATE     = "craftler_structures:crate"
local CONSOLE   = "craftler_structures:console"
local GLOW      = "craftler_structures:glow_core"

-- Small helpers ----------------------------------------------------------------

local function put(ctx, x, y, z, name)
	S.fill(ctx, x, y, z, x, y, z, name)
end

local function box(ctx, x0, y0, z0, x1, y1, z1, name)
	S.fill(ctx, x0, y0, z0, x1, y1, z1, name)
end

-- Named NPCs --------------------------------------------------------------------

-- Spawn a villager entity with a generated persona whose name/role are
-- overridden. Deferred via core.after so it works from mapgen callbacks.
function Cities.spawn_named_npc(pos, name, role)
	core.after(0.5, function()
		if not core.registered_entities["craftler_npc:villager"] then
			return
		end
		local persona = NPCGen.generate_persona(math.random(1, 2147483646))
		persona.name = name
		persona.role = role
		core.add_entity(pos, "craftler_npc:villager",
			core.serialize({persona = persona, history = {}}))
	end)
end

-- Interior shell helper ---------------------------------------------------------

-- Build an enclosed rectangular building: perimeter walls `h` courses high
-- from sy+1, flat roof slab one course above the walls, interior hollowed.
-- The caller carves doors and decorates the inside afterwards.
local function shell(ctx, x0, z0, x1, z1, h, wall)
	local sy = shell.sy
	-- Perimeter walls (two passes so corners belong to both axes).
	for x = x0, x1 do
		put(ctx, x, sy + 1, z0, wall)
		put(ctx, x, sy + 1, z1, wall)
	end
	for z = z0, z1 do
		put(ctx, x0, sy + 1, z, wall)
		put(ctx, x1, sy + 1, z, wall)
	end
	-- Fill the full wall band, then hollow the interior and cap with a roof.
	for y = sy + 2, sy + h do
		for x = x0, x1 do
			put(ctx, x, y, z0, wall)
			put(ctx, x, y, z1, wall)
		end
		for z = z0, z1 do
			put(ctx, x0, y, z, wall)
			put(ctx, x1, y, z, wall)
		end
	end
	box(ctx, x0 + 1, sy + 1, z0 + 1, x1 - 1, sy + h, z1 - 1, "air")
	box(ctx, x0, sy + h + 1, z0, x1, sy + h + 1, z1, RUSTED) -- roof slab
end

-- Scrapheap Citadel ---------------------------------------------------------------

-- A 35x35 post-apocalyptic walled city centred on `pos` (ground block under
-- the middle). Walled perimeter, four corner watchtowers, a fortified south
-- gatehouse, and a central reactor plaza feeding four named-NPC buildings.
function Cities.scrapheap_citadel(ctx, pos)
	local cx, cz, sy = pos.x, pos.z, pos.y
	shell.sy = sy -- shell() reads the ground level from here

	-- 1) Flatten a 39x39 foundation and clear sky above ----------------------
	local fx0, fx1, fz0, fz1 = cx - 19, cx + 19, cz - 19, cz + 19
	box(ctx, fx0, sy - 2, fz0, fx1, sy - 1, fz1, "craftler_core:dirt")
	box(ctx, fx0, sy + 1, fz0, fx1, sy + 18, fz1, "air")
	box(ctx, fx0, sy, fz0, fx1, sy, fz1, "craftler_core:grass")

	-- 2) Perimeter wall: 35x35 ring, 5 courses, alternating materials ---------
	for t = -17, 17 do
		local mat = ((cx + t) % 2 == 0) and CONCRETE or RUSTED
		-- North / south walls (varying x).
		put(ctx, cx + t, sy + 1, cz - 17, mat)
		put(ctx, cx + t, sy + 1, cz + 17, mat)
		put(ctx, cx + t, sy + 2, cz - 17, RUSTED)
		put(ctx, cx + t, sy + 2, cz + 17, RUSTED)
		for y = sy + 3, sy + 5 do
			put(ctx, cx + t, y, cz - 17, mat)
			put(ctx, cx + t, y, cz + 17, mat)
		end
		-- East / west walls (varying z).
		put(ctx, cx - 17, sy + 1, cz + t, mat)
		put(ctx, cx + 17, sy + 1, cz + t, mat)
		put(ctx, cx - 17, sy + 2, cz + t, RUSTED)
		put(ctx, cx + 17, sy + 2, cz + t, RUSTED)
		for y = sy + 3, sy + 5 do
			put(ctx, cx - 17, y, cz + t, mat)
			put(ctx, cx + 17, y, cz + t, mat)
		end
	end
	-- Metal-trim crenellations on alternating wall cells.
	for t = -16, 16, 2 do
		put(ctx, cx + t, sy + 6, cz - 17, TRIM)
		put(ctx, cx + t, sy + 6, cz + 17, TRIM)
		put(ctx, cx - 17, sy + 6, cz + t, TRIM)
		put(ctx, cx + 17, sy + 6, cz + t, TRIM)
	end

	-- 3) Four corner watchtowers: 9 high, vault-glass bands, lantern beacons --
	for _, corner in ipairs({{-17, -17}, {17, -17}, {-17, 17}, {17, 17}}) do
		local tx, tz = cx + corner[1], cz + corner[2]
		box(ctx, tx - 1, sy + 1, tz - 1, tx + 1, sy + 9, tz + 1, CONCRETE)
		-- Rusted base course.
		box(ctx, tx - 1, sy + 1, tz - 1, tx + 1, sy + 2, tz + 1, RUSTED)
		-- Vault-glass window band around the lookout level.
		box(ctx, tx - 1, sy + 6, tz - 1, tx + 1, sy + 7, tz + 1, GLASS)
		-- Crenellation crown with a lantern beacon on a trim mast.
		for _, off in ipairs({{-1, -1}, {0, -1}, {1, -1}, {-1, 0},
				{1, 0}, {-1, 1}, {0, 1}, {1, 1}}) do
			put(ctx, tx + off[1], sy + 10, tz + off[2], TRIM)
		end
		put(ctx, tx, sy + 10, tz, CONCRETE)
		put(ctx, tx, sy + 11, tz, LANTERN)
	end

	-- 4) Fortified south gatehouse with a 5-wide archway and neon banner ------
	box(ctx, cx - 5, sy + 1, cz + 16, cx + 5, sy + 7, cz + 18, CONCRETE)
	box(ctx, cx - 5, sy + 1, cz + 16, cx + 5, sy + 2, cz + 18, RUSTED)
	-- Archway: 5 wide, 4 tall, punched through the whole gatehouse depth.
	box(ctx, cx - 2, sy + 1, cz + 16, cx + 2, sy + 4, cz + 18, "air")
	-- Trim arch frame around the opening (sides + lintel).
	for y = sy + 1, sy + 4 do
		put(ctx, cx - 3, y, cz + 16, TRIM)
		put(ctx, cx + 3, y, cz + 16, TRIM)
		put(ctx, cx - 3, y, cz + 18, TRIM)
		put(ctx, cx + 3, y, cz + 18, TRIM)
	end
	box(ctx, cx - 3, sy + 5, cz + 16, cx + 3, sy + 5, cz + 18, TRIM)
	-- Neon banner embedded in the outer facade above the arch.
	box(ctx, cx - 1, sy + 6, cz + 18, cx + 1, sy + 6, cz + 18, NEON)

	-- 5) Central Reactor Plaza: stone-brick paving, spire fountain ------------
	box(ctx, cx - 6, sy, cz - 6, cx + 6, sy, cz + 6, BRICK)
	-- Spire fountain: metal-trim shaft with a glow core under a glass crown.
	box(ctx, cx - 1, sy + 1, cz - 1, cx + 1, sy + 1, cz + 1, TRIM)
	put(ctx, cx, sy + 2, cz, GLOW)
	box(ctx, cx - 1, sy + 2, cz - 1, cx + 1, sy + 2, cz + 1, GLASS)
	put(ctx, cx, sy + 3, cz, TRIM)

	-- Crimson carpet walkways running through each building entrance.
	box(ctx, cx - 8, sy, cz - 12, cx - 4, sy, cz - 10, CARPET) -- forge door
	box(ctx, cx + 4, sy, cz - 12, cx + 8, sy, cz - 10, CARPET) -- archive door
	box(ctx, cx - 15, sy, cz + 7, cx - 6, sy, cz + 7, CARPET) -- bazaar frontage
	box(ctx, cx + 4, sy, cz + 11, cx + 8, sy, cz + 12, CARPET) -- command door

	-- 6a) Iron Forge (NW): smithy with hearth, crates and Vex Ironjaw --------
	shell(ctx, cx - 15, cz - 14, cx - 7, cz - 8, 3, BRICK)
	for _, c in ipairs({{cx - 15, cz - 14}, {cx - 7, cz - 14},
			{cx - 15, cz - 8}, {cx - 7, cz - 8}}) do
		box(ctx, c[1], sy + 1, c[2], c[1], sy + 3, c[2], PILLAR)
	end
	-- East-facing door towards the plaza.
	box(ctx, cx - 7, sy + 1, cz - 12, cx - 7, sy + 3, cz - 10, "air")
	-- Forge hearth along the north interior wall, vent flue above it.
	box(ctx, cx - 13, sy + 1, cz - 13, cx - 11, sy + 2, cz - 13, FORGE)
	put(ctx, cx - 12, sy + 4, cz - 13, VENT)
	-- Supplies and light.
	box(ctx, cx - 10, sy + 1, cz - 13, cx - 9, sy + 1, cz - 12, CRATE)
	put(ctx, cx - 9, sy + 3, cz - 9, LANTERN)
	Cities.spawn_named_npc({x = cx - 11.5, y = sy + 1, z = cz - 10.5},
		"Vex Ironjaw", "Blacksmith")

	-- 6b) Wasteland Archive (NE): library/clinic with books and terminals -----
	shell(ctx, cx + 7, cz - 14, cx + 15, cz - 8, 3, CONCRETE)
	box(ctx, cx + 7, sy + 4, cz - 14, cx + 15, sy + 4, cz - 8, CONCRETE) -- roof
	-- Vault-glass window bands on the north and east walls.
	box(ctx, cx + 8, sy + 2, cz - 14, cx + 14, sy + 3, cz - 14, GLASS)
	box(ctx, cx + 15, sy + 2, cz - 13, cx + 15, sy + 3, cz - 9, GLASS)
	-- West-facing door towards the plaza.
	box(ctx, cx + 7, sy + 1, cz - 12, cx + 7, sy + 3, cz - 10, "air")
	-- Carpet floor inside, bookshelf walls and console terminals within.
	box(ctx, cx + 8, sy, cz - 13, cx + 14, sy, cz - 9, CARPET)
	box(ctx, cx + 8, sy + 1, cz - 13, cx + 14, sy + 2, cz - 13, BOOKS)
	box(ctx, cx + 14, sy + 1, cz - 12, cx + 14, sy + 2, cz - 9, BOOKS)
	put(ctx, cx + 8, sy + 1, cz - 10, CONSOLE)
	put(ctx, cx + 8, sy + 1, cz - 11, CONSOLE)
	Cities.spawn_named_npc({x = cx + 11.5, y = sy + 1, z = cz - 10.5},
		"Dr. Sera Voss", "Herbalist")

	-- 6c) Neon Bazaar (SW): three covered market stalls ------------------------
	local function stall(sx, sz)
		for _, off in ipairs({{0, 0}, {2, 0}, {0, 2}, {2, 2}}) do
			put(ctx, sx + off[1], sy + 1, sz + off[2], "craftler_core:wood")
			put(ctx, sx + off[1], sy + 2, sz + off[2], "craftler_core:wood")
		end
		box(ctx, sx, sy + 3, sz, sx + 2, sy + 3, sz + 2, NEON) -- awning roof
		put(ctx, sx + 1, sy + 2, sz + 1, LANTERN)
	end
	stall(cx - 15, cz + 8)
	stall(cx - 12, cz + 8)
	stall(cx - 9, cz + 8)
	-- Crate counters in front of each stall.
	box(ctx, cx - 14, sy + 1, cz + 11, cx - 13, sy + 1, cz + 11, CRATE)
	box(ctx, cx - 11, sy + 1, cz + 11, cx - 10, sy + 1, cz + 11, CRATE)
	box(ctx, cx - 8, sy + 1, cz + 11, cx - 7, sy + 1, cz + 11, CRATE)
	-- Goods scattered under the awnings.
	put(ctx, cx - 15, sy + 1, cz + 9, CRATE)
	put(ctx, cx - 9, sy + 1, cz + 9, CRATE)
	Cities.spawn_named_npc({x = cx - 10.5, y = sy + 1, z = cz + 13.5},
		"Two-Bit Kael", "Merchant")

	-- 6d) Command Hall (SE): 2-story keep with war table and loot -------------
	shell(ctx, cx + 7, cz + 8, cx + 15, cz + 15, 3, BRICK)
	-- Metal-trim corner buttresses.
	for _, c in ipairs({{cx + 7, cz + 8}, {cx + 15, cz + 8},
			{cx + 7, cz + 15}, {cx + 15, cz + 15}}) do
		put(ctx, c[1], sy + 2, c[2], TRIM)
		put(ctx, c[1], sy + 3, c[2], TRIM)
	end
	box(ctx, cx + 7, sy + 4, cz + 8, cx + 15, sy + 4, cz + 15, TRIM) -- floor slab
	-- Upper storey walls and roof.
	for y = sy + 5, sy + 6 do
		for x = cx + 7, cx + 15 do
			put(ctx, x, y, cz + 8, BRICK)
			put(ctx, x, y, cz + 15, BRICK)
		end
		for z = cz + 8, cz + 15 do
			put(ctx, cx + 7, y, z, BRICK)
			put(ctx, cx + 15, y, z, BRICK)
		end
	end
	box(ctx, cx + 8, sy + 5, cz + 9, cx + 14, sy + 6, cz + 14, "air")
	box(ctx, cx + 7, sy + 7, cz + 8, cx + 15, sy + 7, cz + 15, RUSTED) -- roof
	-- West-facing ground door towards the plaza.
	box(ctx, cx + 7, sy + 1, cz + 11, cx + 7, sy + 3, cz + 12, "air")
	-- Interior stair: wood steps climbing to a slab opening on the east side.
	for k = 0, 3 do
		put(ctx, cx + 14, sy + 1 + k, cz + 13 - k, "craftler_core:wood")
	end
	box(ctx, cx + 13, sy + 4, cz + 10, cx + 14, sy + 4, cz + 11, "air")
	-- War-table consoles on the ground floor, loot crate upstairs.
	put(ctx, cx + 9, sy + 1, cz + 9, CONSOLE)
	put(ctx, cx + 10, sy + 1, cz + 9, CONSOLE)
	if core.registered_nodes["craftler_rpg:loot_crate"] then
		put(ctx, cx + 9, sy + 5, cz + 14, "craftler_rpg:loot_crate")
	end
	Cities.spawn_named_npc({x = cx + 9.5, y = sy + 1, z = cz + 13.5},
		"Commander Marek", "Scout")

	return {x = cx, y = sy + 1, z = cz} -- plaza meeting point
end

return Cities