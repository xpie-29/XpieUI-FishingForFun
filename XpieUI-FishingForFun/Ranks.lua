-- Ranks and titles (phase 3b; docs/HANDOFF.md section 10). Account-wide, earned by hunting trophy fish:
-- they count citations (catches of Rare or better), Epic and Legendary specimens from the records
-- (Records.lua, Specimens.lua), so they start with phase 3a's fresh start.
--
-- Shown inside this addon only, never in the game's title system: the rank bar at the bottom of the
-- fishing log (LogWindow.lua), the journal header and its titles card (Collection.lua), and a Specialist
-- line in fish tooltips (Tooltip.lua). Reaching a rank or earning a title gets the game's achievement
-- popup (XpieUI: Core Notify.AchievementToast), from a catch only.
--
-- Saved (account): angler = { rank = index, titles = { [key] = time() } }: what's been toasted already.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Notify = XpieUI:Lib("Notify", 3) -- messages shown like the game's own
local ItemCache = XpieUI:Lib("ItemCache", 1)
local L = ns.L

local FISHING_ICON = "Interface\\Icons\\Trade_Fishing"
local RANK_SOUND = SOUNDKIT and SOUNDKIT.UI_PROFESSIONS_NEW_RECIPE_LEARNED_TOAST
local CAPSTONE_SOUND = SOUNDKIT and SOUNDKIT.UI_LEGENDARY_LOOT_TOAST

-- The ladder, in order. need: caught = fish caught, species = species cited, epic = species with an Epic or
-- better, legendary = species with a Legendary. Starting values from HANDOFF section 10: tune them here.
FFF.RANKS = {
	{ id = "greenhorn", name = L["Greenhorn"], need = { caught = 1 } },
	{ id = "deckhand", name = L["Deckhand"], need = { species = 1 } },
	{ id = "angler", name = L["Angler"], need = { species = 5 } },
	{ id = "seasoned", name = L["Seasoned Angler"], need = { species = 10, epic = 1 } },
	{ id = "trophy1", name = L["Trophy Angler I"], need = { species = 15, epic = 3 } },
	{ id = "trophy2", name = L["Trophy Angler II"], need = { species = 20, epic = 5 } },
	{ id = "trophy3", name = L["Trophy Angler III"], need = { species = 25, epic = 8, legendary = 1 } },
	{ id = "grand", name = L["Grand Angler"], need = { species = 30, epic = 12, legendary = 3 } },
}
FFF.TITLE_TUNING = { specialistCitations = 10, tallTalesWaters = 5 }

local NEED_ORDER = { "caught", "species", "epic", "legendary" }
local NEED_NAMES = {
	caught = L["Fish caught"], species = L["Species cited"], epic = L["Species at Epic"],
	legendary = L["Legendary species"],
}

-- What the ranks and titles count, from the account's records.
function FFF:GetAnglerStats()
	local stats = { caught = 0, species = 0, epic = 0, legendary = 0, waters = 0 }
	for itemID, entry in pairs(self.db.collection) do
		if entry.count > 0 and self.IsFish(itemID) then
			stats.caught = stats.caught + entry.count
		end
	end
	local waters = {}
	for _, rec in pairs(self.db.records) do
		if (rec.cites or 0) > 0 then
			stats.species = stats.species + 1
		end
		if (rec.tier or 0) >= FFF.LEGENDARY - 1 then
			stats.epic = stats.epic + 1
		end
		if rec.specimens and rec.specimens[FFF.LEGENDARY] then
			stats.legendary = stats.legendary + 1
		end
		for zone in pairs(rec.legends or {}) do
			waters[zone] = true
		end
	end
	for _ in pairs(waters) do
		stats.waters = stats.waters + 1
	end
	return stats
end

local function Meets(rank, stats)
	for key, n in pairs(rank.need) do
		if (stats[key] or 0) < n then
			return false
		end
	end
	return true
end

-- The highest rank reached (index into RANKS), or 0 before the first catch. Ranks go in order.
function FFF:GetRank(stats)
	stats = stats or self:GetAnglerStats()
	local rank = 0
	for i, r in ipairs(self.RANKS) do
		if not Meets(r, stats) then
			break
		end
		rank = i
	end
	return rank
end

-- Rank experience toward the next rank: { rank, next (nil at the top), value, max, parts = { { name, have,
-- need } } }. PLACEHOLDER until Jeremy's rank experience tuning (a separate spec): one point per unit of
-- each requirement of the next rank, capped at what it needs. Everything else reads this function only.
function FFF:GetRankProgress(stats)
	stats = stats or self:GetAnglerStats()
	local rank = self:GetRank(stats)
	local nextRank = self.RANKS[rank + 1]
	local progress = { rank = rank, next = nextRank and rank + 1, value = 0, max = 0, parts = {} }
	if not nextRank then
		progress.value, progress.max = 1, 1
		return progress
	end
	for _, key in ipairs(NEED_ORDER) do
		local need = nextRank.need[key]
		if need then
			local have = math.min(stats[key] or 0, need)
			progress.parts[#progress.parts + 1] = { name = NEED_NAMES[key], have = stats[key] or 0, need = need }
			progress.value, progress.max = progress.value + have, progress.max + need
		end
	end
	return progress
end

function FFF:GetRankName(rank)
	local r = self.RANKS[rank]
	return r and r.name
end

-- "[Fish] Specialist": the game's item name, with a leading "Raw " dropped in English (Jeremy).
function FFF:GetSpecialistName(itemID)
	local name = ItemCache:Name(itemID) or C_Item.GetItemNameByID(itemID)
	if not name then
		return nil
	end
	local locale = GetLocale()
	if locale == "enUS" or locale == "enGB" then
		name = name:gsub("^Raw ", "")
	end
	return L["%s Specialist"]:format(name)
end

-- Titles earned: { { key, name, icon, capstone = bool, item = itemID|nil }, ... }, capstones first.
function FFF:GetTitles(stats)
	stats = stats or self:GetAnglerStats()
	local titles = {}
	if stats.legendary >= 1 then
		titles[#titles + 1] = { key = "leviathan", name = L["Leviathan Hunter"], icon = FISHING_ICON, capstone = true }
	end
	if stats.waters >= self.TITLE_TUNING.tallTalesWaters then
		titles[#titles + 1] = { key = "talltales", name = L["Teller of Tall Tales"], icon = FISHING_ICON, capstone = true }
	end
	-- the Unsinkable: every Legendary of one installed pack.
	for _, packId in ipairs(self.packOrder) do
		local total, have = 0, 0
		for itemID, fish in pairs(self.fish) do
			if fish.packId == packId and self.CanBeLegendary(itemID) then
				total = total + 1
				local rec = self.db.records[itemID]
				if rec and rec.specimens and rec.specimens[FFF.LEGENDARY] then
					have = have + 1
				end
			end
		end
		if total > 0 and have == total then
			titles[#titles + 1] = { key = "unsinkable", name = L["the Unsinkable"], icon = FISHING_ICON, capstone = true }
			break
		end
	end
	local specialists = {}
	for itemID, rec in pairs(self.db.records) do
		if (rec.cites or 0) >= self.TITLE_TUNING.specialistCitations then
			specialists[#specialists + 1] = itemID
		end
	end
	table.sort(specialists)
	for _, itemID in ipairs(specialists) do
		titles[#titles + 1] = { key = "specialist:" .. itemID, name = self:GetSpecialistName(itemID) or ("item:%d"):format(itemID),
			icon = C_Item.GetItemIconByID(itemID), item = itemID }
	end
	return titles
end

-- True when the account holds this fish's Specialist title.
function FFF:IsSpecialist(itemID)
	local rec = self.db.records[itemID]
	return rec ~= nil and (rec.cites or 0) >= self.TITLE_TUNING.specialistCitations
end

local function Store()
	local db = FFF.db
	db.angler = db.angler or {}
	db.angler.titles = db.angler.titles or {}
	return db.angler
end

-- Catches up the saved rank and titles. toast: celebrate what's new (after a catch); otherwise quietly
-- (login, a migration), so nothing old pops up.
function FFF:UpdateAngler(toast)
	if not self.dbWritable then
		return
	end
	local saved = Store()
	local stats = self:GetAnglerStats()
	local rank = self:GetRank(stats)
	if rank > (saved.rank or 0) then
		if toast and saved.rank ~= nil then
			Notify.AchievementToast({ title = L["Rank reached"], name = self:GetRankName(rank), icon = FISHING_ICON, sound = RANK_SOUND })
		end
		saved.rank = rank
	elseif saved.rank == nil then
		saved.rank = rank
	end
	for _, title in ipairs(self:GetTitles(stats)) do
		if not saved.titles[title.key] then
			saved.titles[title.key] = time()
			if toast then
				Notify.AchievementToast({ title = L["Title earned"], name = title.name, icon = title.icon,
					sound = title.capstone and CAPSTONE_SOUND or RANK_SOUND })
			end
		end
	end
	self:Fire("ANGLER_UPDATED")
end

-- After Records.lua has saved the catch (handlers run in load order).
FFF:On("CATCH", function(self)
	self:UpdateAngler(true)
end)
FFF:On("DB_READY", function(self)
	self:UpdateAngler(false)
end)

-- The rank bar's text and tooltip (LogWindow.lua puts it at the bottom of the log).
function FFF:GetRankBarText(progress)
	progress = progress or self:GetRankProgress()
	local current = self:GetRankName(progress.rank) or L["No rank yet"]
	if not progress.next then
		return current
	end
	return L["%s: %d / %d"]:format(current, progress.value, progress.max)
end

function FFF:FillRankTooltip(tooltip, progress)
	progress = progress or self:GetRankProgress()
	tooltip:AddLine(self:GetRankName(progress.rank) or L["No rank yet"], 1, 1, 1)
	if not progress.next then
		tooltip:AddLine(L["The highest rank."], 1, 0.82, 0)
		return
	end
	tooltip:AddLine(L["Next rank: %s"]:format(self:GetRankName(progress.next)), 1, 0.82, 0)
	tooltip:AddDoubleLine(L["Progress"], ("%d / %d"):format(progress.value, progress.max), 1, 0.82, 0, 1, 1, 1)
	for _, part in ipairs(progress.parts) do
		tooltip:AddDoubleLine(part.name, ("%d / %d"):format(math.min(part.have, part.need), part.need), 1, 1, 1, 1, 1, 1)
	end
end
