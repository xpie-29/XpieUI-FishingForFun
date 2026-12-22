-- Item tooltips: our lines on fish items, after a blank line and with no addon title or real-world date (they break immersion). Shown for any fish a pack registers, and for
-- unregistered fish once caught.
--
-- TooltipDataProcessor.AddTooltipPostCall(type, fn) calls fn(tooltip, tooltipData) after the
-- tooltip's own lines (Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua, 12.1.7).
-- tooltipData.id is the item ID for item tooltips.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 1)
local L = ns.L

-- Lines as { left, right } pairs, or nil when there's nothing to add. Separate from the
-- tooltip so tests can read it.
function FFF:GetTooltipLines(itemID)
	local registered = self.fish[itemID]
	local entry = self.db and self.db.collection[itemID]
	if not (registered or entry) or not self.IsFish(itemID) then
		return nil
	end
	local lines = {}
	local record = self.db.records[itemID]
	if record and record.best then
		local best = record.best
		local place = Map.GetMapName(best.map)
		-- Where, not when: a real-world date breaks immersion.
		lines[#lines + 1] = { L["Personal best"], place
			and L["%s (%s)"]:format(self.FormatWeight(best.w), place)
			or self.FormatWeight(best.w) }
	end
	if record and record.tier then
		lines[#lines + 1] = { L["Best specimen"], self.ColorByTier(record.tier, self.GetTierName(record.tier)) }
	end
	if self:IsSpecialist(itemID) and self:TrophiesEnabled() then
		lines[#lines + 1] = { L["Title"], self:GetSpecialistName(itemID) or "" }
	end
	local min, max = self.GetWeightRange(itemID)
	if min then
		lines[#lines + 1] = { L["Weight range"], L["%s to %s"]:format(self.FormatWeight(min), self.FormatWeight(max)) }
	end
	lines[#lines + 1] = { L["Times caught"], tostring(entry and entry.count or 0) }
	return lines
end

local function OnItemTooltip(tooltip, data)
	if not FFF.db or not data or FFF.IsSecret(data.id) or type(data.id) ~= "number" then
		return
	end
	local lines = FFF:GetTooltipLines(data.id)
	if not lines then
		return
	end
	tooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		tooltip:AddDoubleLine(line[1], line[2], 1, 0.82, 0, 1, 1, 1)
	end
end

if TooltipDataProcessor and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
end
