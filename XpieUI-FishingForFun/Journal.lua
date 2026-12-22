-- The journal's data: every fish by data pack, caught or not, with where to find it and your
-- records. Plain Lua so tests can read it. The journal's pages are in Collection.lua.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 1)
local L = ns.L
local Format = XpieUI:Lib("Format", 1)
local ItemCache = XpieUI:Lib("ItemCache", 1)

local POOL_BOBBER = 35591 -- the Fishing Bobber: loot from it is open water, not a pool

local HINTS = {
	lowLevel = L["Low-level zones and capital cities"],
	lowCoast = L["Coastal waters of low-level zones"],
	saltwater = L["Saltwater, anywhere along the coast"],
}
local WHEN = {
	day = L["Daytime"],
	night = L["Night"],
	summer = L["Summer"],
	winter = L["Winter"],
}
local EVENTS = {
	stv = L["Stranglethorn Fishing Extravaganza"],
}

FFF.JOURNAL_FILTERS = { "all", "caught", "uncaught" }
local FILTER_LABELS = {
	all = L["All fish"],
	caught = L["Caught"],
	uncaught = L["Not caught yet"],
}

-- The name, or nil while the server sends it (core.ITEMS_LOADED follows).
local function ItemName(itemID)
	return ItemCache:Name(itemID)
end

local function IsCaught(itemID)
	local entry = FFF.db.collection[itemID]
	return entry ~= nil and entry.count > 0
end

local function SortByName(a, b)
	local na, nb = ItemName(a) or "", ItemName(b) or ""
	if na ~= nb then
		return na < nb
	end
	return a < b
end

-- Groups for the list: { { id = packId|"other", name = text, caught = n, total = n, items = { itemID, ... } } }
-- filter: "all" | "caught" | "uncaught". search: plain text matched against item names.
function FFF:GetJournalEntries(filter, search)
	filter = filter or "all"
	search = search and search ~= "" and search:lower() or nil
	local function Keep(itemID)
		local caught = IsCaught(itemID)
		if (filter == "caught" and not caught) or (filter == "uncaught" and caught) then
			return false
		end
		if search then
			local name = ItemName(itemID)
			return name ~= nil and name:lower():find(search, 1, true) ~= nil
		end
		return true
	end

	local groups, byPack = {}, {}
	for _, packId in ipairs(self.packOrder) do
		local group = { id = packId, name = self.packs[packId].name, caught = 0, total = 0, items = {} }
		byPack[packId] = group
		groups[#groups + 1] = group
	end
	for itemID, fish in pairs(self.fish) do
		local group = byPack[fish.packId]
		if group and not fish.junk then
			group.total = group.total + 1
			if IsCaught(itemID) then
				group.caught = group.caught + 1
			end
			if Keep(itemID) then
				group.items[#group.items + 1] = itemID
			end
		end
	end

	-- Fish you've caught that no pack knows yet: the data to feed back with /fff export.
	local other = { id = "other", name = L["Other catches"], caught = 0, total = 0, items = {} }
	for itemID, entry in pairs(self.db.collection) do
		if not self.fish[itemID] and entry.count > 0 and self.IsFish(itemID) then
			other.total = other.total + 1
			other.caught = other.caught + 1
			if Keep(itemID) then
				other.items[#other.items + 1] = itemID
			end
		end
	end
	if other.total > 0 then
		groups[#groups + 1] = other
	end

	for _, group in ipairs(groups) do
		table.sort(group.items, SortByName)
	end
	return groups
end

-- Overall progress across all packs: caught, total.
function FFF:GetJournalProgress()
	local caught, total = 0, 0
	for itemID, fish in pairs(self.fish) do
		if not fish.junk then
			total = total + 1
			if IsCaught(itemID) then
				caught = caught + 1
			end
		end
	end
	return caught, total
end

local function ZoneList(set, mark)
	local names = {}
	for mapID in pairs(set) do
		local name = Map.GetMapName(mapID) or ("map %d"):format(mapID)
		names[#names + 1] = mark and mark[mapID] and (name .. " *") or name
	end
	table.sort(names)
	return table.concat(names, ", ")
end

-- Shown when no fish is selected: your all-time spots, by total catches (all loot).
function FFF:GetJournalOverview()
	local lines = { L["Pick a fish to see where to find it and your records."] }
	local spots = self:GetTopSpots(nil, 15)
	if #spots > 0 then
		lines[#lines + 1] = " "
		lines[#lines + 1] = "|cffffd100" .. L["Your top spots"] .. "|r"
		for i, spot in ipairs(spots) do
			lines[#lines + 1] = ("%d. %s  |cff999999%d|r"):format(i, spot.name, spot.count)
		end
	end
	return lines
end

-- Detail for one fish, as the sections of its journal card (XpieUI: Core's GuideCard): { heading, lines },
-- the first without a heading. A line is text, or { text = ..., muted = true } for a side note. No color
-- codes: the card's parchment colors the text.
function FFF:GetJournalDetail(itemID)
	local fish = self.fish[itemID]
	local entry = self.db.collection[itemID]
	local record = self.db.records[itemID]
	local sections = { { lines = {} } }
	local lines = sections[1].lines
	local function Add(text)
		lines[#lines + 1] = text
	end
	local function Muted(text)
		lines[#lines + 1] = { text = text, muted = true }
	end
	local function Heading(text)
		sections[#sections + 1] = { heading = text, lines = {} }
		lines = sections[#sections].lines
	end

	if entry and entry.count > 0 then
		Add(L["Caught %d times. First caught %s."]:format(entry.count, Format.Date(entry.first)))
	else
		Muted(L["Not caught yet."])
	end

	local min, max = self.GetWeightRange(itemID)
	if min then
		Add(L["Weight range: %s to %s"]:format(self.FormatWeight(min), self.FormatWeight(max)))
	end

	if record and record.best then
		local best = record.best
		Heading(L["Personal best"])
		local place = Map.GetMapName(best.map)
		Add(place and L["%s in %s on %s"]:format(self.FormatWeight(best.w), place, Format.Date(best.t))
			or L["%s on %s"]:format(self.FormatWeight(best.w), Format.Date(best.t)))
		if best.char then
			Muted(L["Caught by %s"]:format(best.char))
		end
		if record.tier then
			Add(L["Best specimen: %s"]:format(self.GetTierName(record.tier)))
			Add(L["Citations: %d"]:format(record.cites or 0))
		end
		local zones = {}
		for mapID, zoneBest in pairs(record.zones) do
			zones[#zones + 1] = { name = Map.GetMapName(mapID) or ("map %d"):format(mapID), w = zoneBest.w }
		end
		if #zones > 1 then
			table.sort(zones, function(a, b) return a.w > b.w end)
			Heading(L["Best by zone"])
			for _, z in ipairs(zones) do
				Add(("%s: %s"):format(z.name, self.FormatWeight(z.w)))
			end
		end
	end

	-- Where to find it: seeded zones, plus zones learned from your catches.
	local learned = {}
	for mapID in pairs(self.db.learned.zones[itemID] or {}) do
		learned[Map.GetZoneMapID(mapID)] = true
	end
	local seeded = fish and fish.zones or {}
	local extra = {}
	for mapID in pairs(learned) do
		if not seeded[mapID] then
			extra[mapID] = true
		end
	end
	Heading(L["Where to find it"])
	if next(seeded) then
		Add(ZoneList(seeded, learned))
	end
	if fish and fish.hint and HINTS[fish.hint] then
		Add(HINTS[fish.hint])
	end
	if next(extra) then
		Add(L["Also caught by you in: %s"]:format(ZoneList(extra)))
	end
	if not next(seeded) and not next(extra) and not (fish and fish.hint) then
		Muted(L["Unknown. Your catches will fill this in."])
	end
	if next(learned) and next(seeded) then
		Muted(L["* you've caught it here"])
	end
	if fish and fish.when and WHEN[fish.when] then
		Add(L["When: %s"]:format(WHEN[fish.when]))
	end
	if fish and fish.event and EVENTS[fish.event] then
		Add(L["Event: %s"]:format(EVENTS[fish.event]))
	end

	local spots = self:GetTopSpots(itemID, 5)
	if #spots > 0 then
		Heading(L["Your best spots"])
		for _, spot in ipairs(spots) do
			Add(L["%s: %d"]:format(spot.name, spot.count))
		end
	end

	local pools = 0
	for object, items in pairs(self.db.learned.pools) do
		if object ~= POOL_BOBBER and items[itemID] then
			pools = pools + items[itemID]
		end
	end
	if pools > 0 then
		table.insert(sections[1].lines, L["Caught from fishing pools: %d"]:format(pools))
	end
	if #sections[1].lines == 0 then
		table.remove(sections, 1)
	end
	return sections
end

