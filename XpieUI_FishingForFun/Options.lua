-- Settings page in the game's Options > AddOns, built with Blizzard's Settings API (vertical list,
-- proxy settings over XpieFFF_DB.settings). Checked against Blizzard_Settings_Shared in 12.1.7:
-- RegisterVerticalLayoutCategory, RegisterProxySetting, CreateCheckbox, CreateSlider,
-- CreateSliderOptions, CreateSettingsListSectionHeaderInitializer, CreateSettingsButtonInitializer.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local category

local function Proxy(variable, varType, name, default, get, set)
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

local function Build()
	local layout
	category, layout = Settings.RegisterVerticalLayoutCategory(FFF.DISPLAY_NAME)
	local Bool, Number = Settings.VarType.Boolean, Settings.VarType.Number

	Header(layout, L["Fishing log"])
	Settings.CreateCheckbox(category, Proxy("LOG_LOCKED", Bool, L["Lock window"], false, LogValue("locked")),
		L["Stops the fishing log from being moved or resized."])
	Settings.CreateCheckbox(category, Proxy("LOG_AUTOSHOW", Bool, L["Show when fishing starts"], true,
		GeneralValue("autoShowLog")), L["Opens the fishing log when a fishing session starts."])

	local sizeOptions = Settings.CreateSliderOptions(FFF.LOG_FONT_MIN, FFF.LOG_FONT_MAX, 1)
	sizeOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return tostring(math.floor(value + 0.5))
	end)
	for _, font in ipairs({
		{ key = "headerSize", var = "LOG_HEADER_SIZE", name = L["Header font size"] },
		{ key = "textSize", var = "LOG_TEXT_SIZE", name = L["Text font size"] },
		{ key = "barSize", var = "LOG_BAR_SIZE", name = L["Skill bar font size"] },
	}) do
		Settings.CreateSlider(category, Proxy(font.var, Number, font.name, 12, LogValue(font.key)), sizeOptions)
	end
	layout:AddInitializer(CreateSettingsButtonInitializer(L["Window position and size"], L["Reset"],
		function() FFF:ResetLogWindow() end, L["Puts the fishing log back at its default place and size."], true))

	Header(layout, L["Fishing"])
	Settings.CreateCheckbox(category, Proxy("AUTO_LURE", Bool, L["Apply lures automatically"], true,
		GeneralValue("autoLure")), L["With no lure on your fishing pole, the fishing key applies the best lure in your bags for this zone first, then casts on the next press."])

	Header(layout, L["Journal"])
	Settings.CreateCheckbox(category, Proxy("ANNOUNCE", Bool, L["Announce new fish and personal bests"], true,
		GeneralValue("announce")), L["Prints a chat line when you catch a fish new to your journal or beat a personal best."])

	Settings.RegisterAddOnCategory(category)
end

function FFF:OpenOptions()
	if category then
		Settings.OpenToCategory(category:GetID())
	end
end

FFF:On("DB_READY", function()
	if Settings and Settings.RegisterVerticalLayoutCategory then
		Build()
	end
end)
