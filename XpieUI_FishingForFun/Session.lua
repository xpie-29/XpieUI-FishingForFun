-- Fishing sessions. A session starts on the first fishing cast and ends after
-- settings.sessionTimeout seconds with no cast or catch, or with /fff stop.
-- The active session lives in XpieFFF_CharDB.sessions, so it survives /reload:
-- on load it resumes if it is still inside the timeout, otherwise it is closed.
--
-- session = { start = time(), last = time(), ended = time()|nil, casts = n, catches = { catch, ... } }
--
-- Fires:
--   SESSION_START (session)
--   SESSION_UPDATED (session)   a cast or catch changed the session
--   SESSION_END (session)
local _, ns = ...
local FFF = ns.FFF

local TICK_SECONDS = 5
local ticker

local function Timeout()
	return tonumber(FFF.db.settings.sessionTimeout) or 300
end

local function StopTicker()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function CheckTimeout()
	local s = FFF.session
	-- Never time out mid-cast: a long channel is still activity.
	if s and not FFF.isFishing and time() - s.last > Timeout() then
		FFF:EndSession()
	end
end

local function StartTicker()
	if not ticker then
		ticker = C_Timer.NewTicker(TICK_SECONDS, CheckTimeout)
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

function FFF:EndSession()
	local s = self.session
	if not s then
		return
	end
	StopTicker()
	s.ended = s.last
	self.session = nil
	if self.dbWritable then
		self.charDB.activeSession = nil
	end
	self:Fire("SESSION_END", s)
end

local function Increment(t, key)
	t[key] = (t[key] or 0) + 1
end

-- Account-wide learned data and collection. Records and specimens come in later phases.
local function Learn(catch)
	local db = FFF.db
	local item = catch.item

	if catch.map then
		db.learned.zones[item] = db.learned.zones[item] or {}
		Increment(db.learned.zones[item], catch.map)
	end
	if catch.object then
		db.learned.pools[catch.object] = db.learned.pools[catch.object] or {}
		Increment(db.learned.pools[catch.object], item)
	end

	local entry = db.collection[item]
	if not entry then
		entry = { count = 0, first = catch.t }
		db.collection[item] = entry
	end
	entry.count = entry.count + catch.qty
	entry.last = catch.t
end

FFF:On("FISHING_START", function(self)
	local s = self.session or self:StartSession()
	s.casts = s.casts + 1
	s.last = time()
	self:Fire("SESSION_UPDATED", s)
end)

FFF:On("CATCH", function(self, catch)
	-- Loot without a cast this session (e.g. right after a timeout) still counts.
	local s = self.session or self:StartSession()
	table.insert(s.catches, catch)
	s.last = catch.t
	if self.dbWritable then
		Learn(catch)
	end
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
		self.charDB.activeSession = nil
	end
end)

-- Summary numbers for display. Quantities count, so a stack of 2 is 2 fish.
function FFF:GetSessionStats(s)
	local now = time()
	local stats = {
		duration = (s.ended or now) - s.start,
		casts = s.casts,
		fish = 0,
		byItem = {},   -- array of { item = itemID, count = n }, most caught first
		bySpot = {},   -- array of { spot = "Subzone", count = n }, most caught first
	}
	local items, spots = {}, {}
	for _, c in ipairs(s.catches) do
		stats.fish = stats.fish + c.qty
		items[c.item] = (items[c.item] or 0) + c.qty
		local spot = c.subzone or c.zone or "?"
		spots[spot] = (spots[spot] or 0) + c.qty
	end
	for item, count in pairs(items) do
		table.insert(stats.byItem, { item = item, count = count })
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
