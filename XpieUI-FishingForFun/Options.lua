-- Settings in the game's Options > AddOns, under XpieUI: Core's XpieUI page, built with the core's
-- Settings lib (Blizzard's own Settings API and controls):
--   XpieUI
--     Fishing For Fun   general fishing settings (auto-lure) and keys: the fishing key (ours, bound
--                       only in fishing mode) and Blizzard's binding rows for Bindings.xml's actions
--       Fishing Log     the log window: lock, show on start, font sizes, line spacing, reset
--       Fishing Journal journal window, the page it opens to, revealing uncollected items, toast
--                       previews and positions
--       Other           placeholder
-- Vertical-list pages with proxy settings over XpieFFF_DB.settings, added at DB_READY (the core
-- registers the XpieUI page with the AddOns list at PLAYER_LOGIN, after every addon added its pages).
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local L = ns.L
local S = XpieUI:Lib("Settings", 2)

local function LogValue(key)
	return function()
		return FFF.db.settings.log[key]
	end, function(value)
		FFF.db.settings.log[key] = value
		FFF:ApplyLogSettings()
	end
end

local function GeneralValue(key)
	return function()
		return FFF.db.settings[key]
	end, function(value)
		FFF.db.settings[key] = value
	end
end

local function BuildMain(category, layout)
	S:Header(layout, L["Fishing"])
	local get, set = GeneralValue("autoLure")
	S:Checkbox(FFF, category, "AUTO_LURE", L["Apply lures automatically"], true, get, set,
		L["With no lure on your fishing pole, the fishing key applies the best lure in your bags for this zone first, then casts on the next press."])

	-- The trophy, rank and title system, all or nothing (Ranks.lua).
	S:Header(layout, L["Trophies"])
	S:Checkbox(FFF, category, "TROPHIES", L["Trophies, ranks and titles"], true,
		function() return FFF:TrophiesEnabled() end,
		function(value) FFF:SetTrophiesEnabled(value) end,
		L["Earn a fishing rank, titles and Legendary trophies, shown on the Trophies page of the Fishing Journal and in the fishing log. Off: none of them are shown, and no rank or title toasts appear. Your progress is still kept."])

	S:Header(layout, L["Keys"])
	S:KeyButton(layout, L["Fishing key"], function() return FFF.db.settings.oneKey or nil end,
		function(key) FFF:SetFishingKey(key or "clear") end,
		L["While you're fishing, this key casts, reels in and applies lures. It works as usual the rest of the time. Click, then press a key; right-click to clear."])
	S:Keybinding(layout, "XPIEFFF_TOGGLE_MODE")
	S:Keybinding(layout, "XPIEFFF_TOGGLE_LOG")
	S:Keybinding(layout, "XPIEFFF_TOGGLE_JOURNAL")
end

local function BuildLog(category, layout)
	S:Header(layout, L["Window"])
	local get, set = LogValue("locked")
	S:Checkbox(FFF, category, "LOG_LOCKED", L["Lock window"], false, get, set,
		L["Stops the fishing log from being moved or resized."])
	get, set = GeneralValue("autoShowLog")
	S:Checkbox(FFF, category, "LOG_AUTOSHOW", L["Show when fishing starts"], true, get, set,
		L["Opens the fishing log when a fishing session starts."])
	S:Button(layout, L["Window position and size"], L["Reset"], function() FFF:ResetLogWindow() end,
		L["Puts the fishing log back at its default place and size."])

	S:Header(layout, L["Spot title"])
	S:ColorButton(layout, L["Spot title color"], L["Choose..."],
		function() return FFF.db.settings.log.spotColor or FFF.LOG_SPOT_COLOR end,
		function(r, g, b)
			FFF.db.settings.log.spotColor = { r = r, g = g, b = b }
			FFF:ApplyLogSettings()
		end,
		L["The color of the spot name under the skill bar."])
	S:Button(layout, L["Default spot title color"], L["Reset"], function()
		FFF.db.settings.log.spotColor = nil
		FFF:ApplyLogSettings()
	end, L["Puts the spot name back to gold."])

	-- The title over the rank bar: the newest earned, one you choose, or none. The list grows as titles are earned.
	S:Header(layout, L["Title"])
	local titleInit = S:Dropdown(FFF, category, "LOG_TITLE", L["Title shown"], "newest",
		function() return FFF.db.settings.log.title or "newest" end,
		function(value)
			FFF.db.settings.log.title = value ~= "newest" and value or nil
			FFF:RefreshLog()
		end,
		function()
			local choices = { { "newest", L["Newest earned"] }, { "none", L["None"] } }
			for _, title in ipairs(FFF:GetEarnedTitles()) do
				choices[#choices + 1] = { title.key, title.name }
			end
			return choices
		end,
		function()
			if not FFF:TrophiesEnabled() then
				return L["Turned off with Trophies, ranks and titles (Fishing For Fun settings)."]
			end
			return L["The title shown above your rank in the fishing log. Earn titles on the Trophies page of the Fishing Journal."]
		end)
	-- Greyed out while the trophy, rank and title system is off; its tooltip says why.
	if titleInit and titleInit.AddModifyPredicate then
		titleInit:AddModifyPredicate(function() return FFF:TrophiesEnabled() end)
	end

	S:Header(layout, L["Catches"])
	get, set = LogValue("catchLines")
	S:Slider(FFF, category, "LOG_CATCH_LINES", L["Catches shown"], 5, get, set,
		S:WholeNumbers(FFF.LOG_CATCHES_MIN, FFF.LOG_CATCHES_MAX),
		L["How many catches the log lists: rarest first, then most valuable."])

	S:Header(layout, L["Text"])
	for _, font in ipairs({
		{ key = "headerSize", var = "LOG_HEADER_SIZE", name = L["Header font size"] },
		{ key = "textSize", var = "LOG_TEXT_SIZE", name = L["Text font size"] },
		{ key = "barSize", var = "LOG_BAR_SIZE", name = L["Skill bar font size"] },
	}) do
		get, set = LogValue(font.key)
		S:Slider(FFF, category, font.var, font.name, 12, get, set, S:WholeNumbers(FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX),
			L["The XpieUI page's Text size is added on top."])
	end
	get, set = LogValue("lineSpacing")
	S:Slider(FFF, category, "LOG_LINE_SPACING", L["Line spacing"], 8, get, set,
		S:WholeNumbers(FFF.LOG_SPACING_MIN, FFF.LOG_SPACING_MAX),
		L["Space between lines. Less spacing fits more lines in a shorter window."])
end

local function BuildJournal(category, layout)
	S:Header(layout, L["Window"])
	S:Dropdown(FFF, category, "JOURNAL_PAGE", L["Opens to"], "journal",
		function() return FFF.db.settings.journal.page or "journal" end,
		function(value) FFF.db.settings.journal.page = value end,
		{ { "journal", L["Journal"] }, { "collection", L["Collection"] }, { "atlas", L["Atlas"] } },
		L["The page the Fishing window opens to."])

	S:Header(layout, L["Collection"])
	S:Checkbox(FFF, category, "JOURNAL_REVEAL", L["Reveal all uncollected items"], false,
		function() return FFF.db.settings.journal.reveal == true end,
		function(value)
			FFF.db.settings.journal.reveal = value or nil
			if FFF.RefreshJournal then
				FFF.RefreshJournal()
			end
		end,
		L["Uncollected fish, equipment and recipes show their icon and name, faded. Off: a question mark."])

	-- Toasts: see them, and move where they show (XpieUI: Core Notify; the spots are shared by every XpieUI
	-- addon). Unlocked, a sample of each kind stands where it shows and can be dragged.
	S:Header(layout, L["Toasts"])
	S:Button(layout, L["Catch toasts"], L["Preview"], function() FFF:PreviewCatchToasts() end,
		L["Shows the toasts for a fish new to your journal, a personal best and an Epic specimen."])
	S:Button(layout, L["Rank toast"], L["Preview"], function() FFF:PreviewRankToast() end,
		L["Shows the toast for reaching a new rank."])
	S:Checkbox(FFF, category, "TOASTS_LOCKED", L["Lock toast positions"], true,
		function() return FFF:AreToastsLocked() end,
		function(value) FFF:SetToastsLocked(value) end,
		L["Unlock to show a sample of each toast where it appears, and drag it to a new spot. Lock to keep the spots."])
	S:Button(layout, L["Toast positions"], L["Reset"], function() FFF:ResetToastPositions() end,
		L["Puts the toasts back with the game's own."])
end

local function BuildOther(_, layout)
	S:Header(layout, L["Nothing here yet."])
end

FFF:On("DB_READY", function()
	local category, layout = S:RegisterAddonPage(FFF)
	if not category then
		return -- no Settings API (outside the game)
	end
	BuildMain(category, layout)
	for _, page in ipairs({
		{ key = "log", name = L["Fishing Log"], build = BuildLog },
		{ key = "journal", name = L["Fishing Journal"], build = BuildJournal },
		{ key = "other", name = L["Other"], build = BuildOther },
	}) do
		page.build(S:RegisterSubpage(FFF, page.key, page.name))
	end
end)
