-- The fishing log (the session log window), styled after Blizzard's Reputation window:
--   - ButtonFrameTemplate: rock background, portrait circle (the fishing icon), title, close button
--   - a fishing skill bar where the Reputation window has its filter dropdown, made from the
--     cast bar's art (ui-castingbar-*: background, frame, and the blue "applying crafting" fill
--     the game shows while you apply a lure, without its spark), after the fishing journal's bar
--   - under the bar, a full-width title: where you're fishing ("Zone: Subzone")
--   - a scroll list of collapsible section headers (the Options_ListExpand_* art and +/- that
--     ReputationHeaderTemplate uses) with data rows below them; settings.log.collapsed remembers them
-- Sections:
--   Session: status (one colored line), then time / fish per hour and casts / caught in two columns,
--            then the pole and its bonus, the lure and its timer, and the gear bonus
--   Catches: the session's top catches (settings.log.catchLines, default 5), rarest first, then
--            most valuable (CompareCatches)
-- Label/value rows look like the Character window's stats pane (CharacterStatFrameTemplate,
-- CharacterFrame.xml 12.1.7): labels ending in a colon (STAT_FORMAT), values on the right, and a
-- faint UI-Character-Info-Line-Bounce stripe behind every other row. Labels stay white here (the
-- stats pane's are gold): gold is for the headers.
-- Movable and resizable unless locked; header, text and bar font sizes are settings (Options.lua).
-- Text follows the XpieUI font (XpieUI: Core's Style lib: the XpieUI settings page's Font and Text
-- size), so the log's own sizes are sizes at the default Text size, with its offset added on top.
--
-- Templates and atlases checked against Blizzard's 12.1.7 UI source (Blizzard_SharedXML
-- SharedUIPanelTemplates.xml, Blizzard_UIPanels_Game ReputationFrame.xml, and
-- Blizzard_UIPanels_Game CastingBarFrame.xml).
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local WIDTH, HEIGHT = 330, 440
FFF.LOG_MIN_WIDTH, FFF.LOG_MIN_HEIGHT = 260, 200
FFF.LOG_MAX_WIDTH, FFF.LOG_MAX_HEIGHT = 600, 900
FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX = 8, 20
FFF.LOG_SPACING_MIN, FFF.LOG_SPACING_MAX = 0, 16
local ROW_INDENT = 18 -- rows start a character past their header's text (which sits 10 in)
local ROW_PAD = 4    -- right edge
local COLUMN_GAP = 12 -- between the two columns of a two-column row
local BAR_LEFT, BAR_RIGHT, BAR_TOP = 66, 14, 30 -- clear of the portrait circle and the close button
local TITLE_SIDE = 12 -- the spot title runs the full width under the bar
FFF.LOG_CATCHES_MIN, FFF.LOG_CATCHES_MAX = 1, 20
FFF.LOG_SPOT_COLOR = { r = 1, g = 0.82, b = 0 } -- default spot title color: GameFontNormal's gold
local FISHING_ICON = 4620674 -- the fishing profession icon (SkillLine.SpellIconFileID)

local GRAY = "|cff999999"

local frame, scrollView, skillBar, resizeButton, ticker

local function LogSettings()
	return FFF.db.settings.log
end

local function Size(value, low, high, default)
	return math.min(high, math.max(low, value or default))
end

-- One font object each for headers, rows and the skill bar, so a size change reaches every line.
-- Each follows the XpieUI font: headers copy its gold header font (GameFontNormalLarge), rows and the
-- bar its white body font (GameFontHighlight), at the log's own size (Style:Refresh re-applies them).
local Style = XpieUI:Lib("Style", 2)
local fonts = {}
for key, font in pairs({
	header = { name = "XpieFFF_LogHeaderFont", role = "header" },
	text = { name = "XpieFFF_LogTextFont", role = "body" },
	bar = { name = "XpieFFF_LogBarFont", role = "body" },
}) do
	fonts[key] = Style:CreateFont(font.name, font.role, function()
		-- Before DB_READY there are no settings yet: the default size, 12.
		local size = FFF.db and FFF.db.settings.log[key .. "Size"]
		return Size(size, FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX, 12) - Style:GetBaseSize(font.role)
	end)
end

-- A log font's size in use: its setting plus the XpieUI Text size.
local function FontSize(key)
	return select(2, fonts[key]:GetFont())
end

-- Sizes in use, from the fonts. Rows and headers are their font plus the line spacing (default 8,
-- which gives the Reputation window's 26 px headers at 12 pt); the bar grows with its font.
local function Metrics()
	local log = LogSettings()
	local spacing = Size(log.lineSpacing, FFF.LOG_SPACING_MIN, FFF.LOG_SPACING_MAX, 8)
	local m = {
		header = math.max(16, FontSize("header") + spacing + 6),
		row = FontSize("text") + spacing,
		bar = math.max(16, FontSize("bar") + 6),
		-- The spot title sits below the bar (and the portrait circle) and uses the header font.
		title = FontSize("header") + 6,
	}
	m.titleTop = BAR_TOP + math.max(22, m.bar + 4) + 4
	return m
end

local FormatDuration = XpieUI:Lib("Format", 1).Duration
local ItemCache = XpieUI:Lib("ItemCache", 1)

local function ItemText(itemID)
	local name = ItemCache:Name(itemID)
	if not name then
		-- Not cached yet; core.ITEMS_LOADED refreshes the window.
		return ("item:%d"):format(itemID)
	end
	local quality = C_Item.GetItemQualityByID(itemID)
	local color = quality and ITEM_QUALITY_COLORS[quality]
	return color and (color.hex .. name .. "|r") or name
end

-- Status colors.
local STATUS_COLORS = {
	ready = "|cff33ff33",   -- green
	fishing = "|cff4da6ff", -- blue: bobber out
	lure = "|cff66e0ff",    -- light blue: a lure going on, or queued for the next press
	warn = "|cffffd100",    -- yellow: about to end, key released, no key
	combat = "|cffff4040",  -- red
	ended = GRAY,
}
local END_REASONS = { left = L["moved away"], timeout = L["idle"], manual = L["stopped"] }
local IDLE_WARNING_SECONDS = 60  -- idle this long: count down to the timeout
local AWAY_WARNING_SHARE = 0.5   -- this share of the leave distance away: show the distance

-- The session's state for the Status line, colored. Most important first: combat, swimming or
-- flying (the key is released), a lure being applied, bobber out, about to end (moving away, idle),
-- a lure queued for the next press, no key set, ready.
function FFF:GetSessionStatus(s)
	local function Color(kind, text)
		return STATUS_COLORS[kind] .. text .. "|r"
	end
	if s.ended then
		local why = END_REASONS[s.endReason]
		return Color("ended", why and L["Ended: %s"]:format(why) or L["Ended"])
	end
	if InCombatLockdown() then
		return Color("combat", L["In combat"])
	elseif IsSwimming() then
		return Color("warn", L["Swimming"])
	elseif IsFlying() then
		return Color("warn", L["Flying"])
	elseif self:IsApplyingLure() then
		return Color("lure", L["Applying lure"])
	elseif self.isFishing then
		return Color("fishing", L["Bobber out"])
	end
	local leave = self.GetLeaveDistance()
	local distance = self:GetDistanceFromSpot()
	local away = distance and distance >= leave * AWAY_WARNING_SHARE and distance < math.huge
	if away and self:IsTraveling() then
		return Color("lure", L["Traveling"])
	elseif away then
		return Color("warn", L["Moving away %d / %d yd"]:format(math.floor(distance), leave))
	end
	local idle = time() - (s.last or s.start)
	if idle >= IDLE_WARNING_SECONDS then
		return Color("warn", L["Idle, ends in %s"]:format(FormatDuration(math.max(0, self.GetSessionTimeout() - idle))))
	end
	if self:GetPendingLure() then
		return Color("lure", L["Lure on next press"])
	elseif not self.db.settings.oneKey then
		return Color("warn", L["No fishing key set"])
	end
	return Color("ready", L["Ready to cast"])
end

-- A stat label, with Blizzard's own "%s:" (STAT_FORMAT) so it reads as a changing value.
local function Label(text)
	return (STAT_FORMAT or "%s:"):format(text)
end

local STRIPE_ATLAS, STRIPE_ALPHA = "UI-Character-Info-Line-Bounce", 0.3

-- The log's content: { { id, title, rows = { row, ... } }, ... }. A row is { left, right|nil }
-- (stat rows may add extra: text kept whole at the row's right edge, such as a pole's "+5"), or
-- { cells = { { left, right }, { left, right } } } for two columns.
-- Sections with nothing to show are left out, except Session.
function FFF:GetLogSections()
	local sections = {}
	local session = { id = "session", title = L["Session"], rows = {} }
	local function Add(left, right)
		session.rows[#session.rows + 1] = { left = left, right = right }
	end
	local function AddStat(label, value, extra)
		session.rows[#session.rows + 1] = { left = Label(label), right = value, extra = extra, stat = true }
	end
	local function AddPair(label1, value1, label2, value2)
		session.rows[#session.rows + 1] = { cells = { { left = Label(label1), right = value1 }, { left = Label(label2), right = value2 } } }
	end
	sections[1] = session

	local s = self:GetLatestSession()
	local stats = s and self:GetSessionStats(s)
	if not s then
		Add(GRAY .. L["No fishing sessions yet. Cast to start one."] .. "|r")
	else
		AddStat(L["Status"], self:GetSessionStatus(s))
		-- Fish per hour needs a minute of data.
		AddPair(L["Time"], FormatDuration(stats.duration), L["Fish/hour"], stats.perHour and ("%.0f"):format(stats.perHour) or (GRAY .. "-|r"))
		AddPair(L["Casts"], tostring(stats.casts), L["Caught"], tostring(stats.fish))
	end

	-- Pole and lure always show; the gear bonus only when there is one. Their skill bonus (and the
	-- lure's time left) sit at the right edge and always show; a long name is shortened instead.
	local pole = self:GetPole()
	if pole then
		AddStat(L["Pole"], ItemText(pole.item), pole.skill > 0 and ("+%d"):format(pole.skill) or nil)
	else
		AddStat(L["Pole"], GRAY .. L["None"] .. "|r")
	end
	local lure = self:GetLure()
	if lure then
		local bonus = ("+%d"):format(lure.skill)
		AddStat(L["Lure"], lure.item and ItemText(lure.item) or L["Lure"],
			lure.remaining and ("%s (%s)"):format(bonus, FormatDuration(lure.remaining)) or bonus)
	elseif self:GetPendingLure() then
		-- Auto-lure: the fishing key's next press applies this one.
		local auto = self:GetAutoLure()
		-- Gray: not on the pole yet (Status says "Lure on next press").
		AddStat(L["Lure"], GRAY .. (C_Item.GetItemNameByID(self:GetPendingLure()) or "?") .. "|r",
			GRAY .. ("+%d"):format(auto and auto.skill or 0) .. "|r")
	else
		AddStat(L["Lure"], GRAY .. L["None"] .. "|r")
	end
	local skill = self:GetFishingSkill()
	if skill and skill.gear > 0 then
		AddStat(L["Gear bonus"], ("+%d"):format(skill.gear))
	end

	if stats and #stats.byItem > 0 then
		local catches = { id = "catches", title = L["Catches"], rows = {} }
		local top = {}
		for i, entry in ipairs(stats.byItem) do
			top[i] = entry
		end
		table.sort(top, self.CompareCatches)
		local limit = math.min(FFF.LOG_CATCHES_MAX, math.max(FFF.LOG_CATCHES_MIN, self.db.settings.log.catchLines or 5))
		for i = 1, math.min(#top, limit) do
			local entry = top[i]
			catches.rows[i] = { left = ("%d x %s"):format(entry.count, ItemText(entry.item)),
				right = entry.best and (GRAY .. self.FormatWeight(entry.best) .. "|r") or nil }
		end
		sections[#sections + 1] = catches
	end

	return sections
end

-- The title under the skill bar: where the session is ("Zone: Subzone", see GetCurrentSpot), or
-- where you stand when there's no session.
-- Just the subzone (the zone when there's none): "Zone: Subzone" ran too long for the window.
-- Where you're fishing; after a session ends, its last catch's spot.
function FFF:GetLogTitle()
	local s = self:GetLatestSession()
	local here = s and s.ended and s.catches[#s.catches] or self:GetPlayerLocation()
	if not here then
		return ""
	end
	if here.subzone and here.subzone ~= "" then
		return here.subzone
	end
	return (here.zoneMap or here.zone) and self.SpotName(here.zoneMap, here.zone) or ""
end

local function Collapsed()
	local log = FFF.db.settings.log
	log.collapsed = log.collapsed or {}
	return log.collapsed
end

-- Order of the log's catch list: rarest first (item quality), then most valuable, then most caught.
-- Value is the vendor sell price for now; the value system will replace it.
local function CatchValue(item)
	return select(11, C_Item.GetItemInfo(item)) or 0
end
function FFF.CompareCatches(a, b)
	local qa, qb = C_Item.GetItemQualityByID(a.item) or 0, C_Item.GetItemQualityByID(b.item) or 0
	if qa ~= qb then
		return qa > qb
	end
	local va, vb = CatchValue(a.item), CatchValue(b.item)
	if va ~= vb then
		return va > vb
	end
	if a.count ~= b.count then
		return a.count > b.count
	end
	return a.item < b.item
end

-- Flat rows (section titles included), for tests and anything that wants plain text.
function FFF:GetLogLines()
	local lines = {}
	for _, section in ipairs(self:GetLogSections()) do
		lines[#lines + 1] = { left = section.title, header = true }
		for _, row in ipairs(section.rows) do
			if row.cells then
				for _, cell in ipairs(row.cells) do
					lines[#lines + 1] = cell
				end
			else
				lines[#lines + 1] = row
			end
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
-- Skill bar: a StatusBar dressed in the cast bar's art (CastingBarFrameBaseTemplate anchors), with
-- the fill of CastingBarType.ApplyingCrafting (CastingBarFrame.lua, 12.1.7): the blue bar of a
-- tradeskill cast such as applying a lure. No spark.
---------------------------------------------------------------------------

local function CreateSkillBar(parent)
	local bar = CreateFrame("StatusBar", nil, parent)
	-- Inset by the border's 2 px overhang.
	bar:SetPoint("TOPLEFT", BAR_LEFT + 2, -(BAR_TOP + 2))
	bar:SetPoint("TOPRIGHT", -(BAR_RIGHT + 2), -(BAR_TOP + 2))
	bar:SetStatusBarTexture("ui-castingbar-filling-applyingcrafting")
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)

	bar.background = bar:CreateTexture(nil, "BACKGROUND", nil, 2)
	bar.background:SetAtlas("ui-castingbar-background")
	bar.background:SetPoint("TOPLEFT", -1, 1)
	bar.background:SetPoint("BOTTOMRIGHT", 1, -1)

	bar.border = bar:CreateTexture(nil, "ARTWORK", nil, 4)
	bar.border:SetAtlas("ui-castingbar-frame")
	bar.border:SetPoint("TOPLEFT", -2, 2)
	bar.border:SetPoint("BOTTOMRIGHT", 2, -2)

	bar.text = bar:CreateFontString(nil, "OVERLAY")
	bar.text:SetFontObject(fonts.bar)
	bar.text:SetPoint("CENTER", 0, 0)
	return bar
end

local function UpdateSkillBar()
	local text, fill = FFF:GetSkillBarText()
	skillBar.text:SetText(text)
	skillBar:SetValue(fill or 0)
end

---------------------------------------------------------------------------
-- List elements
---------------------------------------------------------------------------

local CAP_WIDTH = 12

-- Width of an atlas at its own size, so caps keep their shape when the header's height changes.
local function AtlasWidth(atlas)
	local info = C_Texture.GetAtlasInfo(atlas)
	return info and info.width or CAP_WIDTH
end

local function InitHeader(header, data)
	if not header.Name then
		-- The Reputation header art: left cap, stretched middle, and a right cap carrying the +/-.
		header.Left = header:CreateTexture(nil, "BACKGROUND")
		header.Left:SetAtlas("Options_ListExpand_Left")
		header.Left:SetPoint("TOPLEFT")
		header.Left:SetPoint("BOTTOMLEFT")
		header.Left:SetWidth(AtlasWidth("Options_ListExpand_Left"))
		header.Right = header:CreateTexture(nil, "BACKGROUND")
		header.Right:SetPoint("TOPRIGHT")
		header.Right:SetPoint("BOTTOMRIGHT")
		header.Highlight = header:CreateTexture(nil, "HIGHLIGHT")
		header.Highlight:SetAllPoints()
		header.Highlight:SetColorTexture(1, 1, 1, 0.06)
		header.Middle = header:CreateTexture(nil, "BACKGROUND")
		header.Middle:SetAtlas("_Options_ListExpand_Middle")
		header.Middle:SetPoint("TOPLEFT", header.Left, "TOPRIGHT")
		header.Middle:SetPoint("BOTTOMRIGHT", header.Right, "BOTTOMLEFT")
		header.Name = header:CreateFontString(nil, "OVERLAY")
		header.Name:SetFontObject(fonts.header)
		header.Name:SetJustifyH("LEFT")
		header.Name:SetWordWrap(false)
		header.Name:SetPoint("LEFT", 10, 0)
		header.Name:SetPoint("RIGHT", header.Right, "LEFT")
		header:SetScript("OnClick", function(self)
			local collapsed = Collapsed()
			collapsed[self.sectionID] = not collapsed[self.sectionID] or nil
			FFF:RefreshLog()
		end)
	end
	header.sectionID = data.id
	header.Name:SetText(data.title)
	-- The right cap shows + when collapsed, - when open (as on the Reputation headers).
	local cap = data.collapsed and "Options_ListExpand_Right" or "Options_ListExpand_Right_Expanded"
	header.Right:SetAtlas(cap)
	header.Right:SetWidth(AtlasWidth(cap))
end

local function RowText(row, justify)
	local text = row:CreateFontString(nil, "OVERLAY")
	text:SetFontObject(fonts.text)
	text:SetJustifyH(justify)
	text:SetWordWrap(false)
	return text
end

-- One label + value pair between two x offsets from the row's left and right edges (a value of
-- nil leaves the label the whole width).
-- Stat rows (data.stat) keep the label whole and shorten a long value; other rows (catches: item
-- name and weight) keep the value whole and shorten the text on the left.
local function PlaceCell(row, label, value, data, leftAnchor, leftX, rightAnchor, rightX)
	label:ClearAllPoints()
	value:ClearAllPoints()
	label:SetText(data.left or "")
	value:SetText(data.right or "")
	label:SetPoint("LEFT", row, leftAnchor, leftX, 0)
	-- extra stays whole at the right edge; the value ends just left of it.
	local extra = row.Extra
	if extra then
		extra:ClearAllPoints()
		extra:SetText(data.extra or "")
		extra:SetShown(data.extra ~= nil)
		if data.extra then
			extra:SetPoint("RIGHT", row, rightAnchor, rightX, 0)
			extra:SetWidth((extra:GetUnboundedStringWidth() or 0) + 1)
		end
	end
	if data.extra and extra then
		value:SetPoint("RIGHT", extra, "LEFT", -8, 0)
	else
		value:SetPoint("RIGHT", row, rightAnchor, rightX, 0)
	end
	if data.stat and data.right then
		-- "Label: value", the value left-justified after its label like the two-column rows;
		-- any extra (a bonus, a timer) stays right-justified at the edge.
		label:SetWidth((label:GetUnboundedStringWidth() or 0) + 1)
		value:SetPoint("LEFT", label, "RIGHT", 8, 0)
		value:SetJustifyH("LEFT")
	else
		value:SetJustifyH("RIGHT") -- frames are reused between row kinds
		label:SetWidth(0)
		label:SetPoint("RIGHT", value, "LEFT", data.right and -8 or 0, 0)
	end
	label:Show()
	value:Show()
end

local function InitRow(row, data)
	if not row.Left then
		row.Left, row.Right = RowText(row, "LEFT"), RowText(row, "RIGHT")
		row.Left2, row.Right2 = RowText(row, "LEFT"), RowText(row, "RIGHT")
		row.Extra = RowText(row, "RIGHT")
		row.Stripe = row:CreateTexture(nil, "BACKGROUND")
		row.Stripe:SetAtlas(STRIPE_ATLAS)
		row.Stripe:SetAlpha(STRIPE_ALPHA)
		row.Stripe:SetAllPoints()
	end
	row.Stripe:SetShown(data.stripe == true)
	if data.cells then
		-- Two columns split at the middle, each "Label: value" left-justified (the value follows
		-- its label after a space rather than sitting at the column's right edge).
		for i, cell in ipairs(data.cells) do
			local text = i == 1 and row.Left or row.Left2
			local unused = i == 1 and row.Right or row.Right2
			PlaceCell(row, text, unused, { left = cell.right and (cell.left .. " " .. cell.right) or cell.left },
				i == 1 and "LEFT" or "CENTER", i == 1 and ROW_INDENT or COLUMN_GAP / 2,
				i == 1 and "CENTER" or "RIGHT", i == 1 and -COLUMN_GAP / 2 or -ROW_PAD)
			unused:Hide()
		end
		row.Extra:Hide()
	else
		PlaceCell(row, row.Left, row.Right, data, "LEFT", ROW_INDENT, "RIGHT", -ROW_PAD)
		row.Left2:Hide()
		row.Right2:Hide()
	end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	UpdateSkillBar()
	frame.spotTitle:SetText(FFF:GetLogTitle())
	local collapsed = Collapsed()
	local elements = {}
	for _, section in ipairs(FFF:GetLogSections()) do
		local isCollapsed = collapsed[section.id] == true
		elements[#elements + 1] = { header = true, id = section.id, title = section.title, collapsed = isCollapsed }
		if not isCollapsed then
			for i, row in ipairs(section.rows) do
				elements[#elements + 1] = { left = row.left, right = row.right, extra = row.extra, cells = row.cells, stat = row.stat, stripe = i % 2 == 0 }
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

-- Applies lock, fonts and sizes from settings. Options.lua calls this when one changes. The fonts
-- take their sizes through Style:Refresh, whose core.STYLE_CHANGED lays the log out (below).
function FFF:ApplyLogSettings()
	Style:Refresh()
end

-- Lays the log out for the fonts in use: after a log setting changes, or the XpieUI font does.
local function LayOut()
	if not frame then
		return
	end
	local log = LogSettings()
	local m = Metrics()
	skillBar:SetHeight(m.bar)
	frame.spotTitle:ClearAllPoints()
	frame.spotTitle:SetPoint("TOPLEFT", TITLE_SIDE, -m.titleTop)
	frame.spotTitle:SetPoint("TOPRIGHT", -TITLE_SIDE, -m.titleTop)
	frame.spotTitle:SetHeight(m.title)
	local color = log.spotColor or FFF.LOG_SPOT_COLOR
	frame.spotTitle:SetTextColor(color.r, color.g, color.b)
	-- The list starts below the bar; at default sizes that's where ButtonFrameTemplate puts its inset.
	if frame.Inset then
		frame.Inset:SetPoint("TOPLEFT", 4, -(m.titleTop + m.title + 4))
	end
	resizeButton:SetShown(not log.locked)
	Refresh()
end
FFF:On("core.STYLE_CHANGED", LayOut)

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

	-- Left of the close button: keep the session running while you travel between spots.
	-- Closing the log by hand ends fishing mode (the log closing itself when a session ends doesn't
	-- come through here).
	frame.CloseButton:HookScript("OnClick", function()
		if FFF:IsFishingModeActive() then
			FFF:SetFishingMode(false)
		end
	end)

	-- Same parent and layer as the close button: the window's border is drawn above its other children.
	local travel = CreateFrame("CheckButton", nil, frame.CloseButton:GetParent() or frame, "UICheckButtonTemplate")
	travel:SetFrameLevel(frame.CloseButton:GetFrameLevel())
	travel:SetSize(22, 22)
	travel:SetPoint("RIGHT", frame.CloseButton, "LEFT", -2, 0)
	travel:SetChecked(LogSettings().travel == true)
	travel:SetScript("OnClick", function(button)
		LogSettings().travel = button:GetChecked() and true or nil
		Refresh()
	end)
	travel:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Check here to leave the fishing log running while you travel."], 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	travel:SetScript("OnLeave", GameTooltip_Hide)
	frame.travel = travel

	-- The skill bar sits where the Reputation window has its filter dropdown.
	skillBar = CreateSkillBar(frame)

	-- Where you're fishing, full width under the bar.
	frame.spotTitle = frame:CreateFontString(nil, "OVERLAY")
	frame.spotTitle:SetFontObject(fonts.header)
	frame.spotTitle:SetJustifyH("CENTER")
	frame.spotTitle:SetWordWrap(false)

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
		-- Headers and rows need different templates: the list recycles frames per template, and a
		-- header's Left (a texture) must never come back as a row's Left (text).
		if data.header then
			factory("Button", InitHeader)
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

FFF:On("core.ITEMS_LOADED", Refresh)
FFF:On("STATUS_CHANGED", Refresh)
