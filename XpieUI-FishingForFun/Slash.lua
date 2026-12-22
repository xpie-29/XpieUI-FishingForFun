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
-- /fff debug odds: the specimen tuning numbers as they stand (docs/Specimen-Tier-Tuning.md section 8):
-- legendary fish per pack, the measured catch rate, per-catch chances and pity; then rank XP
-- (docs/Rank-XP-Tuning.md). Changes nothing.
local function PrintOdds()
	local counts, total = FFF.GetLegendaryFishCounts(), FFF.GetLegendaryFishCount()
	local rates = FFF.GetTierRates()
	local cph, measured = FFF:GetCatchRate()
	FFF:Print("debug odds:")
	local packs = {}
	for _, id in ipairs(FFF.packOrder) do
		packs[#packs + 1] = ("%s %d"):format(id, counts[id] or 0)
	end
	print(("  legendary fish: %d (%s), so %.2f Legendaries per hour"):format(total, table.concat(packs, ", "), rates[FFF.LEGENDARY]))
	print(("  catch rate: %.0f fish per hour (%s)"):format(cph, measured and "measured" or "default, not enough fishing yet"))
	local pity = FFF.db.specimens and FFF.db.specimens.pity or {}
	for tier = FFF.LEGENDARY, 2, -1 do
		local line = ("  %-10s %5.2f per hour = %5.2f%% per catch"):format(FFF.GetTierName(tier) or tier, rates[tier],
			rates[tier] * 100 / cph)
		if tier >= FFF.CITATION_TIER then
			local start, guarantee = FFF.GetPityCatches(tier, cph)
			line = line .. ("; pity %d catches (ramp from %.0f, sure at %.0f)"):format(pity[tier] or 0, start, guarantee)
		end
		print(line)
	end
	local here = FFF:GetPlayerLocation()
	local zone = here and here.zoneMap
	if zone then
		local parts = {}
		for _, entry in ipairs(FFF:GetZoneShares(zone)) do
			parts[#parts + 1] = ("%d %.0f%%%s"):format(entry.item, entry.share * 100, entry.native and " native" or "")
		end
		print(("  fish shares here (map %d): %s"):format(zone, #parts > 0 and table.concat(parts, ", ") or "none known"))
	end
	-- docs/Rank-XP-Tuning.md: rank, XP, this session's XP per hour, and what the next rank still needs.
	local progress = FFF:GetRankProgress()
	local perHour, sessionXP = FFF:GetSessionXPRate()
	print(("  rank: %s, %d XP; this session %d XP, %.0f XP per hour"):format(FFF:GetRankName(progress.rank) or "none",
		progress.xp, sessionXP, perHour))
	if progress.next then
		local gaps = { ("%d XP"):format(math.max(0, progress.xpNeed - progress.xp)) }
		for _, gate in ipairs(progress.gates) do
			if gate.have < gate.need then
				gaps[#gaps + 1] = ("%d %s"):format(gate.need - gate.have, gate.name)
			end
		end
		print(("  next: %s, still needs %s"):format(FFF:GetRankName(progress.next), table.concat(gaps, ", ")))
	end
end

function commands.debug(arg)
	if arg == "odds" then
		PrintOdds()
		return
	end
	if arg == "trophies" then
		FFF.previewTrophies = not FFF.previewTrophies
		FFF:Print("debug trophies " .. (FFF.previewTrophies and "on: made-up Legendary trophies on the Trophies page (not saved)" or "off"))
		if FFF.RefreshJournal then
			FFF.RefreshJournal()
		end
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


-- Dev-only files (left out of release builds) add their own commands here.
FFF.slashCommands = commands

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
