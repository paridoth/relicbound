-- craftler_dimensions: portals to bizarre dimensions, liminal spaces, and
-- random material realms. Three vertical dimension bands live far below the
-- overworld: the Liminal Backrooms, the Monolith Void, and Random Material
-- Chaos. Players travel via the Dimensional Rift Tuner (formspec + chat) or
-- by walking into a placed portal node.

craftler_dimensions = {}
local dims = craftler_dimensions

local modname = core.get_current_modname()
core.log("action", "craftler_dimensions loaded from "
	.. core.get_modpath(modname))

-- ---------------------------------------------------------------------------
-- Deterministic spatial hash (mapgen uses world coords, so chunks agree).
-- ---------------------------------------------------------------------------

local function fract(v) return v - math.floor(v) end

local function hash2(x, z)
	return fract(math.sin(x * 127.1 + z * 311.7 + 74.7) * 43758.5453)
end

-- ---------------------------------------------------------------------------
-- Dimension definitions
-- ---------------------------------------------------------------------------

dims.dimensions = {
	backrooms = {
		id = "backrooms", label = "Liminal Backrooms",
		y_base = -10000, y_min = -10025, y_max = -9975,
		arrival = {x = 0.5, y = -9999, z = 0.5},
		gravity = 1.0,
		sky = {r = 0.83, g = 0.79, b = 0.58},   -- eerie yellow-grey fog
		fog = {r = 0.72, g = 0.68, b = 0.50},
	},
	void = {
		id = "void", label = "Monolith Void",
		y_base = -15000, y_min = -15035, y_max = -14965,
		arrival = {x = 0.5, y = -15017, z = 0.5},
		gravity = 0.55,
		sky = {r = 0.05, g = 0.02, b = 0.10},   -- deep violet void
		fog = {r = 0.03, g = 0.01, b = 0.08},
	},
	chaos = {
		id = "chaos", label = "Random Material Chaos",
		y_base = -20000, y_min = -20035, y_max = -19965,
		arrival = {x = 0.5, y = -20017, z = 0.5},
		gravity = 1.0,
		sky = {r = 0.10, g = 0.45, b = 0.45},   -- surreal teal...
		fog = {r = 0.55, g = 0.38, b = 0.12},   -- ...amber haze
	},
}

-- Ordered list for dropdowns / chat validation.
dims.ORDER = {"overworld", "backrooms", "void", "chaos"}

-- ---------------------------------------------------------------------------
-- Nodes (9 material/pad nodes + the portal).
-- ---------------------------------------------------------------------------

---Node metadata helper (core.get_meta or the minetest alias).
local function node_meta(pos)
	local fn = core.get_meta
	if not fn then
		local mt = rawget(_G, "minetest")
		fn = mt and mt.get_meta
	end
	return fn and fn(pos) or nil
end

core.register_node("craftler_dimensions:liminal_wall", {
	description = "Damp Striped Wallpaper",
	tiles = {"dim_liminal_wall.png"},
	groups = {cracky = 3, oddly_protective = 1},
})

core.register_node("craftler_dimensions:liminal_carpet", {
	description = "Mustard Office Carpet",
	tiles = {"dim_liminal_carpet.png"},
	groups = {snappy = 1, soft = 1, carpet = 1},
})

core.register_node("craftler_dimensions:fluorescent_panel", {
	description = "Buzzing Light Panel",
	tiles = {"dim_fluorescent.png"},
	light_source = 6,
	groups = {cracky = 3},
})

core.register_node("craftler_dimensions:void_obsidian", {
	description = "Voidglass Obsidian",
	tiles = {"dim_void_obsidian.png"},
	groups = {cracky = 1, level = 2},
})

core.register_node("craftler_dimensions:crystal_lattice", {
	description = "Resonant Crystal Lattice",
	tiles = {"dim_crystal_lattice.png"},
	light_source = 4,
	groups = {cracky = 2, glass = 1, crystal = 1},
})

core.register_node("craftler_dimensions:bismuth", {
	description = "Iridescent Bismuth",
	tiles = {"dim_bismuth.png"},
	groups = {cracky = 3, metal = 1},
})

core.register_node("craftler_dimensions:static_glass", {
	description = "Static-Glitched Glass",
	tiles = {"dim_static_glass.png"},
	drawtype = "glasslike",
	use_texture_alpha = "blend",
	groups = {cracky = 3, glass = 1},
})

core.register_node("craftler_dimensions:plasma", {
	description = "Contained Plasma Cube",
	tiles = {"dim_plasma.png"},
	light_source = 10,
	groups = {cracky = 2, sparks = 1},
})

-- Arrival-pad beacon placed at every dimension's spawn point.
core.register_node("craftler_dimensions:rift_anchor", {
	description = "Dimensional Rift Anchor",
	tiles = {"dim_crystal_lattice.png"},
	light_source = 8,
	groups = {cracky = 2, crystal = 1},
})

-- The portal itself: non-walkable shimmering rift; its target dimension is
-- stored in node metadata ("target").
core.register_node("craftler_dimensions:portal", {
	description = "Dimensional Rift",
	drawtype = "glasslike",
	use_texture_alpha = "blend",
	tiles = {"dim_portal.png"},
	walkable = false,
	pointable = false,
	diggable = false,
	buildable_to = true,
	light_source = 12,
	post_effect_color = {a = 110, r = 110, g = 40, b = 180},
	paramtype2 = "facedir",
	groups = {portal = 1},
	on_construct = function(pos)
		local m = node_meta(pos)
		if m and m:get_string("target") == "" then
			m:set_string("target", "backrooms")
		end
	end,
})

-- ---------------------------------------------------------------------------
-- World seed helpers (used to pick the chaos dimension's materials).
-- ---------------------------------------------------------------------------

local function world_seed_num()
	local n = tonumber(core.get_world_seed and core.get_world_seed())
	if not n then
		n = tonumber(tostring(core.get_mapgen_setting("seed"))) or 0
	end
	return math.floor(math.abs(n)) % 2147483647
end

local chaos_cache
---Pick 2-3 bizarre materials for the chaos dimension from the world seed.
function dims.chaos_materials()
	if chaos_cache then return chaos_cache end
	local pool = {
		"craftler_dimensions:bismuth",
		"craftler_dimensions:static_glass",
		"craftler_dimensions:plasma",
		"craftler_dimensions:crystal_lattice",
		"craftler_structures:glow_core",
	}
	local rng = PseudoRandom(world_seed_num() + 7)
	local count = 2 + rng:next(0, 1) -- 2 or 3 materials
	local picks = {}
	local guard = 0
	while #picks < count and #pool > #picks and guard < 32 do
		guard = guard + 1
		local item = pool[rng:next(1, #pool)]
		local dup = false
		for _, p in ipairs(picks) do if p == item then dup = true end end
		if not dup and core.registered_nodes[item] then
			picks[#picks + 1] = item
		end
	end
	chaos_cache = picks
	return picks
end

-- ---------------------------------------------------------------------------
-- Mapgen: three deep-vertical dimension bands via VoxelManip.
-- ---------------------------------------------------------------------------

local function in_band(minp, maxp, dim)
	return minp.y <= dim.y_max and maxp.y >= dim.y_min
end

-- Endless backrooms maze: corridor grid every 7 blocks with occasional open
-- "rooms" carved between them; the origin lobby is always open.
local function backrooms_is_wall(x, z)
	if math.abs(x) <= 4 and math.abs(z) <= 4 then return false end
	local cx, cz = math.floor(x / 7), math.floor(z / 7)
	local lx = x - cx * 7
	local lz = z - cz * 7
	if lx == 0 or lz == 0 then return false end -- corridor grid
	if hash2(cx, cz) < 0.35 then
		return hash2(x, z) < 0.1 -- open room with stray pillars
	end
	return true
end

local function va_bounds(va)
	return va.MinEdge or va._min, va.MaxEdge or va._max
end

local function gen_backrooms(data, va, dim, cid)
	local vmin, vmax = va_bounds(va)
	local FLOOR = dim.y_base   -- -10000: carpet floor
	local CEIL = dim.y_base + 5 -- -9995: fluorescent grid ceiling
	local y0 = math.max(dim.y_min, vmin.y)
	local y1 = math.min(dim.y_max, vmax.y)
	for z = vmin.z, vmax.z do
		for x = vmin.x, vmax.x do
			local wall = backrooms_is_wall(x, z)
			for y = y0, y1 do
				local name
				if y < FLOOR then
					name = "craftler_dimensions:liminal_wall"
				elseif y == FLOOR then
					name = "craftler_dimensions:liminal_carpet"
				elseif y < CEIL then
					name = wall and "craftler_dimensions:liminal_wall"
						or "air"
				else
					-- Ceiling: fluorescent grid with dead dark tiles.
					if hash2(x * 3, z * 5) < 0.12 then
						name = "craftler_dimensions:liminal_wall"
					else
						name = "craftler_dimensions:fluorescent_panel"
					end
				end
				if name == "air" then
					data[va:index(x, y, z)] = cid["air"]
				else
					data[va:index(x, y, z)] = cid[name]
				end
			end
		end
	end
end

-- Monolith Void: obsidian floating islands with crystal spires over air.
local function gen_void(data, va, dim, cid)
	local vmin, vmax = va_bounds(va)
	local y0 = math.max(dim.y_min, vmin.y)
	local y1 = math.min(dim.y_max, vmax.y)
	for z = vmin.z, vmax.z do
		for x = vmin.x, vmax.x do
			-- Clear stone in the void band to air first!
			for y = y0, y1 do
				data[va:index(x, y, z)] = cid["air"]
			end
			local ix, iz = math.floor(x / 10), math.floor(z / 10)
			if hash2(ix + 3, iz - 8) > 0.45 then
				-- Island slab; top height wobbles a few blocks.
				local top = dim.y_base - 18
					+ math.floor(hash2(iz, ix + 5) * 7) - 3
				local thick = 3 + math.floor(hash2(ix + 9, iz + 4) * 4)
				for y = top - thick + 1, top do
					if va:contains(x, y, z) and y >= dim.y_min
							and y <= dim.y_max then
						data[va:index(x, y, z)] =
							cid["craftler_dimensions:void_obsidian"]
					end
				end
				-- Occasional crystal spire on the island surface.
				if hash2(x * 7, z * 5) > 0.92 then
					local h = 2 + math.floor(hash2(x - z, x + z) * 4)
					for dy = 1, h do
						local y = top + dy
						if va:contains(x, y, z) and y <= dim.y_max then
							data[va:index(x, y, z)] =
								cid["craftler_dimensions:crystal_lattice"]
						end
					end
					if cid["craftler_structures:glow_core"]
							and va:contains(x, top + h + 1, z) then
						data[va:index(x, top + h + 1, z)] =
							cid["craftler_structures:glow_core"]
					end
				end
			end
		end
	end
end

-- Random Material Chaos: floating pillars built from world-seed-picked
-- bizarre materials, with the occasional loot crate on top.
local function gen_chaos(data, va, dim, cid)
	local vmin, vmax = va_bounds(va)
	local mats = dims.chaos_materials()
	if #mats == 0 then return end
	local y0 = math.max(dim.y_min, vmin.y)
	local y1 = math.min(dim.y_max, vmax.y)
	for z = vmin.z, vmax.z do
		for x = vmin.x, vmax.x do
			-- Clear underground stone in the chaos band to air first!
			for y = y0, y1 do
				data[va:index(x, y, z)] = cid["air"]
			end
			-- Pillar placement is cell-deterministic (every 5x5 cell).
			local cx, cz = math.floor(x / 5), math.floor(z / 5)
			if hash2(cx + 11, cz - 3) > 0.82 then
				local base = dim.y_min + 6
					+ math.floor(hash2(cx * 3, cz * 7) * 40)
				local h = 3 + math.floor(hash2(cx - z, cz + x) * 9)
				local mat = mats[1 + (math.abs(cx * 13 + cz * 7)) % #mats]
				for dy = 0, h do
					local y = base + dy
					if va:contains(x, y, z) and y >= dim.y_min
							and y <= dim.y_max then
						data[va:index(x, y, z)] = cid[mat]
					end
				end
				-- Occasional loot crate capping a pillar.
				if hash2(cx + 5, cz + 9) > 0.93
						and core.registered_nodes["craftler_rpg:loot_crate"]
						and va:contains(x, base + h + 1, z) then
					data[va:index(x, base + h + 1, z)] =
						cid["craftler_rpg:loot_crate"]
				end
			end
		end
	end
end

-- Arrival pads + return portals are keyed by "built" so mapgen re-entry
-- stays idempotent.
local arrival_done = {}

---Ensure the arrival platform, rift anchor, and overworld-bound portal exist
---at a dimension's origin. Called from on_generated when that band loads.
function dims.ensure_arrival(dim)
	if arrival_done[dim.id] then return end
	local a = dim.arrival
	local floor_y = math.floor(a.y) -- top platform node sits just below feet

	-- Landing disc: 7x5 bismuth deck (void/chaos float over air; the
	-- backrooms floor already exists, so only reinforce its rim).
	if dim.id ~= "backrooms" then
		for dx = -3, 3 do
			for dz = -2, 2 do
				core.set_node({x = a.x + dx, y = floor_y, z = a.z + dz},
					{name = "craftler_dimensions:bismuth"})
			end
		end
	end

	-- Rift anchor beacon beside the landing spot.
	core.set_node({x = 3, y = floor_y + 1, z = 0},
		{name = "craftler_dimensions:rift_anchor"})

	-- Return portal to the overworld, one step off the pad.
	local door = dims.build_portal(
		{x = math.floor(a.x) + 5, y = floor_y + 1, z = 0}, "x", "overworld")
	if door then arrival_done[dim.id] = true end
end

core.register_on_generated(function(minp, maxp, _blockseed)
	local any_band = false
	for _, dim in pairs(dims.dimensions) do
		if in_band(minp, maxp, dim) then
			any_band = true
			break
		end
	end
	if not any_band then return end

	local vm, emin, emax = core.get_mapgen_object("voxelmanip")
	if not vm then return end
	local data = vm:get_data()
	local va = VoxelArea:new({MinEdge = emin, MaxEdge = emax})

	local cid = {air = core.get_content_id("air")}
	for _, name in ipairs({
			"craftler_dimensions:liminal_wall",
			"craftler_dimensions:liminal_carpet",
			"craftler_dimensions:fluorescent_panel",
			"craftler_dimensions:void_obsidian",
			"craftler_dimensions:crystal_lattice",
			"craftler_dimensions:bismuth",
			"craftler_dimensions:static_glass",
			"craftler_dimensions:plasma",
			"craftler_structures:glow_core",
			"craftler_rpg:loot_crate",
		}) do
		if core.registered_nodes[name] then
			cid[name] = core.get_content_id(name)
		end
	end

	for _, dim in pairs(dims.dimensions) do
		if in_band(minp, maxp, dim) then
			if dim.id == "backrooms" then
				gen_backrooms(data, va, dim, cid)
			elseif dim.id == "void" then
				gen_void(data, va, dim, cid)
			else
				gen_chaos(data, va, dim, cid)
			end
		end
	end

	vm:set_data(data)
	vm:calc_lighting()
	vm:write_to_map()

	-- Build arrival infrastructure when a chunk covering the origin loads.
	for _, dim in pairs(dims.dimensions) do
		if minp.x <= 0 and maxp.x >= 0
				and minp.z <= 0 and maxp.z >= 0
				and in_band(minp, maxp, dim) then
			dims.ensure_arrival(dim)
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Portal construction
-- ---------------------------------------------------------------------------

---Build a 3x4 frame with a 1x2 portal doorway standing on `floor_pos`, in
---the plane perpendicular to `axis` ("x" or "z"). Sets the portal's target
---dimension metadata. Returns the doorway bottom pos or nil.
function dims.build_portal(floor_pos, axis, target)
	local frame_name = core.registered_nodes["portal:portal_frame"]
		and "portal:portal_frame"
	or "craftler_dimensions:void_obsidian"

	-- Frame ring: 3 wide x 4 tall; opening at (0,1)-(0,2).
	for d = -1, 1 do
		for dy = 0, 3 do
			if not (d == 0 and (dy == 1 or dy == 2)) then
				local p = {x = floor_pos.x + (axis == "x" and 0 or d),
					y = floor_pos.y + dy,
					z = floor_pos.z + (axis == "z" and 0 or d)}
				core.set_node(p, {name = frame_name})
			end
		end
	end

	local door_y = floor_pos.y
	local facedir = (axis == "x") and 3 or 1
	for dy = 1, 2 do
		local p = {x = floor_pos.x, y = door_y + dy - 1, z = floor_pos.z}
		core.set_node(p, {name = "craftler_dimensions:portal",
			param2 = facedir})
		local m = node_meta(p)
		if m then m:set_string("target", target) end
	end
	return {x = floor_pos.x, y = door_y, z = floor_pos.z}
end

-- ---------------------------------------------------------------------------
-- Travel: sky/physics + teleporting
-- ---------------------------------------------------------------------------

---Apply per-dimension sky and physics to a player (guarded: not every mock
---or client build has set_sky).
function dims.apply_env(player, dim_id)
	local d = dim_id and dims.dimensions[dim_id]
	if player.set_physics_override then
		player:set_physics_override({gravity = d and d.gravity or 1.0})
	end
	if player.set_sky then
		if d then
			local rgb = {
				r = math.floor((d.sky.r or 0) * 255 + 0.5),
				g = math.floor((d.sky.g or 0) * 255 + 0.5),
				b = math.floor((d.sky.b or 0) * 255 + 0.5),
			}
			pcall(player.set_sky, player, {
				type = "plain",
				base_color = rgb,
				clouds = false,
			})
		else
			pcall(player.set_sky, player, {type = "regular", clouds = true})
		end
	end
end

---One-shot violet rift particle burst marking a teleport.
local function rift_burst(pos)
	if not pos then return end
	core.sound_play("craftler_portal", {pos = pos, gain = 0.6,
		max_hear_distance = 16}, true)
	core.add_particlespawner({
		amount = 60,
		time = 1.2,
		minpos = {x = pos.x - 0.6, y = pos.y, z = pos.z - 0.6},
		maxpos = {x = pos.x + 0.6, y = pos.y + 2.2, z = pos.z + 0.6},
		minvel = {x = -1.5, y = 0.5, z = -1.5},
		maxvel = {x = 1.5, y = 3.5, z = 1.5},
		mingravity = -2, maxgravity = -0.5,
		minexptime = 0.6, maxexptime = 1.4,
		minsize = 3, maxsize = 7,
		collisiondetection = false,
		texture = "fx_burst_violet.png",
		glow = 6,
	})
end

local function parse_pos(s)
	if core.string_to_pos then
		local p = core.string_to_pos(s)
		if p then return p end
	end
	if core.parse_pos_string then
		local p = core.parse_pos_string(s)
		if p then return p end
	end
	local x, y, z = tostring(s):match("([%d%.%-]+)[,%s]+([%d%.%-]+)[,%s]+([%d%.%-]+)")
	if not x then return nil end
	return {x = tonumber(x), y = tonumber(y), z = tonumber(z)}
end

---Teleport a player to a dimension's arrival pad, remembering their previous
---position for the /dim overworld return trip.
function dims.jump_to(name, dim_id)
	local player = core.get_player_by_name(name)
	if not player then return false, "Player not found." end
	if dim_id == "overworld" then
		local saved = player:get_meta():get_string("cd_return_overworld")
		local pos = saved ~= "" and parse_pos(saved) or nil
		if not pos then return false, "No overworld return point recorded yet." end
		player:set_pos(pos)
		dims.apply_env(player, nil)
		rift_burst(pos)
		core.chat_send_player(name, "Rift jump: back to the Overworld.")
		return true
	end
	local dim = dims.dimensions[dim_id]
	if not dim then return false, "Unknown dimension: " .. tostring(dim_id) end

	local p = player:get_pos()
	if p and p.y > -5000 then
		player:get_meta():set_string("cd_return_overworld",
			core.pos_to_string(p))
	end
	dims.ensure_arrival(dim)
	player:set_pos(dim.arrival)
	dims.apply_env(player, dim_id)
	rift_burst(dim.arrival)
	core.chat_send_player(name,
		("Rift jump: %s. A return portal hums nearby.")
		:format(dim.label))
	return true
end

---Open a portal doorway ~4 blocks in front of the player, attuned to `target`.
function dims.open_portal(player, target)
	local p = player:get_pos()
	if not p then return false end
	local yaw = player.get_look_horizontal and player:get_look_horizontal() or 0
	local fx = -math.sin(yaw or 0)
	local fz = math.cos(yaw or 0)
	local tx = math.floor(p.x + fx * 4 + 0.5)
	local tz = math.floor(p.z + fz * 4 + 0.5)
	-- Find a floor below the front point (scan down up to 6 blocks).
	local ty = math.floor(p.y)
	for y = ty - 1, ty - 7, -1 do
		local node = core.get_node_or_nil and
			core.get_node_or_nil({x = tx, y = y, z = tz}) or nil
		if node and node.name ~= "air" then
			ty = y + 1 -- first air above the floor
			break
		end
	end
	local axis = (math.abs(fx) >= math.abs(fz)) and "x" or "z"
	dims.build_portal({x = tx, y = ty, z = tz}, axis, target)
	core.chat_send_player(player:get_player_name(),
		("A %s-attuned rift shimmers open ahead. Step through.")
		:format(target))
	return true
end

-- ---------------------------------------------------------------------------
-- Dimensional Rift Tuner
-- ---------------------------------------------------------------------------

core.register_craftitem("craftler_dimensions:rift_tuner", {
	description = "Dimensional Rift Tuner",
	inventory_image = "dim_rift_tuner.png",
	on_use = function(itemstack, player)
		if player then dims.show_tuner(player:get_player_name()) end
		return itemstack
	end,
	on_secondary_use = function(itemstack, player)
		if player then dims.show_tuner(player:get_player_name()) end
		return itemstack
	end,
})

function dims.show_tuner(name)
	core.show_formspec(name, "craftler_dimensions:tuner",
		"size[7.5,5.4]"
		.. "label[0.35,0.2;Dimensional Rift Tuner]"
		.. "label[0.35,0.9;Choose a destination dimension:]"
		.. "dropdown[0.5,1.6;3.4,0.8;dim;Backrooms,Void,Chaos,Overworld;1]"
		.. "button[0.5,2.6;3.2,1.0;open_portal;Open Portal]"
		.. "button[4.0,2.6;3.0,1.0;rift_jump;Rift Jump]"
		.. "label[0.5,4.0;Open Portal builds a rift 4 blocks ahead.]"
		.. "label[0.5,4.5;Rift Jump teleports you there now!]")
end

local function resolve_dim_field(raw)
	if type(raw) == "string" then
		local low = raw:lower()
		for _, id in ipairs(dims.ORDER) do
			if id == low then return id end
		end
	end
	local idx = tonumber(raw)
	if idx then
		local list = {"overworld", "backrooms", "void", "chaos"}
		return list[idx + 1] or list[idx] or "backrooms"
	end
	return "backrooms"
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_dimensions:tuner" then return end
	local name = player:get_player_name()
	if fields.open_portal and fields.dim then
		dims.open_portal(player, resolve_dim_field(fields.dim))
	elseif fields.rift_jump and fields.dim then
		dims.jump_to(name, resolve_dim_field(fields.dim))
	end
end)

-- ---------------------------------------------------------------------------
-- Chat commands + new-player gift
-- ---------------------------------------------------------------------------

core.register_on_newplayer(function(player)
	local inv = player:get_inventory()
	if inv then
		inv:add_item("main", "craftler_dimensions:rift_tuner")
	end
	core.chat_send_player(player:get_player_name(),
		"You received a Dimensional Rift Tuner! Use it (or /dim) to travel.")
end)

core.register_chatcommand("give_tuner", {
	description = "Give yourself (or the named player) a Rift Tuner.",
	params = "[name]",
	func = function(name, param)
		local target = (param and param ~= "") and param or name
		local player = core.get_player_by_name(target)
		if not player then return false, "Player not found." end
		local inv = player:get_inventory()
		if inv then inv:add_item("main", "craftler_dimensions:rift_tuner") end
		return true, target .. " receives a Dimensional Rift Tuner."
	end,
})

core.register_chatcommand("dim", {
	description = "Rift-jump to a dimension: overworld|backrooms|void|chaos.",
	params = "[overworld|backrooms|void|chaos]",
	func = function(name, param)
		local target = (param or ""):match("%S+")
		if not target then
			return false, "Usage: /dim [overworld|backrooms|void|chaos]"
		end
		target = target:lower()
		for _, id in ipairs(dims.ORDER) do
			if id == target then return dims.jump_to(name, target) end
		end
		return false, "Unknown dimension: " .. target
	end,
})

-- ---------------------------------------------------------------------------
-- Globalstep: walking into a portal teleports you to its target.
-- ---------------------------------------------------------------------------

local step_acc = 0
core.register_globalstep(function(dtime)
	step_acc = step_acc + (dtime or 0)
	if step_acc < 0.4 then return end
	step_acc = 0
	for _, player in ipairs(core.get_connected_players()) do
		local p = player:get_pos()
		if p and type(player.get_inventory) == "function" then
			local under = {x = math.floor(p.x), y = math.floor(p.y + 0.1),
				z = math.floor(p.z)}
			local node = core.get_node(under)
			if node and node.name == "craftler_dimensions:portal" then
				local m = node_meta(under)
				local target = (m and m:get_string("target")) or "backrooms"
				dims.jump_to(player:get_player_name(), target)
			end
		end
	end
end)

-- Restore sky/physics for players already standing in a dimension on join.
core.register_on_joinplayer(function(player)
	core.after(1, function()
		if not player or not player:get_pos() then return end
		local y = player:get_pos().y
		for _, d in pairs(dims.dimensions) do
			if y <= d.y_max and y >= d.y_min then
				dims.apply_env(player, d.id)
				return
			end
		end
		dims.apply_env(player, nil)
	end)
end)