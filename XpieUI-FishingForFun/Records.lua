-- Account-wide catch history: learned zones and pools, the journal collection, and
-- personal records. Everything here is in XpieFFF_DB, shared by all characters.
--
--   learned.zones[itemID][uiMapID] = times caught   (raw map from the catch, any map type)
--   learned.pools[gameObjectID][itemID] = times caught
--   collection[itemID] = { count = n, first = time, last = time }   (all fishing loot)
--   spots[key] = { map = zoneMapID|nil, zone = "Zone"|nil, subzone = "Subzone"|nil, count = n,
--                  fish = { [itemID] = n }, first = time, last = time }
--       every catch at a spot (zone + subzone), all loot, kept forever. key = SpotKey(catch).
--       zone text is kept only when there's no map ID (instances). Subzone text is the client's
--       localized name: the game has no subzone ID for the player's position.
--   records[itemID] = {
--       best  = { w = lb, t = time, map = zoneMapID|nil, char = "Name-Realm" },
--       zones = { [zoneMapID] = { w = lb, t = time } },
--       tier  = best specimen tier (1..5) | nil,
--       specimens = { [tier] = { w = lb, t = time, map = zoneMapID|nil } } | nil   (heaviest at each tier)
--       cites = citations: catches of Rare or better | nil,
--       legends = { [zoneMapID] = Legendary catches there } | nil,
--   }
-- Records only exist for fish that were caught with a weight (Phase 2 on). Catches from
-- before weights existed still count in collection. Tiers, citations and Legendaries count from
-- Phase 3 on (a fresh start: older catches have no tier).
--
-- The game's loot toast (Jeremy): a fish new to the journal, a new personal best (any tier), and any
-- Epic or Legendary specimen, personal best or not. An Epic new best is one toast saying both.
--
-- Fires:
--   NEW_FISH (catch)             first ever catch of a fish
--   NEW_RECORD (catch, previous) beat the species record; previous is the old weight
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 1)
local Notify = XpieUI:Lib("Notify", 3) -- messages shown like the game's own
local L = ns.L

local function Increment(t, key)
	t[key] = (t[key] or 0) + 1
end

local function CharacterName()
	local name, realm = UnitFullName("player")
	if not name then
		return nil
	end
	return realm and realm ~= "" and (name .. "-" .. realm) or name
end

function FFF.SpotKey(catch)
	return ("%s\t%s"):format(catch.zoneMap or catch.zone or "?", catch.subzone or "")
end

-- "Zone: Subzone", or just "Zone".
function FFF.SpotName(map, zone, subzone)
	local zoneName = Map.GetMapName(map) or zone or "?"
	return subzone and (zoneName .. ": " .. subzone) or zoneName
end

-- Adds a catch to the permanent spot totals. Also used to backfill old session history.
function FFF.AddSpotCatch(spots, catch)
	local key = FFF.SpotKey(catch)
	local spot = spots[key]
	if not spot then
		spot = {
			map = catch.zoneMap,
			zone = not catch.zoneMap and catch.zone or nil,
			subzone = catch.subzone,
			count = 0,
			fish = {},
			first = catch.t,
		}
		spots[key] = spot
	end
	spot.count = spot.count + catch.qty
	spot.fish[catch.item] = (spot.fish[catch.item] or 0) + catch.qty
	spot.first = math.min(spot.first, catch.t)
	spot.last = math.max(spot.last or catch.t, catch.t)
	return spot
end

local function Learn(catch)
	local db = FFF.db
	local item = catch.item

	if catch.map then
		db.learned.zones[item] = db.learned.zones[item] or {}
		Increment(db.learned.zones[item], catch.map)
	end
	if catch.object then
		db.learned.pools[catch.object] = db.learned.pools[catch.object] or {}
		Increment(db.learned.pools[catch.object], item)
	end

	FFF.AddSpotCatch(db.spots, catch)

	local entry = db.collection[item]
	local isNew = not entry
	if isNew then
		entry = { count = 0, first = catch.t }
		db.collection[item] = entry
	end
	entry.count = entry.count + catch.qty
	entry.last = catch.t
	return isNew
end

-- Returns the previous species best when this catch beats it (0 when there was none).
local function Record(catch)
	if not catch.weight then
		return nil
	end
	local records = FFF.db.records
	local rec = records[catch.item]
	if not rec then
		rec = { zones = {} }
		records[catch.item] = rec
	end

	local zone = catch.zoneMap
	local tier = catch.tier
	if tier then
		rec.tier = math.max(rec.tier or 0, tier)
		rec.specimens = rec.specimens or {}
		local held = rec.specimens[tier]
		if not held or catch.weight > held.w then
			-- zone and sub: the names where it was caught (the Trophies page shows them).
			rec.specimens[tier] = { w = catch.weight, t = catch.t, map = zone, zone = catch.zone, sub = catch.subzone }
		end
		if tier >= FFF.CITATION_TIER then
			rec.cites = (rec.cites or 0) + 1
		end
		if tier == FFF.LEGENDARY and zone then
			rec.legends = rec.legends or {}
			rec.legends[zone] = (rec.legends[zone] or 0) + 1
		end
	end
	if zone then
		local zoneBest = rec.zones[zone]
		if not zoneBest or catch.weight > zoneBest.w then
			rec.zones[zone] = { w = catch.weight, t = catch.t }
		end
	end

	local previous = rec.best and rec.best.w or 0
	if catch.weight > previous then
		rec.best = { w = catch.weight, t = catch.t, map = zone, char = CharacterName() }
		return previous
	end
	return nil
end

FFF:On("CATCH", function(self, catch)
	if not self.dbWritable then
		return
	end
	local isNew = Learn(catch)
	if not self.IsFish(catch.item) then
		return
	end
	local held = self.db.records[catch.item]
	local previousTier = held and held.tier
	local previous = Record(catch)
	if isNew then
		self:Fire("NEW_FISH", catch)
	elseif previous and previous > 0 then
		self:Fire("NEW_RECORD", catch, previous)
	end
	local weight = catch.weight and self.FormatWeight(catch.weight)
	local newBest = previous and previous > 0
	if isNew then
		Notify.ItemToast(catch.item, L["Added to your journal"])
	end
	if catch.tier and catch.tier >= FFF.LEGENDARY - 1 then
		local tier = self.GetTierName(catch.tier)
		Notify.ItemToast(catch.item, newBest and L["%s specimen, new best: %s"]:format(tier, weight)
			or L["%s specimen: %s"]:format(tier, weight))
	elseif newBest then
		Notify.ItemToast(catch.item, L["New personal best: %s"]:format(weight))
	end
	self:AwardCatchXP(catch, isNew, previousTier) -- Ranks.lua: XP, a rank or title reached
end)

function FFF:GetRecord(itemID)
	return self.db.records[itemID]
end

function FFF:GetCollectionEntry(itemID)
	return self.db.collection[itemID]
end

-- Spots sorted by catches, most first: { { name = "Zone: Subzone", count = n, spot = spot }, ... }.
-- With itemID, only spots where that item was caught, counted for that item.
function FFF:GetTopSpots(itemID, limit)
	local list = {}
	for _, spot in pairs(self.db.spots) do
		local count = itemID and spot.fish[itemID] or (not itemID and spot.count)
		if count and count > 0 then
			list[#list + 1] = { name = self.SpotName(spot.map, spot.zone, spot.subzone), count = count, spot = spot }
		end
	end
	table.sort(list, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.name < b.name
	end)
	if limit and #list > limit then
		for i = #list, limit + 1, -1 do
			list[i] = nil
		end
	end
	return list
end
