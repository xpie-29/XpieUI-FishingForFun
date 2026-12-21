-- Fake WoW API for running the core addon outside the game.
-- Usage: local H = dofile("harness.lua"); H.Load(root) ... (see tests)
local H = {
	clock = 1000000, gtime = 0,
	bindings = {}, timers = {}, tickers = {}, frames = {},
	chat = {}, logText = nil, logShown = false,
	mv = { swim = false, fly = false },
	pos = { y = 0, x = 0, instance = 0 },
	cvars = { SoftTargetInteract = "1", SoftTargetInteractRange = "10" },
	map = 37,          -- C_Map.GetBestMapForUnit("player")
	lootItem = 6303,   -- item in loot slot 1 (slot 2 is coins)
	lootQty = 1,
	enchants = {},     -- [inventorySlot] = TemporaryItemEnchantInfo
	skills = {},       -- [skillLineID] = ProfessionInfo
}
H.FISHING_TOOL_SLOT = 28

-- Fake client item data: [itemID] = { classID, subclassID }.
-- 6303 Raw Slitherskin Mackerel and 6291 Raw Brilliant Smallfish are cooking trade goods
-- (and in the Classic pack); 45198 Weeds is junk; 41812 Barrelhead Goby is a fish no
-- loaded pack knows.
H.itemClass = { [6303] = { 7, 8 }, [6291] = { 7, 8 }, [45198] = { 15, 0 }, [41812] = { 7, 8 }, [2589] = { 7, 5 } }

-- Fake maps: 469 New Tinkertown (micro) sits in 27 Dun Morogh (zone) in 13 Eastern Kingdoms.
H.maps = {
	[13] = { mapType = 2, parentMapID = 947, name = "Eastern Kingdoms" },
	[27] = { mapType = 3, parentMapID = 13, name = "Dun Morogh" },
	[469] = { mapType = 5, parentMapID = 27, name = "New Tinkertown" },
	[37] = { mapType = 3, parentMapID = 13, name = "Elwynn Forest" },
	[48] = { mapType = 3, parentMapID = 13, name = "Loch Modan" },
}

local function noop() end
-- Child fields addon code sets on its frames: nil until set (every other key is a no-op method).
local CHILD_FIELDS = {}
for _, k in ipairs({ "Name", "Left", "Right", "Middle", "Inset", "Icon", "Border", "Glow", "Highlight", "Selected",
	"Sub", "Background", "Hover", "Count", "Status", "Text", "Stripe", "Bar" }) do
	CHILD_FIELDS[k] = true
end
local function NewFrame(_, name, parent, template)
	local f = { events = {}, scripts = {}, shown = true, name = name, parent = parent or false, level = 1 }
	function f:GetParent() return self.parent or nil end
	function f:SetFrameStrata(strata) self.strata = strata end
	function f:GetFrameStrata() return rawget(self, "strata") or "MEDIUM" end
	function f:SetFrameLevel(n) self.level = n end
	function f:RegisterEvent(e) self.events[e] = true end
	f.RegisterUnitEvent = f.RegisterEvent
	function f:UnregisterEvent(e) self.events[e] = nil end
	function f:SetScript(k, fn) self.scripts[k] = fn end
	f.hooks = {}
	function f:HookScript(k, fn) self.hooks[k] = fn end
	f.attrs = {}
	function f:SetAttribute(k, v) self.attrs[k] = v end
	function f:GetAttribute(k) return self.attrs[k] end
	function f:GetName() return name end
	function f:Show()
		self.shown = true
		if name == "XpieFFF_LogFrame" then H.logShown = true end
		if self.scripts.OnShow then self.scripts.OnShow(self) end
	end
	function f:Hide()
		self.shown = false
		if name == "XpieFFF_LogFrame" then H.logShown = false end
		if self.scripts.OnHide then self.scripts.OnHide(self) end
	end
	function f:IsShown() return self.shown end
	function f:IsVisible() return self.shown end
	-- Check buttons: .checked, set by SetChecked or by a test before calling OnClick.
	function f:SetChecked(v) self.checked = v end
	function f:GetChecked() return self.checked == true end
	function f:CreateFontString()
		local fs = {}
		function fs:SetText(t) self.text = t; H.logText = t end
		function fs:GetStringHeight() return 100 end
		-- fs.points[point] = { relativeTo, relativePoint }
		fs.points = {}
		function fs:SetPoint(point, rel, relPoint) self.points[point] = { rel, relPoint } end
		function fs:ClearAllPoints() self.points = {} end
		function fs:SetJustifyH(j) self.justify = j end
		function fs:SetShown(v) self.shown = v and true or false end
		function fs:Show() self.shown = true end
		function fs:Hide() self.shown = false end
		return setmetatable(fs, { __index = function() return noop end })
	end
	-- Textures answer any call except text ones, so a texture used as a font string errors like in game.
	function f:CreateTexture()
		return setmetatable({ isTexture = true }, { __index = function(_, k)
			if k == "SetText" or k == "SetFontObject" then return nil end
			return noop
		end })
	end
	function f:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
	function f:GetFrameLevel() return self.level end
	function f:GetWidth() return 300 end
	function f:GetHeight() return 400 end
	if template == "ButtonFrameTemplate" then
		f.Inset = NewFrame()
		local border = NewFrame(nil, nil, f)
		border.level = 510
		f.CloseButton = NewFrame(nil, nil, border)
		f.CloseButton.level = 512
	end
	f.template = template
	function f:SetupMenu(fn) self.menu = fn end
	-- Blizzard's profession skill bar: H.rankBarInfo is the last profession info it showed.
	if template == "ProfessionsRankBarTemplate" then
		function f:Update(info) H.rankBarInfo = info end
		f.ExpansionDropdownButton = NewFrame()
	end
	H.frames[#H.frames + 1] = f
	if name then _G[name] = f end -- named frames are globals, as in game
	-- Child fields addon code sets itself (and Inset, which only ButtonFrameTemplate has) start out nil.
	return setmetatable(f, { __index = function(_, k)
		if CHILD_FIELDS[k] then return nil end
		return noop
	end })
end

_G.CreateFrame = NewFrame
_G.UIParent = {}
_G.time = function() return H.clock end
_G.GetTime = function() return H.gtime end
_G.C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
_G.C_Spell = { GetSpellName = function(id) return (id == 131474 or id == 131476 or id == 999) and "Fishing" or "Other" end }
_G.C_Map = {
	GetBestMapForUnit = function() return H.map end,
	GetMapInfo = function(id)
		local m = H.maps[id]
		return m and { mapID = id, mapType = m.mapType, parentMapID = m.parentMapID, name = m.name }
	end,
}
_G.C_Item = {
	GetItemInfoInstant = function(item)
		local id = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
		local class = H.itemClass[id] or { 15, 0 }
		return id, "", "", "", 134400, class[1], class[2]
	end,
	-- 11th return: vendor sell price (H.sellPrice[id], else 0).
	GetItemInfo = function(id)
		return "Fish" .. id, "|Hitem:" .. id .. "|h[Fish" .. id .. "]|h", nil, nil, nil, nil, nil, nil, nil, nil, H.sellPrice[id] or 0
	end,
	GetItemIconByID = function() return 134400 end,
	GetItemNameByID = function(id) return "Fish" .. id end,
	GetItemQualityByID = function(id) return H.quality[id] or 1 end,
	RequestLoadItemDataByID = noop,
	GetItemCount = function(id) return H.bags[id] or 0 end,
	IsEquippableItem = function(id) return H.equippable[id] == true end,
}
-- Auto-lure fakes: H.bags[itemID] = count, H.equipped[slot] = itemID, H.cooldowns[itemID] = { start, duration }.
H.bags, H.equipped, H.equippable, H.cooldowns = {}, {}, {}, {}
H.quality, H.sellPrice = {}, {}
-- The game's color picker: H.colorPicker is the info it was opened with; H.PickColor(r, g, b) picks.
_G.ColorPickerFrame = {
	SetupColorPickerAndShow = function(_, info) H.colorPicker = info end,
	GetColorRGB = function() return H.pickedColor[1], H.pickedColor[2], H.pickedColor[3] end,
}
function H.PickColor(r, g, b)
	H.pickedColor = { r, g, b }
	H.colorPicker.swatchFunc()
end
_G.GetInventoryItemID = function(_, slot) return H.equipped[slot] end
_G.C_Container = { GetItemCooldown = function(id) local c = H.cooldowns[id] or { 0, 0 }; return c[1], c[2], true end }
-- A press of the fishing key: the cast button's PreClick hook on key down (the secure action
-- itself isn't simulated; tests send the spell events it would cause).
function H.PressKey()
	local button = H.CastButton()
	if button.hooks.PreClick then button.hooks.PreClick(button, "LeftButton", true) end
	if button.hooks.PreClick then button.hooks.PreClick(button, "LeftButton", false) end
end
function H.CastButton()
	for _, f in ipairs(H.frames) do
		if f.name == "XpieFFF_CastButton" then return f end
	end
end
_G.ITEM_QUALITY_COLORS = { [1] = { hex = "|cffffffff" } }
_G.C_Timer = {
	After = function(_, fn) H.timers[#H.timers + 1] = fn end,
	NewTicker = function(interval, fn)
		local t = { fn = fn, interval = interval }
		function t:Cancel() self.cancelled = true end
		H.tickers[#H.tickers + 1] = t
		return t
	end,
}
_G.Enum = { LootSlotType = { Item = 1 }, UIMapType = { Zone = 3 }, TooltipDataType = { Item = 0 },
	ItemClass = { Weapon = 2 }, ItemWeaponSubclass = { Fishingpole = 20 } }
_G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) H.tooltipPostCall = fn end }
_G.UnitFullName = function() return "Tester", "TestRealm" end
_G.INVSLOT_MAINHAND = 16
_G.C_PaperDollInfo = {
	GetInventorySlotInfo = function(name)
		if name == "FishingToolSlot" then return H.FISHING_TOOL_SLOT end
		error("unknown slot " .. name)
	end,
	GetTemporaryEnchantmentInfo = function(slot) return H.enchants[slot] end,
}
-- UI plumbing the windows use; the tests read window data through FFF functions instead.
local function Stub() return setmetatable({}, { __index = function() return noop end }) end
-- A list view that runs the real element factory and initializers, recycling frames per template
-- last-in-first-out like Blizzard's pools. H.listRows: { extent, frame } of the last data set.
_G.CreateScrollBoxListLinearView = function()
	local view, pools, used = {}, {}, {}
	function view:SetElementFactory(fn) self.factory = fn end
	-- One template for every row: the same as a factory that always picks it.
	function view:SetElementInitializer(template, init)
		self.factory = function(factory) factory(template, init) end
	end
	function view:SetElementExtent(extent) self.extent = function() return extent end end
	function view:SetElementExtentCalculator(fn) self.extent = fn end
	function view:SetDataProvider(provider)
		for _, entry in ipairs(used) do
			table.insert(pools[entry.template], entry.frame)
		end
		used = {}
		H.listRows = {}
		for i, data in ipairs(provider.rows) do
			self.factory(function(template, init)
				pools[template] = pools[template] or {}
				local frame = table.remove(pools[template]) or NewFrame(nil, nil, nil, template)
				init(frame, data)
				used[#used + 1] = { template = template, frame = frame }
				H.listRows[i] = { extent = self.extent(i, data), frame = frame, data = data }
			end, data)
		end
	end
	return setmetatable(view, { __index = function() return noop end })
end
-- A grid view: H.gridCells holds { frame, data } of its last data set (frames recycled, like the list).
-- H.gridStride: columns of the last grid made; H.gridCellSize: { w, h }; H.gridSpacing: { h, v }.
_G.CreateScrollBoxListGridView = function(stride, _, _, _, _, hSpacing, vSpacing)
	H.gridStride, H.gridSpacing = stride, { hSpacing, vSpacing }
	local view, pool, used = {}, {}, {}
	function view:SetElementSize(w, h) H.gridCellSize = { w, h } end
	function view:SetElementInitializer(_, init) self.init = init end
	function view:SetDataProvider(provider)
		for _, frame in ipairs(used) do pool[#pool + 1] = frame end
		used = {}
		H.gridCells = {}
		for i, data in ipairs(provider.rows) do
			local frame = table.remove(pool) or NewFrame()
			self.init(frame, data)
			used[#used + 1] = frame
			H.gridCells[i] = { frame = frame, data = data }
		end
	end
	return setmetatable(view, { __index = function() return noop end })
end
_G.ScrollUtil = { InitScrollBoxListWithScrollBar = noop }
-- hooksecurefunc(table, method, fn): fn runs after the method, with the same arguments.
_G.hooksecurefunc = function(t, name, fn)
	local original = t[name]
	t[name] = function(...)
		local a, b, c, d = original(...)
		fn(...)
		return a, b, c, d
	end
end
-- GameTooltip: H.tooltip holds the lines of the last tooltip shown.
_G.GameTooltip = setmetatable({
	SetOwner = function() H.tooltip = {} end,
	SetText = function(_, text) H.tooltip = { text } end,
	AddLine = function(_, text) H.tooltip[#H.tooltip + 1] = text end,
	SetItemByID = function(_, id) H.tooltip = { "item:" .. id } end,
}, { __index = function() return noop end })
_G.GameTooltip_Hide = noop
H.loadedAddons = {}
C_AddOns.IsAddOnLoaded = function(name) return H.loadedAddons[name] == true end

-- The game's Fishing window (ProfessionsFrame), loaded on demand: enough of its tab system for
-- the Collection tab. H.professionID is the profession it shows (Fishing's child line by default).
function H.MakeProfessionsFrame()
	_G.ProfessionsRankBarMixin = {} -- Blizzard_ProfessionsTemplates loads with the window
	local pf = NewFrame(nil, "ProfessionsFrame")
	pf.shown = false
	pf.tabs, pf.elements, pf.tabShown, pf.recipesTabID, pf.tab = {}, {}, {}, 1, false
	pf.CraftingPage = NewFrame()
	function pf.CraftingPage:GetDesiredPageWidth() return 942 end
	pf.TabSystem = {
		SetTabShown = function(_, id, shown) pf.tabShown[id] = shown end,
		Layout = noop,
	}
	function pf:AddNamedTab(name, page)
		self.tabs[#self.tabs + 1] = name
		self.elements[#self.tabs] = page
		return #self.tabs + 1 -- tab 1 is Blizzard's Journal
	end
	function pf:GetTab() return self.tab or nil end
	function pf:SetTab(id)
		self.tab = id
		for tabID, page in pairs(self.elements) do
			if tabID + 1 == id then page:Show() else page:Hide() end
		end
		local page = self.elements[id - 1]
		self.width = page and page:GetDesiredPageWidth() or self.CraftingPage:GetDesiredPageWidth()
	end
	-- H.professionUnknown: the first moments of the first open, before the window has its profession.
	function pf:GetProfessionInfo()
		if H.professionUnknown then return nil end
		return { professionID = H.professionID or 2592, parentProfessionID = (H.professionID or 2592) == 2592 and 356 or nil }
	end
	function pf:UpdateTabs()
		if not self.shown then return end
		for id in pairs(self.elements) do self.tabShown[id + 1] = true end
		self:SetTab(self.tab or self.recipesTabID)
	end
	return pf
end
_G.CreateDataProvider = function(t) return { rows = t } end
_G.ScrollBoxConstants = { RetainScrollPosition = true }
_G.C_Texture = { GetAtlasInfo = function() return nil end }
_G.ButtonFrameTemplate_HideButtonBar = noop
-- Fonts: H.fonts[name] records the last SetFont size.
H.fonts = {}
local function FakeFont(name)
	return { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end, CopyFontObject = noop,
		SetFont = function(_, _, size) if name then H.fonts[name] = size end end }
end
_G.GameFontNormal, _G.GameFontHighlight = FakeFont(), FakeFont()
_G.CreateFont = FakeFont
-- Settings API: H.settings[variable] = { get, set, default }; H.settingsCategory once registered.
H.settings = {}
_G.MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
_G.CreateSettingsListSectionHeaderInitializer = function(name) return { header = name } end
H.settingsButtons = {}
_G.CreateSettingsButtonInitializer = function(name, text, click) H.settingsButtons[name] = click; return {} end
_G.Settings = {
	VarType = { Boolean = "boolean", Number = "number", String = "string" },
	-- H.settingsOptions[variable]: the dropdown's choices, as { value, label }
	CreateDropdown = function(_, variable, options)
		H.settingsOptions = H.settingsOptions or {}
		H.settingsOptions[variable] = options()
	end,
	CreateControlTextContainer = function()
		local data = {}
		return { Add = function(_, value, label) data[#data + 1] = { value = value, label = label } end, GetData = function() return data end }
	end,
	RegisterVerticalLayoutCategory = function(name)
		return { name = name, GetID = function() return 77 end }, { AddInitializer = noop }
	end,
	RegisterVerticalLayoutSubcategory = function(parent, name)
		H.settingsPages = H.settingsPages or {}
		H.settingsPages[#H.settingsPages + 1] = name
		local id = 100 + #H.settingsPages
		return { name = name, parent = parent, GetID = function() return id end }, { AddInitializer = noop }
	end,
	RegisterProxySetting = function(_, variable, _, _, default, get, set)
		H.settings[variable] = { get = get, set = set, default = default }
		return variable
	end,
	CreateCheckbox = noop,
	CreateSlider = noop,
	CreateSliderOptions = function() return { SetLabelFormatter = noop } end,
	RegisterAddOnCategory = function(category) H.settingsCategory = category end,
	OpenToCategory = function(id) H.openedCategory = id end,
}
-- H.spellsKnown[spell]: known spells (recipes); H.recipesLearned[spell]: learned per the Cooking window.
H.spellsKnown, H.recipesLearned = {}, {}
_G.C_SpellBook = { IsSpellKnown = function(spell) return H.spellsKnown[spell] == true end }
_G.C_TradeSkillUI = {
	GetProfessionInfoBySkillLineID = function(line) return H.skills[line] end,
	GetRecipeInfo = function(spell) return { recipeID = spell, learned = H.recipesLearned[spell] == true } end,
	-- Opening loads the window code (ADDON_LOADED) the first time, then shows it.
	OpenTradeSkill = function(line)
		H.openedTradeSkill = line
		if H.noFishing then return false end
		if not _G.ProfessionsFrame then
			_G.ProfessionsFrame = H.MakeProfessionsFrame()
			H.loadedAddons.Blizzard_Professions = true
			H.Event("ADDON_LOADED", "Blizzard_Professions")
		end
		local opening = not ProfessionsFrame.shown
		ProfessionsFrame.shown = true
		if opening and ProfessionsFrame.hooks.OnShow then ProfessionsFrame.hooks.OnShow(ProfessionsFrame) end
		ProfessionsFrame:UpdateTabs()
		return true
	end,
	CloseTradeSkill = function() ProfessionsFrame:Hide() end,
}
_G.date = os.date
_G.UISpecialFrames = {}
_G.InCombatLockdown = function() return H.combat == true end
_G.ClearOverrideBindings = function() H.bindings = {} end
-- Groups and chat: H.inParty, H.inInstanceGroup, H.inGuild; H.sent = { { text, chatType } }.
_G.LE_PARTY_CATEGORY_HOME, _G.LE_PARTY_CATEGORY_INSTANCE = 1, 2
_G.IsInGroup = function(category)
	if category == 2 then return H.inInstanceGroup == true end
	return H.inParty == true
end
_G.IsInGuild = function() return H.inGuild == true end
H.sent = {}
_G.C_ChatInfo = _G.C_ChatInfo or {}
_G.C_ChatInfo.SendChatMessage = function(text, chatType) H.sent[#H.sent + 1] = { text = text, chatType = chatType } end
-- The player's own bindings and action bars: H.actionButtons = { { action = slot, bindingAction = cmd } },
-- H.actions[slot] = { type, id }, H.macroSpells[index] = spellID, H.keyBindings[cmd] = { key1, key2 }.
H.actionButtons, H.actions, H.macroSpells, H.keyBindings = {}, {}, {}, {}
_G.ActionBarButtonEventsFrame = { ForEachFrame = function(_, fn) for _, b in ipairs(H.actionButtons) do fn(b) end end }
_G.GetActionInfo = function(slot) local a = H.actions[slot]; if a then return a[1], a[2] end end
_G.GetMacroSpell = function(index) return H.macroSpells[index] end
_G.GetBindingKey = function(cmd) local k = H.keyBindings[cmd]; if k then return k[1], k[2] end end
_G.GetNumBindings = function() local n = 0; for _ in pairs(H.keyBindings) do n = n + 1 end; return n end
_G.GetBinding = function(i)
	local n = 0
	for cmd, k in pairs(H.keyBindings) do
		n = n + 1
		if n == i then return cmd, "CAT", k[1], k[2] end
	end
end
_G.SetOverrideBindingClick = function(_, _, key, btn) H.bindings[key] = "CLICK " .. btn end
_G.SetOverrideBinding = function(_, _, key, cmd) H.bindings[key] = cmd end
H.subzone = "Lakeshire"
_G.GetSubZoneText = function() return H.subzone end
_G.GetZoneText = function() return "Redridge" end
_G.IsFishingLoot = function() return true end
_G.GetNumLootItems = function() return 2 end
_G.GetLootSlotType = function(i) return i == 1 and 1 or 2 end
_G.GetLootSlotLink = function() return "|Hitem:" .. H.lootItem .. "::|h[x]|h" end
_G.GetLootSlotInfo = function() return nil, nil, H.lootQty end
_G.GetLootSourceInfo = function() return "GameObject-0-1-2-3-35591-0001" end
_G.GetCVar = function(n) return H.cvars[n] end
_G.C_CVar = { GetCVar = function(n) return H.cvars[n] end, SetCVar = function(n, v) H.cvars[n] = v end }
_G.IsSwimming = function() return H.mv.swim end
_G.IsFlying = function() return H.mv.fly end
_G.UnitPosition = function()
	if H.pos.none then return nil end
	return H.pos.y, H.pos.x, 0, H.pos.instance
end
_G.SlashCmdList = {}
_G.strsplit = function(sep, s)
	local out = {}
	for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%-", "%%-")) do out[#out + 1] = part end
	return unpack(out)
end
_G.print = function(...)
	local line = table.concat({ ... }, " ")
	H.chat[#H.chat + 1] = line
	if H.verbose then io.write(line, "\n") end
end

-- Core files in TOC order, then the Classic pack (a separate addon with its own namespace).
local function ReadToc(path)
	local list = {}
	for line in io.lines(path) do
		line = line:gsub("\r$", "")
		if line ~= "" and not line:find("^##") then
			list[#list + 1] = (line:gsub("\\", "/"))
		end
	end
	return list
end

-- Loads (or reloads, keeping SavedVariables) the addon, like a login or /reload.
function H.Load(root)
	H.frames, H.bindings, H.timers, H.tickers = {}, {}, {}, {}
	H.logShown = false
	_G.XpieUI_Slash = nil -- globals start empty after a reload
	_G.ProfessionsFrame, H.loadedAddons, _G.ProfessionsRankBarMixin, H.rankBarInfo = nil, {}, nil, nil
	for k, v in pairs(_G) do
		if type(k) == "string" and k:find("^XpieFFF_") and type(v) == "table" and v.scripts then _G[k] = nil end
	end
	H.settingsPages = nil
	local ns = {}
	for _, f in ipairs(ReadToc(root .. "/XpieUI_FishingForFun.toc")) do
		assert(loadfile(root .. "/" .. f))("XpieUI_FishingForFun", ns)
	end
	if not H.noPacks then
		local pack = root .. "/../XpieUI_FishingForFun_Classic/"
		local packNs = {}
		for _, f in ipairs(ReadToc(pack .. "XpieUI_FishingForFun_Classic.toc")) do
			assert(loadfile(pack .. f))("XpieUI_FishingForFun_Classic", packNs)
		end
	end
	H.FFF, H.ef = ns.FFF, H.frames[1]
	H.Event("ADDON_LOADED", "XpieUI_FishingForFun")
	H.Event("PLAYER_ENTERING_WORLD")
	H.RunTimers()
	return H.FFF
end

function H.Event(ev, ...) H.ef.scripts.OnEvent(H.ef, ev, ...) end
function H.RunTimers() local t = H.timers; H.timers = {}; for _, fn in ipairs(t) do fn() end end
function H.Slash(msg) SlashCmdList.XPIEFFF(msg) end
function H.Xui(msg) SlashCmdList.XPIEUI(msg) end

-- Advances game time by n * 0.2 s and runs live tickers whose interval has elapsed.
function H.Step(n)
	for _ = 1, n or 1 do
		H.gtime = H.gtime + 0.2
		for _, t in ipairs(H.tickers) do
			if not t.cancelled then
				t.acc = (t.acc or 0) + 0.2
				if t.acc + 1e-9 >= t.interval then
					t.acc = 0
					t.fn()
				end
			end
		end
	end
end

-- Seconds of wall clock and ticker time together.
function H.Wait(seconds)
	for _ = 1, math.floor(seconds / 0.2 + 0.5) do
		H.clock = H.clock + 0.2
		H.Step(1)
	end
end

function H.Cast(id)
	H.Event("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", id or 131476)
end
function H.Reel()
	H.Event("UNIT_SPELLCAST_CHANNEL_STOP", "player", "guid", 131476)
	H.Event("LOOT_READY", true)
	H.Event("LOOT_CLOSED")
end
function H.LastChat() return H.chat[#H.chat] or "" end

return H
