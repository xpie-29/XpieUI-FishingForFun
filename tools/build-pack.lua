-- Builds a data pack's Fish.lua from its source in tools/packs/ and the client tables.
--
--   luajit tools/build-pack.lua classic
--
-- Run from the repo root after tools/fetch-wago.ps1 has saved the exports in references/wago/.
-- Checks:
--   - every item ID exists in the client and its enUS name matches the source
--   - warns when an item isn't one of the game's "Fish" food types (Item.ItemPetFoodID = 2)
--   - every zone name resolves to exactly one zone map under the pack's mapParents
-- Also writes references/<pack>-candidates.txt: fish-type trade goods the source doesn't list,
-- for review. Nothing is added automatically: what counts as a fish is a curated decision.
local packName = arg[1]
if not packName then
	io.stderr:write("usage: luajit tools/build-pack.lua <pack>   (e.g. classic)\n")
	os.exit(2)
end

local WAGO = "references/wago/"
local PET_FOOD_FISH = "2"
local ZONE_MAP_TYPE = "3"
local SIZES = { small = true, medium = true, large = true, huge = true }
local WHEN = { day = true, night = true, summer = true, winter = true }
local EVENTS = { stv = true }
local HINTS = { lowLevel = true, lowCoast = true, saltwater = true }

local errors = 0
local function Fail(fmt, ...)
	errors = errors + 1
	io.stderr:write("ERROR: " .. fmt:format(...) .. "\n")
end
local function Warn(fmt, ...)
	io.stderr:write("warning: " .. fmt:format(...) .. "\n")
end

-- CSV with quoted fields ("" escapes a quote). wago.tools exports have no embedded newlines
-- in the columns read here.
local function ParseLine(line)
	local fields, i, n = {}, 1, #line
	while i <= n + 1 do
		if line:sub(i, i) == '"' then
			local parts, j = {}, i + 1
			while j <= n do
				local c = line:sub(j, j)
				if c == '"' then
					if line:sub(j + 1, j + 1) == '"' then
						parts[#parts + 1] = '"'
						j = j + 2
					else
						j = j + 1
						break
					end
				else
					parts[#parts + 1] = c
					j = j + 1
				end
			end
			fields[#fields + 1] = table.concat(parts)
			i = j + 1
		else
			local j = line:find(",", i, true) or n + 1
			fields[#fields + 1] = line:sub(i, j - 1)
			i = j + 1
		end
	end
	return fields
end

-- Reads a CSV into rows keyed by column name. keep(id, line) can skip lines before parsing.
local function ReadCSV(file, keep)
	local f = io.open(WAGO .. file, "r")
	if not f then
		io.stderr:write(("missing %s%s: run tools/fetch-wago.ps1 first\n"):format(WAGO, file))
		os.exit(1)
	end
	local header = ParseLine(f:read("*l"))
	local rows = {}
	for line in f:lines() do
		if not keep or keep(line) then
			local fields = ParseLine(line)
			local row = {}
			for c, name in ipairs(header) do
				row[name] = fields[c]
			end
			rows[#rows + 1] = row
		end
	end
	f:close()
	return rows
end

local source = dofile(("tools/packs/%s.lua"):format(packName))

-- Items the source lists, plus fish-type candidates.
local wanted = {}
for _, fish in ipairs(source.fish) do
	if wanted[fish.id] then
		Fail("item %d is listed twice", fish.id)
	end
	wanted[fish.id] = fish
end

local itemRows = ReadCSV("Item.csv")
local items = {}
for _, row in ipairs(itemRows) do
	items[tonumber(row.ID)] = row
end

local candidates = {}
for id, row in pairs(items) do
	local tradeGood = row.ClassID == "7" and (row.SubclassID == "8" or row.SubclassID == "11")
	if row.ItemPetFoodID == PET_FOOD_FISH and tradeGood and not wanted[id] then
		candidates[id] = true
	end
end

local names = {}
for _, row in ipairs(ReadCSV("ItemSparse.csv", function(line)
	local id = tonumber(line:match("^(%d+),"))
	return id and (wanted[id] or candidates[id])
end)) do
	names[tonumber(row.ID)] = row.Display_lang
end

-- Zone maps under the pack's parents, by name.
local allowedParent = {}
for _, id in ipairs(source.mapParents) do
	allowedParent[tostring(id)] = true
end
local zonesByName = {}
for _, row in ipairs(ReadCSV("UiMap.csv")) do
	if row.Type == ZONE_MAP_TYPE and allowedParent[row.ParentUiMapID] then
		zonesByName[row.Name_lang] = zonesByName[row.Name_lang] or {}
		table.insert(zonesByName[row.Name_lang], tonumber(row.ID))
	end
end
-- Some zones have a second, newer map (e.g. a revamped Tirisfal Glades). Seeds use the
-- original; the addon learns the other from real catches.
for name, ids in pairs(zonesByName) do
	table.sort(ids)
	if #ids > 1 then
		Warn("zone %q has maps %s; using %d", name, table.concat(ids, ", "), ids[1])
	end
end

local zoneNames = {}
local function ResolveZones(fish, list, label)
	local set = {}
	for _, name in ipairs(list or {}) do
		local ids = zonesByName[name]
		if ids then
			set[#set + 1] = ids[1]
			zoneNames[ids[1]] = name
		else
			Fail("item %d (%s): unknown zone %q in %s", fish.id, fish.name, name, label)
		end
	end
	table.sort(set)
	return set
end

local out = {}
for _, fish in ipairs(source.fish) do
	local item = items[fish.id]
	if not item then
		Fail("item %d (%s) isn't in the client's Item table", fish.id, fish.name)
	elseif names[fish.id] ~= fish.name then
		Fail("item %d: source says %q, client says %q", fish.id, fish.name, tostring(names[fish.id]))
	elseif item.ItemPetFoodID ~= PET_FOOD_FISH then
		Warn("item %d (%s) isn't a fish-type item in the client (pet food %s)", fish.id, fish.name, item.ItemPetFoodID)
	end
	if not SIZES[fish.size] then
		Fail("item %d: size %q isn't small, medium, large or huge", fish.id, tostring(fish.size))
	end
	if fish.when and not WHEN[fish.when] then
		Fail("item %d: unknown when %q", fish.id, fish.when)
	end
	if fish.event and not EVENTS[fish.event] then
		Fail("item %d: unknown event %q", fish.id, fish.event)
	end
	if fish.hint and not HINTS[fish.hint] then
		Fail("item %d: unknown hint %q", fish.id, fish.hint)
	end
	local zones = ResolveZones(fish, fish.zones, "zones")
	local native = fish.native and ResolveZones(fish, fish.native, "native") or { zones[1] }
	out[#out + 1] = { fish = fish, zones = zones, native = native }
end

if errors > 0 then
	io.stderr:write(("%d error(s); nothing written.\n"):format(errors))
	os.exit(1)
end

local function MapSet(ids)
	local parts = {}
	for _, id in ipairs(ids) do
		parts[#parts + 1] = ("[%d] = true"):format(id)
	end
	return "{ " .. table.concat(parts, ", ") .. (#parts > 0 and " }" or "}")
end

local lines = {
	("-- Generated by tools/build-pack.lua from tools/packs/%s.lua. Don't edit by hand."):format(packName),
	"-- Item and zone names in comments are enUS, for review only; the addon reads names from the client.",
	"local _, ns = ...",
	"",
	"ns.fish = {",
}
for _, entry in ipairs(out) do
	local fish = entry.fish
	local fields = { ("sizeClass = %q"):format(fish.size) }
	fields[#fields + 1] = "zones = " .. MapSet(entry.zones)
	if #entry.native > 0 then
		fields[#fields + 1] = "native = " .. MapSet(entry.native)
	end
	if fish.hint then
		fields[#fields + 1] = ("hint = %q"):format(fish.hint)
	end
	if fish.when then
		fields[#fields + 1] = ("when = %q"):format(fish.when)
	end
	if fish.event then
		fields[#fields + 1] = ("event = %q"):format(fish.event)
	end
	lines[#lines + 1] = ("\t[%d] = { %s }, -- %s"):format(fish.id, table.concat(fields, ", "), fish.name)
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""

-- Zone legend, so a reviewer can read the generated IDs.
local legend = {}
for id, name in pairs(zoneNames) do
	legend[#legend + 1] = { id = id, name = name }
end
table.sort(legend, function(a, b) return a.id < b.id end)
lines[#lines + 1] = "-- Zones:"
for _, z in ipairs(legend) do
	lines[#lines + 1] = ("--   %d %s"):format(z.id, z.name)
end
lines[#lines + 1] = ""

local packFolder = source.folder or ("XpieUI_FishingForFun_" .. packName:sub(1, 1):upper() .. packName:sub(2))
local target = packFolder .. "/Fish.lua"
local f = assert(io.open(target, "wb"))
f:write(table.concat(lines, "\n"))
f:close()
print(("wrote %s: %d fish, %d zones"):format(target, #out, #legend))

-- Candidates for review: every fish-type trade good the source doesn't list, all expansions.
local list = {}
for id in pairs(candidates) do
	list[#list + 1] = id
end
table.sort(list)
local report = assert(io.open(("references/%s-candidates.txt"):format(packName), "wb"))
report:write("# Fish-type trade goods (Item.ItemPetFoodID = 2) not in tools/packs/" .. packName .. ".lua\n")
report:write("# All expansions; the client's ExpansionID is unreliable for fish, so this isn't filtered.\n")
for _, id in ipairs(list) do
	report:write(("%d\t%s\n"):format(id, names[id] or "?"))
end
report:close()
print(("wrote references/%s-candidates.txt: %d unlisted fish-type items"):format(packName, #list))
