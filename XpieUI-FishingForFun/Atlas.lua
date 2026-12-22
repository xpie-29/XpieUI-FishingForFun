-- Atlas data (docs/Atlas-Tab-Handoff.md §3): each pack's fishing areas, the zones you've visited and the
-- areas you've found, account-wide. The page is in AtlasPage.lua.
--
--   XpieFFF.RegisterWaters("classic", { [zoneMapID] = { { area = AreaTableID | name = "Our name",
--                                                          x = 0-1, y = 0-1, r = 0-1 }, ... } })
--     An area's key is "a<areaID>", or "n<index>" for a water with no subzone of its own (named by us, via L).
--     x, y, r are optional: an area without them is found by subzone name only, and its pin goes where you
--     first caught a fish there.
--   A subzone the pack doesn't list becomes an area of its own when you catch a fish in it (Jeremy, 2026-12-22:
--   the pack lists the waters the game names; the rest the player finds by fishing). Its key is "s<subzone>",
--   the game's subzone text (some, like Undercity's Canals, have no AreaTable entry).
--   A catch with no subzone at all (a river away from any town, say) counts toward the zone's "Open waters", key "o"
--   (Jeremy, 2026-12-22), with its pin where you first caught a fish there.
--
--   XpieFFF_DB.atlas = {
--     visited = { [zoneMapID] = time },               entering the zone (it must be in an installed pack)
--     found   = { [zoneMapID] = { [areaKey] = time } }, a fishing catch there: by subzone name or within r
--     places  = { [zoneMapID] = { [areaKey] = { x, y } } }, where you first caught a fish in it (a pin for areas
--                                                      the pack gives no place)
--   }
-- Backfill: at every login, zones and subzones in the saved spots (Records.lua) count as visited and found,
-- with the spot's first catch as the time. Packs load after this addon's saved data, so it can't be a
-- migration; it adds only what's missing, so a zone reviewed in a later pack version fills in by itself.
--
-- Fires:
--   ATLAS_VISITED (zoneMapID)          a zone visited for the first time
--   ATLAS_FOUND (zoneMapID, areaKey)   an area found by a catch (not by the backfill)
--   ZONE_CHANGED                       the player entered another zone (ZONE_CHANGED_NEW_AREA)
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 2)
local Notify = XpieUI:Lib("Notify", 4)
local L = ns.L

FFF.waters = {} -- [zoneMapID] = { packId = id, areas = { { key, area | name, x, y, r }, ... } }

function FFF.RegisterWaters(packId, waters)
	if not FFF.packs[packId] then
		error(("XpieFFF.RegisterWaters: unknown pack %q (call RegisterPack first)"):format(tostring(packId)), 2)
	end
	if type(waters) ~= "table" then
		error("XpieFFF.RegisterWaters: waters must be a table", 2)
	end
	for zone, list in pairs(waters) do
		-- First pack to list a zone owns it, as with fish.
		if type(zone) == "number" and type(list) == "table" and not FFF.waters[zone] then
			local areas = {}
			for i, entry in ipairs(list) do
				areas[#areas + 1] = {
					key = entry.area and ("a" .. entry.area) or ("n" .. i),
					area = entry.area, name = entry.name, x = entry.x, y = entry.y, r = entry.r,
				}
			end
			FFF.waters[zone] = { packId = packId, areas = areas }
		end
	end
end

-- An area's name in the client's language: the game's subzone name, or ours through L.
function FFF.AreaName(area)
	if area.open then
		return L["Open waters"]
	end
	if area.subzone then
		return area.subzone
	end
	if area.area then
		local name = C_Map.GetAreaInfo(area.area)
		return name ~= "" and name or nil
	end
	return area.name and L[area.name] or nil
end

local function Atlas()
	return FFF.db.atlas
end

-- The areas of a zone: the pack's, then subzones of your own finding (in the order found). Empty when neither.
function FFF:GetZoneAreas(zone)
	local waters = self.waters[zone]
	local listed = waters and waters.areas or {}
	local found = Atlas().found[zone]
	local own = {}
	for key, t in pairs(found or {}) do
		if key:sub(1, 1) == "s" then
			own[#own + 1] = { key = key, subzone = key:sub(2), t = t }
		elseif key == "o" then
			own[#own + 1] = { key = key, open = true, t = t }
		end
	end
	if #own == 0 then
		return listed
	end
	table.sort(own, function(a, b)
		if a.t ~= b.t then
			return a.t < b.t
		end
		return a.key < b.key
	end)
	local areas = {}
	for _, area in ipairs(listed) do
		areas[#areas + 1] = area
	end
	for _, area in ipairs(own) do
		areas[#areas + 1] = area
	end
	return areas
end

-- A pack's zones: every zone its fish list, plus zones it has areas for. { [zoneMapID] = true }
function FFF:GetPackZones(packId)
	local zones = {}
	for _, fish in pairs(self.fish) do
		if fish.packId == packId and not fish.junk then
			for zone in pairs(fish.zones or {}) do
				zones[zone] = true
			end
		end
	end
	for zone, waters in pairs(self.waters) do
		if waters.packId == packId then
			zones[zone] = true
		end
	end
	return zones
end

-- The installed pack a zone belongs to (the first in pack order), or nil.
function FFF:GetZonePack(zone)
	if not zone then
		return nil
	end
	for _, packId in ipairs(self.packOrder) do
		if self:GetPackZones(packId)[zone] then
			return packId
		end
	end
	return nil
end

-- §3.4: Legendaries are possible in a zone when any of the pack's fish is native there (FFF.IsNative).
function FFF:IsLegendaryZone(zone, packId)
	for itemID, fish in pairs(self.fish) do
		if (not packId or fish.packId == packId) and self.IsNative(itemID, zone) then
			return true
		end
	end
	return false
end

function FFF:IsZoneVisited(zone)
	return Atlas().visited[zone] ~= nil
end

function FFF:IsAreaFound(zone, key)
	local found = Atlas().found[zone]
	return found ~= nil and found[key] ~= nil
end

-- The zone the player is in (zone map), or nil.
function FFF:GetPlayerZone()
	local map = C_Map.GetBestMapForUnit("player")
	return map and Map.GetZoneMapID(map) or nil
end

local function Visit(zone, t)
	if not zone or Atlas().visited[zone] or not FFF:GetZonePack(zone) then
		return false
	end
	Atlas().visited[zone] = t
	return true
end

local function Find(zone, key, t)
	local found = Atlas().found
	found[zone] = found[zone] or {}
	if found[zone][key] then
		return false
	end
	found[zone][key] = t
	return true
end

-- Whether a subzone text is only the zone's own name (the catch's zone text, or the map's name: spots keep no zone
-- text), or there's none.
local function NoSubzone(zone, zoneText, subzone)
	return not subzone or subzone == zoneText or subzone == Map.GetMapName(zone)
end

-- The areas a catch is in: its subzone is the area's name, or its position is within the area's r. In none of
-- them (in a pack's zone), its subzone is an area of its own; with no subzone, or only the zone's own name, the
-- zone's Open waters.
local function CatchAreas(catch)
	local zone = catch.zoneMap
	if not (zone and FFF:GetZonePack(zone)) then
		return {}
	end
	local hits = {}
	for _, area in ipairs(FFF:GetZoneAreas(zone)) do
		local byName = catch.subzone and catch.subzone == FFF.AreaName(area)
		local byPlace = catch.x and area.x and area.r
			and (catch.x - area.x) ^ 2 + (catch.y - area.y) ^ 2 <= area.r ^ 2
		if byName or byPlace then
			hits[#hits + 1] = area
		end
	end
	if #hits == 0 then
		if not NoSubzone(zone, catch.zone, catch.subzone) then
			hits[1] = { key = "s" .. catch.subzone, subzone = catch.subzone }
		else
			hits[1] = { key = "o", open = true }
		end
	end
	return hits
end
FFF.CatchAreas = CatchAreas

-- Where you first caught a fish in an area (kept once).
local function Place(zone, key, x, y)
	local atlas = Atlas()
	atlas.places = atlas.places or {}
	atlas.places[zone] = atlas.places[zone] or {}
	if not atlas.places[zone][key] then
		atlas.places[zone][key] = { x, y }
	end
end

-- An area's place on the zone map: the pack's, else where you first caught a fish there. x, y or nil.
function FFF:GetAreaPlace(zone, area)
	if area.x and area.y then
		return area.x, area.y
	end
	local places = Atlas().places
	local place = places and places[zone] and places[zone][area.key]
	if place then
		return place[1], place[2]
	end
	return nil
end

-- Fishing in a zone visits it too (you can't fish somewhere without entering it).
FFF:On("CATCH", function(self, catch)
	if Visit(catch.zoneMap, catch.t) then
		self:Fire("ATLAS_VISITED", catch.zoneMap)
	end
	for _, area in ipairs(CatchAreas(catch)) do
		if catch.x and catch.y then
			Place(catch.zoneMap, area.key, catch.x, catch.y)
		end
		if Find(catch.zoneMap, area.key, catch.t) then
			local name = FFF.AreaName(area)
			if name then
				Notify.Alert(L["New fishing area found: %s"]:format(name))
			end
			self:Fire("ATLAS_FOUND", catch.zoneMap, area.key)
		end
	end
end)

-- Every login: zones and subzones you've already fished, from the saved spots.
function FFF:BackfillAtlas()
	for _, spot in pairs(self.db.spots) do
		if spot.map then
			Visit(spot.map, spot.first)
			for _, area in ipairs(CatchAreas({ zoneMap = spot.map, zone = spot.zone, subzone = spot.subzone })) do
				Find(spot.map, area.key, spot.first)
			end
		end
	end
end

local function VisitHere()
	local zone = FFF:GetPlayerZone()
	if Visit(zone, time()) then
		FFF:Fire("ATLAS_VISITED", zone)
	end
end

FFF:On("ENTERING_WORLD", function(self)
	self:BackfillAtlas()
	VisitHere()
end)

function FFF:ZONE_CHANGED_NEW_AREA()
	VisitHere()
	self:Fire("ZONE_CHANGED")
end
FFF:RegisterEvent("ZONE_CHANGED_NEW_AREA")

---------------------------------------------------------------------------
-- What the page shows (§4, §5.2)
---------------------------------------------------------------------------

-- A zone's areas in sidebar order: found first (the pack's, then your own), then the rest.
-- { { key, name (nil when not found), found, area }, ... }; empty when the zone has none yet.
function FFF:GetAtlasAreas(zone)
	local areas = self:GetZoneAreas(zone)
	local found, missing = {}, {}
	for _, area in ipairs(areas) do
		if self:IsAreaFound(zone, area.key) then
			found[#found + 1] = { key = area.key, name = FFF.AreaName(area), found = true, area = area }
		else
			missing[#missing + 1] = { key = area.key, found = false, area = area }
		end
	end
	for _, row in ipairs(missing) do
		found[#found + 1] = row
	end
	return found
end

-- A zone's fish, as the Collection counts its waters: the fish the pack lists there, plus pack fish you've caught
-- there (itemIDs, by item ID; the page sorts by name).
local function CaughtIn(itemID, zone)
	for map in pairs(FFF.db.learned.zones[itemID] or {}) do
		if Map.GetZoneMapID(map) == zone then
			return true
		end
	end
	return false
end

function FFF:GetZoneFish(zone, packId)
	local list = {}
	for itemID, fish in pairs(self.fish) do
		if (not packId or fish.packId == packId) and not fish.junk
			and ((fish.zones and fish.zones[zone]) or CaughtIn(itemID, zone)) then
			list[#list + 1] = itemID
		end
	end
	table.sort(list)
	return list
end

-- Fish caught in a zone, account-wide, from the saved spots: { [itemID] = n } (known fish only), total.
function FFF:GetZoneCatches(zone)
	local counts, total = {}, 0
	for _, spot in pairs(self.db.spots) do
		if spot.map == zone then
			for itemID, n in pairs(spot.fish) do
				local fish = self.fish[itemID]
				if fish and not fish.junk then
					counts[itemID] = (counts[itemID] or 0) + n
					total = total + n
				end
			end
		end
	end
	return counts, total
end

-- Fish caught in one of a zone's areas, account-wide (§5.3's pin tooltip): the saved spots whose subzone is the
-- area's name (Open waters: the spots with no subzone). Spots keep no position, so an area of our own naming
-- (a pack's { name = ... }) counts 0 here.
function FFF:GetAreaCatches(zone, area)
	local name, total = (area.area or area.subzone) and FFF.AreaName(area), 0
	if not (name or area.open) then
		return 0
	end
	for _, spot in pairs(self.db.spots) do
		local here = area.open and NoSubzone(zone, spot.zone, spot.subzone) or spot.subzone == name
		if spot.map == zone and here then
			for itemID, n in pairs(spot.fish) do
				local fish = self.fish[itemID]
				if fish and not fish.junk then
					total = total + n
				end
			end
		end
	end
	return total
end

-- §5.4's fish row: "unknown" (never caught anywhere: the question mark), "elsewhere" (caught, not here: greyed),
-- "here" (caught in this zone: full color). counts: GetZoneCatches(zone), if you have it already.
function FFF:GetAtlasFishState(itemID, zone, counts)
	local entry = self.db.collection[itemID]
	if not (entry and entry.count > 0) then
		return "unknown"
	end
	counts = counts or self:GetZoneCatches(zone)
	return (counts[itemID] or 0) > 0 and "here" or "elsewhere"
end

-- §5.2's four tiles: { fishCaught, fishTotal, areasFound, areasTotal, catches,
-- mostItem (nil before any catch), mostCount }.
function FFF:GetAtlasStats(zone, packId)
	local counts, total = self:GetZoneCatches(zone)
	local stats = { fishCaught = 0, fishTotal = 0, areasFound = 0, catches = total, mostCount = 0 }
	for _, itemID in ipairs(self:GetZoneFish(zone, packId)) do
		stats.fishTotal = stats.fishTotal + 1
		if (counts[itemID] or 0) > 0 then
			stats.fishCaught = stats.fishCaught + 1
		end
	end
	for itemID, n in pairs(counts) do
		if n > stats.mostCount or (n == stats.mostCount and stats.mostItem and itemID < stats.mostItem) then
			stats.mostItem, stats.mostCount = itemID, n
		end
	end
	local areas = self:GetZoneAreas(zone)
	stats.areasTotal = #areas
	for _, area in ipairs(areas) do
		if self:IsAreaFound(zone, area.key) then
			stats.areasFound = stats.areasFound + 1
		end
	end
	return stats
end

-- §4: the sidebar's landmasses, from the map data (never a hand-made list): each zone's continent.
-- { { map = continentMapID|nil, name, visited, total, zones = { { map, name, visited, current }, ... } }, ... },
-- landmasses and zones in name order; zones the game can't place go last, under "Other".
function FFF:GetAtlasTree(packId)
	local here = self:GetPlayerZone()
	local byContinent, list = {}, {}
	for zone in pairs(self:GetPackZones(packId)) do
		local continent = Map.GetContinentMapID(zone) or false
		local group = byContinent[continent]
		if not group then
			group = { map = continent or nil, name = continent and Map.GetMapName(continent) or L["Other"],
				visited = 0, total = 0, zones = {} }
			byContinent[continent] = group
			list[#list + 1] = group
		end
		local visited = self:IsZoneVisited(zone)
		group.total = group.total + 1
		group.visited = group.visited + (visited and 1 or 0)
		group.zones[#group.zones + 1] = { map = zone, name = Map.GetMapName(zone) or tostring(zone),
			visited = visited, current = zone == here }
	end
	local function ByName(a, b)
		if a.name ~= b.name then
			return a.name < b.name
		end
		return (a.map or 0) < (b.map or 0)
	end
	for _, group in ipairs(list) do
		table.sort(group.zones, ByName)
	end
	table.sort(list, function(a, b)
		if (a.map == nil) ~= (b.map == nil) then
			return a.map ~= nil
		end
		return ByName(a, b)
	end)
	return list
end
