-- Saved data: defaults and schema migrations, handed to XpieUI:NewAddon in Core.lua (XpieUI: Core's
-- DB lib applies them at this addon's ADDON_LOADED, before DB_READY).
--   XpieFFF_DB      (account):   settings, learned data, records, collection, rank/titles
--   XpieFFF_CharDB  (character): session history, plus the active session index
--                                so it survives /reload
-- To change a schema: bump its number and add migrations[n] (upgrades schema n-1 to n).
local _, ns = ...

local ACCOUNT_DEFAULTS = {
	settings = {
		-- oneKey: the fishing key, a binding string such as "SPACE", "BUTTON4" or "SHIFT-F"; false when the
		-- player cleared it. Bound only while fishing mode is on (OneKey.lua).
		oneKey = "SPACE",
		autoMode = true,        -- any fishing cast turns fishing mode on
		leaveDistance = 100,    -- yards from the last cast spot before fishing mode ends
		manageSoftTarget = true, -- raise soft-target interact CVars during fishing mode (see OneKey.lua)
		-- savedCVars: the player's own CVar values while ours are applied. Unset otherwise.
		sessionTimeout = 300,   -- seconds without casting or catching before fishing mode ends
		autoShowLog = true,     -- show the session log when a session starts
		trophies = true,        -- the trophy, rank and title system, all or nothing (Settings > Fishing For Fun)
		autoLure = true,        -- with no lure on the pole, the fishing key applies the best one in your bags
		-- journal: page ("journal" | "collection" | "atlas": the page the Fishing window opens to, unset = journal);
		-- atlasClosed ([continentMapID | "other"] = true: Atlas landmasses closed in its zone list);
		-- reveal (uncollected items show their icon and name)
		journal = {},
		-- Session log window: position and size (unset = default), lock, font sizes (Options.lua).
		-- spotColor: { r, g, b } of the spot title; unset = gold.
		log = { locked = false, headerSize = 12, textSize = 12, barSize = 12, lineSpacing = 8, catchLines = 5 },
	},
	-- zones[itemID][mapID] = times caught; pools[gameObjectID][itemID] = times caught
	learned = { zones = {}, pools = {} },
	records = {},
	collection = {},
	tackle = {},   -- [itemID] = time() first seen in your bags, bank or equipped (journal Equipment)
	recipes = {},  -- [recipeSpellID] = time() first known by any of your characters (journal Recipes)
	spots = {},    -- permanent catch totals per zone + subzone (Records.lua)
	specimens = {}, -- pity counters and recent catch rates for specimen tiers (Specimens.lua)
	atlas = { visited = {}, found = {}, places = {} }, -- zones visited, fishing areas found and where (Atlas.lua)
}

local CHAR_DEFAULTS = {
	sessions = {},
}

local ACCOUNT_MIGRATIONS = {
	-- 2: chat announcements for new fish and personal bests are gone.
	[2] = function(db)
		if db.settings then
			db.settings.announce, db.settings.announceTo = nil, nil
		end
	end,
	-- 3: the journal's own window is gone (it's always a tab on the Fishing window): its setting and place.
	[3] = function(db)
		local journal = db.settings and db.settings.journal
		if journal then
			journal.standalone, journal.point, journal.relativePoint, journal.x, journal.y = nil, nil, nil, nil, nil
		end
	end,
	-- 4: specimen tiers moved to the tuning system (docs/Specimen-Tier-Tuning.md). Tiers, citations and
	-- Legendaries from the by-weight playtest are cleared once (Jeremy); weights and personal bests stay.
	[4] = function(db)
		for _, rec in pairs(db.records or {}) do
			rec.tier, rec.cites, rec.legends, rec.specimens = nil, nil, nil, nil
		end
		db.specimens = nil
	end,
	-- 5: ranks move to XP (docs/Rank-XP-Tuning.md) and start fresh; titles already toasted stay toasted.
	[5] = function(db)
		if db.angler then
			db.angler.rank = nil
		end
		db.rank = nil
	end,
	-- 6: the Atlas starts (docs/Atlas-Tab-Handoff.md). Catches gain a map position (x, y) from here on; older ones
	-- have none. Visited zones and found areas are filled in from the saved spots at every login (Atlas.lua):
	-- packs load after this addon, so it can't happen here.
	[6] = function(db)
		db.atlas = db.atlas or { visited = {}, found = {} }
	end,
}
local CHAR_MIGRATIONS = {
	-- 2: spot totals (account-wide) start. Each character adds its own session history once.
	-- The account table is set up first, so XpieFFF_DB is ready here.
	[2] = function(charDB)
		local FFF = ns.FFF
		local Map = XpieUI:Lib("Map", 1) -- looked up here: this file loads before Core.lua checks the libs
		XpieFFF_DB.spots = XpieFFF_DB.spots or {}
		for _, session in ipairs(charDB.sessions or {}) do
			for _, catch in ipairs(session.catches or {}) do
				catch.zoneMap = catch.zoneMap or (catch.map and Map.GetZoneMapID(catch.map))
				FFF.AddSpotCatch(XpieFFF_DB.spots, catch)
			end
		end
	end,
}

-- The saved-data part of NewAddon's options (Core.lua).
ns.SAVED_DATA = {
	savedVariables = "XpieFFF_DB",
	defaults = ACCOUNT_DEFAULTS,
	schema = 6,
	migrations = ACCOUNT_MIGRATIONS,
	charVariables = "XpieFFF_CharDB",
	charDefaults = CHAR_DEFAULTS,
	charSchema = 2,
	charMigrations = CHAR_MIGRATIONS,
}
