-- Source for the Midnight data pack: Quel'Thalas and the Midnight zones, with The Coiled Isle (12.1.0).
-- Edit this file, then run:  luajit tools/build-pack.lua midnight
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Midnight expansion in the client tables (ItemSparse ExpansionID 11,
-- Item ClassID 7 with SubclassID 8 or 11), checked one by one, read 2026-12-22:
--   Launch fish (12.0.1): zones and pools from wow-professions.com's fishing guide, cross-checked on
--   warcraft.wiki.gg (Lynxfish, Sunwell Fish) and its Fishing Pool page. No source lists a fish in Silvermoon City.
--   The Coiled Isle (12.1.0): each fish's warcraft.wiki.gg page and the achievement "Angler of The Coiled Isle"
--   (14 of these 17; the three starfish aren't in it, but are open-water catches there).
--   Warping Wise and Sunwell Fish aren't fish food in the client (a teleport, a lure reagent), but are caught.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Not included on purpose: 253403 Thalassian Fillet (a cooking product), the meats (Gamey Flank and the like).
return {
	id = "midnight",
	-- Zone names resolve only to zone maps under these parents.
	-- 2537 Quel'Thalas
	mapParents = { 2537 },
	fish = {
		-- Eversong Woods: Sunwell Swarm, Bubbling Bloom, Bloom Swarm
		{ id = 238365, name = "Sin'dorei Swarmer", size = "small", zones = { "Eversong Woods", "Zul'Aman" } },
		{ id = 238366, name = "Lynxfish", size = "medium", zones = { "Eversong Woods", "Zul'Aman" } },
		{ id = 238370, name = "Shimmer Spinefish", size = "medium", zones = { "Eversong Woods", "Harandar" } },
		{ id = 238371, name = "Arcane Wyrmfish", size = "large", zones = { "Eversong Woods", "Harandar" } },
		{ id = 238372, name = "Restored Songfish", size = "medium", zones = { "Eversong Woods", "Harandar" } },
		{ id = 238383, name = "Eversong Trout", size = "medium", zones = { "Eversong Woods" } },
		{ id = 238384, name = "Sunwell Fish", size = "medium", zones = { "Eversong Woods" } },

		-- Zul'Aman: Hunter Surge, Surface Ripple, Obscured School
		{ id = 238367, name = "Root Crab", size = "small", zones = { "Zul'Aman", "Harandar" } },
		{ id = 238375, name = "Fungalskin Pike", size = "large", zones = { "Zul'Aman", "Harandar" } },
		{ id = 238376, name = "Lucky Loa", size = "medium", zones = { "Zul'Aman" } },
		{ id = 238377, name = "Blood Hunter", size = "large", zones = { "Zul'Aman", "Voidstorm" } },
		{ id = 238382, name = "Gore Guppy", size = "small", zones = { "Zul'Aman" } },

		-- Harandar: Blossoming Torrent, Lashing Waves
		{ id = 238368, name = "Twisted Tetra", size = "small", zones = { "Harandar", "Zul'Aman" } },
		{ id = 238369, name = "Bloomtail Minnow", size = "small", zones = { "Harandar" } },
		{ id = 238374, name = "Tender Lumifin", size = "medium", zones = { "Harandar" } },

		-- Voidstorm: Oceanic Vortex, Viscous Void
		{ id = 238373, name = "Ominous Octopus", size = "large", zones = { "Voidstorm" } },
		{ id = 238378, name = "Shimmersiren", size = "medium", zones = { "Voidstorm" } },
		{ id = 238379, name = "Warping Wise", size = "medium", zones = { "Voidstorm" } },
		{ id = 238380, name = "Null Voidfish", size = "large", zones = { "Voidstorm" } },
		{ id = 238381, name = "Hollow Grouper", size = "huge", zones = { "Voidstorm" } },

		-- The Coiled Isle (12.1.0): Bubbling Beryl, Willow Sea, Cursed Oddity, Torrential Gorgerswarm, Abyssal Swirl,
		-- Vile Venom, and open water
		{ id = 274587, name = "Spotted Killifish", size = "small", zones = { "The Coiled Isle" } },
		{ id = 274588, name = "Toxic Tlhapi", size = "medium", zones = { "The Coiled Isle" } },
		{ id = 274589, name = "Ula'tek Snakehead", size = "large", zones = { "The Coiled Isle" } },
		{ id = 274590, name = "Sulfurous Sludgefish", size = "medium", zones = { "The Coiled Isle" } },
		{ id = 274591, name = "Coiled Stargorger", size = "huge", zones = { "The Coiled Isle" } },
		{ id = 274592, name = "Dirty Darter", size = "small", zones = { "The Coiled Isle" } },
		{ id = 274593, name = "Blightswarmer", size = "medium", zones = { "The Coiled Isle" } },
		{ id = 274594, name = "Polluted Puffer", size = "small", zones = { "The Coiled Isle" } },
		{ id = 274595, name = "Pristine Polygon", size = "small", zones = { "The Coiled Isle" } },
		{ id = 274596, name = "Beached Asteroid", size = "small", zones = { "The Coiled Isle" } },
		{ id = 274597, name = "Bulbous Benthos", size = "small", zones = { "The Coiled Isle" } },
		{ id = 279091, name = "Oozing Goby", size = "small", zones = { "The Coiled Isle" } },
		{ id = 279093, name = "Giggling Skull", size = "small", zones = { "The Coiled Isle" } },
		{ id = 279094, name = "Grotesque Sturgeon", size = "huge", zones = { "The Coiled Isle" } },
		{ id = 279100, name = "Many-Eyed Flounder", size = "medium", zones = { "The Coiled Isle" } },
		{ id = 279105, name = "Twin-Headed Snipefish", size = "medium", zones = { "The Coiled Isle" } },
		{ id = 279106, name = "Loathsome Anglerfish", size = "large", zones = { "The Coiled Isle" } },
	},
}
