-- The fishing log (the session log window), styled after Blizzard's Reputation window:
--   - ButtonFrameTemplate: rock background, portrait circle (the fishing icon), title, close button
--   - a fishing skill bar where the Reputation window has its filter dropdown, in the style of
--     the profession rank bar (Professions-skillbar-* art)
--   - a scroll list of section headers (the Options_ListExpand_* art ReputationHeaderTemplate uses,
--     without the +/- since sections don't collapse) with data rows below them
-- Sections: Session (status, time, casts, fish, fish/hour, lure, gear bonus), Catches, Current Spot.
-- Movable and resizable unless locked; header, text and bar font sizes are settings (Options.lua).
--
-- Templates and atlases checked against Blizzard's 12.1.7 UI source (Blizzard_SharedXML
-- SharedUIPanelTemplates.xml, Blizzard_UIPanels_Game ReputationFrame.xml, and
-- Blizzard_ProfessionsTemplates Blizzard_ProfessionsRankBar.xml).
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local WIDTH, HEIGHT = 330, 440
FFF.LOG_MIN_WIDTH, FFF.LOG_MIN_HEIGHT = 260, 200
FFF.LOG_MAX_WIDTH, FFF.LOG_MAX_HEIGHT = 600, 900
FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX = 8, 20
local ROW_INDENT = 22
local BAR_LEFT, BAR_RIGHT, BAR_TOP = 66, 14, 30 -- clear of the portrait circle and the close button
local MAX_FISH_LINES = 15
local FISHING_ICON = 4620674 -- the fishing profession icon (SkillLine.SpellIconFileID)

local GRAY = "|cff999999"

local frame, scrollView, skillBar, resizeButton, ticker

-- One font object each for headers, rows and the skill bar, so a size change reaches every line.
local fonts = {}
local function MakeFont(name, template)
	local font = CreateFont(name)
	font:CopyFontObject(template)
	return { object = font, template = template }
end

fonts.header = MakeFont("XpieFFF_LogHeaderFont", GameFontNormal)
fonts.text = MakeFont("XpieFFF_LogTextFont", GameFontHighlight)
fonts.bar = MakeFont("XpieFFF_LogBarFont", GameFontHighlight)

local function LogSettings()
	return FFF.db.settings.log
end

-- Sizes in use, from settings. Rows and the bar grow with their font.
local function Metrics()
	local log = LogSettings()
	return {
		header = math.max(26, log.headerSize + 12),
		row = log.textSize + 8,
		bar = math.max(22, log.barSize + 10),
	}
end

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
	elseif self:GetPendingLure() then
		-- Auto-lure: the fishing key's next press applies this one.
		Add(L["Lure: %s (+%d)"]:format(ItemText(self:GetPendingLure()), self:GetAutoLure() and self:GetAutoLure().skill or 0),
			GRAY .. L["next press"] .. "|r")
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

	local spotName, spotCount
	if s then
		spotName, spotCount = self:GetCurrentSpot(s)
	end
	if spotName then
		sections[#sections + 1] = { id = "spot", title = L["Current Spot"],
			rows = { { left = spotName, right = tostring(spotCount) } } }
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
	bar:SetPoint("TOPLEFT", BAR_LEFT, -BAR_TOP)
	bar:SetPoint("TOPRIGHT", -BAR_RIGHT, -BAR_TOP)
	ThreeSlice(bar, "Professions-skillbar-bg", "ARTWORK", 1)

	-- The fill is the first frame of the profession bar's flipbook (2 columns, 34 px rows).
	bar.fill = bar:CreateTexture(nil, "ARTWORK", nil, 2)
	bar.fill:SetPoint("TOPLEFT", 4, -4)
	bar.fill:SetPoint("BOTTOMLEFT", 4, 4)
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

	bar.text = bar:CreateFontString(nil, "OVERLAY")
	bar.text:SetFontObject(fonts.bar.object)
	bar.text:SetPoint("CENTER", 0, 0)
	bar:SetScript("OnSizeChanged", function() bar.update() end)
	return bar
end

local function UpdateSkillBar()
	local text, fill = FFF:GetSkillBarText()
	skillBar.text:SetText(text)
	if fill and fill > 0 then
		skillBar.fill:SetWidth(math.max(1, ((skillBar:GetWidth() or 0) - 8) * fill))
		skillBar.fill:Show()
	else
		skillBar.fill:Hide()
	end
end

---------------------------------------------------------------------------
-- List elements
---------------------------------------------------------------------------

local CAP_WIDTH = 12

local function InitHeader(header, data)
	if not header.Name then
		-- The Reputation header art. Its right caps carry the +/- icon, so the right end is the
		-- left cap mirrored instead.
		header.Left = header:CreateTexture(nil, "BACKGROUND")
		header.Left:SetAtlas("Options_ListExpand_Left")
		header.Left:SetPoint("TOPLEFT")
		header.Left:SetPoint("BOTTOMLEFT")
		header.Left:SetWidth(CAP_WIDTH)
		header.Right = header:CreateTexture(nil, "BACKGROUND")
		header.Right:SetPoint("TOPRIGHT")
		header.Right:SetPoint("BOTTOMRIGHT")
		header.Right:SetWidth(CAP_WIDTH)
		local info = C_Texture.GetAtlasInfo("Options_ListExpand_Left")
		if info then
			header.Right:SetTexture(info.file)
			header.Right:SetTexCoord(info.rightTexCoord, info.leftTexCoord, info.topTexCoord, info.bottomTexCoord)
			header.Left:SetWidth(info.width)
			header.Right:SetWidth(info.width)
		end
		header.Middle = header:CreateTexture(nil, "BACKGROUND")
		header.Middle:SetAtlas("_Options_ListExpand_Middle")
		header.Middle:SetPoint("TOPLEFT", header.Left, "TOPRIGHT")
		header.Middle:SetPoint("BOTTOMRIGHT", header.Right, "BOTTOMLEFT")
		header.Name = header:CreateFontString(nil, "OVERLAY")
		header.Name:SetFontObject(fonts.header.object)
		header.Name:SetJustifyH("LEFT")
		header.Name:SetWordWrap(false)
		header.Name:SetPoint("LEFT", 10, 0)
		header.Name:SetPoint("RIGHT", -10, 0)
	end
	header.Name:SetText(data.title)
end

local function InitRow(row, data)
	if not row.Left then
		row.Left = row:CreateFontString(nil, "OVERLAY")
		row.Left:SetFontObject(fonts.text.object)
		row.Left:SetJustifyH("LEFT")
		row.Left:SetWordWrap(false)
		row.Left:SetPoint("LEFT", ROW_INDENT, 0)
		row.Right = row:CreateFontString(nil, "OVERLAY")
		row.Right:SetFontObject(fonts.text.object)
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
	local elements = {}
	for _, section in ipairs(FFF:GetLogSections()) do
		elements[#elements + 1] = { header = true, id = section.id, title = section.title }
		for _, row in ipairs(section.rows) do
			elements[#elements + 1] = { left = row.left, right = row.right }
		end
	end
	scrollView:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
end

function FFF:RefreshLog()
	Refresh()
end

local function SavePosition()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	local pos = LogSettings()
	pos.point, pos.relativePoint, pos.x, pos.y = point, relativePoint, x, y
end

local function SaveSize()
	local log = LogSettings()
	log.width, log.height = math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5)
	SavePosition() -- sizing from the corner can move the anchor point
end

local function Clamp(value, low, high)
	return math.min(high, math.max(low, value))
end

local function RestorePosition()
	local pos = LogSettings()
	frame:SetSize(Clamp(pos.width or WIDTH, FFF.LOG_MIN_WIDTH, FFF.LOG_MAX_WIDTH),
		Clamp(pos.height or HEIGHT, FFF.LOG_MIN_HEIGHT, FFF.LOG_MAX_HEIGHT))
	frame:ClearAllPoints()
	if pos.point then
		frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
	else
		frame:SetPoint("RIGHT", UIParent, "RIGHT", -60, 80)
	end
end

-- Applies lock, fonts and sizes from settings. Options.lua calls this when one changes.
function FFF:ApplyLogSettings()
	local log = LogSettings()
	for key, font in pairs(fonts) do
		local file, _, flags = font.template:GetFont()
		font.object:SetFont(file, Clamp(log[key .. "Size"], FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX), flags)
	end
	if not frame then
		return
	end
	local m = Metrics()
	skillBar:SetHeight(m.bar)
	-- The list starts below the bar; at default sizes that's where ButtonFrameTemplate puts its inset.
	if frame.Inset then
		frame.Inset:SetPoint("TOPLEFT", 4, -(BAR_TOP + m.bar + 8))
	end
	resizeButton:SetShown(not log.locked)
	Refresh()
end

function FFF:ResetLogWindow()
	local log = LogSettings()
	log.point, log.relativePoint, log.x, log.y, log.width, log.height = nil, nil, nil, nil, nil, nil
	if frame then
		RestorePosition()
		self:ApplyLogSettings()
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
	frame:SetResizable(true)
	frame:SetResizeBounds(FFF.LOG_MIN_WIDTH, FFF.LOG_MIN_HEIGHT, FFF.LOG_MAX_WIDTH, FFF.LOG_MAX_HEIGHT)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(f)
		if not LogSettings().locked then
			f:StartMoving()
		end
	end)
	frame:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		SavePosition()
	end)
	frame:SetTitle(L["Fishing log"])
	frame:SetPortraitToAsset(FISHING_ICON)
	ButtonFrameTemplate_HideButtonBar(frame)

	-- The skill bar sits where the Reputation window has its filter dropdown.
	skillBar = CreateSkillBar(frame)
	skillBar.update = UpdateSkillBar

	-- Blizzard's corner grip (the chat frame's), hidden while locked.
	resizeButton = CreateFrame("Button", nil, frame, "PanelResizeButtonTemplate")
	resizeButton:SetPoint("BOTTOMRIGHT", -3, 3)
	resizeButton:SetFrameLevel(frame:GetFrameLevel() + 10)
	resizeButton:Init(frame, FFF.LOG_MIN_WIDTH, FFF.LOG_MIN_HEIGHT, FFF.LOG_MAX_WIDTH, FFF.LOG_MAX_HEIGHT)
	resizeButton.resizeStoppedCallback = SaveSize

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
			factory("Frame", InitHeader)
		else
			factory("Frame", InitRow)
		end
	end)
	scrollView:SetElementExtentCalculator(function(_, data)
		local m = Metrics()
		return data.header and m.header or m.row
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, scrollView)

	frame:SetScript("OnShow", function()
		StartTicker()
		Refresh()
	end)
	frame:SetScript("OnHide", StopTicker)

	RestorePosition()
	FFF:ApplyLogSettings()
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

FFF:On("DB_READY", function(self)
	self:ApplyLogSettings()
end)

FFF:On("ITEM_INFO_RECEIVED", Refresh)
FFF:On("STATUS_CHANGED", Refresh)
