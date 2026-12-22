-- The journal's Collection page: what you've collected, one expansion pack at a time.
--   Fish:      every fish of the pack as collection slots, waters down the left. Uncaught fish stay a
--              mystery ("???"), and search only finds fish you've caught.
--   Equipment: the pack's fishing poles, gear and lures (FFF.TACKLE), collected once seen in your
--              bags, bank or worn (db.tackle).
--   Recipes:   the pack's cooking recipes that use one of its fish (FFF.COOKING_RECIPES, filtered by the
--              installed packs' fish), collected once any of your characters knows them (db.recipes).
--              Known: C_SpellBook.IsSpellKnown(recipeSpellID), and C_TradeSkillUI.GetRecipeInfo(id).learned
--              while the Cooking window has its recipes loaded (TRADE_SKILL_LIST_UPDATE, NEW_RECIPE_LEARNED).
--
-- Layout copies the native Fishing "Journal" page (ProfessionsCraftingPageTemplate,
-- Blizzard_Professions 12.1.7): the left column at (5, -72), 274 wide, and the skill bar at (280, -40),
-- showing the chosen pack's skill line. The expansion dropdown sits left of the bar, the Fish /
-- Equipment / Recipes buttons right of it.
-- The pieces are XpieUI: Core's: CollectionGrid (the list column with its search box and filter, and
-- the Toy Box slot grid), RankBar (Blizzard's profession skill bar), ProfessionTab (our tab on the
-- Fishing window). Their files say which Blizzard art they use.
--
-- Uncollected items of all three kinds are a faded question mark with no name, unless
-- Settings > Fishing Journal > "Reveal all uncollected items" (settings.journal.reveal) is on. Search
-- only finds what you can see. settings.journal.page picks the page the Fishing window opens to
-- ("journal": Blizzard's, the default; "collection": ours).
--
-- Where it lives: a tab of its own on the game's Fishing window (ProfessionsFrame), next to
-- Blizzard's "Journal" tab.
--
-- Other Blizzard pieces (checked against the 12.1.7 UI source, Gethe/wow-ui-source):
--   WowStyle1DropdownTemplate (DropdownButton) with SetupMenu, rootDescription:CreateRadio /
--   CreateCheckbox.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local Map = XpieUI:Lib("Map", 1)
local Professions = XpieUI:Lib("Professions", 1)
local L = ns.L
local Notify = XpieUI:Lib("Notify", 1) -- messages shown like the game's own
local Format = XpieUI:Lib("Format", 1)
local ItemCache = XpieUI:Lib("ItemCache", 1)
local CollectionGrid = XpieUI:Lib("CollectionGrid", 1)
local RankBar = XpieUI:Lib("RankBar", 1)
local ProfessionTab = XpieUI:Lib("ProfessionTab", 1)
local GuideCard = XpieUI:Lib("GuideCard", 1)

local FISHING_SKILL_LINE = 356
local QUESTION_MARK_ICON = 134400 -- INV_Misc_QuestionMark
local LIST_WIDTH = 274
-- Three columns fill the grid: the page is the native Journal width (942), the grid area 626 wide
-- inside its inset and scroll bar, so (626 - 2 * 4) / 3 = 206.
local GRID_COLUMNS = 3
local CELL_WIDTH, CELL_HEIGHT = 206, 50
local CELL_SPACING = 4
local ICON_SIZE = 40
local DROPDOWN_PADDING = 40 -- the dropdown's text inset and arrow
-- The skill bar: the native page's spot (crafting.xml RankBar, TOPLEFT 280, -40; 18 tall).
local RANK_BAR_X, RANK_BAR_Y = 280, -40
-- The expansion dropdown fills the space between the window's round portrait and the skill bar, the
-- same gap on both sides: its right edge DROPDOWN_GAP left of the bar, its top-left corner
-- DROPDOWN_GAP from the portrait's ring. Portrait (SharedUIPanelTemplates.xml, PortraitContainer):
-- 62 square at TOPLEFT -5, 7, so centered at 26, -24 with radius 31. 2 below the bar's middle.
local DROPDOWN_GAP, DROPDOWN_DROP = 12, 2
local PORTRAIT_X, PORTRAIT_Y, PORTRAIT_RADIUS = 26, -24, 31
-- Category buttons sit where the native Journal page has its fishing tool slot
-- (crafting.xml: ProfessionsGearSlotTemplate item buttons, 37 square, TOPRIGHT -26, -31, 5 apart).
local CATEGORY_SIZE, CATEGORY_RIGHT, CATEGORY_TOP, CATEGORY_GAP = 37, -26, -31, 5
local CARD_WIDTH = 320
local MYSTERY = "???"

local CATEGORIES = {
	{ id = "fish", name = L["Fish"], iconItem = 6291 }, -- Raw Brilliant Smallfish
	{ id = "tackle", name = L["Equipment"], icon = "Interface\\Icons\\INV_Fishingpole_02" },
	{ id = "recipes", name = L["Recipes"], icon = "Interface\\Icons\\INV_Misc_Food_15" },
	-- Ranks, titles and Legendary trophies (Trophies.lua, docs/Trophies-Page-Handoff.md).
	{ id = "trophies", name = L["Trophies"], icon = 311945 },
}
local TACKLE_KINDS = {
	{ id = "all", name = L["All equipment"] },
	{ id = "pole", name = L["Fishing poles"] },
	{ id = "gear", name = L["Fishing gear"] },
	{ id = "lure", name = L["Lures"] },
}

-- pack: packId (nil = the first installed); group: water mapID / tackle kind / "all".
local state = { pack = nil, category = "fish", group = "all", showCaught = true, showMissing = true, search = "", card = nil }

---------------------------------------------------------------------------
-- Data (plain Lua; tests read these)
---------------------------------------------------------------------------

-- Uncollected items show their icon and name only with "Reveal all uncollected items" on.
local function Revealed()
	return FFF.db.settings.journal.reveal == true
end

-- The name, or nil while the server sends it (core.ITEMS_LOADED follows).
local function ItemName(itemID)
	return ItemCache:Name(itemID)
end

local function IsCaught(itemID)
	local entry = FFF.db.collection[itemID]
	return entry ~= nil and entry.count > 0
end

local function ByName(a, b)
	local na, nb = ItemName(a.item) or "", ItemName(b.item) or ""
	if na ~= nb then
		return na < nb
	end
	return a.item < b.item
end

-- The zones a fish lives in: its pack's zones plus zones you've caught it in.
local function FishZones(itemID)
	local zones = {}
	local fish = FFF.fish[itemID]
	for mapID in pairs(fish and fish.zones or {}) do
		zones[mapID] = true
	end
	for mapID in pairs(FFF.db.learned.zones[itemID] or {}) do
		zones[Map.GetZoneMapID(mapID)] = true
	end
	return zones
end

-- The installed packs for the expansion dropdown: { id, name, skillLine }, in pack order.
function FFF:GetCollectionPacks()
	local packs = {}
	for _, packId in ipairs(self.packOrder) do
		local pack = self.packs[packId]
		local first = pack.expansions[1]
		packs[#packs + 1] = { id = packId, name = pack.name, skillLine = Professions.SkillLine(Professions.FISHING, first) }
	end
	return packs
end

local function CurrentPack()
	if state.pack and FFF.packs[state.pack] then
		return state.pack
	end
	return FFF.packOrder[1]
end

-- A pack's fish (no junk). Caught fish no pack knows yet are only in the Log's chat line and the export.
local function PackFish(packId)
	local list = {}
	for itemID, fish in pairs(FFF.fish) do
		if fish.packId == packId and not fish.junk then
			list[#list + 1] = itemID
		end
	end
	return list
end

-- The Waters list: { id = "all" | mapID, name, caught, total }, "All waters" first, then by name.
function FFF:GetCollectionWaters(packId)
	local all = { id = "all", name = L["All waters"], caught = 0, total = 0 }
	local byZone, waters = {}, {}
	for _, itemID in ipairs(PackFish(packId)) do
		local caught = IsCaught(itemID)
		all.total = all.total + 1
		all.caught = all.caught + (caught and 1 or 0)
		for mapID in pairs(FishZones(itemID)) do
			local water = byZone[mapID]
			if not water then
				water = { id = mapID, name = Map.GetMapName(mapID) or ("map %d"):format(mapID), caught = 0, total = 0 }
				byZone[mapID] = water
				waters[#waters + 1] = water
			end
			water.total = water.total + 1
			water.caught = water.caught + (caught and 1 or 0)
		end
	end
	table.sort(waters, function(a, b)
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.id < b.id
	end)
	table.insert(waters, 1, all)
	return waters
end

-- The fish grid: { item, caught } for the pack, water and filters, by name.
-- Search matches caught fish only, so it never gives away a fish you haven't found.
function FFF:GetCollectionItems(packId, water, showCaught, showMissing, search)
	search = search and search ~= "" and search:lower() or nil
	local items = {}
	for _, itemID in ipairs(PackFish(packId)) do
		local caught = IsCaught(itemID)
		local keep = (caught and showCaught) or (not caught and showMissing)
		if keep and water and water ~= "all" then
			keep = FishZones(itemID)[water] == true
		end
		if keep and search then
			local name = (caught or Revealed()) and ItemName(itemID)
			keep = name and name:lower():find(search, 1, true) ~= nil or false
		end
		if keep then
			items[#items + 1] = { item = itemID, caught = caught }
		end
	end
	table.sort(items, ByName)
	return items
end

-- A pack's tackle: FFF.TACKLE items of the pack's expansions.
local function PackTackle(packId)
	local expansions = {}
	for _, e in ipairs(FFF.packs[packId] and FFF.packs[packId].expansions or {}) do
		expansions[e] = true
	end
	local list = {}
	for itemID, t in pairs(FFF.TACKLE or {}) do
		if expansions[t.expansion] then
			list[#list + 1] = itemID
		end
	end
	return list
end

local function HasTackle(itemID)
	return FFF.db.tackle[itemID] ~= nil
end

-- The Equipment list: { id = "all" | kind, name, caught, total }.
function FFF:GetTackleGroups(packId)
	local groups, byKind = {}, {}
	for _, kind in ipairs(TACKLE_KINDS) do
		local group = { id = kind.id, name = kind.name, caught = 0, total = 0 }
		groups[#groups + 1] = group
		byKind[kind.id] = group
	end
	for _, itemID in ipairs(PackTackle(packId)) do
		local have = HasTackle(itemID) and 1 or 0
		for _, group in ipairs({ byKind.all, byKind[FFF.TACKLE[itemID].kind] }) do
			group.total = group.total + 1
			group.caught = group.caught + have
		end
	end
	return groups
end

-- The Equipment grid: { item, caught } (caught = collected).
function FFF:GetTackleItems(packId, kind, showCollected, showMissing, search)
	search = search and search ~= "" and search:lower() or nil
	local items = {}
	for _, itemID in ipairs(PackTackle(packId)) do
		local have = HasTackle(itemID)
		local keep = (have and showCollected) or (not have and showMissing)
		if keep and kind and kind ~= "all" then
			keep = FFF.TACKLE[itemID].kind == kind
		end
		if keep and search then
			local name = (have or Revealed()) and ItemName(itemID)
			keep = name and name:lower():find(search, 1, true) ~= nil or false
		end
		if keep then
			items[#items + 1] = { item = itemID, caught = have, tackle = true }
		end
	end
	table.sort(items, ByName)
	return items
end

-- Tackle counts as collected once it's in your bags (or bank, as the game last saw it) or worn.
function FFF:ScanTackle()
	if not (self.db and self.TACKLE) then
		return
	end
	local worn = {}
	for slot = 1, 30 do
		local item = GetInventoryItemID("player", slot)
		if item then
			worn[item] = true
		end
	end
	local found = false
	for itemID in pairs(self.TACKLE) do
		if not self.db.tackle[itemID] and (worn[itemID] or C_Item.GetItemCount(itemID, true) > 0) then
			self.db.tackle[itemID] = time()
			found = true
		end
	end
	if found then
		self:Fire("TACKLE_CHANGED")
	end
end

-- Tooltip lines for a fish you haven't caught (a caught fish shows its own item tooltip). No "click" hint:
-- slots open their card on click without saying so (immersion).
function FFF:GetMysteryTooltip(itemID, kind)
	if kind == "tackle" or kind == "recipe" then
		return { kind == "tackle" and L["Not collected yet"] or L["Not known yet"] }
	end
	local lines = { L["Not caught yet"] }
	local zones = 0
	for _ in pairs(FishZones(itemID)) do
		zones = zones + 1
	end
	if zones == 1 then
		lines[#lines + 1] = L["Lives in 1 water."]
	elseif zones > 1 then
		lines[#lines + 1] = L["Lives in %d waters."]:format(zones)
	end
	return lines
end

local KIND_NAMES = { pole = L["Fishing pole"], gear = L["Fishing gear"], lure = L["Lure"] }

-- The fish a recipe uses (pack fish, no junk).
local function RecipeFish(recipe)
	local list = {}
	for _, item in ipairs(recipe.reagents) do
		local fish = FFF.fish[item]
		if fish and not fish.junk then
			list[#list + 1] = item
		end
	end
	return list
end

FFF.RecipeFish = RecipeFish

-- A pack's recipes: { spell, item } for the pack's expansions that use one of the installed fish.
local function PackRecipes(packId)
	local expansions = {}
	for _, e in ipairs(FFF.packs[packId] and FFF.packs[packId].expansions or {}) do
		expansions[e] = true
	end
	local list = {}
	for spell, recipe in pairs(FFF.COOKING_RECIPES or {}) do
		if expansions[recipe.expansion] and #RecipeFish(recipe) > 0 then
			list[#list + 1] = spell
		end
	end
	return list
end

local function KnowsRecipe(spell)
	return FFF.db.recipes[spell] ~= nil
end

-- Records recipes you know. Returns true if any is new.
function FFF:ScanRecipes()
	if not (self.db and self.COOKING_RECIPES) then
		return false
	end
	local found = false
	for spell, recipe in pairs(self.COOKING_RECIPES) do
		if not self.db.recipes[spell] and #RecipeFish(recipe) > 0 then
			local info = C_TradeSkillUI.GetRecipeInfo(spell)
			if C_SpellBook.IsSpellKnown(spell) or (info and info.learned) then
				self.db.recipes[spell] = time()
				found = true
			end
		end
	end
	if found then
		self:Fire("TACKLE_CHANGED")
	end
	return found
end

local ExpansionName = Map.ExpansionName

-- The Recipes list: "All recipes", then one per expansion of the pack.
function FFF:GetRecipeGroups(packId)
	local all = { id = "all", name = L["All recipes"], caught = 0, total = 0 }
	local groups, byExpansion = { all }, {}
	for _, e in ipairs(self.packs[packId] and self.packs[packId].expansions or {}) do
		local group = { id = e, name = ExpansionName(e), caught = 0, total = 0 }
		groups[#groups + 1] = group
		byExpansion[e] = group
	end
	for _, spell in ipairs(PackRecipes(packId)) do
		local known = KnowsRecipe(spell) and 1 or 0
		for _, group in ipairs({ all, byExpansion[self.COOKING_RECIPES[spell].expansion] }) do
			group.total = group.total + 1
			group.caught = group.caught + known
		end
	end
	return groups
end

-- The Recipes grid: { item = created item, recipe = spell, caught = known }.
function FFF:GetRecipeItems(packId, expansion, showKnown, showMissing, search)
	search = search and search ~= "" and search:lower() or nil
	local items = {}
	for _, spell in ipairs(PackRecipes(packId)) do
		local recipe = self.COOKING_RECIPES[spell]
		local known = KnowsRecipe(spell)
		local keep = (known and showKnown) or (not known and showMissing)
		if keep and expansion and expansion ~= "all" then
			keep = recipe.expansion == expansion
		end
		if keep and search then
			local name = (known or Revealed()) and ItemName(recipe.item)
			keep = name and name:lower():find(search, 1, true) ~= nil or false
		end
		if keep then
			items[#items + 1] = { item = recipe.item, recipe = spell, caught = known }
		end
	end
	table.sort(items, ByName)
	return items
end

-- The card, a page for XpieUI: Core's GuideCard: { title, icon, caught, status, background, sections }
-- (sections as GetJournalDetail's). Fish and tackle are on the fishing parchment, recipes on the
-- cooking one (Blizzard's profession quest backgrounds). recipe: the recipe spell, for a Recipes card.
local FISHING_PAGE, COOKING_PAGE = "questbg-fishing", "questbg-cooking"

function FFF:GetCollectionCard(itemID, recipe)
	if recipe then
		local known = self.db.recipes[recipe]
		local uses = {}
		for _, fish in ipairs(RecipeFish(self.COOKING_RECIPES[recipe])) do
			-- A fish you haven't caught stays a mystery here too.
			uses[#uses + 1] = IsCaught(fish) and (ItemName(fish) or "") or MYSTERY
		end
		local shown = known or Revealed()
		return {
			title = shown and (ItemName(itemID) or ("item:%d"):format(itemID)) or MYSTERY,
			icon = shown and C_Item.GetItemIconByID(itemID) or QUESTION_MARK_ICON,
			caught = known ~= nil,
			status = known and L["Known since %s"]:format(Format.Date(known))
				or L["Not known yet. It counts once one of your characters learns it."],
			background = COOKING_PAGE,
			sections = {
				{ lines = { L["Cooking, %s"]:format(ExpansionName(self.COOKING_RECIPES[recipe].expansion)) } },
				{ heading = L["Uses"], lines = uses },
			},
		}
	end
	local tackle = self.TACKLE and self.TACKLE[itemID]
	if tackle then
		local have = self.db.tackle[itemID]
		local lines = { KIND_NAMES[tackle.kind] }
		local gear = self.FISHING_GEAR[itemID]
		if gear then
			lines[#lines + 1] = L["Fishing +%d while equipped"]:format(gear.skill)
		end
		for _, enchant in pairs(self.LURE_ENCHANTS) do
			for _, lureItem in ipairs(enchant.items) do
				if lureItem == itemID then
					lines[#lines + 1] = L["Fishing +%d on your pole"]:format(enchant.skill)
				end
			end
		end
		local req = self.LURE_REQUIREMENTS[itemID]
		if req and req.rank > 0 then
			lines[#lines + 1] = L["Needs %d fishing skill"]:format(req.rank)
		end
		local shown = have or Revealed()
		return {
			title = shown and (ItemName(itemID) or ("item:%d"):format(itemID)) or MYSTERY,
			icon = shown and C_Item.GetItemIconByID(itemID) or QUESTION_MARK_ICON,
			caught = have ~= nil,
			status = have and L["Collected %s"]:format(Format.Date(have))
				or L["Not collected yet. It counts once it's in your bags, worn, or in your bank."],
			background = FISHING_PAGE,
			sections = shown and { { lines = lines } } or {}, -- its bonus would give it away
		}
	end
	local caught = IsCaught(itemID)
	local sections = self:GetJournalDetail(itemID)
	if not caught then
		-- GetJournalDetail starts with "Not caught yet"; the status line says it.
		table.remove(sections[1].lines, 1)
		if #sections[1].lines == 0 and not sections[1].heading then
			table.remove(sections, 1)
		end
	end
	return {
		title = (caught or Revealed()) and (ItemName(itemID) or ("item:%d"):format(itemID)) or MYSTERY,
		icon = (caught or Revealed()) and C_Item.GetItemIconByID(itemID) or QUESTION_MARK_ICON,
		caught = caught,
		status = not caught and L["Not caught yet. Land one to turn this card over."] or nil,
		background = FISHING_PAGE,
		sections = sections,
	}
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

local page, card, groupList, grid, rankBar, expansionDropdown, trophiesView
local categoryButtons = {}
-- Where the page lives: a tab on the Fishing window (XpieUI: Core's ProfessionTab).
local journalTab

-- A pack's skill line on a journal page's skill bar.
function FFF.ShowPackSkill(bar, packId)
	local skillLine
	for _, p in ipairs(FFF:GetCollectionPacks()) do
		if p.id == packId then
			skillLine = p.skillLine
		end
	end
	bar:ShowSkillLine(skillLine)
end

local function UpdateRankBar()
	FFF.ShowPackSkill(rankBar, CurrentPack())
end

-- What a grid slot shows, added to the item ({ item, caught, tackle, recipe }).
local function SlotData(data)
	local itemID = data.item
	-- Only a caught fish has a second line (its best weight); tackle and recipes aren't secrets.
	-- It's in the color of your best specimen tier for that fish (Common white .. Legendary orange);
	-- the plain color until you've caught one with a tier (Phase 3).
	local sub
	if data.caught and not (data.tackle or data.recipe) then
		local record = FFF.db.records[itemID]
		local entry = FFF.db.collection[itemID]
		sub = record and record.best and L["Best %s"]:format(FFF.FormatWeight(record.best.w))
			or L["Caught %d"]:format(entry.count)
		if record and record.tier then
			sub = FFF.ColorByTier(record.tier, sub)
		end
	end
	data.icon = C_Item.GetItemIconByID(itemID)
	data.name = ItemName(itemID)
	data.sub = sub
	data.collected = data.caught == true
	data.revealed = Revealed()
	data.selected = state.card == itemID
	return data
end

-- Right to left from the tool slot's spot: the last shown category takes it exactly.
local function LayOutCategoryButtons()
	local right
	for i = #categoryButtons, 1, -1 do
		local button = categoryButtons[i]
		local shown = button.categoryID ~= "trophies" or FFF:TrophiesEnabled()
		button:SetShown(shown)
		if shown then
			button:ClearAllPoints()
			if right then
				button:SetPoint("RIGHT", right, "LEFT", -CATEGORY_GAP, 0)
			else
				button:SetPoint("TOPRIGHT", CATEGORY_RIGHT, CATEGORY_TOP)
			end
			right = button
		end
	end
end

local function Refresh()
	if not (page and page:IsShown()) then
		return
	end
	-- Trophies keeps the dropdown and skill bar (each expansion has its own trophies); its two insets take
	-- the waters list's and the grid's places.
	-- The system off: no Trophies button, the others back where they were.
	if state.category == "trophies" and not FFF:TrophiesEnabled() then
		state.category = "fish"
	end
	LayOutCategoryButtons()
	local trophies = state.category == "trophies"
	groupList.frame:SetShown(not trophies)
	grid.frame:SetShown(not trophies)
	trophiesView:SetShown(trophies)
	for _, button in ipairs(categoryButtons) do
		local selected = button.categoryID == state.category
		button:SetChecked(selected)
		button.Icon:SetDesaturated(not selected)
		button.Icon:SetAlpha(selected and 1 or 0.6)
	end
	local packId = CurrentPack()
	UpdateRankBar()
	if expansionDropdown.GenerateMenu then
		expansionDropdown:GenerateMenu()
	end
	if trophies then
		trophiesView:Refresh(packId)
		return
	end

	local groups, items = {}, {}
	if packId and state.category == "fish" then
		groups = FFF:GetCollectionWaters(packId)
	elseif packId and state.category == "tackle" then
		groups = FFF:GetTackleGroups(packId)
	elseif packId and state.category == "recipes" then
		groups = FFF:GetRecipeGroups(packId)
	end
	local found = false
	for _, group in ipairs(groups) do
		found = found or group.id == state.group
	end
	if not found then
		state.group = "all"
	end
	if packId and state.category == "fish" then
		items = FFF:GetCollectionItems(packId, state.group, state.showCaught, state.showMissing, state.search)
	elseif packId and state.category == "tackle" then
		items = FFF:GetTackleItems(packId, state.group, state.showCaught, state.showMissing, state.search)
	elseif packId and state.category == "recipes" then
		items = FFF:GetRecipeItems(packId, state.group, state.showCaught, state.showMissing, state.search)
	end
	for _, data in ipairs(items) do
		SlotData(data)
	end
	groupList:SetGroups(groups)
	grid:SetItems(items)
end
FFF.RefreshJournal = Refresh

local ShowCard -- defined with the card, below

-- A slot's tooltip (fish, tackle or recipe: data as SlotData's), set but not shown, so a caller can add lines
-- (the Atlas's fish row adds its zone line).
function FFF:SetCollectionTooltip(owner, data)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if data.caught or Revealed() then
		GameTooltip:SetItemByID(data.item)
		if data.tackle and not data.caught then
			GameTooltip:AddLine(L["Not collected yet"], 1, 0.82, 0)
		elseif data.recipe and not data.caught then
			GameTooltip:AddLine(L["Not known yet"], 1, 0.82, 0)
		elseif not data.caught then
			GameTooltip:AddLine(L["Not caught yet"], 1, 0.82, 0)
		end
	else
		local lines = FFF:GetMysteryTooltip(data.item, data.tackle and "tackle" or data.recipe and "recipe" or "fish")
		GameTooltip:SetText(lines[1], 1, 1, 1)
		for i = 2, #lines do
			GameTooltip:AddLine(lines[i], 1, 1, 1)
		end
	end
end

local function SlotOnEnter(cell, data)
	FFF:SetCollectionTooltip(cell, data)
	GameTooltip:Show()
end

local function FilterMenu(_, rootDescription)
	local tackle, recipes = state.category == "tackle", state.category == "recipes"
	rootDescription:CreateCheckbox(recipes and L["Known"] or tackle and L["Collected"] or L["Caught"], function() return state.showCaught end, function()
		state.showCaught = not state.showCaught
		Refresh()
	end)
	rootDescription:CreateCheckbox(recipes and L["Not known yet"] or tackle and L["Not collected yet"] or L["Not caught yet"], function() return state.showMissing end, function()
		state.showMissing = not state.showMissing
		Refresh()
	end)
end

function FFF:SetCollectionPack(packId)
	state.pack, state.group = packId, "all"
	Refresh()
end

function FFF:SetCollectionCategory(categoryID)
	state.category, state.group = categoryID, "all"
	if card then
		card:Hide()
	end
	Refresh()
end

-- A fixed width: from its right edge (DROPDOWN_GAP left of the skill bar) out to where its top-left
-- corner is DROPDOWN_GAP from the portrait ring. Never narrower than the longest expansion name.
function FFF.ExpansionDropdownWidth(dropdown)
	local right = RANK_BAR_X - DROPDOWN_GAP
	local height = dropdown:GetHeight() or 0
	local top = RANK_BAR_Y - 9 - DROPDOWN_DROP + height / 2 -- bar middle, lowered, then up half its height
	local reach = PORTRAIT_RADIUS + DROPDOWN_GAP
	local dy = top - PORTRAIT_Y
	local left = PORTRAIT_X + math.sqrt(math.max(0, reach * reach - dy * dy))
	return math.max(math.floor(right - left), FFF.LongestExpansionNameWidth(dropdown))
end

-- Wide enough for the longest expansion name (and pack name) in the dropdown's own font.
function FFF.LongestExpansionNameWidth(dropdown)
	local measure = dropdown:CreateFontString(nil, "OVERLAY")
	local text = dropdown.Text
	measure:SetFontObject(text and text.GetFontObject and text:GetFontObject() or "GameFontHighlight")
	local widest = 0
	local names = {}
	for e = 0, 20 do
		names[#names + 1] = _G["EXPANSION_NAME" .. e]
	end
	for _, pack in ipairs(FFF:GetCollectionPacks()) do
		names[#names + 1] = pack.name
	end
	for _, name in ipairs(names) do
		measure:SetText(name)
		widest = math.max(widest, measure:GetUnboundedStringWidth() or 0)
	end
	measure:Hide()
	return math.ceil(widest) + DROPDOWN_PADDING
end

-- A journal page's top row, as the native Journal page's: the skill bar at its spot and the expansion dropdown
-- left of it. getPack() is the page's pack, setPack(id) picks one. Returns the bar and the dropdown.
function FFF.CreateJournalTopRow(parent, getPack, setPack)
	local bar = RankBar:Create(parent)
	bar:SetPoint("TOPLEFT", RANK_BAR_X, RANK_BAR_Y)
	local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	dropdown:SetPoint("RIGHT", bar, "LEFT", -DROPDOWN_GAP, -DROPDOWN_DROP)
	dropdown:SetWidth(FFF.ExpansionDropdownWidth(dropdown))
	dropdown:SetupMenu(function(_, rootDescription)
		for _, pack in ipairs(FFF:GetCollectionPacks()) do
			rootDescription:CreateRadio(pack.name, function(id) return id == getPack() end, setPack, pack.id)
		end
	end)
	return bar, dropdown
end

local function CreateCategoryButton(parent, category)
	local button = CreateFrame("CheckButton", nil, parent)
	button:SetSize(CATEGORY_SIZE, CATEGORY_SIZE)
	button.categoryID = category.id
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	button.Icon:SetAllPoints()
	button.Icon:SetTexture(category.iconItem and C_Item.GetItemIconByID(category.iconItem) or category.icon)
	button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnClick", function(self)
		FFF:SetCollectionCategory(self.categoryID)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(category.name, 1, 1, 1)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	return button
end

-- The page fills its host (setAllPoints), laid out like the native Journal page.
local function CreatePage(parent)
	page = CreateFrame("Frame", "XpieFFF_CollectionPage", parent)
	page:SetAllPoints(parent)
	page:Hide()

	rankBar, expansionDropdown = FFF.CreateJournalTopRow(page, CurrentPack, function(id) FFF:SetCollectionPack(id) end)

	for i = 1, #CATEGORIES do
		categoryButtons[i] = CreateCategoryButton(page, CATEGORIES[i])
	end
	LayOutCategoryButtons()

	-- Left column, as the native recipe list.
	groupList = CollectionGrid:CreateList(page, {
		width = LIST_WIDTH,
		selected = function() return state.group end,
		onSelect = function(id)
			state.group = id
			Refresh()
		end,
		onSearch = function(text)
			state.search = text
			Refresh()
		end,
		filterMenu = FilterMenu,
		filterIsDefault = function() return state.showCaught and state.showMissing end,
		filterReset = function()
			state.showCaught, state.showMissing = true, true
			Refresh()
		end,
	})
	groupList.frame:SetPoint("TOPLEFT", 5, -72)
	groupList.frame:SetPoint("BOTTOMLEFT", 5, 5)

	-- The collection itself.
	grid = CollectionGrid:CreateGrid(page, {
		columns = GRID_COLUMNS, cellWidth = CELL_WIDTH, cellHeight = CELL_HEIGHT, spacing = CELL_SPACING, iconSize = ICON_SIZE,
		onEnter = SlotOnEnter,
		onClick = function(_, data)
			ShowCard(data.item, data.recipe)
		end,
	})
	grid.frame:SetPoint("TOPLEFT", groupList.frame, "TOPRIGHT", 2, 0)
	grid.frame:SetPoint("BOTTOMRIGHT", -5, 5)

	trophiesView = FFF.CreateTrophiesView(page)

	-- The first time the page shows, the window gets its size only after OnShow. The list and grid lay
	-- themselves out again once they have one; the page also refreshes once more next frame.
	page:SetScript("OnShow", function()
		FFF:ScanTackle()
		FFF:ScanRecipes()
		-- The pack of the zone you're in, as the Atlas picks it (a fish's card, opened after, picks its own).
		local here = FFF:GetPlayerZone()
		local herePack = here and FFF:GetZonePack(here)
		if herePack and herePack ~= state.pack then
			state.pack, state.group = herePack, "all"
		end
		Refresh()
		C_Timer.After(0, Refresh)
	end)
	page:SetScript("OnHide", function()
		if card then
			card:Hide()
		end
	end)
	return page
end

---------------------------------------------------------------------------
-- Card
---------------------------------------------------------------------------

-- A field-guide page (XpieUI: Core's GuideCard) beside the Fishing window.
local function CreateCard()
	card = GuideCard:Create("XpieFFF_FishCard", CARD_WIDTH)
	card:HookScript("OnHide", function()
		state.card = nil
		Refresh()
	end)
end

-- The window the page is in: the Fishing window.
local function HostFrame()
	return (journalTab and journalTab.frame) or page
end

function ShowCard(itemID, recipe)
	if not card then
		CreateCard()
	end
	state.card = itemID
	card:SetPage(FFF:GetCollectionCard(itemID, recipe))
	card:Place(HostFrame())
	Refresh()
end
FFF.ShowFishCard = ShowCard

---------------------------------------------------------------------------
-- Host: a tab on the Fishing window
---------------------------------------------------------------------------

-- The page the Fishing window opens to: "journal" (Blizzard's), "collection" or "atlas" (AtlasPage.lua).
local function DefaultPage()
	local value = FFF.db.settings.journal.page
	return (value == "collection" or value == "atlas") and value or "journal"
end

local function EnsureHost()
	if journalTab then
		return
	end
	journalTab = ProfessionTab:New({
		profession = FISHING_SKILL_LINE,
		name = L["Collection"],
		createPage = CreatePage,
		opensTo = function() return DefaultPage() == "collection" and "ours" or "native" end,
	})
end

function FFF:IsJournalShown()
	return page ~= nil and page:IsVisible() == true
end

function FFF:ShowJournal(itemID)
	EnsureHost()
	-- Without a fish to show, the Fishing window opens to the page Settings picks.
	local opened
	if not itemID and DefaultPage() == "atlas" and FFF.ShowAtlas then
		opened = FFF:ShowAtlas()
	elseif not itemID and DefaultPage() == "journal" then
		opened = journalTab:OpenNative()
	else
		opened = journalTab:Open()
	end
	if not opened then
		Notify.Alert(L["You can't open Fishing right now."])
	end
	if itemID then
		local fish = FFF.fish[itemID]
		if fish and not (FFF.TACKLE and FFF.TACKLE[itemID]) then
			state.category, state.group = "fish", "all"
			state.pack = fish.packId or state.pack
		end
		ShowCard(itemID)
	end
end

function FFF:HideJournal()
	if journalTab then
		journalTab:Close()
	end
end

function FFF:ToggleJournal()
	if self:IsJournalShown() then
		self:HideJournal()
	else
		self:ShowJournal()
	end
end

-- The tab goes on the Fishing window as soon as its code is loaded (now, or when it loads).
FFF:On("DB_READY", EnsureHost)

-- New catches and item names arriving from the server refresh an open page. Opening it requests
-- many names at once, so refreshes wait a moment and run once per burst.
local refreshQueued = false
local function QueueRefresh()
	if refreshQueued or not (page and page:IsShown()) then
		return
	end
	refreshQueued = true
	C_Timer.After(0.2, function()
		refreshQueued = false
		Refresh()
	end)
end
FFF:On("CATCH", QueueRefresh)
FFF:On("core.ITEMS_LOADED", QueueRefresh) -- XpieUI: Core's ItemCache, batched
FFF:On("TACKLE_CHANGED", QueueRefresh)
FFF:On("ANGLER_UPDATED", QueueRefresh) -- Ranks.lua: after every fish (XP, a rank, a title, a trophy)
FFF:On("TROPHIES_TOGGLED", QueueRefresh) -- Settings: the Trophies button comes and goes

-- Tackle you have: scanned when bags or worn gear change, at login, and when the bank opens.
local function ScanTackle()
	FFF:ScanTackle()
end
FFF:On("BAGS_CHANGED", ScanTackle)
FFF:On("EQUIPMENT_CHANGED", ScanTackle)
-- Item names for every page, asked for once per session soon after login, so the pages have them
-- before they're first opened. On a fresh client start the names aren't cached: without this the
-- Equipment and Recipes pages visibly redrew a moment after you first switched to them (seen in
-- game 2026-12-21). Asked in small batches so login isn't one big burst; a /reload finds them cached.
local PRELOAD_BATCH, PRELOAD_DELAY = 40, 0.1
local preloaded = false
function FFF:GetCollectionItemIDs()
	local ids, seen = {}, {}
	local function Add(itemID)
		if itemID and not seen[itemID] then
			seen[itemID] = true
			ids[#ids + 1] = itemID
		end
	end
	for _, pack in ipairs(self:GetCollectionPacks()) do
		for _, itemID in ipairs(PackFish(pack.id)) do Add(itemID) end
		for _, itemID in ipairs(PackTackle(pack.id)) do Add(itemID) end
		for _, spell in ipairs(PackRecipes(pack.id)) do
			local recipe = self.COOKING_RECIPES[spell]
			Add(recipe.item)
			for _, fish in ipairs(RecipeFish(recipe)) do Add(fish) end -- named on the recipe cards
		end
	end
	return ids
end

local function PreloadItemNames()
	if preloaded then
		return
	end
	preloaded = true
	local ids, i = FFF:GetCollectionItemIDs(), 1
	local function Batch()
		local last = math.min(#ids, i + PRELOAD_BATCH - 1)
		for n = i, last do
			ItemCache:Name(ids[n]) -- asks the server when it isn't cached
		end
		i = last + 1
		if i <= #ids then
			C_Timer.After(PRELOAD_DELAY, Batch)
		end
	end
	Batch()
end

FFF:On("ENTERING_WORLD", function()
	FFF:ScanTackle()
	FFF:ScanRecipes()
	PreloadItemNames()
end)
function FFF:BANKFRAME_OPENED()
	self:ScanTackle()
end
FFF:RegisterEvent("BANKFRAME_OPENED")

-- Recipes you know: when one is learned, and when the Cooking window lists its recipes (a burst of
-- updates while crafting, so once per burst).
local recipeScanQueued = false
function FFF:TRADE_SKILL_LIST_UPDATE()
	if recipeScanQueued then
		return
	end
	recipeScanQueued = true
	C_Timer.After(1, function()
		recipeScanQueued = false
		FFF:ScanRecipes()
	end)
end
FFF:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
function FFF:NEW_RECIPE_LEARNED(recipeID)
	local recipe = self.db and self.COOKING_RECIPES and self.COOKING_RECIPES[recipeID]
	if recipe and not self.db.recipes[recipeID] and #self.RecipeFish(recipe) > 0 then
		self.db.recipes[recipeID] = time()
		self:Fire("TACKLE_CHANGED")
	end
end
FFF:RegisterEvent("NEW_RECIPE_LEARNED")
