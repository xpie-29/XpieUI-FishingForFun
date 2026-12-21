-- Behavior tests against a fake WoW API (tools/test/harness.lua): Phase 1 core loop, Phase 2 records and journal.
-- From the repo root: luajit tools/test/test.lua XpieUI_FishingForFun
local root = arg[1]
local here = arg[0]:match("^(.*)[/\\]") or "."
local H = dofile(here .. "/harness.lua")
local passed = 0
local function check(cond, msg)
	if not cond then error("FAIL: " .. msg, 2) end
	passed = passed + 1
end
local function bound(key) return H.bindings[key] end
local function none() return next(H.bindings) == nil end

-- Fresh login: nothing taken
local FFF = H.Load(root)
check(XpieFFF_DB.settings.leaveDistance == 100, "default leave distance 100")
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

-- 3. Repositioning (< 100 yd) keeps fishing mode, and each cast moves the spot
H.pos.x = 40; H.Wait(2)
check(FFF:IsFishingModeActive(), "40 yd reposition keeps mode")
H.Cast(); H.Reel()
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

-- 5. Leaving: 101 yd from the last cast spot ends it, closes the log, prints the summary
H.pos.x = 130 + 101; H.Wait(1.2)
check(not FFF:IsFishingModeActive(), "leaving ends fishing mode")
check(not H.logShown, "log closes")
check(none(), "key released")
check(H.cvars.SoftTargetInteract == "1" and H.cvars.SoftTargetInteractRange == "10", "CVars restored")
check(H.LastChat():find("You stopped fishing. This session was", 1, true) and H.LastChat():find("caught 3 fish", 1, true),
	"summary: " .. H.LastChat())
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
check(H.LastChat():find("aren't fishing", 1, true), "stop when not fishing")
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
FFF = H.Load(root)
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
FFF = H.Load(root)
check(not FFF:IsFishingModeActive(), "stale session not resumed")
check(H.cvars.SoftTargetInteract == "1" and XpieFFF_DB.settings.savedCVars == nil, "CVars restored after crash")

-- 17. autoMode off: a native cast doesn't start fishing mode
XpieFFF_DB.settings.autoMode = false
H.Cast(); H.Reel()
check(not FFF:IsFishingModeActive(), "autoMode off respected")
XpieFFF_DB.settings.autoMode = true

-- 18. Key parsing
check(FFF.NormalizeKey("Shift - Button4") == "SHIFT-BUTTON4", "key parse")
check(FFF.NormalizeKey("shift") == nil, "modifier-only rejected")


---------------------------------------------------------------------------
-- Phase 2: pack, weights, records, journal, tooltips, export
---------------------------------------------------------------------------
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.map, H.lootItem, H.lootQty = 37, 6303, 1
FFF = H.Load(root)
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
check(c.weight == 0.52, "small fish at u=0.5 weighs 0.52 lb, got " .. tostring(c.weight))
check(c.zoneMap == 37, "zone map")
check(XpieFFF_DB.collection[6303].count == 1, "collection counted")
check(XpieFFF_DB.records[6303].best.w == 0.52 and XpieFFF_DB.records[6303].best.char == "Tester-TestRealm", "first record")
check(ChatHas("New fish for your journal"), "new fish announced")

-- 21. Heavier catch: new personal best, per-zone best too
c = CatchWith(6303, 0.9)
check(c.weight == 1.94, "u=0.9 weighs 1.94 lb, got " .. tostring(c.weight))
check(ChatHas("New personal best") and ChatHas("1.94 lb") and ChatHas("was 0.52 lb"), "personal best announced")
check(XpieFFF_DB.records[6303].zones[37].w == 1.94, "zone best")

-- 22. Lighter catch: no change, no announcement
local chatBefore = #H.chat
CatchWith(6303, 0.1)
check(XpieFFF_DB.records[6303].best.w == 1.94, "lighter catch keeps record")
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
local detail = table.concat(FFF:GetJournalDetail(6291), "\n")
check(detail:find("Loch Modan", 1, true) and detail:find("Also caught by you in: Dun Morogh", 1, true), "journal zones: " .. detail)
H.map = 37

-- 25. Junk: counted as loot, but no weight, record, journal entry or announcement
chatBefore = #H.chat
c = CatchWith(45198, 0.5)
check(c.weight == nil and XpieFFF_DB.records[45198] == nil, "junk has no weight or record")
check(XpieFFF_DB.collection[45198].count == 1, "junk still counted as loot")
check(#H.chat == chatBefore, "junk not announced")

-- 26. A fish no pack knows: default size class, listed under Other catches
c = CatchWith(41812, 0)
check(c.weight == FFF.SIZE_CLASSES.medium.min, "unknown fish uses the medium class")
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
check(tip:find("Personal best: 1.94 lb (Elwynn Forest", 1, true) and tip:find("Times caught: 3", 1, true), "fish tooltip: " .. tip)
tip = Tooltip(13422)
check(tip:find("Weight range: 3.00 lb to 35.00 lb", 1, true) and tip:find("Times caught: 0", 1, true)
	and not tip:find("Personal best", 1, true), "uncaught fish tooltip: " .. tip)
check(Tooltip(45198) == "" and Tooltip(2589) == "", "no lines on junk or other items")

-- 29. Session log shows the heaviest weight per fish
check(H.logText and H.logText:find("1.94 lb", 1, true), "log shows best weight")

-- 30. Export is valid Lua with what was learned
local text = FFF:BuildExport()
local data = assert(loadstring(text))()
check(data[6303] and data[6303].pack == "classic" and data[6303].count == 3 and data[6303].zones[37] == 3, "export 6303")
check(data[41812] and data[41812].pack == nil and data[45198] == nil, "export: unknown fish in, junk out")

-- 31. Records survive /reload
H.Slash("stop")
FFF = H.Load(root)
check(FFF:GetRecord(6303).best.w == 1.94, "records persist")

-- 32. /fff announce off silences new-fish and record lines
H.Slash("announce")
check(XpieFFF_DB.settings.announce == false, "announce off")
chatBefore = #H.chat
CatchWith(6303, 0.999)
check(XpieFFF_DB.records[6303].best.w > 1.94 and #H.chat == chatBefore, "record kept silently")
H.Slash("announce")
H.Slash("stop")

-- 33. Weight curve: min at u=0, max at u=1, half the rolls in the bottom 18%
check(FFF.RollWeight(13422, 1, function() return 0 end) == 3 and FFF.RollWeight(13422, 1, function() return 1 end) == 35, "range ends")
math.randomseed(7)
local low, n = 0, 20000
for _ = 1, n do
	if FFF.RollWeight(13422) < 3 + 32 * 0.18 then low = low + 1 end
end
check(math.abs(low / n - 0.5) < 0.02, "skew: " .. low / n)

-- 34. No packs loaded: the core still logs fish with the default class and shows them as other catches
XpieFFF_DB, XpieFFF_CharDB = nil, nil
H.noPacks = true
FFF = H.Load(root)
c = CatchWith(6303, 0.5)
check(c.weight == 2.18 and #FFF:GetJournalEntries("all") == 1, "no packs: default class, other catches")
H.noPacks = nil
H.Slash("stop")

io.write(("ALL %d CHECKS PASS\n"):format(passed))
