-- Source for the Warlords of Draenor data pack: Draenor, with Tanaan Jungle and Ashran.
-- Edit this file, then run:  luajit tools/build-pack.lua draenor
-- Fields as in tools/packs/classic.lua (id, name, size, zones, native, hint, when, event).
--
-- The fish: every fish-type trade good of the Warlords of Draenor expansion in the client tables
-- (references/fish-exp5.txt), checked one by one, read 2026-12-22. warcraft.wiki.gg has no Draenor fishing
-- overview (https://warcraft.wiki.gg/wiki/Fishing_locations stops at Cataclysm), so zones come from item pages:
--   https://warcraft.wiki.gg/wiki/Crescent_Saberfish ("all waters in and around Draenor")
--   https://warcraft.wiki.gg/wiki/Fat_Sleeper (inland waters of Nagrand)
--   https://warcraft.wiki.gg/wiki/Jawless_Skulker (inland waters of Gorgrond)
--   https://warcraft.wiki.gg/wiki/Blind_Lake_Sturgeon (inland waters of Shadowmoon Valley)
--   https://warcraft.wiki.gg/wiki/Fire_Ammonite (inland waters of Frostfire Ridge)
--   https://warcraft.wiki.gg/wiki/Abyssal_Gulper_Eel (inland waters of Spires of Arak)
--   https://warcraft.wiki.gg/wiki/Blackwater_Whiptail (inland waters of Talador)
--   https://warcraft.wiki.gg/wiki/Sea_Scorpion ("the seas around Draenor", no zones named)
--   https://warcraft.wiki.gg/wiki/Savage_Piranha (inland waters of Ashran)
--   https://warcraft.wiki.gg/wiki/Felmouth_Frenzy (waters and fel pools of Tanaan Jungle)
--   https://warcraft.wiki.gg/wiki/Fat_Sleeper_Lunker, https://warcraft.wiki.gg/wiki/Sea_Scorpion_Lunker,
--   https://warcraft.wiki.gg/wiki/Felmouth_Frenzy_Lunker
-- Small / regular / Enormous: the same fish in three catch tiers, same waters (each page lists all three).
-- Lunkers: "Only caught by masterful anglers with the help of Nat Pagle" (garrison Fishing Shack quests): fished
-- from that fish's schools or waters. Three lunker pages were read; the other five are seeded the same way.
-- Sizes are ours (weights are invented, Weights.lua). Native waters (Legendaries): each fish's first zone.
-- Not included on purpose:
--   109137-109144, the "... Flesh", Fire Ammonite Tentacle and Sea Scorpion Segment: filleting products, not catches.
return {
	id = "draenor",
	folder = "XpieUI-FishingForFun/Packs/Draenor",
	-- Zone names resolve only to zone maps under these parents.
	-- 572 Draenor (Tanaan Jungle and Ashran are zone maps under it)
	mapParents = { 572 },
	fish = {
		-- Everywhere on Draenor
		{ id = 111589, name = "Small Crescent Saberfish", size = "small", zones = {
			"Shadowmoon Valley", "Frostfire Ridge", "Gorgrond", "Talador", "Spires of Arak", "Nagrand",
			"Tanaan Jungle", "Ashran" } },
		{ id = 111595, name = "Crescent Saberfish", size = "medium", zones = {
			"Shadowmoon Valley", "Frostfire Ridge", "Gorgrond", "Talador", "Spires of Arak", "Nagrand",
			"Tanaan Jungle", "Ashran" } },
		{ id = 111601, name = "Enormous Crescent Saberfish", size = "large", zones = {
			"Shadowmoon Valley", "Frostfire Ridge", "Gorgrond", "Talador", "Spires of Arak", "Nagrand",
			"Tanaan Jungle", "Ashran" } },

		-- Seas around Draenor: the source names no zones; seeded with the zones that have coastline.
		-- zones unconfirmed
		{ id = 111658, name = "Small Sea Scorpion", size = "small", zones = {
			"Spires of Arak", "Shadowmoon Valley", "Frostfire Ridge", "Gorgrond", "Talador", "Nagrand",
			"Tanaan Jungle", "Ashran" } },
		{ id = 111665, name = "Sea Scorpion", size = "medium", zones = {
			"Spires of Arak", "Shadowmoon Valley", "Frostfire Ridge", "Gorgrond", "Talador", "Nagrand",
			"Tanaan Jungle", "Ashran" } },
		{ id = 111672, name = "Enormous Sea Scorpion", size = "large", zones = {
			"Spires of Arak", "Shadowmoon Valley", "Frostfire Ridge", "Gorgrond", "Talador", "Nagrand",
			"Tanaan Jungle", "Ashran" } },
		-- Sea Scorpion Schools or open ocean around the continent (Nat Pagle)
		{ id = 122696, name = "Sea Scorpion Lunker", size = "huge", zones = {
			"Spires of Arak", "Shadowmoon Valley", "Frostfire Ridge", "Gorgrond", "Talador", "Nagrand",
			"Tanaan Jungle", "Ashran" } },

		-- Frostfire Ridge, inland
		{ id = 111656, name = "Small Fire Ammonite", size = "small", zones = { "Frostfire Ridge" } },
		{ id = 111666, name = "Fire Ammonite", size = "medium", zones = { "Frostfire Ridge" } },
		{ id = 111673, name = "Enormous Fire Ammonite", size = "large", zones = { "Frostfire Ridge" } },
		{ id = 116819, name = "Fire Ammonite Lunker", size = "huge", zones = { "Frostfire Ridge" } }, -- Nat Pagle

		-- Shadowmoon Valley, inland
		{ id = 111652, name = "Small Blind Lake Sturgeon", size = "medium", zones = { "Shadowmoon Valley" } },
		{ id = 111667, name = "Blind Lake Sturgeon", size = "large", zones = { "Shadowmoon Valley" } },
		{ id = 111674, name = "Enormous Blind Lake Sturgeon", size = "huge", zones = { "Shadowmoon Valley" } },
		{ id = 116820, name = "Blind Lake Lunker", size = "huge", zones = { "Shadowmoon Valley" } }, -- Nat Pagle

		-- Gorgrond, inland
		{ id = 111650, name = "Small Jawless Skulker", size = "small", zones = { "Gorgrond" } },
		{ id = 111669, name = "Jawless Skulker", size = "medium", zones = { "Gorgrond" } },
		{ id = 111676, name = "Enormous Jawless Skulker", size = "large", zones = { "Gorgrond" } },
		{ id = 116822, name = "Jawless Skulker Lunker", size = "huge", zones = { "Gorgrond" } }, -- Nat Pagle

		-- Talador, inland
		{ id = 111662, name = "Small Blackwater Whiptail", size = "small", zones = { "Talador" } },
		{ id = 111663, name = "Blackwater Whiptail", size = "medium", zones = { "Talador" } },
		{ id = 111670, name = "Enormous Blackwater Whiptail", size = "large", zones = { "Talador" } },
		{ id = 116817, name = "Blackwater Whiptail Lunker", size = "huge", zones = { "Talador" } }, -- Nat Pagle

		-- Spires of Arak, inland
		{ id = 111659, name = "Small Abyssal Gulper Eel", size = "medium", zones = { "Spires of Arak" } },
		{ id = 111664, name = "Abyssal Gulper Eel", size = "large", zones = { "Spires of Arak" } },
		{ id = 111671, name = "Enormous Abyssal Gulper Eel", size = "huge", zones = { "Spires of Arak" } },
		{ id = 116818, name = "Abyssal Gulper Lunker", size = "huge", zones = { "Spires of Arak" } }, -- Nat Pagle

		-- Nagrand, inland
		{ id = 111651, name = "Small Fat Sleeper", size = "small", zones = { "Nagrand" } },
		{ id = 111668, name = "Fat Sleeper", size = "medium", zones = { "Nagrand" } },
		{ id = 111675, name = "Enormous Fat Sleeper", size = "large", zones = { "Nagrand" } },
		-- Fat Sleeper Schools or the waters of Nagrand (Nat Pagle)
		{ id = 116821, name = "Fat Sleeper Lunker", size = "huge", zones = { "Nagrand" } },

		-- Ashran, inland
		{ id = 118565, name = "Savage Piranha", size = "small", zones = { "Ashran" } },

		-- Tanaan Jungle (6.2): waters and fel pools
		{ id = 127991, name = "Felmouth Frenzy", size = "medium", zones = { "Tanaan Jungle" } },
		-- Felmouth Frenzy Schools in Tanaan Jungle (Nat Pagle)
		{ id = 127994, name = "Felmouth Frenzy Lunker", size = "huge", zones = { "Tanaan Jungle" } },
	},
}
