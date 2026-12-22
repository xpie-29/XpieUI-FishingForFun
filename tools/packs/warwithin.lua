-- Source for The War Within data pack: Khaz Algar, with Siren Isle and Undermine.
-- Edit this file, then run:  luajit tools/build-pack.lua warwithin
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of The War Within in the client tables (references/fish-exp10.txt),
-- checked one by one, read 2026-12-22:
--   https://warcraft.wiki.gg/wiki/Fishing_pool (War Within pools, their fish and zones; flagged outdated)
--   each fish's page, https://warcraft.wiki.gg/wiki/<name> (Dilly-Dally_Dace ... Awoken_Coelacanth)
--   Wowhead "can be fished in" zone lists, read by hand for three fish:
--   https://www.wowhead.com/item=220134/dilly-dally-dace, https://www.wowhead.com/item=220150/spiked-sea-raven,
--   https://www.wowhead.com/item=220144/roaring-anglerseeker
-- Glimmerpools and Infused Ichor Spills appear in "all Khaz Algar zones"; fish from those are seeded in the four
-- main zones. Lines marked "zones unconfirmed" list zones from the pool table or "open water across Khaz Algar",
-- not from a per-fish zone list. K'aresh isn't seeded (only a few Dilly-Dally Dace on Wowhead).
-- Conditions (not modeled as fields, kept here):
--   Queen's Lurefish: Azj-Kahet, "very rarely caught in open water"; throwing Regal Dottyback gives the stacking
--   Royal Chum buff, which raises the Lurefish chance.
--   Awoken Coelacanth: Azj-Kahet, only while a thrown Whispering Stargazer is active (10% per Stargazer).
--   Arathor Hammerfish: Blood in the Water pools (Hallowfall), "very rarely" in open water in Hallowfall.
--   Pale Huskfish: "almost exclusively" Festering Rotpools / Infused Ichor Spills.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Not included on purpose: nothing; all eighteen items in the list are fishing catches. ("Gold" Fish from
-- Steamwheedle Runoff in Undermine isn't a fish-type trade good in the list.)
return {
	id = "warwithin",
	folder = "XpieUI-FishingForFun/Packs/WarWithin",
	-- Zone names resolve only to zone maps under these parents.
	-- 2274 Khaz Algar (Isle of Dorn, The Ringing Deeps, Hallowfall, Azj-Kahet, Siren Isle, K'aresh)
	-- 2214 The Ringing Deeps (Undermine's zone map, 2346, is under it)
	mapParents = { 2274, 2214 },
	fish = {
		-- Isle of Dorn: Calm Surfacing Ripple, Bloody Perch Swarm, River Bass Pool, Stargazer Swarm
		{ id = 220134, name = "Dilly-Dally Dace", size = "small", zones = {
			"Isle of Dorn", "Hallowfall", "Azj-Kahet", "The Ringing Deeps", "Siren Isle" } },
		{ id = 220135, name = "Bloody Perch", size = "small", zones = {
			"Isle of Dorn", "The Ringing Deeps", "Hallowfall", "Azj-Kahet" } }, -- zones unconfirmed past Isle of Dorn
		{ id = 220143, name = "Dornish Pike", size = "medium", zones = { "Isle of Dorn" } },
		{ id = 220142, name = "Quiet River Bass", size = "medium", zones = { "Isle of Dorn" } },
		{ id = 220139, name = "Whispering Stargazer", size = "medium", zones = { "Isle of Dorn" } },

		-- Glimmerpools (all zones) and schools
		{ id = 220136, name = "Crystalline Sturgeon", size = "large", zones = {
			"The Ringing Deeps", "Isle of Dorn", "Hallowfall", "Azj-Kahet" } }, -- zones unconfirmed
		{ id = 220137, name = "Bismuth Bitterling", size = "small", zones = {
			"The Ringing Deeps", "Isle of Dorn", "Hallowfall", "Azj-Kahet" } }, -- zones unconfirmed
		{ id = 220141, name = "Specular Rainbowfish", size = "medium", zones = {
			"Isle of Dorn", "The Ringing Deeps", "Hallowfall", "Azj-Kahet" } }, -- zones unconfirmed past the first two
		{ id = 220138, name = "Nibbling Minnow", size = "small", zones = {
			"Azj-Kahet", "Isle of Dorn", "The Ringing Deeps", "Hallowfall" } }, -- zones unconfirmed past Azj-Kahet
		{ id = 220150, name = "Spiked Sea Raven", size = "medium", zones = {
			"Isle of Dorn", "Hallowfall", "Azj-Kahet", "Siren Isle", "Undermine", "The Ringing Deeps" } },
		{ id = 220144, name = "Roaring Anglerseeker", size = "large", zones = {
			"The Ringing Deeps", "Hallowfall", "Azj-Kahet", "Isle of Dorn" } },

		-- Hallowfall: Blood in the Water, Anglerseeker Torrent, Royal Ripple
		{ id = 220145, name = "Arathor Hammerfish", size = "large", zones = { "Hallowfall" } },
		{ id = 220152, name = "Cursed Ghoulfish", size = "medium", zones = { "Hallowfall", "Azj-Kahet" } },
		{ id = 220146, name = "Regal Dottyback", size = "small", zones = { "Hallowfall", "Azj-Kahet" } },

		-- Festering Rotpool (Isle of Dorn), Infused Ichor Spill (all zones)
		{ id = 220148, name = "Pale Huskfish", size = "medium", zones = {
			"Isle of Dorn", "The Ringing Deeps", "Hallowfall", "Azj-Kahet" } }, -- zones unconfirmed past Isle of Dorn

		-- Azj-Kahet: Swarm of Slum Sharks, and the chum-and-bait catches (see header)
		{ id = 220147, name = "Kaheti Slum Shark", size = "large", zones = { "Azj-Kahet", "Hallowfall" } },
		{ id = 220151, name = "Queen's Lurefish", size = "large", zones = { "Azj-Kahet" } },
		{ id = 220153, name = "Awoken Coelacanth", size = "huge", zones = { "Azj-Kahet" } },
	},
}
