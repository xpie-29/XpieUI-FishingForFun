local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local function NotBuiltYet(feature)
	FFF:Print(L["%s isn't built yet."]:format(feature))
end

local commands = {}

function commands.help()
	FFF:Print(L["Version %s. Commands:"]:format(FFF.version))
	print("  /fff log - " .. L["Show or hide the session log"])
	print("  /fff journal - " .. L["Open the journal"])
	print("  /fff export - " .. L["Export learned fishing data"])
end

function commands.log()
	NotBuiltYet(L["The session log"])
end

function commands.journal()
	NotBuiltYet(L["The journal"])
end

function commands.export()
	NotBuiltYet(L["Export"])
end

SLASH_XPIEFFF1 = "/fff"
SlashCmdList.XPIEFFF = function(msg)
	local cmd = (msg or ""):match("^%s*(%S*)"):lower()
	local handler = commands[cmd] or commands.help
	handler()
end
