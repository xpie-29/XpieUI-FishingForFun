# XpieUI: Fishing For Fun — Atlas Tab Handoff

**Status:** v1.2 plan, 2026-12-22 (Jeremy's reviews: no legends, landmass groups, native nested list, map zoom, fish row) · **Owner:** Jeremy · **For:** Claude Code
**Mockup:** https://claude.ai/artifact/Xhx1dCM36JSN3fLe77yXBv, artboard "Atlas tab – draft". It's interactive: hover a found area or its check mark. The map art there is a drawn stand-in for the zone's real map.
**Rules that apply:** Blizzard art only (Core design §1). Pages use the standard layout: title area across the top, a 274-wide left sidebar and the content area.

## 1. Purpose

Atlas helps the player find fish:
1. See which **zones** and which **fishing areas** in each zone they have and haven't fished.
2. See what each zone holds, and what they're still missing there.
3. See **where a Legendary is possible**.

## 2. Where it lives

- It is a **new bottom tab, "Atlas", after Collection** in the Fishing Journal window. It's a page of its own, not part of the Collection page.
- **Top row:**
  - The expansion dropdown and the skill bar, as on the Collection tab.
  - The dropdown picks which pack's zones are listed.
  - The skill bar shows that expansion's fishing skill.
- **On opening the tab**, and on `ZONE_CHANGED_NEW_AREA` while it's open:
  - If the player's current zone (`Map.GetZoneMapID(C_Map.GetBestMapForUnit("player"))`) is in the selected pack, select that zone and expand it in the sidebar.
  - Switch the dropdown to the current zone's pack if needed.
  - If the player is in a zone with no fish data, keep the last selection.

## 3. Data

### 3.1 Fishing areas: new pack data (Jeremy: data packs)

Each pack lists its zones' fishing areas:

```lua
-- XpieUI-FishingForFun-Classic/Waters.lua
waters = {
  [37] = { -- Elwynn Forest (zone map ID)
    { area = 87,  x = 0.54, y = 0.48, r = 0.05 },               -- Crystal Lake (AreaTable ID: name from the client)
    { area = 88,  x = 0.74, y = 0.40, r = 0.04 },
    { name = "Eastvale River", x = 0.83, y = 0.62, r = 0.08 },  -- a water with no subzone of its own: our name
  },
}
```

| Field | Meaning |
|---|---|
| `area` | AreaTable ID of the subzone. Show the name from `C_Map.GetAreaInfo(area)`, so it's in the client's language. |
| `name` | Only for a water with no subzone of its own (a river crossing several subzones, an unnamed lake). Goes through `L`. |
| `x`, `y` | The pin position on the zone map (0–1, the same space as `C_Map.GetPlayerMapPosition`). |
| `r` | Radius on the zone map for "fished here" by position. |

The examples above show the shape. **The IDs and positions are placeholders.**

**Building the Classic list:**
- About 70 zones at about 4 areas each, roughly 280 entries.
- Add `references/wago/AreaTable.csv` with `tools/fetch-wago.ps1`. Take candidate subzones of each zone whose names suggest water (Lake, River, Falls, Bay, Cove, Shore, Coast, Pond, Pool, Lagoon, Strand, Sound, Inlet, Beach, Harbor, Dock, Pier, Reach) and mark them for review.
- **Dev helper:** `/fff atlas mark [name]` adds an entry at the player's position to a dev table, and `/fff atlas export` prints the zone's list in pack format. With these, Jeremy can check and place pins in game. Leave the helper out of release builds.
- ~~Jeremy reviews each zone. The pack ships only reviewed zones.~~ **Changed (Jeremy, 2026-12-22): the hybrid.** Nothing a player wouldn't do in game, and no hand-walking every zone before it ships:
  - The pack's `Waters.lua` is generated (`luajit tools/atlas-candidates.lua classic waters`): each zone's subzones whose names are plainly water, stricter than the review list, with land like "Mirror Lake Orchard" left out. These have no `x`, `y`, `r`: they're found by subzone name. They count toward "found / total" and show as "not found yet" rows.
  - **Any other subzone you catch a fish in becomes an area of your own** (key `s<subzone>`), found with the same Alert. Some subzones have no AreaTable entry at all (Undercity's Canals), so the key is the game's subzone text.
  - **Pins:** at the pack's `x`, `y` when it has them, else where you first caught a fish in the area (`XpieFFF_DB.atlas.places`). Areas found from the saved spots (no position) get their pin at the next catch there.
  - `x`, `y`, `r` and `{ name = ... }` entries still work, for fixing a zone by hand with the dev helper.
  - **A catch with no subzone** (or only the zone's own name, as on a river away from towns) counts toward the zone's **"Open waters"** (key `o`), one per zone, with its pin at the first catch there (Jeremy, 2026-12-22: Eversong Woods' river at 43, 36 has no subzone).
  - A zone with no areas yet shows "No fishing areas found yet" instead of rows.

### 3.2 What catches need to record

- **Add the player position** to each catch: `catch.x`, `catch.y` from `C_Map.GetPlayerMapPosition(zoneMap, "player")`. This is nil in instances and wherever the API returns nothing.
- Confirm in the 12.1.7 API that the call works outside instances; if it's restricted, say so.
- A schema bump with a migration. Old catches have no position.

### 3.3 Saved data (account-wide, like the collection)

```lua
XpieFFF_DB.atlas = {
  visited = { [zoneMapID] = time },               -- unlocked by entering the zone
  found   = { [zoneMapID] = { [areaKey] = time } }, -- areaKey = "a<areaID>" or "n<index>"
}
```

- **A zone is visited** when the player enters it (`ZONE_CHANGED_NEW_AREA`, `PLAYER_ENTERING_WORLD`). It only counts if the zone is in an installed pack. **Backfill:** any zone in the saved catch spots counts as visited.
- **An area is found** on a fishing catch there. That's when either:
  - the catch's subzone text equals the area's `C_Map.GetAreaInfo(area)` name, or
  - the catch's `x, y` is within `r` of the area's position.
- **Backfill** from the saved spots, by subzone name.
- Fires `ATLAS_FOUND(zoneMapID, areaKey)`. **Decided (Jeremy, 2026-12-22):** an Alert in the middle of the screen (`Notify.Alert`): "New fishing area found: Crystal Lake".

### 3.4 Legendary possible (Jeremy: per zone)

- A zone has Legendaries possible when any fish in the selected pack lists it in `native`. That's the same rule as `FFF.IsNative`.
- Every **found** area in such a zone gets the orange ring. There's no change to the Legendary rules.

## 4. Sidebar: zone navigator (274 wide)

**Reuse the game's own nested list; don't design a new one (Jeremy).** The Journal already copies the Fishing window's crafting page, and its left column is where Blizzard's **recipe list** sits. That's a text tree with collapsible categories and indented rows, which is exactly this navigator. Build it from the same pieces:
- A `WowScrollBoxList` with a tree view: `CreateTreeDataProvider()`, `CreateScrollBoxListTreeListView` (indent per level).
- **Landmass and zone rows:** the recipe list's category row template (`ProfessionsRecipeListCategoryTemplate`, with its expand/collapse look and its gold or white text).
- **Fishing-area rows:** the recipe list's recipe row template (or its text and highlight textures, if the template pulls in recipe-only code).
- The search box at the top, as the recipe list has, filtering zones and found areas by name.
- **VERIFY** the template names and the tree view calls in the 12.1.7 source (Blizzard_Professions `ProfessionsRecipeList*`). If the templates can't be used outside the crafting page, copy their textures and fonts exactly instead.
- Put the finished piece in XpieUI: Core as `TreeList` next to `CollectionGrid`, since other family addons will want it (Core design: shared pieces live in Core). **Decided (Jeremy, 2026-12-22):** the embedded map goes in the core too, as `MapView` (§5.3), in the same core PR.

The rest of this section says **what** the rows show. The look is the recipe list's.

- **Header:** "Zones" with "9 / 31 visited" right-aligned.
- **Grouped by landmass, each a collapsible header row** with "visited / total zones" on the right. The current zone's landmass opens automatically, and the others remember open or closed in `settings.journal`.
  - **The landmass comes from the map data, never a hand-made list:** walk `C_Map.GetMapInfo(id).parentMapID` up until `mapType == Enum.UIMapType.Continent`. Then any landmass a pack's zones sit on shows up by itself, including Cataclysm's.
  - **Today's Classic pack**, checked against `references/wago/UiMap.csv`:
    - **Eastern Kingdoms:** 28 zones, including Kelp'thar Forest, Shimmering Expanse, Abyssal Depths, Twilight Highlands and Tol Barad Peninsula.
    - **Kalimdor:** 23 zones, including Mount Hyjal and Uldum.
    - **The Maelstrom:** Deepholm.
  - Zones within a landmass are in name order.
- **Zone row** (24 tall):
  - **Visited:** name in white, "found / total areas" on the right, for example "2 / 4".
  - **Current zone:** gold name and a small player-arrow mark.
  - **Not visited (Jeremy: greyed, named):** grey name and a small lock icon, no count. The tooltip says "Visit this zone to unlock its fishing areas."
- **Clicking a visited zone** selects it and expands it. Only one zone is expanded at a time. Clicking a not-visited zone selects it but shows the locked state (§5.4).
- **Area rows** (22 tall, indented under the zone with a thin guide line):
  - **Found:** a green check mark and the area name.
  - **Not found:** a grey dash and "not found yet" in grey italics. The real name stays hidden, so finding it is the game.
  - Order: found areas first, in the pack's order, then the not-found rows.
- **Hover a found area row:** highlight the row and **pulse the matching map pin**, scaling it 1.3× with a gold glow. Click to center the tooltip on the pin.
- The sidebar uses a ScrollBox. It scrolls the selected zone into view when it's chosen automatically.

## 5. Content area

### 5.1 Title line
The zone name (large, gold). "Current zone" at the right end of the same line when it's the player's zone (Jeremy, 2026-12-22; was "You are here" after the name). Nothing else: **no "Legendaries possible" text** (Jeremy). The orange rings on the map say it.

### 5.2 Stats: 4 evenly spaced tiles, light and not nerdy

| Tile | Shows |
|---|---|
| fish caught | `caught / total` species for this zone, for example "3 / 5" |
| fishing areas found | `found / total`, for example "2 / 4" |
| catches here | total fish caught in this zone (account-wide) |
| most caught | the species' short name (no "Raw", as on Trophies) and "most caught · 61". A dash before any catch. |

### 5.3 Map
- **Reuse the game's map canvas, as the Battlefield Map and the Flight Map do:** a frame built on `MapCanvasMixin` with its scroll container, `SetMapID(zoneMapID)`. That gives the zone's own map art, zoom, panning, edge clamping and pin pools for free. Add our pins with a data provider (`MapCanvasDataProviderMixin`, pins from `MapCanvasPinMixin`). **VERIFY** the template names in the 12.1.7 source (Blizzard_MapCanvas, Blizzard_BattlefieldMap). If it can't be embedded, build the same behavior by hand, as below.
- **Zoom (Jeremy, "like the minimap"):**
  - Opens **fitted to the frame**: the whole zone fills the map area. That's also the **minimum** zoom, so you can never zoom out past the map's edges into empty space.
  - **Mouse wheel zooms in and out in steps** toward the cursor, like the minimap's zoom levels. About 4 steps from "fit" to the maximum, each about 1.25× the last.
  - **Maximum zoom:** the map art at its native size (texture scale 1.0), so it never looks blurry. For a zone map about 1002 wide in a frame about 624 wide, fit is about 0.62, so the steps are about 0.62 → 0.78 → 0.97 → 1.0.
  - **Drag to pan** while zoomed, always clamped to the map's edges.
  - Selecting another zone resets to fit.
- **Pins only for found areas:**
  - a green check mark inside a round map-pin ring
  - the ring is **Legendary orange** in a §3.4 zone and the **standard brown map-pin ring** elsewhere
  - use Blizzard atlases for the ring and check mark (for example a checkmark atlas and the map pin border); **VERIFY** the names in UiTextureAtlasMember.csv
  - pins keep their screen size when the map zooms (canvas pins do this when set to scale with the map's inverse zoom)
- **Hover a pin:** highlight the matching sidebar row and show a tooltip with the area name, "Legendaries possible here" in orange (if so), and your catches there. Click a pin to select its row.
- **Hover a sidebar area row:** pulse its pin. If the pin is outside the zoomed view, pan to it.
- **The player's arrow** shows on the map when viewing the current zone.
- **No legend on or under the map** (Jeremy). Players learn that an orange ring means Legendaries are possible from the pin's tooltip.
- Not-found areas get **no pin**. The sidebar's "not found yet" rows are the hint.

### 5.4 Fish here (one row under the map)
A label, **"Fish here"**, then one icon for every species the pack lists for this zone. The data comes from the Collection, which already knows each fish's zones and your catches by zone.

| State | Icon |
|---|---|
| **Never caught anywhere** | the **question mark icon** (`QUESTION_MARK_ICON`, faded), exactly as the Collection shows an uncollected fish |
| **Caught, but not in this zone** | the fish's real icon, **desaturated** (greyed) |
| **Caught in this zone** | the fish's real icon in **full color** |

- **Native here** (a Legendary is possible for it in this zone): an orange border, with no caption. The tooltip says it.
- **Tooltip: the very same one as the Collection's fish cells.** Call the Collection's function, don't copy it: the item tooltip when caught, `FFF:GetMysteryTooltip` lines when not. Add one line: "Caught in this zone: N" or "Not caught in this zone yet".
- **Click:** opens the Collection tab on that fish.
- **Many fish:** icons 30 px with 6 gaps, so about 17 fit across. Past that, the row scrolls sideways with small arrows; no second row.
- **Confirmed (Jeremy, 2026-12-22):** on a new character, every icon starts as a question mark. "Greyed" is the middle state for fish caught elsewhere.

### 5.5 Other states
- **A zone not visited:** the map is desaturated and darkened, with a centered line: "Visit [zone] to unlock its fishing areas". The stats show dashes. The fish row still shows, using the §5.4 states (a fish caught elsewhere is greyed, one never caught is a question mark), so the player can see what the zone holds before going.
- **A zone with no areas yet** (none in the pack, none of your own): the map shows with no pins, the areas tile shows "–", and the sidebar shows "No fishing areas found yet".

## 6. Done when

- **Entering a zone** unlocks it, and opening Atlas there selects and expands it.
- **Fishing in a listed area** marks it found, and its check mark appears on the map.
- **Hovering** connects a row and its pin both ways.
- **Orange rings** appear only in zones where a Legendary is possible. Other found areas get the brown ring.
- **Pull request screenshots:** the current zone with some areas found, a not-visited zone, and a zone with no area list.
- **Zoom:** the map opens fitted, won't zoom out past fit or in past native size, and panning never shows space outside the map.
- **Tests on the harness:**
  - found by subzone name and found by position
  - visited and found backfill from saved spots
  - the stat numbers
  - sidebar order: landmasses (from the map parents), zones, then found before not found; Deepholm lands under The Maelstrom
  - the Legendary-zone rule
  - the position recorded on catches
  - the three fish-row states (question mark, greyed, full color)

## 7. Verified against the 12.1.7 UI source (2026-12-22, Gethe/wow-ui-source `live` = 12.1.7 (71586))

**Zone list (TreeList, core):**
- The recipe list is in `Blizzard_ProfessionsTemplates` (load on demand), not Blizzard_Professions. Its list and recipe-row
  mixins call `C_TradeSkillUI` and fire Professions `EventRegistry` events: **don't inherit them**. Copy the look.
- Header rows (landmass, zone): inherit **`ListHeaderVisualTemplate`** + `ListHeaderMixin` (Blizzard_SharedXML, always
  loaded): atlas `common-button-list-collapseExpand` (highlight ADD 0.4), `common-button-list-plus` / `-minus` on the
  right (CollapseButtonTemplate, 20 x 20, RIGHT -6), `Game15Font_Shadow`, gold, white on hover. Row 25 (20 + 5 padding).
- Leaf rows (areas): own Button, 20 tall; label `GameFontHighlight_NoShadow` ~21 in; `Professions_Recipe_Hover`
  (HIGHLIGHT, alpha 0.5, CENTER 0,-1, atlas size) and `Professions_Recipe_Active` (OVERLAY 2) for selected. Text color
  `PROFESSION_RECIPE_COLOR` (a C_UIColor database color; read its RGB in game). Click sound
  `SOUNDKIT.UI_90_BLACKSMITHING_TREEITEMCLICK`.
- Container: `Professions-background-summarylist`, NineSlice `InsetFrameTemplate`, `SearchBoxTemplate` (20 tall,
  TOPLEFT 13,-8), `WowScrollBoxList` 8,-35 to -20,5, `MinimalScrollBar`.
- View: `CreateScrollBoxListTreeListView(10, 5, 5, 0, 5, 1)`; `CreateTreeDataProvider()` (there is no
  CreateTreeListDataProvider); `node:Insert`, `node:ToggleCollapsed()`, `SetCollapsed`; template per node via
  `view:SetElementFactory`. Blizzard's search is server-side: ours filters in Lua and rebuilds the provider.
- Check in game: the atlas sizes (`C_Texture.GetAtlasInfo`) and that the hover/active atlases fit our row width.

**Map (MapView, core):**
- `MapCanvasFrameTemplate` (mixin `MapCanvasMixin`) with a child `MapCanvasFrameScrollContainerTemplate` (parentKey
  ScrollContainer), as `BattlefieldMapFrame` does. Blizzard_MapCanvas is load on demand but loads with the world map;
  load it (`C_AddOns.LoadAddOn`) before creating the frame. Use our own frame only: never touch `WorldMapFrame`.
- OnLoad as BattlefieldMap: `SetShouldZoomInOnClick(false)`, `SetShouldPanOnClick(false)`,
  `SetShouldNavigateOnClick(false)`, `SetShouldZoomInstantly(true)` (instant zoom keeps the point under the cursor).
- Zoom levels come from `ScrollContainer:CreateZoomLevels()`; `baseScale` there is the fit scale. Override it on our
  instance: levels from `baseScale` up by ~1.25x to 1.0 (native size), strictly increasing; one level if fit >= 1.
  Wheel steps with the default FULL mode. Panning needs scale > baseScale; clamping to the edges is built in.
  Size the frame before `SetMapID`; call `OnFrameSizeChanged()` on resize.
- Pins: an XML virtual template whose mixin includes `MapCanvasPinMixin` (AcquirePin needs a template; no
  OnEnter/OnLeave scripts: use OnMouseEnter/OnMouseLeave/OnClick). `SetScalingLimits(1, 1, 1)` keeps screen size.
  Register a frame level with `GetPinFrameLevelsManager():AddFrameLevel(...)`.
- Player arrow: `GroupMembersDataProviderMixin` (a native UnitPositionFrame; addon-safe), party and raid sizes 0,
  frame level `PIN_FRAME_LEVEL_GROUP_MEMBER`.
- Atlas candidates (exist in 12.1.7; pick by eye in game): ring `UI-QuestPoi-QuestNumber` (standard) and
  `UI-QuestPoiLegendary-QuestNumber` (orange), 32; check `common-icon-checkmark`, `UI-QuestTracker-Tracker-Check`,
  `checkmark-minimal`; lock `QuestSharing-Padlock`, `LFG-lock`; "you are here" `Waypoint-MapPin-Tracked`.

**Catch position:** `C_Map.GetPlayerMapPosition(uiMapID, "player")` has no SecretReturns or restriction flag in 12.1.7
(MapDocumentation.lua); it returns nil (Nilable), expected inside instances. Store nil then. Confirm in game.

**Two tabs of ours:** the core's `ProfessionTab` "opens to" logic assumes one tab of ours; Atlas as a second tab
needs that fixed in the same core PR.
