local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 1)
local Professions = XpieUI:Lib("Professions", 1)
local L = ns.L
local Format = XpieUI:Lib("Format", 1)

-- Key Bindings UI labels for Bindings.xml.
BINDING_HEADER_XPIEFFF = L["Fishing"] -- no addon name in game; the Options > AddOns page also has these
BINDING_NAME_XPIEFFF_TOGGLE_MODE = L["Toggle fishing mode"]
BINDING_NAME_XPIEFFF_TOGGLE_LOG = L["Show or hide the fishing log"]
BINDING_NAME_XPIEFFF_TOGGLE_JOURNAL = L["Show or hide the journal"]

local commands = {}

function commands.help()
	FFF:Print(L["Version %s. Commands (/fff works in place of /xui fff):"]:format(FFF.version))
	print("  /xui fff - " .. L["Open the settings"])
	print("  /xui fffOptions log|journal|other - " .. L["Open a settings page"])
	print("  /xui fffLog - " .. L["Show or hide the fishing log"])
	print("  /xui fffJournal - " .. L["Show or hide the journal"])
	print("  /xui fffMode - " .. L["Start or stop fishing mode"])
	print("  /xui fffKey SPACE - " .. L["Set the one-key fishing key (e.g. SPACE, BUTTON4, SHIFT-F). /xui fffKey clear removes it"])
	print("  /xui fffDistance 100 - " .. L["How far (yards) you can move from your last cast before fishing mode ends"])
	print("  /xui fffExport - " .. L["Export learned fishing data"])
	print("  /xui fffHelp - " .. L["This list"])
end

function commands.log()
	FFF:ToggleLog()
end

function commands.options(arg)
	FFF:OpenSettings(arg)
end
commands.config = commands.options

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

-- Same as /fff mode off. Kept because it's the obvious word for it.
function commands.stop()
	FFF:SetFishingMode(false)
end

function commands.distance(arg)
	local yards = tonumber(arg)
	if yards and yards >= 5 then
		FFF.db.settings.leaveDistance = math.floor(yards)
	elseif arg ~= "" then
		FFF:Print(L["Give a number of yards, 5 or more. Example: /fff distance 100"])
		return
	end
	FFF:Print(L["Fishing mode ends when you move %d yards from your last cast."]:format(FFF.db.settings.leaveDistance))
end

-- Dev-only readout for checking API behavior in game, and this addon's own debug output (the
-- XpieUI page's Debug switch, or /xui debug, turns it on for every XpieUI addon). Not localized on purpose.
-- /fff debug odds: specimen tier odds, worked out and from simulated catches, to check pacing
-- (docs/WEIGHTS.md). Changes nothing.
local function PrintOdds()
	local n, item = 100000, nil
	for id, fish in pairs(FFF.fish) do
		if not fish.junk and fish.native and next(fish.native) then
			item = item and math.min(item, id) or id
		end
	end
	if not item then
		FFF:Print("debug odds: no fish with native waters loaded")
		return
	end
	local counts = { native = {}, elsewhere = {} }
	for where, list in pairs(counts) do
		for _ = 1, n do
			local _, tier = FFF.RollWeight(item, 1, nil, where == "native")
			for t = 1, tier do
				list[t] = (list[t] or 0) + 1
			end
		end
	end
	FFF:Print(("debug odds: one catch in n reaches each tier or better (%d simulated catches of item %d)"):format(n, item))
	for tier = 2, FFF.LEGENDARY do
		local function OneIn(count)
			return count and count > 0 and ("%.1f"):format(n / count) or "never"
		end
		print(("  %-10s line %.4f of the range, aim 1 in %d: native waters 1 in %s, elsewhere 1 in %s"):format(
			FFF.GetTierName(tier) or tier, FFF.GetTierLine(tier), FFF.SPECIMEN_ODDS[tier],
			OneIn(counts.native[tier]), OneIn(counts.elsewhere[tier])))
	end
end

function commands.debug(arg)
	if arg == "odds" then
		PrintOdds()
		return
	end
	FFF.debugMode = not FFF.debugMode
	FFF:Print("debug " .. (FFF.debugMode and "on" or "off"))
	print("  fishing spell:", FFF.FISHING_SPELL_ID, C_Spell.GetSpellName(FFF.FISHING_SPELL_ID))
	print("  SoftTargetInteract/Range/Arc:", GetCVar("SoftTargetInteract"), GetCVar("SoftTargetInteractRange"),
		GetCVar("SoftTargetInteractArc"), FFF.db.settings.savedCVars and "(raised by FFF)" or "(player's own)")
	print("  ActionButtonUseKeyDown CVar:", GetCVar("ActionButtonUseKeyDown"))
	print("  key:", FFF.db.settings.oneKey, "mode active:", tostring(FFF:IsFishingModeActive()))
	local skill = FFF:GetFishingSkill()
	print("  fishing skill:", skill and ("line %d %s %d/%d, modifier %s, gear %d"):format(skill.line, tostring(skill.name),
		skill.level, skill.max, tostring(skill.rawModifier), skill.gear) or "none for this zone",
		"| zone map", tostring(Map.GetZoneMapID(C_Map.GetBestMapForUnit("player"))))
	local lure = FFF:GetLure()
	print("  lure:", lure and ("enchant %d item %s +%d %s"):format(lure.enchant, tostring(lure.item), lure.skill,
		lure.remaining and Format.Duration(lure.remaining) or "no timer") or "none",
		"| fishing tool slot", tostring(select(2, pcall(C_PaperDollInfo.GetInventorySlotInfo, "FishingToolSlot"))))
	local base = C_TradeSkillUI.GetProfessionInfoBySkillLineID(356)
	local auto = FFF:GetAutoLure()
	print("  Fishing (356) reports level", tostring(base and base.skillLevel), "max", tostring(base and base.maxSkillLevel),
		"| lure checks use", FFF:GetFishingLevel(356), "| auto-lure next:", auto and auto.item or "none")
	local map = C_Map.GetBestMapForUnit("player")
	local zoneLine = map and Professions.ZoneSkillLine(Professions.FISHING, map)
	local direct = zoneLine and C_TradeSkillUI.GetProfessionInfoBySkillLineID(zoneLine)
	print("  zone line", tostring(zoneLine), "(" .. tostring(zoneLine and C_TradeSkillUI.GetTradeSkillDisplayName
		and C_TradeSkillUI.GetTradeSkillDisplayName(zoneLine)) .. ")", "direct lookup:", direct
		and ("%s/%s"):format(tostring(direct.skillLevel), tostring(direct.maxSkillLevel)) or "nil")
	local book = FFF.GetSpellbookFishing()
	print("  spellbook Fishing:", book and ("%s line %s (%s) %s/%s +%s"):format(tostring(book.name), tostring(book.skillLine),
		tostring(book.lineName), tostring(book.rank), tostring(book.maxRank), tostring(book.modifier)) or "none")
	local distance = FFF:GetDistanceFromSpot()
	print("  yards from last cast:", distance and ("%.1f"):format(distance) or "n/a",
		"/ leave at", FFF.db.settings.leaveDistance)
end

function commands.journal()
	FFF:ToggleJournal()
end

function commands.export()
	FFF:ShowExport()
end


local function Run(msg, default)
	local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	if cmd == "" then
		cmd = default
	end
	local handler = commands[cmd:lower()] or commands.help
	handler(arg)
end

-- The XpieUI family's command (XpieUI: Core's Slash lib, registered by NewAddon): /xui fff opens
-- the settings, /xui fffJournal runs "journal", and so on. /fff stays as a shortcut (bare /fff lists
-- commands).
function FFF:OnSlash(msg)
	Run(msg, "options")
end
SLASH_XPIEFFF1 = "/fff"
SlashCmdList.XPIEFFF = function(msg) Run(msg, "help") end
