-- What the session log shows above the catches: the lure on your pole, your fishing skill for
-- the zone's expansion, and the bonus your gear adds.
--
-- Lures are temporary enchants on the fishing pole (every lure item's spell is "Enchant Item
-- Temporary", client tables). Retail poles sit in the fishing tool slot, which
-- C_Item.GetWeaponEnchantInfo doesn't cover, so this reads
-- C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot) -> { enchantID, remainingTimeMs,
-- chargesRemaining, hasExpirationTime } on the slot named "FishingToolSlot" (Blizzard's profession
-- gear slots, 12.1.7), and the main hand for an old pole.
--
-- Skill: each expansion has its own fishing skill line (Classic Fishing, ..., Midnight Fishing).
-- Data/Zones.lua maps the current zone to its expansion and line, and
-- C_TradeSkillUI.GetProfessionInfoBySkillLineID(line) gives skillLevel, maxSkillLevel and
-- skillModifier.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local fishingToolSlot

local function PoleSlots()
	if fishingToolSlot == nil then
		local ok, slot = pcall(C_PaperDollInfo.GetInventorySlotInfo, "FishingToolSlot")
		fishingToolSlot = ok and slot or false
	end
	return fishingToolSlot, INVSLOT_MAINHAND or 16
end

-- The lure on the pole, or nil:
--   { enchant = enchantID, item = itemID|nil, skill = n, line = skillLineID|nil, remaining = seconds|nil }
-- item is the lure you used last for that enchant, or else the first item that applies it.
function FFF:GetLure()
	local tool, mainHand = PoleSlots()
	for _, slot in ipairs({ tool or mainHand, mainHand }) do
		local info = slot and C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)
		local lure = info and self.LURE_ENCHANTS[info.enchantID]
		if lure then
			local last = self.charDB and self.charDB.lastLure
			return {
				enchant = info.enchantID,
				item = last and last.enchant == info.enchantID and last.item or lure.items[1],
				skill = lure.skill,
				line = lure.line,
				remaining = info.hasExpirationTime and info.remainingTimeMs / 1000 or nil,
			}
		end
	end
	return nil
end

-- Remember which lure item was used, so the log names it exactly (several share one enchant).
function FFF:UNIT_SPELLCAST_SUCCEEDED(unit, castGUID, spellID)
	if self.IsSecret(spellID) or not self.dbWritable then
		return
	end
	local item = self.LURE_SPELLS[spellID]
	if not item then
		return
	end
	for enchant, lure in pairs(self.LURE_ENCHANTS) do
		for _, id in ipairs(lure.items) do
			if id == item then
				self.charDB.lastLure = { enchant = enchant, item = item }
				self:Fire("STATUS_CHANGED")
				return
			end
		end
	end
end
FFF:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

-- Fishing skill for the zone you're in, or nil when the zone or line is unknown or unlearned:
--   { line = skillLineID, name = "Classic Fishing", level = n, max = n, gear = n }
-- gear is the skill modifier minus an active lure that raises this line.
function FFF:GetFishingSkill()
	local map = C_Map.GetBestMapForUnit("player")
	local expansion = map and self.ZONE_EXPANSION[self.GetZoneMapID(map)]
	local line = expansion and self.FISHING_SKILL_LINES[expansion]
	if not line then
		return nil
	end
	local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(line)
	if not info or not info.maxSkillLevel or info.maxSkillLevel <= 0 then
		return nil
	end
	local modifier = info.skillModifier or 0
	local lure = self:GetLure()
	if lure and (lure.line == nil or lure.line == line) then
		modifier = modifier - lure.skill
	end
	return {
		line = line,
		name = info.professionName ~= "" and info.professionName or nil,
		level = info.skillLevel,
		max = info.maxSkillLevel,
		gear = math.max(0, modifier),
		rawModifier = info.skillModifier,
	}
end

-- Skill ups and gear changes refresh the log right away (it also ticks every second).
function FFF:SKILL_LINES_CHANGED()
	self:Fire("STATUS_CHANGED")
end
FFF:RegisterEvent("SKILL_LINES_CHANGED")

function FFF:PLAYER_EQUIPMENT_CHANGED()
	self:Fire("STATUS_CHANGED")
end
FFF:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
