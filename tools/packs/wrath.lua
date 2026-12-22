-- Source for the Wrath of the Lich King data pack: Northrend.
-- Edit this file, then run:  luajit tools/build-pack.lua wrath
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Wrath expansion in the client tables
-- (references/fish-exp2.txt), checked one by one, read 2026-12-22:
--   Open water per zone: https://warcraft.wiki.gg/wiki/Fishing_locations (Northrend section).
--   Pools: https://warcraft.wiki.gg/wiki/Fishing_pool (Northrend section; the page is marked outdated).
--   Item pages: https://warcraft.wiki.gg/wiki/Pygmy_Suckerfish, https://warcraft.wiki.gg/wiki/Barrelhead_Goby,
--   https://warcraft.wiki.gg/wiki/Moonglow_Cuttlefish, https://warcraft.wiki.gg/wiki/Deep_Sea_Monsterbelly.
-- The Frozen Sea (Northrend's southern sea) has no zone map of its own. The sources place its fish "off the coast
-- of Borean Tundra" and "south of Moa'ki Harbor" (Dragonblight), so those two zones are the seeds; which map the
-- game reports out at sea is unconfirmed, and the addon learns it from real catches.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Not included on purpose:
--   36782 Succulent Clam Meat: comes from opening Darkwater Clams, not a catch itself.
--   Dalaran's fountain coins and the Dalaran fish (Fountain Goldfish, Sewer Carp and the like): not fish-type
--   trade goods (not in the expansion list); the coins aren't fish.
return {
	id = "wrath",
	folder = "XpieUI-FishingForFun/Packs/Wrath",
	-- Zone names resolve only to zone maps under these parents.
	-- 113 Northrend
	mapParents = { 113 },
	fish = {
		-- Northrend-wide: most schools and open water (rarely from Glassfin Minnow schools)
		{ id = 40199, name = "Pygmy Suckerfish", size = "small", zones = {
			"Borean Tundra", "Crystalsong Forest", "Dragonblight", "Grizzly Hills", "Howling Fjord", "Sholazar Basin" } },
		{ id = 41808, name = "Bonescale Snapper", size = "medium", zones = {
			"Borean Tundra", "Crystalsong Forest", "Dragonblight", "Grizzly Hills", "Howling Fjord" } },
		{ id = 41803, name = "Rockfin Grouper", size = "large", zones = {
			"Borean Tundra", "Dragonblight", "Grizzly Hills", "Howling Fjord" } },

		-- Borean Tundra: Borean Man O' War School, Imperial Manta Ray School, Musselback Sculpin School
		{ id = 41805, name = "Borean Man O' War", size = "medium", zones = {
			"Borean Tundra", "Dragonblight", "Grizzly Hills", "Howling Fjord" } },
		-- Imperial Manta Ray School: Borean Tundra, Dragonblight, Grizzly Hills
		{ id = 41802, name = "Imperial Manta Ray", size = "huge", zones = {
			"Borean Tundra", "Dragonblight", "Grizzly Hills", "Howling Fjord" } },
		-- Musselback Sculpin School: Borean Tundra, Dragonblight
		{ id = 41806, name = "Musselback Sculpin", size = "medium", zones = { "Borean Tundra", "Dragonblight", "Wintergrasp" } },

		-- Dragonblight: Dragonfin Angelfish School
		{ id = 41807, name = "Dragonfin Angelfish", size = "medium", zones = { "Dragonblight", "Borean Tundra" } },

		-- The Frozen Sea: Deep Sea Monsterbelly School, Moonglow Cuttlefish School
		{ id = 41800, name = "Deep Sea Monsterbelly", size = "huge", zones = { "Borean Tundra", "Dragonblight" } }, -- zones unconfirmed
		{ id = 41801, name = "Moonglow Cuttlefish", size = "medium", zones = { "Dragonblight", "Borean Tundra" } }, -- zones unconfirmed

		-- Howling Fjord: Fangtooth Herring School (also Grizzly Hills)
		{ id = 41810, name = "Fangtooth Herring", size = "small", zones = { "Howling Fjord", "Grizzly Hills" } },

		-- Grizzly Hills: Glacial Salmon School (also open water in Howling Fjord and Wintergrasp)
		{ id = 41809, name = "Glacial Salmon", size = "large", zones = { "Grizzly Hills", "Howling Fjord", "Wintergrasp" } },

		-- Sholazar Basin: Nettlefish School (also open water in Wintergrasp)
		{ id = 41813, name = "Nettlefish", size = "medium", zones = { "Sholazar Basin", "Wintergrasp" } },
		{ id = 41812, name = "Barrelhead Goby", size = "small", zones = { "Sholazar Basin" } },

		-- Crystalsong Forest: Glassfin Minnow School
		{ id = 41814, name = "Glassfin Minnow", size = "small", zones = { "Crystalsong Forest" } },
	},
}
