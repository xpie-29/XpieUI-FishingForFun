-- Item tooltips: our lines on fish items. Shown for any fish a pack registers, and for
-- unregistered fish once caught. Specimen tiers join in Phase 3.
--
-- TooltipDataProcessor.AddTooltipPostCall(type, fn) calls fn(tooltip, tooltipData) after the
-- tooltip's own lines (Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua, 12.1.7).
-- tooltipData.id is the item ID for item tooltips.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local HEADER_COLOR = { r = 0.2, g = 0.8, b = 1 }

-- DD/MM/YYYY everywhere (tooltips, journal).
function FFF.FormatDate(t)
	return date("%d/%m/%Y", t)
end

function FFF.GetMapName(mapID)
	local info = mapID and C_Map.GetMapInfo(mapID)
	return info and info.name or nil
end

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
		local place = self.GetMapName(best.map)
		lines[#lines + 1] = { L["Personal best"], place
			and L["%s (%s, %s)"]:format(self.FormatWeight(best.w), place, self.FormatDate(best.t))
			or L["%s (%s)"]:format(self.FormatWeight(best.w), self.FormatDate(best.t)) }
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
	tooltip:AddLine(FFF.DISPLAY_NAME, HEADER_COLOR.r, HEADER_COLOR.g, HEADER_COLOR.b)
	for _, line in ipairs(lines) do
		tooltip:AddDoubleLine(line[1], line[2], 1, 0.82, 0, 1, 1, 1)
	end
end

if TooltipDataProcessor and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
end
