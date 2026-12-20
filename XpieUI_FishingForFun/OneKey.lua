-- One-key cast and reel.
--
-- While fishing mode is active, the chosen key (settings.oneKey) is temporarily
-- re-bound with override bindings, which are never saved and leave the player's
-- own bindings untouched:
--   idle            key -> click XpieFFF_CastButton (casts Fishing)
--   fishing channel key -> INTERACTTARGET (soft-target interact reels in the bobber)
-- ClearOverrideBindings gives the key back when fishing mode ends.
--
-- Fishing mode is on when toggled manually (/fff mode, or the key binding), or,
-- with settings.autoMode, while a session is active.
--
-- Override bindings can't change in combat. Entering combat releases the key
-- (fishing isn't possible in combat anyway), and it comes back afterwards.
-- If the key is Space, it is released while moving so jumping still works.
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

local function ReleasesWhileMoving(key)
	return key ~= nil and key:find("SPACE", 1, true) ~= nil
end

function FFF:IsFishingModeActive()
	if self.manualMode then
		return true
	end
	return self.db.settings.autoMode and self.session ~= nil
end

function FFF:UpdateOneKey()
	if not self.db then
		return
	end
	local key = self.db.settings.oneKey
	local want
	if key and self:IsFishingModeActive() and not InCombatLockdown() then
		if self.isFishing then
			want = "reel"
		elseif not (self.isMoving and ReleasesWhileMoving(key)) then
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
		self:Print(L["No fishing key set. Use /fff key <KEY>, for example /fff key BUTTON4."])
	end
	self:Print(enabled and L["Fishing mode on."] or L["Fishing mode off."])
	self:UpdateOneKey()
end

-- Called by the key binding in Bindings.xml.
function FFF:ToggleFishingMode()
	self:SetFishingMode(not self.manualMode)
end

-- Normalizes and stores the key. Returns the stored key, or nil when cleared.
function FFF:SetFishingKey(key)
	key = key and key:upper():gsub("%s+", "") or ""
	if key == "" or key == "CLEAR" or key == "NONE" then
		key = nil
	end
	self.db.settings.oneKey = key
	self:UpdateOneKey()
	return key
end

local function Update()
	FFF:UpdateOneKey()
end

FFF:On("DB_READY", Update)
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

function FFF:PLAYER_STARTED_MOVING()
	self.isMoving = true
	if ReleasesWhileMoving(boundKey) then
		self:UpdateOneKey()
	end
end

function FFF:PLAYER_STOPPED_MOVING()
	self.isMoving = false
	if ReleasesWhileMoving(self.db and self.db.settings.oneKey) then
		self:UpdateOneKey()
	end
end

FFF:RegisterEvent("PLAYER_ENTERING_WORLD")
FFF:RegisterEvent("PLAYER_REGEN_DISABLED")
FFF:RegisterEvent("PLAYER_REGEN_ENABLED")
FFF:RegisterEvent("PLAYER_STARTED_MOVING")
FFF:RegisterEvent("PLAYER_STOPPED_MOVING")
