-- Source for the Dragonflight data pack: the Dragon Isles.
-- Edit this file, then run:  luajit tools/build-pack.lua dragonflight
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Dragonflight expansion in the client tables
-- (references/fish-exp9.txt), checked one by one, read 2026-12-22:
--   https://warcraft.wiki.gg/wiki/Fishing_pool (Dragonflight schools: "in every zone", coastal or inland)
--   warcraft.wiki.gg item pages: Scalebelly_Mackerel, Thousandbite_Piranha, Aileron_Seamoth, Cerulean_Spinefish,
--   Temporal_Dragonhead, Islefin_Dorado ("can be caught in all zones of the Dragon Isles"; Seamoth and Spinefish
--   "of the coast of all zones"), Magma_Thresher, Rimefin_Tuna, Rotten_Rimefin_Tuna, Frosted_Rimefin_Tuna,
--   Prismatic_Leaper, Ribbed_Mollusk_Meat (https://warcraft.wiki.gg/wiki/<name>)
--   https://www.wowhead.com/item=200061/prismatic-leaper (zones the Leaper is fished in)
-- "All zones" on those pages dates from 10.0: the six common fish are seeded in the four launch zones. The Forbidden
-- Reach, Zaralek Cavern and the Emerald Dream aren't seeded (no source names their fish); the addon learns them.
-- Conditions (not modeled as fields, kept here):
--   Magma Thresher: lava fishing in Magma Thresher Pools in The Waking Shores, unlocked at Iskaara Tuskarr Renown 15
--   with 3 Sea-Polished Basalt, from Tavio in Iskaara.
--   Frosted Rimefin Tuna: ice fishing holes on the ice lakes of The Azure Span, after getting the Iskaaran Ice Axe.
--   Prismatic Leaper: Prismatic Leaper Schools show only after Tavio in Iskaara crafts a Flying Fish Bone Charm.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone, our pick
-- for the fish found everywhere.
-- Not included on purpose:
--   197742 Ribbed Mollusk Meat: opened from Dull Spined Clams, not caught.
--   199345 Rimefin Tuna: made by brushing the ice off a Frosted Rimefin Tuna (its Use), not caught.
--   199346 Rotten Rimefin Tuna: a Rimefin Tuna that spoiled (after an hour), not caught.
return {
	id = "dragonflight",
	folder = "XpieUI-FishingForFun/Packs/Dragonflight",
	-- Zone names resolve only to zone maps under these parents.
	-- 1978 Dragon Isles (The Forbidden Reach, Zaralek Cavern and Emerald Dream are under it too)
	mapParents = { 1978 },
	fish = {
		-- Every zone: <Fish> School / Swarm / Pool, and open water with the matching lure
		{ id = 194730, name = "Scalebelly Mackerel", size = "medium", zones = {
			"The Waking Shores", "Ohn'ahran Plains", "The Azure Span", "Thaldraszus" } },
		{ id = 194966, name = "Thousandbite Piranha", size = "small", zones = {
			"Ohn'ahran Plains", "The Waking Shores", "The Azure Span", "Thaldraszus" } },
		{ id = 194969, name = "Temporal Dragonhead", size = "medium", zones = {
			"Thaldraszus", "The Waking Shores", "Ohn'ahran Plains", "The Azure Span" } },
		{ id = 194970, name = "Islefin Dorado", size = "large", zones = {
			"The Waking Shores", "Ohn'ahran Plains", "The Azure Span", "Thaldraszus" } },
		-- Coasts of every zone
		{ id = 194967, name = "Aileron Seamoth", size = "small", zones = {
			"The Waking Shores", "Ohn'ahran Plains", "The Azure Span", "Thaldraszus" } },
		{ id = 194968, name = "Cerulean Spinefish", size = "medium", zones = {
			"The Azure Span", "The Waking Shores", "Ohn'ahran Plains", "Thaldraszus" } },

		-- Iskaara tuskarr fishing (see header): lava, ice holes, charm-revealed schools
		{ id = 199344, name = "Magma Thresher", size = "large", zones = { "The Waking Shores" } },
		{ id = 200074, name = "Frosted Rimefin Tuna", size = "large", zones = { "The Azure Span" } },
		{ id = 200061, name = "Prismatic Leaper", size = "medium", zones = {
			"Ohn'ahran Plains", "The Azure Span", "Thaldraszus" } },
	},
}
