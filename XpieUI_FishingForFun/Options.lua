-- Settings in the game's Options > AddOns, built with Blizzard's Settings API: a main category
-- (XpieUI - Fishing For Fun) that expands in the AddOns list to its pages:
--   main page       general fishing settings (auto-lure)
--   Fishing Log     the log window: lock, show on start, font sizes, line spacing, reset
--   Fishing Journal journal settings (announcements for now)
--   Other           placeholder
-- Vertical-list pages with proxy settings over XpieFFF_DB.settings. Checked against
-- Blizzard_Settings_Shared in 12.1.7: RegisterVerticalLayoutCategory,
-- RegisterVerticalLayoutSubcategory, RegisterProxySetting, CreateCheckbox, CreateSlider,
-- CreateSliderOptions, CreateSettingsListSectionHeaderInitializer, CreateSettingsButtonInitializer.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local mainCategory

local function Proxy(category, variable, varType, name, default, get, set)
	return Settings.RegisterProxySetting(category, "XPIEFFF_" .. variable, varType, name, default, get, set)
end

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

local function Header(layout, text)
	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

local function WholeNumbers(low, high)
	local options = Settings.CreateSliderOptions(low, high, 1)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return tostring(math.floor(value + 0.5))
	end)
	return options
end

local Bool, Number

local function BuildMain(category, layout)
	Header(layout, L["Fishing"])
	Settings.CreateCheckbox(category, Proxy(category, "AUTO_LURE", Bool, L["Apply lures automatically"], true,
		GeneralValue("autoLure")), L["With no lure on your fishing pole, the fishing key applies the best lure in your bags for this zone first, then casts on the next press."])
end

-- The spot title's color, through the game's color picker. Cancel puts the old color back.
local function PickSpotColor()
	local log = FFF.db.settings.log
	local old = log.spotColor or FFF.LOG_SPOT_COLOR
	local function Apply(r, g, b)
		log.spotColor = { r = r, g = g, b = b }
		FFF:ApplyLogSettings()
	end
	ColorPickerFrame:SetupColorPickerAndShow({
		r = old.r, g = old.g, b = old.b,
		swatchFunc = function()
			Apply(ColorPickerFrame:GetColorRGB())
		end,
		cancelFunc = function(previous)
			Apply(previous.r, previous.g, previous.b)
		end,
	})
end

local function BuildLog(category, layout)
	Header(layout, L["Window"])
	Settings.CreateCheckbox(category, Proxy(category, "LOG_LOCKED", Bool, L["Lock window"], false, LogValue("locked")),
		L["Stops the fishing log from being moved or resized."])
	Settings.CreateCheckbox(category, Proxy(category, "LOG_AUTOSHOW", Bool, L["Show when fishing starts"], true,
		GeneralValue("autoShowLog")), L["Opens the fishing log when a fishing session starts."])
	layout:AddInitializer(CreateSettingsButtonInitializer(L["Window position and size"], L["Reset"],
		function() FFF:ResetLogWindow() end, L["Puts the fishing log back at its default place and size."], true))

	Header(layout, L["Spot title"])
	layout:AddInitializer(CreateSettingsButtonInitializer(L["Spot title color"], L["Choose..."], PickSpotColor,
		L["The color of the spot name under the skill bar."], true))
	layout:AddInitializer(CreateSettingsButtonInitializer(L["Default spot title color"], L["Reset"], function()
		FFF.db.settings.log.spotColor = nil
		FFF:ApplyLogSettings()
	end, L["Puts the spot name back to gold."], true))

	Header(layout, L["Catches"])
	Settings.CreateSlider(category, Proxy(category, "LOG_CATCH_LINES", Number, L["Catches shown"], 5, LogValue("catchLines")),
		WholeNumbers(FFF.LOG_CATCHES_MIN, FFF.LOG_CATCHES_MAX),
		L["How many catches the log lists: rarest first, then most valuable."])

	Header(layout, L["Text"])
	local sizes = WholeNumbers(FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX)
	for _, font in ipairs({
		{ key = "headerSize", var = "LOG_HEADER_SIZE", name = L["Header font size"] },
		{ key = "textSize", var = "LOG_TEXT_SIZE", name = L["Text font size"] },
		{ key = "barSize", var = "LOG_BAR_SIZE", name = L["Skill bar font size"] },
	}) do
		Settings.CreateSlider(category, Proxy(category, font.var, Number, font.name, 12, LogValue(font.key)), sizes)
	end
	Settings.CreateSlider(category, Proxy(category, "LOG_LINE_SPACING", Number, L["Line spacing"], 8, LogValue("lineSpacing")),
		WholeNumbers(FFF.LOG_SPACING_MIN, FFF.LOG_SPACING_MAX),
		L["Space between lines. Less spacing fits more lines in a shorter window."])
end


local function BuildJournal(category, layout)
	Header(layout, L["Window"])
	Settings.CreateCheckbox(category, Proxy(category, "JOURNAL_STANDALONE", Bool, L["Open in its own window"], false,
		function() return FFF.db.settings.journal.standalone == true end,
		function(value) FFF.db.settings.journal.standalone = value or nil end),
		L["The journal opens in a window of its own instead of as a tab on the game's Fishing window. Takes effect after /reload."])
	Settings.CreateDropdown(category, Proxy(category, "JOURNAL_PAGE", Settings.VarType.String, L["Opens to"], "journal",
		function() return FFF.db.settings.journal.page or "journal" end,
		function(value) FFF.db.settings.journal.page = value end),
		function()
			local options = Settings.CreateControlTextContainer()
			options:Add("journal", L["Journal"])
			options:Add("collection", L["Collection"])
			return options:GetData()
		end, L["The page the Fishing window opens to."])

	Header(layout, L["Collection"])
	Settings.CreateCheckbox(category, Proxy(category, "JOURNAL_REVEAL", Bool, L["Reveal all uncollected items"], false,
		function() return FFF.db.settings.journal.reveal == true end,
		function(value)
			FFF.db.settings.journal.reveal = value or nil
			if FFF.RefreshJournal then
				FFF.RefreshJournal()
			end
		end),
		L["Uncollected fish, equipment and recipes show their icon and name, faded. Off: a question mark."])

	Header(layout, L["Chat"])
	Settings.CreateDropdown(category, Proxy(category, "ANNOUNCE_TO", Settings.VarType.String, L["Announce new fish and personal bests"], "self",
		function() return FFF:GetAnnounceTo() end,
		function(value)
			FFF.db.settings.announceTo = value
			FFF.db.settings.announce = nil
		end),
		function()
			local options = Settings.CreateControlTextContainer()
			options:Add("off", L["Off"])
			options:Add("self", L["My chat window"])
			options:Add("PARTY", PARTY or L["Party"])
			options:Add("INSTANCE_CHAT", INSTANCE_CHAT or L["Instance"])
			options:Add("GUILD", GUILD or L["Guild"])
			return options:GetData()
		end,
		L["Where a line goes when you catch a fish new to your collection or beat a personal best. Not in a party, instance group or guild right now: your own chat window."])
end

local function BuildOther(_, layout)
	Header(layout, L["Nothing here yet."])
end

local subCategories = {} -- page key -> settings category

local function Build()
	Bool, Number = Settings.VarType.Boolean, Settings.VarType.Number
	local layout
	mainCategory, layout = Settings.RegisterVerticalLayoutCategory(FFF.DISPLAY_NAME)
	BuildMain(mainCategory, layout)
	for _, page in ipairs({
		{ key = "log", name = L["Fishing Log"], build = BuildLog },
		{ key = "journal", name = L["Fishing Journal"], build = BuildJournal },
		{ key = "other", name = L["Other"], build = BuildOther },
	}) do
		local category, pageLayout = Settings.RegisterVerticalLayoutSubcategory(mainCategory, page.name)
		page.build(category, pageLayout)
		subCategories[page.key] = category
	end
	Settings.RegisterAddOnCategory(mainCategory)
end

-- Opens the settings, or one page of them: "log", "journal" or "other" (anything else: the main page).
function FFF:OpenOptions(page)
	local category = subCategories[(page or ""):lower()] or mainCategory
	if category then
		Settings.OpenToCategory(category:GetID())
	end
end

FFF:On("DB_READY", function()
	if Settings and Settings.RegisterVerticalLayoutCategory then
		Build()
	end
end)
