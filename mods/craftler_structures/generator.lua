-- craftler_structures: procedural structure generators.
--
-- All builders operate on a small ctx wrapper around a VoxelManip data
-- buffer so the same code serves both the mapgen callback and the
-- /spawn_structure chat command.

local Structures = {}

-- Node names -----------------------------------------------------------------

local CONCRETE = "craftler_structures:concrete"
local RUSTED   = "craftler_structures:rusted_metal"
local RUIN     = "craftler_structures:ruin_stone"
local GLOW     = "craftler_structures:glow_core"
local GRATE    = "craftler_structures:grate"

-- Content id cache ------------------------------------------------------------

local content_ids = {}
local function cid(name)
	local id = content_ids[name]
	if not id then
		id = core.get_content_id(name)
		content_ids[name] = id
	end
	return id
end

-- Deterministic integer random helper -------------------------------------------

function Structures.rand(rng, lo, hi)
	-- Luanti PseudoRandom:next(lo, hi) returns an integer in the inclusive range.
	return rng:next(lo, hi)
end

-- Wrap an rng function as the simple rng(lo, hi) callable the builders take.
function Structures.make_rng(prng)
	return function(lo, hi) return Structures.rand(prng, lo, hi) end
end

-- Context ------------------------------------------------------------------------

-- Build a ctx from a live voxelmanip and its data buffer:
--   local vm, emin, emax = core.get_mapgen_object("voxelmanip")
--   local ctx = Structures.wrap(vm, vminp, vmaxp, vm:get_data())
function Structures.wrap(vm, minp, maxp, data)
	return {
		vm = vm,
		minp = minp,
		maxp = maxp,
		data = data,
		area = VoxelArea:new({MinEdge = minp, MaxEdge = maxp}),
	}
end

local function inside(ctx, x, y, z)
	return x >= ctx.minp.x and x <= ctx.maxp.x
		and y >= ctx.minp.y and y <= ctx.maxp.y
		and z >= ctx.minp.z and z <= ctx.maxp.z
end

local function set(ctx, x, y, z, name)
	if inside(ctx, x, y, z) then
		ctx.data[ctx.area:index(x, y, z)] = cid(name)
	end
end

-- Fill an inclusive axis-aligned box with `name`.
function Structures.fill(ctx, x0, y0, z0, x1, y1, z1, name)
	for x = x0, x1 do
		for y = y0, y1 do
			for z = z0, z1 do
				set(ctx, x, y, z, name)
			end
		end
	end
end

-- Hollow out an inclusive box to air.
local function carve_air(ctx, x0, y0, z0, x1, y1, z1)
	Structures.fill(ctx, x0, y0, z0, x1, y1, z1, "air")
end

-- Terrain query ---------------------------------------------------------------------

-- Return the y of the topmost solid block with air above it in a column,
-- scanning downward from the top of the ctx area. Nil when not found.
function Structures.surface_y(ctx, x, z)
	local c_air = cid("air")
	for y = ctx.maxp.y, ctx.minp.y, -1 do
		if inside(ctx, x, y, z) then
			local here = ctx.data[ctx.area:index(x, y, z)]
			local above = (y + 1 <= ctx.maxp.y)
				and ctx.data[ctx.area:index(x, y + 1, z)] or c_air
			if here ~= c_air and above == c_air then
				return y
			end
		end
	end
	return nil
end

-- Structure builders -----------------------------------------------------------------

-- Skyrim-style monolith face shrine. `pos` is the ground block directly under
-- the structure; a 7-wide x 9-tall x 3-deep ruin_stone facade is built on top
-- facing -z, with a recessed mouth/archway, brow ridge, two glowing eyes and
-- a small altar platform in front.
function Structures.face_shrine(ctx, pos, rng)
	local ox, oz = pos.x, pos.z
	local y0 = pos.y + 1 -- first built layer

	-- Facade mass (x: -3..3 relative, z: 0..2).
	Structures.fill(ctx, ox - 3, y0, oz, ox + 3, y0 + 8, oz + 2, RUIN)

	-- Brow ridge jutting out over the eyes.
	Structures.fill(ctx, ox - 3, y0 + 6, oz - 1, ox + 3, y0 + 7, oz - 1, RUIN)

	-- Recessed mouth / archway in the lower centre of the face.
	carve_air(ctx, ox - 1, y0, oz, ox + 1, y0 + 2, oz + 1)

	-- Eye sockets: recess the front layer, then light them with glow cores.
	for _, ex in ipairs({ox - 2, ox + 2}) do
		set(ctx, ex, y0 + 4, oz, "air")
		set(ctx, ex, y0 + 4, oz + 1, GLOW)
	end

	-- Weathering: knock a few random chunks out of the facade top.
	for _ = 1, rng(3, 6) do
		local wx = ox - 3 + rng(0, 6)
		local wy = y0 + 8 - rng(0, 2)
		local wz = oz + rng(0, 2)
		set(ctx, wx, wy, wz, "air")
	end

	-- Altar platform a few blocks in front of the mouth.
	Structures.fill(ctx, ox - 1, y0, oz - 4, ox + 1, y0, oz - 2, RUIN)
end

-- Post-apocalyptic sci-fi relay bunker. `pos` is the ground block under the
-- structure; a 9x9 cracked-concrete shell with rusted plating patches, a
-- broken roof, wall breaches, a grate floor and a glow-core beacon terminal.
-- Returns interior spawn spots for inhabitants.
function Structures.bunker(ctx, pos, rng)
	local ox, oz = pos.x, pos.z
	local y0 = pos.y + 1 -- interior floor layer sits on this

	-- Outer shell (9x9, five courses of cracked concrete).
	Structures.fill(ctx, ox - 4, y0, oz - 4, ox + 4, y0 + 5, oz + 4, CONCRETE)

	-- Hollow the interior and lay a grate floor inside.
	carve_air(ctx, ox - 3, y0 + 1, oz - 3, ox + 3, y0 + 4, oz + 3)
	Structures.fill(ctx, ox - 3, y0, oz - 3, ox + 3, y0, oz + 3, GRATE)

	-- Blast door opening on the front (-z) wall.
	carve_air(ctx, ox - 1, y0 + 1, oz - 4, ox + 1, y0 + 3, oz - 4)

	-- Broken roof: punch random holes through the top course.
	for _ = 1, rng(2, 4) do
		set(ctx, ox - 3 + rng(0, 6), y0 + 5, oz - 3 + rng(0, 6), "air")
	end

	-- Rusty plating patches scattered over the exterior walls.
	for _ = 1, rng(8, 14) do
		local side = rng(0, 3)
		local t = -4 + rng(0, 8)
		local wy = y0 + rng(0, 5)
		if side == 0 then
			set(ctx, ox + t, wy, oz - 4, RUSTED)
		elseif side == 1 then
			set(ctx, ox + t, wy, oz + 4, RUSTED)
		elseif side == 2 then
			set(ctx, ox - 4, wy, oz + t, RUSTED)
		else
			set(ctx, ox + 4, wy, oz + t, RUSTED)
		end
	end

	-- Ruined wall breaches: crumble random exterior sections.
	for _ = 1, rng(1, 3) do
		local side = rng(0, 3)
		local t = -3 + rng(0, 6)
		if side == 0 then
			carve_air(ctx, ox + t, y0 + 2, oz - 4, ox + t, y0 + 5, oz - 4)
		elseif side == 1 then
			carve_air(ctx, ox + t, y0 + 2, oz + 4, ox + t, y0 + 5, oz + 4)
		elseif side == 2 then
			carve_air(ctx, ox - 4, y0 + 2, oz + t, ox - 4, y0 + 5, oz + t)
		else
			carve_air(ctx, ox + 4, y0 + 2, oz + t, ox + 4, y0 + 5, oz + t)
		end
	end

	-- Beacon terminal in the back corner: concrete pedestal + glow core.
	set(ctx, ox - 2, y0 + 1, oz + 2, CONCRETE)
	set(ctx, ox - 2, y0 + 2, oz + 2, GLOW)

	return {
		{ x = ox + rng(-2, 2) + 0.5, y = y0 + 2, z = oz + rng(-2, 2) + 0.5 },
	}
end

-- Underground vault / bunker complex: four modular rooms (entry hall, living
-- quarters, reactor room with glow-core pillars, storage bay) linked by
-- 3-wide corridors, all carved within a 16x16 footprint anchored at `base`.
-- `base` is a corner block of the footprint; floor_y is the grate layer.
-- Returns interior spawn spots for inhabitants.
function Structures.vault(ctx, base, floor_y, rng)
	local fy = floor_y
	local H = 5 -- wall courses: fy (floor) .. fy + H - 1 (ceiling)

	-- Room interiors in footprint-relative coords (chunk-safe within 0..15).
	local rooms = {
		{ x0 = 2, z0 = 10, x1 = 6,  z1 = 14 }, -- entry hall
		{ x0 = 2, z0 = 2,  x1 = 7,  z1 = 5  }, -- living quarters
		{ x0 = 9, z0 = 9,  x1 = 13, z1 = 13 }, -- reactor room
		{ x0 = 9, z0 = 2,  x1 = 13, z1 = 6  }, -- storage bay
	}

	-- Corridors (interior rects) linking the rooms.
	local corridors = {
		{ x0 = 3,  z0 = 5, x1 = 5,  z1 = 10 }, -- quarters <-> entry hall
		{ x0 = 10, z0 = 6, x1 = 12, z1 = 9  }, -- storage <-> reactor room
		{ x0 = 6,  z0 = 10, x1 = 9, z1 = 12 }, -- entry hall <-> reactor room
	}

	local bx, bz = base.x, base.z

	-- 1) Fill all wall/ceiling slabs first (overlaps are harmless).
	for _, r in ipairs(rooms) do
		local mats = {CONCRETE, RUSTED, CONCRETE}
		local mat = mats[rng(1, #mats)]
		Structures.fill(ctx, bx + r.x0 - 1, fy, bz + r.z0 - 1,
			bx + r.x1 + 1, fy + H - 1, bz + r.z1 + 1, mat)
	end
	for _, c in ipairs(corridors) do
		Structures.fill(ctx, bx + c.x0 - 1, fy, bz + c.z0 - 1,
			bx + c.x1 + 1, fy + H - 1, bz + c.z1 + 1, CONCRETE)
	end

	-- 2) Carve room interiors and corridor air.
	for _, r in ipairs(rooms) do
		carve_air(ctx, bx + r.x0, fy + 1, bz + r.z0,
			bx + r.x1, fy + H - 2, bz + r.z1)
	end
	for _, c in ipairs(corridors) do
		carve_air(ctx, bx + c.x0, fy + 1, bz + c.z0,
			bx + c.x1, fy + H - 2, bz + c.z1)
	end

	-- 3) Grate floors under every walkable rect.
	for _, f in ipairs(rooms) do
		Structures.fill(ctx, bx + f.x0, fy, bz + f.z0,
			bx + f.x1, fy, bz + f.z1, GRATE)
	end
	for _, c in ipairs(corridors) do
		Structures.fill(ctx, bx + c.x0, fy, bz + c.z0,
			bx + c.x1, fy, bz + c.z1, GRATE)
	end

	-- 4) Reactor room: twin glow-core pillars and a wall terminal.
	local rx, rz = bx + 11, bz + 11
	for _, dy in ipairs({1, 2}) do
		set(ctx, rx - 1, fy + dy, rz, GLOW)
		set(ctx, rx + 1, fy + dy, rz - 2, GLOW)
	end
	set(ctx, bx + 9, fy + 2, bz + 10, RUSTED) -- terminal housing
	set(ctx, bx + 9, fy + 2, bz + 11, GLOW)

	-- 5) Choose 1-2 interior spots where villagers will move in.
	local spots = {
		{ x = bx + 4 + 0.5,  y = fy + 2, z = bz + 12 + 0.5 }, -- entry hall
		{ x = bx + 11 + 0.5, y = fy + 2, z = bz + 11 + 0.5 }, -- reactor room
		{ x = bx + 4 + 0.5,  y = fy + 2, z = bz + 3 + 0.5 },  -- quarters
	}
	local out = {}
	for _ = 1, rng(1, 2) do
		if #spots == 0 then break end
		out[#out + 1] = table.remove(spots, rng(1, #spots))
	end
	return out
end

-- Inhabitants -------------------------------------------------------------------

-- Queue NPC spawns inside generated structures so the ruins get dwellers.
function Structures.spawn_inhabitants(positions)
	for _, pos in ipairs(positions) do
		core.after(0.5, function()
			if core.registered_entities["craftler_npc:villager"] then
				core.add_entity(pos, "craftler_npc:villager")
			end
		end)
	end
end

return Structures