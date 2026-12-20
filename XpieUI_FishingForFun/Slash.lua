local _, ns = ...
local FFF = ns.FFF
local L = ns.L

-- Key Bindings UI labels for Bindings.xml.
BINDING_HEADER_XPIEFFF = FFF.DISPLAY_NAME
BINDING_NAME_XPIEFFF_TOGGLE_MODE = L["Toggle fishing mode"]
BINDING_NAME_XPIEFFF_TOGGLE_LOG = L["Show or hide the session log"]

local function NotBuiltYet(feature)
	FFF:Print(L["%s isn't built yet."]:format(feature))
end

local commands = {}

function commands.help()
	FFF:Print(L["Version %s. Commands:"]:format(FFF.version))
	print("  /fff log - " .. L["Show or hide the session log"])
	print("  /fff mode - " .. L["Turn fishing mode on or off"])
	print("  /fff key SPACE - " .. L["Set the one-key fishing key (e.g. SPACE, BUTTON4, SHIFT-F). /fff key clear removes it"])
	print("  /fff stop - " .. L["End the current session"])
	print("  /fff journal - " .. L["Open the journal"])
	print("  /fff export - " .. L["Export learned fishing data"])
end

function commands.log()
	FFF:ToggleLog()
end

function commands.mode(arg)
	arg = arg:lower()
	if arg == "on" then
		FFF:SetFishingMode(true)
	elseif arg == "off" then
		FFF:SetFishingMode(false)
	else
		FFF:ToggleFishingMode()
	end
end

function commands.key(arg)
	if arg == "" then
		local key = FFF.db.settings.oneKey
		FFF:Print(key and L["Fishing key: %s"]:format(key) or L["No fishing key set."])
		return
	end
	local key = FFF:SetFishingKey(arg)
	if key == nil then
		FFF:Print(L["%s isn't a key name. Examples: SPACE, BUTTON4, SHIFT-F, CTRL-BUTTON5."]:format(arg))
	elseif key == false then
		FFF:Print(L["Fishing key cleared."])
	else
		FFF:Print(L["Fishing key: %s"]:format(key))
	end
end

function commands.stop()
	if FFF:GetSession() then
		FFF:EndSession()
		FFF:Print(L["Session ended."])
	else
		FFF:Print(L["No active session."])
	end
end

-- Dev-only readout for checking API behavior in game. Not localized on purpose.
function commands.debug()
	FFF.debugMode = not FFF.debugMode
	FFF:Print("debug " .. (FFF.debugMode and "on" or "off"))
	print("  fishing spell:", FFF.FISHING_SPELL_ID, C_Spell.GetSpellName(FFF.FISHING_SPELL_ID))
	print("  SoftTargetInteract/Range/Arc:", GetCVar("SoftTargetInteract"), GetCVar("SoftTargetInteractRange"),
		GetCVar("SoftTargetInteractArc"), FFF.db.settings.savedCVars and "(raised by FFF)" or "(player's own)")
	print("  ActionButtonUseKeyDown CVar:", GetCVar("ActionButtonUseKeyDown"))
	print("  key:", FFF.db.settings.oneKey, "mode active:", tostring(FFF:IsFishingModeActive()))
end

function commands.journal()
	NotBuiltYet(L["The journal"])
end

function commands.export()
	NotBuiltYet(L["Export"])
end

SLASH_XPIEFFF1 = "/fff"
SlashCmdList.XPIEFFF = function(msg)
	local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	local handler = commands[cmd:lower()] or commands.help
	handler(arg)
end
