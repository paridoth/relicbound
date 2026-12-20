-- books.lua — readable multi-chapter books: the Explorer's Field Guide and
-- the World Chronicle Tome. Both open a shared formspec UI ("craftler_core:book_ui").

local book_views = {} -- player name -> {book = "guide"|"lore", page = string|nil}

-- Chapter copy for the field guide ------------------------------------------------

local GUIDE_CHAPTERS = {
	{
		title = "1) Basics & Safe Zone",
		text = [[

Welcome to the post-collapse frontier!

== Sanctuary Mansion ==
The Sanctuary Mansion is your safe zone: monsters cannot harm you inside its grounds.
Restock, plan and gather yourself there before pushing into the wilds.
Find one with /spawn_sanctuary if you are lost.
You start ready to explore — no tree-punching required.
The world's designers read every entry.]],
	},
	{
		title = "2) Combat & RPG",
		text = [[
Level up to grow stronger; your level and total XP follow you across the world.
Mix schools to suit your hunting style.
Better gear means deeper hunts — fight things above your level for a chance at prestige drops.]],
	},
	{
		title = "3) Tech, Magic & Travel",
		text = [[
Fuel-hungry, but nothing outruns a well-oiled hoverbike on flats.
Limited flight for those who walk the Arcane path.
Tune a Rift Tuner to open passages to other dimensions — new biomes, new loot, new danger.]],
	},
	{
		title = "4) Co-op & Ghost Mode",
		text = [[

Monsters pass right through you; your nametag gains a [Ghost] prefix so friends know you are in builder mode.
Never hunt alone if you can help it.
Beacons mark safe havens on your wayfinder and draw NPC settlers to your cause.]],
	},
}

-- Menu / page rendering --------------------------------------------------------------

local function guide_menu_formspec()
	return "formspec_version[3]size[8,7]"
		.. "label[0.4,0.2,Explorer's Field Guide — choose a chapter:]"
		.. "button[0.5,1.0;7,0.9;ch1;" .. core.formspec_escape(GUIDE_CHAPTERS[1].title) .. "]"
		.. "button[0.5,2.0;7,0.9;ch2;" .. core.formspec_escape(GUIDE_CHAPTERS[2].title) .. "]"
		.. "button[0.5,3.0;7,0.9;ch3;" .. core.formspec_escape(GUIDE_CHAPTERS[3].title) .. "]"
		.. "button[0.5,4.0;7,0.9;ch4;" .. core.formspec_escape(GUIDE_CHAPTERS[4].title) .. "]"
end

local function lore_menu_formspec()
	return "formspec_version[3]size[8,4]"
		.. "label[0.4,0.2,World Chronicle Tome — choose a chapter:]"
		.. "button[0.5,1.0;7,0.9;chronicle;The World's Chronicle]"
end

local function page_formspec(title, body)
	return "formspec_version[3]size[9,8]"
		.. "label[0.4,0.2," .. core.formspec_escape(title) .. "]"
		.. "textarea[0.3,0.7;8.5,6.8;;" .. core.formspec_escape(body) .. ";]"
		.. "button[3.2,7.1;2.5,0.8;back;Back]"
end

local function build_chronicle_page()
	local lines = {}
	lines[#lines + 1] = "== The World's Chronicle =="
	lines[#lines + 1] = ""
	if craftler_lore and craftler_lore.get_world then
		local ok, w = pcall(craftler_lore.get_world)
		if ok and type(w) == "table" then
			lines[#lines + 1] = "World: " .. tostring(w.world_name or "?")
			lines[#lines + 1] = ""
			if w.cataclysm then
				lines[#lines + 1] = ("Cataclysm: %s (Year %s)"):format(
					tostring(w.cataclysm.name or "?"), tostring(w.cataclysm.year or "?"))
				lines[#lines + 1] = tostring(w.cataclysm.summary or "")
				lines[#lines + 1] = ""
			end
			lines[#lines + 1] = "== Factions =="
			for _, fac in ipairs(w.factions or {}) do
				lines[#lines + 1] = ("• %s — %s (led by %s)")
					:format(tostring(fac.name or "?"), tostring(fac.ideology or ""),
						tostring(fac.leader or "?"))
			end
			lines[#lines + 1] = ""
			lines[#lines + 1] = "== Timeline =="
			for _, ev in ipairs(w.events or {}) do
				lines[#lines + 1] = ("Year %s — %s"):format(
					tostring(ev.year or "?"), tostring(ev.title or ""))
				lines[#lines + 1] = "   " .. tostring(ev.text or "")
			end
			lines[#lines + 1] = ""
			lines[#lines + 1] = "== Lost Relics =="
			for _, rel in ipairs(w.relics or {}) do
				lines[#lines + 1] = ("• %s (origin: %s)"):format(
					tostring(rel.name or "?"), tostring(rel.origin_faction or "?"))
			end
		else
			lines[#lines + 1] = "The chronicle is unreadable in this age."
		end
	else
		lines[#lines + 1] = "The Chronicle has not yet been written in this world."
	end
	return page_formspec("World Chronicle", table.concat(lines, "\n"))
end

local function open_menu(name)
	core.show_formspec(name, "craftler_core:book_ui", guide_menu_formspec())
	book_views[name] = {book = "guide", page = nil}
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= "craftler_core:book_ui" then return end
	local name = player:get_player_name()
	local view = book_views[name]
	if not view then view = {book = "guide"} end

	if fields.close or fields.quit then
		book_views[name] = nil
		return true
	end

	if fields.back then
		-- Return to this book's menu.
		if view.book == "lore" then
			core.show_formspec(name, "craftler_core:book_ui", lore_menu_formspec())
		else
			core.show_formspec(name, "craftler_core:book_ui", guide_menu_formspec())
		end
		view.page = nil
		return true
	end

	if view.book == "lore" and fields.chronicle then
		core.show_formspec(name, "craftler_core:book_ui", build_chronicle_page())
		view.page = "chronicle"
		return true
	end

	for i = 1, 4 do
		if fields["ch" .. i] then
			local ch = GUIDE_CHAPTERS[i]
			core.show_formspec(name, "craftler_core:book_ui",
				page_formspec(ch.title, ch.text))
			view.page = tostring(i)
			return true
		end
	end
	return true
end)

-- Items ---------------------------------------------------------------------------

core.register_craftitem("craftler_core:guide_book", {
	description = "Explorer's Field Guide",
	inventory_image = "craftler_guide_book.png",
	stack_max = 1,
	on_use = function(itemstack, user)
		if user then open_menu(user:get_player_name()) end
		return itemstack
	end,
	on_secondary_use = function(itemstack, user)
		if user then open_menu(user:get_player_name()) end
		return itemstack
	end,
})

core.register_craftitem("craftler_core:lore_book", {
	description = "World Chronicle Tome",
	inventory_image = "craftler_lore_book.png",
	stack_max = 1,
	on_use = function(itemstack, user)
		if user then
			core.show_formspec(user:get_player_name(), "craftler_core:book_ui",
				lore_menu_formspec())
			book_views[user:get_player_name()] = {book = "lore", page = nil}
		end
		return itemstack
	end,
	on_secondary_use = function(itemstack, user)
		if user then
			core.show_formspec(user:get_player_name(), "craftler_core:book_ui",
				lore_menu_formspec())
			book_views[user:get_player_name()] = {book = "lore", page = nil}
		end
		return itemstack
	end,
})

-- New players leave home with both books --------------------------------------------

core.register_on_newplayer(function(player)
	local inv = player:get_inventory()
	if not inv then return end
	inv:add_item("main", {name = "craftler_core:guide_book", count = 1})
	inv:add_item("main", {name = "craftler_core:lore_book", count = 1})
end)

core.register_chatcommand("give_books", {
	description = "Receive an Explorer's Field Guide and a World Chronicle Tome.",
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local inv = player:get_inventory()
		if not inv then return false, "No inventory." end
		inv:add_item("main", {name = "craftler_core:guide_book", count = 1})
		inv:add_item("main", {name = "craftler_core:lore_book", count = 1})
		return true, "The scribe hands you both books."
	end,
})