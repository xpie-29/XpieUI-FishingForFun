-- Source for the Shadowlands data pack: Bastion, Maldraxxus, Ardenweald, Revendreth and Zereth Mortis.
-- Edit this file, then run:  luajit tools/build-pack.lua shadowlands
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Shadowlands expansion in the client tables
-- (references/fish-exp8.txt), checked one by one, read 2026-12-22:
--   https://warcraft.wiki.gg/wiki/Fishing_pool (Shadowlands schools and their zones; the page is flagged outdated)
--   https://warcraft.wiki.gg/wiki/Lost_Sole, https://warcraft.wiki.gg/wiki/Elysian_Thade ("the Shadowlands", no zones)
--   https://warcraft.wiki.gg/wiki/Precursor_Placoderm (Zereth Mortis)
-- The pool page puts Lost Sole and Elysian Thade schools in "all Shadowlands zones except for The Maw". Seeded with
-- the four covenant zones only; whether they also bite in Zereth Mortis isn't confirmed, so the addon learns it.
-- Korthia isn't seeded: no fish is tied to it, and its map sits under The Maw (1543), not under 1550.
-- Precursor Placoderm: "only surfaces occasionally to feed in groups" (Precursor Placoderm Schools); rare without
-- Precursor Placoderm Bait.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone; for the
-- two fish found everywhere, the zone is our pick (Elysian Thade: Bastion, for the name).
-- Not included on purpose: nothing; all seven items in the list are fishing catches.
return {
	id = "shadowlands",
	folder = "XpieUI-FishingForFun/Packs/Shadowlands",
	-- Zone names resolve only to zone maps under these parents.
	-- 1550 The Shadowlands
	mapParents = { 1550 },
	fish = {
		-- Everywhere but The Maw: Lost Sole School, Elysian Thade School
		{ id = 173032, name = "Lost Sole", size = "small", zones = {
			"Revendreth", "Bastion", "Maldraxxus", "Ardenweald" } },
		{ id = 173037, name = "Elysian Thade", size = "medium", zones = {
			"Bastion", "Maldraxxus", "Ardenweald", "Revendreth" } },

		-- One zone each: <Fish> School
		{ id = 173034, name = "Silvergill Pike", size = "medium", zones = { "Bastion" } },
		{ id = 173035, name = "Pocked Bonefish", size = "medium", zones = { "Maldraxxus" } },
		{ id = 173033, name = "Iridescent Amberjack", size = "large", zones = { "Ardenweald" } },
		{ id = 173036, name = "Spinefin Piranha", size = "small", zones = { "Revendreth" } },

		-- Zereth Mortis (9.2): Precursor Placoderm School, best with Precursor Placoderm Bait
		{ id = 187702, name = "Precursor Placoderm", size = "large", zones = { "Zereth Mortis" } },
	},
}
