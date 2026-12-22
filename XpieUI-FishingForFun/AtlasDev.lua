-- Dev helper for placing the Atlas's fishing areas in game (docs/Atlas-Tab-Handoff.md §3.1). Left out of
-- release builds (the TOC's #@do-not-package@ block). Not localized on purpose.
--   /fff atlas mark [name]   a pin where you stand, in this zone's list. With no name, the subzone you're in
--                            (its AreaTable IDs looked up by name); a name makes it one of ours ({ name = }).
--   /fff atlas radius 0.04   the last pin's r (default 0.05)
--   /fff atlas undo          removes the last pin
--   /fff atlas list          this zone's pins
--   /fff atlas export        this zone's pins in Waters.lua form, in the export window
--   /fff atlas clear         forgets this zone's pins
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

FFF.slashCommands.atlas = function(arg)
	local cmd, rest = (arg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	local handler = sub[cmd:lower()]
	if handler then
		handler(rest)
	else
		FFF:Print("atlas: mark [name] | radius r | undo | list | export | clear")
	end
end
