-- The session log, styled after Blizzard's Reputation window:
--   - ButtonFrameTemplate: rock background, portrait circle (the fishing icon), title, close button
--   - a fishing skill bar where the Reputation window has its filter dropdown, in the style of
--     the profession rank bar (Professions-skillbar-* art)
--   - a scroll list of collapsible section headers (Options_ListExpand_* atlases, as
--     ReputationHeaderTemplate uses) with data rows below them
-- Sections: Session (status, time, casts, fish, fish/hour, lure, gear bonus), Catches, Spots.
-- Collapsed sections are remembered in settings.log.collapsed. Value comes later.
--
-- Templates and atlases checked against Blizzard's 12.1.7 UI source (Blizzard_SharedXML
-- SharedUIPanelTemplates.xml, Blizzard_UIPanels_Game ReputationFrame.xml, and
-- Blizzard_ProfessionsTemplates Blizzard_ProfessionsRankBar.xml).
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local WIDTH, HEIGHT = 330, 440
local HEADER_HEIGHT, ROW_HEIGHT = 26, 20
local ROW_INDENT = 22
local BAR_WIDTH, BAR_HEIGHT = 250, 22
local MAX_FISH_LINES = 15
local MAX_SPOT_LINES = 8
local FISHING_ICON = 4620674 -- the fishing profession icon (SkillLine.SpellIconFileID)

local GRAY = "|cff999999"

local frame, scrollView, skillBar, ticker

local FormatDuration = FFF.FormatDuration

local function ItemText(itemID)
	local name = C_Item.GetItemNameByID(itemID)
	if not name then
		-- Not cached yet; ITEM_INFO_RECEIVED refreshes the window.
		C_Item.RequestLoadItemDataByID(itemID)
		return ("item:%d"):format(itemID)
	end
	local quality = C_Item.GetItemQualityByID(itemID)
	local color = quality and ITEM_QUALITY_COLORS[quality]
	return color and (color.hex .. name .. "|r") or name
end

-- The log's content: { { id, title, rows = { { left, right|nil }, ... } }, ... }.
-- Sections with nothing to show are left out, except Session.
function FFF:GetLogSections()
	local sections = {}
	local session = { id = "session", title = L["Session"], rows = {} }
	local function Add(left, right)
		session.rows[#session.rows + 1] = { left = left, right = right }
	end
	sections[1] = session

	local s = self:GetLatestSession()
	local stats = s and self:GetSessionStats(s)
	if not s then
		Add(GRAY .. L["No fishing sessions yet. Cast to start one."] .. "|r")
	else
		Add(L["Status"], s.ended and (GRAY .. L["Ended"] .. "|r") or ("|cff33ff33" .. L["Fishing"] .. "|r"))
		Add(L["Time"], FormatDuration(stats.duration))
		Add(L["Casts"], tostring(stats.casts))
		Add(L["Fish"], tostring(stats.fish))
		if stats.perHour then
			Add(L["Fish/hour"], ("%.0f"):format(stats.perHour))
		end
	end

	-- Lure always shows; the gear bonus only when there is one.
	local lure = self:GetLure()
	if lure then
		local name = lure.item and ItemText(lure.item) or L["Lure"]
		Add(L["Lure: %s (+%d)"]:format(name, lure.skill), lure.remaining and FormatDuration(lure.remaining) or nil)
	else
		Add(L["Lure"], GRAY .. L["None"] .. "|r")
	end
	local skill = self:GetFishingSkill()
	if skill and skill.gear > 0 then
		Add(L["Gear bonus"], ("+%d"):format(skill.gear))
	end

	if stats and #stats.byItem > 0 then
		local catches = { id = "catches", title = L["Catches"], rows = {} }
		for i = 1, math.min(#stats.byItem, MAX_FISH_LINES) do
			local entry = stats.byItem[i]
			catches.rows[i] = { left = ("%d x %s"):format(entry.count, ItemText(entry.item)),
				right = entry.best and (GRAY .. self.FormatWeight(entry.best) .. "|r") or nil }
		end
		if #stats.byItem > MAX_FISH_LINES then
			catches.rows[#catches.rows + 1] = { left = GRAY .. L["...and %d more"]:format(#stats.byItem - MAX_FISH_LINES) .. "|r" }
		end
		sections[#sections + 1] = catches
	end

	if stats and #stats.bySpot > 0 then
		local spots = { id = "spots", title = L["Spots"], rows = {} }
		for i = 1, math.min(#stats.bySpot, MAX_SPOT_LINES) do
			local entry = stats.bySpot[i]
			spots.rows[i] = { left = ("%d. %s"):format(i, entry.spot), right = tostring(entry.count) }
		end
		sections[#sections + 1] = spots
	end
	return sections
end

-- Flat rows (section titles included), for tests and anything that wants plain text.
function FFF:GetLogLines()
	local lines = {}
	for _, section in ipairs(self:GetLogSections()) do
		lines[#lines + 1] = { left = section.title, header = true }
		for _, row in ipairs(section.rows) do
			lines[#lines + 1] = row
		end
	end
	return lines
end

-- Text inside the skill bar, and its fill (0..1). nil fill: no skill data for this zone.
function FFF:GetSkillBarText()
	local skill = self:GetFishingSkill()
	if not skill then
		return L["Fishing"], nil
	end
	return L["%s %d/%d"]:format(skill.name or L["Fishing"], skill.level, skill.max),
		math.min(1, skill.level / skill.max)
end

local function Collapsed()
	local log = FFF.db.settings.log
	log.collapsed = log.collapsed or {}
	return log.collapsed
end

---------------------------------------------------------------------------
-- Skill bar: Blizzard's profession bar art, three-sliced so the caps survive a narrower bar.
---------------------------------------------------------------------------

local CAP = 12 -- pixels of the atlas kept unstretched at each end

local function ThreeSlice(parent, atlas, layer, subLevel)
	local info = C_Texture.GetAtlasInfo(atlas)
	local slices = {}
	if not info then
		return slices
	end
	local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local capU = (r - l) * CAP / info.width
	for i, coords in ipairs({ { l, l + capU }, { l + capU, r - capU }, { r - capU, r } }) do
		local tex = parent:CreateTexture(nil, layer, nil, subLevel)
		tex:SetTexture(info.file)
		tex:SetTexCoord(coords[1], coords[2], t, b)
		slices[i] = tex
	end
	slices[1]:SetPoint("TOPLEFT")
	slices[1]:SetPoint("BOTTOMLEFT")
	slices[1]:SetWidth(CAP)
	slices[3]:SetPoint("TOPRIGHT")
	slices[3]:SetPoint("BOTTOMRIGHT")
	slices[3]:SetWidth(CAP)
	slices[2]:SetPoint("TOPLEFT", slices[1], "TOPRIGHT")
	slices[2]:SetPoint("BOTTOMRIGHT", slices[3], "BOTTOMLEFT")
	return slices
end

local function CreateSkillBar(parent)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
	ThreeSlice(bar, "Professions-skillbar-bg", "ARTWORK", 1)

	-- The fill is the first frame of the profession bar's flipbook (2 columns, 34 px rows).
	bar.fill = bar:CreateTexture(nil, "ARTWORK", nil, 2)
	bar.fill:SetPoint("TOPLEFT", 4, -4)
	bar.fill:SetHeight(BAR_HEIGHT - 8)
	local info = C_Texture.GetAtlasInfo("Skillbar_Fill_Flipbook_DefaultBlue")
	if info then
		local rows = math.max(1, math.floor(info.height / 34 + 0.5))
		bar.fill:SetTexture(info.file)
		bar.fill:SetTexCoord(info.leftTexCoord, info.leftTexCoord + (info.rightTexCoord - info.leftTexCoord) / 2,
			info.topTexCoord, info.topTexCoord + (info.bottomTexCoord - info.topTexCoord) / rows)
	else
		bar.fill:SetColorTexture(0.25, 0.45, 0.9)
	end

	ThreeSlice(bar, "Professions-skillbar-frame", "ARTWORK", 3)

	bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	bar.text:SetPoint("CENTER", 0, 0)
	return bar
end

local function UpdateSkillBar()
	local text, fill = FFF:GetSkillBarText()
	skillBar.text:SetText(text)
	if fill and fill > 0 then
		skillBar.fill:SetWidth(math.max(1, (BAR_WIDTH - 8) * fill))
		skillBar.fill:Show()
	else
		skillBar.fill:Hide()
	end
end

---------------------------------------------------------------------------
-- List elements
---------------------------------------------------------------------------

local function InitHeader(button, data)
	if not button.Name then
		button.Left = button:CreateTexture(nil, "BACKGROUND")
		button.Left:SetAtlas("Options_ListExpand_Left", true)
		button.Left:SetPoint("TOPLEFT")
		button.Right = button:CreateTexture(nil, "BACKGROUND")
		button.Right:SetPoint("TOPRIGHT")
		button.Middle = button:CreateTexture(nil, "BACKGROUND")
		button.Middle:SetAtlas("_Options_ListExpand_Middle")
		button.Middle:SetPoint("TOPLEFT", button.Left, "TOPRIGHT")
		button.Middle:SetPoint("BOTTOMRIGHT", button.Right, "BOTTOMLEFT")
		button.Highlight = button:CreateTexture(nil, "HIGHLIGHT")
		button.Highlight:SetAllPoints()
		button.Highlight:SetColorTexture(1, 1, 1, 0.06)
		button.Name = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLeft")
		button.Name:SetPoint("LEFT", 10, 0)
		button.Name:SetPoint("RIGHT", button.Right, "LEFT")
		button:SetScript("OnClick", function(self)
			local collapsed = Collapsed()
			collapsed[self.sectionID] = not collapsed[self.sectionID] or nil
			FFF:RefreshLog()
		end)
	end
	button.sectionID = data.id
	button.Name:SetText(data.title)
	-- Same art as the Reputation headers: the right cap shows + when collapsed, - when open.
	button.Right:SetAtlas(data.collapsed and "Options_ListExpand_Right" or "Options_ListExpand_Right_Expanded", true)
end

local function InitRow(row, data)
	if not row.Left then
		row.Left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.Left:SetJustifyH("LEFT")
		row.Left:SetWordWrap(false)
		row.Left:SetPoint("LEFT", ROW_INDENT, 0)
		row.Right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.Right:SetJustifyH("RIGHT")
		row.Right:SetWordWrap(false)
		row.Right:SetPoint("RIGHT", -6, 0)
	end
	row.Left:SetText(data.left)
	row.Right:SetText(data.right or "")
	-- Leave the left text all the width the right value doesn't use.
	row.Left:SetPoint("RIGHT", row.Right, "LEFT", data.right and -8 or 0, 0)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	UpdateSkillBar()
	local collapsed = Collapsed()
	local elements = {}
	for _, section in ipairs(FFF:GetLogSections()) do
		local isCollapsed = collapsed[section.id] == true
		elements[#elements + 1] = { header = true, id = section.id, title = section.title, collapsed = isCollapsed }
		if not isCollapsed then
			for _, row in ipairs(section.rows) do
				elements[#elements + 1] = { left = row.left, right = row.right }
			end
		end
	end
	scrollView:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
end

function FFF:RefreshLog()
	Refresh()
end

local function SavePosition()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	local pos = FFF.db.settings.log
	pos.point, pos.relativePoint, pos.x, pos.y = point, relativePoint, x, y
end

local function RestorePosition()
	local pos = FFF.db.settings.log
	frame:ClearAllPoints()
	if pos.point then
		frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
	else
		frame:SetPoint("RIGHT", UIParent, "RIGHT", -60, 80)
	end
end

local function StartTicker()
	-- Ticks while visible: the session clock, the lure timer and skill ups.
	if not ticker then
		ticker = C_Timer.NewTicker(1, Refresh)
	end
end

local function StopTicker()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function Create()
	frame = CreateFrame("Frame", "XpieFFF_LogFrame", UIParent, "ButtonFrameTemplate")
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		SavePosition()
	end)
	frame:SetTitle(L["Session log"])
	frame:SetPortraitToAsset(FISHING_ICON)
	ButtonFrameTemplate_HideButtonBar(frame)

	-- The skill bar sits where the Reputation window has its filter dropdown.
	skillBar = CreateSkillBar(frame)
	skillBar:SetPoint("TOPRIGHT", -14, -30)

	local inset = frame.Inset or frame
	local scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
	scrollBox:SetPoint("TOPLEFT", 4, -4)
	scrollBox:SetPoint("BOTTOMRIGHT", -22, 4)
	local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, -2)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 2)
	scrollBar:SetHideIfUnscrollable(true)

	scrollView = CreateScrollBoxListLinearView(6, 6, 6, 4, 3)
	scrollView:SetElementFactory(function(factory, data)
		if data.header then
			factory("Button", InitHeader)
		else
			factory("Frame", InitRow)
		end
	end)
	scrollView:SetElementExtentCalculator(function(_, data)
		return data.header and HEADER_HEIGHT or ROW_HEIGHT
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, scrollView)

	frame:SetScript("OnShow", function()
		StartTicker()
		Refresh()
	end)
	frame:SetScript("OnHide", StopTicker)

	RestorePosition()
	frame:Hide()
end

function FFF:ShowLog()
	if not frame then
		Create()
	end
	frame:Show()
end

function FFF:HideLog()
	if frame then
		frame:Hide()
	end
end

function FFF:ToggleLog()
	if frame and frame:IsShown() then
		self:HideLog()
	else
		self:ShowLog()
	end
end

FFF:On("SESSION_START", function(self)
	if self.db.settings.autoShowLog then
		self:ShowLog()
	end
end)
FFF:On("SESSION_UPDATED", Refresh)
-- Fishing mode ending closes the log; /fff log still opens it to see the last session.
FFF:On("SESSION_END", function(self)
	self:HideLog()
end)

FFF:On("ITEM_INFO_RECEIVED", Refresh)
FFF:On("STATUS_CHANGED", Refresh)
