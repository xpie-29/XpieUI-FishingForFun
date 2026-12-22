-- Source for the Burning Crusade data pack: Outland.
-- Edit this file, then run:  luajit tools/build-pack.lua burningcrusade
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Burning Crusade expansion in the client tables
-- (references/fish-exp1.txt), checked one by one, read 2026-12-22:
--   Zones per lake and open water: https://warcraft.wiki.gg/wiki/Fishing_locations (Outland section).
--   Pools: https://warcraft.wiki.gg/wiki/Fishing_pool (Outland section; the page is marked outdated).
--   Item pages: https://warcraft.wiki.gg/wiki/Enormous_Barbed_Gill_Trout,
--   https://warcraft.wiki.gg/wiki/Huge_Spotted_Feltail (says only "an uncommon find while fishing in Outland"),
--   https://warcraft.wiki.gg/wiki/Bloodfin_Catfish, https://warcraft.wiki.gg/wiki/Crescent-Tail_Skullfish.
--   Wowhead item pages read by hand for two: https://www.wowhead.com/item=27515/huge-spotted-feltail
--   (fished in Zangarmarsh, Terokkar Forest, Nagrand) and https://www.wowhead.com/item=33823/bloodfin-catfish
--   (Deadwind Pass, Zul'Aman).
-- Bloodfin Catfish and Crescent-Tail Skullfish are Burning Crusade items but are caught in the Eastern Kingdoms:
-- Deadwind Pass and the Zul'Aman raid (a dungeon map, not a zone map, so it can't be seeded; the addon learns it).
-- That's why 13 Eastern Kingdoms is a map parent here.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Not included on purpose:
--   24477 Jaggal Clam Meat: comes from opening Jaggal Clams, not a catch itself.
--   Felblood Snapper and Mr. Pinchy: catches, but not fish-type trade goods (not in the expansion list).
return {
	id = "burningcrusade",
	folder = "XpieUI-FishingForFun/Packs/BurningCrusade",
	-- Zone names resolve only to zone maps under these parents.
	-- 101 Outland. Not Eastern Kingdoms: the two Zul'Aman fish would put Deadwind Pass (a Classic zone) in this
	-- pack's Atlas list. They have no seeded zone (Classic's convention for fish caught off any zone map).
	mapParents = { 101 },
	fish = {
		-- Outland-wide: open water in Zangarmarsh, Terokkar Forest, Nagrand, Netherstorm (Eco-Dome Midrealm),
		-- Hellfire Peninsula (Pools of Aggonar)
		{ id = 27422, name = "Barbed Gill Trout", size = "medium", zones = {
			"Nagrand", "Zangarmarsh", "Terokkar Forest", "Netherstorm", "Hellfire Peninsula" } },
		{ id = 27516, name = "Enormous Barbed Gill Trout", size = "large", zones = {
			"Nagrand", "Zangarmarsh", "Terokkar Forest", "Netherstorm" } },

		-- Zangarmarsh: Sporefish School, Brackish Mixed School
		{ id = 27429, name = "Zangarian Sporefish", size = "small", zones = { "Zangarmarsh" } },
		-- Brackish Mixed School (Zangarmarsh, Terokkar Forest)
		{ id = 27425, name = "Spotted Feltail", size = "medium", zones = { "Zangarmarsh", "Terokkar Forest", "Nagrand" } },
		{ id = 27515, name = "Huge Spotted Feltail", size = "large", zones = { "Zangarmarsh", "Terokkar Forest", "Nagrand" } },
		-- Brackish Mixed School, Highland Mixed School
		{ id = 27438, name = "Golden Darter", size = "small", zones = { "Terokkar Forest", "Zangarmarsh" } },

		-- Terokkar Forest: Highland Mixed School (the Highland Lakes)
		{ id = 27439, name = "Furious Crawdad", size = "small", zones = { "Terokkar Forest" } },

		-- Nagrand: Mudfish School, Bluefish School (also open water in Netherstorm's Eco-Dome Midrealm)
		{ id = 27435, name = "Figluster's Mudfish", size = "medium", zones = { "Nagrand", "Netherstorm" } },
		{ id = 27437, name = "Icefin Bluefish", size = "medium", zones = { "Nagrand", "Netherstorm" } },

		-- Eastern Kingdoms: Deadwind Pass and the Zul'Aman raid
		{ id = 33823, name = "Bloodfin Catfish", size = "medium", zones = {} },
		{ id = 33824, name = "Crescent-Tail Skullfish", size = "medium", zones = {} },
	},
}
