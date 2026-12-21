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
-- Blizzard_Professions 12.1.7): the left column at (5, -72), 274 wide, with the search box and filter
-- inside its top (ProfessionsRecipeListTemplate: Professions-background-summarylist in an inset); the
-- skill bar at (280, -40) is Blizzard's own ProfessionsRankBarTemplate, fed the chosen pack's
-- skill line with C_TradeSkillUI.GetProfessionInfoBySkillLineID and told not to follow the native
-- page (ownerManagesEvents; its own expansion arrow hidden). The expansion dropdown sits left of the
-- bar, the Fish / Equipment / Recipes buttons right of it. Rows alternate the stats-pane stripe
-- (UI-Character-Info-Line-Bounce), like the fishing log.
--
-- Uncollected items of all three kinds are a faded question mark with no name, unless
-- Settings > Fishing Journal > "Reveal all uncollected items" (settings.journal.reveal) is on. Search
-- only finds what you can see. settings.journal.page picks the page the Fishing window opens to
-- ("journal": Blizzard's, the default; "collection": ours).
--
-- Where it lives: a tab of its own on the game's Fishing window (ProfessionsFrame), next to
-- Blizzard's "Journal" tab. Settings > Fishing Journal can put it in a window of its own instead
-- (settings.journal.standalone).
--
-- Other Blizzard pieces (checked against the 12.1.7 UI source, Gethe/wow-ui-source):
--   ProfessionsFrame: a TabSystemOwner. AddNamedTab(name, page) adds a tab and its page; SetTab(tabID)
--     shows it and sizes the window to page:GetDesiredPageWidth(). UpdateTabs() runs on every
--     profession change; it's hooked (hooksecurefunc) to show our tab only for Fishing.
--     GetProfessionInfo(): professionID / parentProfessionID (356 = Fishing).
--   The page reports the native Journal page's width (CraftingPage:GetDesiredPageWidth()), so the
--     window never resizes when switching tabs.
--   C_TradeSkillUI.OpenTradeSkill(skillLineID) / CloseTradeSkill() open and close the window.
--   Toy Box slot art: collections-itemborder-collected / -uncollected / -uncollected-innerglow,
--     collections-background-tile in an InsetFrameTemplate. List rows: Options_List_Active / _Hover.
--   WowStyle1DropdownTemplate / WowStyle1FilterDropdownTemplate (DropdownButton) with SetupMenu,
--     rootDescription:CreateRadio / CreateCheckbox.
--   WowScrollBoxList + MinimalScrollBar; CreateScrollBoxListGridView (stride = columns, SetElementSize).
--   ProfessionsRankBarTemplate is frameStrata="BACKGROUND"; the native page lifts its bar to HIGH
--   (crafting.xml), and ours does the same or the window's art covers it.
local _, ns = ...
local FFF = ns.FFF
local L = ns.L
local Format = XpieUI:Lib("Format", 1)
local ItemCache = XpieUI:Lib("ItemCache", 1)

local FISHING_SKILL_LINE = 356
local QUESTION_MARK_ICON = 134400 -- INV_Misc_QuestionMark
local STANDALONE_WIDTH, STANDALONE_HEIGHT = 942, 658 -- the Fishing window's own size
local LIST_WIDTH = 274
local LIST_ROW_HEIGHT = 24
-- Three columns fill the grid: the page is the native Journal width (942), the grid area 626 wide
-- inside its inset and scroll bar, so (626 - 2 * 4) / 3 = 206.
local GRID_COLUMNS = 3
local CELL_WIDTH, CELL_HEIGHT = 206, 50
local CELL_SPACING = 4
local ICON_SIZE = 40
-- A slot's name: from the icon's right edge (6 + 40 + 8) to 2 short of the slot's. A fixed width, not
-- anchored to the slot's right edge: a recycled slot can be filled in before it has its size, and a
-- long name measured then lost its second line (seen in game 2026-12-21, fresh client start).
local NAME_WIDTH = CELL_WIDTH - 6 - ICON_SIZE - 8 - 2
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
local STRIPE_ATLAS = "UI-Character-Info-Line-Bounce"
local GRAY = "|cff999999"
local MYSTERY = "???"

local CATEGORIES = {
	{ id = "fish", name = L["Fish"], iconItem = 6291 }, -- Raw Brilliant Smallfish
	{ id = "tackle", name = L["Equipment"], icon = "Interface\\Icons\\INV_Fishingpole_02" },
	{ id = "recipes", name = L["Recipes"], icon = "Interface\\Icons\\INV_Misc_Food_15" },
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
		zones[FFF.GetZoneMapID(mapID)] = true
	end
	return zones
end

-- The installed packs for the expansion dropdown: { id, name, skillLine }, in pack order.
function FFF:GetCollectionPacks()
	local packs = {}
	for _, packId in ipairs(self.packOrder) do
		local pack = self.packs[packId]
		local first = pack.expansions[1]
		packs[#packs + 1] = { id = packId, name = pack.name, skillLine = first and self.FISHING_SKILL_LINES[first] }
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
				water = { id = mapID, name = self.GetMapName(mapID) or ("map %d"):format(mapID), caught = 0, total = 0 }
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

-- Tooltip lines for a fish you haven't caught (a caught fish shows its own item tooltip).
function FFF:GetMysteryTooltip(itemID, kind)
	if kind == "tackle" or kind == "recipe" then
		return { kind == "tackle" and L["Not collected yet"] or L["Not known yet"], L["Click for its card"] }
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
	lines[#lines + 1] = L["Click for its card"]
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

local function ExpansionName(expansion)
	return _G["EXPANSION_NAME" .. expansion] or ("Expansion %d"):format(expansion)
end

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

-- The card: { title, icon, caught, status, lines }. recipe: the recipe spell, for a Recipes card.
function FFF:GetCollectionCard(itemID, recipe)
	if recipe then
		local known = self.db.recipes[recipe]
		local lines = { L["Cooking, %s"]:format(ExpansionName(self.COOKING_RECIPES[recipe].expansion)), L["Uses:"] }
		for _, fish in ipairs(RecipeFish(self.COOKING_RECIPES[recipe])) do
			-- A fish you haven't caught stays a mystery here too.
			lines[#lines + 1] = "  " .. (IsCaught(fish) and (ItemName(fish) or "") or MYSTERY)
		end
		local shown = known or Revealed()
		return {
			title = shown and (ItemName(itemID) or ("item:%d"):format(itemID)) or MYSTERY,
			icon = shown and C_Item.GetItemIconByID(itemID) or QUESTION_MARK_ICON,
			caught = known ~= nil,
			status = known and L["Known since %s"]:format(Format.Date(known))
				or L["Not known yet. It counts once one of your characters learns it."],
			lines = lines,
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
			lines = shown and lines or {}, -- its bonus would give it away
		}
	end
	local caught = IsCaught(itemID)
	local lines = self:GetJournalDetail(itemID)
	if not caught then
		-- GetJournalDetail starts with "Not caught yet"; the status line says it.
		lines = { unpack(lines, 2) }
	end
	return {
		title = (caught or Revealed()) and (ItemName(itemID) or ("item:%d"):format(itemID)) or MYSTERY,
		icon = (caught or Revealed()) and C_Item.GetItemIconByID(itemID) or QUESTION_MARK_ICON,
		caught = caught,
		status = not caught and L["Not caught yet. Land one to turn this card over."] or nil,
		lines = lines,
	}
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

local page, card, listView, gridView, rankBar, expansionDropdown
local categoryButtons = {}
local host = { kind = nil, frame = nil, tabID = nil, pending = false }

local function UpdateRankBar()
	local pack
	for _, p in ipairs(FFF:GetCollectionPacks()) do
		if p.id == CurrentPack() then
			pack = p
		end
	end
	local info = pack and pack.skillLine and C_TradeSkillUI.GetProfessionInfoBySkillLineID(pack.skillLine)
	if not info then
		rankBar:Hide()
		return
	end
	rankBar:Show()
	if rankBar.Update then
		rankBar:Update(info)
	else
		-- Standalone without Blizzard's profession templates: a plain bar with the same text.
		rankBar.Bar:SetMinMaxValues(0, math.max(1, info.maxSkillLevel))
		rankBar.Bar:SetValue(info.skillLevel)
		rankBar.Text:SetText(("%s %d/%d"):format(info.professionName, info.skillLevel, info.maxSkillLevel))
	end
end

local function Refresh()
	if not (page and page:IsShown()) then
		return
	end
	local packId = CurrentPack()
	UpdateRankBar()
	if expansionDropdown.GenerateMenu then
		expansionDropdown:GenerateMenu()
	end
	for _, button in ipairs(categoryButtons) do
		local selected = button.categoryID == state.category
		button:SetChecked(selected)
		button.Icon:SetDesaturated(not selected)
		button.Icon:SetAlpha(selected and 1 or 0.6)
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
	for i, group in ipairs(groups) do
		group.stripe = i % 2 == 0
	end
	listView:SetDataProvider(CreateDataProvider(groups), ScrollBoxConstants.RetainScrollPosition)
	gridView:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
end
FFF.RefreshJournal = Refresh

local function InitGroup(row, group)
	if not row.Name then
		row.Stripe = row:CreateTexture(nil, "BACKGROUND")
		row.Stripe:SetAllPoints()
		row.Stripe:SetAtlas(STRIPE_ATLAS)
		row.Stripe:SetAlpha(0.3)
		row.Background = row:CreateTexture(nil, "BACKGROUND", nil, 1)
		row.Background:SetAllPoints()
		row.Background:SetAtlas("Options_List_Active")
		row.Hover = row:CreateTexture(nil, "HIGHLIGHT")
		row.Hover:SetAllPoints()
		row.Hover:SetAtlas("Options_List_Hover")
		row.Name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.Name:SetPoint("LEFT", 10, 0)
		row.Name:SetJustifyH("LEFT")
		row.Count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.Count:SetPoint("RIGHT", -8, 0)
		row.Name:SetPoint("RIGHT", row.Count, "LEFT", -6, 0)
		row:SetScript("OnClick", function(self)
			state.group = self.groupID
			Refresh()
		end)
	end
	row.groupID = group.id
	local selected = group.id == state.group
	row.Stripe:SetShown(group.stripe == true)
	row.Background:SetShown(selected)
	row.Name:SetText(group.name)
	row.Name:SetFontObject(selected and "GameFontNormal" or "GameFontHighlight")
	row.Count:SetText(("%d/%d"):format(group.caught, group.total))
end

local ShowCard -- defined with the card, below

local function CellOnEnter(cell)
	GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
	if cell.caught or Revealed() then
		GameTooltip:SetItemByID(cell.itemID)
		if cell.tackle and not cell.caught then
			GameTooltip:AddLine(L["Not collected yet"], 1, 0.82, 0)
		elseif cell.recipe and not cell.caught then
			GameTooltip:AddLine(L["Not known yet"], 1, 0.82, 0)
		elseif not cell.caught then
			GameTooltip:AddLine(L["Not caught yet"], 1, 0.82, 0)
		end
		GameTooltip:AddLine(L["Click for its card"], 0.4, 0.73, 1)
	else
		local lines = FFF:GetMysteryTooltip(cell.itemID, cell.tackle and "tackle" or cell.recipe and "recipe" or "fish")
		GameTooltip:SetText(lines[1], 1, 1, 1)
		for i = 2, #lines - 1 do
			GameTooltip:AddLine(lines[i], 1, 1, 1)
		end
		GameTooltip:AddLine(lines[#lines], 0.4, 0.73, 1)
	end
	GameTooltip:Show()
end

local function InitCell(cell, data)
	if not cell.Icon then
		cell.Icon = cell:CreateTexture(nil, "ARTWORK")
		cell.Icon:SetSize(ICON_SIZE, ICON_SIZE)
		cell.Icon:SetPoint("LEFT", 6, 0)
		cell.Border = cell:CreateTexture(nil, "OVERLAY")
		cell.Border:SetPoint("CENTER", cell.Icon)
		cell.Glow = cell:CreateTexture(nil, "OVERLAY", nil, 1)
		cell.Glow:SetAtlas("collections-itemborder-uncollected-innerglow", true)
		cell.Glow:SetPoint("CENTER", cell.Icon)
		cell.Glow:SetAlpha(0.18)
		cell.Highlight = cell:CreateTexture(nil, "HIGHLIGHT")
		cell.Highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
		cell.Highlight:SetBlendMode("ADD")
		cell.Highlight:SetAllPoints(cell.Icon)
		cell.Selected = cell:CreateTexture(nil, "OVERLAY", nil, 2)
		cell.Selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		cell.Selected:SetBlendMode("ADD")
		cell.Selected:SetAllPoints(cell.Icon)
		cell.Name = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall2")
		cell.Name:SetJustifyH("LEFT")
		cell.Name:SetMaxLines(2)
		cell.Sub = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		cell.Sub:SetPoint("TOPLEFT", cell.Name, "BOTTOMLEFT", 0, -6)
		cell.Sub:SetPoint("RIGHT", -2, 0)
		cell.Sub:SetJustifyH("LEFT")
		cell:SetScript("OnEnter", CellOnEnter)
		cell:SetScript("OnLeave", GameTooltip_Hide)
		cell:SetScript("OnClick", function(self)
			ShowCard(self.itemID, self.recipe)
		end)
	end
	local itemID = data.item
	cell.itemID, cell.caught, cell.tackle = itemID, data.caught == true, data.tackle == true
	cell.recipe = data.recipe or false
	local named = data.tackle or data.recipe -- tackle and recipes aren't secrets
	-- Only a caught fish has a second line (its best weight); names get two lines, centered on the
	-- icon when there's nothing under them.
	local sub
	if data.caught and not named then
		local record = FFF.db.records[itemID]
		local entry = FFF.db.collection[itemID]
		sub = record and record.best and L["Best %s"]:format(FFF.FormatWeight(record.best.w))
			or L["Caught %d"]:format(entry.count)
	end
	cell.Name:ClearAllPoints()
	if sub then
		cell.Name:SetPoint("TOPLEFT", cell.Icon, "TOPRIGHT", 8, -3)
	else
		cell.Name:SetPoint("LEFT", cell.Icon, "RIGHT", 8, 0)
	end
	cell.Name:SetWidth(NAME_WIDTH)
	cell.Sub:SetText(sub or "")
	cell.Sub:SetShown(sub ~= nil)
	cell.Icon:SetTexture(C_Item.GetItemIconByID(itemID))
	cell.Selected:SetShown(state.card == itemID)
	if data.caught then
		cell.Icon:SetDesaturated(false)
		cell.Icon:SetAlpha(1)
		cell.Border:SetAtlas("collections-itemborder-collected")
		cell.Border:SetSize(ICON_SIZE * 56 / 42, ICON_SIZE * 56 / 42)
		cell.Glow:Hide()
		cell.Name:SetFontObject("GameFontNormalSmall2")
		cell.Name:SetText(ItemName(itemID) or "")
	else
		-- Hidden: a faded question mark and no name. Revealed: its own icon and name, faded.
		local shown = Revealed()
		cell.Icon:SetTexture(shown and C_Item.GetItemIconByID(itemID) or QUESTION_MARK_ICON)
		cell.Icon:SetDesaturated(true)
		cell.Icon:SetAlpha(shown and 0.5 or 0.35)
		cell.Border:SetAtlas("collections-itemborder-uncollected")
		cell.Border:SetSize(ICON_SIZE * 50 / 42, ICON_SIZE * 50 / 42)
		cell.Glow:Show()
		cell.Name:SetFontObject("GameFontDisableSmall2")
		cell.Name:SetText(shown and (ItemName(itemID) or "") or "")
	end
end

-- An inset with the Toy Box's tiled background.
local function CollectionsInset(parent)
	local inset = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	local tile = inset:CreateTexture(nil, "BACKGROUND", nil, 1)
	tile:SetAtlas("collections-background-tile", true)
	tile:SetHorizTile(true)
	tile:SetVertTile(true)
	tile:SetPoint("TOPLEFT", 3, -3)
	tile:SetPoint("BOTTOMRIGHT", -3, 3)
	return inset
end

local function SetupFilter(dropdown)
	dropdown:SetupMenu(function(_, rootDescription)
		local tackle, recipes = state.category == "tackle", state.category == "recipes"
		rootDescription:CreateCheckbox(recipes and L["Known"] or tackle and L["Collected"] or L["Caught"], function() return state.showCaught end, function()
			state.showCaught = not state.showCaught
			Refresh()
		end)
		rootDescription:CreateCheckbox(recipes and L["Not known yet"] or tackle and L["Not collected yet"] or L["Not caught yet"], function() return state.showMissing end, function()
			state.showMissing = not state.showMissing
			Refresh()
		end)
	end)
	if dropdown.SetIsDefaultCallback then
		dropdown:SetIsDefaultCallback(function() return state.showCaught and state.showMissing end)
		dropdown:SetDefaultCallback(function()
			state.showCaught, state.showMissing = true, true
			Refresh()
		end)
	end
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

local function SetupExpansionDropdown(dropdown)
	dropdown:SetupMenu(function(_, rootDescription)
		for _, pack in ipairs(FFF:GetCollectionPacks()) do
			rootDescription:CreateRadio(pack.name, function(id) return id == CurrentPack() end,
				function(id) FFF:SetCollectionPack(id) end, pack.id)
		end
	end)
end

-- The native skill bar, or (standalone, without Blizzard's profession templates) a plain one.
local function CreateRankBar(parent)
	if ProfessionsRankBarMixin then
		local bar = CreateFrame("Frame", nil, parent, "ProfessionsRankBarTemplate")
		bar.ownerManagesEvents = true -- it shows our pack's skill, not the native page's
		bar:SetFrameStrata(parent:GetFrameStrata())
		bar:SetFrameLevel(parent:GetFrameLevel() + 10)
		if bar.ExpansionDropdownButton then
			bar.ExpansionDropdownButton:Hide()
		end
		return bar
	end
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetSize(453, 18)
	bar.Bar = CreateFrame("StatusBar", nil, bar)
	bar.Bar:SetAllPoints()
	bar.Bar:SetStatusBarTexture("ui-castingbar-filling-applyingcrafting")
	bar.Text = bar.Bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.Text:SetPoint("CENTER")
	return bar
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

	rankBar = CreateRankBar(page)
	rankBar:SetPoint("TOPLEFT", RANK_BAR_X, RANK_BAR_Y)

	expansionDropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
	expansionDropdown:SetPoint("RIGHT", rankBar, "LEFT", -DROPDOWN_GAP, -DROPDOWN_DROP)
	expansionDropdown:SetWidth(FFF.ExpansionDropdownWidth(expansionDropdown))
	SetupExpansionDropdown(expansionDropdown)

	-- Right to left from the tool slot's spot: the last category takes it exactly.
	for i = #CATEGORIES, 1, -1 do
		local button = CreateCategoryButton(page, CATEGORIES[i])
		if i == #CATEGORIES then
			button:SetPoint("TOPRIGHT", CATEGORY_RIGHT, CATEGORY_TOP)
		else
			button:SetPoint("RIGHT", categoryButtons[i + 1], "LEFT", -CATEGORY_GAP, 0)
		end
		categoryButtons[i] = button
	end

	-- Left column, as the native recipe list.
	local list = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
	list:SetPoint("TOPLEFT", 5, -72)
	list:SetPoint("BOTTOMLEFT", 5, 5)
	list:SetWidth(LIST_WIDTH)
	local listBackground = list:CreateTexture(nil, "BACKGROUND", nil, -1)
	listBackground:SetAtlas("Professions-background-summarylist")
	listBackground:SetAllPoints()

	local filter = CreateFrame("DropdownButton", nil, list, "WowStyle1FilterDropdownTemplate")
	filter:SetPoint("TOPRIGHT", -8, -9)
	SetupFilter(filter)

	local searchBox = CreateFrame("EditBox", nil, list, "SearchBoxTemplate")
	searchBox:SetHeight(20)
	searchBox:SetAutoFocus(false)
	searchBox:SetPoint("TOPLEFT", 13, -8)
	searchBox:SetPoint("RIGHT", filter, "LEFT", -4, 0)
	-- The template has its own OnTextChanged (clear button, instructions): hook, don't replace.
	searchBox:HookScript("OnTextChanged", function(box)
		state.search = box:GetText() or ""
		Refresh()
	end)

	local listBox = CreateFrame("Frame", nil, list, "WowScrollBoxList")
	listBox:SetPoint("TOPLEFT", 8, -35)
	listBox:SetPoint("BOTTOMRIGHT", -20, 5)
	local listBar = CreateFrame("EventFrame", nil, list, "MinimalScrollBar")
	listBar:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 0, 0)
	listBar:SetPoint("BOTTOMLEFT", listBox, "BOTTOMRIGHT", 0, 0)
	listBar:SetHideIfUnscrollable(true)
	listView = CreateScrollBoxListLinearView()
	listView:SetElementExtent(LIST_ROW_HEIGHT)
	listView:SetElementInitializer("Button", InitGroup)
	ScrollUtil.InitScrollBoxListWithScrollBar(listBox, listBar, listView)

	-- The collection itself.
	local grid = CollectionsInset(page)
	grid:SetPoint("TOPLEFT", list, "TOPRIGHT", 2, 0)
	grid:SetPoint("BOTTOMRIGHT", -5, 5)
	local gridBox = CreateFrame("Frame", nil, grid, "WowScrollBoxList")
	gridBox:SetPoint("TOPLEFT", 10, -10)
	gridBox:SetPoint("BOTTOMRIGHT", -20, 10)
	local gridBar = CreateFrame("EventFrame", nil, grid, "MinimalScrollBar")
	gridBar:SetPoint("TOPLEFT", gridBox, "TOPRIGHT", 4, 0)
	gridBar:SetPoint("BOTTOMLEFT", gridBox, "BOTTOMRIGHT", 4, 0)
	gridBar:SetHideIfUnscrollable(true)
	gridView = CreateScrollBoxListGridView(GRID_COLUMNS, 0, 0, 0, 0, CELL_SPACING, CELL_SPACING)
	gridView:SetElementSize(CELL_WIDTH, CELL_HEIGHT)
	gridView:SetElementInitializer("Button", InitCell)
	ScrollUtil.InitScrollBoxListWithScrollBar(gridBox, gridBar, gridView)

	-- The first time the page shows, the window (and so both scroll boxes) gets its size only after
	-- OnShow: lists filled at that moment are laid out at zero size (slots piled up, no names) until the
	-- next refresh. So the page lays itself out again on the next frame and whenever a box is resized.
	local relayoutQueued = false
	local function Relayout()
		if relayoutQueued then
			return
		end
		relayoutQueued = true
		C_Timer.After(0, function()
			relayoutQueued = false
			Refresh()
		end)
	end
	local function OnBoxSizeChanged(_, width, height)
		if width and width > 0 and height and height > 0 then
			Relayout()
		end
	end
	listBox:HookScript("OnSizeChanged", OnBoxSizeChanged)
	gridBox:HookScript("OnSizeChanged", OnBoxSizeChanged)

	page:SetScript("OnShow", function()
		FFF:ScanTackle()
		FFF:ScanRecipes()
		Refresh()
		Relayout()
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

local function CreateCard()
	card = CreateFrame("Frame", "XpieFFF_FishCard", UIParent, "ButtonFrameTemplate")
	card:SetSize(CARD_WIDTH, 420)
	card:SetFrameStrata("HIGH")
	card:SetToplevel(true)
	ButtonFrameTemplate_HideButtonBar(card)
	table.insert(UISpecialFrames, "XpieFFF_FishCard")

	card.Status = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	card.Status:SetPoint("TOPLEFT", 70, -34)
	card.Status:SetPoint("RIGHT", -10, 0)
	card.Status:SetJustifyH("LEFT")

	card.Text = card.Inset:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	card.Text:SetPoint("TOPLEFT", 10, -10)
	card.Text:SetPoint("RIGHT", -10, 0)
	card.Text:SetJustifyH("LEFT")
	card.Text:SetJustifyV("TOP")
	card.Text:SetSpacing(3)
	card:SetScript("OnHide", function()
		state.card = nil
		Refresh()
	end)
end

function ShowCard(itemID, recipe)
	if not card then
		CreateCard()
	end
	state.card = itemID
	local info = FFF:GetCollectionCard(itemID, recipe)
	card:SetTitle(info.title)
	card:SetPortraitToAsset(info.icon)
	card.Status:SetText(info.status and (GRAY .. info.status .. "|r") or "")
	card.Text:SetText(table.concat(info.lines, "\n"))
	card:ClearAllPoints()
	card:SetPoint("TOPLEFT", host.frame or page, "TOPRIGHT", 4, 0)
	card:SetHeight((host.frame or page):GetHeight())
	card:Show()
	Refresh()
end
FFF.ShowFishCard = ShowCard

---------------------------------------------------------------------------
-- Hosts: a tab on the Fishing window, or a window of its own
---------------------------------------------------------------------------

local function IsFishingShown(professionsFrame)
	local info = professionsFrame.GetProfessionInfo and professionsFrame:GetProfessionInfo()
	return info ~= nil and (info.professionID == FISHING_SKILL_LINE or info.parentProfessionID == FISHING_SKILL_LINE)
end

-- The page the Fishing window opens to: "journal" (Blizzard's) or "collection".
local function DefaultPage()
	return FFF.db.settings.journal.page == "collection" and "collection" or "journal"
end

-- After each UpdateTabs: our tab only for Fishing, and open it if the journal key asked for it, or
-- if the window just opened and the Collection is the page it opens to.
local function AfterUpdateTabs(professionsFrame)
	if host.kind ~= "tab" or not (professionsFrame.TabSystem and professionsFrame:IsVisible()) then
		return
	end
	-- Wait until the window shows Fishing: on the first open it shows before its data arrives
	-- (GetProfessionInfo gives professionID 0 then, which Blizzard's own Refresh treats as not ready),
	-- and it can still name the profession opened before. Closing the window stops the wait.
	if host.justOpened and IsFishingShown(professionsFrame) then
		host.justOpened = false
		if DefaultPage() == "collection" then
			host.pending = true
		elseif not host.pending and professionsFrame:GetTab() == host.tabID then
			-- It remembered our tab from last time; the setting says Journal.
			professionsFrame:SetTab(professionsFrame.recipesTabID)
		end
	end
	if not IsFishingShown(professionsFrame) then
		professionsFrame.TabSystem:SetTabShown(host.tabID, false)
		professionsFrame.TabSystem:Layout()
		if professionsFrame:GetTab() == host.tabID then
			professionsFrame:SetTab(professionsFrame.recipesTabID)
		end
		return
	end
	if host.pending then
		-- Blizzard's SetTab does nothing while the window is mid tab change (ProfessionsMixin:SetTab,
		-- self.changingTabs), which can happen while a fresh client fills in the window: our switch
		-- was dropped and the window stayed on Journal. So check it took, and try again next frame.
		professionsFrame:SetTab(host.tabID)
		if professionsFrame:GetTab() == host.tabID then
			host.pending, host.retries = false, nil
		else
			host.retries = (host.retries or 0) + 1
			if host.retries > 30 then
				host.pending, host.retries = false, nil
				return
			end
			C_Timer.After(0, function()
				if host.pending and professionsFrame:IsVisible() then
					AfterUpdateTabs(professionsFrame)
				end
			end)
		end
	end
end

local function AttachToFishingWindow()
	if host.kind or not (ProfessionsFrame and ProfessionsFrame.AddNamedTab and ProfessionsFrame.CraftingPage) then
		return
	end
	CreatePage(ProfessionsFrame)
	page:SetFrameLevel(ProfessionsFrame.CraftingPage:GetFrameLevel())
	-- Same width as the native Journal page: switching tabs never resizes the window.
	function page:GetDesiredPageWidth()
		return ProfessionsFrame.CraftingPage:GetDesiredPageWidth()
	end
	host.kind, host.frame = "tab", ProfessionsFrame
	host.tabID = ProfessionsFrame:AddNamedTab(L["Collection"], page)
	hooksecurefunc(ProfessionsFrame, "UpdateTabs", AfterUpdateTabs)
	-- Opened any way (spellbook, profession button, our key): the next UpdateTabs picks the page.
	-- OnShow may come before or after the window's own UpdateTabs, so check once more next frame.
	ProfessionsFrame:HookScript("OnHide", function()
		host.justOpened = false
		if host.retries then -- closed while a dropped switch was being retried: forget it
			host.pending, host.retries = false, nil
		end
	end)
	ProfessionsFrame:HookScript("OnShow", function(professionsFrame)
		host.justOpened = true
		C_Timer.After(0, function()
			if host.justOpened then
				AfterUpdateTabs(professionsFrame)
			end
		end)
	end)
	if ProfessionsFrame:IsVisible() then
		ProfessionsFrame:UpdateTabs()
	end
end

local function SavePosition(window)
	local point, _, relativePoint, x, y = window:GetPoint(1)
	local pos = FFF.db.settings.journal
	pos.point, pos.relativePoint, pos.x, pos.y = point, relativePoint, x, y
end

local function CreateStandalone()
	local window = CreateFrame("Frame", "XpieFFF_JournalFrame", UIParent, "ButtonFrameTemplate")
	window:SetSize(STANDALONE_WIDTH, STANDALONE_HEIGHT)
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		SavePosition(f)
	end)
	ButtonFrameTemplate_HideButtonBar(window)
	window.Inset:Hide()
	window:SetTitle(L["Fishing Journal"])
	window:SetPortraitToAsset(FFF.FISHING_ICON or 4620674)
	table.insert(UISpecialFrames, "XpieFFF_JournalFrame")
	CreatePage(window)
	page:Show()
	local pos = FFF.db.settings.journal
	window:ClearAllPoints()
	if pos.point then
		window:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
	else
		window:SetPoint("CENTER")
	end
	window:Hide()
	host.kind, host.frame = "window", window
end

local function UseStandalone()
	return FFF.db.settings.journal.standalone == true
end

local function EnsureHost()
	if host.kind then
		return
	end
	if UseStandalone() then
		CreateStandalone()
	else
		AttachToFishingWindow()
	end
end

function FFF:IsJournalShown()
	return page ~= nil and page:IsVisible() == true
end

function FFF:ShowJournal(itemID)
	EnsureHost()
	if host.kind == "window" then
		host.frame:Show()
		Refresh()
	elseif host.kind ~= "window" and not itemID and DefaultPage() == "journal" then
		-- Blizzard's Journal page: the window opens to it on its own.
		if ProfessionsFrame and ProfessionsFrame:IsShown() and IsFishingShown(ProfessionsFrame) then
			ProfessionsFrame:SetTab(ProfessionsFrame.recipesTabID)
		elseif not C_TradeSkillUI.OpenTradeSkill(FISHING_SKILL_LINE) then
			self:Print(L["The Fishing window didn't open. Do you know Fishing?"])
		end
	elseif host.kind == "tab" and ProfessionsFrame:IsShown() and IsFishingShown(ProfessionsFrame) then
		ProfessionsFrame:SetTab(host.tabID)
	else
		-- Open the Fishing window; the tab opens when it's ready (AfterUpdateTabs). The window
		-- code may not be loaded yet: it attaches on ADDON_LOADED.
		host.pending = true
		if not C_TradeSkillUI.OpenTradeSkill(FISHING_SKILL_LINE) then
			host.pending = false
			self:Print(L["The Fishing window didn't open. Do you know Fishing?"])
		end
	end
	if itemID then
		ShowCard(itemID)
	end
end

function FFF:HideJournal()
	if host.kind == "window" then
		host.frame:Hide()
	elseif host.kind == "tab" and ProfessionsFrame:IsShown() then
		C_TradeSkillUI.CloseTradeSkill()
	end
end

function FFF:ToggleJournal()
	if self:IsJournalShown() then
		self:HideJournal()
	else
		self:ShowJournal()
	end
end

FFF:On("DB_READY", function()
	if not UseStandalone() and C_AddOns.IsAddOnLoaded("Blizzard_Professions") then
		AttachToFishingWindow()
	end
end)

FFF:On("ADDON_LOADED", function(self, name)
	if name == "Blizzard_Professions" and self.db and not UseStandalone() then
		AttachToFishingWindow()
		if host.pending and ProfessionsFrame:IsVisible() then
			AfterUpdateTabs(ProfessionsFrame)
		end
	end
end)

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
