-- Candidate fishing areas for a pack's Atlas (docs/Atlas-Tab-Handoff.md §3.1), for Xpie's review in game.
-- From the repo root:  luajit tools/atlas-candidates.lua classic > docs/Atlas-Classic-Review.md
-- Reads the pack's built Fish.lua (its zones) and the client tables in references/wago (fetch-wago.ps1):
--   UiMapAssignment  a zone map's own AreaTable ID (UiMapID, OrderIndex 0, AreaID)
--   AreaTable        each area's name and ParentAreaID: a zone's subzones
--   UiMap            zone names, and the continent each zone sits on (climbing ParentUiMapID to Type 2)
-- Every subzone is listed; the ones whose names suggest water are marked as candidates.
--
-- With "waters", it writes the pack's Waters.lua instead (Xpie, 2026-12-22: the hybrid): each zone's subzones
-- whose names are plainly water (SHIP_WORDS, stricter than the review's), one per name. The Atlas counts these
-- toward "found / total"; any other subzone a player catches fish in is added for them as they find it.
--   luajit tools/atlas-candidates.lua classic waters > XpieUI-FishingForFun/Packs/Classic/Waters.lua
local packName = arg[1] or "classic"
local mode = arg[2] or "review"
local WAGO = "references/wago/"

local coreEnv = os.getenv("XPIEUI_CORE")
local core = dofile(coreEnv and coreEnv ~= "" and (coreEnv:gsub("\\", "/") .. "/tools/core-path.lua")
	or "../XpieUI-Core/tools/core-path.lua")(".")
local CSV = dofile(core .. "/tools/csv/csv.lua")

local WATER_WORDS = { "Lake", "River", "Falls", "Bay", "Cove", "Shore", "Coast", "Pond", "Pool", "Lagoon", "Strand",
	"Sound", "Inlet", "Beach", "Harbor", "Dock", "Pier", "Reach", "Waters", "Springs", "Fjord", "Isle", "Marsh",
	"Swamp", "Bog", "Fen", "Rapids", "Stream", "Creek", "Basin", "Sea", "Ocean", "Tide", "Wharf", "Landing", "Port",
	"Reservoir", "Mere", "Cascade" }

-- Only names that are water, nothing else: no "Reach", "Isle", "Landing", "Port", "Marsh" (places beside water
-- as often as on it). Shipped areas count toward the total, so a wrong one is a place you can never find.
local SHIP_WORDS = { "Lake", "River", "Falls", "Bay", "Cove", "Shore", "Coast", "Pond", "Pool", "Lagoon", "Strand",
	"Sound", "Inlet", "Beach", "Harbor", "Waters", "Springs", "Fjord", "Rapids", "Stream", "Creek", "Sea", "Ocean",
	"Reservoir", "Mere", "Cascade", "Canal", "Canals", "Loch" }

-- Land named after the water beside it: Mirror Lake Orchard, Silver Stream Mine, Gold Coast Quarry, a dungeon door,
-- Fuselight-by-the-Sea (a town), Sea Mist Ridge, Star Lake Amphitheater, Three-Falls Lookout, Deepforge Manufacturing
-- Bay (a factory), Old Coast Path; and placeholders the client keeps (The Orchid Pond - NOT USED, PH Ocean).
local NOT_WATER = { "Orchard", "Mine", "Quarry", "Entrance", "by%-the", "Ridge", "Amphitheater", "Lookout",
	"Manufacturing", "Path", "NOT USED", "^PH " }

local function IsLand(name)
	for _, word in ipairs(NOT_WATER) do
		if name:find(word) then
			return true
		end
	end
	return false
end

local function IsWatery(name, words)
	for _, word in ipairs(words or WATER_WORDS) do
		if name:find("%f[%a]" .. word .. "%f[%A]") then
			return true
		end
	end
	return false
end

-- The pack's zones, from its built fish table.
-- The pack's folder, as tools/build-pack.lua finds it: the source's folder, else XpieUI-FishingForFun/Packs/<Pack>.
local source = dofile(("tools/packs/%s.lua"):format(packName))
local dir = source.folder or ("XpieUI-FishingForFun/Packs/" .. packName:sub(1, 1):upper() .. packName:sub(2))
local ns = {}
assert(loadfile(dir .. "/Fish.lua"))("", ns)
local zones = {}
for _, fish in pairs(ns.fish) do
	for zone in pairs(fish.zones or {}) do
		zones[zone] = true
	end
end

local uiMaps = {}
for _, row in ipairs(CSV.Read(WAGO .. "UiMap.csv")) do
	uiMaps[tonumber(row.ID)] = { name = row.Name_lang, parent = tonumber(row.ParentUiMapID), type = tonumber(row.Type) }
end
local function Continent(map)
	local id = map
	for _ = 1, 10 do
		local info = uiMaps[id]
		if not info or info.type < 2 then
			return nil
		end
		if info.type == 2 then
			return id
		end
		id = info.parent
	end
end

local zoneArea = {} -- [uiMapID] = { areaID, ... }
for _, row in ipairs(CSV.Read(WAGO .. "UiMapAssignment.csv")) do
	local map, area = tonumber(row.UiMapID), tonumber(row.AreaID)
	if zones[map] and tonumber(row.OrderIndex) == 0 and area and area > 0 then
		zoneArea[map] = zoneArea[map] or {}
		table.insert(zoneArea[map], area)
	end
end

local children = {} -- [parentAreaID] = { { id, name }, ... }
for _, row in ipairs(CSV.Read(WAGO .. "AreaTable.csv")) do
	local parent = tonumber(row.ParentAreaID)
	if parent and parent > 0 then
		children[parent] = children[parent] or {}
		table.insert(children[parent], { id = tonumber(row.ID), name = row.AreaName_lang, internal = row.ZoneName })
	end
end

-- Group by continent, then zones by name.
local groups, byContinent = {}, {}
for zone in pairs(zones) do
	local continent = Continent(zone) or 0
	if not byContinent[continent] then
		byContinent[continent] = { name = continent > 0 and uiMaps[continent].name or "Other", zones = {} }
		table.insert(groups, byContinent[continent])
	end
	table.insert(byContinent[continent].zones, zone)
end
table.sort(groups, function(a, b) return a.name < b.name end)

local out = {}
local function W(s) out[#out + 1] = s end

if mode == "waters" then
	local total = 0
	W("-- Fishing areas of the " .. packName .. " pack's zones, for the Atlas (docs/Atlas-Tab-Handoff.md §3.1).")
	W("-- Generated by `luajit tools/atlas-candidates.lua " .. packName .. " waters`: each zone's subzones whose names")
	W("-- are plainly water, from the client tables. Found by subzone name; the pin goes where you first catch a fish")
	W("-- there. Any other subzone a player fishes in is added for them as they find it (Atlas.lua).")
	W("-- To fix a zone by hand, regenerate, then edit: give an area x, y, r (/fff atlas mark, /fff atlas export), add")
	W("-- { name = \"Our name\", x, y, r } for a water with no subzone, or delete one that can't be fished.")
	W("--   [zoneMapID] = { { area = AreaTableID }, ... }")
	W("-- Names in comments are enUS, for review only.")
	W("local _, ns = ...")
	W("")
	W("ns.waters = {")
	local list = {}
	for zone in pairs(zones) do
		list[#list + 1] = zone
	end
	table.sort(list, function(a, b) return uiMaps[a].name < uiMaps[b].name end)
	for _, zone in ipairs(list) do
		local byName, names = {}, {}
		for _, area in ipairs(zoneArea[zone] or {}) do
			for _, child in ipairs(children[area] or {}) do
				local name = child.name
				if not child.internal:find("Artifact") and not name:find("UNUSED") and name ~= uiMaps[zone].name
					and IsWatery(name, SHIP_WORDS) and not IsLand(name) and (not byName[name] or child.id < byName[name]) then
					if not byName[name] then
						names[#names + 1] = name
					end
					byName[name] = child.id
				end
			end
		end
		if #names > 0 then
			table.sort(names)
			W(("\t[%d] = { -- %s"):format(zone, uiMaps[zone].name))
			for _, name in ipairs(names) do
				W(("\t\t{ area = %d }, -- %s"):format(byName[name], name))
				total = total + 1
			end
			W("\t},")
		end
	end
	W("}")
	W(("-- %d areas."):format(total))
	io.write(table.concat(out, "\n"), "\n")
	return
end

local totalZones, totalCandidates = 0, 0
W("# Atlas: " .. packName .. " pack review")
W("")
W("Generated by `tools/atlas-candidates.lua " .. packName .. "` from the client tables. For each zone: the")
W("subzones whose names suggest water are **candidates** (✱); the rest are listed in case a fishing spot hides")
W("under another name. In game, stand at each water you fish and `/fff atlas mark` (a subzone) or")
W("`/fff atlas mark Name` (a water with no subzone), then `/fff atlas export` into `Waters.lua`.")
W("Tick a zone when it's reviewed; only ticked zones ship.")
for _, group in ipairs(groups) do
	table.sort(group.zones, function(a, b) return uiMaps[a].name < uiMaps[b].name end)
	W("")
	W("## " .. group.name .. " (" .. #group.zones .. " zones)")
	for _, zone in ipairs(group.zones) do
		totalZones = totalZones + 1
		local candidates, others = {}, {}
		for _, area in ipairs(zoneArea[zone] or {}) do
			for _, child in ipairs(children[area] or {}) do
				if not child.internal:find("Artifact") and not child.name:find("UNUSED") then
					local list = IsWatery(child.name) and candidates or others
					list[#list + 1] = ("%s (%d)"):format(child.name, child.id)
				end
			end
		end
		table.sort(candidates)
		table.sort(others)
		totalCandidates = totalCandidates + #candidates
		W("")
		W(("- [ ] **%s** (map %d, area %s)"):format(uiMaps[zone].name, zone,
			zoneArea[zone] and table.concat(zoneArea[zone], ", ") or "none found"))
		W("  - ✱ " .. (#candidates > 0 and table.concat(candidates, ", ") or "none by name"))
		if #others > 0 then
			W("  - other subzones: " .. table.concat(others, ", "))
		end
	end
end
W("")
W(("%d zones, %d water-named candidates."):format(totalZones, totalCandidates))
io.write(table.concat(out, "\n"), "\n")
