-- The journal: every fish by data pack, caught or not, with where to find it and your
-- records. Placeholder look in the same style as the session log; final styling is Jeremy's.
--
-- The data side (GetJournalEntries, GetJournalDetail) is plain Lua so tests can read it.
-- The window is built the first time it's opened.
--
-- Scroll list: WowScrollBoxList + MinimalScrollBar + CreateScrollBoxListLinearView, with
-- SetElementInitializer(frameTemplateOrFrameType, fn) (Blizzard_SharedXML/Shared/Scroll,
-- 12.1.7). Rows are recycled, so the initializer sets every field each time.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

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

local function ItemName(itemID)
	local name = C_Item.GetItemNameByID(itemID)
	if not name then
		C_Item.RequestLoadItemDataByID(itemID)
	end
	return name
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
		local name = FFF.GetMapName(mapID) or ("map %d"):format(mapID)
		names[#names + 1] = mark and mark[mapID] and (name .. " |cff33ff33*|r") or name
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

-- Detail text for one fish, as an array of lines.
function FFF:GetJournalDetail(itemID)
	local fish = self.fish[itemID]
	local entry = self.db.collection[itemID]
	local record = self.db.records[itemID]
	local lines = {}
	local function Add(text)
		lines[#lines + 1] = text
	end
	local function Heading(text)
		if #lines > 0 then
			Add(" ")
		end
		Add("|cffffd100" .. text .. "|r")
	end

	if entry and entry.count > 0 then
		Add(L["Caught %d times. First caught %s."]:format(entry.count, self.FormatDate(entry.first)))
	else
		Add("|cff999999" .. L["Not caught yet."] .. "|r")
	end

	local min, max = self.GetWeightRange(itemID)
	if min then
		Add(L["Weight range: %s to %s"]:format(self.FormatWeight(min), self.FormatWeight(max)))
	end

	if record and record.best then
		local best = record.best
		Heading(L["Personal best"])
		local place = self.GetMapName(best.map)
		Add(place and L["%s in %s on %s"]:format(self.FormatWeight(best.w), place, self.FormatDate(best.t))
			or L["%s on %s"]:format(self.FormatWeight(best.w), self.FormatDate(best.t)))
		if best.char then
			Add("|cff999999" .. L["Caught by %s"]:format(best.char) .. "|r")
		end
		local zones = {}
		for mapID, zoneBest in pairs(record.zones) do
			zones[#zones + 1] = { name = self.GetMapName(mapID) or ("map %d"):format(mapID), w = zoneBest.w }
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
		learned[self.GetZoneMapID(mapID)] = true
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
		Add("|cff999999" .. L["Unknown. Your catches will fill this in."] .. "|r")
	end
	if next(learned) and next(seeded) then
		Add("|cff999999" .. L["|cff33ff33*|r you've caught it here"] .. "|r")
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
			Add(("%s  |cff999999%d|r"):format(spot.name, spot.count))
		end
	end

	local pools = 0
	for object, items in pairs(self.db.learned.pools) do
		if object ~= POOL_BOBBER and items[itemID] then
			pools = pools + items[itemID]
		end
	end
	if pools > 0 then
		Add(L["Caught from fishing pools: %d"]:format(pools))
	end
	return lines
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local WIDTH, HEIGHT = 680, 460
local PADDING = 10
local LIST_WIDTH = 260
local ROW_HEIGHT = 22

local frame, scrollView, detailIcon, detailName, detailText, progressText, filterButton
local state = { filter = "all", search = "", selected = nil }

local function Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	local caught, total = FFF:GetJournalProgress()
	progressText:SetText(L["%d of %d fish caught"]:format(caught, total))
	filterButton:SetText(FILTER_LABELS[state.filter])

	local rows = {}
	for _, group in ipairs(FFF:GetJournalEntries(state.filter, state.search)) do
		rows[#rows + 1] = { header = true, text = ("%s  |cff999999%d / %d|r"):format(group.name, group.caught, group.total) }
		for _, itemID in ipairs(group.items) do
			rows[#rows + 1] = { item = itemID }
		end
	end
	scrollView:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)

	local itemID = state.selected
	if itemID then
		detailIcon:SetTexture(C_Item.GetItemIconByID(itemID))
		detailIcon:Show()
		detailName:SetText(ItemName(itemID) or ("item:%d"):format(itemID))
		detailText:SetText(table.concat(FFF:GetJournalDetail(itemID), "\n"))
	else
		detailIcon:Hide()
		detailName:SetText("")
		detailText:SetText(table.concat(FFF:GetJournalOverview(), "\n"))
	end
end
FFF.RefreshJournal = Refresh

local function InitRow(row, data)
	if not row.text then
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(ROW_HEIGHT - 4, ROW_HEIGHT - 4)
		row.icon:SetPoint("LEFT", 2, 0)
		row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.text:SetJustifyH("LEFT")
		row.text:SetPoint("RIGHT", -4, 0)
		row.selected = row:CreateTexture(nil, "BACKGROUND")
		row.selected:SetAllPoints()
		row.selected:SetColorTexture(0.2, 0.6, 0.8, 0.25)
		row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
		row.highlight:SetAllPoints()
		row.highlight:SetColorTexture(1, 1, 1, 0.08)
		row:SetScript("OnClick", function(self)
			if self.itemID then
				state.selected = self.itemID
				Refresh()
			end
		end)
	end
	row.itemID = data.item
	row.selected:SetShown(data.item ~= nil and data.item == state.selected)
	row.text:ClearAllPoints()
	row.text:SetPoint("RIGHT", -4, 0)
	if data.header then
		row.icon:Hide()
		row.text:SetPoint("LEFT", 2, 0)
		row.text:SetText("|cffffd100" .. data.text .. "|r")
		row.highlight:SetShown(false)
		return
	end
	local itemID = data.item
	row.icon:SetTexture(C_Item.GetItemIconByID(itemID))
	row.icon:Show()
	row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	local name = ItemName(itemID) or ("item:%d"):format(itemID)
	local entry = FFF.db.collection[itemID]
	if entry and entry.count > 0 then
		row.icon:SetDesaturated(false)
		row.text:SetText(("%s  |cff999999%d|r"):format(name, entry.count))
	else
		row.icon:SetDesaturated(true)
		row.text:SetText("|cff808080" .. name .. "|r")
	end
	row.highlight:SetShown(true)
end

local function SavePosition()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	local pos = FFF.db.settings.journal
	pos.point, pos.relativePoint, pos.x, pos.y = point, relativePoint, x, y
end

local function Create()
	frame = CreateFrame("Frame", "XpieFFF_JournalFrame", UIParent, "BackdropTemplate")
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		SavePosition()
	end)
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	frame:SetBackdropColor(0, 0, 0, 0.85)
	frame:SetBackdropBorderColor(0.2, 0.6, 0.8, 0.8)
	-- Escape closes it, like Blizzard's own panels.
	table.insert(UISpecialFrames, "XpieFFF_JournalFrame")

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", PADDING, -PADDING)
	title:SetText(L["Journal"])

	progressText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	progressText:SetPoint("LEFT", title, "RIGHT", 12, 0)

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)

	local search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
	search:SetSize(150, 20)
	search:SetAutoFocus(false)
	search:SetPoint("TOPLEFT", PADDING + 6, -40)
	-- The template has its own OnTextChanged (clear button, instructions): hook, don't replace.
	search:HookScript("OnTextChanged", function(box)
		state.search = box:GetText() or ""
		Refresh()
	end)

	filterButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	filterButton:SetSize(LIST_WIDTH - 160, 22)
	filterButton:SetPoint("LEFT", search, "RIGHT", 6, 0)
	filterButton:SetScript("OnClick", function()
		local filters = FFF.JOURNAL_FILTERS
		for i, f in ipairs(filters) do
			if f == state.filter then
				state.filter = filters[i % #filters + 1]
				break
			end
		end
		Refresh()
	end)

	local scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
	scrollBox:SetPoint("TOPLEFT", PADDING, -68)
	scrollBox:SetPoint("BOTTOMLEFT", PADDING, PADDING)
	scrollBox:SetWidth(LIST_WIDTH)
	local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)
	scrollBar:SetHideIfUnscrollable(true)

	scrollView = CreateScrollBoxListLinearView()
	scrollView:SetElementExtent(ROW_HEIGHT)
	scrollView:SetElementInitializer("Button", InitRow)
	ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, scrollView)

	-- Detail panel
	local detail = CreateFrame("Frame", nil, frame)
	detail:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 24, 0)
	detail:SetPoint("BOTTOMRIGHT", -PADDING, PADDING)

	detailIcon = detail:CreateTexture(nil, "ARTWORK")
	detailIcon:SetSize(36, 36)
	detailIcon:SetPoint("TOPLEFT")

	detailName = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	detailName:SetPoint("LEFT", detailIcon, "RIGHT", 8, 0)
	detailName:SetPoint("RIGHT")
	detailName:SetJustifyH("LEFT")

	detailText = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	detailText:SetPoint("TOPLEFT", detailIcon, "BOTTOMLEFT", 0, -10)
	detailText:SetPoint("RIGHT")
	detailText:SetJustifyH("LEFT")
	detailText:SetJustifyV("TOP")
	detailText:SetSpacing(2)

	frame:SetScript("OnShow", Refresh)

	local pos = FFF.db.settings.journal
	frame:ClearAllPoints()
	if pos.point then
		frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
	else
		frame:SetPoint("CENTER")
	end
	frame:Hide()
end

function FFF:ShowJournal(itemID)
	if not frame then
		Create()
	end
	if itemID then
		state.selected = itemID
	end
	frame:Show()
	Refresh()
end

function FFF:HideJournal()
	if frame then
		frame:Hide()
	end
end

function FFF:ToggleJournal()
	if frame and frame:IsShown() then
		self:HideJournal()
	else
		self:ShowJournal()
	end
end

-- New catches and item names arriving from the server refresh an open journal. Opening it
-- requests many names at once, so refreshes wait a moment and run once per burst.
local refreshQueued = false
local function QueueRefresh()
	if refreshQueued or not (frame and frame:IsShown()) then
		return
	end
	refreshQueued = true
	C_Timer.After(0.2, function()
		refreshQueued = false
		Refresh()
	end)
end
FFF:On("CATCH", QueueRefresh)
FFF:On("ITEM_INFO_RECEIVED", QueueRefresh)
