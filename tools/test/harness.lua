-- Fake WoW API for running the core addon outside the game.
-- Usage: local H = dofile("harness.lua"); H.Load(root) ... (see tests)
local H = {
	clock = 1000000, gtime = 0,
	bindings = {}, timers = {}, tickers = {}, frames = {},
	chat = {}, logText = nil, logShown = false,
	mv = { swim = false, fly = false },
	pos = { y = 0, x = 0, instance = 0 },
	cvars = { SoftTargetInteract = "1", SoftTargetInteractRange = "10" },
}

local function noop() end
local function NewFrame(_, name)
	local f = { events = {}, scripts = {}, shown = true, name = name }
	function f:RegisterEvent(e) self.events[e] = true end
	f.RegisterUnitEvent = f.RegisterEvent
	function f:UnregisterEvent(e) self.events[e] = nil end
	function f:SetScript(k, fn) self.scripts[k] = fn end
	function f:GetName() return name end
	function f:Show()
		self.shown = true
		if name == "XpieFFF_LogFrame" then H.logShown = true end
		if self.scripts.OnShow then self.scripts.OnShow(self) end
	end
	function f:Hide()
		self.shown = false
		if name == "XpieFFF_LogFrame" then H.logShown = false end
		if self.scripts.OnHide then self.scripts.OnHide(self) end
	end
	function f:IsShown() return self.shown end
	function f:CreateFontString()
		local fs = {}
		function fs:SetText(t) H.logText = t end
		function fs:GetStringHeight() return 100 end
		return setmetatable(fs, { __index = function() return noop end })
	end
	function f:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
	H.frames[#H.frames + 1] = f
	return setmetatable(f, { __index = function() return noop end })
end

_G.CreateFrame = NewFrame
_G.UIParent = {}
_G.time = function() return H.clock end
_G.GetTime = function() return H.gtime end
_G.C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
_G.C_Spell = { GetSpellName = function(id) return (id == 131474 or id == 131476 or id == 999) and "Fishing" or "Other" end }
_G.C_Map = { GetBestMapForUnit = function() return 1429 end }
_G.C_Item = {
	GetItemInfoInstant = function(link) return tonumber(link:match("item:(%d+)")) end,
	GetItemNameByID = function(id) return "Fish" .. id end,
	GetItemQualityByID = function() return 1 end,
	RequestLoadItemDataByID = noop,
}
_G.ITEM_QUALITY_COLORS = { [1] = { hex = "|cffffffff" } }
_G.C_Timer = {
	After = function(_, fn) H.timers[#H.timers + 1] = fn end,
	NewTicker = function(interval, fn)
		local t = { fn = fn, interval = interval }
		function t:Cancel() self.cancelled = true end
		H.tickers[#H.tickers + 1] = t
		return t
	end,
}
_G.Enum = { LootSlotType = { Item = 1 } }
_G.InCombatLockdown = function() return false end
_G.ClearOverrideBindings = function() H.bindings = {} end
_G.SetOverrideBindingClick = function(_, _, key, btn) H.bindings[key] = "CLICK " .. btn end
_G.SetOverrideBinding = function(_, _, key, cmd) H.bindings[key] = cmd end
_G.GetSubZoneText = function() return "Lakeshire" end
_G.GetZoneText = function() return "Redridge" end
_G.IsFishingLoot = function() return true end
_G.GetNumLootItems = function() return 2 end
_G.GetLootSlotType = function(i) return i == 1 and 1 or 2 end
_G.GetLootSlotLink = function() return "|Hitem:6303::|h[x]|h" end
_G.GetLootSlotInfo = function() return nil, nil, 1 end
_G.GetLootSourceInfo = function() return "GameObject-0-1-2-3-35591-0001" end
_G.GetCVar = function(n) return H.cvars[n] end
_G.C_CVar = { GetCVar = function(n) return H.cvars[n] end, SetCVar = function(n, v) H.cvars[n] = v end }
_G.IsSwimming = function() return H.mv.swim end
_G.IsFlying = function() return H.mv.fly end
_G.UnitPosition = function()
	if H.pos.none then return nil end
	return H.pos.y, H.pos.x, 0, H.pos.instance
end
_G.SlashCmdList = {}
_G.strsplit = function(sep, s)
	local out = {}
	for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%-", "%%-")) do out[#out + 1] = part end
	return unpack(out)
end
_G.print = function(...)
	local line = table.concat({ ... }, " ")
	H.chat[#H.chat + 1] = line
	if H.verbose then io.write(line, "\n") end
end

local FILES = { "Locales/Locales.lua", "Locales/enUS.lua", "Core.lua", "Database.lua", "API.lua",
	"Fishing.lua", "Session.lua", "OneKey.lua", "LogWindow.lua", "Slash.lua" }

-- Loads (or reloads, keeping SavedVariables) the addon, like a login or /reload.
function H.Load(root)
	H.frames, H.bindings, H.timers, H.tickers = {}, {}, {}, {}
	H.logShown = false
	local ns = {}
	for _, f in ipairs(FILES) do
		assert(loadfile(root .. "/" .. f))("XpieUI_FishingForFun", ns)
	end
	H.FFF, H.ef = ns.FFF, H.frames[1]
	H.Event("ADDON_LOADED", "XpieUI_FishingForFun")
	H.Event("PLAYER_ENTERING_WORLD")
	H.RunTimers()
	return H.FFF
end

function H.Event(ev, ...) H.ef.scripts.OnEvent(H.ef, ev, ...) end
function H.RunTimers() local t = H.timers; H.timers = {}; for _, fn in ipairs(t) do fn() end end
function H.Slash(msg) SlashCmdList.XPIEFFF(msg) end

-- Advances game time by n * 0.2 s and runs live tickers whose interval has elapsed.
function H.Step(n)
	for _ = 1, n or 1 do
		H.gtime = H.gtime + 0.2
		for _, t in ipairs(H.tickers) do
			if not t.cancelled then
				t.acc = (t.acc or 0) + 0.2
				if t.acc + 1e-9 >= t.interval then
					t.acc = 0
					t.fn()
				end
			end
		end
	end
end

-- Seconds of wall clock and ticker time together.
function H.Wait(seconds)
	for _ = 1, math.floor(seconds / 0.2 + 0.5) do
		H.clock = H.clock + 0.2
		H.Step(1)
	end
end

function H.Cast(id)
	H.Event("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", id or 131476)
end
function H.Reel()
	H.Event("UNIT_SPELLCAST_CHANNEL_STOP", "player", "guid", 131476)
	H.Event("LOOT_READY", true)
	H.Event("LOOT_CLOSED")
end
function H.LastChat() return H.chat[#H.chat] or "" end

return H
