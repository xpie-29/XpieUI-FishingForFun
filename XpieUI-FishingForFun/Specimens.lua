-- Specimen tiers: Jeremy's tuning spec, docs/Specimen-Tier-Tuning.md (section numbers below are its).
--
-- The game decides which fish bites; we roll its tier (1 Common .. 5 Legendary, the game's item quality
-- ladder), then its weight inside that tier's band of the species' range, so a better tier is always a
-- heavier fish. The targets are per hour of active fishing, turned into per-catch chances with the
-- player's measured catch rate (CPH, catches of fish per hour):
--   - §1 rates: Uncommon 15, Rare 6, Epic 3 per hour; Legendary max(1, legendary fish / 100) per hour,
--     counted across every installed pack.
--   - §2 weights pick which fish in the zone gets a tier, keeping the zone-wide chance: Legendary favors
--     fish you see less and fish whose Legendary you don't own; Epic favors less common fish a little.
--     Legendary only in native waters (HANDOFF §2): only the zone's native fish can get one.
--   - §3 pity, account-wide and per tier, counted in catches (minutes x CPH / 60). From the ramp start the
--     chance climbs to 1 at the guarantee point. At the guarantee the caught fish gets the tier (for
--     Legendary: if you don't own its Legendary yet, or own every native one here).
--   - §5 shares: every fish the packs list for the zone starts even (sharePrior virtual catches each),
--     then the account's own catches there take over.
--
-- Saved (account): specimens = { pity = { [3] = n, [4] = n, [5] = n }, rates = { { fish = n, seconds = n }, ... } }
--   pity: catches since the last one of that tier or better (Legendary: only catches where a fish is native).
--   rates: the last sessions' fish catches and active seconds, for CPH.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 1)

-- §6: every number to tune, in one table.
FFF.TIER_TUNING = {
	perHour = { legendaryMin = 1, legendaryPerFish = 1 / 100, epic = 3, rare = 6, uncommon = 15 },
	pityMinutes = { rare = { 10, 20 }, epic = { 20, 40 }, legendary = { 60, 120 } },
	ownedLegendaryWeight = 0.4,
	epicWeightExponent = 0.5,
	maxTierChance = 0.5,
	minShare = 0.005,
	sharePrior = 3,          -- virtual catches each listed fish starts with in a zone (decision: even start)
	cph = { default = 60, min = 40, max = 300, sessions = 10, minMinutes = 10 },
	-- Each tier's slice of the species' weight range (fractions; the weight skews low inside it).
	bands = { [1] = { 0, 0.40 }, [2] = { 0.40, 0.70 }, [3] = { 0.70, 0.87 }, [4] = { 0.87, 0.97 }, [5] = { 0.97, 1 } },
}
local T = FFF.TIER_TUNING
local RARE, EPIC, LEGENDARY = 3, 4, 5
FFF.CITATION_TIER, FFF.LEGENDARY = RARE, LEGENDARY
local PITY_KEYS = { [RARE] = "rare", [EPIC] = "epic", [LEGENDARY] = "legendary" }

-- A fish that can roll a Legendary: a fish (not junk) with native waters.
function FFF.CanBeLegendary(itemID)
	local fish = FFF.fish[itemID]
	return fish ~= nil and not fish.junk and type(fish.native) == "table" and next(fish.native) ~= nil
end

-- §8: legendary fish across every installed pack, each item once. Cached; RegisterFish clears it.
local legendaryCount
function FFF.GetLegendaryFishCount()
	if not legendaryCount then
		legendaryCount = 0
		for itemID in pairs(FFF.fish) do
			if FFF.CanBeLegendary(itemID) then
				legendaryCount = legendaryCount + 1
			end
		end
	end
	return legendaryCount
end
function FFF.ResetLegendaryFishCount()
	legendaryCount = nil
end

-- Per pack, for the build report and /fff debug odds: { [packId] = n }.
function FFF.GetLegendaryFishCounts()
	local counts = {}
	for itemID, fish in pairs(FFF.fish) do
		if FFF.CanBeLegendary(itemID) then
			counts[fish.packId] = (counts[fish.packId] or 0) + 1
		end
	end
	return counts
end

-- §1: target catches of each tier per hour.
function FFF.GetTierRates(legendaryFish)
	local per = T.perHour
	return {
		[2] = per.uncommon,
		[RARE] = per.rare,
		[EPIC] = per.epic,
		[LEGENDARY] = math.max(per.legendaryMin, (legendaryFish or FFF.GetLegendaryFishCount()) * per.legendaryPerFish),
	}
end

local function Store()
	local db = FFF.db
	db.specimens = db.specimens or {}
	local s = db.specimens
	s.pity = s.pity or {}
	s.rates = s.rates or {}
	return s
end

local function FishCatches(session)
	local n = 0
	for _, c in ipairs(session.catches) do
		if FFF.IsFish(c.item) then
			n = n + 1
		end
	end
	return n
end

-- Measured catches of fish per hour of active fishing (first cast to last cast or catch), over the last
-- sessions and the one running now. The default until there are minMinutes of data; clamped.
function FFF:GetCatchRate()
	local fish, seconds = 0, 0
	for _, r in ipairs(Store().rates) do
		fish, seconds = fish + r.fish, seconds + r.seconds
	end
	local s = self.session
	if s then
		fish, seconds = fish + FishCatches(s), seconds + math.max(0, (s.last or s.start) - s.start)
	end
	if seconds < T.cph.minMinutes * 60 then
		return T.cph.default, false
	end
	return math.min(T.cph.max, math.max(T.cph.min, fish * 3600 / seconds)), true
end

FFF:On("SESSION_END", function(self, session)
	if not self.dbWritable then
		return
	end
	local seconds = math.max(0, (session.last or session.start) - session.start)
	if seconds <= 0 then
		return
	end
	local rates = Store().rates
	rates[#rates + 1] = { fish = FishCatches(session), seconds = seconds }
	while #rates > T.cph.sessions do
		table.remove(rates, 1)
	end
end)

-- §5: the fish of a zone and their shares: { { item = id, share = n, native = bool }, ... }, with the caught
-- fish always in it. Listed fish (pack zones and native waters) start with sharePrior; the account's
-- catches there are added.
function FFF:GetZoneShares(zoneMap, caughtItem)
	local counts = {}
	if zoneMap then
		for itemID, fish in pairs(self.fish) do
			if not fish.junk and ((fish.zones and fish.zones[zoneMap]) or (fish.native and fish.native[zoneMap])) then
				counts[itemID] = T.sharePrior
			end
		end
		for itemID, maps in pairs(self.db.learned.zones) do
			if self.IsFish(itemID) then
				for mapID, n in pairs(maps) do
					if Map.GetZoneMapID(mapID) == zoneMap then
						counts[itemID] = (counts[itemID] or T.sharePrior) + n
					end
				end
			end
		end
	end
	if caughtItem then
		counts[caughtItem] = counts[caughtItem] or T.sharePrior
	end
	local total = 0
	for _, n in pairs(counts) do
		total = total + n
	end
	local list = {}
	for itemID, n in pairs(counts) do
		list[#list + 1] = { item = itemID, share = math.max(T.minShare, n / total),
			native = self.IsNative(itemID, zoneMap) }
	end
	table.sort(list, function(a, b) return a.item < b.item end)
	return list
end

-- §3: pity thresholds in catches at this catch rate.
function FFF.GetPityCatches(tier, cph)
	local minutes = T.pityMinutes[PITY_KEYS[tier]]
	return minutes[1] * cph / 60, minutes[2] * cph / 60
end

-- The chance for this tier with pity: base until the ramp starts, then up to 1 at the guarantee.
local function WithPity(p, tier, count, cph)
	local start, guarantee = FFF.GetPityCatches(tier, cph)
	if count >= guarantee then
		return 1, true
	elseif count > start then
		return p + (1 - p) * (count - start) / (guarantee - start), false
	end
	return p, false
end

-- §2: how much a fish draws a tier, relative to the rest of the zone.
local function Weight(tier, entry, owned)
	if tier == LEGENDARY then
		if not entry.native then
			return 0
		end
		return (1 / entry.share) * (owned[entry.item] and T.ownedLegendaryWeight or 1)
	elseif tier == EPIC then
		return 1 / entry.share ^ T.epicWeightExponent
	end
	return 1
end

-- One catch's tier. Pure, for the game and the simulation test alike:
--   ctx = { item, zone = GetZoneShares(...), owned = { [itemID] = true } (Legendary owned), cph,
--           pity = { [3] = n, [4] = n, [5] = n } (catches since, this one included), rates = GetTierRates() }
-- Returns the tier and whether pity gave it.
function FFF.RollTier(ctx, random)
	random = random or math.random
	local mine
	for _, entry in ipairs(ctx.zone) do
		if entry.item == ctx.item then
			mine = entry
		end
	end
	local nativeHere, allOwned = false, true
	for _, entry in ipairs(ctx.zone) do
		if entry.native then
			nativeHere = true
			allOwned = allOwned and ctx.owned[entry.item] == true
		end
	end
	-- The roll goes top down and the first win stops it, so a tier only gets the catches the tiers above
	-- left. Dividing by that (base chances, without pity) keeps every tier at its own per-hour rate.
	local above = 0
	for tier = LEGENDARY, 2, -1 do
		local base = (tier ~= LEGENDARY or nativeHere) and ctx.rates[tier] / ctx.cph or 0
		local p, forced = base / math.max(0.5, 1 - above), false
		above = above + base
		if tier ~= LEGENDARY or nativeHere then
			if PITY_KEYS[tier] then
				p, forced = WithPity(p, tier, ctx.pity[tier] or 0, ctx.cph)
			end
			local w = Weight(tier, mine, ctx.owned)
			if forced and w > 0 and (tier ~= LEGENDARY or not ctx.owned[ctx.item] or allOwned) then
				return tier, true
			end
			local sum = 0
			for _, entry in ipairs(ctx.zone) do
				sum = sum + entry.share * Weight(tier, entry, ctx.owned)
			end
			local chance = sum > 0 and math.min(T.maxTierChance, p * w / sum) or 0
			if random() < chance then
				return tier, false
			end
		end
	end
	return 1, false
end

-- Pity counters after a catch: count it, then a tier resets its own counter and every lower one.
-- Legendary counts only where a fish is native. Returns the counters the roll sees (this catch included).
local function CountCatch(pity, nativeHere)
	pity[RARE] = (pity[RARE] or 0) + 1
	pity[EPIC] = (pity[EPIC] or 0) + 1
	if nativeHere then
		pity[LEGENDARY] = (pity[LEGENDARY] or 0) + 1
	end
end
local function ResetPity(pity, tier)
	for t = RARE, math.min(tier, LEGENDARY) do
		pity[t] = 0
	end
end
FFF.CountPityCatch, FFF.ResetPity = CountCatch, ResetPity

-- The weight for a tier: a roll inside its band, skewed low; a stack keeps its heaviest.
function FFF.RollBandWeight(itemID, tier, qty, random)
	local band = T.bands[tier]
	return FFF.RollWeight(itemID, qty, random, band[1], band[2])
end

-- Legendary owned per fish (the account's specimens), for the §2 weights.
function FFF:GetOwnedLegendaries()
	local owned = {}
	for itemID, rec in pairs(self.db.records) do
		if rec.specimens and rec.specimens[LEGENDARY] then
			owned[itemID] = true
		end
	end
	return owned
end

-- A catch's tier and weight (Fishing.lua). nil for anything that isn't a fish.
function FFF:RollSpecimen(itemID, qty, zoneMap)
	if not self.IsFish(itemID) then
		return nil
	end
	local zone = self:GetZoneShares(zoneMap, itemID)
	local nativeHere = false
	for _, entry in ipairs(zone) do
		nativeHere = nativeHere or entry.native
	end
	local pity = self.dbWritable and Store().pity or {}
	CountCatch(pity, nativeHere)
	local tier = self.RollTier({
		item = itemID, zone = zone, owned = self:GetOwnedLegendaries(), cph = self:GetCatchRate(),
		pity = pity, rates = self.GetTierRates(),
	})
	ResetPity(pity, tier)
	return self.RollBandWeight(itemID, tier, qty), tier
end
