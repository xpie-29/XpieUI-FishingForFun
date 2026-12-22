-- One-key cast and reel.
--
-- While fishing mode is active, the chosen key (settings.oneKey) is temporarily
-- re-bound with override bindings, which are never saved and leave the player's
-- own bindings untouched:
--   idle            key -> click XpieFFF_CastButton (casts Fishing, or applies a lure: below)
--   fishing channel key -> INTERACTTARGET (soft-target interact reels in the bobber;
--                          see SOFT_TARGET_CVARS below)
-- ClearOverrideBindings gives the key back when fishing mode ends.
--
-- Fishing mode is the same thing as a running session (see Session.lua for how
-- it starts and ends).
--
-- Override bindings can't change in combat. Entering combat releases the key
-- (fishing isn't possible in combat anyway), and it comes back afterwards.
-- The key is also released while swimming or flying (see Poll).
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local L = ns.L
local Notify = XpieUI:Lib("Notify", 1) -- messages shown like the game's own

local owner = CreateFrame("Frame")

local castButton = CreateFrame("Button", "XpieFFF_CastButton", UIParent, "SecureActionButtonTemplate")
castButton:Hide()
castButton:RegisterForClicks("AnyUp", "AnyDown")
castButton:SetAttribute("type", "spell")
castButton:SetAttribute("spell", FFF.FISHING_SPELL_ID)

-- Auto-lure: with no lure on the pole, the cast button uses the best lure in your bags instead
-- (Status.lua GetAutoLure), and the press after that casts. SecureActionButtonTemplate (12.1.7
-- SecureTemplates.lua): type "item" uses the item, and when that spell wants an item target,
-- "target-slot" sends it to that inventory slot (UseInventoryItem), here the pole's.
-- Attributes can't change in combat; the key is released in combat anyway.
local lureItem, lureSlot

local function UpdateCastAction()
	if InCombatLockdown() then
		return
	end
	local lure = FFF.db and FFF:IsFishingModeActive() and FFF:GetAutoLure()
	local item, slot = lure and lure.item, lure and lure.slot
	if item == lureItem and slot == lureSlot then
		return
	end
	lureItem, lureSlot = item, slot
	if lure then
		castButton:SetAttribute("type", "item")
		castButton:SetAttribute("item", "item:" .. lure.item)
		castButton:SetAttribute("target-slot", lure.slot)
		FFF:Debug("auto-lure: next press applies", lure.item, "+" .. lure.skill, "to slot", lure.slot)
	else
		castButton:SetAttribute("type", "spell")
		castButton:SetAttribute("item", nil)
		castButton:SetAttribute("target-slot", nil)
	end
	FFF:Fire("STATUS_CHANGED")
end

-- Every press of the fishing key is activity (keeps the session from idling out), and a press with
-- a lure queued is watched until the lure cast starts (Status.lua NoteLurePress). PreClick runs
-- before the secure action on each press (down and up); only the down counts. Hooking it doesn't
-- touch the secure action.
castButton:HookScript("PreClick", function(_, _, down)
	if not down then
		return
	end
	FFF:MarkActivity()
	if lureItem and castButton:GetAttribute("type") == "item" then
		FFF:NoteLurePress(lureItem)
	end
end)

-- The lure the next press of the fishing key will apply, or nil.
function FFF:GetPendingLure()
	return lureItem
end

local boundState -- nil, "cast" or "reel"
local boundKey

-- With fishing mode on, the key is the fishing key: on land it casts, not jumps.
-- The exception is where fishing is impossible: swimming or flying. There the key
-- goes back to its normal action (Space = swim/fly up). Coming out of water or
-- landing, it is taken again only once it has been let go for SETTLE_SECONDS, so it's
-- never re-bound while held down: a held key whose binding changes loses its key-up,
-- which left swim-up stuck on in game (2026-12-20), and jumping stuck on for a druid
-- holding Space across a river in travel form (2026-12-22: a fixed delay isn't enough
-- when the key is held longer). Polled, because there's no swimming event.
-- IsKeyDown(key) (12.1.7, InputDocumentation) takes the key without modifiers.
local POLL_SECONDS = 0.2
local SETTLE_SECONDS = 0.5
local LURE_CHECK_POLLS = 5 -- the lure choice is re-checked every second while fishing
local poller
local allowedSince
local polls = 0

local function CanCastHere()
	return not IsSwimming() and not IsFlying()
end

-- Whether the fishing key is held down right now ("SHIFT-SPACE" is down while SPACE is).
local function KeyHeld()
	local key = FFF.db and FFF.db.settings.oneKey
	if not (key and IsKeyDown) then
		return false
	end
	return IsKeyDown(key:match("^.+%-(.+)$") or key) and true or false
end

local function Poll()
	local ready = false
	if CanCastHere() and (FFF.readyToCast or not KeyHeld()) then
		allowedSince = allowedSince or GetTime()
		ready = GetTime() - allowedSince >= SETTLE_SECONDS
	else
		allowedSince = nil
	end
	if ready ~= FFF.readyToCast then
		FFF.readyToCast = ready
		FFF:UpdateOneKey()
	end
	-- A lure running out, or one landing in your bags, has no event this can rely on.
	polls = polls + 1
	if polls >= LURE_CHECK_POLLS then
		polls = 0
		UpdateCastAction()
	end
end

local function SetPolling(on)
	if on and not poller then
		-- Turning the mode on (a command or the first cast) isn't a held key, so on
		-- solid ground the key is ready at once; the settle delay is for leaving water.
		FFF.readyToCast = CanCastHere()
		allowedSince = FFF.readyToCast and GetTime() - SETTLE_SECONDS or nil
		poller = C_Timer.NewTicker(POLL_SECONDS, Poll)
	elseif not on and poller then
		poller:Cancel()
		poller = nil
		allowedSince = nil
		FFF.readyToCast = false
	end
end

function FFF:IsFishingModeActive()
	return self.session ~= nil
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

-- Keys that cast Fishing some other way, so they apply lures too while fishing mode is ready to cast:
--   - a key bound to an action bar slot holding the Fishing spell or a macro that casts it. Blizzard's
--     action buttons (ActionButton.lua, 12.1.7): ActionBarButtonEventsFrame:ForEachFrame visits them,
--     button.action is the slot, button.bindingAction its key command (ACTIONBUTTON1,
--     MULTIACTIONBAR1BUTTON1, ...). GetActionInfo(slot) -> "spell", spellID | "macro", macroIndex;
--     GetMacroSpell(macroIndex) -> the spell the macro casts.
--   - a key bound straight to the spell ("SPELL Fishing" in GetBinding(i) -> action, category, keys).
-- A mouse click on the bar button itself can't be redirected: only keys.
function FFF:GetFishingKeys()
	local keys, seen = {}, {}
	local function Add(...)
		for i = 1, select("#", ...) do
			local k = select(i, ...)
			if k and k ~= "" and not seen[k] then
				seen[k] = true
				keys[#keys + 1] = k
			end
		end
	end
	local function CastsFishing(actionType, id)
		if actionType == "spell" then
			return id ~= nil and FFF.IsFishingSpell(id)
		elseif actionType == "macro" then
			local spell = id and GetMacroSpell(id)
			return spell ~= nil and FFF.IsFishingSpell(spell)
		end
		return false
	end
	local buttons = _G.ActionBarButtonEventsFrame
	if buttons and buttons.ForEachFrame then
		buttons:ForEachFrame(function(button)
			if button.action and button.bindingAction and CastsFishing(GetActionInfo(button.action)) then
				Add(GetBindingKey(button.bindingAction))
			end
		end)
	end
	local spellName = C_Spell.GetSpellName(FFF.FISHING_SPELL_ID)
	for i = 1, GetNumBindings() do
		local action, _, key1, key2 = GetBinding(i)
		if spellName and action == "SPELL " .. spellName then
			Add(key1, key2)
		end
	end
	return keys
end

function FFF:UpdateOneKey()
	if not self.db then
		return
	end
	if not InCombatLockdown() then
		UpdateSoftTarget(self.db.settings.oneKey and self:IsFishingModeActive() or false)
	end
	local key = self.db.settings.oneKey
	-- Fishing mode covers our key and every other key that casts Fishing (GetFishingKeys).
	local active = self:IsFishingModeActive()
	SetPolling(active)
	UpdateCastAction()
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
		if key then
			SetOverrideBindingClick(owner, true, key, castButton:GetName(), "LeftButton")
		end
		-- Read with our own overrides cleared, so the keys are the player's own bindings. Picked up
		-- again on every cast, so a binding changed mid-session counts from the next cast.
		for _, other in ipairs(self:GetFishingKeys()) do
			if other ~= key then
				SetOverrideBindingClick(owner, true, other, castButton:GetName(), "LeftButton")
			end
		end
	elseif want == "reel" and key then
		-- The other keys go back to what they do natively while the bobber is out.
		SetOverrideBinding(owner, true, key, "INTERACTTARGET")
	end
	self:Debug("one-key", key or "<none>", "->", want or "released")
	boundState = want
	boundKey = want and key or nil
end

-- Turning it on starts a session; turning it off ends it (with the chat summary).
function FFF:SetFishingMode(enabled)
	if enabled then
		if self.session then
			return
		end
		-- Shown like the game's own notices (no addon name: the "no XpieUI in game" rule).
		Notify.Alert(self.db.settings.oneKey and L["Fishing mode on."] or L["Fishing mode on. No fishing key is set."])
		self:StartSession()
	else
		if not self.session then
			Notify.Alert(L["You aren't fishing."])
			return
		end
		self:EndSession("manual")
	end
end

-- Called by the key binding in Bindings.xml and plain /fff mode.
function FFF:ToggleFishingMode()
	self:SetFishingMode(not self:IsFishingModeActive())
end

-- "<shift-f>" -> "SHIFT-F"; nil if it isn't a usable key (XpieUI: Core's Keys lib).
local NormalizeKey = XpieUI:Lib("Keys", 1).NormalizeKey

-- Stores the key. Returns the stored key, false when cleared, or nil when invalid.
function FFF:SetFishingKey(input)
	local clear = (input or ""):upper():gsub("[<>%s]", "")
	if clear == "" or clear == "CLEAR" or clear == "NONE" then
		self.db.settings.oneKey = false -- not nil: that would bring back the default, Space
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
	-- Left over from an earlier build of this branch.
	if self.dbWritable then
		self.charDB.fishingMode = nil
	end
	self:UpdateOneKey()
end)
FFF:On("FISHING_START", Update)
FFF:On("FISHING_STOP", Update)
FFF:On("SESSION_START", Update)
FFF:On("SESSION_END", Update)
FFF:On("STATUS_CHANGED", function() UpdateCastAction() end)

function FFF:BAG_UPDATE_DELAYED()
	UpdateCastAction()
	self:Fire("BAGS_CHANGED")
end
FFF:RegisterEvent("BAG_UPDATE_DELAYED")

-- Re-apply once the world is up, in case bindings loaded after DB_READY.
function FFF:PLAYER_ENTERING_WORLD()
	boundState, boundKey = nil, nil
	self:UpdateOneKey()
	self:Fire("ENTERING_WORLD")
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
