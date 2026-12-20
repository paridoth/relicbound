-- books.lua — readable multi-chapter books: the Explorer's Field Guide and
-- the World Chronicle Tome. Both open a shared formspec UI ("craftler_core:book_ui").

local book_views = {} -- player name -> {book = "guide"|"lore", page = string|nil}

-- Chapter copy for the field guide ------------------------------------------------

local GUIDE_CHAPTERS = {
	{
		title = "1) Sanctuary Estate & Safe Zone",
		text = [[Welcome to Relicbound!

== The Sanctuary Estate ==
Every world begins inside your walled 43x43 Sanctuary Estate — a safe zone where monsters cannot harm you.
Inside the estate you will find:
• Grand 2-Story Manor, Library, Wardrobe Wall (/wardrobe), & Auto-Stash Vault (/stash)
• LLM-powered Estate Staff (Alaric the Butler, Barnaby the Rancher, Lyra the Architect, & the Design Scribe)
• Irrigated Herb Gardens, Livestock Paddock, & Monster Rancher Conservatory
• Sanctuary Architect Table (/mansion_build) to snap-build Sims-style mansion wings
• Frontier Barrier Gate at the south archway — step through to warp 120 blocks into the dangerous Wilderness Frontier, and use /sanctuary anytime to return home!

Have an idea while playing? Right-click the Design Scribe or run /idea <your note>.]],
	},
	{
		title = "2) Combat, Scarce Relics & Gravestones",
		text = [[== Diablo-Style RPG & Scarce-Charge Loot ==
Open your inventory (I) to view Character, Chronicle, Factions, and Quests tabs.
• Invest stat points into Might (melee & HP), Tech (ranged & gadgets), and Arcane (spells & wards).
• Cast active skills with /cast cleave | turret | nova | ward.
• Socket runes into your wielded weapon with /socket (Flame, Frost, Volt, Aether Core).
• Scarce Charges: Common workhorse weapons last ~120 uses; Legendary relics unleash massive power for ~18 charges before shattering! Keep workhorse gear handy and save relics for bosses.

== Wilderness Death & Gravestones ==
If you fall outside the Sanctuary, an Adventurer Gravestone rises at your death site holding your gear (books & wayfinder stay with you). You respawn safely at the Sanctuary — trek back and right-click your gravestone to recover everything!]],
	},
	{
		title = "3) Tech x Magic, Dimensions & Mini-Games",
		text = [[== Asymmetric Tech & Magic ==
• Flight: Craft a Scrap Jetpack (scales with Tech) or Tome of Aether Flight (scales with Arcane).
• Mounts: Ride a Hoverbike or soar on an Aether Steed (/give_travel for testing).
• Cross-Synergies: Build a Tech Bench or Arcane Altar to craft Overclocked Spellblades, Arcane Railguns, Magitech Wings, and Stasis Turrets.

== Bizarre Dimensions ==
Use your Dimensional Rift Tuner (or /dim backrooms | void | chaos | overworld) to open portals or rift-jump into the Liminal Backrooms, low-gravity Monolith Void, or seed-randomized Material Chaos.

== Sanctuary Homestead, Ranch & Tycoon ==
• Till soil with a Gardener's Trowel, grow Aether Herbs, and feed/milk livestock (/give_homestead).
• Hatch & evolve combat companions at the Monster Rancher Shrine (/give_ranch).
• Upgrade passive Workshop Extractors and run the 14-platform Sky Obby (/spawn_obby).]],
	},
	{
		title = "4) Co-op, Ghost Mode, Factions & Pets",
		text = [[== Co-op & Ghost Builder Mode ==
• Hunting near co-op allies grants +25% bonus XP and shared loot rolls.
• Want to decorate, explore, or hang out with friends stress-free? Toggle /ghost for invulnerable Ghost Builder Mode (free Mansion Wing building, floaty jump physics, and [Ghost] nametag).

== Factions, Village Adoption & Talking Pets ==
• Four world factions shift between War and Alliance over time. Adopt procedural wasteland villages at their Settlement Beacon to become Hero Patron (+rep & periodic tribute) and defend against raider waves!
• Summon talking dogs, cats, birds, frogs, and snakes with a Pet Whistle or /spawn_pet <species>.
• Toggle fullbright dark vision anytime with /nv (or /nightvision).]],
	},
}

-- Menu / page rendering --------------------------------------------------------------

local function guide_menu_formspec()
	return "formspec_version[3]size[8,6]"
		.. "label[0.4,0.4;Relicbound Field Guide — choose a chapter:]"
		.. "button[0.5,1.0;7,0.9;ch1;" .. core.formspec_escape(GUIDE_CHAPTERS[1].title) .. "]"
		.. "button[0.5,2.1;7,0.9;ch2;" .. core.formspec_escape(GUIDE_CHAPTERS[2].title) .. "]"
		.. "button[0.5,3.2;7,0.9;ch3;" .. core.formspec_escape(GUIDE_CHAPTERS[3].title) .. "]"
		.. "button[0.5,4.3;7,0.9;ch4;" .. core.formspec_escape(GUIDE_CHAPTERS[4].title) .. "]"
end

local function lore_menu_formspec()
	return "formspec_version[3]size[8,3]"
		.. "label[0.4,0.4;World Chronicle Tome — choose a chapter:]"
		.. "button[0.5,1.1;7,0.9;chronicle;The World's Chronicle]"
end

local function page_formspec(title, body)
	return "formspec_version[3]size[9,8.2]"
		.. "label[0.4,0.35;" .. core.formspec_escape(title) .. "]"
		.. "textarea[0.3,0.75;8.4,6.2;;;" .. core.formspec_escape(body) .. "]"
		.. "button[3.25,7.2;2.5,0.8;back;Back]"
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
			if w.epochs and #w.epochs > 0 then
				lines[#lines + 1] = "== Historical Epochs =="
				for _, ep in ipairs(w.epochs) do
					lines[#lines + 1] = ("• Years %s–%s: %s — %s"):format(
						tostring(ep.start_year or "?"),
						tostring(ep.end_year or "?"),
						tostring(ep.name or "?"),
						tostring(ep.theme or ""))
				end
				lines[#lines + 1] = ""
			end
			lines[#lines + 1] = "== Factions =="
			for _, fac in ipairs(w.factions or {}) do
				lines[#lines + 1] = ("• %s [%s] — %s (led by %s)")
					:format(tostring(fac.name or "?"),
						tostring(fac.archetype or "Faction"),
						tostring(fac.ideology or ""),
						tostring(fac.leader or "?"))
			end
			lines[#lines + 1] = ""
			lines[#lines + 1] = "== Timeline =="
			for _, ev in ipairs(w.events or {}) do
				lines[#lines + 1] = ("Year %s — %s"):format(
					tostring(ev.year or ev.date or "?"), tostring(ev.title or ""))
				lines[#lines + 1] = "   " .. tostring(ev.text or ev.body or "")
			end
			lines[#lines + 1] = ""
			lines[#lines + 1] = "== Lost Relics =="
			for _, rel in ipairs(w.relics or {}) do
				lines[#lines + 1] = ("• %s (origin: %s)"):format(
					tostring(rel.name or "?"), tostring(rel.origin_faction or "?"))
			end
			if w.secrets and #w.secrets > 0 then
				lines[#lines + 1] = ""
				lines[#lines + 1] = "== Rumored Secrets & Legends =="
				for _, sec in ipairs(w.secrets) do
					lines[#lines + 1] = ("• %s (%s): %s"):format(
						tostring(sec.secret or "?"),
						tostring(sec.site or "unknown site"),
						tostring(sec.hint or ""))
				end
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