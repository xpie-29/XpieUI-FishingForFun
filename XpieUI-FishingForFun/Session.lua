-- Fishing sessions. A session IS fishing mode: while one runs, the fishing key is
-- active and the log is open. It starts with /fff mode, the key binding, or any
-- fishing cast (action bar, macro or the fishing key). It ends when:
--   - the player moves more than settings.leaveDistance yards from the last cast
--     spot (on foot, swimming, mounted or flying), or changes instance;
--   - settings.sessionTimeout seconds pass with no cast or catch;
--   - the player turns it off (/fff mode, /fff stop or the key binding).
-- The active session lives in XpieFFF_CharDB.sessions, so it survives /reload:
-- on load it resumes if it is still inside the timeout, otherwise it is closed.
--
-- session = { start = time(), last = time(), ended = time()|nil, endReason = reason|nil, casts = n,
--             catches = { catch, ... }, anchor = { x, y, instance }|nil }
--
-- Fires:
--   SESSION_START (session)
--   SESSION_UPDATED (session)   a cast or catch changed the session
--   SESSION_END (session, reason)   reason: "manual", "left", "timeout"
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local L = ns.L
local Notify = XpieUI:Lib("Notify", 1) -- messages shown like the game's own
local Format = XpieUI:Lib("Format", 1)

local TICK_SECONDS = 1
local ticker

local function Timeout()
	return tonumber(FFF.db.settings.sessionTimeout) or 300
end

local function LeaveDistance()
	return tonumber(FFF.db.settings.leaveDistance) or 100
end
FFF.GetSessionTimeout, FFF.GetLeaveDistance = Timeout, LeaveDistance

-- World position in yards. UnitPosition works in the open world (seen in game,
-- 2026-12-20) but returns nothing in instances; then only the timeout applies.
local function Position()
	local y, x, _, instance = UnitPosition("player")
	if type(x) ~= "number" or type(y) ~= "number" or FFF.IsSecret(x) or FFF.IsSecret(y) then
		return nil
	end
	return x, y, instance
end

local function SetAnchor(s)
	local x, y, instance = Position()
	if x then
		s.anchor = { x = x, y = y, instance = instance }
	end
end

-- Yards from the last cast spot, or nil when unknown.
function FFF:GetDistanceFromSpot()
	local s = self.session
	local a = s and s.anchor
	local x, y, instance = Position()
	if not (a and x) then
		return nil
	end
	if instance ~= a.instance then
		return math.huge
	end
	return math.sqrt((x - a.x) ^ 2 + (y - a.y) ^ 2)
end

local function StopTicker()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

-- "Keep running while traveling" (the checkbox on the fishing log): moving away doesn't end the
-- session. It stays on until the player unchecks it. Idle still ends it.
function FFF:IsTraveling()
	return self.db.settings.log.travel == true
end

local function Check()
	local s = FFF.session
	-- Never end mid-cast: a long channel is still activity.
	if not s or FFF.isFishing then
		return
	end
	local distance = FFF:GetDistanceFromSpot()
	if distance and distance > LeaveDistance() and not FFF:IsTraveling() then
		FFF:EndSession("left")
	elseif time() - s.last > Timeout() then
		FFF:EndSession("timeout")
	end
end

local function StartTicker()
	if not ticker then
		ticker = C_Timer.NewTicker(TICK_SECONDS, Check)
	end
end

function FFF:GetSession()
	return self.session
end

-- The active session, or the most recent finished one (for the log window).
function FFF:GetLatestSession()
	if self.session then
		return self.session
	end
	local sessions = self.charDB and self.charDB.sessions
	return sessions and sessions[#sessions]
end

function FFF:StartSession()
	if self.session then
		return self.session
	end
	local now = time()
	local s = { start = now, last = now, casts = 0, catches = {} }
	SetAnchor(s)
	-- If saved data can't be written (newer schema), keep the session in memory only.
	if self.dbWritable then
		table.insert(self.charDB.sessions, s)
		self.charDB.activeSession = #self.charDB.sessions
	end
	self.session = s
	StartTicker()
	self:Fire("SESSION_START", s)
	self:Fire("SESSION_UPDATED", s)
	return s
end

local function PrintSummary(s)
	local fish = 0
	for _, c in ipairs(s.catches) do
		fish = fish + c.qty
	end
	Notify.System(L["You stopped fishing. This session was %s and you caught %d fish."]:format(
		Format.Duration(s.ended - s.start), fish))
end

function FFF:EndSession(reason)
	local s = self.session
	if not s then
		return
	end
	reason = reason or "manual"
	StopTicker()
	-- A timed-out session ended at its last activity, not when the timer noticed.
	s.ended = reason == "timeout" and s.last or time()
	s.endReason = reason
	self.session = nil
	if self.dbWritable then
		self.charDB.activeSession = nil
		-- Turning the mode on and off without casting leaves nothing worth keeping.
		local sessions = self.charDB.sessions
		if s.casts == 0 and #s.catches == 0 and sessions[#sessions] == s then
			table.remove(sessions)
		end
	end
	self:Debug("session ended:", reason)
	PrintSummary(s)
	self:Fire("SESSION_END", s, reason)
end

-- A cast starts fishing mode (settings.autoMode) however it was cast, and moves
-- the spot that leaveDistance is measured from.
FFF:On("FISHING_START", function(self)
	if not self.session and not self.db.settings.autoMode then
		return
	end
	local s = self.session or self:StartSession()
	s.casts = s.casts + 1
	s.last = time()
	SetAnchor(s)
	self:Fire("SESSION_UPDATED", s)
end)

-- Something you did for fishing (a press of the fishing key) keeps the session from idling out.
function FFF:MarkActivity()
	local s = self.session
	if s then
		s.last = time()
		self:Fire("SESSION_UPDATED", s)
	end
end

FFF:On("CATCH", function(self, catch)
	-- Loot just after fishing ended (e.g. walking off mid-cast) is learned but
	-- doesn't restart fishing mode.
	-- (Records.lua learns from every catch, in or out of a session.)
	local s = self.session
	if not s then
		return
	end
	table.insert(s.catches, catch)
	s.last = catch.t
	self:Fire("SESSION_UPDATED", s)
end)

FFF:On("DB_READY", function(self)
	local index = self.charDB.activeSession
	local s = index and self.charDB.sessions[index]
	if not s then
		self.charDB.activeSession = nil
		return
	end
	if time() - s.last <= Timeout() then
		self.session = s
		StartTicker()
		-- Other modules finish their own DB_READY setup first, then see the resumed session.
		C_Timer.After(0, function()
			if self.session == s then
				self:Fire("SESSION_START", s)
				self:Fire("SESSION_UPDATED", s)
			end
		end)
	else
		s.ended = s.last
		s.endReason = "timeout"
		self.charDB.activeSession = nil
	end
end)

-- The spot a session is at: where the player stands while it runs, its last catch's spot once it
-- has ended. Returns "Zone: Subzone" and the session's catches there (0 if none yet).
function FFF:GetCurrentSpot(s)
	local here = s.ended and s.catches[#s.catches] or self:GetPlayerLocation()
	if not here or not (here.zoneMap or here.zone) then
		return nil
	end
	local key, count = self.SpotKey(here), 0
	for _, c in ipairs(s.catches) do
		if self.SpotKey(c) == key then
			count = count + c.qty
		end
	end
	return self.SpotName(here.zoneMap, here.zone, here.subzone), count
end

-- Summary numbers for display. Quantities count, so a stack of 2 is 2 fish.
function FFF:GetSessionStats(s)
	local now = time()
	local stats = {
		duration = (s.ended or now) - s.start,
		casts = s.casts,
		fish = 0,
		byItem = {},   -- array of { item = itemID, count = n, best = lb|nil, tier = best's tier|nil }, most caught first
		bySpot = {},   -- array of { spot = "Zone: Subzone", count = n }, most caught first
	}
	local items, best, tiers, spots = {}, {}, {}, {}
	for _, c in ipairs(s.catches) do
		stats.fish = stats.fish + c.qty
		items[c.item] = (items[c.item] or 0) + c.qty
		if c.weight and c.weight > (best[c.item] or 0) then
			best[c.item] = c.weight
			tiers[c.item] = c.tier
		end
		local spot = FFF.SpotName(c.zoneMap, c.zone, c.subzone)
		spots[spot] = (spots[spot] or 0) + c.qty
	end
	for item, count in pairs(items) do
		table.insert(stats.byItem, { item = item, count = count, best = best[item], tier = tiers[item] })
	end
	for spot, count in pairs(spots) do
		table.insert(stats.bySpot, { spot = spot, count = count })
	end
	local function ByCount(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return tostring(a.item or a.spot) < tostring(b.item or b.spot)
	end
	table.sort(stats.byItem, ByCount)
	table.sort(stats.bySpot, ByCount)
	-- Rate needs a minute of data to mean anything.
	if stats.duration >= 60 then
		stats.perHour = stats.fish * 3600 / stats.duration
	end
	return stats
end
