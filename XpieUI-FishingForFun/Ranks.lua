-- Ranks and titles (phase 3b; docs/HANDOFF.md section 10, thresholds in docs/Rank-XP-Tuning.md). Account-wide.
--
-- Rank: XP from every fish caught (its specimen tier, a first catch of a species, a new best tier) plus light
-- gates (species cited, species at Epic, Legendary species, from the records: Records.lua, Specimens.lua). A rank
-- is reached when both are met. Paced so Grand Angler takes about 100 hours at 170-200 catches an hour.
-- Titles: earned from the records alone.
--
-- Shown inside this addon only, never in the game's title system: the rank bar at the bottom of the fishing
-- log (LogWindow.lua) and a Specialist line in fish tooltips (Tooltip.lua); a ranks and titles page is coming
-- (Jeremy's design). Reaching a rank or earning a title gets the game's achievement popup (XpieUI: Core
-- Notify.AchievementToast), from a catch only.
--
-- Saved (account): rank = { xp = n, key = "..." }; angler = { titles = { [key] = time() } }: what's been
-- toasted already. The active session (Session.lua) keeps xp = n for its XP per hour.
--
-- Fires: RANK_UP (index, key) after a catch reaches a new rank; ANGLER_UPDATED after any change.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Notify = XpieUI:Lib("Notify", 4) -- messages shown like the game's own
local ItemCache = XpieUI:Lib("ItemCache", 1)
local Format = XpieUI:Lib("Format", 1)
local L = ns.L

local FISHING_ICON = "Interface\\Icons\\Trade_Fishing"
local RANK_SOUND = SOUNDKIT and SOUNDKIT.UI_PROFESSIONS_NEW_RECIPE_LEARNED_TOAST

-- docs/Rank-XP-Tuning.md section 5: tune here. xp[tier] per catch; ranks in order, xp = total XP needed, plus
-- gates: cited = species cited, epic = species at Epic or better, legendary = species with a Legendary.
FFF.RANK_TUNING = {
	xp = { [1] = 1, [2] = 4, [3] = 12, [4] = 30, [5] = 100, newSpecies = 20, newBestTierStep = 10 },
	ranks = {
		{ key = "greenhorn", xp = 0 },
		{ key = "deckhand", xp = 200, cited = 1 },
		{ key = "angler", xp = 750, cited = 5 },
		{ key = "seasoned", xp = 3000, cited = 10, epic = 1 },
		{ key = "trophy1", xp = 8000, cited = 12, epic = 3 },
		{ key = "trophy2", xp = 18000, cited = 15, epic = 5 },
		{ key = "trophy3", xp = 34000, cited = 18, epic = 8, legendary = 1 },
		{ key = "grand", xp = 53000, cited = 20, epic = 10, legendary = 3 },
	},
}
FFF.TITLE_TUNING = { specialistCitations = 10, tallTalesWaters = 5 }

local RANK_NAMES = {
	greenhorn = L["Greenhorn"], deckhand = L["Deckhand"], angler = L["Angler"], seasoned = L["Seasoned Angler"],
	trophy1 = L["Trophy Angler I"], trophy2 = L["Trophy Angler II"], trophy3 = L["Trophy Angler III"],
	grand = L["Grand Angler"],
}
local GATE_ORDER = { "cited", "epic", "legendary" }
local GATE_NAMES = { cited = L["Species cited"], epic = L["Species at Epic"], legendary = L["Legendary species"] }

-- XP for one fish caught: its tier, +newSpecies for a species never caught before, +newBestTierStep for each
-- tier step above the species' best so far (a first catch counts its steps up from Common). Pure: the
-- harness simulation uses it too.
function FFF.CatchXP(tier, isNew, previousTier)
	local T = FFF.RANK_TUNING.xp
	local xp = tier and T[tier] or 0
	if isNew then
		xp = xp + T.newSpecies
	end
	local from = math.max(previousTier or 1, 1)
	if tier and tier > from then
		xp = xp + (tier - from) * T.newBestTierStep
	end
	return xp
end

-- The gates' counts from the account's records, plus Legendary waters (for a title) and fish caught.
function FFF:GetAnglerStats()
	local stats = { caught = 0, cited = 0, epic = 0, legendary = 0, waters = 0 }
	for itemID, entry in pairs(self.db.collection) do
		if entry.count > 0 and self.IsFish(itemID) then
			stats.caught = stats.caught + entry.count
		end
	end
	local waters = {}
	for _, rec in pairs(self.db.records) do
		if (rec.cites or 0) > 0 then
			stats.cited = stats.cited + 1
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

local function Store()
	local db = FFF.db
	db.rank = db.rank or {}
	db.rank.xp = db.rank.xp or 0
	db.angler = db.angler or {}
	db.angler.titles = db.angler.titles or {}
	return db.rank, db.angler
end

function FFF:GetRankXP()
	return self.dbWritable and Store().xp or 0
end

local function Meets(rank, stats, xp)
	if xp < rank.xp then
		return false
	end
	for _, key in ipairs(GATE_ORDER) do
		if (stats[key] or 0) < (rank[key] or 0) then
			return false
		end
	end
	return true
end

-- The highest rank the numbers reach (index into RANK_TUNING.ranks; 0 before the first fish), ranks in order.
-- Pure given stats (caught, cited, epic, legendary) and xp.
function FFF.RankFor(stats, xp)
	if (stats.caught or 0) < 1 then
		return 0
	end
	local rank = 0
	for i, r in ipairs(FFF.RANK_TUNING.ranks) do
		if not Meets(r, stats, xp) then
			break
		end
		rank = i
	end
	return rank
end

-- The rank held: what the numbers say, never below what was already reached.
function FFF:GetRank(stats, xp)
	stats, xp = stats or self:GetAnglerStats(), xp or self:GetRankXP()
	local rank = FFF.RankFor(stats, xp)
	local key = self.dbWritable and Store().key
	for i, r in ipairs(self.RANK_TUNING.ranks) do
		if r.key == key and i > rank then
			rank = i
		end
	end
	return rank
end

function FFF:GetRankName(rank)
	local r = self.RANK_TUNING.ranks[rank]
	return r and RANK_NAMES[r.key]
end

-- Toward the next rank: { rank, next (nil at the top), xp, xpNeed, gates = { { key, name, have, need } } }.
function FFF:GetRankProgress(stats, xp)
	stats, xp = stats or self:GetAnglerStats(), xp or self:GetRankXP()
	local rank = self:GetRank(stats, xp)
	local nextRank = self.RANK_TUNING.ranks[rank + 1]
	local progress = { rank = rank, next = nextRank and rank + 1, xp = xp, xpNeed = nextRank and nextRank.xp, gates = {} }
	if nextRank then
		for _, key in ipairs(GATE_ORDER) do
			if nextRank[key] then
				progress.gates[#progress.gates + 1] = { key = key, name = GATE_NAMES[key], have = stats[key] or 0, need = nextRank[key] }
			end
		end
	end
	return progress
end

-- XP in the active (or latest) session, and per hour.
function FFF:GetSessionXPRate()
	local s = self:GetLatestSession()
	if not (s and s.xp) then
		return 0, 0
	end
	local hours = math.max(((s.ended or s.last or time()) - s.start) / 3600, 1 / 60)
	return s.xp / hours, s.xp
end

-- "[Fish] Specialist": the game's item name, with a leading "Raw " dropped in English (Jeremy).
-- A fish's name without "Raw " (English clients), as titles and trophies show it; nil until the item loads.
function FFF:GetFishShortName(itemID)
	local name = ItemCache:Name(itemID) or C_Item.GetItemNameByID(itemID)
	if not name then
		return nil
	end
	local locale = GetLocale()
	if locale == "enUS" or locale == "enGB" then
		name = name:gsub("^Raw ", "")
	end
	return name
end

function FFF:GetSpecialistName(itemID)
	local name = self:GetFishShortName(itemID)
	return name and L["%s Specialist"]:format(name)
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

-- The titles the account has earned (stamped in angler.titles, so they stay), newest first: { key, name, date }.
local CAPSTONE_NAMES = { leviathan = "Leviathan Hunter", talltales = "Teller of Tall Tales", unsinkable = "the Unsinkable" }
function FFF:GetEarnedTitles()
	local list = {}
	for key, date in pairs(self.db.angler and self.db.angler.titles or {}) do
		local name = CAPSTONE_NAMES[key] and L[CAPSTONE_NAMES[key]]
		local itemID = tonumber(key:match("^specialist:(%d+)$"))
		if itemID then
			name = self:GetSpecialistName(itemID) or ("item:%d"):format(itemID)
		end
		if name then
			list[#list + 1] = { key = key, name = name, date = date }
		end
	end
	table.sort(list, function(a, b)
		if a.date ~= b.date then
			return a.date > b.date
		end
		return a.name < b.name
	end)
	return list
end

-- The title the fishing log shows (Settings > Fishing Log > Title): the chosen one, or the newest earned;
-- nil for none. A title worn with a name, as the game words its own: "Name the Unsinkable",
-- "Name, Leviathan Hunter"; a Specialist title alone. The name in white, the title in the line's gold.
-- Also its two-line form, for a narrow log: the name over the title, or the fish over "Specialist".
local TITLE_WITH_NAME = {
	unsinkable = "%s %s",  -- Name the Unsinkable
	leviathan = "%s, %s",  -- Name, Leviathan Hunter
	talltales = "%s, %s",  -- Name, Teller of Tall Tales
}
function FFF:GetShownTitle()
	local choice = self.db.settings.log.title
	if choice == "none" or not self:TrophiesEnabled() then
		return nil
	end
	local earned = self:GetEarnedTitles()
	local title = earned[1]
	for _, t in ipairs(earned) do
		if t.key == choice then
			title = t
		end
	end
	if not title then
		return nil
	end
	local format = TITLE_WITH_NAME[title.key]
	if format then
		local name = "|cffffffff" .. (UnitName("player") or "") .. "|r"
		return format:format(name, title.name), title, name .. "\n" .. title.name
	end
	local itemID = tonumber(title.key:match("^specialist:(%d+)$"))
	local fish = itemID and self:GetFishShortName(itemID)
	return title.name, title, fish and (fish .. "\n" .. L["Specialist"]) or title.name
end

-- True when the account holds this fish's Specialist title.
function FFF:IsSpecialist(itemID)
	local rec = self.db.records[itemID]
	return rec ~= nil and (rec.cites or 0) >= self.TITLE_TUNING.specialistCitations
end

-- The trophy, rank and title system (Jeremy: all or nothing; Settings > Fishing For Fun > Trophies, ranks and
-- titles). Off: no Trophies page, no rank bar or title in the log, no rank or title toasts, no title in fish
-- tooltips. XP and titles still count quietly, so turning it back on loses nothing.
function FFF:TrophiesEnabled()
	return self.db == nil or self.db.settings.trophies ~= false
end

function FFF:SetTrophiesEnabled(on)
	self.db.settings.trophies = on and true or false
	self:UpdateAngler(false) -- anything earned while off, stamped quietly
	self:Fire("TROPHIES_TOGGLED", on)
end

-- Catches up the saved rank and titles. toast: celebrate what's new (after a catch); otherwise quietly
-- (login, a migration, the system off), so nothing old pops up.
function FFF:UpdateAngler(toast)
	if not self.dbWritable then
		return
	end
	toast = toast and self:TrophiesEnabled()
	local saved, angler = Store()
	local stats = self:GetAnglerStats()
	local rank = self:GetRank(stats, saved.xp)
	local r = self.RANK_TUNING.ranks[rank]
	if r and r.key ~= saved.key then
		saved.key = r.key
		if toast then
			self:Fire("RANK_UP", rank, r.key)
		end
	end
	for _, title in ipairs(self:GetTitles(stats)) do
		if not angler.titles[title.key] then
			angler.titles[title.key] = time()
			if toast then
				Notify.AchievementToast({ title = L["Title earned"], name = title.name, icon = title.icon,
					sound = RANK_SOUND })
			end
		end
	end
	self:Fire("ANGLER_UPDATED")
end

-- Records.lua calls this for each fish caught, after saving it to the records.
function FFF:AwardCatchXP(catch, isNew, previousTier)
	if not self.dbWritable then
		return 0
	end
	local xp = FFF.CatchXP(catch.tier, isNew, previousTier)
	local saved = Store()
	saved.xp = saved.xp + xp
	local s = self:GetSession()
	if s then
		s.xp = (s.xp or 0) + xp
	end
	if xp > 0 then
		self:Fire("XP_GAINED", xp) -- the log's "+N XP" over its rank bar
	end
	self:UpdateAngler(true)
	return xp
end

-- The bigger toast for a rank (HANDOFF section 10).
FFF:On("RANK_UP", function(self, rank)
	Notify.AchievementToast({ title = L["Rank reached"], name = self:GetRankName(rank), icon = FISHING_ICON, sound = RANK_SOUND })
end)
FFF:On("DB_READY", function(self)
	self:UpdateAngler(false)
end)

-- Toast previews and positions (Settings > Fishing Journal > Toasts). Samples use a real fish and your own
-- rank, worded as the real toasts are.
local SAMPLE_FISH = 6291 -- Raw Brilliant Smallfish

function FFF:GetToastSamples()
	local rank = self:GetRank()
	return {
		item = { item = SAMPLE_FISH, label = L["New personal best: %s"]:format(self.FormatWeight(1.25)) },
		achievement = { title = L["Rank reached"], name = self:GetRankName(math.max(rank, 1)), icon = FISHING_ICON },
	}
end

-- The catch toasts: new to the journal, a personal best, an Epic specimen.
function FFF:PreviewCatchToasts()
	local weight = self.FormatWeight(1.25)
	Notify.ItemToast(SAMPLE_FISH, L["Added to your journal"])
	Notify.ItemToast(SAMPLE_FISH, L["New personal best: %s"]:format(weight))
	Notify.ItemToast(SAMPLE_FISH, L["%s specimen, new best: %s"]:format(self.GetTierName(FFF.LEGENDARY - 1), weight))
end

-- The rank-up popup, with your current rank (Greenhorn before any).
function FFF:PreviewRankToast()
	local sample = self:GetToastSamples().achievement
	Notify.AchievementToast({ title = sample.title, name = sample.name, icon = sample.icon, sound = RANK_SOUND })
end

-- Unlocked: a sample of each toast stands where it shows, to drag; locked keeps the spots.
function FFF:SetToastsLocked(locked)
	Notify.SetToastsUnlocked(not locked, self:GetToastSamples())
end

function FFF:AreToastsLocked()
	return not Notify.AreToastsUnlocked()
end

function FFF:ResetToastPositions()
	Notify.ResetToastPositions()
end

-- The rank bar (LogWindow.lua, the bottom of the log): its text and tooltip.
function FFF:GetRankBarText(progress)
	progress = progress or self:GetRankProgress()
	local current = self:GetRankName(progress.rank) or L["No rank yet"]
	if not progress.next then
		return current
	end
	return L["%s: %s / %s XP"]:format(current, Format.Number(progress.xp), Format.Number(progress.xpNeed))
end

function FFF:FillRankTooltip(tooltip, progress)
	progress = progress or self:GetRankProgress()
	tooltip:AddLine(self:GetRankName(progress.rank) or L["No rank yet"], 1, 1, 1)
	if not progress.next then
		tooltip:AddLine(L["The highest rank."], 1, 0.82, 0)
		return
	end
	tooltip:AddLine(L["Next rank: %s"]:format(self:GetRankName(progress.next)), 1, 0.82, 0)
	tooltip:AddDoubleLine(L["Experience"], ("%s / %s"):format(Format.Number(progress.xp), Format.Number(progress.xpNeed)),
		1, 0.82, 0, 1, 1, 1)
	for _, gate in ipairs(progress.gates) do
		tooltip:AddDoubleLine(gate.name, ("%d / %d"):format(math.min(gate.have, gate.need), gate.need), 1, 1, 1, 1, 1, 1)
	end
end
