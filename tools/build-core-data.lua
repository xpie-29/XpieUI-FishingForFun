-- Builds the core's generated data from the client tables (references/wago/, see fetch-wago.ps1):
--
--   luajit tools/build-core-data.lua
--
-- Writes XpieUI_FishingForFun/Data/Lures.lua:
--   FFF.LURE_ENCHANTS[enchantID] = { skill = n, line = skillLineID|nil, items = { itemID, ... } }
--     every temporary "Fishing Lure" enchant, its fishing skill bonus, the one expansion's fishing
--     line it raises (nil: all fishing), and the items that apply it
--   FFF.LURE_SPELLS[spellID] = itemID   the item whose use applies the lure (exact name in the log)
--   FFF.LURE_REQUIREMENTS[itemID] = { line = skillLineID, rank = n }   the fishing skill a lure item
--     needs (ItemSparse.RequiredSkill / RequiredSkillRank); 356 is Fishing itself, otherwise one
--     expansion's line. Items with no requirement are left out.
--   FFF.FISHING_GEAR[itemID] = { skill = n, line = skillLineID|nil }   gear whose equip effect raises
--     fishing (ItemEffect.TriggerType 1 -> a spell with aura 30 MOD_SKILL on Fishing or one of its
--     expansion lines): poles (Strong Fishing Pole +5), hats, boots... line nil = all fishing.
--   FFF.TACKLE[itemID] = { expansion = n, kind = "pole"|"gear"|"lure" }   every fishing pole, fishing
--     gear and lure item, for the journal's Equipment collection. A pole is Item ClassID 19/Subclass 9
--     (profession tool) or 2/20 (old fishing pole weapon); other equippable items (InventoryType > 0)
--     are gear, the rest lures. Expansion: ItemSparse.ExpansionID when it's above 0; old items carry
--     0 or -3 whatever their expansion, so those go by item ID range instead (IDS_BEFORE: IDs roughly
--     follow the patch an item was added in). Test items ("[DNT", "[PH]") are left out.
-- and XpieUI_FishingForFun/Data/Zones.lua:
--   FFF.ZONE_EXPANSION[uiMapID] = expansionID   for every zone map (0 Classic ... 11 Midnight)
--   FFF.FISHING_SKILL_LINES[expansionID] = skillLineID   (Classic Fishing, Outland Fishing, ...)
-- Nothing here is fish data, so it lives in the core.
local WAGO = "references/wago/"

local function ParseLine(line)
	local fields, i, n = {}, 1, #line
	while i <= n + 1 do
		if line:sub(i, i) == '"' then
			local parts, j = {}, i + 1
			while j <= n do
				local c = line:sub(j, j)
				if c == '"' then
					if line:sub(j + 1, j + 1) == '"' then
						parts[#parts + 1] = '"'
						j = j + 2
					else
						j = j + 1
						break
					end
				else
					parts[#parts + 1] = c
					j = j + 1
				end
			end
			fields[#fields + 1] = table.concat(parts)
			i = j + 1
		else
			local j = line:find(",", i, true) or n + 1
			fields[#fields + 1] = line:sub(i, j - 1)
			i = j + 1
		end
	end
	return fields
end

local function ReadCSV(file, keep)
	local f = io.open(WAGO .. file, "r")
	if not f then
		io.stderr:write(("missing %s%s: run tools/fetch-wago.ps1 first\n"):format(WAGO, file))
		os.exit(1)
	end
	local header = ParseLine(f:read("*l"))
	local rows = {}
	for line in f:lines() do
		if not keep or keep(line) then
			local fields = ParseLine(line)
			local row = {}
			for c, name in ipairs(header) do
				row[name] = fields[c]
			end
			rows[#rows + 1] = row
		end
	end
	f:close()
	return rows
end

local SPELL_EFFECT_APPLY_AURA = "6"
local SPELL_EFFECT_ENCHANT_ITEM_TEMPORARY = "54"
local AURA_MOD_SKILL = "30"
local FISHING = 356
local ZONE_MAP_TYPE = "3"
local FISHING_TIER_OFFSET = 4 -- SkillLine.ParentTierIndex 4 is Classic Fishing (expansion 0)

-- Lure enchants: temporary enchants named "Fishing Lure ..." / "... Fishing Lure".
local enchants = {}
for _, row in ipairs(ReadCSV("SpellItemEnchantment.csv")) do
	if row.Name_lang:find("Fishing Lure", 1, true) and tonumber(row.Duration) > 0 then
		local equipSpell
		for i = 0, 2 do
			if row["Effect_" .. i] == "3" then -- equip spell
				equipSpell = equipSpell or tonumber(row["EffectArg_" .. i])
			end
		end
		enchants[tonumber(row.ID)] = { spell = equipSpell, items = {} }
	end
end

-- Spell effects: which spells apply each lure enchant, and each equip spell's skill bonus.
local wantedSpell = {}
for _, e in pairs(enchants) do
	if e.spell then
		wantedSpell[e.spell] = true
	end
end
local applySpells = {}   -- [spellID] = enchantID
local bonus = {}         -- [equipSpellID] = skill
local bonusLine = {}     -- [equipSpellID] = skill line raised (356 = all fishing)
for _, row in ipairs(ReadCSV("SpellEffect.csv")) do
	local spell = tonumber(row.SpellID)
	if row.Effect == SPELL_EFFECT_ENCHANT_ITEM_TEMPORARY and enchants[tonumber(row.EffectMiscValue_0)] then
		applySpells[spell] = tonumber(row.EffectMiscValue_0)
	elseif wantedSpell[spell] and row.Effect == SPELL_EFFECT_APPLY_AURA and row.EffectAura == AURA_MOD_SKILL then
		bonus[spell] = math.floor(tonumber(row.EffectBasePointsF) + 0.5)
		bonusLine[spell] = tonumber(row.EffectMiscValue_0)
	end
end
for _, e in pairs(enchants) do
	e.skill = e.spell and bonus[e.spell] or 0
	local line = e.spell and bonusLine[e.spell]
	e.line = line ~= FISHING and line or nil
end

-- Items whose use casts one of those spells.
local effectSpell = {}
for _, row in ipairs(ReadCSV("ItemEffect.csv")) do
	local spell = tonumber(row.SpellID)
	if applySpells[spell] then
		effectSpell[tonumber(row.ID)] = spell
	end
end
local lureSpells = {}
for _, row in ipairs(ReadCSV("ItemXItemEffect.csv")) do
	local spell = effectSpell[tonumber(row.ItemEffectID)]
	if spell then
		local item = tonumber(row.ItemID)
		lureSpells[spell] = math.min(lureSpells[spell] or item, item)
		table.insert(enchants[applySpells[spell]].items, item)
	end
end

-- Skill each lure item needs.
local lureItems = {}
for _, e in pairs(enchants) do
	for _, item in ipairs(e.items) do
		lureItems[item] = true
	end
end
local requirements = {}
for _, row in ipairs(ReadCSV("ItemSparse.csv", function(line)
	return lureItems[tonumber(line:match("^(%d+),"))]
end)) do
	local line, rank = tonumber(row.RequiredSkill), tonumber(row.RequiredSkillRank)
	if line and line > 0 then
		requirements[tonumber(row.ID)] = { line = line, rank = rank or 0 }
	end
end

-- Gear with a fishing skill equip effect.
local fishingLine = { [FISHING] = true }
for _, row in ipairs(ReadCSV("SkillLine.csv")) do
	if tonumber(row.ParentSkillLineID) == FISHING then
		fishingLine[tonumber(row.ID)] = true
	end
end
local skillSpell = {} -- [spellID] = { skill, line }
for _, row in ipairs(ReadCSV("SpellEffect.csv")) do
	local misc = tonumber(row.EffectMiscValue_0)
	if row.Effect == SPELL_EFFECT_APPLY_AURA and row.EffectAura == AURA_MOD_SKILL and fishingLine[misc] then
		local points = math.floor(tonumber(row.EffectBasePointsF) + 0.5)
		if points > 0 then
			skillSpell[tonumber(row.SpellID)] = { skill = points, line = misc ~= FISHING and misc or nil }
		end
	end
end
local equipEffect = {} -- [ItemEffectID] = spell bonus
local ON_EQUIP = "1"
for _, row in ipairs(ReadCSV("ItemEffect.csv")) do
	local bonusInfo = skillSpell[tonumber(row.SpellID)]
	if row.TriggerType == ON_EQUIP and bonusInfo then
		equipEffect[tonumber(row.ID)] = bonusInfo
	end
end
local gear = {}
for _, row in ipairs(ReadCSV("ItemXItemEffect.csv")) do
	local bonusInfo = equipEffect[tonumber(row.ItemEffectID)]
	if bonusInfo then
		local item = tonumber(row.ItemID)
		local old = gear[item]
		if not old or bonusInfo.skill > old.skill then
			gear[item] = bonusInfo
		end
	end
end

-- Expansion and kind of every tackle item.
-- First item ID of each expansion after Classic (approximate; used only when ExpansionID is 0 or less).
local IDS_BEFORE = {
	{ 1, 24300 }, { 2, 36000 }, { 3, 56900 }, { 4, 79000 }, { 5, 108000 }, { 6, 128700 },
	{ 7, 153000 }, { 8, 175100 }, { 9, 190900 }, { 10, 212500 }, { 11, 235500 },
}
local function ExpansionByID(item)
	local expansion = 0
	for _, step in ipairs(IDS_BEFORE) do
		if item >= step[2] then
			expansion = step[1]
		end
	end
	return expansion
end
local tackle = {}
for item in pairs(gear) do tackle[item] = {} end
for item in pairs(lureItems) do tackle[item] = {} end
for _, row in ipairs(ReadCSV("Item.csv", function(line)
	local class, sub = line:match("^%d+,(%d+),(%d+),")
	return (class == "19" and sub == "9") or (class == "2" and sub == "20")
end)) do
	tackle[tonumber(row.ID)] = tackle[tonumber(row.ID)] or {}
end
for _, row in ipairs(ReadCSV("ItemSparse.csv", function(line)
	return tackle[tonumber(line:match("^(%d+),"))]
end)) do
	local item = tonumber(row.ID)
	local t = tackle[item]
	local listed = tonumber(row.ExpansionID) or 0
	t.expansion = listed > 0 and listed or ExpansionByID(item)
	t.name = row.Display_lang
	if t.name == "" or t.name:find("[DNT", 1, true) or t.name:find("[PH]", 1, true) or t.name:find("Test", 1, true) then
		t.skip = true
	end
end
for _, row in ipairs(ReadCSV("Item.csv", function(line)
	return tackle[tonumber(line:match("^(%d+),"))]
end)) do
	local t = tackle[tonumber(row.ID)]
	local class, sub, slot = row.ClassID, row.SubclassID, tonumber(row.InventoryType) or 0
	if (class == "19" and sub == "9") or (class == "2" and sub == "20") then
		t.kind = "pole"
	elseif slot > 0 then
		t.kind = "gear"
	else
		t.kind = "lure"
	end
end

local function SortedKeys(t)
	local keys = {}
	for k in pairs(t) do
		keys[#keys + 1] = k
	end
	table.sort(keys)
	return keys
end

local lines = {
	"-- Generated by tools/build-core-data.lua from the client tables. Don't edit by hand.",
	"local _, ns = ...",
	"local FFF = ns.FFF",
	"",
	"-- [enchantID] = { skill = fishing skill bonus, line = only this skill line, items = { items that apply it } }",
	"FFF.LURE_ENCHANTS = {",
}
local lureCount = 0
for _, id in ipairs(SortedKeys(enchants)) do
	local e = enchants[id]
	table.sort(e.items)
	-- Enchants no item applies (pole on-use effects and the like) still show, without a name.
	lines[#lines + 1] = ("\t[%d] = { skill = %d,%s items = { %s } },"):format(id, e.skill,
		e.line and (" line = %d,"):format(e.line) or "", table.concat(e.items, ", "))
	lureCount = lureCount + 1
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
lines[#lines + 1] = "-- [spellID] = itemID: using the item casts the spell that applies the lure."
lines[#lines + 1] = "FFF.LURE_SPELLS = {"
for _, spell in ipairs(SortedKeys(lureSpells)) do
	lines[#lines + 1] = ("\t[%d] = %d,"):format(spell, lureSpells[spell])
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
lines[#lines + 1] = "-- [itemID] = { skill = fishing skill while equipped, line = only this skill line }"
lines[#lines + 1] = "FFF.FISHING_GEAR = {"
local gearCount = 0
for _, item in ipairs(SortedKeys(gear)) do
	local g = gear[item]
	lines[#lines + 1] = ("\t[%d] = { skill = %d%s },"):format(item, g.skill, g.line and (", line = %d"):format(g.line) or "")
	gearCount = gearCount + 1
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
lines[#lines + 1] = "-- [itemID] = { expansion = expansionID, kind = \"pole\" | \"gear\" | \"lure\" }: the Equipment collection"
lines[#lines + 1] = "FFF.TACKLE = {"
local tackleCount = 0
for _, item in ipairs(SortedKeys(tackle)) do
	local t = tackle[item]
	if t.kind and t.expansion and not t.skip then
		lines[#lines + 1] = ("\t[%d] = { expansion = %d, kind = %q }, -- %s"):format(item, t.expansion, t.kind, t.name or "?")
		tackleCount = tackleCount + 1
	end
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
lines[#lines + 1] = "-- [itemID] = { line = fishing skill line (356 = Fishing itself), rank = skill needed to use it }"
lines[#lines + 1] = "FFF.LURE_REQUIREMENTS = {"
for _, item in ipairs(SortedKeys(requirements)) do
	local r = requirements[item]
	lines[#lines + 1] = ("\t[%d] = { line = %d, rank = %d },"):format(item, r.line, r.rank)
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
local f = assert(io.open("XpieUI_FishingForFun/Data/Lures.lua", "wb"))
f:write(table.concat(lines, "\n"))
f:close()
print(("wrote XpieUI_FishingForFun/Data/Lures.lua: %d lure enchants, %d fishing gear items, %d tackle items"):format(lureCount, gearCount, tackleCount))

-- Zones -> expansion, through UiMap.ContentTuningID -> ContentTuning.ExpansionID.
local tuningExpansion = {}
for _, row in ipairs(ReadCSV("ContentTuning.csv")) do
	tuningExpansion[row.ID] = tonumber(row.ExpansionID)
end
local maps = {}
for _, row in ipairs(ReadCSV("UiMap.csv")) do
	maps[tonumber(row.ID)] = { parent = tonumber(row.ParentUiMapID), type = row.Type, tuning = row.ContentTuningID }
end
-- A zone without tuning takes its parent zone's. Continents don't count: the Eastern Kingdoms
-- map carries Midnight's tuning, which would make Stormwind a Midnight zone. Old capitals with no
-- tuning of their own (Stormwind, Ironforge, Darnassus...) sit right under Kalimdor or the
-- Eastern Kingdoms and use Classic Fishing.
local OLD_WORLD = { [12] = true, [13] = true }
local function Expansion(id)
	for _ = 1, 10 do
		local m = maps[id]
		if not m or m.type ~= ZONE_MAP_TYPE then
			return nil
		end
		local exp = tuningExpansion[m.tuning]
		if exp then
			return exp
		end
		if OLD_WORLD[m.parent] then
			return 0
		end
		id = m.parent
	end
end
local zones, zoneCount = {}, 0
for id, m in pairs(maps) do
	if m.type == ZONE_MAP_TYPE then
		local exp = Expansion(id)
		if exp then
			zones[id] = exp
			zoneCount = zoneCount + 1
		end
	end
end

local skillLines = {}
for _, row in ipairs(ReadCSV("SkillLine.csv")) do
	if tonumber(row.ParentSkillLineID) == FISHING and tonumber(row.CategoryID) == 9 then
		skillLines[tonumber(row.ParentTierIndex) - FISHING_TIER_OFFSET] = tonumber(row.ID)
	end
end

lines = {
	"-- Generated by tools/build-core-data.lua from the client tables. Don't edit by hand.",
	"local _, ns = ...",
	"local FFF = ns.FFF",
	"",
	"-- [expansionID] = the fishing skill line used in that expansion's zones",
	"FFF.FISHING_SKILL_LINES = {",
}
for _, exp in ipairs(SortedKeys(skillLines)) do
	lines[#lines + 1] = ("\t[%d] = %d,"):format(exp, skillLines[exp])
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
lines[#lines + 1] = "-- [zone uiMapID] = expansionID (UiMap.ContentTuningID -> ContentTuning.ExpansionID)"
lines[#lines + 1] = "FFF.ZONE_EXPANSION = {"
local row = {}
for _, id in ipairs(SortedKeys(zones)) do
	row[#row + 1] = ("[%d]=%d"):format(id, zones[id])
	if #row == 10 then
		lines[#lines + 1] = "\t" .. table.concat(row, ", ") .. ","
		row = {}
	end
end
if #row > 0 then
	lines[#lines + 1] = "\t" .. table.concat(row, ", ") .. ","
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
f = assert(io.open("XpieUI_FishingForFun/Data/Zones.lua", "wb"))
f:write(table.concat(lines, "\n"))
f:close()
print(("wrote XpieUI_FishingForFun/Data/Zones.lua: %d zones, %d fishing skill lines"):format(zoneCount, #SortedKeys(skillLines)))

-- Cooking recipes that may use fish, for the journal's Recipes collection:
--   FFF.COOKING_RECIPES[recipeSpellID] = { expansion = n, item = createdItemID, reagents = { itemID, ... } }
-- Every Cooking (185) recipe in SkillLineAbility, its expansion from SkillupSkillLineID (the Cooking child line,
-- ParentTierIndex 4 = Classic, like fishing) with at least one Meat/Fish reagent (Item ClassID 7,
-- Subclass 8; SpellReagents). The created item is the recipe's create-item effect (SpellEffect.Effect 24).
-- Which of them really use a fish is decided in game against the installed packs' fish.
local COOKING, SPELL_EFFECT_CREATE_ITEM = 185, "24"
local cookingLines = {}
for _, row in ipairs(ReadCSV("SkillLine.csv")) do
	if tonumber(row.ParentSkillLineID) == COOKING and tonumber(row.CategoryID) == 9 then
		cookingLines[tonumber(row.ID)] = tonumber(row.ParentTierIndex) - FISHING_TIER_OFFSET
	end
end
local meat = {}
for _, row in ipairs(ReadCSV("Item.csv", function(line)
	local class, sub = line:match("^%d+,(%d+),(%d+),")
	return class == "7" and sub == "8"
end)) do
	meat[tonumber(row.ID)] = true
end
local recipes = {}
for _, row in ipairs(ReadCSV("SkillLineAbility.csv")) do
	local expansion = tonumber(row.SkillLine) == COOKING and cookingLines[tonumber(row.SkillupSkillLineID)]
	if expansion then
		recipes[tonumber(row.Spell)] = { expansion = expansion, reagents = {} }
	end
end
for _, row in ipairs(ReadCSV("SpellReagents.csv")) do
	local recipe = recipes[tonumber(row.SpellID)]
	if recipe then
		for i = 0, 7 do
			local item = tonumber(row["Reagent_" .. i])
			if item and item > 0 then
				recipe.reagents[#recipe.reagents + 1] = item
				recipe.meat = recipe.meat or meat[item]
			end
		end
	end
end
for _, row in ipairs(ReadCSV("SpellEffect.csv", function(line)
	return line:find("," .. SPELL_EFFECT_CREATE_ITEM .. ",", 1, true) ~= nil
end)) do
	local recipe = recipes[tonumber(row.SpellID)]
	if recipe and row.Effect == SPELL_EFFECT_CREATE_ITEM and tonumber(row.EffectItemType) > 0 then
		recipe.item = recipe.item or tonumber(row.EffectItemType)
	end
end
local recipeNames = {}
for _, row in ipairs(ReadCSV("ItemSparse.csv", function(line)
	local id = tonumber(line:match("^(%d+),"))
	return id ~= nil
end)) do
	recipeNames[tonumber(row.ID)] = row.Display_lang
end

lines = {
	"-- Generated by tools/build-core-data.lua from the client tables. Don't edit by hand.",
	"local _, ns = ...",
	"local FFF = ns.FFF",
	"",
	"-- [recipeSpellID] = { expansion, item = created item, reagents }: cooking recipes with a meat or fish reagent",
	"FFF.COOKING_RECIPES = {",
}
local recipeCount = 0
for _, spell in ipairs(SortedKeys(recipes)) do
	local r = recipes[spell]
	local name = r.item and recipeNames[r.item]
	if r.meat and r.item and name and not name:find("[DNT", 1, true) and not name:find("[PH]", 1, true) then
		lines[#lines + 1] = ("\t[%d] = { expansion = %d, item = %d, reagents = { %s } }, -- %s"):format(
			spell, r.expansion, r.item, table.concat(r.reagents, ", "), name)
		recipeCount = recipeCount + 1
	end
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
f = assert(io.open("XpieUI_FishingForFun/Data/Recipes.lua", "wb"))
f:write(table.concat(lines, "\n"))
f:close()
print(("wrote XpieUI_FishingForFun/Data/Recipes.lua: %d cooking recipes with meat or fish"):format(recipeCount))
