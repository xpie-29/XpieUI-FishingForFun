-- Registration API for data packs. The core knows no fish on its own.
--
--   XpieFFF.RegisterPack({ id = "classic", name = "...", order = 1, expansions = { 0, 3 } })
--     expansions: the expansion IDs the pack covers (0 Classic ... 11 Midnight). The first one's
--     fishing skill is the pack's skill bar in the journal; tackle of all of them is its Equipment.
--   XpieFFF.RegisterFish("classic", { [itemID] = { sizeClass = "small", ... }, ... })
--
-- Unknown fish (not registered by any pack) are still handled: GetFish returns nil
-- and callers fall back to a default size class.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)

FFF.packs = {}       -- [packId] = packInfo
FFF.packOrder = {}   -- array of packIds, sorted by order then id
FFF.fish = {}        -- [itemID] = fishData (fishData.packId set on registration)

FFF.DEFAULT_SIZE_CLASS = "medium"

local function SortPacks()
	table.sort(FFF.packOrder, function(a, b)
		local pa, pb = FFF.packs[a], FFF.packs[b]
		if pa.order ~= pb.order then
			return pa.order < pb.order
		end
		return a < b
	end)
end

function FFF.RegisterPack(info)
	if type(info) ~= "table" or type(info.id) ~= "string" or info.id == "" then
		error("XpieFFF.RegisterPack: info.id must be a non-empty string", 2)
	end
	if FFF.packs[info.id] then
		error(("XpieFFF.RegisterPack: pack %q is already registered"):format(info.id), 2)
	end
	FFF.packs[info.id] = {
		id = info.id,
		name = info.name or info.id,
		order = tonumber(info.order) or 1000,
		expansions = type(info.expansions) == "table" and info.expansions or {},
	}
	table.insert(FFF.packOrder, info.id)
	SortPacks()
end

function FFF.RegisterFish(packId, fishTable)
	if not FFF.packs[packId] then
		error(("XpieFFF.RegisterFish: unknown pack %q (call RegisterPack first)"):format(tostring(packId)), 2)
	end
	if type(fishTable) ~= "table" then
		error("XpieFFF.RegisterFish: fishTable must be a table", 2)
	end
	for itemID, data in pairs(fishTable) do
		if type(itemID) == "number" and type(data) == "table" then
			-- First pack to register an item owns it.
			if not FFF.fish[itemID] then
				data.packId = packId
				FFF.fish[itemID] = data
			end
		end
	end
	if FFF.ResetLegendaryFishCount then
		FFF.ResetLegendaryFishCount() -- counted again on next use (Specimens.lua)
	end
end

function FFF.GetFish(itemID)
	return FFF.fish[itemID]
end
