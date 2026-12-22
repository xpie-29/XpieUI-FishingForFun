-- Fish weights. They're our own invention, not game data: see docs/WEIGHTS.md.
--
-- Every fish belongs to a size class with a weight range in pounds. A pack can override the
-- range per fish with weight = { min = n, max = n }. A catch rolls
--     weight = min + (max - min) * u ^ SKEW,   u uniform in [0, 1)
-- so light fish are common and the top of the range is rare. With SKEW 2.5, half of all
-- catches land in the bottom 18% of the range, one in ten above 77% of it, and about one
-- in 60 in the top 4%. (P(weight fraction > f) = 1 - f ^ (1 / SKEW).)
--
-- Specimen tiers come from the weight, like a real trophy citation: a fish heavy enough for its
-- species earns a tier on the game's item quality ladder (1 Common, 2 Uncommon, 3 Rare, 4 Epic,
-- 5 Legendary). Each tier starts at the weight fraction that SPECIMEN_CHANCE[tier] percent of
-- catches reach. The top band, Legendary, only exists in the species' native waters: elsewhere a roll
-- that lands there is folded back into the Epic band, so Epic keeps its odds and the heaviest
-- fish of a species always has its best tier.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local L = ns.L

FFF.SIZE_CLASSES = {
	small  = { min = 0.1, max = 2.5 },
	medium = { min = 0.5, max = 10 },
	large  = { min = 3,   max = 35 },
	huge   = { min = 15,  max = 120 },
}
FFF.WEIGHT_SKEW = 2.5

-- Chance in percent that a catch reaches this tier or better (a single fish; Legendary only in
-- native waters). Tune here: nothing else needs to change. History in docs/WEIGHTS.md.
FFF.SPECIMEN_CHANCE = {
	[2] = 33,   -- Uncommon, about 1 in 3
	[3] = 13,   -- Rare, about 1 in 8 (was 10, Jeremy's first playtest, 2026-12-21)
	[4] = 5.5,  -- Epic, about 1 in 18 (was 2.5)
	[5] = 0.33, -- Legendary, about 1 in 300, native waters only
}
FFF.CITATION_TIER = 3 -- Rare or better is a citation
FFF.LEGENDARY = 5

-- Fishing loot that isn't in any pack counts as a fish when the client calls it a cooking
-- trade good (Trade Goods / Cooking: Item class 7, subclass 8), the class raw fish use.
-- Junk (Old Boot, Weeds...) is Miscellaneous and isn't a fish.
local TRADE_GOODS, COOKING = 7, 8

function FFF.IsFish(itemID)
	local fish = FFF.fish[itemID]
	if fish then
		return not fish.junk
	end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
	return classID == TRADE_GOODS and subclassID == COOKING
end

-- Weight range in pounds for a fish, or nil for anything that isn't a fish.
function FFF.GetWeightRange(itemID)
	if not FFF.IsFish(itemID) then
		return nil
	end
	local fish = FFF.fish[itemID]
	if fish and fish.weight then
		return fish.weight.min, fish.weight.max
	end
	local class = FFF.SIZE_CLASSES[fish and fish.sizeClass] or FFF.SIZE_CLASSES[FFF.DEFAULT_SIZE_CLASS]
	return class.min, class.max
end

local function Round2(x)
	return math.floor(x * 100 + 0.5) / 100
end

-- Where a tier starts, as a fraction of the weight range: P(fraction >= line) = chance.
function FFF.GetTierLine(tier)
	return (1 - FFF.SPECIMEN_CHANCE[tier] / 100) ^ FFF.WEIGHT_SKEW
end

-- True when zoneMap (a zone map ID, as catch.zoneMap) is one of the fish's native waters.
function FFF.IsNative(itemID, zoneMap)
	local fish = FFF.fish[itemID]
	return (zoneMap and fish and fish.native and fish.native[zoneMap]) and true or false
end

-- A fish's tier from its weight (1..5), or nil for non-fish. Legendary needs native waters.
function FFF.GetTier(itemID, weight, native)
	local min, max = FFF.GetWeightRange(itemID)
	if not (min and weight) then
		return nil
	end
	local fraction = max > min and (weight - min) / (max - min) or 0
	local top = native and FFF.LEGENDARY or FFF.LEGENDARY - 1
	for tier = top, 2, -1 do
		if fraction >= FFF.GetTierLine(tier) then
			return tier
		end
	end
	return 1
end

-- Rolls one weight and its tier; a stack of qty fish keeps the heaviest. nil for non-fish.
-- native: caught in the fish's native waters (see IsNative). random is injectable for tests.
function FFF.RollWeight(itemID, qty, random, native)
	local min, max = FFF.GetWeightRange(itemID)
	if not min then
		return nil
	end
	random = random or math.random
	local legendary, epic = FFF.GetTierLine(FFF.LEGENDARY), FFF.GetTierLine(FFF.LEGENDARY - 1)
	local best = 0
	for _ = 1, math.max(1, qty or 1) do
		local fraction = random() ^ FFF.WEIGHT_SKEW
		if not native and fraction > legendary then
			-- No Legendary outside native waters: fold the top band back into the Epic band.
			fraction = epic + (fraction - legendary) / (1 - legendary) * (legendary - epic)
		end
		best = math.max(best, fraction)
	end
	local weight = Round2(min + (max - min) * best)
	return weight, FFF.GetTier(itemID, weight, native)
end

-- The game's own name and color for a tier: "Epic", "|cffa335ee".
function FFF.GetTierName(tier)
	return _G["ITEM_QUALITY" .. tier .. "_DESC"]
end

function FFF.ColorByTier(tier, text)
	local color = ITEM_QUALITY_COLORS[tier]
	return color and (color.hex .. text .. "|r") or text
end

-- A weight in its tier's color; gray for Common and for catches from before tiers.
function FFF.TierWeight(weight, tier)
	if tier and tier > 1 then
		return FFF.ColorByTier(tier, FFF.FormatWeight(weight))
	end
	return "|cff999999" .. FFF.FormatWeight(weight) .. "|r"
end

function FFF.FormatWeight(lb)
	return L["%.2f lb"]:format(lb)
end
