-- Behavior tests on the XpieUI family's fake WoW API (XpieUI-Core's tools/test/harness.lua), which
-- loads XpieUI-Core first, then this addon (its expansion packs are inside it, in Packs/), like the game.
-- From the repo root: luajit tools/test/test.lua XpieUI-FishingForFun
-- The core is found next to this repo (..\XpieUI-Core), or at XPIEUI_CORE (a core worktree, say).
local root = arg[1] or "XpieUI-FishingForFun"
local coreEnv = os.getenv("XPIEUI_CORE")
local corePath = coreEnv and coreEnv ~= "" and (coreEnv:gsub("\\", "/") .. "/tools/core-path.lua") or "../XpieUI-Core/tools/core-path.lua"
local core = dofile(corePath)(".")
local H = dofile(core .. "/tools/test/harness.lua")
local MAIN = { dir = root }
-- The packs ship inside the addon, all listed in its TOC. Most tests count the Classic pack's fish alone, so the
-- tests leave out of the TOC every pack not in packsLoaded (the game loads them all).
local ALL_PACKS = { "Classic", "BurningCrusade", "Wrath", "Pandaria", "Draenor", "Legion", "BattleForAzeroth",
	"Shadowlands", "Dragonflight", "WarWithin", "Midnight" }
local packsLoaded = { Classic = true }
local ReadToc = H.ReadToc
function H.ReadToc(path)
	local list = ReadToc(path)
	if path:find("XpieUI%-FishingForFun%.toc$") then
		local kept = {}
		for _, f in ipairs(list) do
			local pack = f:match("^Packs/([^/]+)/")
			if not pack or packsLoaded[pack] then kept[#kept + 1] = f end
		end
		list = kept
	end
	return list
end

-- Fishing For Fun's own helpers on the family harness.
-- Load(): a login or /reload (saved variables kept); H.noPacks leaves the Classic pack out, H.midnight adds the
-- Midnight pack, H.allPacks every pack (most tests count the Classic pack's fish alone).
local function Load()
	H.logShown = false
	packsLoaded = { Classic = not H.noPacks, Midnight = H.midnight or nil }
	if H.allPacks then
		for _, pack in ipairs(ALL_PACKS) do packsLoaded[pack] = true end
	end
	local ns = H.Load({ MAIN })
	packsLoaded = { Classic = true }
	H.FFF = ns["XpieUI-FishingForFun"].FFF
	return H.FFF
end
-- H.logShown: whether the fishing log is open.
H.frameHooks.XpieFFF_LogFrame = function(_, shown) H.logShown = shown end
function H.Slash(msg) SlashCmdList.XPIEFFF(msg) end
function H.CastButton() return H.FindFrame("XpieFFF_CastButton") end
-- A press of the fishing key (the secure action itself isn't simulated; tests send the spell events).
function H.PressKey() H.Press(H.CastButton()) end
function H.Cast(id)
	H.Event("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", id or 131476)
end
function H.Reel()
	H.Event("UNIT_SPELLCAST_CHANNEL_STOP", "player", "guid", 131476)
	H.Event("LOOT_READY", true)
	H.Event("LOOT_CLOSED")
end

local passed = 0
-- A journal card's sections as text: "## heading" lines, then their lines; muted ones in brackets.
local function PageText(sections)
	local out = {}
	for _, section in ipairs(sections) do
		if section.heading then out[#out + 1] = "## " .. section.heading end
		for _, line in ipairs(section.lines) do
			out[#out + 1] = type(line) == "table" and ("(" .. line.text .. ")") or line
		end
	end
	return table.concat(out, "\n")
end
local function check(cond, msg)
	if not cond then error("FAIL: " .. msg, 2) end
	passed = passed + 1
end
-- The game knows Bindings.xml's actions (Options lists them as binding rows).
H.bindingActions = { "XPIEFFF_TOGGLE_MODE", "XPIEFFF_TOGGLE_LOG", "XPIEFFF_TOGGLE_JOURNAL" }
-- The newest message in the middle of the screen (Notify.Alert).
local function LastAlert() return H.alerts[#H.alerts] or "" end
local function bound(key) return H.bindings[key] end
local function none() return next(H.bindings) == nil end

-- Fresh login: nothing taken
local FFF = Load()
-- A test's own waters for a zone, in place of the pack's (the first pack to list a zone owns it).
local function TestWaters(waters)
	for zone in pairs(waters) do FFF.waters[zone] = nil end
	FFF.RegisterWaters("classic", waters)
end
check(XpieFFF_DB.settings.leaveDistance == 100, "default leave distance 100")
check(XpieFFF_DB.settings.oneKey == "SPACE", "the fishing key starts as Space")
H.Slash("key clear")
check(XpieFFF_DB.settings.oneKey == false, "cleared: false, not nil")
FFF = Load()
check(XpieFFF_DB.settings.oneKey == false, "a cleared key stays cleared after a reload (no default back)")
H.Slash("key <space>")
check(XpieFFF_DB.settings.oneKey == "SPACE", "key normalized")
check(none(), "no binding before fishing")
check(not H.logShown, "log closed at login")

-- 1. /fff mode on: log opens, key casts, CVars raised
H.Slash("mode on")
check(FFF:IsFishingModeActive(), "mode on")
check(H.logShown, "log opens with fishing mode")
check(bound("SPACE") == "CLICK XpieFFF_CastButton", "key casts")
check(H.cvars.SoftTargetInteract == "3", "soft target raised")

-- 2. Cast with the key -> reel -> catch
H.Cast()
check(bound("SPACE") == "INTERACTTARGET", "reel during channel")
H.Reel()
check(#FFF.session.catches == 1 and FFF.session.casts == 1, "catch logged")
check(bound("SPACE") == "CLICK XpieFFF_CastButton", "back to cast")

-- 2b. Other keys that cast Fishing (a bar slot with the spell, a bar macro, a key bound to the spell)
-- press our button while ready to cast, so they apply lures too; they go back while the bobber is out.
H.actionButtons = { { action = 5, bindingAction = "ACTIONBUTTON5" }, { action = 61, bindingAction = "MULTIACTIONBAR1BUTTON1" },
	{ action = 7, bindingAction = "ACTIONBUTTON7" } }
H.actions = { [5] = { "spell", 131474 }, [61] = { "macro", 3 }, [7] = { "spell", 12345 } }
H.macroSpells = { [3] = 131474 }
H.keyBindings = { ACTIONBUTTON5 = { "F" }, MULTIACTIONBAR1BUTTON1 = { "SHIFT-G" }, ACTIONBUTTON7 = { "7" },
	["SPELL Fishing"] = { "CTRL-F" } }
FFF:PLAYER_REGEN_DISABLED(); FFF:PLAYER_REGEN_ENABLED() -- any rebind picks them up
check(bound("F") == "CLICK XpieFFF_CastButton" and bound("SHIFT-G") == "CLICK XpieFFF_CastButton"
	and bound("CTRL-F") == "CLICK XpieFFF_CastButton", "the bar's Fishing button, a Fishing macro and a Fishing key all cast (and lure) through us")
check(bound("7") == nil, "other keys are left alone")

-- 3. Repositioning (< 100 yd) keeps fishing mode, and each cast moves the spot
H.pos.x = 40; H.Wait(2)
check(FFF:IsFishingModeActive(), "40 yd reposition keeps mode")
H.Cast()
check(bound("F") == nil and bound("SPACE") == "INTERACTTARGET", "while the bobber is out the other fishing keys are native again")
H.Reel()
H.actionButtons, H.actions, H.macroSpells, H.keyBindings = {}, {}, {}, {}
H.pos.x = 130; H.Wait(2)
check(FFF:IsFishingModeActive(), "walking the shore: 90 yd from the new spot keeps mode")
H.Cast(); H.Reel()

-- 4. Swimming in place releases the key but keeps mode
H.mv.swim = true; H.Wait(1)
check(none() and FFF:IsFishingModeActive(), "swimming releases key, keeps mode")
H.mv.swim = false; H.Step(1)
check(none(), "not re-bound right after leaving water")
H.Wait(1)
check(bound("SPACE"), "re-bound after settling")
-- Holding the key out of the water (a druid jumping across a river): never re-bound while it's down.
H.keysDown = { SPACE = true }
_G.IsKeyDown = function(key) return H.keysDown[key] end
H.mv.swim = true; H.Wait(1)
H.mv.swim = false; H.Wait(3)
check(none(), "out of the water with Space still held: not re-bound")
H.keysDown = {}
H.Step(0.2)
check(none(), "let go: not at once")
H.Wait(1)
check(bound("SPACE"), "re-bound once it's been let go long enough")
H.keysDown = { SPACE = true }; H.Wait(1)
check(bound("SPACE"), "holding the key on land while it's bound (casting) changes nothing")
H.keysDown = {}

-- 5. Leaving: 101 yd from the last cast spot ends it, closes the log, prints the summary
H.pos.x = 130 + 101; H.Wait(1.2)
check(not FFF:IsFishingModeActive(), "leaving ends fishing mode")
check(not H.logShown, "log closes")
check(none(), "key released")
check(H.cvars.SoftTargetInteract == "1" and H.cvars.SoftTargetInteractRange == "10", "CVars restored")
check(H.LastChat():find("^You stopped fishing. This session was") and H.LastChat():find("caught 3 fish", 1, true)
	and H.systemLines[#H.systemLines].text == H.LastChat(), "summary: a system chat line, no prefix: " .. H.LastChat())
check(XpieFFF_CharDB.sessions[1].ended, "session saved as ended")

-- 6. Action-bar cast (not our key) starts fishing mode at the new spot
H.Cast()
check(FFF:IsFishingModeActive() and H.logShown, "native cast starts mode and log")
check(bound("SPACE") == "INTERACTTARGET", "key reels a native cast")
H.Reel()

-- 7. Mount up and fly off: flying releases the key at once, distance ends the mode
H.mv.fly = true; H.Step(2)
check(none() and FFF:IsFishingModeActive(), "flying releases key")
H.pos.x = H.pos.x + 150; H.Wait(1.2)
check(not FFF:IsFishingModeActive(), "flying away ends mode")
H.mv.fly = false

-- 8. Instance change ends it
H.Cast(); H.Reel()
H.pos.instance = 1; H.Wait(1.2)
check(not FFF:IsFishingModeActive(), "changing instance ends mode")
H.pos.instance = 0

-- 9. /fff mode off and /fff stop end it with a summary; toggle starts again
H.Slash("mode")
check(FFF:IsFishingModeActive(), "toggle on")
H.Slash("mode")
check(not FFF:IsFishingModeActive() and not H.logShown, "toggle off")
check(XpieFFF_CharDB.sessions[#XpieFFF_CharDB.sessions].casts > 0, "empty on/off session not kept")
H.Slash("stop")
check(LastAlert():find("aren't fishing", 1, true), "stop when not fishing: a notice in the middle of the screen")
H.Cast(); H.Reel()
H.Slash("stop")
check(not FFF:IsFishingModeActive() and H.LastChat():find("caught 1 fish", 1, true), "stop prints summary")

-- 10. Idle timeout (5 min) ends it; ended time is the last activity
H.Cast(); H.Reel()
local lastActivity = H.clock
H.Wait(301)
check(not FFF:IsFishingModeActive(), "timeout ends mode")
check(XpieFFF_CharDB.sessions[#XpieFFF_CharDB.sessions].ended == lastActivity, "timeout ends at last activity")

-- 11. Never ends mid-cast
H.Cast()
H.pos.x = H.pos.x + 500; H.Wait(2)
check(FFF:IsFishingModeActive(), "no end while channeling")
H.Reel(); H.Wait(1.2)
check(not FFF:IsFishingModeActive(), "ends once the channel is over")
H.pos.x = 0

-- 12. /reload mid-session resumes with key and log; leaving after reload still works
H.Cast(); H.Reel()
local count = #XpieFFF_CharDB.sessions
FFF = Load()
H.Step(1)
check(FFF:IsFishingModeActive() and H.logShown, "resumes after reload")
check(bound("SPACE") == "CLICK XpieFFF_CastButton", "key after reload")
check(#XpieFFF_CharDB.sessions == count, "same session")
H.pos.x = 200; H.Wait(1.2)
check(not FFF:IsFishingModeActive(), "leave check works after reload")
H.pos.x = 0

-- 13. No position (instances): only the timeout applies, no errors
H.pos.none = true
H.Cast(); H.Reel(); H.Wait(5)
check(FFF:IsFishingModeActive(), "no position keeps mode")
H.Slash("stop")
H.pos.none = nil

-- 14. /fff distance
H.Slash("distance 60")
check(XpieFFF_DB.settings.leaveDistance == 60, "distance set")
H.Cast(); H.Reel()
H.pos.x = 61; H.Wait(1.2)
check(not FFF:IsFishingModeActive(), "60 yd distance honored")
H.Slash("distance abc")
check(XpieFFF_DB.settings.leaveDistance == 60, "bad distance ignored")
H.Slash("distance 100")

-- 15. Combat releases and restores
H.pos.x = 0
H.Slash("mode on")
H.Event("PLAYER_REGEN_DISABLED")
check(none(), "combat releases")
H.Event("PLAYER_REGEN_ENABLED")
check(bound("SPACE"), "restored after combat")
H.Slash("mode off")

-- 16. Crash with mode on: CVars restored on next login (session too old to resume)
H.Slash("mode on")
check(H.cvars.SoftTargetInteract == "3", "raised")
H.clock = H.clock + 3600
FFF = Load()
check(not FFF:IsFishingModeActive(), "stale session not resumed")
check(H.cvars.SoftTargetInteract == "1" and XpieFFF_DB.settings.savedCVars == nil, "CVars restored after crash")

-- 17. autoMode off: a native cast doesn't start fishing mode
XpieFFF_DB.settings.autoMode = false
H.Cast(); H.Reel()
check(not FFF:IsFishingModeActive(), "autoMode off respected")
XpieFFF_DB.settings.autoMode = true

-- 18. Key parsing is XpieUI: Core's (Keys.NormalizeKey, tested there)
H.Slash("key Shift - Button4")
check(XpieFFF_DB.settings.oneKey == "SHIFT-BUTTON4", "key parse")
H.Slash("key shift")
check(XpieFFF_DB.settings.oneKey == "SHIFT-BUTTON4" and H.LastChat():find("isn't a key name", 1, true), "modifier-only rejected")
H.Slash("key SPACE")


---------------------------------------------------------------------------
-- Phase 2: pack, weights, records, journal, tooltips, export
---------------------------------------------------------------------------
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.lootItem, H.lootQty = 37, 6303, 1
FFF = Load()
local realRandom = math.random
local function CatchWith(item, roll, qty)
	H.lootItem, H.lootQty = item, qty or 1
	math.random = function() return roll end
	H.Cast(); H.Reel()
	math.random = realRandom
	return FFF.session.catches[#FFF.session.catches]
end
local function ChatHas(text)
	for i = #H.chat, math.max(1, #H.chat - 5), -1 do
		if H.chat[i]:find(text, 1, true) then return true end
	end
	return false
end

-- 19. The Classic pack registers through the public API
check(FFF.packs.classic and FFF.fish[6303] and FFF.fish[6303].packId == "classic", "classic pack registered")
local caught0, total = FFF:GetJournalProgress()
check(caught0 == 0 and total == 44, "journal progress 0 / 44, got " .. caught0 .. "/" .. total)
check(FFF.fish[13759].when == "night" and FFF.fish[19807].event == "stv", "pack notes carried")

-- 20. First catch: weight rolled from the size class, zone climbed, collection + record, chat
local c = CatchWith(6303, 0.5)
check(c.weight == 0.27, "small fish at u=0.5 weighs 0.27 lb, got " .. tostring(c.weight))
check(c.zoneMap == 37, "zone map")
check(XpieFFF_DB.collection[6303].count == 1, "collection counted")
check(XpieFFF_DB.records[6303].best.w == 0.27 and XpieFFF_DB.records[6303].best.char == "Tester-TestRealm", "first record")
check(not ChatHas("New fish"), "no chat line for a new fish")

-- 21. Heavier catch: new personal best, per-zone best too
c = CatchWith(6303, 0.9)
check(c.weight == 0.84, "u=0.9 weighs 0.84 lb, got " .. tostring(c.weight))
check(XpieFFF_DB.records[6303].best.w == 0.84 and not ChatHas("New personal best"), "personal best recorded, no chat line")
check(XpieFFF_DB.records[6303].zones[37].w == 0.84, "zone best")

-- 22. Lighter catch: no change, no announcement
local chatBefore = #H.chat
CatchWith(6303, 0.6)
check(XpieFFF_DB.records[6303].best.w == 0.84, "lighter catch keeps record")
check(not ChatHas("New personal best") or #H.chat == chatBefore, "no announcement for a lighter fish")

-- 23. A stack keeps the heaviest roll
local rolls = { 0.2, 0.95, 0.4 }
local i = 0
local w = FFF.RollWeight(6303, 3, function() i = i + 1; return rolls[i] end)
check(w == FFF.RollWeight(6303, 1, function() return 0.95 end), "stack keeps heaviest")

-- 24. Sub-zone maps climb to their zone; learned zones show in the journal
H.map = 469
c = CatchWith(6291, 0.3)
check(c.zoneMap == 27 and XpieFFF_DB.learned.zones[6291][469] == 1, "New Tinkertown -> Dun Morogh")
local detail = PageText(FFF:GetJournalDetail(6291))
check(detail:find("Loch Modan", 1, true) and detail:find("Also caught by you in: Dun Morogh", 1, true), "journal zones: " .. detail)
H.map = 37

-- 25. Junk: counted as loot, but no weight, record, journal entry or announcement
chatBefore = #H.chat
c = CatchWith(45198, 0.5)
check(c.weight == nil and XpieFFF_DB.records[45198] == nil, "junk has no weight or record")
check(XpieFFF_DB.collection[45198].count == 1, "junk still counted as loot")
check(#H.chat == chatBefore, "junk not announced")

-- 26. A fish no pack knows: default size class, listed under Other catches
c = CatchWith(41812, 0.99)
check(c.tier == 1 and c.weight == FFF.RollBandWeight(41812, 1, 1, function() return 0.99 end) and c.weight < 0.5 + 9.5 * 0.4,
	"unknown fish uses the medium class")
local groups = FFF:GetJournalEntries("all")
local other = groups[#groups]
check(other.id == "other" and #other.items == 1 and other.items[1] == 41812, "other catches lists unknown fish only")

-- 27. Journal filters and search
local function Items(filter, search)
	local n = 0
	for _, g in ipairs(FFF:GetJournalEntries(filter, search)) do
		if g.id == "classic" then n = #g.items end
	end
	return n
end
check(Items("caught") == 2 and Items("uncaught") == 42 and Items("all") == 44, "filters")
check(Items("all", "fish6303") == 1 and Items("caught", "FISH6291") == 1, "search is plain and case-insensitive")
check(select(1, FFF:GetJournalProgress()) == 2, "progress counts caught pack fish")

-- 28. Tooltips: caught fish, uncaught registered fish, and nothing on junk
local function Tooltip(id)
	local t = { lines = {} }
	function t:AddLine(text) self.lines[#self.lines + 1] = text end
	function t:AddDoubleLine(a, b) self.lines[#self.lines + 1] = a .. ": " .. b end
	H.tooltipPostCall(t, { id = id })
	return table.concat(t.lines, "\n")
end
local tip = Tooltip(6303)
check(tip:find("Personal best: 0.84 lb (Elwynn Forest)", 1, true) and tip:find("Times caught: 3", 1, true), "fish tooltip: " .. tip)
check(not tip:find("Fishing For Fun", 1, true) and not tip:find(os.date("%d/%m/%Y", H.clock), 1, true),
	"no addon title or real-world date in the tooltip (immersion)")
tip = Tooltip(13422)
check(tip:find("Weight range: 3.00 lb to 35.00 lb", 1, true) and tip:find("Times caught: 0", 1, true)
	and not tip:find("Personal best", 1, true), "uncaught fish tooltip: " .. tip)
check(Tooltip(45198) == "" and Tooltip(2589) == "", "no lines on junk or other items")

-- 29. Session log shows the heaviest weight per fish
local function LogRow(text)
	for _, row in ipairs(FFF:GetLogLines()) do
		if row.left:find(text, 1, true) then return row end
	end
end
local fishRow = LogRow("Fish6303|r")
check(fishRow and fishRow.right:find("0.84 lb", 1, true), "log shows best weight in the right column")

-- 30. Export is valid Lua with what was learned
local text = FFF:BuildExport()
local data = assert(loadstring(text))()
check(data[6303] and data[6303].pack == "classic" and data[6303].count == 3 and data[6303].zones[37] == 3, "export 6303")
check(data[41812] and data[41812].pack == nil and data[45198] == nil, "export: unknown fish in, junk out")

-- 31. Records survive /reload
H.Slash("stop")
FFF = Load()
check(FFF:GetRecord(6303).best.w == 0.84, "records persist")
-- Saved data from before announcements were removed loses those settings
XpieFFF_DB.schemaVersion, XpieFFF_DB.settings.announce, XpieFFF_DB.settings.announceTo = 1, false, "GUILD"
FFF = Load()
check(XpieFFF_DB.settings.announce == nil and XpieFFF_DB.settings.announceTo == nil and XpieFFF_DB.schemaVersion == 6,
	"old announce settings cleared")
check(FFF:GetRecord(6303).best.w == 0.84, "and nothing else touched")
-- Schema 4: the by-weight playtest's tiers are cleared once (Xpie); weights and bests stay.
do
	local rec = XpieFFF_DB.records[6303]
	rec.tier, rec.cites, rec.legends = 4, 2, { [37] = 1 }
	XpieFFF_DB.specimens = { pity = { [3] = 9 } }
	XpieFFF_DB.schemaVersion = 3
	FFF = Load()
	rec = XpieFFF_DB.records[6303]
	check(rec.tier == nil and rec.cites == nil and rec.legends == nil and rec.best.w == 0.84
		and not (XpieFFF_DB.specimens and XpieFFF_DB.specimens.pity and XpieFFF_DB.specimens.pity[3]),
		"playtest tiers, citations, Legendaries and pity cleared; the best weight stays")
end

-- 33. Weight curve: min at u=0, max at u=1, half the rolls in the bottom 18%
check(FFF.RollWeight(13422, 1, function() return 0 end) == 3 and FFF.RollWeight(13422, 1, function() return 1 end) == 35,
	"range ends")
math.randomseed(7)
local low, n = 0, 20000
for _ = 1, n do
	if FFF.RollWeight(13422) < 3 + 32 * 0.18 then low = low + 1 end
end
check(math.abs(low / n - 0.5) < 0.02, "skew: " .. low / n)

-- 33b. Specimen tiers (docs/Specimen-Tier-Tuning.md): per-hour rates, zone weights, pity, weight in the tier's band
do
	XpieFFF_DB, XpieFFF_CharDB = nil, nil
	FFF = Load()
	H.toasts = {}
	local function Loot()
		local list = {}
		for _, t in ipairs(H.toasts) do
			if t.template == "LootWonAlertFrameTemplate" then list[#list + 1] = t end
		end
		return list
	end
	local T = FFF.TIER_TUNING

	-- §8: legendary fish, counted from the installed packs (fish with native waters), each item once.
	local counts, total = FFF.GetLegendaryFishCounts(), FFF.GetLegendaryFishCount()
	check(total == 42 and counts.classic == 42, "legendary fish: 42 of the Classic pack's 44 (2 have no native waters)")
	io.write(("  report: legendary fish classic %d, total %d -> %.2f Legendaries per hour"):format(counts.classic, total,
		FFF.GetTierRates()[5]) .. "\n")
	check(FFF.GetTierRates(42)[5] == 1 and FFF.GetTierRates(150)[5] == 1.5 and FFF.GetTierRates()[3] == 6,
		"§1 rates: Legendary max(1, fish / 100) per hour, Rare 6")
	FFF.RegisterPack({ id = "test-extra", name = "Test" })
	FFF.RegisterFish("test-extra", { [99001] = { sizeClass = "small", native = { [1] = true } } })
	check(FFF.GetLegendaryFishCount() == 43, "a pack registering later is counted")
	FFF.fish[99001], FFF.packs["test-extra"] = nil, nil
	table.remove(FFF.packOrder, #FFF.packOrder)
	FFF.ResetLegendaryFishCount()

	-- Catch rate: the default until there's enough fishing, then measured and clamped.
	check(FFF:GetCatchRate() == 60, "CPH defaults to 60")
	XpieFFF_DB.specimens.rates = { { fish = 100, seconds = 3600 } }
	check(FFF:GetCatchRate() == 100, "measured: 100 fish in an hour")
	XpieFFF_DB.specimens.rates = { { fish = 1000, seconds = 3600 } }
	check(FFF:GetCatchRate() == 300, "clamped to 300")
	XpieFFF_DB.specimens.rates = {}

	-- §5 shares: the zone's listed fish start even; your catches there count on top.
	local shares = FFF:GetZoneShares(48, 6291)
	local share6291, natives = 0, 0
	for _, e in ipairs(shares) do
		if e.item == 6291 then share6291 = e.share end
		if e.native then natives = natives + 1 end
	end
	check(#shares >= 3 and math.abs(share6291 - 1 / #shares) < 1e-9 and natives >= 1, "Loch Modan's fish start even")

	-- Integration: a roll of 0.0001 wins the top tier on offer; 0.99 wins nothing (Common).
	-- Raw Brilliant Smallfish (6291) is native to Loch Modan (48), not to Elwynn (37).
	H.map = 48
	c = CatchWith(6291, 0.0001)
	local rec = XpieFFF_DB.records[6291]
	local legendaryLine = 0.1 + 2.4 * T.bands[5][1]
	check(c.tier == 5 and c.weight >= legendaryLine - 0.01 and rec.specimens[5].w == c.weight and rec.legends[48] == 1,
		"a Legendary in native waters, in the top band: " .. tostring(c.weight))
	check(#Loot() == 2 and Loot()[1].label == "Added to your journal"
		and Loot()[2].label == "Legendary specimen: " .. FFF.FormatWeight(c.weight), "toasts: new to the journal, and the Legendary")
	local legendaryWeight = c.weight
	H.map = 37
	c = CatchWith(6291, 0.0001)
	check(c.tier == 4 and c.weight < legendaryWeight and rec.legends[37] == nil, "the same roll elsewhere: Epic, and lighter")
	check(rec.cites == 2 and rec.tier == 5 and rec.specimens[4] and #Loot() == 3 and Loot()[3].label:find("^Epic specimen: "),
		"Epic, not a personal best: a citation and a toast all the same")
	c = CatchWith(6291, 0.99)
	check(c.tier == 1 and rec.cites == 2 and #Loot() == 3, "a Common one: no citation, no toast")
	c = CatchWith(6291, 0.07)
	check(c.tier == 3 and rec.cites == 3 and #Loot() == 3, "a Rare one: a citation, no toast (not a personal best)")
	local rareWeight = rec.specimens[3].w
	CatchWith(6291, 0.08)
	check(rec.specimens[3].w == math.max(rareWeight, c.weight), "each tier keeps its heaviest specimen")

	-- Toasts: a new personal best of any tier; none when lighter; an Epic new best is one toast.
	c = CatchWith(6303, 0.99)
	check(#Loot() == 4 and Loot()[4].label == "Added to your journal", "the first catch of a fish: added to your journal")
	c = CatchWith(6303, 0.2)
	check(c.tier == 2 and #Loot() == 5 and Loot()[5].label == "New personal best: " .. FFF.FormatWeight(c.weight),
		"an Uncommon new personal best: toast")
	CatchWith(6303, 0.99)
	check(#Loot() == 5, "lighter: no toast")
	c = CatchWith(6303, 0.0001)
	check(c.tier == 4 and #Loot() == 6 and Loot()[6].label == "Epic specimen, new best: " .. FFF.FormatWeight(c.weight),
		"an Epic new best: one toast")
	check(c.tier ~= 5, "no Legendary for a fish with no native waters")

	-- Shown: tier colors in the log, best specimen in the tooltip and journal.
	local row = LogRow("Fish6291")
	check(row and row.right:find("|cffff8000", 1, true), "the log colors a fish's best weight by its tier")
	local tip = Tooltip(6291)
	check(tip:find("|cffff8000Legendary|r", 1, true), "tooltip: best specimen, in its color")
	local page = PageText(FFF:GetJournalDetail(6291))
	check(page:find("Best specimen: Legendary", 1, true) and page:find("Citations: 4", 1, true), "journal: best specimen and citations")
	H.Slash("stop")
	H.chat = {}
	local realPrint, printed = print, {}
	print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
	local ok, err = pcall(H.Slash, "debug odds")
	print = realPrint
	local out = table.concat(printed, "\n")
	check(ok and table.concat(H.chat, "\n"):find("debug odds", 1, true) and out:find("legendary fish: 42", 1, true)
		and out:find("catch rate", 1, true) and FFF.debugMode ~= true, "/fff debug odds: " .. tostring(err))

	-- §7 pity: with every roll failing, each tier lands exactly at its guarantee (60 catches an hour).
	local zone = { { item = 1, share = 1, native = true } }
	local pity, first = {}, {}
	for n = 1, 130 do
		FFF.CountPityCatch(pity, true)
		local tier, forced = FFF.RollTier({ item = 1, zone = zone, owned = {}, cph = 60, pity = pity,
			rates = FFF.GetTierRates(100) }, function() return 0.999999 end)
		FFF.ResetPity(pity, tier)
		if tier > 1 and not first[tier] then first[tier] = { n = n, forced = forced } end
	end
	check(first[3] and first[3].n == 20 and first[4].n == 40 and first[5].n == 120 and first[5].forced and first[2] == nil,
		"pity: Rare at 20 minutes, Epic at 40, Legendary at 120, nothing for Uncommon")
	pity = {}
	for _ = 1, 50 do FFF.CountPityCatch(pity, false) end
	check(pity[5] == nil and pity[4] == 50, "Legendary pity only counts where a fish is native")

	-- §7 weighting: in one zone, Legendaries spread about evenly over its fish, whatever their shares.
	local skewed = { 0.25, 0.18, 0.14, 0.11, 0.09, 0.07, 0.06, 0.04, 0.035, 0.025 }
	local function Zone(base)
		local z = {}
		for k, sh in ipairs(skewed) do z[k] = { item = base + k, share = sh, native = true } end
		return z
	end
	local function PickFish(z, rnd)
		local r, acc = rnd(), 0
		for _, e in ipairs(z) do
			acc = acc + e.share
			if r < acc then return e.item end
		end
		return z[#z].item
	end
	math.randomseed(5)
	zone = Zone(0)
	local got, legendaries = {}, 0
	for _ = 1, 10000 do
		local item = PickFish(zone, math.random)
		local tier = FFF.RollTier({ item = item, zone = zone, owned = {}, cph = 60, pity = {}, rates = { [2] = 0, [3] = 0, [4] = 0, [5] = 6 } })
		if tier == 5 then got[item] = (got[item] or 0) + 1; legendaries = legendaries + 1 end
	end
	local even = true
	for k = 1, 10 do even = even and math.abs((got[k] or 0) - legendaries / 10) < legendaries / 10 * 0.3 end
	check(legendaries > 500 and even, "Legendaries spread evenly over the zone's fish: " .. legendaries)

	-- §7 simulation: 100 hours, the player always fishing the zone missing the most Legendaries.
	local function Simulate(fishCount, cph)
		local zones, owned = {}, {}
		for z = 1, fishCount / 10 do zones[z] = Zone(z * 100) end
		local tally, sim = { 0, 0, 0, 0, 0 }, {}
		local rates = FFF.GetTierRates(fishCount)
		for _ = 1, 100 * cph do
			local best, missing = nil, -1
			for _, z in ipairs(zones) do
				local m = 0
				for _, e in ipairs(z) do if not owned[e.item] then m = m + 1 end end
				if m > missing then best, missing = z, m end
			end
			local item = PickFish(best, math.random)
			FFF.CountPityCatch(sim, true)
			local tier = FFF.RollTier({ item = item, zone = best, owned = owned, cph = cph, pity = sim, rates = rates })
			FFF.ResetPity(sim, tier)
			tally[tier] = tally[tier] + 1
			if tier == 5 then owned[item] = true end
		end
		local have = 0
		for _ in pairs(owned) do have = have + 1 end
		return have / fishCount, tally[3] / 100, tally[4] / 100, tally[5] / 100
	end
	math.randomseed(9)
	for _, fishCount in ipairs({ 100, 150, 200 }) do
		for _, cph in ipairs({ 60, 150 }) do
			local collected, rares, epics, legends = Simulate(fishCount, cph)
			io.write(("  sim: %d fish, %d catches/h: %.0f%% Legendaries collected; per hour %.1f Rare, %.1f Epic, %.2f Legendary")
				:format(fishCount, cph, collected * 100, rares, epics, legends) .. "\n")
			check(collected >= 0.8 and rares >= 6 and epics >= 3 and legends >= 1,
				("100 hours, %d fish at %d/h: goals met"):format(fishCount, cph))
		end
	end
end

-- 33c. Ranks and titles (phase 3b, docs/Rank-XP-Tuning.md): XP, gates, toasts, the log's rank bar
do
	XpieFFF_DB, XpieFFF_CharDB = nil, nil
	FFF = Load()
	H.toasts, H.sounds = {}, {}
	local function Achievements()
		local list = {}
		for _, t in ipairs(H.toasts) do
			if t.template == "AchievementAlertFrameTemplate" then list[#list + 1] = t end
		end
		return list
	end
	check(FFF:GetRank() == 0 and FFF:GetRankBarText() == "No rank yet: 0 / 0 XP", "no rank before the first fish")

	-- XP per fish (spec section 1).
	check(FFF.CatchXP(1, false, 1) == 1 and FFF.CatchXP(2, false, 2) == 4 and FFF.CatchXP(3, false, 4) == 12
		and FFF.CatchXP(4, false, 5) == 30 and FFF.CatchXP(5, false, 5) == 100, "tier XP: 1 / 4 / 12 / 30 / 100")
	check(FFF.CatchXP(1, true, nil) == 21, "a first catch: +20")
	check(FFF.CatchXP(4, false, 2) == 30 + 20, "Uncommon to Epic: two steps, +20")
	check(FFF.CatchXP(3, true, nil) == 12 + 20 + 20, "a first catch at Rare: +20, and two steps up from Common")

	-- A real catch: XP saved account-wide and in the session; Greenhorn quietly needs only the first fish.
	H.map = 37
	local c = CatchWith(6303, 0.99) -- Common, new
	check(c.tier == 1 and XpieFFF_DB.rank.xp == 21 and FFF.session.xp == 21, "first fish: 21 XP, in the session too")
	local a = Achievements()
	check(#a == 1 and a[1].title == "Rank reached" and a[1].name == "Greenhorn", "Greenhorn reached: the achievement popup")
	check(XpieFFF_DB.rank.key == "greenhorn" and FFF:GetRankBarText() == "Greenhorn: 21 / 200 XP", "toward Deckhand")

	-- Ranks need XP and gates (spec section 2).
	local ids = {}
	for id in pairs(FFF.fish) do if FFF.CanBeLegendary(id) then ids[#ids + 1] = id end end
	table.sort(ids)
	local function Give(n, e, l, xp)
		XpieFFF_DB.records, XpieFFF_DB.collection = {}, {}
		for k = 1, math.max(n, 1) do
			local id = ids[k]
			XpieFFF_DB.collection[id] = { count = 1 }
			if k <= n then
				local rec = { zones = {}, best = { w = 1 }, cites = 1, tier = k <= e and 4 or 3, specimens = {} }
				if k <= l then rec.tier, rec.specimens[5], rec.legends = 5, { w = 2 }, { [k] = 1 } end
				XpieFFF_DB.records[id] = rec
			end
		end
		XpieFFF_DB.rank = { xp = xp }
	end
	local function RankName() return FFF:GetRankName(FFF:GetRank()) end
	Give(0, 0, 0, 5000)
	check(RankName() == "Greenhorn", "5,000 XP but no citation: still a Greenhorn")
	Give(10, 1, 0, 2999)
	check(RankName() == "Angler", "10 cited, 1 Epic, 2,999 XP: Angler")
	Give(10, 1, 0, 3000)
	check(RankName() == "Seasoned Angler", "3,000 XP: Seasoned Angler")
	Give(20, 10, 2, 60000)
	check(RankName() == "Trophy Angler III", "60,000 XP, 2 Legendaries: Trophy Angler III (Grand needs 3)")
	Give(20, 10, 3, 53000)
	check(RankName() == "Grand Angler" and FFF:GetRankBarText() == "Grand Angler" and not FFF:GetRankProgress().next, "the top")
	Give(12, 2, 0, 4100)
	local progress = FFF:GetRankProgress()
	check(RankName() == "Seasoned Angler" and progress.xpNeed == 8000 and #progress.gates == 2
		and FFF:GetRankBarText() == "Seasoned Angler: 4,100 / 8,000 XP", "toward Trophy Angler I")
	XpieFFF_DB.rank.key = "trophy1"
	check(RankName() == "Trophy Angler I", "a rank reached is kept")

	-- Toasts only from a catch; login catches up quietly. Each title once.
	Give(15, 5, 1, 18000)
	XpieFFF_DB.records[ids[2]].cites = 10
	XpieFFF_DB.angler = nil
	H.toasts = {}
	FFF = Load()
	check(#Achievements() == 0 and XpieFFF_DB.rank.key == "trophy2", "on load: caught up quietly, no popup")
	Give(18, 8, 1, 18000)
	XpieFFF_DB.rank.key = "trophy2"
	XpieFFF_DB.records[ids[2]].cites = 10
	XpieFFF_DB.angler = nil
	local ranks = {}
	FFF:On("RANK_UP", function(_, rank, key) ranks[#ranks + 1] = key end)
	XpieFFF_DB.rank.xp = 33999
	FFF:UpdateAngler(true)
	local names = {}
	for _, t in ipairs(Achievements()) do names[#names + 1] = t.title .. ": " .. t.name end
	local text = table.concat(names, " | ")
	check(#ranks == 0 and text:find("Title earned: Leviathan Hunter", 1, true)
		and text:find("Title earned: Fish" .. ids[2] .. " Specialist", 1, true), "titles: " .. text)
	XpieFFF_DB.rank.xp = 34000
	FFF:UpdateAngler(true)
	check(ranks[1] == "trophy3" and Achievements()[#Achievements()].name == "Trophy Angler III", "RANK_UP and its popup")
	local before = #Achievements()
	FFF:UpdateAngler(true)
	check(#Achievements() == before, "each only once")

	-- Titles: Specialist names drop "Raw "; the Legendary capstones.
	local getName = C_Item.GetItemNameByID
	C_Item.GetItemNameByID = function() return "Raw Sagefish" end
	local specialist = FFF:GetSpecialistName(99999)
	C_Item.GetItemNameByID = getName
	check(specialist == "Sagefish Specialist", "Specialist drops a leading 'Raw ': " .. tostring(specialist))
	local function HasTitle(key)
		for _, t in ipairs(FFF:GetTitles()) do if t.key == key then return true end end
	end
	Give(42, 42, 4, 0)
	check(HasTitle("leviathan") and not HasTitle("talltales") and not HasTitle("unsinkable"), "4 Legendaries in 4 waters")
	Give(42, 42, 5, 0)
	check(HasTitle("talltales"), "Teller of Tall Tales: Legendaries in 5 different waters")
	Give(42, 42, 42, 0)
	check(HasTitle("unsinkable"), "the Unsinkable: every Legendary of the Classic pack")

	-- Fish tooltip: the Specialist title.
	Give(15, 3, 1, 9000)
	XpieFFF_DB.records[ids[2]].cites = 10
	check(Tooltip(ids[2]):find("Title: Fish" .. ids[2] .. " Specialist", 1, true), "tooltip: Specialist title")

	-- The log's rank bar: fixed at the bottom, filled with XP toward the next rank; hover for the rank, XP, gates.
	FFF:ShowLog()
	local bar = H.FindFrame("XpieFFF_LogFrame").rankBar
	check(bar and bar.value == 9000 and bar.max == 18000 and bar.color == "green", "rank bar: 9,000 / 18,000 XP")
	bar.scripts.OnEnter(bar)
	local tip = table.concat(H.tooltip, "\n")
	check(bar.Text.shown and bar.Text.text == "Trophy Angler I: 9,000 / 18,000 XP" and tip:find("Next rank: Trophy Angler II", 1, true)
		and tip:find("Experience: 9,000 / 18,000", 1, true) and tip:find("Species cited: 15 / 15", 1, true)
		and tip:find("Species at Epic: 3 / 5", 1, true), "hover: " .. tip)
	bar.scripts.OnLeave(bar)

	-- Your title over the rank bar (Settings > Fishing Log > Title): the newest earned by default.
	local log = H.FindFrame("XpieFFF_LogFrame")
	-- "+N XP" over the rank bar after a catch: fades in, holds, fades out; a second catch adds to it.
	local popup = log.xpPopup
	local xpBefore = XpieFFF_DB.rank.xp
	local sessionXP = FFF:GetSession() and FFF:GetSession().xp
	FFF:AwardCatchXP({ tier = 2 }, false, 2)
	check(popup.shown and popup.Text.text == "+4 XP", "a catch: +4 XP over the rank bar")
	popup.scripts.OnUpdate(popup, 0.5)
	FFF:AwardCatchXP({ tier = 1 }, false, 2)
	check(popup.shown and popup.Text.text == "+5 XP", "another while it shows: added up")
	for _ = 1, 40 do popup.scripts.OnUpdate(popup, 0.1) end
	check(not popup.shown, "faded out after a couple of seconds")
	XpieFFF_DB.rank.xp = xpBefore
	if FFF:GetSession() then FFF:GetSession().xp = sessionXP end
	XpieFFF_DB.angler.titles = { ["specialist:" .. ids[2]] = 100, unsinkable = 200, leviathan = 50 }
	FFF:RefreshLog()
	check(log.playerTitle.shown and log.playerTitle.text == "|cffffffffTester|r the Unsinkable", "newest: Name the Unsinkable")
	local choices = {}
	for _, c in ipairs(H.settingsChoices.XPIEUI_FFF_LOG_TITLE()) do choices[#choices + 1] = c.value end
	check(table.concat(choices, ",") == "newest,none,unsinkable,specialist:" .. ids[2] .. ",leviathan",
		"the setting lists the earned titles, newest first: " .. table.concat(choices, ","))
	H.settings.XPIEUI_FFF_LOG_TITLE.set("specialist:" .. ids[2])
	check(log.playerTitle.text == "Fish" .. ids[2] .. " Specialist", "a Specialist title stands alone")
	-- Too wide for the log: two lines, the fish over "Specialist" (or the name over the title), centered.
	log.playerTitle.GetUnboundedStringWidth = function() return 500 end
	FFF:RefreshLog()
	check(log.playerTitle.text == "Fish" .. ids[2] .. "\nSpecialist", "narrow log: the fish, then Specialist")
	log.playerTitle.GetUnboundedStringWidth = nil
	H.settings.XPIEUI_FFF_LOG_TITLE.set("leviathan")
	check(log.playerTitle.text == "|cffffffffTester|r, Leviathan Hunter", "Name, Leviathan Hunter")
	H.settings.XPIEUI_FFF_LOG_TITLE.set("none")
	check(not log.playerTitle.shown, "None: no title line")
	H.settings.XPIEUI_FFF_LOG_TITLE.set("newest")
	check(XpieFFF_DB.settings.log.title == nil and log.playerTitle.shown, "back to the newest")

	-- Settings > Fishing For Fun > Trophies, ranks and titles: all or nothing.
	check(H.settings.XPIEUI_FFF_TROPHIES.get() == true and H.settings.XPIEUI_FFF_LOG_TITLE.enabled(), "on by default")
	H.settings.XPIEUI_FFF_TROPHIES.set(false)
	check(not log.rankBar.shown and not log.playerTitle.shown, "off: the log has no rank bar and no title")
	check(not H.settings.XPIEUI_FFF_LOG_TITLE.enabled(), "off: the title setting greyed out")
	check(not Tooltip(ids[2]):find("Title:", 1, true), "off: no title in fish tooltips")
	H.toasts = {}
	FFF:UpdateAngler(true)
	XpieFFF_DB.angler.titles["specialist:" .. ids[2]] = nil
	FFF:UpdateAngler(true)
	check(#H.toasts == 0 and XpieFFF_DB.angler.titles["specialist:" .. ids[2]], "off: titles still earned, quietly")
	local opensTo = XpieFFF_DB.settings.journal.page
	XpieFFF_DB.settings.journal.page = "collection"
	FFF:ShowJournal()
	local recipes, recipesPoint
	for _, frame in ipairs(H.frames) do
		if rawget(frame, "categoryID") == "recipes" then recipes = frame end
	end
	recipes.SetPoint = function(_, point) recipesPoint = point end
	FFF:SetCollectionCategory("trophies")
	local trophyButton
	for _, frame in ipairs(H.frames) do
		if rawget(frame, "categoryID") == "trophies" then trophyButton = frame end
	end
	check(trophyButton and not trophyButton.shown and not H.FindFrame("XpieFFF_TrophiesView").shown,
		"off: no Trophies button; the journal stays on Fish")
	check(recipesPoint == "TOPRIGHT", "off: Recipes back in the right-hand spot")
	recipes.SetPoint = nil
	H.settings.XPIEUI_FFF_TROPHIES.set(true)
	FFF.RefreshJournal()
	check(trophyButton.shown and log.rankBar.shown and log.playerTitle.shown and H.settings.XPIEUI_FFF_LOG_TITLE.enabled(),
		"on again: all back")
	FFF:HideJournal()
	XpieFFF_DB.settings.journal.page = opensTo
	FFF:HideLog()

	-- /fff debug odds: rank, XP, session XP per hour, the next rank's gaps.
	local realPrint, printed = print, {}
	print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
	pcall(H.Slash, "debug odds")
	print = realPrint
	local out = table.concat(printed, "\n")
	check(out:find("rank: Trophy Angler I, 9000 XP", 1, true) and out:find("next: Trophy Angler II, still needs 9000 XP, 2 Species at Epic", 1, true),
		"debug odds: rank and gaps")

	-- Spec section 6.6: 100 hours with the Classic pack, the angler in the zone with the most species not yet at
	-- Epic among the 15 zones with the most fish. Grand Angler by hour 100 in at least 95% of seeds; Trophy Angler I
	-- never before hour 8.
	XpieFFF_DB, XpieFFF_CharDB = nil, nil
	FFF = Load()
	local zoneFish = {}
	for _, fish in pairs(FFF.fish) do
		if not fish.junk then
			for map in pairs(fish.zones or {}) do zoneFish[map] = (zoneFish[map] or 0) + 1 end
		end
	end
	local zoneList = {}
	for map in pairs(zoneFish) do zoneList[#zoneList + 1] = map end
	table.sort(zoneList, function(x, y) return zoneFish[x] > zoneFish[y] or (zoneFish[x] == zoneFish[y] and x < y) end)
	local zones = {}
	for k = 1, math.min(15, #zoneList) do
		local z = FFF:GetZoneShares(zoneList[k])
		local native = false
		for _, e in ipairs(z) do native = native or e.native end
		zones[k] = { list = z, native = native }
	end
	local rates = FFF.GetTierRates()
	local function Run(cph)
		local best, cites, owned, pity = {}, {}, {}, {}
		local stats = { caught = 0, cited = 0, epic = 0, legendary = 0 }
		local xp, rank, reached, here, dirty = 0, 0, {}, nil, true
		for n = 1, 100 * cph do
			if dirty then
				local most = -1
				for _, z in ipairs(zones) do
					local m = 0
					for _, e in ipairs(z.list) do if (best[e.item] or 0) < 4 then m = m + 1 end end
					if m > most then here, most = z, m end
				end
				dirty = false
			end
			local r, acc, item = math.random(), 0, nil
			for _, e in ipairs(here.list) do
				acc = acc + e.share
				if r < acc then item = e.item break end
			end
			item = item or here.list[#here.list].item
			FFF.CountPityCatch(pity, here.native)
			local tier = FFF.RollTier({ item = item, zone = here.list, owned = owned, cph = cph, pity = pity, rates = rates })
			FFF.ResetPity(pity, tier)
			local previous = best[item]
			xp = xp + FFF.CatchXP(tier, previous == nil, previous)
			stats.caught = stats.caught + 1
			if tier >= 3 and not cites[item] then cites[item] = true; stats.cited = stats.cited + 1 end
			if tier >= 4 and (previous or 0) < 4 then stats.epic = stats.epic + 1; dirty = true end
			if tier == 5 and not owned[item] then owned[item] = true; stats.legendary = stats.legendary + 1 end
			best[item] = math.max(previous or 0, tier)
			local now = FFF.RankFor(stats, xp)
			while rank < now do rank = rank + 1; reached[rank] = n / cph end
		end
		return reached, xp
	end
	local function Median(list)
		table.sort(list)
		return list[math.ceil(#list / 2)]
	end
	for _, cph in ipairs({ 170, 200 }) do
		math.randomseed(cph)
		local seeds, grand, trophy1Early, times, xps = 20, 0, 0, { [5] = {}, [6] = {}, [7] = {}, [8] = {} }, {}
		for _ = 1, seeds do
			local reached, xp = Run(cph)
			if reached[8] then grand = grand + 1 end
			if reached[5] and reached[5] < 8 then trophy1Early = trophy1Early + 1 end
			for k = 5, 8 do times[k][#times[k] + 1] = reached[k] or 999 end
			xps[#xps + 1] = xp / 100
		end
		io.write(("  rank sim, %d catches/h, %d seeds: %.0f XP/h; median hours Trophy I %.1f, II %.1f, III %.1f, Grand %.1f (worst %.1f); Grand by 100 h in %d"):format(
			cph, seeds, Median(xps), Median(times[5]), Median(times[6]), Median(times[7]), Median(times[8]), times[8][#times[8]], grand) .. "\n")
		check(grand >= seeds * 0.95 and trophy1Early == 0, ("100 hours at %d catches/h: Grand Angler in %d of %d, Trophy Angler I early in %d")
			:format(cph, grand, seeds, trophy1Early))
	end
end

-- 34. No packs loaded: the core still logs fish with the default class and shows them as other catches
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.noPacks = true
FFF = Load()
c = CatchWith(6303, 0.5)
check(c.weight == FFF.RollBandWeight(6303, c.tier, 1, function() return 0.5 end) and #FFF:GetJournalEntries("all") == 1,
	"no packs: default class, other catches")
H.noPacks = nil
H.Slash("stop")


---------------------------------------------------------------------------
-- Log status lines, spots, dates
---------------------------------------------------------------------------
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.skills = 37, {}, {}
FFF = Load()
local function Row(text)
	for _, row in ipairs(FFF:GetLogLines()) do
		if row.left:find(text, 1, true) then return row end
	end
end
local function RowIndex(text)
	for i, row in ipairs(FFF:GetLogLines()) do
		if row.left:find(text, 1, true) then return i end
	end
end

-- 35. Lure: None, then the pole's lure with its timer; the item used names it exactly
check(Row("Lure") and Row("Lure").right:find("None", 1, true), "no lure shows None")
H.enchants[H.FISHING_TOOL_SLOT] = { enchantID = 266, remainingTimeMs = 300000, chargesRemaining = 0, hasExpirationTime = true }
local lure = Row("Lure:")
check(lure and lure.left == "Lure:", "white label with a colon")
check(lure.right:find("Fish6533|r", 1, true) and lure.extra == "+9 (5:00)", "lure, its bonus and timer at the right: " .. lure.right .. " | " .. tostring(lure.extra))
H.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 45731) -- Sharpened Fish Hook, also enchant 266
check(Row("Lure:").right:find("Fish34861", 1, true), "lure named by the item you used")
H.enchants = { [16] = { enchantID = 263, remainingTimeMs = 61000, chargesRemaining = 0, hasExpirationTime = true } }
check(Row("Lure:").right:find("Fish6529|r", 1, true) and Row("Lure:").extra == "+3 (1:01)", "old pole in the main hand")
H.enchants = { [H.FISHING_TOOL_SLOT] = { enchantID = 9999, remainingTimeMs = 1000, chargesRemaining = 0, hasExpirationTime = true } }
check(Row("Lure").right:find("None", 1, true), "a non-lure enchant isn't a lure")
H.enchants = {}

-- 36. Fishing skill for the zone's expansion, only when learned; gear bonus only when > 0
local barText, barFill = FFF:GetSkillBarText()
check(barText == "Fishing" and barFill == nil, "empty skill bar without data")
H.skills[2592] = { professionName = "Classic Fishing", expansionName = "Classic", skillLevel = 45, maxSkillLevel = 300, skillModifier = 0 }
barText, barFill = FFF:GetSkillBarText()
check(barText == "Classic Fishing 45/300" and barFill == 0.15 and not Row("Gear bonus"), "skill bar, no gear row: " .. barText)
H.skills[2592].skillLevel = 46
check(FFF:GetSkillBarText() == "Classic Fishing 46/300", "skill updates")
H.skills[2592].skillModifier = 14
check(Row("Gear bonus") and Row("Gear bonus").right == "+14", "gear bonus")
check(RowIndex("Lure") < RowIndex("Gear bonus"), "lure, then gear bonus")
H.enchants[H.FISHING_TOOL_SLOT] = { enchantID = 266, remainingTimeMs = 300000, chargesRemaining = 0, hasExpirationTime = true }
check(Row("Gear bonus").right == "+5", "lure bonus taken out of the gear bonus")
H.enchants[H.FISHING_TOOL_SLOT] = { enchantID = 7490, remainingTimeMs = 300000, chargesRemaining = 0, hasExpirationTime = true }
check(Row("Gear bonus").right == "+14", "a Khaz Algar lure doesn't count against Classic Fishing")
H.enchants = {}
H.map = 469 -- New Tinkertown climbs to Dun Morogh, a Classic zone
check(FFF:GetSkillBarText() == "Classic Fishing 46/300", "sub-zone uses its zone's expansion")
H.maps[999] = { mapType = 3, parentMapID = 13, name = "Nowhere" }
H.map = 999
check(FFF:GetSkillBarText() == "Fishing" and not Row("Gear bonus"), "unknown zone: empty bar, no gear row")
H.map = 37
H.skills[2592].maxSkillLevel = 0
check(FFF:GetSkillBarText() == "Fishing", "unlearned line: empty bar")
-- Fresh client start: the line answers 0/0; the spellbook's Fishing fills in only for the same line.
H.skills[2592] = { professionName = "", skillLevel = 0, maxSkillLevel = 0, skillModifier = 0 }
_G.GetProfessions = function() return nil, nil, nil, 4, nil end
local bookLine, bookLineName = 2591, "Outland Fishing"
_G.GetProfessionInfo = function(index)
	assert(index == 4)
	return "Fishing", 136245, 119, 300, 0, 0, bookLine, 13, nil, nil, bookLineName
end
C_TradeSkillUI.GetTradeSkillDisplayName = function(line)
	return ({ [356] = "Fishing", [2591] = "Outland Fishing", [2592] = "Classic Fishing", [2876] = "Khaz Algar Fishing" })[line]
end
check(FFF:GetSkillBarText() == "Fishing", "spellbook data for another line isn't used")
-- Before any profession window opens, the spellbook says the base line (356) and names the tier.
bookLine, bookLineName = 356, "Khaz Algar Fishing"
check(FFF:GetSkillBarText() == "Fishing", "base line named for another expansion isn't used")
bookLine, bookLineName = 356, "Classic Fishing"
check(FFF:GetSkillBarText() == "Classic Fishing 119/300", "base line named Classic Fishing fills the Classic bar (fresh start)")
bookLine = 2592
check(FFF:GetSkillBarText() == "Classic Fishing 119/300", "0/0 line falls back to the spellbook's Fishing")
local function DebugPrints()
	local before = #H.chat
	H.Slash("debug"); H.Slash("debug")
	for i = before + 1, #H.chat do
		if H.chat[i]:find("spellbook Fishing:", 1, true) then return H.chat[i] end
	end
end
check((DebugPrints() or ""):find("line 2592 (Classic Fishing) 119/300 +13", 1, true), "/fff debug prints the spellbook's Fishing")
local zoneDebug
for i = #H.chat, 1, -1 do
	if H.chat[i]:find("zone line", 1, true) then zoneDebug = H.chat[i] break end
end
check(zoneDebug and zoneDebug:find("2592 (Classic Fishing)", 1, true), "/fff debug names the zone's line: " .. tostring(zoneDebug))
_G.GetProfessions, _G.GetProfessionInfo, C_TradeSkillUI.GetTradeSkillDisplayName = nil, nil, nil
check((DebugPrints() or ""):find("none", 1, true), "/fff debug without Fishing in the spellbook")
H.skills[2592] = { professionName = "Classic Fishing", expansionName = "Classic", skillLevel = 46, maxSkillLevel = 300, skillModifier = 14 }

-- 37. The log's title is where you're fishing (the subzone only); spots kept forever in the account
CatchWith(6303, 0.5); CatchWith(6303, 0.5); CatchWith(45198, 0.5)
check(FFF:GetLogTitle() == "Lakeshire", "title: where you're fishing: " .. FFF:GetLogTitle())
local sections = FFF:GetLogSections()
check(#sections == 2 and sections[1].id == "session" and sections[2].id == "catches", "sections: session, catches (no spot section)")
H.Slash("log"); FFF:RefreshLog(); H.Slash("log"); H.Slash("log")
for _, row in ipairs(H.listRows) do
	check(row.data.header and row.frame.Name or row.frame.Left and not rawget(row.frame.Left, "isTexture"), "header and row frames never mix")
end
local striped = {}
for _, row in ipairs(H.listRows) do
	if not row.data.header then striped[#striped + 1] = row.frame.Stripe and row.data.stripe and "s" or "-" end
end
check(table.concat(striped):sub(1, 4) == "-s-s", "every other row is striped, like the stats pane: " .. table.concat(striped))
for _, row in ipairs(H.listRows) do
	if row.data.cells then
		check(row.frame.Left.text:find("Time: ", 1, true) and row.frame.Left2.text:find("Fish/hour: ", 1, true),
			"two-column cells render 'Label: value' left-justified: " .. tostring(row.frame.Left.text))
		break
	end
end
-- Clicking a header collapses its section, and again opens it; remembered in settings.
local function HeaderFrame(id)
	for _, row in ipairs(H.listRows) do
		if row.data.header and row.data.id == id then return row end
	end
end
if not H.logShown then H.Slash("log") end
local rowsOpen = #H.listRows
HeaderFrame("catches").frame.scripts.OnClick(HeaderFrame("catches").frame)
check(XpieFFF_DB.settings.log.collapsed.catches == true and HeaderFrame("catches").data.collapsed, "catches collapses")
check(#H.listRows == rowsOpen - 2, "its rows are hidden: " .. #H.listRows .. " of " .. rowsOpen)
HeaderFrame("catches").frame.scripts.OnClick(HeaderFrame("catches").frame)
check(not XpieFFF_DB.settings.log.collapsed.catches and #H.listRows == rowsOpen, "and opens again")
HeaderFrame("session").frame.scripts.OnClick(HeaderFrame("session").frame)
check(XpieFFF_DB.settings.log.collapsed.session == true, "session collapses too")
HeaderFrame("session").frame.scripts.OnClick(HeaderFrame("session").frame)
H.subzone = "Stonewatch Falls"
check(FFF:GetLogTitle() == "Stonewatch Falls", "walking to a new subzone: the title follows")
H.subzone = ""
check(FFF:GetLogTitle() == "Elwynn Forest", "no subzone: the zone instead: " .. FFF:GetLogTitle())
H.subzone = "Lakeshire"
local spot = XpieFFF_DB.spots["37\tLakeshire"]
check(spot and spot.count == 3 and spot.fish[6303] == 2 and spot.fish[45198] == 1, "permanent spot totals")
H.Slash("stop")
H.subzone = "Somewhere Else"
check(FFF:GetLogTitle() == "Lakeshire", "ended session keeps its last catch's spot as the title")
H.subzone = "Lakeshire"
FFF = Load()
CatchWith(6303, 0.5)
check(XpieFFF_DB.spots["37\tLakeshire"].count == 4, "spot totals carry across sessions and reloads")
local top = FFF:GetTopSpots(6303)
check(#top == 1 and top[1].name == "Elwynn Forest: Lakeshire" and top[1].count == 3, "top spots for a fish")
local detail2 = PageText(FFF:GetJournalDetail(6303))
check(detail2:find("Your best spots", 1, true) and detail2:find("Elwynn Forest: Lakeshire", 1, true), "journal fish spots")
check(table.concat(FFF:GetJournalOverview(), "\n"):find("1. Elwynn Forest: Lakeshire", 1, true), "journal overview spots")
check(PageText(FFF:GetJournalDetail(6303)):find(os.date("%d/%m/%Y", H.clock), 1, true), "journal dates DD/MM/YYYY")
H.Slash("stop")

-- 38. Upgrading a character from schema 1 backfills spots from its saved sessions
XpieFFF_DB = { schemaVersion = 1 }
XpieFFF_CharDB = { schemaVersion = 1, sessions = { { start = 1, last = 2, ended = 2, casts = 2, catches = {
	{ t = 1, item = 6291, qty = 1, map = 469, zone = "Dun Morogh", subzone = "New Tinkertown" },
	{ t = 2, item = 45198, qty = 2, map = 469, zone = "Dun Morogh", subzone = "New Tinkertown" },
} } } }
FFF = Load()
local old = XpieFFF_DB.spots["27\tNew Tinkertown"]
check(old and old.count == 3 and old.fish[6291] == 1 and old.map == 27, "old sessions backfilled into spots")
check(XpieFFF_CharDB.schemaVersion == 2, "char schema 2")
FFF = Load()
check(XpieFFF_DB.spots["27\tNew Tinkertown"].count == 3, "backfill runs once")

-- 41. Status line, two-column session rows, pole row
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.skills, H.bags, H.equipped, H.mv = 37, {}, {}, {}, {}, {}
H.pos = { x = 0, y = 0, instance = 0 }
FFF = Load()
H.Slash("key clear") -- a fresh profile has Space; clear it to see the "no key" status
H.Slash("mode on")
local function Status() return Row("Status").right end
check(Status():find("No fishing key set", 1, true), "no key: says so: " .. Status())
H.Slash("key SPACE")
check(Status():find("Ready to cast", 1, true) and Status():find("|cff33ff33", 1, true), "ready, in green")
H.Cast()
check(Status():find("Bobber out", 1, true), "bobber out while the channel runs")
H.Reel()
H.mv.swim = true
check(Status():find("Swimming", 1, true), "swimming")
H.combat = true
check(Status():find("In combat", 1, true), "combat outranks everything")
H.combat, H.mv.swim = false, nil
H.pos.x = 60
check(Status():find("Moving away 60 / 100 yd", 1, true), "moving away shows the distance: " .. Status())
H.pos.x = 0
H.clock = H.clock + 90
check(Status():find("Idle, ends in 3:30", 1, true), "idle counts down to the timeout: " .. Status())
local sections = FFF:GetLogSections()
check(sections[1].rows[2].cells and sections[1].rows[2].cells[1].left:find("Time:", 1, true) and sections[1].rows[2].cells[2].left:find("Fish/hour:", 1, true),
	"time and fish/hour share a row")
check(sections[1].rows[3].cells[1].left:find("Casts:", 1, true) and sections[1].rows[3].cells[2].left:find("Caught:", 1, true), "casts and caught share a row")
check(Row("Casts") and Row("Casts").right == "1", "two-column cells still read as rows")
check(Row("Pole") and Row("Pole").right:find("None", 1, true), "no pole: None")
H.equipped[H.FISHING_TOOL_SLOT] = 6365 -- Strong Fishing Pole, +5
H.skills[2592] = { professionName = "Classic Fishing", skillLevel = 60, maxSkillLevel = 300, skillModifier = 5 }
local pole = Row("Pole:")
check(pole and pole.right:find("Fish6365|r", 1, true) and not pole.right:find("+5", 1, true) and pole.extra == "+5",
	"pole name, and its bonus on its own: " .. tostring(pole and pole.right))
FFF:ShowLog()
local poleRow
for _, r in ipairs(H.listRows or {}) do
	if r.data.extra == "+5" then poleRow = r.frame end
end
check(poleRow and poleRow.Extra.shown and poleRow.Extra.points.RIGHT and poleRow.Extra.points.RIGHT[1] == poleRow
	and poleRow.Right.points.RIGHT and poleRow.Right.points.RIGHT[1] == poleRow.Extra,
	"the bonus sits at the row's right edge, and the name ends left of it (shortened, never the bonus)")
check(poleRow.Right.justify == "LEFT" and poleRow.Extra.justify == "RIGHT", "name left-justified after the label, bonus right-justified")
local catchJustify
for _, r in ipairs(H.listRows) do
	if not r.data.header and not r.data.stat and not r.data.cells and r.data.right then catchJustify = r.frame.Right.justify end
end
check(catchJustify == nil or catchJustify == "RIGHT", "catch rows keep their weight at the right")
check(not Row("Gear bonus"), "the pole's bonus isn't counted again as gear")
check(RowIndex("Pole:") < RowIndex("Lure") and RowIndex("Fish/hour") < RowIndex("Pole:"), "pole right above the lure")
H.skills[2592].skillModifier = 12
check(Row("Gear bonus").right == "+7", "gear bonus is what the pole and lure don't explain")
H.Slash("mode off")
check(Status():find("Ended: stopped", 1, true), "ended, with the reason: " .. Status())
H.equipped, H.skills = {}, {}

-- 40. Auto-lure: with no lure on the pole, the fishing key applies the best bag lure for the zone, then casts
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.skills, H.bags, H.equipped = 37, {}, {}, {}, {}
FFF = Load()
H.Slash("key SPACE")
H.Slash("mode on")
local button = H.CastButton()
check(button.attrs.type == "spell", "no lure in bags: the key casts")
H.bags[6529], H.bags[6533] = 3, 1 -- Shiny Bauble +3, Aquadynamic Fish Attractor +9
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.type == "spell", "no pole equipped: no auto-lure")
H.equipped[H.FISHING_TOOL_SLOT] = 6256
H.skills[2592] = { professionName = "Classic Fishing", skillLevel = 51, maxSkillLevel = 300, skillModifier = 0 }
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6529", "Classic Fishing 51: the Attractor (needs 100) is skipped, Shiny Bauble goes on")
H.bags[6530] = 2 -- Nightcrawlers +5, needs Fishing 50
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6530", "Nightcrawlers (Fishing 50) usable with Classic Fishing 51")
H.skills[2592].skillLevel = 49
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6529", "Classic Fishing 49: Nightcrawlers skipped too")
H.bags[6530] = nil
H.skills[2592].skillLevel = 100
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.type == "item" and button.attrs.item == "item:6533" and button.attrs["target-slot"] == H.FISHING_TOOL_SLOT,
	"pole equipped: the key applies the best lure to the pole: " .. tostring(button.attrs.item))
local lureRow = Row("Lure:")
check(lureRow and lureRow.right:find("|cff999999Fish6533", 1, true) and lureRow.extra == "|cff999999+9|r",
	"log shows the lure about to go on, in gray: " .. tostring(lureRow and lureRow.right))
H.cooldowns[6533] = { 100, 60 }
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6529", "a lure on cooldown is skipped")
H.cooldowns[6533] = nil
H.bags[223979] = 1 -- Khaz Algar lure, +20 to Khaz Algar fishing only
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6533", "another expansion's lure doesn't count in Elwynn")
H.bags[88710], H.equippable[88710] = 1, true -- Nat's Hat (+10): equipping it isn't applying a lure
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6533", "equippable lures are left out")
H.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 8089) -- the Attractor's spell lands
H.enchants[H.FISHING_TOOL_SLOT] = { enchantID = 266, remainingTimeMs = 600000, chargesRemaining = 0, hasExpirationTime = true }
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.type == "spell" and button.attrs["target-slot"] == nil, "lure on: the key casts again")
H.enchants = {}
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.type == "spell", "no second lure right after one was applied")
H.gtime = H.gtime + 10
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6533", "lure expired: the key applies a new one")
H.equipped = { [16] = 6256 }
H.itemClass[6256] = { 2, 20 }
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs["target-slot"] == 16, "an old pole in the main hand gets the lure")
H.Slash("options")
H.settings.XPIEUI_FFF_AUTO_LURE.set(false)
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.type == "spell", "auto-lure off in settings")
H.settings.XPIEUI_FFF_AUTO_LURE.set(true)
H.Slash("mode off")
check(button.attrs.type == "spell", "fishing mode off: back to a plain cast")
H.bags, H.equipped, H.itemClass[6256] = {}, {}, nil

-- 42. Lure statuses follow what happens: queued, being applied, done; a press that applies nothing
--     falls back to casting so the key is never stuck
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.mv, H.timers = 37, {}, {}, {}
H.skills = { [2592] = { professionName = "Classic Fishing", skillLevel = 82, maxSkillLevel = 300, skillModifier = 0 } }
H.bags, H.equipped = { [6530] = 3 }, { [H.FISHING_TOOL_SLOT] = 6256 } -- Nightcrawlers, plain pole
FFF = Load()
H.Slash("key SPACE")
H.Slash("mode on")
local button = H.CastButton()
local function Status() return Row("Status").right end
check(button.attrs.item == "item:6530" and Status():find("Lure on next press", 1, true), "queued lure: 'Lure on next press': " .. Status())
H.clock = H.clock + 120
check(Status():find("Idle", 1, true), "idle after two minutes")
H.PressKey()
check(Status():find("Lure on next press", 1, true), "a key press is activity: no longer idle")
H.Event("UNIT_SPELLCAST_START", "player", "guid", 8088) -- Nightcrawlers' spell starts
check(Status():find("Applying lure", 1, true), "the lure cast shows as Applying lure")
H.PressKey() -- pressed again mid-cast: not a failure
H.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 8088)
H.enchants[H.FISHING_TOOL_SLOT] = { enchantID = 264, remainingTimeMs = 600000, chargesRemaining = 0, hasExpirationTime = true }
H.RunTimers()
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.type == "spell" and Status():find("Ready to cast", 1, true), "lure on: ready to cast: " .. Status())
check(not LastAlert():find("didn't go on", 1, true), "no failure message for a lure that went on")
-- Lure runs out; the next press tries again but no lure cast starts (e.g. the game refused it).
H.enchants = {}
H.gtime = H.gtime + 10
H.Event("BAG_UPDATE_DELAYED")
check(button.attrs.item == "item:6530", "lure gone: queued again")
H.PressKey()
H.RunTimers()
check(LastAlert():find("didn't go on your pole", 1, true), "a lure that didn't go on is reported")
check(button.attrs.type == "spell" and Status():find("Ready to cast", 1, true), "and the key casts again: " .. Status())
H.Slash("mode off")
H.bags, H.equipped, H.skills = {}, {}, {}

-- 43. Catch list: top N (default 5), rarest first, then most valuable, whatever the counts
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.skills, H.bags, H.equipped, H.mv = 37, {}, {}, {}, {}, {}
FFF = Load()
H.Slash("key SPACE")
H.quality = { [8000] = 0, [8001] = 0, [8002] = 1, [8003] = 1, [8004] = 2, [8005] = 3, [8006] = 1 }
H.sellPrice = { [8000] = 50, [8001] = 5, [8002] = 10, [8003] = 40, [8004] = 1, [8005] = 1, [8006] = 25 }
for _, catch in ipairs({ { 8000, 9 }, { 8001, 8 }, { 8002, 1 }, { 8003, 1 }, { 8004, 1 }, { 8005, 1 }, { 8006, 3 } }) do
	CatchWith(catch[1], 0.5, catch[2])
end
local function CatchOrder()
	local order = {}
	for _, section in ipairs(FFF:GetLogSections()) do
		if section.id == "catches" then
			for _, row in ipairs(section.rows) do order[#order + 1] = row.left:match("Fish(%d+)") end
		end
	end
	return table.concat(order, ",")
end
check(CatchOrder() == "8005,8004,8003,8006,8002", "top 5: rarest, then most valuable, counts ignored: " .. CatchOrder())
H.Slash("options")
H.settings.XPIEUI_FFF_LOG_CATCH_LINES.set(7)
check(CatchOrder() == "8005,8004,8003,8006,8002,8000,8001", "catches shown is a setting; junk last: " .. CatchOrder())
H.settings.XPIEUI_FFF_LOG_CATCH_LINES.set(5)
-- Stat rows keep their labels whole: their rows say so.
check(FFF:GetLogSections()[1].rows[1].stat, "stat rows are marked to keep their labels")
-- Spot title color
H.Slash("log")
H.settingsButtons["Spot title color"]()
check(H.colorPicker and H.colorPicker.r == 1 and H.colorPicker.b == 0, "the picker opens on the current (gold) color")
H.PickColor(0.2, 0.6, 1)
check(XpieFFF_DB.settings.log.spotColor.b == 1, "picked color saved")
H.colorPicker.cancelFunc({ r = 1, g = 0.82, b = 0 })
check(XpieFFF_DB.settings.log.spotColor.r == 1 and XpieFFF_DB.settings.log.spotColor.b == 0, "cancel puts the old color back")
H.settingsButtons["Default spot title color"]()
check(XpieFFF_DB.settings.log.spotColor == nil, "reset goes back to gold")
H.Slash("mode off")
H.quality, H.sellPrice = {}, {}

-- 44. XpieUI family slash command (XpieUI: Core's Slash lib): /xui fff opens the settings (our page
--     under XpieUI), /xui fffJournal and so on; /xui alone is the core's XpieUI page
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.skills, H.bags, H.equipped, H.mv = 37, {}, {}, {}, {}, {}
FFF = Load()
local FFF_PAGE, LOG_PAGE, JOURNAL_PAGE, XPIEUI_PAGE = 101, 102, 103, 77
H.openedCategory = nil
H.Xui("fff")
check(H.openedCategory == FFF_PAGE, "/xui fff opens our settings page")
H.Xui("fffOptions journal")
check(H.openedCategory == JOURNAL_PAGE, "/xui fffOptions journal opens the Fishing Journal page")
H.Xui("FFFOPTIONS Log")
check(H.openedCategory == LOG_PAGE, "names and commands ignore case")
FFF.ToggleJournal = function() H.journalToggled = (H.journalToggled or 0) + 1 end
H.Xui("fffJournal")
H.Xui("fff journal")
check(H.journalToggled == 2, "/xui fffJournal and /xui fff journal both run the journal command")
H.Xui("fffKey SPACE")
check(XpieFFF_DB.settings.oneKey == "SPACE", "arguments pass through: /xui fffKey SPACE")
H.Xui("")
check(H.openedCategory == XPIEUI_PAGE, "bare /xui opens the XpieUI page")
H.Xui("list")
check(ChatHas("/xui fff - Fishing For Fun") and not ChatHas("XpieUI: Fishing For Fun"), "/xui list lists the XpieUI addons, by name only")
H.chat = {}
H.Xui("nosuchaddon")
check(ChatHas("/xui fff - "), "an unknown name lists them too")
local other
XpieUI:Lib("Slash", 1):Register("ffx", "Other addon", function(msg) other = msg end)
H.Xui("ffxBars 3")
check(other == "bars 3", "each addon gets its own commands: " .. tostring(other))
H.openedCategory = nil
H.Xui("fff")
check(H.openedCategory == FFF_PAGE, "and fff still works beside it")
H.Slash("")
check(table.concat(H.chat, "\n"):find("/xui fffJournal", 1, true), "/fff on its own lists the commands, /xui form")
-- The family debug switch (/xui debug, or the XpieUI page) turns on our debug output too.
H.chat = {}
FFF:Debug("probe")
check(not ChatHas("probe"), "debug output off by default")
H.Xui("debug")
FFF:Debug("probe")
check(ChatHas("fff debug:") and ChatHas("probe"), "the family debug switch reaches Fishing For Fun")
H.Xui("debug")
check(not XpieUI.IsDebug(), "and goes off again")

-- 45. Journal Collection page: waters, grid, mystery slots, card; a tab on the Fishing window
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.skills, H.bags, H.equipped, H.mv = 48, {}, {}, {}, {}, {}
H.professionID, H.noFishing = nil, nil
FFF = Load()
H.Slash("key SPACE")
local waters = FFF:GetCollectionWaters("classic")
check(waters[1].id == "all" and waters[1].total == 44 and waters[1].caught == 0, "All waters first: 0 / 44")
local loch
for _, w in ipairs(waters) do if w.id == 48 then loch = w end end
check(loch and loch.name == "Loch Modan" and loch.total > 0, "a water per zone with its fish count")
for i = 3, #waters do
	check(waters[i - 1].name <= waters[i].name, "waters after All are by name")
end
CatchWith(6291, 0.5)
waters = FFF:GetCollectionWaters("classic")
check(waters[1].caught == 1, "a catch counts in All waters")
local items = FFF:GetCollectionItems("classic", 48, true, true, "")
local caughtOne, missing = 0, 0
for _, e in ipairs(items) do if e.caught then caughtOne = caughtOne + 1 else missing = missing + 1 end end
check(#items == loch.total and caughtOne == 1, "Loch Modan's grid: its fish, one caught")
check(#FFF:GetCollectionItems("classic", 48, true, false, "") == 1, "caught only")
check(#FFF:GetCollectionItems("classic", 48, false, true, "") == missing, "not caught only")
check(#FFF:GetCollectionItems("classic", "all", true, true, "fish6291") == 1, "search finds a caught fish")
local missingID
for _, e in ipairs(items) do if not e.caught then missingID = e.item end end
check(#FFF:GetCollectionItems("classic", "all", true, true, "fish" .. missingID) == 0, "search never finds an uncaught fish (no spoilers)")
local mystery = FFF:GetMysteryTooltip(missingID)
check(mystery[1] == "Not caught yet" and mystery[2]:find("Lives in", 1, true) and not table.concat(mystery, " "):find("Click", 1, true),
	"uncaught tooltip: not caught, where it lives, no click hint: " .. table.concat(mystery, " | "))
local cardInfo = FFF:GetCollectionCard(missingID)
check(cardInfo.title == "???" and cardInfo.icon == 134400 and not cardInfo.caught, "uncaught card stays a mystery")
check(FFF:GetCollectionCard(6291).title == "Fish6291", "caught card has the fish's name")

-- The tab: /xui fffJournal opens the Fishing window (loading its code) on our tab, same width
check(ProfessionsFrame == nil, "Fishing window code not loaded yet")
XpieFFF_DB.settings.journal.page = "collection" -- Settings: Opens to Collection
FFF:ToggleJournal()
check(H.openedTradeSkill == 356 and ProfessionsFrame and ProfessionsFrame.tabs[1] == "Collection", "the journal key opens Fishing with a Collection tab")
check(ProfessionsFrame:GetTab() == 2 and FFF:IsJournalShown(), "and on our tab")
check(ProfessionsFrame.width == 942, "same width as the native Journal page: no resize")
check(H.gridCells and #H.gridCells == 44, "the grid shows every fish: " .. tostring(H.gridCells and #H.gridCells))
local cellCaught, cellMissing
for _, c in ipairs(H.gridCells) do
	if c.data.caught then cellCaught = c.frame else cellMissing = cellMissing or c.frame end
end
check(cellCaught.Name.text == "Fish6291" and cellMissing.Name.text == "", "caught slot named, uncaught has no name")
cellMissing.scripts.OnEnter(cellMissing)
check(H.tooltip[1] == "Not caught yet", "hovering an uncaught slot")
cellCaught.scripts.OnEnter(cellCaught)
check(H.tooltip[1] == "item:6291" and H.tooltip[2] == nil, "hovering a caught slot: just its item tooltip, no click hint")
cellCaught.scripts.OnClick(cellCaught)
check(XpieFFF_FishCard and XpieFFF_FishCard:IsShown(), "clicking opens its card")
do
	local rows, codes = XpieFFF_FishCard.rows, false
	for _, row in ipairs(rows) do codes = codes or row.text:find("|c", 1, true) ~= nil end
	check(XpieFFF_FishCard.background == "questbg-fishing" and rows[1].text == "Fish6291"
		and rows[1].fontObject == "QuestTitleFont" and not codes,
		"the card is a field-guide page: fishing parchment, the fish's name as its heading, no color codes")
end
for _, row in ipairs(H.listRows) do
	if row.data.id == 48 then row.frame.scripts.OnClick(row.frame) end
end
check(#H.gridCells == loch.total, "picking a water narrows the grid")
-- Another profession: our tab hides, and leaves if it was open
H.professionID = 185
ProfessionsFrame:UpdateTabs()
check(ProfessionsFrame.tabShown[2] == false and ProfessionsFrame:GetTab() == 1, "Cooking: no Collection tab, back to Blizzard's")
H.professionID = nil
ProfessionsFrame:UpdateTabs()
check(ProfessionsFrame.tabShown[2] == true, "Fishing again: the tab is back")
ProfessionsFrame:SetTab(2)
FFF:ToggleJournal()
check(not ProfessionsFrame:IsShown(), "the journal key closes it again")
-- Saved data from when the journal could open in its own window loses that setting and its place
XpieFFF_DB.schemaVersion = 2
XpieFFF_DB.settings.journal.standalone, XpieFFF_DB.settings.journal.point, XpieFFF_DB.settings.journal.x = true, "CENTER", 10
XpieFFF_DB.settings.journal.page = "journal"
FFF = Load()
local journalSettings = XpieFFF_DB.settings.journal
check(XpieFFF_DB.schemaVersion == 6 and journalSettings.standalone == nil and journalSettings.point == nil and journalSettings.x == nil
	and journalSettings.page == "journal", "own-window setting and place cleared; Opens to kept")
FFF:ShowJournal()
check(XpieFFF_JournalFrame == nil and ProfessionsFrame:IsShown(), "the journal key opens the Fishing window")
FFF:HideJournal()
H.noFishing = true
FFF = Load()
FFF:ShowJournal()
check(LastAlert():find("can't open Fishing", 1, true), "no Fishing: says so")
H.noFishing = nil
H.Slash("mode off")

-- 46. Travel checkbox on the log: moving away doesn't end the session until it's unchecked
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.skills, H.bags, H.equipped, H.mv = 37, {}, {}, {}, {}, {}
H.pos = { x = 0, y = 0, instance = 0 }
FFF = Load()
H.Slash("key SPACE")
H.Slash("mode on")
H.Cast(); H.Reel()
local travel = XpieFFF_LogFrame.travel
check(travel and not travel:GetChecked(), "travel checkbox, unchecked by default")
check(travel:GetFrameLevel() == XpieFFF_LogFrame.CloseButton:GetFrameLevel()
	and travel:GetParent() == XpieFFF_LogFrame.CloseButton:GetParent(), "on the close button's layer, above the border")
travel.scripts.OnEnter(travel)
check(H.tooltip[1]:find("leave the fishing log running while you travel", 1, true), "its tooltip")
travel.checked = true
travel.scripts.OnClick(travel)
check(XpieFFF_DB.settings.log.travel == true, "checked: saved")
H.pos.x = 300; H.Wait(2)
check(FFF.session and not FFF.session.ended, "traveling: moving 300 yd keeps the session")
check(Row("Status").right:find("Traveling", 1, true), "status says Traveling: " .. Row("Status").right)
FFF = Load()
check(XpieFFF_LogFrame.travel:GetChecked(), "stays checked after a reload (only the player unchecks it)")
H.Slash("mode on")
H.pos.x = 0
H.Cast(); H.Reel()
XpieFFF_LogFrame.travel.checked = false
XpieFFF_LogFrame.travel.scripts.OnClick(XpieFFF_LogFrame.travel)
check(XpieFFF_DB.settings.log.travel == nil, "unchecked: saved")
-- Closing the log by hand ends fishing mode
check(FFF:IsFishingModeActive(), "still fishing")
local closeButton = XpieFFF_LogFrame.CloseButton
closeButton.hooks.OnClick(closeButton)
check(not FFF:IsFishingModeActive(), "the log's close button ends fishing mode")
H.pos.x = 300; H.Wait(2)
check(not FFF.session or FFF.session.ended, "unchecked: moving away ends it again")
H.pos.x = 0
H.Slash("mode off")

-- 47. Collection: expansion packs, native skill bar, Fish / Equipment / Recipes, tackle collected
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.enchants, H.mv = 48, {}, {}
H.skills = { [2592] = { professionName = "Classic Fishing", professionID = 2592, skillLevel = 88, maxSkillLevel = 300, skillModifier = 0 } }
H.bags, H.equipped = { [6530] = 2 }, { [H.FISHING_TOOL_SLOT] = 6365 } -- Nightcrawlers in bags, Strong Fishing Pole worn
FFF = Load()
local packs = FFF:GetCollectionPacks()
check(#packs == 1 and packs[1].id == "classic" and packs[1].skillLine == 2592, "one pack (Classic + Cataclysm), Classic Fishing's bar")
local groups = FFF:GetTackleGroups("classic")
local byKind = {}
for _, g in ipairs(groups) do byKind[g.id] = g end
check(groups[1].id == "all" and byKind.pole and byKind.gear and byKind.lure, "equipment groups: all, poles, gear, lures")
check(byKind.all.total == byKind.pole.total + byKind.gear.total + byKind.lure.total and byKind.all.total > 10,
	"Classic + Cataclysm tackle: " .. byKind.all.total)
check(byKind.all.caught == 2, "the login scan collects what you carry and wear: " .. byKind.all.caught)
local hasWrath = false
for _, e in ipairs(FFF:GetTackleItems("classic", "all", true, true, "")) do
	if e.item == 46337 then hasWrath = true end -- Staats' Fishing Pole (Wrath)
end
check(not hasWrath, "another expansion's tackle isn't in Classic")
FFF:ScanTackle()
check(XpieFFF_DB.tackle[6530] and XpieFFF_DB.tackle[6365], "bags and worn gear count as collected")
check(#FFF:GetTackleItems("classic", "pole", true, false, "") == 1, "one pole collected")
check(#FFF:GetTackleItems("classic", "all", true, true, "fish6529") == 0, "search doesn't find hidden uncollected tackle")
XpieFFF_DB.settings.journal.reveal = true
check(#FFF:GetTackleItems("classic", "all", true, true, "fish6529") == 1, "with reveal on, it does")
check(FFF:GetCollectionCard(6529).title == "Fish6529", "revealed tackle card has its name")
XpieFFF_DB.settings.journal.reveal = nil
check(FFF:GetCollectionCard(6529).title == "???" and #FFF:GetCollectionCard(6529).sections == 0, "hidden tackle card: no name, no bonus")
local tackleCard = FFF:GetCollectionCard(6365)
check(tackleCard.caught and PageText(tackleCard.sections):find("Fishing +5 while equipped", 1, true), "pole card: its bonus")
check(FFF:GetCollectionCard(6529).status:find("Not collected yet", 1, true), "uncollected tackle card says how it counts")

XpieFFF_DB.settings.journal.page = "collection"
FFF:ShowJournal()
check(H.rankBarInfo and H.rankBarInfo.professionName == "Classic Fishing" and H.rankBarInfo.skillLevel == 88,
	"the native skill bar shows the pack's skill")
-- Expansion dropdown lists the packs
local radios = {}
local menuRoot = { CreateRadio = function(_, text, isSelected, select, id) radios[#radios + 1] = { text = text, selected = isSelected(id) } end }
for _, f in ipairs(H.frames) do
	if f.menu and f.template == "WowStyle1DropdownTemplate" and f:GetParent() == XpieFFF_CollectionPage then f.menu(f, menuRoot) end
end
check(#radios == 1 and radios[1].text:find("Classic", 1, true) and radios[1].selected, "expansion dropdown: Classic, selected")
local expansionDropdown
for _, f in ipairs(H.frames) do
	if f.template == "WowStyle1DropdownTemplate" and f:GetParent() == XpieFFF_CollectionPage then expansionDropdown = f end
end
expansionDropdown.GetHeight = function() return 25 end
local dropdownWidth = FFF.ExpansionDropdownWidth(expansionDropdown)
check(dropdownWidth >= 200 and dropdownWidth <= 203, "dropdown fills portrait ring to skill bar, 12 from each: " .. dropdownWidth)
check(H.gridStride == 3 and H.gridCellSize[1] * 3 + H.gridSpacing[1] * 2 <= 626, "three full columns fit the grid")
local rankBar
for _, f in ipairs(H.frames) do
	if f.template == "ProfessionsRankBarTemplate" then rankBar = f end
end
check(rankBar and rawget(rankBar, "strata") == rankBar.parent:GetFrameStrata() and rankBar.level > rankBar.parent.level,
	"the skill bar is lifted out of its template's BACKGROUND layer, above the page")
XpieFFF_DB.collection[6291], XpieFFF_DB.records[6291] = { count = 1 }, { best = { w = 1.5 } }
FFF.RefreshJournal()
local fishSub = false
for _, c in ipairs(H.gridCells) do
	if c.data.caught then fishSub = c.frame.Sub.shown and c.frame.Sub.text:find("Best", 1, true) ~= nil end
end
check(fishSub, "a caught fish shows its best weight under its name")
local function SubText()
	for _, c in ipairs(H.gridCells) do
		if c.data.item == 6291 then return c.frame.Sub.text end
	end
end
check(not SubText():find("|c", 1, true), "no tier yet (older catches): the plain color")
for tier, hex in pairs({ [1] = "|cffffffff", [3] = "|cff0070dd", [5] = "|cffff8000" }) do
	XpieFFF_DB.records[6291].tier = tier
	FFF.RefreshJournal()
	check(SubText() == hex .. "Best 1.50 lb|r", "best line in the best tier's color: " .. tier .. " " .. SubText())
end
XpieFFF_DB.collection[6291], XpieFFF_DB.records[6291] = nil, nil
FFF:SetCollectionCategory("tackle")
check(#H.gridCells == byKind.all.total, "Equipment: the pack's tackle")
local tackleSub = false
for _, c in ipairs(H.gridCells) do
	if c.frame.Sub.shown then tackleSub = true end
end
check(not tackleSub, "equipment cards have no type line")
local function MissingNamed()
	local named = false
	for _, c in ipairs(H.gridCells) do
		if not c.data.caught and c.frame.Name.text ~= "" then named = true end
	end
	return named
end
check(not MissingNamed(), "uncollected tackle: a question mark, no name")
H.settings.XPIEUI_FFF_JOURNAL_REVEAL.set(true)
check(MissingNamed(), "Reveal all uncollected items: names show (the page refreshes)")
H.settings.XPIEUI_FFF_JOURNAL_REVEAL.set(false)
-- Toasts (Settings > Fishing Journal): previews, and moving where they show.
H.toasts = {}
H.settingsButtons["Catch toasts"]()
check(#H.toasts == 3 and H.toasts[1].label == "Added to your journal" and H.toasts[3].label:find("^Epic specimen, new best") ~= nil,
	"Preview catch toasts: new fish, personal best, Epic")
H.settingsButtons["Rank toast"]()
check(H.toasts[4] and H.toasts[4].template == "AchievementAlertFrameTemplate" and H.toasts[4].title == "Rank reached", "Preview rank toast")
check(H.settings.XPIEUI_FFF_TOASTS_LOCKED.get() == true, "toast positions locked by default")
H.settings.XPIEUI_FFF_TOASTS_LOCKED.set(false)
local samples = 0
for _, frame in ipairs(H.frames) do
	if rawget(frame, "kind") and frame.shown then samples = samples + 1 end
end
check(H.settings.XPIEUI_FFF_TOASTS_LOCKED.get() == false and samples == 2, "unlocked: a sample of each toast to drag")
H.settings.XPIEUI_FFF_TOASTS_LOCKED.set(true)
XpieUI_CoreDB.toasts = { item = { x = 5, y = 300 } }
H.settingsButtons["Toast positions"]()
check(XpieUI_CoreDB.toasts.item == nil and H.settings.XPIEUI_FFF_TOASTS_LOCKED.get(), "Reset: back with the game's toasts")
check(not MissingNamed(), "and hide again")
-- The page the Fishing window opens to
local pageChoices = H.settingsOptions.XPIEUI_FFF_JOURNAL_PAGE
check(#pageChoices == 3 and pageChoices[1].value == "journal" and pageChoices[2].value == "collection"
	and pageChoices[3].value == "atlas", "Opens to: Journal, Collection, Atlas")
XpieFFF_DB.settings.journal.page = nil
check(H.settings.XPIEUI_FFF_JOURNAL_PAGE.get() == "journal", "Blizzard's Journal by default")
FFF:HideJournal()
FFF:ShowJournal()
check(ProfessionsFrame:IsShown() and ProfessionsFrame:GetTab() == ProfessionsFrame.recipesTabID, "the journal key opens Blizzard's Journal")
FFF:HideJournal()
H.settings.XPIEUI_FFF_JOURNAL_PAGE.set("collection")
H.professionUnknown = true -- like the first open: shown before the profession is set
C_TradeSkillUI.OpenTradeSkill(356) -- opened some other way (spellbook, profession button)
H.RunTimers()
check(ProfessionsFrame:GetTab() == ProfessionsFrame.recipesTabID, "waits while the window doesn't know its profession yet")
H.professionUnknown = nil
ProfessionsFrame:UpdateTabs() -- the window learns it's Fishing
check(ProfessionsFrame:GetTab() ~= ProfessionsFrame.recipesTabID, "then opens to Collection (first open of the session)")
FFF:HideJournal()
H.professionID = 2550 -- still naming Cooking, opened before
C_TradeSkillUI.OpenTradeSkill(356)
H.RunTimers()
H.professionID = nil
ProfessionsFrame:UpdateTabs() -- now it's Fishing
check(ProfessionsFrame:GetTab() ~= ProfessionsFrame.recipesTabID and FFF:IsJournalShown(), "Opens to Collection: any way you open Fishing")
FFF:HideJournal()
-- Fresh client: the window is mid tab change when it learns it's Fishing, so Blizzard drops our switch.
ProfessionsFrame:SetTab(ProfessionsFrame.recipesTabID)
ProfessionsFrame.changingTabs = true
C_TradeSkillUI.OpenTradeSkill(356)
check(ProfessionsFrame:GetTab() == ProfessionsFrame.recipesTabID, "switch dropped mid tab change")
ProfessionsFrame.changingTabs = nil
H.RunTimers()
check(ProfessionsFrame:GetTab() ~= ProfessionsFrame.recipesTabID, "a dropped switch to Collection is tried again next frame")
FFF:HideJournal()
-- Closed while retrying: the next open follows the setting, not the leftover switch.
ProfessionsFrame:SetTab(ProfessionsFrame.recipesTabID)
ProfessionsFrame.changingTabs = true
C_TradeSkillUI.OpenTradeSkill(356)
FFF:HideJournal()
ProfessionsFrame.changingTabs = nil
H.settings.XPIEUI_FFF_JOURNAL_PAGE.set("journal")
C_TradeSkillUI.OpenTradeSkill(356)
H.RunTimers()
check(ProfessionsFrame:GetTab() == ProfessionsFrame.recipesTabID, "closing forgets a switch still being retried")
FFF:HideJournal()
ProfessionsFrame:SetTab(2) -- leave our page selected, as the checks above did, for the checks below
H.settings.XPIEUI_FFF_JOURNAL_PAGE.set("journal")
local rows = {}
for _, r in ipairs(H.listRows) do rows[#rows + 1] = r.data.id end
check(table.concat(rows, ",") == "all,pole,gear,lure", "left column: equipment groups")
check(H.listRows[2].frame.Stripe and H.listRows[2].data.stripe and not H.listRows[1].data.stripe, "every other row striped")
-- Recipes: Classic + Cataclysm cooking recipes that use a pack fish. Brilliant Smallfish (7751) uses
-- Raw Brilliant Smallfish (6291); Rockscale Cod (7828) uses Raw Rockscale Cod.
local recipeGroups = FFF:GetRecipeGroups("classic")
check(recipeGroups[1].id == "all" and recipeGroups[2].id == 0 and recipeGroups[3].id == 3, "recipe groups: all, Classic, Cataclysm")
check(recipeGroups[1].total > 10 and recipeGroups[1].caught == 0, "fish recipes, none known: " .. recipeGroups[1].total)
local wolf = false
for _, e in ipairs(FFF:GetRecipeItems("classic", "all", true, true, "")) do
	if e.recipe == 2538 then wolf = true end -- Charred Wolf Meat: no fish
end
check(not wolf, "recipes without fish are left out")
H.spellsKnown[7751] = true -- known as a spell
H.recipesLearned[7828] = true -- learned, per the Cooking window
H.Event("TRADE_SKILL_LIST_UPDATE")
H.RunTimers()
check(XpieFFF_DB.recipes[7751] and XpieFFF_DB.recipes[7828], "known recipes collected (spell book and Cooking window)")
H.Event("NEW_RECIPE_LEARNED", 7752)
check(XpieFFF_DB.recipes[7752], "a newly learned recipe is collected")
H.Event("NEW_RECIPE_LEARNED", 2538)
check(not XpieFFF_DB.recipes[2538], "a recipe without fish isn't")
local recipeCard = FFF:GetCollectionCard(6290, 7751)
check(recipeCard.caught and recipeCard.sections[2].heading == "Uses" and #recipeCard.sections[2].lines > 0, "recipe card lists the fish it uses")
check(recipeCard.background == "questbg-cooking" and tackleCard.background == "questbg-fishing"
	and FFF:GetCollectionCard(6291).background == "questbg-fishing", "recipe cards on the cooking parchment, fish and tackle on the fishing one")
FFF:SetCollectionCategory("recipes")
check(#H.gridCells == recipeGroups[1].total, "Recipes: the pack's fish recipes")
H.spellsKnown, H.recipesLearned = {}, {}
FFF:SetCollectionCategory("fish")
check(#H.gridCells == 44, "back to fish")

-- 38b. The Trophies page (docs/Trophies-Page-Handoff.md): rank within this rank, titles, Legendary trophies
do
	local records = XpieFFF_DB.records
	local saved = { records = records, rank = XpieFFF_DB.rank, angler = XpieFFF_DB.angler }
	-- Rank label: total XP toward the next rank, as everywhere else (Trophy Angler II: 21,450 of 34,000).
	local stats = { caught = 100, cited = 16, epic = 6, legendary = 0, waters = 0 }
	XpieFFF_DB.rank = { xp = 21450, key = "trophy2" }
	local info = FFF:GetRankPageInfo(FFF:GetRankProgress(stats, 21450))
	check(info.name == "Trophy Angler II" and info.value == 21450 and info.max == 34000 and info.text == "21,450 / 34,000 XP",
		"rank bar: total XP toward the next rank: " .. info.text)
	check(info.line == "Next: Trophy Angler III · 18 species cited (16) · 8 at Epic (6) · 1 Legendary (0)", "next line: " .. info.line)
	XpieFFF_DB.rank = { xp = 60000, key = "grand" }
	info = FFF:GetRankPageInfo(FFF:GetRankProgress({ caught = 1, cited = 20, epic = 10, legendary = 3, waters = 3 }, 60000))
	check(info.top and info.value == info.max and info.text == "60,000 XP" and info.line == "Highest rank reached", "top rank: full bar, total XP")

	-- Trophies: each species' best Legendary, newest first; zone names; "Best of N".
	XpieFFF_DB.records = {
		[6291] = { zones = {}, cites = 12, tier = 5, legends = { [48] = 2 },
			specimens = { [5] = { w = 2.4, t = 300, map = 48, zone = "Loch Modan", sub = "The Loch" } } },
		[6303] = { zones = {}, cites = 3, tier = 5, legends = { [37] = 1 }, specimens = { [5] = { w = 1.1, t = 500, map = 37 } } },
		[6289] = { zones = {}, cites = 7, tier = 4, specimens = { [4] = { w = 0.9, t = 400 } } },
	}
	-- A trophy's weight in its shield: at most 4 characters (Xpie's row v2).
	local W = FFF.FormatTrophyWeight
	check(W(2.494) == "2.49" and W(9.92) == "9.92" and W(9.996) == "10.0" and W(34.71) == "34.7" and W(99.96) == "100"
		and W(118.2) == "118", "trophy weights: 2.49, 9.92, 10.0, 34.7, 100, 118")
	local trophies = FFF:GetTrophies()
	check(#trophies == 2 and trophies[1].item == 6303 and trophies[2].item == 6291, "trophies: Legendaries only, newest first")
	check(trophies[2].zone == "Loch Modan" and trophies[2].subzone == "The Loch" and trophies[2].count == 2
		and trophies[1].count == 1 and trophies[1].zone ~= "Unknown", "zone names kept (or from the map); Best of 2")

	-- Each expansion has its own trophies and titles: another pack's page shows none of Classic's.
	FFF.RegisterPack({ id = "test-extra", name = "Test" })
	FFF.RegisterFish("test-extra", { [99001] = { sizeClass = "small", native = { [1] = true } } })
	local other = FFF:GetTitleRows("test-extra")
	local keys = {}
	for _, row in ipairs(other) do keys[#keys + 1] = row.key end
	table.sort(keys)
	check(#FFF:GetTrophies("test-extra") == 0 and #FFF:GetTrophies("classic") == 2, "trophies by expansion")
	check(table.concat(keys, ",") == "leviathan,specialist:99001,talltales,unsinkable", "titles by expansion (plus the account-wide two)")
	FFF.fish[99001], FFF.packs["test-extra"] = nil, nil
	table.remove(FFF.packOrder, #FFF.packOrder)
	FFF.ResetLegendaryFishCount()

	-- Titles: earned first (newest first), then by percent complete, then by name.
	XpieFFF_DB.angler = { titles = { leviathan = 100, ["specialist:6291"] = 200 } }
	local rows = FFF:GetTitleRows()
	check(rows[1].key == "specialist:6291" and rows[1].earned and rows[2].key == "leviathan", "earned first, newest first")
	check(rows[3].key == "specialist:6289" and rows[3].have == 7 and rows[3].need == 10, "then the closest: 7 / 10 citations")
	local sorted = true
	for k = 4, #rows - 1 do
		local a, b = rows[k], rows[k + 1]
		sorted = sorted and not a.earned and (a.pct > b.pct or (a.pct == b.pct and a.name <= b.name))
	end
	check(sorted and #rows == 3 + 44, "the rest by percent, then name: 3 capstones and a Specialist per fish")
	local unsinkable
	for _, row in ipairs(rows) do if row.key == "unsinkable" then unsinkable = row end end
	check(unsinkable and unsinkable.need == 42 and unsinkable.have == 1,
		"the Unsinkable: 1 / 42 (6303 has no native waters, so it never counts)")

	-- The page: Trophies hides the fish pieces and shows its own panels.
	local opensTo = XpieFFF_DB.settings.journal.page
	XpieFFF_DB.settings.journal.page = "collection"
	FFF:ShowJournal()
	FFF:SetCollectionCategory("trophies")
	local view = H.FindFrame("XpieFFF_TrophiesView")
	check(view and view.shown and not view.empty.shown and view.titlesCount.text == "2 / 47 earned",
		"Trophies: its panels shown, the earned count")
	local dropdown
	for _, frame in ipairs(H.frames) do
		if frame.template == "WowStyle1DropdownTemplate" and frame.parent == view:GetParent() then dropdown = frame end
	end
	check(dropdown and dropdown.shown, "Trophies keeps the expansion dropdown")
	check(view.rankName.text == "Grand Angler" and view.rankBar.value == 1, "the rank bar")
	XpieFFF_DB.records = {}
	FFF.RefreshJournal()
	check(view.empty.shown, "no Legendaries yet: the empty state")
	H.Slash("debug trophies")
	local preview = FFF:GetPreviewTrophies("classic")
	check(FFF.previewTrophies and not view.empty.shown and #preview == 4 and preview[1].weight > 0 and preview[1].zone ~= "",
		"/fff debug trophies: made-up Legendaries shown")
	check(next(XpieFFF_DB.records) == nil, "the preview saves nothing")
	H.Slash("debug trophies")
	check(not FFF.previewTrophies and view.empty.shown, "and off again")
	FFF:SetCollectionCategory("fish")
	check(not view.shown and #H.gridCells == 44, "back to fish")
	XpieFFF_DB.records, XpieFFF_DB.rank, XpieFFF_DB.angler = saved.records, saved.rank, saved.angler
	XpieFFF_DB.settings.journal.page = opensTo
end
H.bags, H.equipped, H.skills = {}, {}, {}

-- 39. Settings pages: under XpieUI: Core's XpieUI page in Options > AddOns, values reach the log
FFF = Load()
check(H.settingsCategory and H.settingsCategory.name == "XpieUI" and #H.addOnCategories == 1,
	"the core registers the one XpieUI page with the AddOns list")
check(table.concat(H.settingsPages, ",") == "Fishing For Fun,Fishing Log,Fishing Journal",
	"our page, then its pages: " .. table.concat(H.settingsPages, ","))
check(H.categoriesByID[101].parent == H.settingsCategory and H.categoriesByID[102].parent == H.categoriesByID[101],
	"XpieUI > Fishing For Fun > Fishing Log")
H.Slash("options")
check(H.openedCategory == 101, "/fff options opens it")
-- Keys on our page: the fishing key (ours) and Blizzard's binding rows for Bindings.xml's actions
do
	local rows, headers = {}, {}
	for _, init in ipairs(H.categoriesByID[101].layout.initializers) do
		if init.binding then rows[#rows + 1] = init.binding end
		if init.header then headers[#headers + 1] = init.header end
	end
	check(table.concat(headers, ",") == "Fishing,Trophies,Keys", "main page: Fishing, Trophies, then Keys: " .. table.concat(headers, ","))
	check(table.concat(rows, ",") == "XPIEFFF_TOGGLE_MODE,XPIEFFF_TOGGLE_LOG,XPIEFFF_TOGGLE_JOURNAL",
		"binding rows for fishing mode, the log and the journal (unbound until the player sets them)")
	XpieFFF_DB.settings.oneKey = "SPACE"
	check(H.settingsButtonText["Fishing key"]() == "SPACE", "the fishing key button shows Space")
	local button = { SetText = function(self, t) self.text = t end, GetFrameLevel = function() return 1 end }
	H.settingsButtons["Fishing key"](button, "LeftButton")
	XpieUI:Lib("Settings", 2).CaptureInput("Button4")
	check(XpieFFF_DB.settings.oneKey == "BUTTON4" and button.text == "BUTTON4", "click, then a side mouse button: the new fishing key")
	H.settingsButtons["Fishing key"](button, "LeftButton")
	XpieUI:Lib("Settings", 2).CaptureInput("RightButton")
	check(XpieFFF_DB.settings.oneKey == false and button.text == "Not Bound", "right-click clears it")
	XpieFFF_DB.settings.oneKey = "SPACE"
	check(BINDING_HEADER_XPIEFFF == "Fishing", "the Key Bindings header says Fishing, not the addon's name")
end
local text = H.settings.XPIEUI_FFF_LOG_TEXT_SIZE
check(text and text.get() == 12 and text.default == 12, "text size defaults to 12")
text.set(16)
check(XpieFFF_DB.settings.log.textSize == 16 and H.fonts.XpieFFF_LogTextFont == 16, "text size reaches the font")
H.settings.XPIEUI_FFF_LOG_HEADER_SIZE.set(18)
H.settings.XPIEUI_FFF_LOG_BAR_SIZE.set(10)
check(H.fonts.XpieFFF_LogHeaderFont == 18 and H.fonts.XpieFFF_LogBarFont == 10, "header and bar sizes are separate")
XpieFFF_DB.settings.log.textSize = 99
FFF:ApplyLogSettings()
check(H.fonts.XpieFFF_LogTextFont == FFF.LOG_FONT_MAX, "font size clamped")
local function RowExtent()
	for _, row in ipairs(H.listRows) do
		if not row.data.header then return row.extent end
	end
end
H.Slash("log")
check(RowExtent() == FFF.LOG_FONT_MAX + 8, "row height: text size (clamped) + line spacing")
H.settings.XPIEUI_FFF_LOG_LINE_SPACING.set(0)
check(XpieFFF_DB.settings.log.lineSpacing == 0 and RowExtent() == FFF.LOG_FONT_MAX, "line spacing 0 packs rows")
H.settings.XPIEUI_FFF_LOG_LINE_SPACING.set(8)
H.Slash("log")
H.settings.XPIEUI_FFF_LOG_LOCKED.set(true)
check(XpieFFF_DB.settings.log.locked == true, "lock saved")
H.Slash("log")
local log = XpieFFF_DB.settings.log
log.point, log.width, log.height = "TOPLEFT", 400, 500
H.settingsButtons["Window position and size"]()
check(log.point == nil and log.width == nil and log.height == nil and log.locked == true, "reset clears position and size, keeps lock")
FFF = Load()
check(XpieFFF_DB.settings.log.textSize == 99 and H.fonts.XpieFFF_LogTextFont == FFF.LOG_FONT_MAX, "sizes survive reload")
-- The log follows the XpieUI font: headers from its gold header font, the XpieUI Text size on top
-- of the log's own sizes, live, and its face.
check(XpieFFF_LogHeaderFont.copied == XpieUI_Font_header and XpieUI_Font_header.copied == GameFontNormalLarge
	and XpieFFF_LogTextFont.copied == XpieUI_Font_body, "log fonts copy the XpieUI fonts (gold headers, white text)")
XpieFFF_DB.settings.log.textSize = 12
FFF:ApplyLogSettings()
H.Slash("log")
local coreAddon = XpieUI:GetAddon("core")
coreAddon:SetFont(nil, 2)
check(H.fonts.XpieFFF_LogTextFont == 14 and H.fonts.XpieFFF_LogHeaderFont == 20, "XpieUI Text size +2 reaches the log")
check(RowExtent() == 14 + 8, "and the log lays out again for it, live")
coreAddon:SetFont("morpheus", 0)
check(XpieFFF_LogTextFont:GetFont() == "Fonts\\MORPHEUS.TTF" and H.fonts.XpieFFF_LogTextFont == 12, "XpieUI font face too")
coreAddon:SetFont("default", 0)
H.Slash("log")

-- Item names arriving from the server (ITEM_DATA_LOAD_RESULT on a fresh client, GET_ITEM_INFO_RECEIVED
-- otherwise) reach the windows as XpieUI: Core's batched core.ITEMS_LOADED.
local namesArrived = {}
FFF:On("core.ITEMS_LOADED", function(_, ids) namesArrived[#namesArrived + 1] = table.concat(ids, ",") end)
H.Event("ITEM_DATA_LOAD_RESULT", 6291, true)
H.Event("GET_ITEM_INFO_RECEIVED", 6303, true)
H.RunTimers()
check(namesArrived[1] == "6291,6303", "both item-data events arrive, batched: " .. tostring(namesArrived[1]))

-- Fresh client start: every Collection item name is asked for soon after login, in batches, once.
do
	local getName, request = C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID
	local requested, count = {}, 0
	C_Item.GetItemNameByID = function() return nil end -- nothing cached yet
	C_Item.RequestLoadItemDataByID = function(id) requested[id] = (requested[id] or 0) + 1; count = count + 1 end
	FFF = Load()
	local firstBatch = count
	for _ = 1, 100 do
		if #H.timers == 0 then break end
		H.RunTimers()
	end
	local ids = FFF:GetCollectionItemIDs()
	local all = true
	for _, id in ipairs(ids) do all = all and requested[id] ~= nil end
	check(#ids > 40 and all, "every Collection item name is requested after login: " .. #ids)
	check(firstBatch < #ids, "in batches, not all at once")
	check(requested[6291] and requested[6290], "fish and recipe items included")
	local before = count
	H.Event("PLAYER_ENTERING_WORLD") -- a loading screen later
	H.RunTimers()
	check(count == before, "only once per session")
	C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID = getName, request
	FFF = Load()
end

-- TOC metadata: one addon, with every pack inside it (one line in the AddOns list).
local function TocField(path, field)
	for line in io.lines(path) do
		local value = line:gsub("\r$", ""):match("^## " .. field .. ":%s*(.-)%s*$")
		if value then return value end
	end
end
local mainToc = root .. "/XpieUI-FishingForFun.toc"
local mainVersion = TocField(mainToc, "Version")
check(mainVersion and mainVersion:match("^%d+%.%d+%.%d+$"), "main TOC has a x.y.z version")
check(TocField(mainToc, "Dependencies") == "XpieUI-Core", "main addon depends on XpieUI-Core")
do
	local files = ReadToc(mainToc)
	local want, got = {}, {}
	for _, pack in ipairs(ALL_PACKS) do
		for _, f in ipairs({ "Fish.lua", "Waters.lua", "Pack.lua" }) do want[#want + 1] = "Packs/" .. pack .. "/" .. f end
	end
	for _, f in ipairs(files) do
		if f:find("^Packs/") then got[#got + 1] = f end
	end
	check(table.concat(got, ",") == table.concat(want, ","), "the TOC lists every pack's Fish, Waters and Pack, in release order")
	check(files[#files] == "Packs/Midnight/Pack.lua", "the packs load last, after every file of the addon")
	for _, f in ipairs(want) do
		local fh = io.open(root .. "/" .. f)
		check(fh ~= nil, "pack file is there: " .. f)
		if fh then fh:close() end
	end
end

-- The "no XpieUI in game" rule: nothing the game shows the player on its own names the addon. Replies to a
-- slash command the player typed (/xui list's "/xui fff - Fishing For Fun") are system lines too since
-- XpieUI-Core #10, and may name it.
do
	local named, sawModeOn = {}, false
	for _, text in ipairs(H.alerts) do
		sawModeOn = sawModeOn or text:find("^Fishing mode on%.") ~= nil
		if text:find("XpieUI", 1, true) or text:find("Fishing For Fun", 1, true) then named[#named + 1] = text end
	end
	for _, line in ipairs(H.systemLines) do
		if not line.text:find("^%s*/xui ") and (line.text:find("XpieUI", 1, true) or line.text:find("Fishing For Fun", 1, true)) then
			named[#named + 1] = line.text
		end
	end
	check(sawModeOn, "starting fishing mode says so in the middle of the screen")
	check(#named == 0, "no notice or system line names the addon: " .. table.concat(named, " | "))
end

-- XpieUI: Core too old ------------------------------------------------------------------------------
-- Core.lua's libs list covers every XpieUI:Lib lookup, and every file after Core.lua stops (guard)
-- before its first lookup.
do
	local libs = H.FFF.options.libs
	local afterCore, missing, unguarded = false, {}, {}
	for _, file in ipairs(H.ReadToc(mainToc)) do
		local f = assert(io.open(root .. "/" .. file, "rb"))
		local text = f:read("*a")
		f:close()
		for name, version in text:gmatch('XpieUI:Lib%("(%w+)", (%d+)%)') do
			if not libs[name] or libs[name] < tonumber(version) then
				missing[#missing + 1] = file .. ": " .. name .. " " .. version
			end
		end
		-- A pack's Fish.lua and Waters.lua only fill its tables: no addon, no lib, nothing to stop.
		local packData = file:find("^Packs/[^/]+/Fish%.lua$") or file:find("^Packs/[^/]+/Waters%.lua$")
		if packData then
			check(not text:find("FFF", 1, true) and not text:find("XpieUI", 1, true), "pack data only: " .. file)
		elseif afterCore then
			local guard = text:find("\nif not FFF then return end", 1, true)
			local lookup = text:find("XpieUI:Lib(", 1, true)
			if not guard or (lookup and lookup < guard) then unguarded[#unguarded + 1] = file end
		end
		afterCore = afterCore or file == "Core.lua"
	end
	check(#missing == 0, "Core.lua's libs list covers every lib lookup: " .. table.concat(missing, ", "))
	check(#unguarded == 0, "files after Core.lua stop before their lib lookups when off: " .. table.concat(unguarded, ", "))
end

-- 40. The Atlas's data (docs/Atlas-Tab-Handoff.md §3): positions on catches, visited zones, found areas
do
	XpieFFF_DB, XpieFFF_CharDB = nil, nil
	H.map, H.subzone, H.mapPos, H.lootItem, H.lootQty = 37, "Goldshire", nil, 6289, 1
	H.areas[88] = "Stone Cairn Lake"
	FFF = Load()
	check(FFF.db.atlas and XpieFFF_DB.schemaVersion == 6, "schema 6: the atlas table")
	check(FFF:IsZoneVisited(37), "logging in somewhere in a pack visits that zone")
	H.map = 99999
	H.Event("ZONE_CHANGED_NEW_AREA")
	check(not FFF.db.atlas.visited[99999], "a zone no pack lists isn't visited")
	H.map = 37
	-- The Classic pack's generated list (tools/atlas-candidates.lua classic waters): water-named subzones only.
	local elwynnNames = {}
	for _, area in ipairs(FFF.waters[37].areas) do elwynnNames[#elwynnNames + 1] = area.area end
	check(table.concat(elwynnNames, ",") == "18,92,23,86,61", "Elwynn's generated waters, no orchard: " .. table.concat(elwynnNames, ","))
	-- Elwynn's waters, as a hand-fixed pack would list them: subzones with places, and a water of our own naming.
	TestWaters({ [37] = {
		{ area = 87, x = 0.54, y = 0.48, r = 0.05 },
		{ area = 88, x = 0.74, y = 0.40, r = 0.04 },
		{ name = "Eastvale River", x = 0.83, y = 0.62, r = 0.08 },
	} })
	local areas = FFF:GetAtlasAreas(37)
	check(#areas == 3 and not areas[1].found and areas[1].name == nil, "nothing found yet, and no names shown")
	local bare
	for zone in pairs(FFF:GetPackZones("classic")) do
		if not FFF.waters[zone] then bare = zone break end
	end
	check(bare and #FFF:GetAtlasAreas(bare) == 0 and FFF:GetAtlasStats(bare, "classic").areasTotal == 0,
		"a zone the pack lists no waters for: no areas yet")

	local caught, found = {}, {}
	FFF:On("CATCH", function(_, catch) caught[#caught + 1] = catch end)
	FFF:On("ATLAS_FOUND", function(_, zone, key) found[#found + 1] = zone .. ":" .. key end)
	-- No position (an instance, say): none on the catch. Goldshire is none of the pack's areas: it becomes one of
	-- your own, by its subzone name.
	H.Cast(); H.Reel()
	check(caught[1].x == nil and caught[1].y == nil, "no map position: none on the catch")
	check(found[1] == "37:sGoldshire" and LastAlert() == "New fishing area found: Goldshire",
		"a subzone the pack doesn't list: found as your own")
	table.remove(found, 1)
	-- Found by subzone name.
	H.subzone, H.mapPos = "Crystal Lake", { 0.123456, 0.9 }
	H.Cast(); H.Reel()
	check(caught[2].x == 0.1235 and caught[2].y == 0.9, "the position on the zone map, rounded to 4 places")
	check(found[1] == "37:a87" and FFF:IsAreaFound(37, "a87"), "found by subzone name")
	check(LastAlert() == "New fishing area found: Crystal Lake", "an Alert names the area: " .. LastAlert())
	H.Cast(); H.Reel()
	check(#found == 1, "found once")
	-- Found by position (a river with no subzone of its own), not by name.
	H.subzone, H.mapPos = "Goldshire", { 0.80, 0.60 }
	H.Cast(); H.Reel()
	check(found[2] == "37:n3" and LastAlert() == "New fishing area found: Eastvale River", "found by position, our name")
	check(#found == 2 and #FFF:GetZoneAreas(37) == 4, "found once each: Crystal Lake, then the river; Goldshire still one area")
	areas = FFF:GetAtlasAreas(37)
	check(areas[1].key == "a87" and areas[1].name == "Crystal Lake" and areas[2].key == "n3"
		and areas[3].key == "sGoldshire" and areas[3].name == "Goldshire" and not areas[4].found and areas[4].key == "a88",
		"found first, the pack's in its order then your own, then the rest")
	-- Your own areas: in a pack zone the pack lists nothing for, with a place from the catch.
	H.map, H.subzone, H.mapPos = bare, "Canals", { 0.6, 0.65 }
	H.Cast(); H.Reel()
	check(found[3] == bare .. ":sCanals" and FFF:GetAtlasStats(bare, "classic").areasTotal == 1
		and FFF:GetAtlasStats(bare, "classic").areasFound == 1, "Canals: found, 1 / 1")
	local cx, cy = FFF:GetAreaPlace(bare, FFF:GetZoneAreas(bare)[1])
	check(cx == 0.6 and cy == 0.65, "its place: where you first caught a fish there")
	H.mapPos = { 0.7, 0.7 }
	H.Cast(); H.Reel()
	cx = FFF:GetAreaPlace(bare, FFF:GetZoneAreas(bare)[1])
	check(cx == 0.6 and #found == 3, "kept from the first catch; found once")
	-- In game the zone text is the map's name; the harness's is always "Redridge", so name the map that.
	local bareMap = H.maps[bare]
	H.maps[bare] = { mapType = 3, parentMapID = 0, name = "Redridge" }
	local bareName = "Redridge"
	H.subzone, H.mapPos = bareName, { 0.2, 0.3 } -- only the zone's own name: Open waters
	H.Cast(); H.Reel()
	local open
	for _, area in ipairs(FFF:GetZoneAreas(bare)) do if area.key == "o" then open = area end end
	check(#FFF:GetZoneAreas(bare) == 2 and open and FFF.AreaName(open) == "Open waters"
		and found[4] == bare .. ":o" and LastAlert() == "New fishing area found: Open waters",
		"the zone's own name: its Open waters, found")
	H.subzone, H.mapPos = nil, { 0.25, 0.3 } -- no subzone at all (a river away from towns)
	H.Cast(); H.Reel()
	check(#found == 4 and FFF:GetAreaPlace(bare, open) == 0.2, "no subzone: the same Open waters, its pin at the first catch")
	check(FFF:GetAreaCatches(bare, open) == 2, "Open waters' catches: the spots with no subzone of their own")
	H.maps[bare] = bareMap
	H.map, H.subzone, H.mapPos = 37, "Goldshire", { 0.80, 0.60 }

	-- The stats (§5.2): Longjaw Mud Snapper four times here.
	local stats = FFF:GetAtlasStats(37, "classic")
	local zoneFish = FFF:GetZoneFish(37, "classic")
	check(stats.fishCaught == 1 and stats.fishTotal == #zoneFish and zoneFish[1] == 6289,
		("fish caught: 1 of the zone's 1 (only Longjaw lists Elwynn): %d / %d"):format(stats.fishCaught, stats.fishTotal))
	check(stats.areasFound == 3 and stats.areasTotal == 4, "areas found: 3 / 4 (Goldshire your own)")
	check(stats.catches == 4 and stats.mostItem == 6289 and stats.mostCount == 4, "catches here 4; most caught Longjaw")
	check(FFF:GetAtlasStats(48, "classic").mostItem == nil, "no catches: no most caught")
	-- The fish row's three states (§5.4).
	check(FFF:GetAtlasFishState(6289, 37) == "here" and FFF:GetAtlasFishState(6291, 48) == "unknown",
		"caught here: full color; never caught: a question mark")
	check(FFF:GetAtlasFishState(6289, 48) == "elsewhere", "caught, but not in this zone: greyed")

	-- The Legendary rule (§3.4): any of the pack's fish native to the zone.
	local plain
	for zone in pairs(FFF:GetPackZones("classic")) do
		if not FFF:IsLegendaryZone(zone, "classic") then plain = zone break end
	end
	check(FFF:IsLegendaryZone(37, "classic") and plain ~= nil, "Elwynn has Legendaries (Longjaw is native); not every zone does")

	-- Sidebar order (§4): landmasses from the map parents, by name, then zones by name; Deepholm under The Maelstrom.
	local tree = FFF:GetAtlasTree("classic")
	local names = {}
	for _, group in ipairs(tree) do names[#names + 1] = group.name end
	check(table.concat(names, ","):find("^Eastern Kingdoms,Kalimdor,The Maelstrom") and names[#names] == "Other",
		"landmasses: " .. table.concat(names, ","))
	local ek, maelstrom = tree[1], tree[3]
	check(maelstrom.map == 948 and maelstrom.zones[1].map == 207 and maelstrom.zones[1].name == "Deepholm",
		"Deepholm is under The Maelstrom")
	local elwynn
	for i, zone in ipairs(ek.zones) do
		if zone.map == 37 then elwynn = zone end
		if i > 1 then check(ek.zones[i - 1].name <= zone.name, "zones in name order") end
	end
	check(elwynn and elwynn.visited and elwynn.current and ek.visited == 1 and ek.total == #ek.zones,
		"Elwynn: visited and current; Eastern Kingdoms 1 / n visited")

	-- Backfill (§3.3): from the saved spots, at login. A wiped atlas fills in again.
	XpieFFF_DB.atlas = { visited = {}, found = {} }
	H.map = 48 -- log in somewhere else
	FFF = Load()
	check(FFF:IsZoneVisited(37) and FFF:IsZoneVisited(48), "visited: the spots' zones, and where you are")
	check(FFF.db.atlas.visited[37] == caught[1].t, "visited at the spot's first catch")
	TestWaters({ [37] = {
		{ area = 87, x = 0.54, y = 0.48, r = 0.05 }, { area = 88, x = 0.74, y = 0.40, r = 0.04 },
		{ name = "Eastvale River", x = 0.83, y = 0.62, r = 0.08 },
	} })
	FFF:BackfillAtlas()
	check(FFF:IsAreaFound(37, "a87") and not FFF:IsAreaFound(37, "n3"), "found again by subzone name (spots keep no position)")
	check(FFF:IsAreaFound(bare, "sCanals") and FFF:IsAreaFound(bare, "o"), "your own areas and Open waters found again from the spots")

	-- The dev helper (§3.1, dev builds only): pins where you stand, exported in Waters.lua form.
	H.map, H.subzone, H.mapPos = 37, "Crystal Lake", { 0.5412, 0.4791 }
	H.Slash("atlas mark")
	H.subzone, H.mapPos = "Goldshire", { 0.83, 0.62 }
	H.Slash("atlas mark Eastvale River")
	H.Slash("atlas radius 0.08")
	local text = FFF:ExportAtlasMarks(37)
	check(text:find("[37] = { -- Elwynn Forest", 1, true)
		and text:find("{ area = 87, x = 0.541, y = 0.479, r = 0.050 }, -- Crystal Lake", 1, true)
		and text:find('{ name = "Eastvale River", x = 0.830, y = 0.620, r = 0.080 },', 1, true), "atlas export:\n" .. text)
	check(loadstring("return {" .. text .. "}") ~= nil, "the export is valid Lua")
	-- /fff atlas widths: every name in the list's fonts against the room at a list width (here 6 per character).
	local report = FFF.AtlasWidthReport({ continents = { "Eastern Kingdoms" }, zones = { "Northern Stranglethorn", "Durotar" },
		water = { "Crystal Lake" }, other = { "Goldshire" } }, 168, function(_, text) return #text * 6 end) -- at the Auction House's width
	check(report:find("rows 137 wide", 1, true) and report:find("Zone, nothing at the right: 2 names, room 113, 1 don't fit. All fit from list width 187.", 1, true)
		and report:find("132.0 Northern Stranglethorn  (cut)", 1, true) and report:find(" 42.0 Durotar\n", 1, true), "atlas widths:\n" .. report)
	H.Slash("atlas widths")
	check(true, "/fff atlas widths runs on the harness without an error")
	H.map, H.subzone, H.mapPos, H.lootItem = 37, "Lakeshire", nil, 6303
end

-- 41. The Atlas page (docs/Atlas-Tab-Handoff.md §2, §4, §5): a tab after Collection; the zone you're in, its areas,
--     tiles, map pins and fish; rows and pins point at each other
do
	XpieFFF_DB, XpieFFF_CharDB = nil, nil
	H.map, H.subzone, H.mapPos, H.lootItem, H.lootQty = 37, "Crystal Lake", { 0.54, 0.48 }, 6289, 1
	FFF = Load()
	TestWaters({ [37] = {
		{ area = 87, x = 0.54, y = 0.48, r = 0.05 },
		{ area = 88, x = 0.74, y = 0.40, r = 0.04 },
		{ name = "Eastvale River", x = 0.83, y = 0.62, r = 0.08 },
	} })
	H.Cast(); H.Reel() -- Crystal Lake found
	check(FFF:ShowAtlas() and XpieFFF_AtlasPage:IsShown(), "the Atlas opens on its own tab")
	check(ProfessionsFrame.tabs[1] == "Collection" and ProfessionsFrame.tabs[2] == "Atlas", "after Collection")
	local state = FFF:GetAtlasState()
	check(state.zone == 37 and state.open and H.mapCanvas.mapID == 37, "opens on the zone you're in, its map shown")

	-- The sidebar (§4).
	local nodes = FFF:GetAtlasNodes("classic", 37, true)
	local ek = nodes[1]
	local elwynn, locked
	for _, zone in ipairs(ek.children) do
		if zone.zone == 37 then elwynn = zone elseif not locked and zone.color == "grey" then locked = zone end
	end
	check(ek.text == "Eastern Kingdoms" and ek.right:find("^1 / %d+$"), "a landmass: visited / total zones: " .. ek.right)
	check(elwynn.color == "gold" and elwynn.icon == "Waypoint-MapPin-Tracked" and elwynn.right == "1 / 3"
		and not elwynn.collapsed, "the current zone: gold, the player's mark, found / total, open")
	local a = elwynn.children
	check(a[1].text == "Crystal Lake" and a[1].icon == "common-icon-checkmark" and a[2].text == "not found yet"
		and a[2].color == "grey" and a[2].search == false and #a == 3,
		"found areas with a check, then 'not found yet', never searchable")
	check(locked.icon == "QuestSharing-Padlock" and locked.right == nil and #locked.children == 0 and locked.collapsed
		and locked.tooltip == "Visit this zone to unlock its fishing areas.", "a zone not visited: grey, a lock, no count")
	local bare
	for zone in pairs(FFF:GetPackZones("classic")) do
		if not FFF.waters[zone] then bare = zone break end
	end
	XpieFFF_DB.atlas.visited[bare] = 1 -- visited, no waters listed, none found
	local unmapped
	for _, group in ipairs(FFF:GetAtlasNodes("classic", bare, true)) do
		for _, zone in ipairs(group.children) do if zone.zone == bare then unmapped = zone end end
	end
	check(unmapped.children[1].text == "No fishing areas found yet" and unmapped.right == nil, "a zone with no areas yet")

	-- Tiles (§5.2).
	local tiles = FFF:GetAtlasTiles(37, "classic")
	check(tiles[1][1] == "1 / 1" and tiles[2][1] == "1 / 3" and tiles[3][1] == "1" and tiles[4][1] == "Fish6289"
		and tiles[4][2] == "most caught · 1", "tiles: fish, areas, catches, most caught")
	tiles = FFF:GetAtlasTiles(48, "classic")
	check(tiles[1][1] == "–" and tiles[2][1] == "–" and tiles[3][1] == "–" and tiles[4][1] == "–", "not visited: dashes")
	check(FFF:GetAtlasTiles(bare, "classic")[2][1] == "–", "no areas yet: the areas tile is a dash")

	-- The map (§5.3): a pin per found area; Elwynn's rings are orange (Longjaw is native there).
	local map = H.mapCanvas
	check(#map.pins == 1 and map.pins[1].x == 0.54 and map.pins[1].data.ring == "UI-QuestPoiLegendary-QuestNumber",
		"one pin, at Crystal Lake, in the Legendary ring")
	check(map.ScrollContainer and H.loadedOnDemand[1] == "Blizzard_MapCanvas", "the game's map canvas")
	local plainZone
	for zone in pairs(FFF:GetPackZones("classic")) do
		if not FFF:IsLegendaryZone(zone, "classic") then plainZone = zone break end
	end
	XpieFFF_DB.atlas.visited[plainZone], XpieFFF_DB.atlas.found[plainZone] = 1, { a1 = 1 }
	TestWaters({ [plainZone] = { { area = 1, x = 0.5, y = 0.5, r = 0.1 } } })
	check(FFF:GetAtlasPins(plainZone, "classic")[1].ring == "UI-QuestPoi-QuestNumber", "elsewhere the standard ring")
	-- An area with no place of the pack's: its pin where you first caught a fish there; none before.
	XpieFFF_DB.atlas.found[plainZone].sCanals = 2
	check(#FFF:GetAtlasPins(plainZone, "classic") == 1, "your own area with no place yet: no pin")
	XpieFFF_DB.atlas.places = { [plainZone] = { sCanals = { 0.3, 0.4 } } }
	local own = FFF:GetAtlasPins(plainZone, "classic")[2]
	check(own and own.x == 0.3 and own.y == 0.4 and own.name == "Canals", "its pin at the first catch")
	check(#FFF:GetAtlasPins(48, "classic") == 0, "a zone not visited: no pins")

	-- Rows and pins point at each other.
	local pinID = FFF.AtlasAreaID(37, "a87")
	local lakeRow
	for _, row in ipairs(H.listRows) do if row.data.id == pinID then lakeRow = row end end
	lakeRow.frame.scripts.OnEnter(lakeRow.frame)
	local view = map.pins[1].view
	check(view.pulse == pinID, "hovering an area's row pulses its pin")
	lakeRow.frame.scripts.OnLeave(lakeRow.frame)
	check(view.pulse == nil, "and stops")
	map.pins[1]:OnMouseEnter()
	check(H.tooltip[1] == "Crystal Lake" and H.tooltip[2] == "Legendaries possible here"
		and H.tooltip[3] == "Fish caught here: 1", "the pin's tooltip: " .. table.concat(H.tooltip, " | "))
	local lit
	for _, row in ipairs(H.listRows) do if row.data.id == pinID then lit = row.frame.HighlightTexture.shown end end
	check(lit, "hovering a pin lights its row")
	map.pins[1]:OnMouseLeave()

	-- The fish row (§5.4).
	local fishRow = FFF:GetAtlasFishRow(37, "classic")
	check(#fishRow == 1 and fishRow[1].item == 6289 and fishRow[1].state == "here" and fishRow[1].count == 1
		and fishRow[1].native, "Longjaw: caught here, native")
	local fish48 = FFF:GetAtlasFishRow(48, "classic")
	check(#fish48 > 0 and fish48[1].state == "unknown", "elsewhere, never caught: question marks")
	local fishButton
	for _, f in ipairs(H.frames) do
		if rawget(f, "data") and type(f.data) == "table" and f.data.item == 6289 and f.data.state then fishButton = f end
	end
	fishButton.scripts.OnEnter(fishButton)
	check(H.tooltip[1] == "item:6289" and H.tooltip[2] == "Caught in this zone: 1" and H.tooltip[3] == "Legendaries possible here",
		"a fish: the Collection's tooltip, then this zone's line: " .. table.concat(H.tooltip, " | "))
	check(fishButton.Border.shown ~= false and fishButton.Icon.desaturated ~= true, "native here: the orange border; full color")

	-- A zone not visited: the map dims with its line.
	H.map = 48
	H.Event("ZONE_CHANGED_NEW_AREA") -- while open: the new zone is picked (and visited, entering it)
	check(state.zone == 48 and H.mapCanvas.mapID == 48 and FFF:IsZoneVisited(48), "changing zones while open picks the new one")
	XpieFFF_DB.atlas.visited[48] = nil
	FFF.RefreshAtlas()
	check(view.dim.shown and view.dimText.text == "Visit Loch Modan to unlock its fishing areas", "not visited: dimmed")
	H.map = 37

	-- Opens to the Atlas, by setting; a fish click opens its Collection card.
	FFF:HideJournal()
	XpieFFF_DB.settings.journal.page = "atlas"
	FFF:ShowJournal()
	check(FFF:IsAtlasShown() and not FFF:IsJournalShown(), "Opens to: Atlas")
	FFF:ShowJournal(6289)
	check(FFF:IsJournalShown() and XpieFFF_FishCard and XpieFFF_FishCard:IsShown(), "a fish opens on the Collection's card")
	-- A pack fish caught where the pack doesn't list it counts for that zone too, as the Collection's waters do.
	check(FFF.fish[6291] and not FFF.fish[6291].zones[37], "Brilliant Smallfish isn't listed for Elwynn")
	H.map, H.subzone, H.lootItem = 37, "Goldshire", 6291
	H.Cast(); H.Reel()
	local elwynnFish = FFF:GetAtlasFishRow(37, "classic")
	check(#elwynnFish == 2 and FFF:GetAtlasTiles(37, "classic")[1][1] == "2 / 2", "caught there: it joins the zone's fish")
	FFF:HideJournal()
	XpieFFF_DB.settings.journal.page = nil
	H.map, H.subzone, H.mapPos, H.lootItem = 37, "Lakeshire", nil, 6303
end

-- A core without one of those libs (here ProfessionTab): one chat line, no Lua error, addon and pack off.
do
	local LoadAddon = H.LoadAddon
	H.LoadAddon = function(dir, name)
		local ns = LoadAddon(dir, name)
		if name == "XpieUI-Core" then XpieUI.libs.ProfessionTab = nil end
		return ns
	end
	-- XpieUI-Core #10: the "needs a newer XpieUI: Core" line shows only with the family debug switch on
	-- (no addon name in game otherwise).
	for _, debug in ipairs({ false, true }) do
		XpieUI_CoreDB = { debug = debug }
		H.chat, XpieFFF = {}, nil -- a restart: the old global is gone
		local ok, err = pcall(H.Load, { MAIN })
		check(ok, "an old core loads with no Lua error: " .. tostring(err))
		check(H.ns["XpieUI-FishingForFun"].FFF == nil and XpieFFF == nil and XpieUI:GetAddon("fff") == nil,
			"Fishing For Fun stays off")
		check(SlashCmdList.XPIEFFF == nil and H.FindFrame("XpieFFF_CastButton") == nil, "no slash command or fishing key")
		local text = table.concat(H.chat, "\n")
		if debug then
			check(text:find("needs a newer XpieUI: Core", 1, true) and text:find("ProfessionTab", 1, true),
				"debug on: debug lines say it needs a newer XpieUI: Core, and which lib: " .. text)
		else
			check(#H.chat == 0, "debug off: nothing in chat: " .. text)
		end
	end
	H.LoadAddon = LoadAddon
	XpieUI_CoreDB = nil
end

-- 42. The Midnight pack (docs/HANDOFF.md Phase 5): its fish, zones and waters, after Classic in the pack order
do
	XpieFFF_DB, XpieFFF_CharDB = nil, nil
	H.midnight = true
	FFF = Load()
	H.midnight = nil
	check(FFF.packs.midnight and FFF.packOrder[1] == "classic" and FFF.packOrder[2] == "midnight",
		"Midnight registers after Classic: " .. table.concat(FFF.packOrder, ","))
	local count, coiled = 0, 0
	for _, fish in pairs(FFF.fish) do
		if fish.packId == "midnight" then
			count = count + 1
			if fish.zones and fish.zones[2512] then coiled = coiled + 1 end
		end
	end
	check(count == 37 and coiled == 17, ("37 fish, 17 of them from The Coiled Isle: %d, %d"):format(count, coiled))
	check(FFF.fish[238366].zones[2395] and FFF.fish[238366].zones[2437] and FFF.fish[238366].native[2395],
		"Lynxfish: Eversong Woods and Zul'Aman, Legendaries in Eversong")
	local zones = FFF:GetPackZones("midnight")
	check(zones[2395] and zones[2437] and zones[2413] and zones[2405] and zones[2512] and not zones[37],
		"its zones: Eversong, Zul'Aman, Harandar, Voidstorm, The Coiled Isle; none of Classic's")
	check(FFF.waters[2395].packId == "midnight" and #FFF:GetZoneAreas(2395) == 6 and #FFF:GetZoneAreas(2413) == 0,
		"Eversong's generated waters; Harandar's found by fishing")
	-- The Collection opens on the pack of the zone you're in, as the Atlas does.
	local function SelectedPack()
		local selected
		local root = { CreateRadio = function(_, text, isSelected, _, id) if isSelected(id) then selected = id end end }
		for _, f in ipairs(H.frames) do
			if f.menu and f.template == "WowStyle1DropdownTemplate" and f:GetParent() == XpieFFF_CollectionPage then f.menu(f, root) end
		end
		return selected
	end
	H.map = 2395
	XpieFFF_DB.settings.journal.page = "collection"
	FFF:ShowJournal()
	check(SelectedPack() == "midnight", "in Eversong Woods the Collection opens on Midnight: " .. tostring(SelectedPack()))
	FFF:HideJournal()
	H.map = 37
	FFF:ShowJournal()
	check(SelectedPack() == "classic", "in Elwynn Forest, on Classic")
	FFF:HideJournal()
	H.map = 99999
	FFF:ShowJournal()
	check(SelectedPack() == "classic", "somewhere no pack lists: the last pack stays")
	FFF:HideJournal()
	H.map = 37
end

-- 43. Every pack (Phase 5): all eleven register (Classic covers Cataclysm) in release order, each with fish, zones and a name; a zone
-- belongs to the first pack that lists it, so the Collection and Atlas open on the right expansion.
do
	XpieFFF_DB, XpieFFF_CharDB = nil, nil
	H.allPacks = true
	FFF = Load()
	H.allPacks = nil
	local order = table.concat(FFF.packOrder, ",")
	check(order == "classic,burningcrusade,wrath,pandaria,draenor,legion,bfa,shadowlands,dragonflight,warwithin,midnight",
		"eleven packs in release order: " .. order)
	for _, packId in ipairs(FFF.packOrder) do
		local count, zoned = 0, 0
		for _, fish in pairs(FFF.fish) do
			if fish.packId == packId then
				count = count + 1
				if fish.zones and next(fish.zones) then zoned = zoned + 1 end
			end
		end
		local zones = 0
		for _ in pairs(FFF:GetPackZones(packId)) do zones = zones + 1 end
		check(count > 0 and zoned > 0 and zones > 0 and type(FFF.packs[packId].name) == "string",
			("%s: %d fish (%d with zones), %d zones"):format(packId, count, zoned, zones))
	end
	check(FFF:GetZonePack(102) == "burningcrusade" and FFF:GetZonePack(114) == "wrath" and FFF:GetZonePack(37) == "classic",
		"Zangarmarsh is The Burning Crusade's, Borean Tundra Wrath's, Elwynn Forest Classic's")
	check(FFF.packs.burningcrusade.name == "The Burning Crusade", "named as the game names it (enUS fallback here)")
end

io.write(("ALL %d CHECKS PASS\n"):format(passed))
