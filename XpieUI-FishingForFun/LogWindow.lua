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
-- The window (place, size, lock, corner grip) is XpieUI: Core's Window, and the sections list its
-- StatsList: Reputation-style headers and stats-pane rows ("Label: value", every other row striped).
-- Labels stay white here (the stats pane's are gold): gold is for the headers.
-- Header, text and bar font sizes and line spacing are settings (Options.lua).
-- Text follows the XpieUI font (XpieUI: Core's Style lib: the XpieUI settings page's Font and Text
-- size), so the log's own sizes are sizes at the default Text size, with its offset added on top.
--
-- Templates and atlases checked against Blizzard's 12.1.7 UI source (Blizzard_SharedXML
-- SharedUIPanelTemplates.xml, Blizzard_UIPanels_Game ReputationFrame.xml, and
-- Blizzard_UIPanels_Game CastingBarFrame.xml).
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local L = ns.L

local WIDTH, HEIGHT = 330, 440
FFF.LOG_MIN_WIDTH, FFF.LOG_MIN_HEIGHT = 260, 200
FFF.LOG_MAX_WIDTH, FFF.LOG_MAX_HEIGHT = 600, 900
FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX = 8, 20
FFF.LOG_SPACING_MIN, FFF.LOG_SPACING_MAX = 0, 16
local BAR_LEFT, BAR_RIGHT, BAR_TOP = 66, 14, 30 -- clear of the portrait circle and the close button
local TITLE_SIDE = 12 -- the spot title runs the full width under the bar
FFF.LOG_CATCHES_MIN, FFF.LOG_CATCHES_MAX = 1, 20
FFF.LOG_SPOT_COLOR = { r = 1, g = 0.82, b = 0 } -- default spot title color: GameFontNormal's gold
local FISHING_ICON = 4620674 -- the fishing profession icon (SkillLine.SpellIconFileID)

local GRAY = "|cff999999"

local Window = XpieUI:Lib("Window", 1)
local StatsList = XpieUI:Lib("StatsList", 1)
local StandingBar = XpieUI:Lib("StandingBar", 1)
-- The rank bar (Jeremy): fixed at the bottom of the log, under the list, no header. The game's reputation
-- bar look; it fills with your XP toward the next rank's total, and hovering shows that rank, the XP and its
-- gates (Ranks.lua).
local RANK_BAR_LEFT, RANK_BAR_RIGHT, RANK_BAR_BOTTOM = 10, 22, 6 -- right: clear of the resize grip
local RANK_BAR_SPACE = RANK_BAR_BOTTOM + 17 + 4                     -- the list's inset ends this far up
-- Your title (Jeremy): over the rank bar, with room to breathe, a gold flourish under it (the Mythic+ rank
-- line's divider). Only there once you have one; the list gives up the room.
-- Jeremy (in game): a smaller font, two lines when it doesn't fit the log's width, and a plain line under it,
-- the one the game draws under an Options page's title.
local TITLE_LINE = 15        -- GameFontNormalMed2 is 14
local TITLE_SPACE = 10 + 1 + 5 + 8 -- rank bar gap, divider, gap to the text, room above it (plus the lines)
local TITLE_DIVIDER = "Options_HorizontalDivider" -- 630 x 1, stretched to the log's width
local TITLE_DIVIDER_INSET = 24
local frame, list, skillBar, ticker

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

local function LineSpacing()
	return Size(LogSettings().lineSpacing, FFF.LOG_SPACING_MIN, FFF.LOG_SPACING_MAX, 8)
end

-- Sizes in use above the list, from the fonts (the list's own line heights are StatsList's: font plus
-- line spacing). The bar grows with its font.
local function Metrics()
	local m = {
		bar = math.max(16, FontSize("bar") + 6),
		-- The spot title sits below the bar (and the portrait circle) and uses the header font.
		title = FontSize("header") + 6,
	}
	m.titleTop = BAR_TOP + math.max(22, m.bar + 4) + 4
	return m
end

local FormatDuration = XpieUI:Lib("Format", 1).Duration
local Format = XpieUI:Lib("Format", 1)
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

local Label = StatsList.Label -- "Pole:" (Blizzard's STAT_FORMAT)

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
				right = entry.best and self.TierWeight(entry.best, entry.tier) or nil }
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
-- Value is the vendor sell price, used only for this order (catch value is out of scope; HANDOFF §2).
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
-- Window
---------------------------------------------------------------------------

local function UpdateRankBar()
	local progress = FFF:GetRankProgress()
	if progress.next then
		frame.rankBar:SetProgress(progress.xp, progress.xpNeed, "green")
	else
		frame.rankBar:SetProgress(1, 1, "yellow")
	end
	frame.rankBar:SetText(FFF:GetRankBarText(progress))
end

-- "+N XP" over the middle of the rank bar after a catch (Jeremy): fades in, stays a moment, fades out. Another
-- catch while it shows adds to it and starts it over. Not in chat.
local XP_FADE_IN, XP_HOLD, XP_FADE_OUT = 0.25, 1.5, 0.75
local function XPPopupOnUpdate(popup, elapsed)
	popup.t = popup.t + elapsed
	local t = popup.t
	if t < XP_FADE_IN then
		popup:SetAlpha(t / XP_FADE_IN)
	elseif t < XP_FADE_IN + XP_HOLD then
		popup:SetAlpha(1)
	elseif t < XP_FADE_IN + XP_HOLD + XP_FADE_OUT then
		popup:SetAlpha(1 - (t - XP_FADE_IN - XP_HOLD) / XP_FADE_OUT)
	else
		popup:Hide()
	end
end

local function ShowXPGain(xp)
	if not (frame and frame:IsShown() and frame.rankBar:IsShown()) then
		return
	end
	local popup = frame.xpPopup
	popup.amount = (popup:IsShown() and popup.amount or 0) + xp
	popup.Text:SetText(L["+%s XP"]:format(Format.Number(popup.amount)))
	popup.t = popup:IsShown() and math.min(popup.t, XP_FADE_IN) or 0
	popup:SetAlpha(popup.t / XP_FADE_IN)
	popup:Show()
end
FFF:On("XP_GAINED", function(_, xp) ShowXPGain(xp) end)

-- Shows or hides your title and the rank bar, and gives the list back its room without them. With the
-- trophy, rank and title system off, the log is the plain window it was (the template's own inset bottom).
local function UpdateTitle()
	local on = FFF:TrophiesEnabled()
	local text, _, twoLines
	if on then
		text, _, twoLines = FFF:GetShownTitle()
	end
	frame.rankBar:SetShown(on)
	-- One line if it fits between the log's sides, otherwise its two-line form.
	local lines = 1
	frame.playerTitle:SetText(text or "")
	local room = (frame:GetWidth() or 0) - 2 * RANK_BAR_LEFT
	local width = frame.playerTitle.GetUnboundedStringWidth and frame.playerTitle:GetUnboundedStringWidth() or 0
	if text and twoLines and room > 0 and width > room then
		frame.playerTitle:SetText(twoLines)
		lines = 2
	end
	frame.playerTitle:SetShown(text ~= nil)
	frame.titleDivider:SetShown(text ~= nil)
	if not frame.Inset then
		return
	end
	if on then
		frame.Inset:SetPoint("BOTTOMRIGHT", -6, RANK_BAR_SPACE + (text and TITLE_SPACE + lines * TITLE_LINE or 0))
	elseif ButtonFrameTemplate_HideButtonBar then
		ButtonFrameTemplate_HideButtonBar(frame)
	end
end

local function Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	UpdateSkillBar()
	UpdateRankBar()
	UpdateTitle()
	frame.spotTitle:SetText(FFF:GetLogTitle())
	list:SetSections(FFF:GetLogSections())
end

function FFF:RefreshLog()
	Refresh()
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
		frame.Inset:SetPoint("BOTTOMRIGHT", -6, RANK_BAR_SPACE)
	end
	frame:ApplyLock()
	Refresh()
end
FFF:On("core.STYLE_CHANGED", LayOut)

function FFF:ResetLogWindow()
	local log = LogSettings()
	log.point, log.relativePoint, log.x, log.y, log.width, log.height = nil, nil, nil, nil, nil, nil
	if frame then
		frame:ResetPlace()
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
	frame = Window:Create("XpieFFF_LogFrame", {
		title = L["Fishing log"], portrait = FISHING_ICON,
		width = WIDTH, height = HEIGHT,
		minWidth = FFF.LOG_MIN_WIDTH, minHeight = FFF.LOG_MIN_HEIGHT, maxWidth = FFF.LOG_MAX_WIDTH, maxHeight = FFF.LOG_MAX_HEIGHT,
		point = { "RIGHT", "RIGHT", -60, 80 },
		saved = LogSettings, -- point, relativePoint, x, y, width, height, locked
	})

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

	frame.rankBar = StandingBar:Create(frame)
	frame.rankBar:SetPoint("BOTTOMLEFT", RANK_BAR_LEFT, RANK_BAR_BOTTOM)
	frame.rankBar:SetPoint("BOTTOMRIGHT", -RANK_BAR_RIGHT, RANK_BAR_BOTTOM)
	frame.rankBar:SetTooltip(function(tooltip) FFF:FillRankTooltip(tooltip) end)

	-- "+N XP": over the bar and its text, its own frame so it fades on its own.
	local popup = CreateFrame("Frame", nil, frame.rankBar)
	popup:SetAllPoints()
	popup:SetFrameLevel(frame.rankBar:GetFrameLevel() + 10)
	popup.Text = popup:CreateFontString(nil, "OVERLAY", "GameFontGreenLarge")
	popup.Text:SetPoint("CENTER", 0, 1)
	popup.amount, popup.t = 0, 0
	popup:SetScript("OnUpdate", XPPopupOnUpdate)
	popup:Hide()
	frame.xpPopup = popup

	frame.titleDivider = frame:CreateTexture(nil, "ARTWORK")
	frame.titleDivider:SetAtlas(TITLE_DIVIDER)
	frame.titleDivider:SetHeight(1)
	frame.titleDivider:SetPoint("BOTTOMLEFT", frame.rankBar, "TOPLEFT", TITLE_DIVIDER_INSET, 10)
	frame.titleDivider:SetPoint("BOTTOMRIGHT", frame.rankBar, "TOPRIGHT", -TITLE_DIVIDER_INSET, 10)
	frame.playerTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalMed2")
	frame.playerTitle:SetPoint("BOTTOM", frame.titleDivider, "TOP", 0, 5)
	frame.playerTitle:SetPoint("LEFT", RANK_BAR_LEFT, 0)
	frame.playerTitle:SetPoint("RIGHT", -RANK_BAR_LEFT, 0)
	frame.playerTitle:SetJustifyH("CENTER")
	frame.playerTitle:SetWordWrap(true)
	frame.playerTitle:SetMaxLines(2)
	-- Resizing the log can change one line to two and back.
	frame:HookScript("OnSizeChanged", function()
		if frame:IsShown() then
			UpdateTitle()
		end
	end)
	frame.playerTitle:Hide()
	frame.titleDivider:Hide()

	list = StatsList:Create(frame.Inset or frame, {
		fonts = fonts, -- header and text (bar is ours)
		spacing = LineSpacing,
		collapsed = Collapsed, -- settings.log.collapsed
		onToggle = Refresh,
	})

	frame:SetScript("OnShow", function()
		StartTicker()
		Refresh()
	end)
	frame:SetScript("OnHide", StopTicker)

	FFF:ApplyLogSettings()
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
FFF:On("ANGLER_UPDATED", Refresh)
FFF:On("TROPHIES_TOGGLED", Refresh)
