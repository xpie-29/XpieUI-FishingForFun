-- One-key cast and reel.
--
-- While fishing mode is active, the chosen key (settings.oneKey) is temporarily
-- re-bound with override bindings, which are never saved and leave the player's
-- own bindings untouched:
--   idle            key -> click XpieFFF_CastButton (casts Fishing)
--   fishing channel key -> INTERACTTARGET (soft-target interact reels in the bobber;
--                          see SOFT_TARGET_CVARS below)
-- ClearOverrideBindings gives the key back when fishing mode ends.
--
-- Fishing mode is on when toggled manually (/fff mode, or the key binding), or,
-- with settings.autoMode, while a session is active.
--
-- Override bindings can't change in combat. Entering combat releases the key
-- (fishing isn't possible in combat anyway), and it comes back afterwards.
-- The key is also released while moving, swimming, falling or flying (see Poll).
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local owner = CreateFrame("Frame")

local castButton = CreateFrame("Button", "XpieFFF_CastButton", UIParent, "SecureActionButtonTemplate")
castButton:Hide()
castButton:RegisterForClicks("AnyUp", "AnyDown")
castButton:SetAttribute("type", "spell")
castButton:SetAttribute("spell", FFF.FISHING_SPELL_ID)

local boundState -- nil, "cast" or "reel"
local boundKey

-- The key only casts while the player is standing still on solid ground. Moving,
-- swimming, falling or flying gives it back at once. It is taken again only after
-- SETTLE_SECONDS of standing still, so it's never re-bound while held down: a held
-- key whose binding changes loses its key-up, which left swim-up (Space in water)
-- stuck on in game (2026-12-20). Polled, because there's no event for swimming.
local POLL_SECONDS = 0.2
local SETTLE_SECONDS = 0.5
local poller
local steadySince

local function CanCastHere()
	return GetUnitSpeed("player") == 0 and not IsSwimming() and not IsFalling() and not IsFlying()
end

local function Poll()
	local ready = false
	if CanCastHere() then
		steadySince = steadySince or GetTime()
		ready = GetTime() - steadySince >= SETTLE_SECONDS
	else
		steadySince = nil
	end
	if ready ~= FFF.readyToCast then
		FFF.readyToCast = ready
		FFF:UpdateOneKey()
	end
end

local function SetPolling(on)
	if on and not poller then
		poller = C_Timer.NewTicker(POLL_SECONDS, Poll)
	elseif not on and poller then
		poller:Cancel()
		poller = nil
		steadySince = nil
		FFF.readyToCast = false
	end
end

function FFF:IsFishingModeActive()
	if self.manualMode then
		return true
	end
	return self.db.settings.autoMode and self.session ~= nil
end

-- Soft-target interact is what lets INTERACTTARGET reach the bobber. Retail's
-- defaults (seen in game, 2026-12-20) don't allow it on keyboard and mouse:
-- SoftTargetInteract 1 = gamepad only, and the 10 yd range is shorter than a cast.
-- While fishing mode is on (and settings.manageSoftTarget is on) these are raised.
-- The player's own values are kept in settings.savedCVars and put back when fishing
-- mode ends, or on the next load if the game closed mid-session.
local SOFT_TARGET_CVARS = {
	SoftTargetInteract = "3",        -- 3 = always (keyboard/mouse and gamepad)
	SoftTargetInteractRange = "30",  -- yards; a cast lands roughly 15-20 yd out
}

local function UpdateSoftTarget(active)
	local settings = FFF.db.settings
	if not FFF.dbWritable then
		return
	end
	if active and settings.manageSoftTarget then
		if not settings.savedCVars then
			local saved = {}
			for name, value in pairs(SOFT_TARGET_CVARS) do
				saved[name] = C_CVar.GetCVar(name)
				C_CVar.SetCVar(name, value)
			end
			settings.savedCVars = saved
			FFF:Debug("soft target CVars raised")
		end
	elseif settings.savedCVars then
		for name, value in pairs(settings.savedCVars) do
			C_CVar.SetCVar(name, value)
		end
		settings.savedCVars = nil
		FFF:Debug("soft target CVars restored")
	end
end

function FFF:UpdateOneKey()
	if not self.db then
		return
	end
	if not InCombatLockdown() then
		UpdateSoftTarget(self.db.settings.oneKey ~= nil and self:IsFishingModeActive())
	end
	local key = self.db.settings.oneKey
	local active = key ~= nil and self:IsFishingModeActive()
	SetPolling(active)
	local want
	if active and not InCombatLockdown() then
		if self.isFishing then
			want = "reel"
		elseif self.readyToCast then
			want = "cast"
		end
	end
	if want == boundState and key == boundKey then
		return
	end
	if InCombatLockdown() then
		-- PLAYER_REGEN_ENABLED calls this again.
		return
	end

	ClearOverrideBindings(owner)
	if want == "cast" then
		SetOverrideBindingClick(owner, true, key, castButton:GetName(), "LeftButton")
	elseif want == "reel" then
		SetOverrideBinding(owner, true, key, "INTERACTTARGET")
	end
	self:Debug("one-key", key or "<none>", "->", want or "released")
	boundState = want
	boundKey = want and key or nil
end

function FFF:SetFishingMode(enabled)
	self.manualMode = enabled and true or nil
	if enabled and not self.db.settings.oneKey then
		self:Print(L["No fishing key set. Use /fff key, for example /fff key BUTTON4."])
	end
	self:Print(enabled and L["Fishing mode on."] or L["Fishing mode off."])
	self:UpdateOneKey()
end

-- Called by the key binding in Bindings.xml.
function FFF:ToggleFishingMode()
	self:SetFishingMode(not self.manualMode)
end

local MODIFIERS = { ALT = true, CTRL = true, SHIFT = true, META = true }

-- Turns player input like "<shift-f>" or "Shift - Button4" into a binding string
-- ("SHIFT-F", "SHIFT-BUTTON4"). Returns nil if it isn't a usable key: modifiers
-- only, or characters that never appear in key names. "-" itself is MINUS.
local function NormalizeKey(input)
	local key = (input or ""):upper():gsub("[<>%[%]\"']", ""):gsub("%s+", "")
	if key == "" or key:find("[^%w%-]") then
		return nil
	end
	local parts = {}
	for part in key:gmatch("[^%-]+") do
		parts[#parts + 1] = part
	end
	local main = parts[#parts]
	if not main or MODIFIERS[main] then
		return nil
	end
	for i = 1, #parts - 1 do
		if not MODIFIERS[parts[i]] then
			return nil
		end
	end
	return table.concat(parts, "-")
end
FFF.NormalizeKey = NormalizeKey

-- Stores the key. Returns the stored key, false when cleared, or nil when invalid.
function FFF:SetFishingKey(input)
	local clear = (input or ""):upper():gsub("[<>%s]", "")
	if clear == "" or clear == "CLEAR" or clear == "NONE" then
		self.db.settings.oneKey = nil
		self:UpdateOneKey()
		return false
	end
	local key = NormalizeKey(input)
	if not key then
		return nil
	end
	self.db.settings.oneKey = key
	self:UpdateOneKey()
	return key
end

local function Update()
	FFF:UpdateOneKey()
end

FFF:On("DB_READY", function(self)
	-- Repair keys saved before input was normalized (e.g. "<SPACE>").
	local saved = self.db.settings.oneKey
	if saved and self.dbWritable then
		self.db.settings.oneKey = NormalizeKey(saved)
	end
	self:UpdateOneKey()
end)
FFF:On("FISHING_START", Update)
FFF:On("FISHING_STOP", Update)
FFF:On("SESSION_START", Update)
FFF:On("SESSION_END", Update)

-- Re-apply once the world is up, in case bindings loaded after DB_READY.
function FFF:PLAYER_ENTERING_WORLD()
	boundState, boundKey = nil, nil
	self:UpdateOneKey()
end

function FFF:PLAYER_REGEN_DISABLED()
	-- Fires just before combat lockdown starts, so the key can still be released here.
	if not InCombatLockdown() then
		ClearOverrideBindings(owner)
		boundState, boundKey = nil, nil
	end
end

function FFF:PLAYER_REGEN_ENABLED()
	self:UpdateOneKey()
end

FFF:RegisterEvent("PLAYER_ENTERING_WORLD")
FFF:RegisterEvent("PLAYER_REGEN_DISABLED")
FFF:RegisterEvent("PLAYER_REGEN_ENABLED")
