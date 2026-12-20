-- Rough session log window (Phase 1 placeholder look; final styling is Jeremy's call).
-- Shows the active session, or the last finished one: time, casts, fish, fish/hour,
-- catches by fish and spots ranked for the session. Weights and value come later.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local WIDTH = 250
local PADDING = 10
local MAX_FISH_LINES = 10
local MAX_SPOT_LINES = 5

local frame, body, ticker

local function FormatDuration(seconds)
	seconds = math.max(0, math.floor(seconds))
	local h = math.floor(seconds / 3600)
	local m = math.floor(seconds % 3600 / 60)
	local s = seconds % 60
	if h > 0 then
		return ("%d:%02d:%02d"):format(h, m, s)
	end
	return ("%d:%02d"):format(m, s)
end

local function ItemText(itemID)
	local name = C_Item.GetItemNameByID(itemID)
	if not name then
		-- Not cached yet; GET_ITEM_INFO_RECEIVED refreshes the window.
		C_Item.RequestLoadItemDataByID(itemID)
		return ("item:%d"):format(itemID)
	end
	local quality = C_Item.GetItemQualityByID(itemID)
	local color = quality and ITEM_QUALITY_COLORS[quality]
	return color and (color.hex .. name .. "|r") or name
end

local function BuildText()
	local s = FFF:GetLatestSession()
	if not s then
		return L["No fishing sessions yet. Cast to start one."]
	end
	local stats = FFF:GetSessionStats(s)
	local lines = {}
	local function Add(text)
		lines[#lines + 1] = text
	end

	Add(s.ended and ("|cff999999" .. L["Last session (ended)"] .. "|r") or ("|cff33ff33" .. L["Fishing"] .. "|r"))
	Add(L["Time: %s"]:format(FormatDuration(stats.duration)))
	Add(L["Casts: %d   Fish: %d"]:format(stats.casts, stats.fish))
	if stats.perHour then
		Add(L["Fish/hour: %.0f"]:format(stats.perHour))
	end

	if #stats.byItem > 0 then
		Add(" ")
		Add("|cffffd100" .. L["Catches"] .. "|r")
		for i = 1, math.min(#stats.byItem, MAX_FISH_LINES) do
			local entry = stats.byItem[i]
			Add(("%d x %s"):format(entry.count, ItemText(entry.item)))
		end
		if #stats.byItem > MAX_FISH_LINES then
			Add(L["...and %d more"]:format(#stats.byItem - MAX_FISH_LINES))
		end
	end

	if #stats.bySpot > 0 then
		Add(" ")
		Add("|cffffd100" .. L["Spots"] .. "|r")
		for i = 1, math.min(#stats.bySpot, MAX_SPOT_LINES) do
			local entry = stats.bySpot[i]
			Add(("%d. %s (%d)"):format(i, entry.spot, entry.count))
		end
	end

	return table.concat(lines, "\n")
end

local function Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	body:SetText(BuildText())
	frame:SetHeight(body:GetStringHeight() + PADDING * 2 + 22)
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
	-- Ticks only while visible with an active session, to keep the clock moving.
	if not ticker then
		ticker = C_Timer.NewTicker(1, function()
			if FFF.session then
				Refresh()
			end
		end)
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

	body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
	body:SetWidth(WIDTH - PADDING * 2)
	body:SetJustifyH("LEFT")
	body:SetJustifyV("TOP")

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
FFF:On("SESSION_END", Refresh)

function FFF:GET_ITEM_INFO_RECEIVED()
	Refresh()
end
FFF:RegisterEvent("GET_ITEM_INFO_RECEIVED")
