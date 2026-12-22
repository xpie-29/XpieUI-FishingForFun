-- Fishing detection: the cast channel and the loot that follows it.
--
-- Fires:
--   FISHING_START             the player started a fishing channel
--   FISHING_STOP              the channel ended (catch, miss, moved, cancelled)
--   CATCH (catch)             one looted item from fishing loot
--
-- catch = { t = time(), item = itemID, qty = n, map = uiMapID|nil, zoneMap = uiMapID|nil,
--           zone = "Zone", subzone = "Subzone"|nil, object = gameObjectID|nil,
--           weight = lb|nil, tier = 1..5|nil, x = 0-1|nil, y = 0-1|nil }
-- x, y: where the player stood on the zone map (C_Map.GetPlayerMapPosition; nil where the game gives no position,
-- such as instances), for the Atlas (Atlas.lua). From schema 6 on.
-- zoneMap is map climbed to its zone (see GetZoneMapID). The specimen tier and its weight are rolled
-- for fish only (Specimens.lua); a stack is one catch and keeps its heaviest weight.
-- object is the loot source (the bobber, or a pool when fishing one) so pools can be
-- learned from real data. Item names are never stored: they come from the client.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 1)

-- 131474 is the retail "Fishing" spell the cast button uses (Wowhead, 2026-12-20).
-- The channel event reports 131476 (seen in game, 2026-12-20, 12.1.7).
-- Other IDs whose name matches the Fishing spell's name are also accepted and
-- remembered, and /fff debug prints them.
local FISHING_SPELL_ID = 131474
FFF.FISHING_SPELL_ID = FISHING_SPELL_ID

local fishingSpellIDs = { [FISHING_SPELL_ID] = true, [131476] = true }
local fishingSpellName

local LOOT_SLOT_ITEM = Enum.LootSlotType and Enum.LootSlotType.Item or 1

-- Spellcast payloads can be secret while casts are restricted (combat). Fishing
-- can't happen in combat, so a secret value is never ours.
local IsSecret = FFF.IsSecret

local function IsFishingSpell(spellID)
	if type(spellID) ~= "number" or IsSecret(spellID) then
		return false
	end
	if fishingSpellIDs[spellID] then
		return true
	end
	fishingSpellName = fishingSpellName or C_Spell.GetSpellName(FISHING_SPELL_ID)
	if fishingSpellName and C_Spell.GetSpellName(spellID) == fishingSpellName then
		fishingSpellIDs[spellID] = true
		FFF:Debug("learned fishing spell ID", spellID)
		return true
	end
	return false
end
FFF.IsFishingSpell = IsFishingSpell

function FFF:UNIT_SPELLCAST_CHANNEL_START(unit, castGUID, spellID)
	self:Debug("channel start, spellID", IsSecret(spellID) and "<secret>" or spellID)
	if not IsFishingSpell(spellID) then
		return
	end
	self.isFishing = true
	self:Fire("FISHING_START")
	if self.debugMode or XpieUI.IsDebug() then
		-- Reel-in diagnostics: what the game soft-targets once the bobber has landed.
		C_Timer.After(2, function()
			if not self.isFishing then
				return
			end
			self:Debug("softinteract:", tostring(UnitExists("softinteract")), tostring(UnitName("softinteract")),
				"| target:", tostring(UnitName("target")),
				"| CVars Interact/Range/Arc:", GetCVar("SoftTargetInteract"), GetCVar("SoftTargetInteractRange"),
				GetCVar("SoftTargetInteractArc"))
		end)
	end
end

function FFF:UNIT_SPELLCAST_CHANNEL_STOP(unit, castGUID, spellID)
	if not self.isFishing then
		return
	end
	self:Debug("channel stop, spellID", IsSecret(spellID) and "<secret>" or spellID)
	self.isFishing = false
	self:Fire("FISHING_STOP")
end

-- "GameObject-0-[server]-[instance]-[zoneUID]-[objectID]-[spawnUID]"
local function GameObjectID(guid)
	if type(guid) ~= "string" then
		return nil
	end
	local kind, _, _, _, _, id = strsplit("-", guid)
	if kind == "GameObject" then
		return tonumber(id)
	end
	return nil
end

local function CurrentLocation()
	local subzone = GetSubZoneText()
	return C_Map.GetBestMapForUnit("player"), GetZoneText(), subzone ~= "" and subzone or nil
end

-- The player's place on a zone map, rounded to 4 places (a few yards); nil, nil where the game gives none.
local function MapPosition(zoneMap)
	local position = zoneMap and C_Map.GetPlayerMapPosition(zoneMap, "player")
	if not position then
		return nil, nil
	end
	local x, y = position:GetXY()
	if not x or not y or IsSecret(x) or IsSecret(y) then
		return nil, nil
	end
	return math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000
end

-- Where the player stands, in catch form: { map, zoneMap, zone, subzone }.
function FFF:GetPlayerLocation()
	local map, zone, subzone = CurrentLocation()
	return { map = map, zoneMap = map and Map.GetZoneMapID(map), zone = zone, subzone = subzone }
end

-- LOOT_READY can fire more than once for one loot window; handle each window once.
local lootHandled = false

function FFF:LOOT_READY()
	if lootHandled then
		return
	end
	lootHandled = true
	if not IsFishingLoot() then
		self:Debug("loot window is not fishing loot")
		return
	end

	local now = time()
	local map, zone, subzone = CurrentLocation()
	local x, y = MapPosition(map and Map.GetZoneMapID(map))
	for slot = 1, GetNumLootItems() do
		if GetLootSlotType(slot) == LOOT_SLOT_ITEM then
			local link = GetLootSlotLink(slot)
			local itemID = link and C_Item.GetItemInfoInstant(link)
			if itemID then
				local _, _, quantity = GetLootSlotInfo(slot)
				local sourceGUID = GetLootSourceInfo(slot)
				quantity = quantity or 1
				local zoneMap = map and Map.GetZoneMapID(map)
				local weight, tier = self:RollSpecimen(itemID, quantity, zoneMap)
				local catch = {
					t = now,
					item = itemID,
					qty = quantity,
					map = map,
					zoneMap = zoneMap,
					weight = weight,
					tier = tier,
					zone = zone,
					subzone = subzone,
					x = x,
					y = y,
					object = GameObjectID(sourceGUID),
				}
				self:Debug("catch", link, "x" .. catch.qty, "weight", catch.weight, "tier", catch.tier, "map", map, catch.zoneMap, "source", sourceGUID)
				self:Fire("CATCH", catch)
			end
		end
	end
end

function FFF:LOOT_CLOSED()
	lootHandled = false
end

FFF:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
FFF:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
FFF:RegisterEvent("LOOT_READY")
FFF:RegisterEvent("LOOT_CLOSED")
