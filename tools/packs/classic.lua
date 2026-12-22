-- Source for the Classic data pack (Vanilla + Cataclysm: the old world on retail).
-- Edit this file, then run:  luajit tools/build-pack.lua classic
-- The build checks every item ID and name against the client tables (wago.tools exports
-- in references/wago/) and turns zone names into uiMapIDs. It writes
-- XpieUI-FishingForFun/Packs/Classic/Fish.lua. Never edit the generated file by hand.
--
-- Fields per fish:
--   id, name   item ID and its enUS name. The name only checks the ID; the addon never stores names.
--   size       "small" | "medium" | "large" | "huge" (weight ranges live in the core, Weights.lua)
--   zones      zone names where it's caught (seeded). The addon learns more from real catches.
--   native     zones where Legendary specimens can appear (Phase 3). Defaults to the first zone.
--   hint       when the source gives only general guidance and no zone list: a key the core
--              turns into a localized line (see HINTS in Journal.lua).
--   when       "day" | "night" | "summer" | "winter" (catch-time limits)
--   event      "stv" (Stranglethorn Fishing Extravaganza)
--
-- Zones come from warcraft.wiki.gg item pages, read 2026-12-20. Most of those pages describe the
-- original world, so treat seeds as a starting point: learned data confirms or extends them.
-- Not included on purpose:
--   8959 Raw Spinefin Halibut, 62791 Blood Shrimp: not fishing catches (mob loot, containers)
--   21552 Striped Yellowtail: vendor item
--   19804 Pale Ghoulfish: never released
--   "N Pound" trophies (6292, 6309, 13876, 13901, 13907, 13914, 13882 and their siblings):
--   no source confirms they're still catchable. Caught ones still show under "Other catches".
return {
	id = "classic",
	-- Zone names resolve only to zone maps under these parents.
	-- 12 Kalimdor, 13 Eastern Kingdoms, 948 The Maelstrom, 203 Vashj'ir, 224 Stranglethorn Vale
	mapParents = { 12, 13, 948, 203, 224 },
	fish = {
		-- Low-level waters
		{ id = 6291, name = "Raw Brilliant Smallfish", size = "small", zones = { "Loch Modan" }, hint = "lowLevel" },
		{ id = 6289, name = "Raw Longjaw Mud Snapper", size = "small", zones = {
			"Ashenvale", "Darnassus", "Darkshore", "Dun Morogh", "Elwynn Forest", "Hillsbrad Foothills",
			"Loch Modan", "Mulgore", "Redridge Mountains", "Stonetalon Mountains", "Northern Barrens",
			"Southern Barrens", "Tirisfal Glades", "Westfall" }, native = { "Elwynn Forest" } },
		{ id = 6303, name = "Raw Slitherskin Mackerel", size = "small", zones = {}, hint = "lowCoast" },
		{ id = 6299, name = "Sickly Looking Fish", size = "small", zones = { "Tirisfal Glades", "Silverpine Forest", "Undercity" } },
		{ id = 6308, name = "Raw Bristle Whisker Catfish", size = "medium", zones = {} },
		{ id = 6317, name = "Raw Loch Frenzy", size = "small", zones = { "Loch Modan" } },
		{ id = 6361, name = "Raw Rainbow Fin Albacore", size = "medium", zones = {
			"Darkshore", "Ashenvale", "Bloodmyst Isle", "Durotar", "Hillsbrad Foothills", "Silverpine Forest",
			"Northern Barrens", "Westfall", "Wetlands" } },
		{ id = 12238, name = "Darkshore Grouper", size = "medium", zones = { "Darkshore" } },
		{ id = 21071, name = "Raw Sagefish", size = "small", zones = {
			"Hillsbrad Foothills", "Ashenvale", "Loch Modan", "Silverpine Forest", "Stonetalon Mountains" } },
		{ id = 6522, name = "Deviate Fish", size = "medium", zones = { "Northern Barrens" } },

		-- Coastal schools and mid-level waters
		{ id = 6358, name = "Oily Blackmouth", size = "medium", zones = {
			"Wetlands", "The Cape of Stranglethorn", "Feralas", "Tanaris", "Darkshore", "Westfall",
			"Hillsbrad Foothills", "Bloodmyst Isle", "Northern Barrens", "Ashenvale", "Silverpine Forest" } },
		{ id = 6359, name = "Firefin Snapper", size = "medium", zones = {
			"Arathi Highlands", "Ashenvale", "Azshara", "The Cape of Stranglethorn", "Northern Stranglethorn",
			"Desolace", "Dustwallow Marsh", "Feralas", "Hillsbrad Foothills", "The Hinterlands", "Tanaris",
			"Wetlands", "Stonetalon Mountains" } },
		{ id = 6362, name = "Raw Rockscale Cod", size = "medium", zones = {
			"Feralas", "Northern Stranglethorn", "The Cape of Stranglethorn" } },
		{ id = 8365, name = "Raw Mithril Head Trout", size = "medium", zones = {
			"Northern Stranglethorn", "The Cape of Stranglethorn", "Desolace" } },
		{ id = 4603, name = "Raw Spotted Yellowtail", size = "medium", zones = { "Tanaris" }, hint = "saltwater" },
		{ id = 21153, name = "Raw Greater Sagefish", size = "medium", zones = {
			"Hillsbrad Foothills", "Northern Stranglethorn" } },

		-- High-level waters
		{ id = 13754, name = "Raw Glossy Mightfish", size = "large", zones = {
			"Azshara", "Badlands", "Feralas", "Northern Stranglethorn", "The Cape of Stranglethorn", "Tanaris",
			"The Hinterlands" } },
		{ id = 13893, name = "Large Raw Mightfish", size = "huge", zones = { "Swamp of Sorrows", "Blasted Lands" } },
		{ id = 13888, name = "Darkclaw Lobster", size = "medium", zones = { "Azshara", "Blasted Lands" } },
		{ id = 13758, name = "Raw Redgill", size = "medium", zones = {
			"Un'Goro Crater", "Silithus", "Western Plaguelands", "Azshara", "Felwood", "Moonglade" } },
		{ id = 13889, name = "Raw Whitescale Salmon", size = "medium", zones = {
			"Winterspring", "Eastern Plaguelands", "Feralas", "Silithus", "Burning Steppes" } },
		{ id = 13759, name = "Raw Nightfin Snapper", size = "medium", when = "night", zones = {
			"Azshara", "Deadwind Pass", "Felwood", "Feralas", "Moonglade", "Western Plaguelands",
			"Eastern Plaguelands", "Silithus", "The Hinterlands", "Un'Goro Crater", "Winterspring" } },
		{ id = 13760, name = "Raw Sunscale Salmon", size = "medium", when = "day", zones = {
			"Feralas", "Moonglade", "Winterspring", "Western Plaguelands", "Eastern Plaguelands" } },
		{ id = 13757, name = "Lightning Eel", size = "large", zones = {
			"Deadwind Pass", "Winterspring", "Western Plaguelands", "Eastern Plaguelands", "Felwood", "Feralas",
			"Isle of Quel'Danas", "Moonglade" } },
		{ id = 13422, name = "Stonescale Eel", size = "large", when = "night", zones = {
			"Azshara", "Blasted Lands", "Swamp of Sorrows", "Tanaris", "Thousand Needles" } },
		{ id = 13755, name = "Winter Squid", size = "medium", when = "winter", zones = {
			"Blasted Lands", "Swamp of Sorrows", "Badlands", "Eastern Plaguelands", "Tanaris", "Thousand Needles" } },
		{ id = 13756, name = "Raw Summer Bass", size = "medium", when = "summer", zones = {
			"Blasted Lands", "Swamp of Sorrows", "Badlands", "Eastern Plaguelands", "Tanaris", "Thousand Needles" } },

		-- Capital-city trophies
		{ id = 34484, name = "Old Ironjaw", size = "huge", zones = { "Ironforge" } },
		{ id = 34486, name = "Old Crafty", size = "huge", zones = { "Orgrimmar" } },

		-- Stranglethorn Fishing Extravaganza
		{ id = 19807, name = "Speckled Tastyfish", size = "small", event = "stv", zones = {
			"Northern Stranglethorn", "The Cape of Stranglethorn" } },
		{ id = 19803, name = "Brownell's Blue Striped Racer", size = "medium", event = "stv", zones = {
			"Northern Stranglethorn", "The Cape of Stranglethorn" } },
		{ id = 19805, name = "Keefer's Angelfish", size = "medium", event = "stv", zones = {
			"Northern Stranglethorn", "The Cape of Stranglethorn" } },
		{ id = 19806, name = "Dezian Queenfish", size = "medium", event = "stv", zones = {
			"Northern Stranglethorn", "The Cape of Stranglethorn" } },

		-- Cataclysm
		{ id = 53062, name = "Sharptooth", size = "medium", zones = { "Uldum", "Twilight Highlands", "Mount Hyjal" } },
		{ id = 53063, name = "Mountain Trout", size = "medium", zones = { "Mount Hyjal" } },
		{ id = 53064, name = "Highland Guppy", size = "small", zones = { "Twilight Highlands" } },
		{ id = 53065, name = "Albino Cavefish", size = "small", zones = { "Deepholm" } },
		{ id = 53066, name = "Blackbelly Mudfish", size = "medium", zones = { "Uldum" } },
		{ id = 53067, name = "Striped Lurker", size = "medium", zones = { "Twilight Highlands", "Mount Hyjal" } },
		{ id = 53068, name = "Lavascale Catfish", size = "large", zones = { "Uldum", "Deepholm" } },
		{ id = 53069, name = "Murglesnout", size = "medium", zones = { "Twilight Highlands", "Uldum", "Shimmering Expanse" } },
		{ id = 53070, name = "Fathom Eel", size = "large", zones = {
			"Uldum", "Tol Barad Peninsula", "Kelp'thar Forest", "Shimmering Expanse", "Abyssal Depths" } },
		{ id = 53071, name = "Algaefin Rockfish", size = "medium", zones = {
			"Twilight Highlands", "Kelp'thar Forest", "Shimmering Expanse", "Abyssal Depths" } },
		{ id = 53072, name = "Deepsea Sagefish", size = "medium", zones = {
			"Twilight Highlands", "Uldum", "Shimmering Expanse", "Tol Barad Peninsula" } },
	},
}
