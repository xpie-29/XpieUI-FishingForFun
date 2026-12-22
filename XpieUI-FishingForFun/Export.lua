-- /fff export: learned data as text to copy out of the game, so real catches can go back
-- into the data packs (tools/packs/*.lua). Read-only; nothing is sent anywhere.
--
-- ScrollFrameTemplate is the retail scroll frame with its own scroll bar
-- (Blizzard_SharedXML/SecureUIPanelTemplates.xml, 12.1.7).
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local L = ns.L

local POOL_BOBBER = 35591

local function SortedKeys(t)
	local keys = {}
	for k in pairs(t) do
		keys[#keys + 1] = k
	end
	table.sort(keys)
	return keys
end

local function Counts(t)
	local parts = {}
	for _, k in ipairs(SortedKeys(t)) do
		parts[#parts + 1] = ("[%d] = %d"):format(k, t[k])
	end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

-- The export text. Names in comments are the client's, for reading only.
function FFF:BuildExport()
	local db = self.db
	local lines = {
		("-- %s export, %s, version %s"):format(self.title, date("%Y-%m-%d %H:%M"), self.version),
		"-- fish[itemID] = { pack, count, zones = { [uiMapID] = times }, pools = { [gameObjectID] = times } }",
		"-- zones are the maps where you caught it; pools leave out the plain bobber (35591).",
		"return {",
	}
	local items = {}
	for itemID in pairs(db.collection) do
		if self.IsFish(itemID) then
			items[#items + 1] = itemID
		end
	end
	table.sort(items)

	for _, itemID in ipairs(items) do
		local pools = {}
		for object, caught in pairs(db.learned.pools) do
			if object ~= POOL_BOBBER and caught[itemID] then
				pools[object] = caught[itemID]
			end
		end
		local fish = self.fish[itemID]
		lines[#lines + 1] = ("\t[%d] = { pack = %s, count = %d, zones = %s, pools = %s }, -- %s"):format(
			itemID, fish and ("%q"):format(fish.packId) or "nil", db.collection[itemID].count,
			Counts(db.learned.zones[itemID] or {}), Counts(pools), C_Item.GetItemNameByID(itemID) or "?")
	end
	lines[#lines + 1] = "}"
	return table.concat(lines, "\n")
end

local frame, editBox

local function Create()
	frame = CreateFrame("Frame", "XpieFFF_ExportFrame", UIParent, "BackdropTemplate")
	frame:SetSize(560, 380)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	frame:SetBackdropColor(0, 0, 0, 0.9)
	frame:SetBackdropBorderColor(0.2, 0.6, 0.8, 0.8)
	table.insert(UISpecialFrames, "XpieFFF_ExportFrame")

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 10, -10)
	title:SetText(L["Export: press Ctrl+C to copy"])

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)

	local scroll = CreateFrame("ScrollFrame", nil, frame, "ScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 10, -34)
	scroll:SetPoint("BOTTOMRIGHT", -30, 10)

	editBox = CreateFrame("EditBox", nil, scroll)
	editBox:SetMultiLine(true)
	editBox:SetAutoFocus(false)
	editBox:SetFontObject("ChatFontSmall")
	editBox:SetWidth(510)
	editBox:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)
	-- Read-only: any typing puts the export text back.
	editBox:SetScript("OnTextChanged", function(box, userInput)
		if userInput then
			box:SetText(frame.text)
			box:HighlightText()
		end
	end)
	scroll:SetScrollChild(editBox)
end

function FFF:ShowExport(text)
	if not frame then
		Create()
	end
	frame.text = text or self:BuildExport()
	editBox:SetText(frame.text)
	frame:Show()
	editBox:SetFocus()
	editBox:HighlightText()
end
