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
local lureAppliedAt -- GetTime() of the last lure you applied (auto-lure waits a moment after one)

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

-- The slot holding your fishing pole: the profession tool slot, or an old pole in the main hand.
local function PoleSlot()
	local tool, mainHand = PoleSlots()
	if tool and GetInventoryItemID("player", tool) then
		return tool
	end
	local item = GetInventoryItemID("player", mainHand)
	if item then
		local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(item)
		if class == Enum.ItemClass.Weapon and subclass == Enum.ItemWeaponSubclass.Fishingpole then
			return mainHand
		end
	end
	return nil
end

-- Your skill level on a fishing line, 0 if unlearned. Line 356 is Fishing itself: lures that
-- require it (Nightcrawlers: Fishing 50) are checked against the higher of what the game reports
-- for 356 and your best expansion line. How the game measures that isn't documented; /fff debug
-- prints both numbers so it can be checked in game.
local FISHING = 356
local function LineLevel(line)
	local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(line)
	return info and info.skillLevel or 0
end

function FFF:GetFishingLevel(line)
	if line ~= FISHING then
		return LineLevel(line)
	end
	local best = LineLevel(FISHING)
	for _, expansionLine in pairs(self.FISHING_SKILL_LINES) do
		best = math.max(best, LineLevel(expansionLine))
	end
	return best
end

-- Whether your fishing skill is high enough for a lure item (Data/Lures.lua LURE_REQUIREMENTS).
function FFF:CanUseLure(item)
	local need = self.LURE_REQUIREMENTS[item]
	return not need or self:GetFishingLevel(need.line) >= need.rank
end

-- The equipped pole: { item = itemID, slot = n, skill = n (its own fishing bonus), line = n|nil }
-- or nil. The bonus comes from the pole's equip effect (Data/Lures.lua FISHING_GEAR).
function FFF:GetPole()
	local slot = PoleSlot()
	if not slot then
		return nil
	end
	local item = GetInventoryItemID("player", slot)
	local gear = self.FISHING_GEAR[item]
	return { item = item, slot = slot, skill = gear and gear.skill or 0, line = gear and gear.line }
end

-- Auto-lure: the lure the fishing key should apply now, or nil.
--   { item = itemID, skill = n, slot = pole inventory slot }
-- Only when the setting is on, a pole is equipped and it has no lure. Picks the bag lure with the
-- most skill for this zone that your fishing skill lets you use: lures tied to one expansion's line (Khaz Algar, Midnight) count only
-- there. Equippable lures (the fishing hats) are left out: the secure button would equip them
-- instead of using them. Lures on cooldown are skipped, and none is offered for a few seconds
-- after one was applied, so a press while the enchant arrives doesn't spend a second lure.
local AFTER_APPLY_SECONDS = 5
function FFF:GetAutoLure()
	if not self.db.settings.autoLure or self:GetLure() then
		return nil
	end
	if lureAppliedAt and GetTime() - lureAppliedAt < AFTER_APPLY_SECONDS then
		return nil
	end
	local slot = PoleSlot()
	if not slot then
		return nil
	end
	local map = C_Map.GetBestMapForUnit("player")
	local expansion = map and self.ZONE_EXPANSION[self.GetZoneMapID(map)]
	local zoneLine = expansion and self.FISHING_SKILL_LINES[expansion]
	local best
	for _, lure in pairs(self.LURE_ENCHANTS) do
		local skill = (lure.line == nil or lure.line == zoneLine) and lure.skill or 0
		if skill > 0 and (not best or skill > best.skill) then
			for _, item in ipairs(lure.items) do
				if C_Item.GetItemCount(item) > 0 and not C_Item.IsEquippableItem(item) and self:CanUseLure(item) then
					local start, duration = C_Container.GetItemCooldown(item)
					if not (start and start > 0 and duration and duration > 1.5) then
						best = { item = item, skill = skill, slot = slot }
						break
					end
				end
			end
		end
	end
	return best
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
				lureAppliedAt = GetTime()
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
-- gear is the skill modifier minus an active lure and the pole's own bonus (both shown on their own
-- lines), when they raise this line.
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
	local pole = self:GetPole()
	if pole and (pole.line == nil or pole.line == line) then
		modifier = modifier - pole.skill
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
