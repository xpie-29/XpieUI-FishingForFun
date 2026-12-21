-- Phase 1 behavior tests against a fake WoW API (tools/test/harness.lua).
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

io.write(("ALL %d CHECKS PASS\n"):format(passed))
