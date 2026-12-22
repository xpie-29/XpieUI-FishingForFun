-- Source for the Battle for Azeroth data pack: Kul Tiras, Zandalar, Nazjatar, Mechagon, and the 8.3 assaults.
-- Edit this file, then run:  luajit tools/build-pack.lua bfa
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Battle for Azeroth expansion in the client tables
-- (references/fish-exp7.txt), checked one by one, read 2026-12-22. warcraft.wiki.gg has no BfA fish-by-zone page
-- (https://warcraft.wiki.gg/wiki/Fishing lists only the skill's zones), so zones come from item pages:
--   https://warcraft.wiki.gg/wiki/Sand_Shifter, https://warcraft.wiki.gg/wiki/Slimy_Mackerel (ocean around Zandalar)
--   https://warcraft.wiki.gg/wiki/Redtail_Loach (Zandalar's rivers and lakes)
--   https://warcraft.wiki.gg/wiki/Frenzied_Fangtooth (saltwater in Kul Tiras)
--   https://warcraft.wiki.gg/wiki/Lane_Snapper (ocean on Kul Tiras and Mechagon Island)
--   https://warcraft.wiki.gg/wiki/Tiragarde_Perch (Tiragarde Perch Schools, freshwater in Kul Tiras)
--   https://warcraft.wiki.gg/wiki/Great_Sea_Catfish (freshwater in Kul Tiras and Zandalar)
--   https://warcraft.wiki.gg/wiki/Midnight_Salmon, https://warcraft.wiki.gg/wiki/Rasboralus,
--   https://warcraft.wiki.gg/wiki/U%27taka, https://warcraft.wiki.gg/wiki/Viper_Fish,
--   https://warcraft.wiki.gg/wiki/Mauve_Stinger, https://warcraft.wiki.gg/wiki/Malformed_Gnasher,
--   https://warcraft.wiki.gg/wiki/Aberrant_Voidfin
-- The pages name continents, not zones: "Kul Tiras" is seeded as Tiragarde Sound, Drustvar, Stormsong Valley;
-- "Zandalar" as Zuldazar, Nazmir, Vol'dun. The addon learns which ones really have each fish.
-- Boralus and Dazar'alor are maps under Tiragarde Sound and Zuldazar (not zone maps under the parents), so
-- Rasboralus and U'taka are seeded with those zones.
-- Uldum and Vale of Eternal Blossoms (8.3 assaults): not seeded. They belong to Classic's and Pandaria's packs, and
-- each has an assault map of its own (Uldum 1527, Vale 1530) besides the normal one.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Nothing in the list was left out.
return {
	id = "bfa",
	folder = "XpieUI-FishingForFun/Packs/BattleForAzeroth",
	-- Zone names resolve only to zone maps under these parents.
	-- 875 Zandalar, 876 Kul Tiras, 947 Azeroth (Nazjatar). Not Kalimdor or Pandaria: the two assault fish would put
	-- Uldum (Classic's) and the Vale (Pandaria's) in this pack's Atlas list. They have no seeded zone.
	mapParents = { 875, 876, 947 },
	fish = {
		-- Zandalar
		{ id = 152543, name = "Sand Shifter", size = "medium", zones = { "Vol'dun", "Zuldazar", "Nazmir" } }, -- ocean
		{ id = 152544, name = "Slimy Mackerel", size = "small", zones = { "Zuldazar", "Vol'dun", "Nazmir" } }, -- ocean
		{ id = 152549, name = "Redtail Loach", size = "small", zones = { "Nazmir", "Zuldazar", "Vol'dun" } }, -- freshwater
		-- U'taka Schools in Dazar'alor (city map under Zuldazar)
		{ id = 162517, name = "U'taka", size = "medium", zones = { "Zuldazar" } },

		-- Kul Tiras
		{ id = 152545, name = "Frenzied Fangtooth", size = "medium", zones = {
			"Tiragarde Sound", "Drustvar", "Stormsong Valley" } }, -- saltwater
		{ id = 152546, name = "Lane Snapper", size = "medium", zones = {
			"Tiragarde Sound", "Drustvar", "Stormsong Valley", "Mechagon Island" } }, -- ocean
		{ id = 152548, name = "Tiragarde Perch", size = "small", zones = {
			"Tiragarde Sound", "Drustvar", "Stormsong Valley" } }, -- Tiragarde Perch Schools, freshwater
		-- Rasboralus Schools in Boralus (city map under Tiragarde Sound)
		{ id = 162516, name = "Rasboralus", size = "medium", zones = { "Tiragarde Sound" } },

		-- Both continents
		{ id = 152547, name = "Great Sea Catfish", size = "large", zones = {
			"Stormsong Valley", "Tiragarde Sound", "Drustvar", "Zuldazar", "Nazmir", "Vol'dun" } }, -- freshwater
		-- More often from schools and later in the day (no hard time limit). The page also names Nazjatar (intro
		-- only) and the 8.3 assault phases of Uldum and the Vale; Nazjatar is seeded, the assault zones aren't.
		{ id = 162515, name = "Midnight Salmon", size = "large", zones = {
			"Drustvar", "Tiragarde Sound", "Stormsong Valley", "Zuldazar", "Nazmir", "Vol'dun", "Nazjatar" } },

		-- Nazjatar (8.2): schools and open water
		{ id = 168302, name = "Viper Fish", size = "medium", zones = { "Nazjatar" } },
		{ id = 168646, name = "Mauve Stinger", size = "medium", zones = { "Nazjatar" } },

		-- 8.3: only while Uldum or the Vale of Eternal Blossoms is under assault by the Black Empire
		-- (the assault versions of those zones; see the header). Open water or that fish's schools.
		{ id = 174327, name = "Malformed Gnasher", size = "medium", zones = {} },
		{ id = 174328, name = "Aberrant Voidfin", size = "large", zones = {} },
	},
}
