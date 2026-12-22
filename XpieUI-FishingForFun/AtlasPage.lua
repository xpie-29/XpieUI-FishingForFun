-- The journal's Atlas page (docs/Atlas-Tab-Handoff.md): which zones and fishing areas you've fished, what each zone
-- holds, and where a Legendary is possible. A tab of its own on the Fishing window, after Collection.
--   Top row: the expansion dropdown and the skill bar, as on the Collection page (FFF.CreateJournalTopRow).
--   Left: the zones by landmass, each zone's fishing areas under it (XpieUI: Core's TreeList 2, the Auction House's
--   category list look: landmass, zone and area are its three levels).
--   Right: the zone's name, four tiles, its map with a pin for each area found (XpieUI: Core's MapView, the game's
--   map canvas) and the fish it holds.
-- The data is Atlas.lua's. Opening the page, or changing zones while it's open, selects the zone you're in.
local _, ns = ...
local FFF = ns.FFF
if not FFF then return end -- XpieUI: Core too old (Core.lua)
local L = ns.L
local Map = XpieUI:Lib("Map", 2)
local ItemCache = XpieUI:Lib("ItemCache", 1)
local TreeList = XpieUI:Lib("TreeList", 2)
local MapView = XpieUI:Lib("MapView", 1)
local ProfessionTab = XpieUI:Lib("ProfessionTab", 1)

local FISHING_SKILL_LINE = 356
local QUESTION_MARK_ICON = 134400 -- INV_Misc_QuestionMark, as the Collection's uncollected fish
-- The zone list is 240 wide, narrower than the window's other lists (274) but wider than the Auction House's 168, whose
-- art it uses: at 240 every zone and fishing area in the game fits with its count and icons (measured in game with
-- /fff atlas widths: the longest, "The Cape of Stranglethorn" with a mark and count, needs 240).
local LIST_WIDTH = 240
-- The content inset: the Fishing window is 658 tall (Blizzard_ProfessionsFrame.xml) and 942 wide, and the page's
-- columns start at -72 (the native crafting page's recipe list) and end 5 from the bottom and sides, so the inset is
-- 942 - 5 - 240 - 2 - 5 = 690 wide and 581 tall. Inside it, 8 apart and 8 from its edges, top to bottom: the title,
-- the tiles (to 78), the map (zone art is 1002 x 668, so 674 wide is 449 tall), the fish row (30).
local PAD = 8
local TITLE_Y = -10
local TILES_Y, TILE_HEIGHT = -38, 40
-- The tiles share the map's width. The three number tiles hold short text (their longest label, "fishing areas
-- found", is about 105 wide); "most caught" gets the rest for a fish's name (Jeremy: "Bristle Whisker Ca..." was cut).
local TILE_WIDTHS = { 138, 138, 138, 260 }
local MAP_Y, MAP_WIDTH, MAP_HEIGHT = -86, 674, 449

local FISH_SIZE, FISH_GAP = 30, 6
local PIN_SIZE = 26
-- Blizzard atlases (12.1.7 UiTextureAtlasMember; chosen by eye in game).
local RING = "UI-QuestPoi-QuestNumber"
local RING_LEGENDARY = "UI-QuestPoiLegendary-QuestNumber"
local CHECK = "common-icon-checkmark"
local LOCK = "QuestSharing-Padlock"
local HERE = "Waypoint-MapPin-Tracked"
local DASH = "–"
local LEGENDARY_COLOR = { 1, 0.5, 0 } -- ITEM_QUALITY_COLORS[5]

-- pack: packId; zone: the selected zone map; open: whether it's expanded (one zone at a time).
local state = { pack = nil, zone = nil, open = true }

local function CurrentPack()
	if state.pack and FFF.packs[state.pack] then
		return state.pack
	end
	return FFF.packOrder[1]
end

local function Closed()
	local journal = FFF.db.settings.journal
	journal.atlasClosed = journal.atlasClosed or {}
	return journal.atlasClosed
end

local function LandmassKey(group)
	return group.map or "other"
end

---------------------------------------------------------------------------
-- Data for the views (plain Lua; tests read these)
---------------------------------------------------------------------------

-- The id of an area's row and pin.
function FFF.AtlasAreaID(zone, key)
	return zone .. ":" .. key
end

-- §4: the sidebar's rows for TreeList. Landmasses (closed ones remembered), zones (only the selected one open),
-- and the open zone's areas: found first with a check, then "not found yet" with a dash.
function FFF:GetAtlasNodes(packId, selected, open)
	local closed = Closed()
	local nodes = {}
	for _, group in ipairs(self:GetAtlasTree(packId)) do
		local landmass = { id = "l" .. LandmassKey(group), landmass = group, text = group.name,
			right = ("%d / %d"):format(group.visited, group.total), collapsed = closed[LandmassKey(group)] == true,
			children = {} }
		for _, z in ipairs(group.zones) do
			local zoneNode = { id = z.map, zone = z.map, text = z.name, children = {},
				collapsed = not (open and z.map == selected) }
			if not z.visited then
				zoneNode.color, zoneNode.icon = "grey", LOCK
				zoneNode.tooltip = L["Visit this zone to unlock its fishing areas."]
			else
				zoneNode.color = z.current and "gold" or "white"
				zoneNode.icon = z.current and HERE or nil
				local areas = self:GetAtlasAreas(z.map)
				if #areas > 0 then
					local found = 0
					for _, row in ipairs(areas) do
						if row.found then
							found = found + 1
							table.insert(zoneNode.children, { id = FFF.AtlasAreaID(z.map, row.key), zone = z.map,
								area = row.area, text = row.name or "", icon = CHECK })
						else
							table.insert(zoneNode.children, { id = FFF.AtlasAreaID(z.map, row.key), zone = z.map,
								text = L["not found yet"], color = "grey", search = false })
						end
					end
					zoneNode.right = ("%d / %d"):format(found, #areas)
				else
					table.insert(zoneNode.children, { id = z.map .. ":none", zone = z.map,
						text = L["No fishing areas found yet"], color = "grey", search = false })
				end
			end
			table.insert(landmass.children, zoneNode)
		end
		nodes[#nodes + 1] = landmass
	end
	return nodes
end

-- §5.2's tiles as text: { { value, label } x 4 }. Dashes for a zone not visited; the areas tile a dash when the zone
-- has no areas yet; the most caught tile a dash before any catch.
function FFF:GetAtlasTiles(zone, packId)
	local s = self:GetAtlasStats(zone, packId)
	local visited = self:IsZoneVisited(zone)
	local most = DASH
	if visited and s.mostItem then
		most = self:GetFishShortName(s.mostItem) or ItemCache:Name(s.mostItem) or DASH
	end
	return {
		{ visited and ("%d / %d"):format(s.fishCaught, s.fishTotal) or DASH, L["fish caught"] },
		{ (visited and s.areasTotal > 0) and ("%d / %d"):format(s.areasFound, s.areasTotal) or DASH, L["fishing areas found"] },
		{ visited and tostring(s.catches) or DASH, L["catches here"] },
		{ most, (visited and s.mostItem) and L["most caught · %d"]:format(s.mostCount) or L["most caught"] },
	}
end

-- §5.3: a pin for each found area with a place on the map (the pack's, or where you first caught a fish there);
-- orange rings where a Legendary is possible.
function FFF:GetAtlasPins(zone, packId)
	local pins = {}
	if not self:IsZoneVisited(zone) then
		return pins
	end
	local ring = self:IsLegendaryZone(zone, packId) and RING_LEGENDARY or RING
	for _, row in ipairs(self:GetAtlasAreas(zone)) do
		local x, y = self:GetAreaPlace(zone, row.area)
		if row.found and x and y then
			pins[#pins + 1] = { id = FFF.AtlasAreaID(zone, row.key), x = x, y = y, ring = ring,
				icon = CHECK, size = PIN_SIZE, area = row.area, name = row.name, legendary = ring == RING_LEGENDARY }
		end
	end
	return pins
end

-- §5.4: the fish row, by name: { item, state ("unknown" | "elsewhere" | "here"), count (here), native }.
function FFF:GetAtlasFishRow(zone, packId)
	local counts = self:GetZoneCatches(zone)
	local row = {}
	for _, itemID in ipairs(self:GetZoneFish(zone, packId)) do
		row[#row + 1] = { item = itemID, state = self:GetAtlasFishState(itemID, zone, counts),
			count = counts[itemID] or 0, native = FFF.IsNative(itemID, zone) }
	end
	table.sort(row, function(a, b)
		local na, nb = ItemCache:Name(a.item) or "", ItemCache:Name(b.item) or ""
		if na ~= nb then
			return na < nb
		end
		return a.item < b.item
	end)
	return row
end

-- The zone to show: the player's when it's in the pack (and, auto, the pack switches to it); else the last one if
-- it's still in the pack; else the pack's first zone.
function FFF:PickAtlasZone(auto)
	local here = self:GetPlayerZone()
	local herePack = here and self:GetZonePack(here)
	if auto and herePack then
		state.pack, state.zone, state.open = herePack, here, true
		local continent = Map.GetContinentMapID(here)
		Closed()[continent or "other"] = nil -- the current zone's landmass opens
		return here
	end
	local packId = CurrentPack()
	if state.zone and self:GetPackZones(packId)[state.zone] then
		return state.zone
	end
	local tree = self:GetAtlasTree(packId)
	state.zone = tree[1] and tree[1].zones[1] and tree[1].zones[1].map or nil
	return state.zone
end

function FFF:GetAtlasState()
	return state
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

local page, tree, content, title, hereText, tiles, mapView, fishRow, rankBar, dropdown
local atlasTab

local function PinTooltip(owner, data)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(data.name or "", 1, 1, 1)
	if data.legendary then
		GameTooltip:AddLine(L["Legendaries possible here"], LEGENDARY_COLOR[1], LEGENDARY_COLOR[2], LEGENDARY_COLOR[3])
	end
	local n = FFF:GetAreaCatches(state.zone, data.area)
	if n > 0 then
		GameTooltip:AddLine(L["Fish caught here: %d"]:format(n), 1, 1, 1)
	end
	GameTooltip:Show()
end

local function FishTooltip(button)
	local data = button.data
	FFF:SetCollectionTooltip(button, { item = data.item, caught = data.state ~= "unknown" })
	if data.count > 0 then
		GameTooltip:AddLine(L["Caught in this zone: %d"]:format(data.count), 1, 1, 1)
	else
		GameTooltip:AddLine(L["Not caught in this zone yet"], 0.5, 0.5, 0.5)
	end
	if data.native then
		GameTooltip:AddLine(L["Legendaries possible here"], LEGENDARY_COLOR[1], LEGENDARY_COLOR[2], LEGENDARY_COLOR[3])
	end
	GameTooltip:Show()
end

local function SetFishButton(button, data)
	button.data = data
	if data.state == "unknown" then
		button.Icon:SetTexture(QUESTION_MARK_ICON)
		button.Icon:SetDesaturated(false)
		button.Icon:SetAlpha(0.5)
	else
		button.Icon:SetTexture(C_Item.GetItemIconByID(data.item))
		button.Icon:SetDesaturated(data.state == "elsewhere")
		button.Icon:SetAlpha(1)
	end
	button.Border:SetShown(data.native)
	button:Show()
end

local function CreateFishButton(parent)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(FISH_SIZE, FISH_SIZE)
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	button.Icon:SetAllPoints()
	-- The item button's quality border, in Legendary orange.
	button.Border = button:CreateTexture(nil, "OVERLAY")
	button.Border:SetTexture("Interface\\Common\\WhiteIconFrame")
	button.Border:SetAllPoints()
	button.Border:SetVertexColor(LEGENDARY_COLOR[1], LEGENDARY_COLOR[2], LEGENDARY_COLOR[3])
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnEnter", FishTooltip)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:SetScript("OnClick", function(self)
		FFF:ShowJournal(self.data.item)
	end)
	return button
end

-- The fish row: "Fish here", then the icons in a strip that scrolls sideways with two arrows when they don't fit.
local function CreateFishRow(parent)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(FISH_SIZE)
	row.Label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	row.Label:SetPoint("LEFT")
	row.Label:SetText(L["Fish here"])
	row.Prev = CreateFrame("Button", nil, row)
	row.Next = CreateFrame("Button", nil, row)
	for _, arrow in ipairs({ row.Prev, row.Next }) do
		arrow:SetSize(24, 24)
		local dir = arrow == row.Prev and "Prev" or "Next"
		arrow:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. dir .. "Page-Up")
		arrow:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. dir .. "Page-Down")
		arrow:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. dir .. "Page-Disabled")
		arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	end
	row.Next:SetPoint("RIGHT")
	row.Prev:SetPoint("RIGHT", row.Next, "LEFT", -2, 0)
	row.Strip = CreateFrame("Frame", nil, row)
	row.Strip:SetPoint("LEFT", row.Label, "RIGHT", 10, 0)
	row.Strip:SetPoint("TOP")
	row.Strip:SetPoint("BOTTOM")
	row.Strip:SetClipsChildren(true)
	row.buttons, row.first = {}, 1
	function row:Layout()
		local width = (self:GetRight() and self.Strip:GetLeft()) and (self:GetRight() - self.Strip:GetLeft()) or 0
		local all = #self.items
		local fit = math.max(1, math.floor((width + FISH_GAP) / (FISH_SIZE + FISH_GAP)))
		local scrolls = all > fit
		if scrolls then
			fit = math.max(1, math.floor((width - 52 + FISH_GAP) / (FISH_SIZE + FISH_GAP)))
		end
		self.Prev:SetShown(scrolls)
		self.Next:SetShown(scrolls)
		self.Strip:SetPoint("RIGHT", scrolls and self.Prev or self, scrolls and "LEFT" or "RIGHT", scrolls and -4 or 0, 0)
		self.first = math.max(1, math.min(self.first, all - fit + 1))
		self.Prev:SetEnabled(self.first > 1)
		self.Next:SetEnabled(self.first + fit - 1 < all)
		for i, button in ipairs(self.buttons) do
			local shown = i >= self.first and i < self.first + fit and i <= all
			button:SetShown(shown)
			if shown then
				button:ClearAllPoints()
				button:SetPoint("LEFT", self.Strip, "LEFT", (i - self.first) * (FISH_SIZE + FISH_GAP), 0)
			end
		end
		self.fit = fit
	end
	function row:SetItems(items)
		self.items = items
		for i, data in ipairs(items) do
			self.buttons[i] = self.buttons[i] or CreateFishButton(self.Strip)
			SetFishButton(self.buttons[i], data)
		end
		for i = #items + 1, #self.buttons do
			self.buttons[i]:Hide()
		end
		self:Layout()
	end
	row.Prev:SetScript("OnClick", function()
		row.first = row.first - (row.fit or 1)
		row:Layout()
	end)
	row.Next:SetScript("OnClick", function()
		row.first = row.first + (row.fit or 1)
		row:Layout()
	end)
	row:SetScript("OnSizeChanged", function(self) if self.items then self:Layout() end end)
	row.items = {}
	return row
end

local function CreateTiles(parent)
	local list, x = {}, PAD
	for i, width in ipairs(TILE_WIDTHS) do
		local tile = CreateFrame("Frame", nil, parent)
		tile:SetSize(width, TILE_HEIGHT)
		tile:SetPoint("TOPLEFT", x, TILES_Y)
		x = x + width
		tile.Value = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
		tile.Value:SetPoint("TOP", 0, -2)
		tile.Value:SetWidth(width - 8)
		tile.Value:SetWordWrap(false)
		tile.Label = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		tile.Label:SetPoint("TOP", tile.Value, "BOTTOM", 0, -4)
		list[i] = tile
	end
	return list
end

local function Refresh()
	if not (page and page:IsShown()) then
		return
	end
	local packId = CurrentPack()
	FFF.ShowPackSkill(rankBar, packId)
	if dropdown.GenerateMenu then
		dropdown:GenerateMenu()
	end
	local zone = FFF:PickAtlasZone(false)
	tree.selected = zone
	tree:SetNodes(packId and FFF:GetAtlasNodes(packId, zone, state.open) or {})
	content:SetShown(zone ~= nil)
	if not zone then
		return
	end

	title:SetText(Map.GetMapName(zone) or tostring(zone))
	hereText:SetShown(zone == FFF:GetPlayerZone())
	for i, t in ipairs(FFF:GetAtlasTiles(zone, packId)) do
		tiles[i].Value:SetText(t[1])
		tiles[i].Label:SetText(t[2])
	end

	if mapView.shownZone ~= zone then
		mapView.shownZone = zone
		mapView:SetMapID(zone)
	end
	local visited = FFF:IsZoneVisited(zone)
	mapView:SetDimmed(not visited, L["Visit %s to unlock its fishing areas"]:format(Map.GetMapName(zone) or ""))
	mapView:SetPins(FFF:GetAtlasPins(zone, packId))
	mapView:SetPlayerShown(zone == FFF:GetPlayerZone())
	fishRow:SetItems(FFF:GetAtlasFishRow(zone, packId))
end
FFF.RefreshAtlas = Refresh

-- The current zone, picked and scrolled to (on opening, and on a zone change while open).
local function SelectHere()
	local zone = FFF:PickAtlasZone(true)
	Refresh()
	if zone and tree then
		tree:ScrollToID(zone)
	end
end

local function OnTreeClick(node)
	if node.landmass then
		return
	end
	if node.children then -- a zone: select it and open it, the others close (TreeList already flipped it)
		if node.zone == state.zone then
			state.open = not state.open
		else
			state.zone, state.open = node.zone, true
		end
		Refresh()
	elseif node.area then -- a found area: its pin's tooltip
		tree:SetSelected(node.id)
		local pin = mapView:GetPin(node.id)
		if pin then
			mapView:SetPulse(node.id)
			PinTooltip(pin, pin.data)
		end
	end
end

local function CreatePage(parent)
	page = CreateFrame("Frame", "XpieFFF_AtlasPage", parent)
	page:SetAllPoints(parent)
	page:Hide()

	rankBar, dropdown = FFF.CreateJournalTopRow(page, CurrentPack, function(id)
		state.pack, state.zone, state.open = id, nil, true
		Refresh()
	end)

	tree = TreeList:Create(page, {
		width = LIST_WIDTH,
		search = true,
		onClick = OnTreeClick,
		onToggle = function(node, collapsed)
			if node.landmass then
				Closed()[LandmassKey(node.landmass)] = collapsed or nil
			end
		end,
		onEnter = function(_, node)
			if node.area then
				mapView:SetPulse(node.id)
			end
		end,
		onLeave = function(_, node)
			if node.area then
				mapView:SetPulse(nil)
				GameTooltip:Hide()
			end
		end,
	})
	tree.frame:SetPoint("TOPLEFT", 5, -72)
	tree.frame:SetPoint("BOTTOMLEFT", 5, 5)

	content = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
	content:SetPoint("TOPLEFT", tree.frame, "TOPRIGHT", 2, 0)
	content:SetPoint("BOTTOMRIGHT", -5, 5)

	title = content:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	title:SetPoint("TOPLEFT", PAD + 4, TITLE_Y)
	hereText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	-- On the title's line, right-aligned 4 in from the map's right edge, as the title is 4 in from its left
	-- (Jeremy: "You are here" beside the name read oddly).
	hereText:SetPoint("BOTTOMRIGHT", title, "BOTTOMLEFT", MAP_WIDTH - 8, 1)
	hereText:SetText(L["Current zone"])

	tiles = CreateTiles(content)

	mapView = MapView:Create(content, {
		onPinEnter = function(pin, data)
			tree:SetHighlighted(data.id)
			PinTooltip(pin, data)
		end,
		onPinLeave = function()
			tree:SetHighlighted(nil)
			GameTooltip:Hide()
		end,
		onPinClick = function(_, data)
			tree:SetSelected(data.id)
			tree:ScrollToID(data.id)
		end,
	})
	mapView.frame:SetPoint("TOPLEFT", PAD, MAP_Y)
	mapView.frame:SetSize(MAP_WIDTH, MAP_HEIGHT)
	mapView.frame:Show()

	fishRow = CreateFishRow(content)
	fishRow:SetPoint("TOPLEFT", mapView.frame, "BOTTOMLEFT", 4, -PAD)
	fishRow:SetPoint("RIGHT", mapView.frame, "RIGHT", 0, 0)

	page:SetScript("OnShow", function()
		SelectHere()
		C_Timer.After(0, Refresh) -- the first time, the window gets its size only after OnShow
	end)
	page:SetScript("OnHide", function()
		mapView:SetPulse(nil)
	end)
	return page
end

---------------------------------------------------------------------------
-- Host: a tab on the Fishing window, after Collection
---------------------------------------------------------------------------

local function EnsureHost()
	if atlasTab then
		return
	end
	atlasTab = ProfessionTab:New({
		profession = FISHING_SKILL_LINE,
		name = L["Atlas"],
		createPage = CreatePage,
		opensTo = function() return FFF.db.settings.journal.page == "atlas" and "ours" or "native" end,
	})
end
-- Collection.lua's DB_READY handler runs first (loaded first), so its tab comes first.
FFF:On("DB_READY", EnsureHost)

-- Opens the Fishing window on the Atlas. Returns false when the window won't open.
function FFF:ShowAtlas()
	EnsureHost()
	return atlasTab:Open()
end

function FFF:IsAtlasShown()
	return page ~= nil and page:IsVisible() == true
end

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
FFF:On("ATLAS_FOUND", QueueRefresh)
FFF:On("ATLAS_VISITED", QueueRefresh)
FFF:On("core.ITEMS_LOADED", QueueRefresh)
FFF:On("ZONE_CHANGED", function()
	if page and page:IsShown() then
		SelectHere()
	end
end)
