-- The Trophies page (docs/Trophies-Page-Handoff.md, Jeremy's design): the Collection page's fourth category.
-- Drawn like the game's achievement window (XpieUI: Core AchievementStyle): a sidebar of Legendary trophies
-- (each species' best Legendary, newest first) and a main panel with your Fishing Rank (XP into this rank)
-- and every title, earned or not (Ranks.lua).
--
-- Data functions are plain Lua (the tests read them); FFF.CreateTrophiesView builds the page's panels.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local AchievementStyle = XpieUI:Lib("AchievementStyle", 1)
local Format = XpieUI:Lib("Format", 1)
local Map = XpieUI:Lib("Map", 1)
local ItemCache = XpieUI:Lib("ItemCache", 1)
local L = ns.L

-- Icons from the game's own fishing achievements (references/wago/Achievement.csv IconFileID): The Lurker
-- Above, Master Angler of Azeroth, Accomplished Angler.
local CAPSTONE_ICONS = { leviathan = 132107, talltales = 133892, unsinkable = 4620674 }
FFF.TROPHIES_ICON = 311945 -- the 7th Place Fishing Trophy's icon (item 67408), for the category button
local LIST_WIDTH, PANEL_GAP, TOP, SIDE = 274, 5, -72, 5
local ROW_HEIGHT, ROW_GAP = 60, 4

local function ItemName(itemID)
	return ItemCache:Name(itemID) or C_Item.GetItemNameByID(itemID) or ("item:%d"):format(itemID)
end

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------

-- The Fishing Rank panel: { name, value, max, text, line, top } with the XP counted from this rank's start
-- (Jeremy: the bar starts near empty after each rank-up).
local GATE_LINES = { cited = L["%d species cited (%d)"], epic = L["%d at Epic (%d)"], legendary = L["%d Legendary (%d)"] }
function FFF:GetRankPageInfo(progress)
	progress = progress or self:GetRankProgress()
	local name = self:GetRankName(progress.rank) or L["No rank yet"]
	if not progress.next then
		return { name = name, value = 1, max = 1, text = L["%s XP"]:format(Format.Number(progress.xp)),
			line = L["Highest rank reached"], top = true }
	end
	local current = self.RANK_TUNING.ranks[progress.rank]
	local base = current and current.xp or 0
	local span = math.max(1, progress.xpNeed - base)
	local into = math.max(0, math.min(progress.xp - base, span))
	local parts = { L["Next: %s"]:format(self:GetRankName(progress.next)) }
	for _, gate in ipairs(progress.gates) do
		parts[#parts + 1] = GATE_LINES[gate.key]:format(gate.need, gate.have)
	end
	return { name = name, value = into, max = span, text = L["%s / %s XP"]:format(Format.Number(into), Format.Number(span)),
		line = table.concat(parts, " · ") }
end

-- Every title: { key, name, description, icon, item, earned, date, have, need, pct }, earned first (newest
-- first), then the rest by percent complete (highest first), then by name.
function FFF:GetTitleRows(stats)
	stats = stats or self:GetAnglerStats()
	local stamped = self.db.angler and self.db.angler.titles or {}
	local rows = {}
	local function Add(row)
		row.date = stamped[row.key]
		row.earned = row.date ~= nil or row.have >= row.need
		row.pct = math.min(1, row.have / math.max(1, row.need))
		rows[#rows + 1] = row
	end
	Add({ key = "leviathan", name = L["Leviathan Hunter"], description = L["Catch your first Legendary specimen."],
		icon = CAPSTONE_ICONS.leviathan, have = math.min(stats.legendary, 1), need = 1 })
	local waters = self.TITLE_TUNING.tallTalesWaters
	Add({ key = "talltales", name = L["Teller of Tall Tales"], description = L["Catch Legendaries in %d different waters."]:format(waters),
		icon = CAPSTONE_ICONS.talltales, have = math.min(stats.waters, waters), need = waters })
	-- the Unsinkable: the installed pack closest to complete.
	local best
	for _, packId in ipairs(self.packOrder) do
		local total, have = 0, 0
		for itemID, fish in pairs(self.fish) do
			if fish.packId == packId and self.CanBeLegendary(itemID) then
				total = total + 1
				local rec = self.db.records[itemID]
				if rec and rec.specimens and rec.specimens[FFF.LEGENDARY] then
					have = have + 1
				end
			end
		end
		if total > 0 and (not best or have / total > best.have / best.need) then
			best = { have = have, need = total, pack = self.packs[packId].name }
		end
	end
	if best then
		Add({ key = "unsinkable", name = L["the Unsinkable"], description = L["Catch a Legendary of every fish from %s."]:format(best.pack),
			icon = CAPSTONE_ICONS.unsinkable, have = best.have, need = best.need })
	end
	local citations = self.TITLE_TUNING.specialistCitations
	for itemID, fish in pairs(self.fish) do
		if not fish.junk then
			local rec = self.db.records[itemID]
			Add({ key = "specialist:" .. itemID, name = self:GetSpecialistName(itemID) or ItemName(itemID),
				description = L["Earn %d citations for %s."]:format(citations, ItemName(itemID)),
				icon = C_Item.GetItemIconByID(itemID), item = itemID,
				have = math.min(rec and rec.cites or 0, citations), need = citations })
		end
	end
	table.sort(rows, function(a, b)
		if a.earned ~= b.earned then
			return a.earned
		end
		if a.earned and (a.date or 0) ~= (b.date or 0) then
			return (a.date or 0) > (b.date or 0)
		end
		if not a.earned and a.pct ~= b.pct then
			return a.pct > b.pct
		end
		return a.name < b.name
	end)
	return rows
end

-- Legendary trophies: each species' best (heaviest) Legendary, newest first. { item, name, weight, zone,
-- subzone, t, count } (count: Legendaries of that species caught, for "Best of N").
function FFF:GetTrophies()
	local list = {}
	for itemID, rec in pairs(self.db.records) do
		local s = rec.specimens and rec.specimens[FFF.LEGENDARY]
		if s then
			local count = 0
			for _, n in pairs(rec.legends or {}) do
				count = count + n
			end
			list[#list + 1] = { item = itemID, name = ItemName(itemID), weight = s.w, t = s.t, count = math.max(count, 1),
				zone = s.zone or (s.map and Map.GetMapName(s.map)) or L["Unknown"], subzone = s.sub }
		end
	end
	table.sort(list, function(a, b)
		if (a.t or 0) ~= (b.t or 0) then
			return (a.t or 0) > (b.t or 0)
		end
		return a.item < b.item
	end)
	return list
end

---------------------------------------------------------------------------
-- View
---------------------------------------------------------------------------

local function TitleOnEnter(row)
	local data = row.data
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(data.name, 1, 1, 1)
	GameTooltip:AddLine(data.description, 1, 0.82, 0, true)
	if data.item then
		local rec = FFF.db.records[data.item]
		GameTooltip:AddLine(L["Citations: %d"]:format(rec and rec.cites or 0), 1, 1, 1)
		if rec and rec.tier then
			GameTooltip:AddLine(L["Best specimen: %s"]:format(FFF.ColorByTier(rec.tier, FFF.GetTierName(rec.tier))), 1, 1, 1)
		end
	end
	GameTooltip:Show()
end

local function TrophyOnEnter(row)
	local data = row.data
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(data.name, 1, 1, 1)
	GameTooltip:AddLine(FFF.ColorByTier(FFF.LEGENDARY, L["Legendary specimen"]))
	GameTooltip:AddLine(FFF.ColorByTier(FFF.LEGENDARY, FFF.FormatWeight(data.weight)))
	GameTooltip:AddLine(data.subzone and ("%s, %s"):format(data.subzone, data.zone) or data.zone, 1, 1, 1)
	if data.t then
		GameTooltip:AddLine(Format.Date(data.t), 1, 1, 1)
	end
	if data.count > 1 then
		GameTooltip:AddLine(L["Best of %d"]:format(data.count), 1, 0.82, 0)
	end
	GameTooltip:Show()
end

local function RowFrame(frame)
	if not rawget(frame, "row") then
		frame:SetHeight(ROW_HEIGHT)
		frame.row = AchievementStyle:CreateRow(frame, ROW_HEIGHT)
		frame.row:SetAllPoints()
		frame.row:SetScript("OnLeave", GameTooltip_Hide)
	end
	return frame.row
end

local function InitTitle(frame, data)
	local row = RowFrame(frame)
	row.data = data
	row.Icon:SetTexture(data.icon)
	row.Name:SetText(data.name)
	row.Description:SetText(data.description)
	row.Date:SetText(data.earned and data.date and Format.Date(data.date) or "")
	if data.earned then
		row:SetProgress(nil)
	else
		row:SetProgress(data.have, data.need)
	end
	row:SetEarned(data.earned)
	row:SetScript("OnEnter", TitleOnEnter)
end

local function InitTrophy(frame, data)
	local row = RowFrame(frame)
	if not rawget(row, "trophy") then
		-- The badge: the points shield with the weight in it, the date under it.
		row.trophy = true
		row:SetShieldAtlas("ui-achievement-shield-1", 50, 44)
		row.Shield:ClearAllPoints()
		row.Shield:SetPoint("TOPRIGHT", -6, -2)
		row.Date:ClearAllPoints()
		row.Date:SetPoint("TOP", row.Shield, "BOTTOM", 0, 1)
		local orange = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[FFF.LEGENDARY]
		if orange and orange.r then
			row.ShieldText:SetTextColor(orange.r, orange.g, orange.b)
			row.ShieldSubText:SetTextColor(orange.r, orange.g, orange.b)
		end
	end
	row.data = data
	row.Icon:SetTexture(C_Item.GetItemIconByID(data.item))
	row.Name:SetText(data.name)
	row.Description:SetText(data.zone)
	row.ShieldText:SetText(("%.2f"):format(data.weight))
	row.ShieldSubText:SetText(L["lb"])
	row.Date:SetText(data.t and Format.Date(data.t) or "")
	row:SetProgress(nil)
	row:SetEarned(true)
	row:SetScript("OnEnter", TrophyOnEnter)
end

local function CreateList(parent, init)
	local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
	local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
	bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
	bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
	local view = CreateScrollBoxListLinearView(0, 0, 0, 0, ROW_GAP)
	view:SetElementInitializer("Frame", init)
	view:SetElementExtent(ROW_HEIGHT)
	ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
	return { box = box, bar = bar, view = view }
end

-- The page's two panels, in the space the waters list and the grid use. view:Refresh() fills them.
function FFF.CreateTrophiesView(page)
	local view = CreateFrame("Frame", "XpieFFF_TrophiesView", page)
	view:SetAllPoints()
	view:Hide()

	-- Sidebar: Legendary Trophies.
	local side = AchievementStyle:CreatePanel(view)
	side:SetPoint("TOPLEFT", SIDE, TOP)
	side:SetPoint("BOTTOMLEFT", SIDE, SIDE)
	side:SetWidth(LIST_WIDTH)
	local sideHeader = AchievementStyle:CreateHeader(side.Content, L["Legendary Trophies"])
	sideHeader:SetPoint("TOPLEFT", 4, -4)
	sideHeader:SetPoint("TOPRIGHT", -4, -4)
	view.trophies = CreateList(side.Content, InitTrophy)
	view.trophies.box:SetPoint("TOPLEFT", sideHeader, "BOTTOMLEFT", 0, -8)
	view.trophies.box:SetPoint("BOTTOMRIGHT", side.Content, "BOTTOMRIGHT", -14, 4)
	local empty = CreateFrame("Frame", nil, side.Content)
	empty:SetPoint("TOPLEFT", sideHeader, "BOTTOMLEFT", 0, -8)
	empty:SetPoint("BOTTOMRIGHT", -4, 4)
	local emptyShield = empty:CreateTexture(nil, "ARTWORK")
	emptyShield:SetAtlas("ui-achievement-shield-nopoints-desaturated")
	emptyShield:SetSize(60, 56)
	emptyShield:SetPoint("CENTER", 0, 40)
	local emptyTitle = empty:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	emptyTitle:SetPoint("TOP", emptyShield, "BOTTOM", 0, -8)
	emptyTitle:SetText(L["No Legendary trophies yet"])
	local emptyText = empty:CreateFontString(nil, "OVERLAY", "GameFontBlackSmall")
	emptyText:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -6)
	emptyText:SetWidth(LIST_WIDTH - 50)
	emptyText:SetText(L["Every Legendary specimen you catch earns a trophy here."])
	view.empty = empty

	-- Main panel: Fishing Rank, then Titles.
	local main = AchievementStyle:CreatePanel(view)
	main:SetPoint("TOPLEFT", side, "TOPRIGHT", PANEL_GAP, 0)
	main:SetPoint("BOTTOMRIGHT", -SIDE, SIDE)
	local rankHeader = AchievementStyle:CreateHeader(main.Content, L["Fishing Rank"])
	rankHeader:SetPoint("TOPLEFT", 4, -4)
	rankHeader:SetPoint("TOPRIGHT", -4, -4)
	-- The bar's end caps reach about 29 past its ends at 40 tall: inset it that much plus 10.
	local bar = AchievementStyle:CreateBar(main.Content, 40)
	bar:SetPoint("TOPLEFT", rankHeader, "BOTTOMLEFT", 40, -26)
	bar:SetPoint("TOPRIGHT", rankHeader, "BOTTOMRIGHT", -40, -26)
	view.rankBar = bar
	local nextLine = main.Content:CreateFontString(nil, "OVERLAY", "GameFontBlackSmall")
	nextLine:SetPoint("TOP", bar, "BOTTOM", 0, -16)
	view.nextLine = nextLine
	local titlesHeader = AchievementStyle:CreateHeader(main.Content, L["Titles"])
	titlesHeader:SetPoint("TOPLEFT", rankHeader, "BOTTOMLEFT", 0, -112)
	titlesHeader:SetPoint("TOPRIGHT", rankHeader, "BOTTOMRIGHT", 0, -112)
	view.titlesHeader = titlesHeader
	view.titles = CreateList(main.Content, InitTitle)
	view.titles.box:SetPoint("TOPLEFT", titlesHeader, "BOTTOMLEFT", 0, -8)
	view.titles.box:SetPoint("BOTTOMRIGHT", main.Content, "BOTTOMRIGHT", -14, 4)

	function view:Refresh()
		local info = FFF:GetRankPageInfo()
		self.rankBar:SetProgress(info.value, info.max)
		self.rankBar.Label:SetText(info.name)
		self.rankBar.Text:SetText(info.text)
		self.nextLine:SetText(info.line)

		local rows = FFF:GetTitleRows()
		local earned = 0
		for _, row in ipairs(rows) do
			if row.earned then
				earned = earned + 1
			end
		end
		self.titlesHeader.Right:SetText(L["%d / %d earned"]:format(earned, #rows))
		self.titles.view:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)

		local trophies = FFF:GetTrophies()
		self.empty:SetShown(#trophies == 0)
		self.trophies.box:SetShown(#trophies > 0)
		self.trophies.bar:SetShown(#trophies > 0)
		self.trophies.view:SetDataProvider(CreateDataProvider(trophies), ScrollBoxConstants.RetainScrollPosition)
	end
	return view
end
