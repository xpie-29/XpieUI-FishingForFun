-- The Trophies page (docs/Trophies-Page-Handoff.md, Jeremy's design): the Collection page's fourth category.
-- Same page as the other categories (expansion dropdown, skill bar, the same two insets); in them:
--   left   Legendary Trophies: the selected expansion's species with a Legendary, each its best, newest first
--   right  your Fishing Rank (account-wide; a big reputation-style bar, total XP toward the next rank) and the titles,
--          earned or not: the expansion's Specialists and the Unsinkable, plus the account-wide capstones
-- Rows are the game's achievement rows (XpieUI: Core AchievementStyle); everything else is the Collection
-- page's own look (Jeremy, 2026-12-22: no achievement-window frames).
--
-- Data functions are plain Lua (the tests read them); FFF.CreateTrophiesView builds the two insets.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local AchievementStyle = XpieUI:Lib("AchievementStyle", 3)
local StandingBar = XpieUI:Lib("StandingBar", 1)
local Format = XpieUI:Lib("Format", 1)
local Map = XpieUI:Lib("Map", 1)
local ItemCache = XpieUI:Lib("ItemCache", 1)
local L = ns.L

-- Icons from the game's own fishing achievements (references/wago/Achievement.csv IconFileID): The Lurker
-- Above, Master Angler of Azeroth, Accomplished Angler.
local CAPSTONE_ICONS = { leviathan = 132107, talltales = 133892, unsinkable = 4620674 }
FFF.TROPHIES_ICON = 311945 -- the 7th Place Fishing Trophy's icon (item 67408), for the category button
local LIST_WIDTH = 274
local ROW_HEIGHT, ROW_GAP = 84, 4 -- the achievement window's row height (Jeremy: its layout over ours)
-- Legendary trophy rows (docs/Legendary trophy row v2 – draft.png): the core's compact badge row (its height: TROPHY_HEIGHT below), so 6
-- show in the sidebar. The shield 48 wide (its 63 x 56 shape) on top of the 56 badge, the date under it.
-- Jeremy (in game): the shield as big as the row allows (its 63 x 56 shape at 56 wide), the weight and "lb" in its
-- dark middle, the date under the zone. The game puts a shield's points in a box centered 0.485 across and 0.44 down
-- its art (AchievementTemplate's Shield.Points); the weight and "lb" are centered there together.
-- Jeremy (in game, round 3): tall enough for a two-line name, then the zone a size up (11), then the date a size
-- down (9), the same padding above and below; the icon, the text and the shield all centered on the row; the weight
-- 4 lower, into the middle of the shield's dark part (measured: it sat 9-10 screen pixels, ~4 units, high).
local TROPHY_PAD, TROPHY_NAME_GAP, TROPHY_DATE_GAP = 10, 2, 3
local TROPHY_HEIGHT = TROPHY_PAD + 2 * 12 + TROPHY_NAME_GAP + 11 + TROPHY_DATE_GAP + 9 + TROPHY_PAD -- 69
local TROPHY_SHIELD_W, TROPHY_SHIELD_H = 56, 50
local TROPHY_POINTS_X = math.floor((0.485 - 0.5) * TROPHY_SHIELD_W + 0.5)   -- -1
local TROPHY_POINTS_Y = math.floor((0.5 - 0.44) * TROPHY_SHIELD_H + 0.5) - 4 -- 3, then 4 lower (Jeremy)
local TROPHY_WEIGHT_H, TROPHY_UNIT_H = 8, 8                                  -- both GameFontNormalTiny2 (Jeremy)

-- A trophy's weight in its shield: never more than 4 characters (2.49, 9.92, 34.7, 118); the tooltip has it all.
function FFF.FormatTrophyWeight(lb)
	if lb < 9.995 then
		return ("%.2f"):format(lb)
	elseif lb < 99.95 then
		return ("%.1f"):format(lb)
	end
	return ("%d"):format(math.floor(lb + 0.5))
end

local RANK_BAR_HEIGHT = 24

local function ItemName(itemID)
	return ItemCache:Name(itemID) or C_Item.GetItemNameByID(itemID) or ("item:%d"):format(itemID)
end

local function InPack(itemID, packId)
	local fish = FFF.fish[itemID]
	return fish ~= nil and (packId == nil or fish.packId == packId)
end

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------

-- The Fishing Rank: { name, value, max, text, line, top }: total XP toward the next rank, the same numbers as the
-- log's rank bar, its tooltip and /fff (Jeremy: XP is shown one way everywhere).
local GATE_LINES = { cited = L["%d species cited (%d)"], epic = L["%d at Epic (%d)"], legendary = L["%d Legendary (%d)"] }
function FFF:GetRankPageInfo(progress)
	progress = progress or self:GetRankProgress()
	local name = self:GetRankName(progress.rank) or L["No rank yet"]
	if not progress.next then
		return { name = name, value = 1, max = 1, text = L["%s XP"]:format(Format.Number(progress.xp)),
			line = L["Highest rank reached"], top = true }
	end
	local need = math.max(1, progress.xpNeed)
	local have = math.max(0, math.min(progress.xp, need))
	local parts = { L["Next: %s"]:format(self:GetRankName(progress.next)) }
	for _, gate in ipairs(progress.gates) do
		parts[#parts + 1] = GATE_LINES[gate.key]:format(gate.need, gate.have)
	end
	return { name = name, value = have, max = need, text = L["%s / %s XP"]:format(Format.Number(progress.xp), Format.Number(need)),
		line = table.concat(parts, " · ") }
end

-- The titles for an expansion (packId; nil: every installed one): { key, name, description, icon, item,
-- earned, date, have, need, pct }, earned first (newest first), then the rest by percent complete (highest
-- first), then by name. Leviathan Hunter and Teller of Tall Tales are account-wide and show on every page.
function FFF:GetTitleRows(packId, stats)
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
	-- the Unsinkable: this expansion's Legendaries (any page: the installed one closest to complete).
	local best
	for _, id in ipairs(self.packOrder) do
		if packId == nil or id == packId then
			local total, have = 0, 0
			for itemID, fish in pairs(self.fish) do
				if fish.packId == id and self.CanBeLegendary(itemID) then
					total = total + 1
					local rec = self.db.records[itemID]
					if rec and rec.specimens and rec.specimens[FFF.LEGENDARY] then
						have = have + 1
					end
				end
			end
			if total > 0 and (not best or have / total > best.have / best.need) then
				best = { have = have, need = total, pack = self.packs[id].name }
			end
		end
	end
	if best then
		Add({ key = "unsinkable", name = L["the Unsinkable"], description = L["Catch a Legendary of every fish from %s."]:format(best.pack),
			icon = CAPSTONE_ICONS.unsinkable, have = best.have, need = best.need })
	end
	local citations = self.TITLE_TUNING.specialistCitations
	for itemID, fish in pairs(self.fish) do
		if not fish.junk and InPack(itemID, packId) then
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

-- Legendary trophies of an expansion (packId; nil: all): each species' best (heaviest) Legendary, newest
-- first. { item, name, weight, zone, subzone, t, count } (count: its Legendaries caught, for "Best of N").
function FFF:GetTrophies(packId)
	local list = {}
	for itemID, rec in pairs(self.db.records) do
		local s = rec.specimens and rec.specimens[FFF.LEGENDARY]
		if s and (packId == nil or InPack(itemID, packId)) then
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

-- `/fff debug trophies` (Jeremy, to see the list before a real Legendary): a few made-up trophies of the
-- expansion's fish, at the top of their weight range in one of their waters. Shown only; nothing is saved.
FFF.PREVIEW_TROPHIES = 4
function FFF:GetPreviewTrophies(packId)
	local ids = {}
	for itemID in pairs(self.fish) do
		if self.CanBeLegendary(itemID) and InPack(itemID, packId) then
			ids[#ids + 1] = itemID
		end
	end
	table.sort(ids)
	local list, now = {}, time()
	for i = 1, math.min(self.PREVIEW_TROPHIES, #ids) do
		local itemID = ids[i]
		local _, max = self.GetWeightRange(itemID)
		local map = next(self.fish[itemID].native)
		list[i] = { item = itemID, name = ItemName(itemID), weight = max or 1, t = now - (i - 1) * 86400, count = i,
			zone = Map.GetMapName(map) or L["Unknown"] }
	end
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

local function RowFrame(frame, height, style)
	if not rawget(frame, "row") then
		frame:SetHeight(height or ROW_HEIGHT)
		frame.row = AchievementStyle:CreateRow(frame, height or ROW_HEIGHT, style)
		frame.row:SetAllPoints()
		frame.row.onLeave = GameTooltip_Hide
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
	row.onEnter = TitleOnEnter
end

-- The fish's name without "Raw " (English clients), as the Specialist titles have it.
local function TrophyName(itemID)
	return FFF:GetFishShortName(itemID) or ItemName(itemID)
end

local function InitTrophy(frame, data)
	local row = RowFrame(frame, TROPHY_HEIGHT, "compact")
	if not rawget(row, "trophy") then
		-- The badge: the points shield with the weight in it; the date under it.
		row.trophy = true
		row:SetShieldAtlas("ui-achievement-shield-1", TROPHY_SHIELD_W, TROPHY_SHIELD_H)
		row.Shield:ClearAllPoints()
		row.Shield:SetPoint("CENTER", row.ShieldHolder, "CENTER", 0, 0)
		-- The weight over "lb", the pair centered on the shield's points box.
		local block = TROPHY_WEIGHT_H + TROPHY_UNIT_H - 1
		row.ShieldText:SetFontObject("GameFontNormalTiny2")
		row.ShieldText:ClearAllPoints()
		row.ShieldText:SetPoint("CENTER", row.Shield, "CENTER", TROPHY_POINTS_X,
			TROPHY_POINTS_Y + block / 2 - TROPHY_WEIGHT_H / 2)
		row.ShieldSubText:SetFontObject("GameFontNormalTiny2")
		row.ShieldSubText:ClearAllPoints()
		row.ShieldSubText:SetPoint("TOP", row.ShieldText, "BOTTOM", 0, 1)
		-- The zone a size up (11), one line; the date under it a size down (9), in gold (NORMAL_FONT_COLOR).
		row.Date:Hide()
		row.Description:SetFontObject("GameFontHighlightSmall2")
		row.Description:SetWordWrap(false)
		row.Description:SetMaxLines(1)
		row.TrophyDate = row:CreateFontString(nil, "OVERLAY", "GameFontNormalTiny")
		row.TrophyDate:SetPoint("TOPLEFT", row.Description, "BOTTOMLEFT", 0, -TROPHY_DATE_GAP)
		row.TrophyDate:SetPoint("TOPRIGHT", row.Description, "BOTTOMRIGHT", 0, -TROPHY_DATE_GAP)
		row.TrophyDate:SetJustifyH("LEFT")
		row.TrophyDate:SetWordWrap(false)
		local orange = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[FFF.LEGENDARY]
		if orange and orange.r then
			row.ShieldText:SetTextColor(orange.r, orange.g, orange.b)
			row.ShieldSubText:SetTextColor(orange.r, orange.g, orange.b)
		end
	end
	row.data = data
	row.Icon:SetTexture(C_Item.GetItemIconByID(data.item))
	row.Name:SetText(TrophyName(data.item))
	row.Description:SetText(data.zone)
	row.TrophyDate:SetText(data.t and Format.Date(data.t) or "")
	-- Name, zone and date centered on the row together, between the icon and the shield (the core's compact
	-- row places the name the same way, 6 right of the icon and 4 left of the badge, for name and zone only).
	local block = (row.Name:GetStringHeight() or 0) + TROPHY_NAME_GAP + (row.Description:GetStringHeight() or 0)
	if data.t then
		block = block + TROPHY_DATE_GAP + (row.TrophyDate:GetStringHeight() or 0)
	end
	local top = -math.floor((TROPHY_HEIGHT - block) / 2 + 0.5)
	row.Name:ClearAllPoints()
	row.Name:SetPoint("TOP", row, "TOP", 0, top)
	row.Name:SetPoint("LEFT", row.IconHolder, "RIGHT", 6, 0)
	row.Name:SetPoint("RIGHT", row.ShieldHolder, "LEFT", -4, 0)
	row.ShieldText:SetText(FFF.FormatTrophyWeight(data.weight))
	row.ShieldSubText:SetText(L["lb"])
	row.Date:SetText("")
	row:SetProgress(nil)
	row:SetEarned(true)
	row.onEnter = TrophyOnEnter
end

local function CreateList(parent, init, height)
	local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
	local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
	bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
	bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
	if bar.SetHideIfUnscrollable then
		bar:SetHideIfUnscrollable(true)
	end
	local view = CreateScrollBoxListLinearView(0, 0, 0, 0, ROW_GAP)
	view:SetElementInitializer("Frame", init)
	view:SetElementExtent(height or ROW_HEIGHT)
	ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
	return { box = box, bar = bar, view = view }
end

local function Heading(parent, text)
	local heading = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	heading:SetText(text)
	return heading
end

-- The insets the other categories use: the waters list's (Professions-background-summarylist) and the grid's
-- (collections-background-tile), as XpieUI: Core CollectionGrid draws them.
local function SideInset(parent)
	local frame = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	frame:SetWidth(LIST_WIDTH)
	local background = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
	background:SetAtlas("Professions-background-summarylist")
	background:SetAllPoints()
	return frame
end

local function MainInset(parent)
	local frame = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	local tile = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
	tile:SetAtlas("collections-background-tile", true)
	tile:SetHorizTile(true)
	tile:SetVertTile(true)
	tile:SetPoint("TOPLEFT", 3, -3)
	tile:SetPoint("BOTTOMRIGHT", -3, 3)
	return frame
end

-- The page's two insets, where the waters list and the grid go. view:Refresh(packId) fills them.
function FFF.CreateTrophiesView(page)
	local view = CreateFrame("Frame", "XpieFFF_TrophiesView", page)
	view:SetAllPoints()
	view:Hide()

	-- Left: Legendary Trophies.
	local side = SideInset(view)
	side:SetPoint("TOPLEFT", 5, -72)
	side:SetPoint("BOTTOMLEFT", 5, 5)
	local sideHeading = Heading(side, L["Legendary Trophies"])
	sideHeading:SetPoint("TOP", 0, -12)
	view.trophies = CreateList(side, InitTrophy, TROPHY_HEIGHT)
	view.trophies.box:SetPoint("TOPLEFT", 8, -38)
	view.trophies.box:SetPoint("BOTTOMRIGHT", -20, 6)
	local empty = CreateFrame("Frame", nil, side)
	empty:SetPoint("TOPLEFT", 8, -38)
	empty:SetPoint("BOTTOMRIGHT", -8, 6)
	local emptyTitle = empty:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	emptyTitle:SetPoint("CENTER", 0, 20)
	emptyTitle:SetText(L["No Legendary trophies yet"])
	local emptyText = empty:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	emptyText:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -6)
	emptyText:SetWidth(LIST_WIDTH - 50)
	emptyText:SetText(L["Every Legendary specimen you catch earns a trophy here."])
	view.empty = empty

	-- Right: Fishing Rank, then Titles.
	local main = MainInset(view)
	main:SetPoint("TOPLEFT", side, "TOPRIGHT", 2, 0)
	main:SetPoint("BOTTOMRIGHT", -5, 5)
	local rankHeading = Heading(main, L["Fishing Rank"])
	rankHeading:SetPoint("TOPLEFT", 14, -12)
	local rankName = main:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	rankName:SetPoint("TOPLEFT", rankHeading, "BOTTOMLEFT", 0, -8)
	view.rankName = rankName
	-- The fishing log's rank bar (the game's reputation bar look), taller.
	local bar = StandingBar:Create(main)
	bar:SetHeight(RANK_BAR_HEIGHT)
	bar:SetPoint("TOPLEFT", rankName, "BOTTOMLEFT", -2, -6)
	bar:SetPoint("RIGHT", main, "RIGHT", -14, 0)
	bar:SetTooltip(function(tooltip) FFF:FillRankTooltip(tooltip) end)
	view.rankBar = bar
	local rankXP = main:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	rankXP:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", -2, 6)
	view.rankXP = rankXP
	local nextLine = main:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	nextLine:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 2, -6)
	view.nextLine = nextLine

	local titlesHeading = Heading(main, L["Titles"])
	titlesHeading:SetPoint("TOPLEFT", nextLine, "BOTTOMLEFT", 0, -16)
	local titlesCount = main:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	titlesCount:SetPoint("RIGHT", main, "RIGHT", -16, 0)
	titlesCount:SetPoint("BOTTOM", titlesHeading, "BOTTOM", 0, 1)
	view.titlesCount = titlesCount
	view.titles = CreateList(main, InitTitle)
	view.titles.box:SetPoint("TOPLEFT", titlesHeading, "BOTTOMLEFT", -4, -8)
	view.titles.box:SetPoint("BOTTOMRIGHT", -20, 10)

	function view:Refresh(packId)
		local info = FFF:GetRankPageInfo()
		self.rankName:SetText(info.name)
		self.rankXP:SetText(info.text)
		self.rankBar:SetProgress(info.value, info.max, info.top and "yellow" or "green")
		self.rankBar:SetText(info.text)
		self.nextLine:SetText(info.line)

		local rows = FFF:GetTitleRows(packId)
		local earned = 0
		for _, row in ipairs(rows) do
			if row.earned then
				earned = earned + 1
			end
		end
		self.titlesCount:SetText(L["%d / %d earned"]:format(earned, #rows))
		self.titles.view:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)

		local trophies = FFF.previewTrophies and FFF:GetPreviewTrophies(packId) or FFF:GetTrophies(packId)
		self.empty:SetShown(#trophies == 0)
		self.trophies.box:SetShown(#trophies > 0)
		self.trophies.bar:SetShown(#trophies > 0)
		self.trophies.view:SetDataProvider(CreateDataProvider(trophies), ScrollBoxConstants.RetainScrollPosition)
	end
	return view
end
