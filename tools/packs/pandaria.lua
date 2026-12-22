-- Source for the Mists of Pandaria data pack: Pandaria, the Isle of Thunder and the Timeless Isle.
-- Edit this file, then run:  luajit tools/build-pack.lua pandaria
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Mists expansion in the client tables
-- (references/fish-exp4.txt), checked one by one, read 2026-12-22:
--   Pools: https://warcraft.wiki.gg/wiki/Fishing_pool (Pandaria section; the page is marked outdated).
--   Item pages on warcraft.wiki.gg: Golden_Carp, Giant_Mantis_Shrimp, Reef_Octopus, Spinefish, Jewel_Danio,
--   Emperor_Salmon, Tiger_Gourami, Redbelly_Mandarin, Jade_Lungfish, Krasarang_Paddlefish
--   (https://warcraft.wiki.gg/wiki/<name>).
-- Retail changes: the Vale of Eternal Blossoms lost most of its lakes and rivers in 5.4, so its schools are gone;
-- Jewel Danio moved to the Timeless Isle. The Vale has two zone maps (390 and the 8.3 assault map 1530); the build
-- seeds the first and the addon learns the other from real catches.
-- Golden Carp: "the most common fish caught when fishing in any type body of water" in Pandaria, in no pool; its
-- zones are every Pandaria zone with water.
-- Reef Octopus and Giant Mantis Shrimp: swarms "along the coasts of Pandaria"; the wiki names no zones except the
-- Isle of Thunder and the Timeless Isle (shrimp), so the coastal zones are our reading of the map.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Not included on purpose: nothing. Reef Octopus and Jade Lungfish are also sold by Nam Ironpaw, but are caught.
return {
	id = "pandaria",
	folder = "XpieUI-FishingForFun/Packs/Pandaria",
	-- Zone names resolve only to zone maps under these parents.
	-- 424 Pandaria
	mapParents = { 424 },
	fish = {
		-- All of Pandaria: open water, no pool
		{ id = 74866, name = "Golden Carp", size = "medium", zones = {
			"Valley of the Four Winds", "The Jade Forest", "Krasarang Wilds", "Kun-Lai Summit", "Townlong Steppes",
			"Dread Wastes", "The Veiled Stair", "Vale of Eternal Blossoms", "Isle of Thunder", "Timeless Isle" } },

		-- The Jade Forest: Jade Lungfish School
		{ id = 74856, name = "Jade Lungfish", size = "medium", zones = { "The Jade Forest" } },

		-- Valley of the Four Winds, Krasarang Wilds: Krasarang Paddlefish School, Emperor Salmon School
		{ id = 74865, name = "Krasarang Paddlefish", size = "large", zones = { "Krasarang Wilds", "Valley of the Four Winds" } },
		{ id = 74859, name = "Emperor Salmon", size = "large", zones = {
			"Valley of the Four Winds", "Krasarang Wilds", "Townlong Steppes", "Vale of Eternal Blossoms" } },

		-- Kun-Lai Summit, The Veiled Stair: Tiger Gourami School
		{ id = 74861, name = "Tiger Gourami", size = "small", zones = { "Kun-Lai Summit", "The Veiled Stair" } },

		-- Townlong Steppes: Redbelly Mandarin School (also open freshwater in The Jade Forest)
		{ id = 74860, name = "Redbelly Mandarin", size = "small", zones = {
			"Townlong Steppes", "The Jade Forest", "Vale of Eternal Blossoms" } },

		-- Kun-Lai Summit, Dread Wastes, Townlong Steppes, The Jade Forest: Spinefish School
		{ id = 83064, name = "Spinefish", size = "medium", zones = {
			"Dread Wastes", "Kun-Lai Summit", "Townlong Steppes", "The Jade Forest" } },

		-- Coasts: Reef Octopus Swarm, Giant Mantis Shrimp Swarm
		{ id = 74864, name = "Reef Octopus", size = "large", zones = {
			"Krasarang Wilds", "The Jade Forest", "Valley of the Four Winds", "Kun-Lai Summit", "Townlong Steppes",
			"Dread Wastes" } }, -- zones unconfirmed
		{ id = 74857, name = "Giant Mantis Shrimp", size = "medium", zones = {
			"Isle of Thunder", "Timeless Isle", "Krasarang Wilds", "The Jade Forest", "Valley of the Four Winds",
			"Kun-Lai Summit", "Townlong Steppes", "Dread Wastes" } }, -- zones unconfirmed past the two isles

		-- Timeless Isle: Jewel Danio School and open water (the Vale of Eternal Blossoms before 5.4)
		{ id = 74863, name = "Jewel Danio", size = "small", zones = { "Timeless Isle" } },
	},
}
