-- SavedVariables setup and schema migrations.
--   XpieFFF_DB      (account):   settings, learned data, records, collection, rank/titles
--   XpieFFF_CharDB  (character): session history, plus the active session index
--                                so it survives /reload
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local ACCOUNT_SCHEMA = 2
local CHAR_SCHEMA = 2

local ACCOUNT_DEFAULTS = {
	settings = {
		-- oneKey: binding string such as "BUTTON4" or "SHIFT-F". Unset until the player picks one.
		autoMode = true,        -- any fishing cast turns fishing mode on
		leaveDistance = 100,    -- yards from the last cast spot before fishing mode ends
		manageSoftTarget = true, -- raise soft-target interact CVars during fishing mode (see OneKey.lua)
		-- savedCVars: the player's own CVar values while ours are applied. Unset otherwise.
		sessionTimeout = 300,   -- seconds without casting or catching before fishing mode ends
		autoShowLog = true,     -- show the session log when a session starts
		autoLure = true,        -- with no lure on the pole, the fishing key applies the best one in your bags
		-- journal: standalone (own window instead of a tab in the Fishing window) and its position;
		-- page ("journal" | "collection": the page the Fishing window opens to, unset = journal);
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
}

local CHAR_DEFAULTS = {
	sessions = {},
}

-- Migrations: migrations[n] upgrades a table from schema n-1 to n.
-- Add a function here whenever a schema constant is bumped.
local ACCOUNT_MIGRATIONS = {
	-- 2: chat announcements for new fish and personal bests are gone.
	[2] = function(db)
		if db.settings then
			db.settings.announce, db.settings.announceTo = nil, nil
		end
	end,
}
local CHAR_MIGRATIONS = {
	-- 2: spot totals (account-wide) start. Each character adds its own session history once.
	[2] = function(charDB)
		XpieFFF_DB.spots = XpieFFF_DB.spots or {}
		for _, session in ipairs(charDB.sessions or {}) do
			for _, catch in ipairs(session.catches or {}) do
				catch.zoneMap = catch.zoneMap or (catch.map and FFF.GetZoneMapID(catch.map))
				FFF.AddSpotCatch(XpieFFF_DB.spots, catch)
			end
		end
	end,
}

local function ApplyDefaults(db, defaults)
	for key, value in pairs(defaults) do
		if db[key] == nil then
			if type(value) == "table" then
				db[key] = {}
				ApplyDefaults(db[key], value)
			else
				db[key] = value
			end
		elseif type(value) == "table" and type(db[key]) == "table" then
			ApplyDefaults(db[key], value)
		end
	end
end

-- Returns false if the data is from a newer schema than this build understands.
local function Migrate(db, target, migrations, label)
	local current = db.schemaVersion or target
	if current > target then
		FFF:Print(L["Saved data (%s) is from a newer version of the addon. It will not be changed."]:format(label))
		return false
	end
	for v = current + 1, target do
		local migrate = migrations[v]
		if migrate then
			migrate(db)
		end
		db.schemaVersion = v
	end
	db.schemaVersion = target
	return true
end

local function Setup(db, defaults, target, migrations, label)
	local fresh = next(db) == nil
	if fresh then
		db.schemaVersion = target
	end
	local ok = Migrate(db, target, migrations, label)
	if ok then
		ApplyDefaults(db, defaults)
	end
	return ok
end

function FFF:InitDatabase()
	XpieFFF_DB = type(XpieFFF_DB) == "table" and XpieFFF_DB or {}
	XpieFFF_CharDB = type(XpieFFF_CharDB) == "table" and XpieFFF_CharDB or {}

	local accountOK = Setup(XpieFFF_DB, ACCOUNT_DEFAULTS, ACCOUNT_SCHEMA, ACCOUNT_MIGRATIONS, "account")
	local charOK = Setup(XpieFFF_CharDB, CHAR_DEFAULTS, CHAR_SCHEMA, CHAR_MIGRATIONS, "character")

	self.db = XpieFFF_DB
	self.charDB = XpieFFF_CharDB
	-- When false, later phases must not write to saved data.
	self.dbWritable = accountOK and charOK
end
