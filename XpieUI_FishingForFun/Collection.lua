-- The journal's Collection page: every fish as a grid of collection slots, waters down the left,
-- search and a filter on top, a card with the details on click.
--
-- Where it lives: a tab of its own on the game's Fishing window (ProfessionsFrame, the window the
-- Fishing journal opens in), next to Blizzard's "Journal" tab. Settings > Fishing Journal can put
-- it in a window of its own instead (settings.journal.standalone).
--
-- Blizzard pieces it uses (all checked against the 12.1.7 UI source, Gethe/wow-ui-source):
--   ProfessionsFrame (Blizzard_Professions, loaded on demand): a TabSystemOwner. AddNamedTab(name,
--     page) adds a tab and its page; SetTab(tabID) shows it and sizes the window to
--     page:GetDesiredPageWidth(). Pages fill the window (setAllPoints). UpdateTabs() runs on every
--     profession change; it's hooked (hooksecurefunc, nothing replaced) to show our tab only for
--     Fishing. GetProfessionInfo(): professionID / parentProfessionID (356 = Fishing).
--   The page reports the native Journal page's width (CraftingPage:GetDesiredPageWidth()), so the
--     window never resizes when switching tabs.
--   C_TradeSkillUI.OpenTradeSkill(skillLineID) / CloseTradeSkill() open and close the window
--     (the window shows and hides itself on the resulting events).
--   Collection slot art from the Toy Box (Blizzard_Collections templates, drawn here rather than
--     loading that addon): collections-itemborder-collected / -uncollected / -uncollected-innerglow,
--     collections-background-tile inside an InsetFrameTemplate.
--   List rows from the Settings category list: Options_List_Active / Options_List_Hover.
--   SearchBoxTemplate; WowStyle1FilterDropdownTemplate (DropdownButton) with SetupMenu and
--     rootDescription:CreateCheckbox(text, isSelected, setSelected), as the Toy Box filter does.
--   Scroll: WowScrollBoxList + MinimalScrollBar; CreateScrollBoxListGridView with SetElementSize
--     and SetStrideExtent (columns follow the width); CreateScrollBoxListLinearView for the list.
--
-- Uncaught fish stay a mystery: dark slot, "???", and search only finds fish you've caught.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local FISHING_SKILL_LINE = 356
local QUESTION_MARK_ICON = 134400 -- INV_Misc_QuestionMark
local STANDALONE_WIDTH, STANDALONE_HEIGHT = 942, 658 -- the Fishing window's own size
local LIST_WIDTH = 220
local LIST_ROW_HEIGHT = 24
local CELL_WIDTH, CELL_HEIGHT = 208, 62
local CELL_SPACING = 8
local CARD_WIDTH = 320
local HINT_COLOR = "|cff66bbff"
local GRAY = "|cff999999"
local MYSTERY = "???"

local state = { water = "all", showCaught = true, showMissing = true, search = "", card = nil }

---------------------------------------------------------------------------
-- Data (plain Lua; tests read these)
---------------------------------------------------------------------------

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

-- The zones a fish lives in: its pack's zones plus zones you've caught it in.
local function FishZones(itemID)
	local zones = {}
	local fish = FFF.fish[itemID]
	for mapID in pairs(fish and fish.zones or {}) do
		zones[mapID] = true
	end
	for mapID in pairs(FFF.db.learned.zones[itemID] or {}) do
		zones[FFF.GetZoneMapID(mapID)] = true
	end
	return zones
end

-- Every fish the collection shows: pack fish (not junk) and caught fish no pack knows yet.
local function AllFish()
	local list, seen = {}, {}
	for itemID, fish in pairs(FFF.fish) do
		if not fish.junk then
			list[#list + 1] = itemID
			seen[itemID] = true
		end
	end
	for itemID, entry in pairs(FFF.db.collection) do
		if not seen[itemID] and entry.count > 0 and FFF.IsFish(itemID) then
			list[#list + 1] = itemID
		end
	end
	return list
end

-- The Waters list: { id = "all" | mapID, name, caught, total }, "All waters" first, then by name.
function FFF:GetCollectionWaters()
	local all = { id = "all", name = L["All waters"], caught = 0, total = 0 }
	local byZone, waters = {}, {}
	for _, itemID in ipairs(AllFish()) do
		local caught = IsCaught(itemID)
		all.total = all.total + 1
		all.caught = all.caught + (caught and 1 or 0)
		for mapID in pairs(FishZones(itemID)) do
			local water = byZone[mapID]
			if not water then
				water = { id = mapID, name = self.GetMapName(mapID) or ("map %d"):format(mapID), caught = 0, total = 0 }
				byZone[mapID] = water
				waters[#waters + 1] = water
			end
			water.total = water.total + 1
			water.caught = water.caught + (caught and 1 or 0)
		end
	end
	table.sort(waters, function(a, b)
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.id < b.id
	end)
	table.insert(waters, 1, all)
	return waters
end

-- The grid: { item = itemID, caught = bool } for the chosen water and filters, by name.
-- Search matches caught fish only, so it never gives away a fish you haven't found.
function FFF:GetCollectionItems(water, showCaught, showMissing, search)
	search = search and search ~= "" and search:lower() or nil
	local items = {}
	for _, itemID in ipairs(AllFish()) do
		local caught = IsCaught(itemID)
		local keep = (caught and showCaught) or (not caught and showMissing)
		if keep and water and water ~= "all" then
			keep = FishZones(itemID)[water] == true
		end
		if keep and search then
			local name = caught and ItemName(itemID)
			keep = name and name:lower():find(search, 1, true) ~= nil or false
		end
		if keep then
			items[#items + 1] = { item = itemID, caught = caught }
		end
	end
	table.sort(items, function(a, b)
		local na, nb = ItemName(a.item) or "", ItemName(b.item) or ""
		if na ~= nb then
			return na < nb
		end
		return a.item < b.item
	end)
	return items
end

-- Tooltip lines for a fish you haven't caught (a caught fish shows its own item tooltip).
function FFF:GetMysteryTooltip(itemID)
	local lines = { L["Not caught yet"] }
	local zones = 0
	for _ in pairs(FishZones(itemID)) do
		zones = zones + 1
	end
	if zones == 1 then
		lines[#lines + 1] = L["Lives in 1 water."]
	elseif zones > 1 then
		lines[#lines + 1] = L["Lives in %d waters."]:format(zones)
	end
	lines[#lines + 1] = HINT_COLOR .. L["Click for its card"] .. "|r"
	return lines
end

-- The card for one fish: { title, icon, caught, lines }.
function FFF:GetCollectionCard(itemID)
	local caught = IsCaught(itemID)
	return {
		title = caught and (ItemName(itemID) or ("item:%d"):format(itemID)) or MYSTERY,
		icon = caught and C_Item.GetItemIconByID(itemID) or QUESTION_MARK_ICON,
		caught = caught,
		lines = self:GetJournalDetail(itemID),
	}
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

local page, card, listView, gridView, progressText, shownText, searchBox
local host = { kind = nil, frame = nil, tabID = nil, pending = false }

local function Refresh()
	if not (page and page:IsShown()) then
		return
	end
	local caught, total = FFF:GetJournalProgress()
	progressText:SetText(L["%d of %d fish caught"]:format(caught, total))

	local waters = FFF:GetCollectionWaters()
	local found = false
	for _, water in ipairs(waters) do
		found = found or water.id == state.water
	end
	if not found then
		state.water = "all"
	end
	listView:SetDataProvider(CreateDataProvider(waters), ScrollBoxConstants.RetainScrollPosition)

	local items = FFF:GetCollectionItems(state.water, state.showCaught, state.showMissing, state.search)
	gridView:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
	shownText:SetText(L["%d fish shown"]:format(#items))
end
FFF.RefreshJournal = Refresh

local function InitWater(row, water)
	if not row.Name then
		row.Background = row:CreateTexture(nil, "BACKGROUND")
		row.Background:SetAllPoints()
		row.Background:SetAtlas("Options_List_Active")
		row.Hover = row:CreateTexture(nil, "HIGHLIGHT")
		row.Hover:SetAllPoints()
		row.Hover:SetAtlas("Options_List_Hover")
		row.Name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.Name:SetPoint("LEFT", 10, 0)
		row.Name:SetJustifyH("LEFT")
		row.Count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.Count:SetPoint("RIGHT", -8, 0)
		row.Name:SetPoint("RIGHT", row.Count, "LEFT", -6, 0)
		row:SetScript("OnClick", function(self)
			state.water = self.waterID
			Refresh()
		end)
	end
	row.waterID = water.id
	local selected = water.id == state.water
	row.Background:SetShown(selected)
	row.Name:SetText(water.name)
	row.Name:SetFontObject(selected and "GameFontNormal" or "GameFontHighlight")
	row.Count:SetText(("%d/%d"):format(water.caught, water.total))
end

local ShowCard -- defined with the card, below

local function CellOnEnter(cell)
	GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
	if cell.caught then
		GameTooltip:SetItemByID(cell.itemID)
		GameTooltip:AddLine(L["Click for its card"], 0.4, 0.73, 1)
	else
		local lines = FFF:GetMysteryTooltip(cell.itemID)
		GameTooltip:SetText(lines[1], 1, 1, 1)
		for i = 2, #lines do
			GameTooltip:AddLine(lines[i], 1, 1, 1)
		end
	end
	GameTooltip:Show()
end

local function InitCell(cell, data)
	if not cell.Icon then
		cell.Icon = cell:CreateTexture(nil, "ARTWORK")
		cell.Icon:SetSize(42, 42)
		cell.Icon:SetPoint("LEFT", 11, 0)
		cell.Border = cell:CreateTexture(nil, "OVERLAY")
		cell.Border:SetPoint("CENTER", cell.Icon)
		cell.Glow = cell:CreateTexture(nil, "OVERLAY", nil, 1)
		cell.Glow:SetAtlas("collections-itemborder-uncollected-innerglow", true)
		cell.Glow:SetPoint("CENTER", cell.Icon)
		cell.Glow:SetAlpha(0.18)
		cell.Highlight = cell:CreateTexture(nil, "HIGHLIGHT")
		cell.Highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
		cell.Highlight:SetBlendMode("ADD")
		cell.Highlight:SetAllPoints(cell.Icon)
		cell.Selected = cell:CreateTexture(nil, "OVERLAY", nil, 2)
		cell.Selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		cell.Selected:SetBlendMode("ADD")
		cell.Selected:SetAllPoints(cell.Icon)
		cell.Name = cell:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		cell.Name:SetPoint("TOPLEFT", cell.Icon, "TOPRIGHT", 12, 0)
		cell.Name:SetPoint("RIGHT", -4, 0)
		cell.Name:SetJustifyH("LEFT")
		cell.Name:SetMaxLines(2)
		cell.Sub = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		cell.Sub:SetPoint("BOTTOMLEFT", cell.Icon, "BOTTOMRIGHT", 12, 0)
		cell.Sub:SetPoint("RIGHT", -4, 0)
		cell.Sub:SetJustifyH("LEFT")
		cell:SetScript("OnEnter", CellOnEnter)
		cell:SetScript("OnLeave", GameTooltip_Hide)
		cell:SetScript("OnClick", function(self)
			ShowCard(self.itemID)
		end)
	end
	local itemID = data.item
	cell.itemID, cell.caught = itemID, data.caught
	cell.Icon:SetTexture(C_Item.GetItemIconByID(itemID))
	cell.Selected:SetShown(state.card == itemID)
	if data.caught then
		cell.Icon:SetDesaturated(false)
		cell.Icon:SetAlpha(1)
		cell.Border:SetAtlas("collections-itemborder-collected")
		cell.Border:SetSize(56, 56)
		cell.Glow:Hide()
		cell.Name:SetText(ItemName(itemID) or "")
		cell.Name:SetFontObject("GameFontNormal")
		local record = FFF.db.records[itemID]
		local entry = FFF.db.collection[itemID]
		cell.Sub:SetText(record and record.best and L["Best %s"]:format(FFF.FormatWeight(record.best.w))
			or L["Caught %d"]:format(entry.count))
	else
		cell.Icon:SetDesaturated(true)
		cell.Icon:SetAlpha(0.18)
		cell.Border:SetAtlas("collections-itemborder-uncollected")
		cell.Border:SetSize(50, 50)
		cell.Glow:Show()
		cell.Name:SetText(MYSTERY)
		cell.Name:SetFontObject("GameFontDisable")
		cell.Sub:SetText("")
	end
end

-- An inset with the Toy Box's tiled background.
local function CollectionsInset(parent)
	local inset = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	local tile = inset:CreateTexture(nil, "BACKGROUND", nil, 1)
	tile:SetAtlas("collections-background-tile", true)
	tile:SetHorizTile(true)
	tile:SetVertTile(true)
	tile:SetPoint("TOPLEFT", 3, -3)
	tile:SetPoint("BOTTOMRIGHT", -3, 3)
	return inset
end

local function SetupFilter(dropdown)
	dropdown:SetupMenu(function(_, rootDescription)
		rootDescription:CreateCheckbox(L["Caught"], function() return state.showCaught end, function()
			state.showCaught = not state.showCaught
			Refresh()
		end)
		rootDescription:CreateCheckbox(L["Not caught yet"], function() return state.showMissing end, function()
			state.showMissing = not state.showMissing
			Refresh()
		end)
	end)
	if dropdown.SetIsDefaultCallback then
		dropdown:SetIsDefaultCallback(function() return state.showCaught and state.showMissing end)
		dropdown:SetDefaultCallback(function()
			state.showCaught, state.showMissing = true, true
			Refresh()
		end)
	end
end

-- The page fills its host (setAllPoints); content starts under the host's title bar.
local function CreatePage(parent)
	page = CreateFrame("Frame", "XpieFFF_CollectionPage", parent)
	page:SetAllPoints(parent)
	page:Hide()

	progressText = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	progressText:SetPoint("TOPLEFT", 20, -36)

	local filter = CreateFrame("DropdownButton", nil, page, "WowStyle1FilterDropdownTemplate")
	filter:SetPoint("TOPRIGHT", -12, -30)
	filter:SetWidth(90)
	SetupFilter(filter)

	searchBox = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
	searchBox:SetSize(180, 20)
	searchBox:SetAutoFocus(false)
	searchBox:SetPoint("RIGHT", filter, "LEFT", -10, 0)
	-- The template has its own OnTextChanged (clear button, instructions): hook, don't replace.
	searchBox:HookScript("OnTextChanged", function(box)
		state.search = box:GetText() or ""
		Refresh()
	end)

	local list = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
	list:SetPoint("TOPLEFT", 8, -60)
	list:SetPoint("BOTTOMLEFT", 8, 8)
	list:SetWidth(LIST_WIDTH)
	local listBox = CreateFrame("Frame", nil, list, "WowScrollBoxList")
	listBox:SetPoint("TOPLEFT", 4, -4)
	listBox:SetPoint("BOTTOMRIGHT", -16, 4)
	local listBar = CreateFrame("EventFrame", nil, list, "MinimalScrollBar")
	listBar:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 2, 0)
	listBar:SetPoint("BOTTOMLEFT", listBox, "BOTTOMRIGHT", 2, 0)
	listBar:SetHideIfUnscrollable(true)
	listView = CreateScrollBoxListLinearView()
	listView:SetElementExtent(LIST_ROW_HEIGHT)
	listView:SetElementInitializer("Button", InitWater)
	ScrollUtil.InitScrollBoxListWithScrollBar(listBox, listBar, listView)

	local grid = CollectionsInset(page)
	grid:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
	grid:SetPoint("BOTTOMRIGHT", -8, 8)
	local gridBox = CreateFrame("Frame", nil, grid, "WowScrollBoxList")
	gridBox:SetPoint("TOPLEFT", 10, -10)
	gridBox:SetPoint("BOTTOMRIGHT", -20, 24)
	local gridBar = CreateFrame("EventFrame", nil, grid, "MinimalScrollBar")
	gridBar:SetPoint("TOPLEFT", gridBox, "TOPRIGHT", 4, 0)
	gridBar:SetPoint("BOTTOMLEFT", gridBox, "BOTTOMRIGHT", 4, 0)
	gridBar:SetHideIfUnscrollable(true)
	gridView = CreateScrollBoxListGridView(1, 0, 0, 0, 0, CELL_SPACING, CELL_SPACING)
	gridView:SetElementSize(CELL_WIDTH, CELL_HEIGHT)
	gridView:SetStrideExtent(CELL_WIDTH)
	gridView:SetElementInitializer("Button", InitCell)
	ScrollUtil.InitScrollBoxListWithScrollBar(gridBox, gridBar, gridView)

	shownText = grid:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	shownText:SetPoint("BOTTOMRIGHT", -12, 8)

	page:SetScript("OnShow", Refresh)
	page:SetScript("OnHide", function()
		if card then
			card:Hide()
		end
	end)
	return page
end

---------------------------------------------------------------------------
-- Card
---------------------------------------------------------------------------

local function CreateCard()
	card = CreateFrame("Frame", "XpieFFF_FishCard", UIParent, "ButtonFrameTemplate")
	card:SetSize(CARD_WIDTH, 420)
	card:SetFrameStrata("HIGH")
	card:SetToplevel(true)
	ButtonFrameTemplate_HideButtonBar(card)
	table.insert(UISpecialFrames, "XpieFFF_FishCard")

	card.Status = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	card.Status:SetPoint("TOPLEFT", 70, -34)
	card.Status:SetPoint("RIGHT", -10, 0)
	card.Status:SetJustifyH("LEFT")

	card.Text = card.Inset:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	card.Text:SetPoint("TOPLEFT", 10, -10)
	card.Text:SetPoint("RIGHT", -10, 0)
	card.Text:SetJustifyH("LEFT")
	card.Text:SetJustifyV("TOP")
	card.Text:SetSpacing(3)
	card:SetScript("OnHide", function()
		state.card = nil
		Refresh()
	end)
end

function ShowCard(itemID)
	if not card then
		CreateCard()
	end
	state.card = itemID
	local info = FFF:GetCollectionCard(itemID)
	card:SetTitle(info.title)
	card:SetPortraitToAsset(info.icon)
	card.Status:SetText(info.caught and "" or (GRAY .. L["Not caught yet. Land one to turn this card over."] .. "|r"))
	-- GetJournalDetail starts with "Caught N times" or "Not caught yet"; the status line covers the latter.
	local lines = info.lines
	if not info.caught then
		lines = { unpack(lines, 2) }
	end
	card.Text:SetText(table.concat(lines, "\n"))
	card:ClearAllPoints()
	card:SetPoint("TOPLEFT", host.frame or page, "TOPRIGHT", 4, 0)
	card:SetHeight((host.frame or page):GetHeight())
	card:Show()
	Refresh()
end
FFF.ShowFishCard = ShowCard

---------------------------------------------------------------------------
-- Hosts: a tab on the Fishing window, or a window of its own
---------------------------------------------------------------------------

local function IsFishingShown(professionsFrame)
	local info = professionsFrame.GetProfessionInfo and professionsFrame:GetProfessionInfo()
	return info ~= nil and (info.professionID == FISHING_SKILL_LINE or info.parentProfessionID == FISHING_SKILL_LINE)
end

-- After each UpdateTabs: our tab only for Fishing, and open it if the journal key asked for it.
local function AfterUpdateTabs(professionsFrame)
	if host.kind ~= "tab" or not (professionsFrame.TabSystem and professionsFrame:IsVisible()) then
		return
	end
	if not IsFishingShown(professionsFrame) then
		professionsFrame.TabSystem:SetTabShown(host.tabID, false)
		professionsFrame.TabSystem:Layout()
		if professionsFrame:GetTab() == host.tabID then
			professionsFrame:SetTab(professionsFrame.recipesTabID)
		end
		return
	end
	if host.pending then
		host.pending = false
		professionsFrame:SetTab(host.tabID)
	end
end

local function AttachToFishingWindow()
	if host.kind or not (ProfessionsFrame and ProfessionsFrame.AddNamedTab and ProfessionsFrame.CraftingPage) then
		return
	end
	CreatePage(ProfessionsFrame)
	page:SetFrameLevel(ProfessionsFrame.CraftingPage:GetFrameLevel())
	-- Same width as the native Journal page: switching tabs never resizes the window.
	function page:GetDesiredPageWidth()
		return ProfessionsFrame.CraftingPage:GetDesiredPageWidth()
	end
	host.kind, host.frame = "tab", ProfessionsFrame
	host.tabID = ProfessionsFrame:AddNamedTab(L["Collection"], page)
	hooksecurefunc(ProfessionsFrame, "UpdateTabs", AfterUpdateTabs)
	if ProfessionsFrame:IsVisible() then
		ProfessionsFrame:UpdateTabs()
	end
end

local function SavePosition(window)
	local point, _, relativePoint, x, y = window:GetPoint(1)
	local pos = FFF.db.settings.journal
	pos.point, pos.relativePoint, pos.x, pos.y = point, relativePoint, x, y
end

local function CreateStandalone()
	local window = CreateFrame("Frame", "XpieFFF_JournalFrame", UIParent, "ButtonFrameTemplate")
	window:SetSize(STANDALONE_WIDTH, STANDALONE_HEIGHT)
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		SavePosition(f)
	end)
	ButtonFrameTemplate_HideButtonBar(window)
	window.Inset:Hide()
	window:SetTitle(L["Fishing Journal"])
	window:SetPortraitToAsset(FFF.FISHING_ICON or 4620674)
	table.insert(UISpecialFrames, "XpieFFF_JournalFrame")
	CreatePage(window)
	page:Show()
	local pos = FFF.db.settings.journal
	window:ClearAllPoints()
	if pos.point then
		window:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
	else
		window:SetPoint("CENTER")
	end
	window:Hide()
	host.kind, host.frame = "window", window
end

local function UseStandalone()
	return FFF.db.settings.journal.standalone == true
end

local function EnsureHost()
	if host.kind then
		return
	end
	if UseStandalone() then
		CreateStandalone()
	else
		AttachToFishingWindow()
	end
end

function FFF:IsJournalShown()
	return page ~= nil and page:IsVisible() == true
end

function FFF:ShowJournal(itemID)
	EnsureHost()
	if host.kind == "window" then
		host.frame:Show()
		Refresh()
	elseif host.kind == "tab" and ProfessionsFrame:IsShown() and IsFishingShown(ProfessionsFrame) then
		ProfessionsFrame:SetTab(host.tabID)
	else
		-- Open the Fishing window; the tab opens when it's ready (AfterUpdateTabs). The window
		-- code may not be loaded yet: it attaches on ADDON_LOADED.
		host.pending = true
		if not C_TradeSkillUI.OpenTradeSkill(FISHING_SKILL_LINE) then
			host.pending = false
			self:Print(L["The Fishing window didn't open. Do you know Fishing?"])
		end
	end
	if itemID then
		ShowCard(itemID)
	end
end

function FFF:HideJournal()
	if host.kind == "window" then
		host.frame:Hide()
	elseif host.kind == "tab" and ProfessionsFrame:IsShown() then
		C_TradeSkillUI.CloseTradeSkill()
	end
end

function FFF:ToggleJournal()
	if self:IsJournalShown() then
		self:HideJournal()
	else
		self:ShowJournal()
	end
end

FFF:On("DB_READY", function()
	if not UseStandalone() and C_AddOns.IsAddOnLoaded("Blizzard_Professions") then
		AttachToFishingWindow()
	end
end)

FFF:On("ADDON_LOADED", function(self, name)
	if name == "Blizzard_Professions" and self.db and not UseStandalone() then
		AttachToFishingWindow()
		if host.pending and ProfessionsFrame:IsVisible() then
			AfterUpdateTabs(ProfessionsFrame)
		end
	end
end)

-- New catches and item names arriving from the server refresh an open page. Opening it requests
-- many names at once, so refreshes wait a moment and run once per burst.
local refreshQueued = false
local function QueueRefresh()
	if refreshQueued or not (page and page:IsShown()) then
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
