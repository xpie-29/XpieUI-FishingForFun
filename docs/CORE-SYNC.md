# XpieUI-Core sync

Which XpieUI-Core version Fishing For Fun has caught up with. Core repo:
`C:\Users\xanec\Documents\Projects\XpieUI-Core` (github.com/xpie-29/XpieUI-Core); what moves there and how the two
talk: `docs/XPIEUI-CORE.md`.

Last reviewed core commit: `4e36d10` (core PR #34 merged: Xpie in place of the owner's real name in comments and docs; nothing to adopt)

## How to catch up

1. `sh tools/core-changes.sh` lists the core's new commits on main and the files they changed (exit 1: none).
2. Read them (and the core's changelog / handoff docs). For each: does Fishing For Fun use it, need to change for
   it (a raised API version, a renamed call), or still carry its own copy that can now go?
3. Do that work on a branch here, like any other change.
4. Update the commit above to the newest core commit reviewed, with a one-line note of what was adopted.

## Adopted from the core

- Step 1 (core `835a20a`, plus core PR #2 `e2f064a`: ItemCache hears
  `ITEM_DATA_LOAD_RESULT`, Style v2 `GetBaseSize`, two harness fakes): `XpieUI:NewAddon`, DB, Settings (pages
  under XpieUI), Slash (`/xui`), Locale, Format, ItemCache, Keys.NormalizeKey, Style (log fonts), the test
  harness, the link script, the wago fetch and the CSV reader. Fishing For Fun's copies are gone.
- Step 2a (core PR #3, `9d8eeca`): `Window` and `StatsList`. The fishing log's window chrome and sections list are
  the core's.
- Step 2b (core PR #4, `1e2f2fc`): `CollectionGrid`, `RankBar`, `ProfessionTab`. The journal's list, grid, skill
  bar and Fishing window tab are the core's (its own-window option was then removed here; `Window` v2 unused).
- Step 3 (core PR #5, `f52b7b1`): `Map` and `Professions`, with the zone and skill-line data. Fishing For Fun's
  `Data/Zones.lua`, `GetZoneMapID`, `GetMapName` and fishing skill-line table are gone.
- Core PR #10 (`ad7c078`, "no XpieUI in game"): `addon:Print` and `XpieUI.Say` have no prefix (system chat lines),
  `/xui list` names addons without "XpieUI: ", and the "needs a newer XpieUI: Core" line shows only with debug on.
  Test updated. Core PRs #6 (NewAddon `libs`), #7 (`GuideCard`) and #9 (`Settings` v2, `Notify`) go in with Fishing
  For Fun PRs #8, #10 and #11.
- Core PR #11 (`fec5aea`): `Notify` v2, `Notify.ItemToast` (the game's loot toast with our label). Phase 3a
  (PR #13) toasts new personal bests and Epic/Legendary specimens with it; Core.lua's libs list asks for Notify 2.
- Core PR #21 (`2274022`): `Map` 2 (`GetContinentMapID`, the Atlas's landmass groups) and the harness's
  `C_Map.GetPlayerMapPosition` and `C_Map.GetAreaInfo` fakes. Fishing For Fun asks for `Map` 2.
- Core PR #22 (`d007c96`): `TreeList` (with a leaf `mark`), `MapView` (the core's first XML file), two
  `ProfessionTab` tabs on one profession; harness map canvas fakes, `LoadAddOn`, XML skipped, every `HookScript`
  hook kept. The Atlas page (`AtlasPage.lua`) asks for TreeList 1 and MapView 1.
- Core PR #23 (`3aa0670`): MapView's canvas gets the `BorderFrame` Blizzard's canvas needs (the Atlas errored on
  opening the Fishing window without it); the harness requires it too. No change here.
- Core PR #24 (`64729ed`): TreeList's `ScrollToID` passed the no-animation flag as the scroll offset (the Atlas
  errored on opening); the harness now has the game's `ScrollBoxConstants` and checks the offset. No change here.
- Core PR #25 (`c9b51a1`): TreeList 2, in the Auction House's category list look (Xpie); `mark` removed. The
  Atlas asks for TreeList 2 (Core.lua, AtlasPage.lua). The harness now records texture atlases and shown states.
- Core PR #26 (`c6fff1b`): TreeList draws its level 1 and 2 bars and their select and highlight art in three
  pieces, so only their middles stretch. No API change (still TreeList 2); it lets the Atlas list be 240 wide.
  The harness answers GetAtlasInfo from `H.atlasInfo`.
- Core PR #27 (`eb87ea8`): TreeList bars stop at their row and each row draws the shadow of the bar above (even gaps,
  as the Auction House's); level 3's highlight shows its whole fade. No API change; nothing to adopt.
- Core PR #28 (`c2e3e1d`): TreeList bar pieces aren't snapped to the pixel grid (the last uneven gaps). Nothing to
  adopt.
- Core PR #29 (`1232f4e`): reverts #28. Measured in game, unsnapped pieces made the gaps worse (14 of 25 with a faint
  line, against 4 of 28 snapped).
- Core PR #30 (`e026a56`): MapView gets the world map's own coordinates panel (WorldMapCoordsPanelTemplate) at its
  bottom left (68, 2), shown per the player's Interface options. Fishing For Fun: nothing to change; the Atlas map
  has it. Nothing of ours sits in the map's lower left. Not yet seen in game (Xpie's core was on main when tested).
- Core PR #31 (`3f5a75c`): CollectionGrid's collected border goes 1 (at 42) below the icon's center, as Blizzard's
  collection button does (its window sits above the art's middle), so icons no longer sit low; TreeList's background is
  Professions-background-summarylist (the Auction House's has its own art at the bottom). Nothing to adopt.
- Core PR #32 (`ad44629`): CollectionGrid's selected glow draws under the border (ARTWORK 1), so the border frames it
  (above it, it painted over the border's uneven rim). Nothing to adopt.
- Core PR #33 (`12773a9`): RankBar's ShowSkillLine treats an unlearned line (0/0) as no data: hidden, returns false
  (Blizzard's bar drew it all white with its flare off the end). Fixes the Collection and Atlas skill bar on
  expansions you haven't learned. Nothing to adopt.
- Core PR #34 (`4e36d10`): "Xpie" in place of the owner's real name in comments, docs and the core's CHANGELOG.md. Text only;
  nothing to adopt.
