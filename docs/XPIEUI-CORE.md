# XpieUI Core: what moves out of Fishing For Fun, and how the two talk

Handoff from the Fishing For Fun project to the family core addon. Core repo:
`C:\Users\xanec\Documents\Projects\XpieUI-Core` (README only, 2026-12-21). Fishing For Fun repo:
`C:\Users\xanec\Documents\Projects\XpieUI-FishingForFun` (branch `phase-2-classic-journal`; the files named
below are in `XpieUI-FishingForFun/` and `tools/`). Nothing has moved yet: Fishing For Fun keeps working on
its own until the core ships what it needs. Xpie's decisions are at the end.

## What the core is for

Code, look and data that more than one XpieUI addon needs. One copy, one place to fix it, the same feel in
every addon. Anything about fish, fishing sessions, records, lures or the collection stays in Fishing For
Fun.

## What could move

### 1. Code libraries

| Piece | Today (file) | In the core |
|---|---|---|
| `/xui` slash router | `Libs/XpieUI_Slash.lua` (copied into every addon) | Owned by the core. Addons call `XpieUI.Slash:Register("fff", title, handler)`; the copies go away. |
| Addon object: events + message bus | `Core.lua` (`RegisterEvent`, `On`, `Fire`, `Print`, `Debug`, `IsSecret`) | `XpieUI:NewAddon(...)` gives each addon the same event and message methods, the chat prefix and debug switch. |
| Saved data: defaults and schema migrations | `Database.lua` (`ApplyDefaults`, `Migrate`) | A helper that takes the addon's defaults and migration table. |
| Settings pages | `Options.lua` (`Proxy`, `Header`, sliders, dropdowns, checkboxes) | One **XpieUI** entry in Options > AddOns with every family addon as a page under it, built with the same helpers. |
| Text and formatting | `Core.lua` `FormatDuration`, `Records.lua` dates, the color picker wrapper in `Options.lua` | Shared formatters and a color setting helper. |
| Item info cache | `Collection.lua` `ItemName` + the batched `ITEM_INFO_RECEIVED` refresh | One cache: ask for a name, get a callback when it arrives. |
| Keys and combat safety | `OneKey.lua` (`NormalizeKey`, override bindings queued until combat ends) | Shared: any addon that binds a key needs both. |
| Localization | `Locales/Locales.lua` (the `L` table with fallback) | The same `L` setup per addon. |

### 2. UI pieces (the family look)

| Piece | Today | Why share |
|---|---|---|
| Stats-pane rows: section headers, every-other-row stripes, "Label: value" left-justified, a value pinned right (`+5`) | `LogWindow.lua` | The fishing log's look, reusable for any panel of stats. |
| Window chrome: position saved, lock, resize grip, font sizes, line spacing | `LogWindow.lua`, `Options.lua` | Every family window should move, lock and size the same way. |
| Toy Box-style collection grid and striped list column | `Collection.lua` | Other collections (any profession) can reuse it. |
| A tab of our own on a Blizzard window (+ "Opens to" setting) | `Collection.lua` (Professions window: `AddNamedTab`, the `UpdateTabs` hook, waiting for the profession) | Any profession addon in the family could add pages the same way. This took the most debugging; worth having once. |
| Blizzard's skill bar on our pages | `Collection.lua` (`ProfessionsRankBarTemplate`, lifted out of BACKGROUND) | Same. |

### 3. Data

| Data | Today | In the core |
|---|---|---|
| Zone to expansion map (206 zones), expansion names | `Data/Zones.lua` `ZONE_EXPANSION` | Useful to any addon that cares where you are. |
| Skill line per expansion | `Data/Zones.lua` `FISHING_SKILL_LINES` | Generalize to every profession: `PROFESSION_SKILL_LINES[professionID][expansion]` (Cooking's lines are already found by the recipe build). |
| Map helpers | `GetZoneMapID`, `GetMapName` | Shared. |

Stays here: fish, weights, records, sessions, lures, tackle, recipes, status, the log's content.

### 4. Dev tooling (in the core repo, used by every addon repo)

- `tools/fetch-wago.ps1` and the CSV reader in the build scripts.
- `tools/test/harness.lua`: the fake WoW API (frames, settings, professions window, bindings, timers). Every
  family addon can run its tests on it, and a fix to a fake helps all of them.

## How the core and Fishing For Fun find and talk to each other

1. **Load order.** Fishing For Fun's TOC lists the core: `## Dependencies: XpieUI-Core` (the core is
   required, see Decisions). The game loads the core first.
2. **One global.** The core creates one table, `XpieUI`, with a version: `XpieUI.API = 1` (raised only when
   something changes that addons rely on).
3. **Register.** Each addon introduces itself as its first line of code:
   `local FFF = XpieUI:NewAddon("fff", { title = "XpieUI: Fishing For Fun", needs = 1, savedVariables = "XpieFFF_DB" })`.
   If the core is older than `needs`, or lacks a lib in `libs` (every lib the addon uses, with its minimum
   version; core `Addon` v2), that addon doesn't start (saying so in chat only with `/xui debug` on, since
   core #10) (no half-working state, no Lua error): each of its files after `Core.lua` begins with
   `if not FFF then return end`, before it looks up a lib.
4. **Libraries by name and version.** `XpieUI:Lib("Slash", 1)` returns the library if it's at least that
   version. Same idea as LibStub, but inside the family.
5. **Messages across addons.** The message bus becomes family-wide with a prefix per addon:
   `FFF:Fire("CATCH", catch)` reaches other XpieUI addons as `"fff.CATCH"`. A future addon (a family
   minimap button, a "today" panel) can listen without knowing Fishing For Fun's code.
6. **Public API.** Fishing For Fun's API (`API.lua`, the `XpieFFF` global for data packs) is registered with
   the core too: `XpieUI:GetAddon("fff").api`. Data packs keep calling `XpieFFF.RegisterPack`.
7. **Settings.** The core owns the **XpieUI** category in Options > AddOns. Fishing For Fun adds its pages
   under it (see "Settings layout" below). `/xui fff` still opens them.
8. **Family-wide settings**, if wanted: one place for things every addon shares (a debug switch, maybe a
   font or accent color), in the core's own saved data.

## Moving over, step by step

1. Core ships the slash router, addon object and message bus, saved-data helper, settings helpers, and the
   test harness. Fishing For Fun switches to them and deletes its copies. Behavior stays the same; the tests
   prove it (they'd load the core first).
   **Built** (branch `core-step1-foundation`, with the core's `xpie-29/fff-step1-fixes`): Fishing For Fun runs
   on `XpieUI:NewAddon` and the core's DB, Settings, Slash, Locale, Format, ItemCache, Keys (key names) and
   Style (the log's fonts) libs; its settings sit under XpieUI; the tests run on the core's harness. The one-key
   binding logic stays here (it's tuned for fishing: cast/reel states, extra fishing keys, soft-target CVars).
2. UI pieces: stats-pane rows and window chrome, then the collection grid and the Blizzard-tab host.
   **2a built** (branch `core-step2a-log-ui`, with the core's `xpie-29/fff-step2a-ui`): the fishing log's window is
   the core's `Window` and its sections list the core's `StatsList`. The log keeps its content, skill bar, spot
   title, travel checkbox and font settings.
   **2b built** (branch `core-step2b-journal-ui`, with the core's `xpie-29/fff-step2b-journal-ui`): the journal's list
   column and slot grid are the core's `CollectionGrid`, its skill bar `RankBar`, its tab on the Fishing window
   `ProfessionTab` (its own-window option is gone). The journal keeps its data, card,
   expansion dropdown and category buttons. Step 2 is done.
   **3 built** (branch `core-step3-data`, with the core's `xpie-29/fff-step3-data`): zones and every profession's
   skill line per expansion are the core's data (`Map`, `Professions`; its `tools/build-data.lua`).
   `Data/Zones.lua`, `GetZoneMapID` and `GetMapName` are gone from here.
   **Journal cards** (branch `journal-guide-cards`, with the core's `xpie-29/fff-guide-card`): the card window is
   the core's `GuideCard`, a field-guide page on Blizzard's quest parchment. The journal keeps the card's data.
3. Data: zones and expansions, generalized skill lines.

Each step is a branch and PR in each repo, with `/reload` vs restart noted (adding the core is a restart).

## Settings layout: what Blizzard's Options > AddOns allows

Checked against the 12.1.7 UI source (`Blizzard_Settings_Shared`: `Blizzard_Settings.lua`,
`Blizzard_CategoryList.lua`, `Blizzard_Category.lua`):

- **Pages nest to any depth.** `Settings.RegisterVerticalLayoutSubcategory(parent, name)` makes a page under
  a page; the AddOns list builds its tree recursively (`CreateSection` calls itself, indenting 10 per level)
  and each page with children gets an expand arrow. So XpieUI > Fishing For Fun > Fishing Log works natively.
- **No tabs inside a page.** A vertical-layout page is one list: section headers
  (`CreateSettingsListSectionHeaderInitializer`), checkboxes, sliders, dropdowns, buttons, top to bottom.
  Tabs would need a canvas page (`RegisterCanvasLayoutCategory`: any frame we build), i.e. custom UI, which
  Xpie doesn't want.
- So the layout is pages for the big parts and headers within a page:

```
Options > AddOns
  XpieUI                      core page: family-wide settings (debug, font, ...)
    Fishing For Fun           main fishing settings (fishing key, auto-lure, ...)
      Fishing Log             headers: Window, Fonts, Spot title, Catches
      Fishing Journal         headers: Window, Collection
      Other
    (next XpieUI addon)
```

Fishing For Fun already builds the inner three pages this way today (as subcategories of its own top-level
category); moving under XpieUI means its top page becomes a subcategory of the core's.

## Decisions (Xpie, 2026-12-21)

1. **The core is required.** Every family addon lists `## Dependencies: XpieUI-Core`; CurseForge installs it
   automatically. No fallback copies in the addons.
2. **One settings interface, Blizzard's own.** Everything stays in the game's Options > AddOns menu (no
   custom settings windows), so settings are easy to find. The core has the **XpieUI** page with the
   family-wide settings; each addon is a page under it, its own parts as pages under that, headers within
   (layout above).
3. **Family-wide settings: prepare for them.** Debug and font to start; the rest isn't known yet, so the
   core keeps a place for family settings (its own saved data, its XpieUI page) that's easy to add to.
4. **Dev tooling lives in the core repo** (`tools/`: the wago fetch and CSV reader, the test harness).
5. **Each new addon is developed in parallel with what it needs from the core.** When an addon needs
   something shared, it's built in the core at the same time, not copied into the addon first.

6. **Names.** The core's addon folder is `XpieUI-Core` and its title (TOC `## Title`) is **"XpieUI: Core"**.
   Every family addon's title follows the same pattern, "XpieUI: <Name>": this one is
   **"XpieUI: Fishing For Fun"** (its Classic data pack: "XpieUI: Fishing For Fun - Classic"). Fishing For
   Fun's folders are `XpieUI-FishingForFun` and `XpieUI-FishingForFun-Classic` (renamed from the underscore
   style 2026-12-21, before publishing): family folders use hyphens, `XpieUI-<Name>`. Since 2026-12-22 the packs
   are inside the addon: one folder, `XpieUI-FishingForFun`, one line in the AddOns list.

Still to settle when the core starts: how the other repos use the core's tooling (a git submodule, or a
path to the core repo next to them: all XpieUI repos sit in `C:\Users\xanec\Documents\Projects\`).
