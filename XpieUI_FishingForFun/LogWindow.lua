-- Rough session log window (placeholder look; final styling is Jeremy's call).
-- Shows the active session, or the last finished one, as rows with an optional right column:
--   status, time, casts, fish, fish/hour
--   lure (always), then fishing skill and gear bonus when there's data (Status.lua)
--   catches by fish with the heaviest of each, and spots ("Zone: Subzone") ranked by catches.
-- Value comes later.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local WIDTH = 270
local PADDING = 10
local ROW_HEIGHT = 14
local RIGHT_WIDTH = 70
local MAX_FISH_LINES = 10
local MAX_SPOT_LINES = 5

local GOLD = "|cffffd100"
local GRAY = "|cff999999"

local frame, ticker
local rows = {}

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

-- The log as rows: { left = text, right = text|nil }. A row with only " " is a gap.
function FFF:GetLogLines()
	local lines = {}
	local function Add(left, right)
		lines[#lines + 1] = { left = left, right = right }
	end

	local s = self:GetLatestSession()
	local stats = s and self:GetSessionStats(s)
	if not s then
		Add(GRAY .. L["No fishing sessions yet. Cast to start one."] .. "|r")
	else
		Add(s.ended and (GRAY .. L["Last session (ended)"] .. "|r") or ("|cff33ff33" .. L["Fishing"] .. "|r"))
		Add(L["Time"], FormatDuration(stats.duration))
		Add(L["Casts"], tostring(stats.casts))
		Add(L["Fish"], tostring(stats.fish))
		if stats.perHour then
			Add(L["Fish/hour"], ("%.0f"):format(stats.perHour))
		end
	end

	-- Lure always shows; skill and gear only when the game gives us something to show.
	local lure = self:GetLure()
	if lure then
		local name = lure.item and ItemText(lure.item) or L["Lure"]
		Add(L["Lure: %s (+%d)"]:format(name, lure.skill), lure.remaining and FormatDuration(lure.remaining) or nil)
	else
		Add(L["Lure"], GRAY .. L["None"] .. "|r")
	end
	local skill = self:GetFishingSkill()
	if skill then
		Add(skill.name or L["Fishing"], ("%d / %d"):format(skill.level, skill.max))
		if skill.gear > 0 then
			Add(L["Gear bonus"], ("+%d"):format(skill.gear))
		end
	end

	if stats and #stats.byItem > 0 then
		Add(" ")
		Add(GOLD .. L["Catches"] .. "|r")
		for i = 1, math.min(#stats.byItem, MAX_FISH_LINES) do
			local entry = stats.byItem[i]
			Add(("%d x %s"):format(entry.count, ItemText(entry.item)),
				entry.best and (GRAY .. self.FormatWeight(entry.best) .. "|r") or nil)
		end
		if #stats.byItem > MAX_FISH_LINES then
			Add(GRAY .. L["...and %d more"]:format(#stats.byItem - MAX_FISH_LINES) .. "|r")
		end
	end

	if stats and #stats.bySpot > 0 then
		Add(" ")
		Add(GOLD .. L["Spots"] .. "|r")
		for i = 1, math.min(#stats.bySpot, MAX_SPOT_LINES) do
			local entry = stats.bySpot[i]
			Add(("%d. %s"):format(i, entry.spot), tostring(entry.count))
		end
	end
	return lines
end

local function Row(i)
	local row = rows[i]
	if not row then
		row = {}
		row.left = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.left:SetJustifyH("LEFT")
		row.left:SetWordWrap(false)
		row.right = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.right:SetJustifyH("RIGHT")
		row.right:SetWordWrap(false)
		local y = -(PADDING + 22 + (i - 1) * ROW_HEIGHT)
		row.left:SetPoint("TOPLEFT", PADDING, y)
		row.right:SetPoint("TOPRIGHT", -PADDING, y)
		row.right:SetWidth(RIGHT_WIDTH)
		rows[i] = row
	end
	return row
end

local function Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	local lines = FFF:GetLogLines()
	for i, line in ipairs(lines) do
		local row = Row(i)
		row.left:SetText(line.left)
		row.left:SetWidth(WIDTH - PADDING * 2 - (line.right and (RIGHT_WIDTH + 4) or 0))
		row.right:SetText(line.right or "")
		row.left:Show()
		row.right:Show()
	end
	for i = #lines + 1, #rows do
		rows[i].left:Hide()
		rows[i].right:Hide()
	end
	frame:SetHeight(PADDING * 2 + 22 + #lines * ROW_HEIGHT)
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
	frame = CreateFrame("Frame", "XpieFFF_LogFrame", UIParent, "BackdropTemplate")
	frame:SetWidth(WIDTH)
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
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	frame:SetBackdropColor(0, 0, 0, 0.65)
	frame:SetBackdropBorderColor(0.2, 0.6, 0.8, 0.8)

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", PADDING, -PADDING)
	title:SetText(L["Session log"])

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	close:SetScale(0.8)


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
