-- Source for the Legion data pack: the Broken Isles (Argus is a map parent, but no Legion fish is seeded there).
-- Edit this file, then run:  luajit tools/build-pack.lua legion
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Legion expansion in the client tables (references/fish-exp6.txt),
-- checked one by one, read 2026-12-22:
--   Rare fish by zone: the "Legion lures" table of https://warcraft.wiki.gg/wiki/Fishing (each rare fish with the
--   zone whose bait or lure brings it; the page is marked outdated).
--   Item pages: https://warcraft.wiki.gg/wiki/Cursed_Queenfish, https://warcraft.wiki.gg/wiki/Mossgill_Perch,
--   https://warcraft.wiki.gg/wiki/Highmountain_Salmon, https://warcraft.wiki.gg/wiki/Stormray,
--   https://warcraft.wiki.gg/wiki/Runescale_Koi, https://warcraft.wiki.gg/wiki/Black_Barracuda,
--   https://warcraft.wiki.gg/wiki/Silver_Mackerel, https://warcraft.wiki.gg/wiki/Leyshimmer_Blenny,
--   https://warcraft.wiki.gg/wiki/Oodelfjisk, https://warcraft.wiki.gg/wiki/Graybelly_Lobster,
--   https://warcraft.wiki.gg/wiki/Magic-Eater_Frog, https://warcraft.wiki.gg/wiki/Tainted_Runescale_Koi,
--   https://warcraft.wiki.gg/wiki/Axefish, https://warcraft.wiki.gg/wiki/Ancient_Black_Barracuda,
--   https://warcraft.wiki.gg/wiki/Seerspine_Puffer, https://warcraft.wiki.gg/wiki/Seabottom_Squid
-- Rare fish need a bait or lure active (noted per fish). Bait and lures come from the zone or from the Dalaran
-- Fishing Masters, whose offers rotate daily. The Leyshimmer Blenny page says these trade-good versions can't be
-- caught after obtaining the Underlight Angler (the lure then brings an artifact-power version instead).
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Not included on purpose:
--   133738 Seerspine Puffer: loot from the Confused Seerspine Murloc (summoned with the Sleeping Murloc), not a catch.
--   133741 Seabottom Squid: "Cannot be fished"; loot from the Landlocked Shark (Stunned, Angry Shark).
return {
	id = "legion",
	folder = "XpieUI-FishingForFun/Packs/Legion",
	-- Zone names resolve only to zone maps under these parents.
	-- 619 Broken Isles, 905 Argus
	mapParents = { 619, 905 },
	fish = {
		-- Broken Isles-wide. The source says only "the waters of the Broken Isles". zones unconfirmed
		{ id = 133607, name = "Silver Mackerel", size = "small", zones = {
			"Azsuna", "Val'sharah", "Highmountain", "Stormheim", "Suramar", "Broken Shore" } },
		-- Oceanic waters around the Broken Isles; seeded with the coastal zones. zones unconfirmed
		{ id = 124112, name = "Black Barracuda", size = "large", zones = {
			"Azsuna", "Stormheim", "Highmountain", "Val'sharah", "Suramar", "Broken Shore" } },
		-- Open water of the Broken Isles, under the Axefish Lure (Message in a Beer Bottle). zones unconfirmed
		{ id = 133740, name = "Axefish", size = "large", zones = {
			"Stormheim", "Azsuna", "Highmountain", "Val'sharah", "Suramar", "Broken Shore" } },
		-- The Great Sea, under the Ravenous Fly (Decayed Whale Blubber). Open sea has no zone map; seeded with the
		-- coastal zones. zones unconfirmed
		{ id = 133742, name = "Ancient Black Barracuda", size = "huge", zones = {
			"Azsuna", "Stormheim", "Highmountain", "Val'sharah", "Suramar", "Broken Shore" } },

		-- Azsuna
		{ id = 124107, name = "Cursed Queenfish", size = "medium", zones = { "Azsuna" } },
		-- Open water, under the Aromatic Murloc Slime (Salteye Skrog-Hunters, drawn by Skrog Toenails)
		{ id = 133725, name = "Leyshimmer Blenny", size = "small", zones = { "Azsuna" } },
		{ id = 133726, name = "Nar'thalas Hermit", size = "small", zones = { "Azsuna" } }, -- under its Azsuna bait
		{ id = 133727, name = "Ghostly Queenfish", size = "medium", zones = { "Azsuna" } }, -- under its Azsuna bait

		-- Val'sharah
		{ id = 124108, name = "Mossgill Perch", size = "medium", zones = { "Val'sharah" } },
		{ id = 133728, name = "Terrorfin", size = "large", zones = { "Val'sharah" } }, -- under its Val'sharah bait
		{ id = 133729, name = "Thorned Flounder", size = "medium", zones = { "Val'sharah" } }, -- under its Val'sharah bait
		{ id = 133730, name = "Ancient Mossgill", size = "large", zones = { "Val'sharah" } }, -- under its Val'sharah bait

		-- Highmountain
		{ id = 124109, name = "Highmountain Salmon", size = "large", zones = { "Highmountain" } },
		{ id = 133731, name = "Mountain Puffer", size = "small", zones = { "Highmountain" } }, -- under its Highmountain bait
		{ id = 133732, name = "Coldriver Carp", size = "medium", zones = { "Highmountain" } }, -- under its Highmountain bait
		-- under its Highmountain bait
		{ id = 133733, name = "Ancient Highmountain Salmon", size = "huge", zones = { "Highmountain" } },

		-- Stormheim
		{ id = 124110, name = "Stormray", size = "large", zones = { "Stormheim" } },
		-- Open water or Oodelfjiskenpools, under the Ancient Vrykul Ring
		{ id = 133734, name = "Oodelfjisk", size = "large", zones = { "Stormheim" } },
		-- Open water or Fever of Stormrays, under the Soggy Drakescale
		{ id = 133735, name = "Graybelly Lobster", size = "medium", zones = { "Stormheim" } },
		{ id = 133736, name = "Thundering Stormray", size = "huge", zones = { "Stormheim" } }, -- under its Stormheim bait

		-- Suramar
		{ id = 124111, name = "Runescale Koi", size = "medium", zones = { "Suramar" } },
		-- Open water or Runescale Koi Schools, under the Enchanted Lure
		{ id = 133737, name = "Magic-Eater Frog", size = "small", zones = { "Suramar" } },
		-- Open water or Runescale Koi Schools, under the Demonic Detritus
		{ id = 133739, name = "Tainted Runescale Koi", size = "medium", zones = { "Suramar" } },
	},
}
