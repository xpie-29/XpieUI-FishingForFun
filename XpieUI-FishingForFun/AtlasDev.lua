-- Dev helper for placing the Atlas's fishing areas in game (docs/Atlas-Tab-Handoff.md §3.1). Left out of
-- release builds (the TOC's #@do-not-package@ block). Not localized on purpose.
--   /fff atlas mark [name]   a pin where you stand, in this zone's list. With no name, the subzone you're in
--                            (its AreaTable IDs looked up by name); a name makes it one of ours ({ name = }).
--   /fff atlas radius 0.04   the last pin's r (default 0.05)
--   /fff atlas undo          removes the last pin
--   /fff atlas list          this zone's pins
--   /fff atlas export        this zone's pins in Waters.lua form, in the export window
--   /fff atlas clear         forgets this zone's pins
--   /fff atlas widths [w]    measures every zone and subzone name in the game in the zone list's fonts, at list
--                            width w (default 240, the list's width), in the export window (AtlasDevNames.lua)
-- Pins are kept in XpieFFF_DB.devAtlasMarks[zoneMapID], so marking can span sessions.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end
if not FFF.slashCommands then return end
local Map = XpieUI:Lib("Map", 2)

local DEFAULT_R = 0.05
local MAX_AREA_ID = 20000 -- AreaTable IDs to scan when matching a subzone name

local function Marks(zone)
	FFF.db.devAtlasMarks = FFF.db.devAtlasMarks or {}
	FFF.db.devAtlasMarks[zone] = FFF.db.devAtlasMarks[zone] or {}
	return FFF.db.devAtlasMarks[zone]
end

-- Every AreaTable ID with this name (names repeat across the world; export lists them all to pick from).
local function AreaIDs(name)
	local ids = {}
	for id = 1, MAX_AREA_ID do
		if C_Map.GetAreaInfo(id) == name then
			ids[#ids + 1] = id
		end
	end
	return ids
end

local function Here()
	local zone = FFF:GetPlayerZone()
	local position = zone and C_Map.GetPlayerMapPosition(zone, "player")
	if not position then
		FFF:Print("atlas: no map position here")
		return nil
	end
	local x, y = position:GetXY()
	return zone, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000
end

local function Line(mark)
	local where = ("x = %.3f, y = %.3f, r = %.3f"):format(mark.x, mark.y, mark.r)
	if mark.name then
		return ("\t\t{ name = %q, %s },"):format(mark.name, where)
	end
	local ids = AreaIDs(mark.subzone)
	if #ids == 1 then
		return ("\t\t{ area = %d, %s }, -- %s"):format(ids[1], where, mark.subzone)
	end
	-- Not one match: pick the right ID by hand (or none: give it a name).
	return ("\t\t{ area = %s, %s }, -- %s: AreaTable IDs %s"):format(ids[1] or "nil", where, mark.subzone,
		#ids > 0 and table.concat(ids, ", ") or "none")
end

local sub = {}

function sub.mark(arg)
	local zone, x, y = Here()
	if not zone then
		return
	end
	local subzone = GetSubZoneText()
	local mark = { x = x, y = y, r = DEFAULT_R }
	if arg ~= "" then
		mark.name = arg
	elseif subzone ~= "" then
		mark.subzone = subzone
	else
		FFF:Print("atlas: no subzone here; give it a name: /fff atlas mark Eastvale River")
		return
	end
	local marks = Marks(zone)
	marks[#marks + 1] = mark
	FFF:Print(("atlas: %s #%d %s at %.3f, %.3f"):format(Map.GetMapName(zone) or zone, #marks,
		mark.name or mark.subzone, x, y))
end

function sub.radius(arg)
	local zone = FFF:GetPlayerZone()
	local marks = zone and Marks(zone)
	local r = tonumber(arg)
	if not (marks and marks[#marks] and r and r > 0 and r < 1) then
		FFF:Print("atlas: /fff atlas radius 0.04 (sets the last pin's r)")
		return
	end
	marks[#marks].r = r
	FFF:Print(("atlas: #%d r = %.3f"):format(#marks, r))
end

function sub.undo()
	local zone = FFF:GetPlayerZone()
	local marks = zone and Marks(zone)
	if marks and #marks > 0 then
		local mark = table.remove(marks)
		FFF:Print("atlas: removed " .. (mark.name or mark.subzone))
	end
end

function sub.list()
	local zone = FFF:GetPlayerZone()
	for i, mark in ipairs(zone and Marks(zone) or {}) do
		FFF:Print(("atlas: #%d %s %.3f, %.3f r %.3f"):format(i, mark.name or mark.subzone, mark.x, mark.y, mark.r))
	end
end

function sub.clear()
	local zone = FFF:GetPlayerZone()
	if zone and FFF.db.devAtlasMarks then
		FFF.db.devAtlasMarks[zone] = nil
		FFF:Print("atlas: cleared")
	end
end

function FFF:ExportAtlasMarks(zone)
	local lines = { ("\t[%d] = { -- %s"):format(zone, Map.GetMapName(zone) or "?") }
	for _, mark in ipairs(Marks(zone)) do
		lines[#lines + 1] = Line(mark)
	end
	lines[#lines + 1] = "\t},"
	return table.concat(lines, "\n")
end

function sub.export()
	local zone = FFF:GetPlayerZone()
	if zone then
		FFF:ShowExport(FFF:ExportAtlasMarks(zone))
	end
end

---------------------------------------------------------------------------
-- /fff atlas widths [list width]: does every name fit the zone list? (at 168, the Auction House's, they didn't: the list is 240)
---------------------------------------------------------------------------

-- TreeList 2's geometry (XpieUI-Core UI/TreeList.lua, from the Auction House's category list): a row is the list
-- width less the scroll box's insets (3 left, 25 right) and the view's left padding (3). Its text starts at the
-- level's inset and ends 4 before the icon or count; the count sits 6 from the right edge, an icon (14) 3 before it.
local ROW_LESS, EDGE, GAP, ICON, ICON_GAP = 31, 6, 4, 14, 3
local LEVEL_LEFT = { 8, 18, 26 }

-- Names from IDs, by the game (the client's language), each once.
local function Names(ids, get)
	local names, seen = {}, {}
	for _, id in ipairs(ids) do
		local name = get(id)
		if name and name ~= "" and not seen[name] then
			seen[name] = true
			names[#names + 1] = name
		end
	end
	return names
end

-- measure(font, text): its width on one line. Tests pass their own; in game, a hidden font string.
local function GameMeasure()
	local fs = CreateFrame("Frame", nil, UIParent):CreateFontString(nil, "OVERLAY")
	fs:Hide()
	return function(font, text)
		fs:SetFontObject(font)
		fs:SetText(text)
		return fs:GetUnboundedStringWidth() or 0
	end
end

-- The report: per level and per case (what sits at the right), the room, how many names overflow, the widest, and
-- the narrowest list that fits them all. names: { continents, zones, water, other } (lists of strings).
function FFF.AtlasWidthReport(names, listWidth, measure)
	local row = listWidth - ROW_LESS
	local count2 = measure("GameFontHighlightSmall", "99 / 99")
	local count1 = count2
	local lines = { ("Atlas zone list at width %d (rows %d wide). Fonts: GameFontNormalSmall (landmass), "
		.. "GameFontHighlightSmall (zone, area)."):format(listWidth, row) }
	local function Case(label, list, level, font, right)
		local fixed = LEVEL_LEFT[level] + right
		local room = row - fixed
		local widths = {}
		for _, name in ipairs(list) do
			widths[#widths + 1] = { name = name, w = measure(font, name) }
		end
		table.sort(widths, function(a, b) return a.w > b.w end)
		local over = 0
		for _, item in ipairs(widths) do
			if item.w > room then over = over + 1 end
		end
		local widest = widths[1] and widths[1].w or 0
		lines[#lines + 1] = ""
		lines[#lines + 1] = ("%s: %d names, room %.0f, %d don't fit. All fit from list width %d."):format(label,
			#widths, room, over, math.ceil(widest + fixed + ROW_LESS))
		for i = 1, math.min(15, #widths) do
			lines[#lines + 1] = ("  %5.1f %s%s"):format(widths[i].w, widths[i].name, widths[i].w > room and "  (cut)" or "")
		end
	end
	Case("Landmass, with its count", names.continents, 1, "GameFontNormalSmall", GAP + count1 + EDGE)
	Case("Zone, nothing at the right", names.zones, 2, "GameFontHighlightSmall", EDGE)
	Case("Zone, with its count", names.zones, 2, "GameFontHighlightSmall", GAP + count2 + EDGE)
	Case("Zone, locked (the lock only)", names.zones, 2, "GameFontHighlightSmall", GAP + ICON + EDGE)
	Case("Zone, yours (mark and count)", names.zones, 2, "GameFontHighlightSmall", GAP + ICON + ICON_GAP + count2 + EDGE)
	Case("Area (water-named subzones), nothing at the right", names.water, 3, "GameFontHighlightSmall", EDGE)
	Case("Area (water-named subzones), found (check mark)", names.water, 3, "GameFontHighlightSmall", GAP + ICON + EDGE)
	Case("Area (every other subzone), found (check mark)", names.other, 3, "GameFontHighlightSmall", GAP + ICON + EDGE)
	return table.concat(lines, "\n")
end

function sub.widths(arg)
	local data = ns.atlasDevNames
	if not data then
		FFF:Print("atlas: no name list (AtlasDevNames.lua)")
		return
	end
	local function MapName(id)
		local info = C_Map.GetMapInfo(id)
		return info and info.name
	end
	local function AreaName(id)
		return C_Map.GetAreaInfo(id)
	end
	local names = {
		continents = Names(data.continents, MapName), zones = Names(data.zones, MapName),
		water = Names(data.water, AreaName), other = Names(data.other, AreaName),
	}
	FFF:ShowExport(FFF.AtlasWidthReport(names, tonumber(arg) or 240, GameMeasure()))
end

FFF.slashCommands.atlas = function(arg)
	local cmd, rest = (arg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	local handler = sub[cmd:lower()]
	if handler then
		handler(rest)
	else
		FFF:Print("atlas: mark [name] | radius r | undo | list | export | clear | widths [list width]")
	end
end
