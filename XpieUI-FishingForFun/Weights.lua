-- Fish weights. They're our own invention, not game data: see docs/WEIGHTS.md.
--
-- Every fish belongs to a size class with a weight range in pounds. A pack can override the
-- range per fish with weight = { min = n, max = n }. A catch rolls
--     weight = min + (max - min) * u ^ SKEW,   u uniform in [0, 1)
-- so light fish are common and the top of the range is rare. With SKEW 2.5, half of all
-- catches land in the bottom 18% of the range, one in ten above 77% of it, and about one
-- in 60 in the top 4%. (P(weight fraction > f) = 1 - f ^ (1 / SKEW).)
--
-- Specimen tiers roll first (Specimens.lua); the weight then rolls inside that tier's band of the
-- range, with the same skew, so a better tier is always a heavier fish.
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

-- True when zoneMap (a zone map ID, as catch.zoneMap) is one of the fish's native waters.
function FFF.IsNative(itemID, zoneMap)
	local fish = FFF.fish[itemID]
	return (zoneMap and fish and fish.native and fish.native[zoneMap]) and true or false
end

-- Rolls one weight; a stack of qty fish keeps the heaviest. nil for non-fish. lo and hi (fractions of the
-- range, default 0 and 1) are a tier's band (Specimens.lua). random is injectable for tests.
function FFF.RollWeight(itemID, qty, random, lo, hi)
	local min, max = FFF.GetWeightRange(itemID)
	if not min then
		return nil
	end
	random = random or math.random
	lo, hi = lo or 0, hi or 1
	local best = 0
	for _ = 1, math.max(1, qty or 1) do
		best = math.max(best, lo + (hi - lo) * random() ^ FFF.WEIGHT_SKEW)
	end
	return Round2(min + (max - min) * best)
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
