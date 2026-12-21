# XpieUI Core: what moves out of Fishing For Fun, and how the two talk

A proposal for the family core addon (`XpieUI-Core`, still empty: README only, 2026-12-21). Nothing has
moved yet. Fishing For Fun keeps working on its own until the core ships what it needs.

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

1. **Load order.** Fishing For Fun's TOC lists the core: `## Dependencies: XpieUI_Core` (required) or
   `## OptionalDeps: XpieUI_Core` (optional, see open decisions). Either way the game loads the core first.
2. **One global.** The core creates one table, `XpieUI`, with a version: `XpieUI.API = 1` (raised only when
   something changes that addons rely on).
3. **Register.** Each addon introduces itself as its first line of code:
   `local FFF = XpieUI:NewAddon("fff", { title = "XpieUI - Fishing For Fun", needs = 1, savedVariables = "XpieFFF_DB" })`.
   If the core is older than `needs`, it says once in chat which addon needs a newer core, and that addon
   doesn't start (no half-working state).
4. **Libraries by name and version.** `XpieUI:Lib("Slash", 1)` returns the library if it's at least that
   version. Same idea as LibStub, but inside the family.
5. **Messages across addons.** The message bus becomes family-wide with a prefix per addon:
   `FFF:Fire("CATCH", catch)` reaches other XpieUI addons as `"fff.CATCH"`. A future addon (a family
   minimap button, a "today" panel) can listen without knowing Fishing For Fun's code.
6. **Public API.** Fishing For Fun's API (`API.lua`, the `XpieFFF` global for data packs) is registered with
   the core too: `XpieUI:GetAddon("fff").api`. Data packs keep calling `XpieFFF.RegisterPack`.
7. **Settings.** The core owns the **XpieUI** category in Options > AddOns. Fishing For Fun adds its pages
   (main, Fishing Log, Fishing Journal, Other) under it. `/xui fff` still opens them.
8. **Family-wide settings**, if wanted: one place for things every addon shares (a debug switch, maybe a
   font or accent color), in the core's own saved data.

## Moving over, step by step

1. Core ships the slash router, addon object and message bus, saved-data helper, settings helpers, and the
   test harness. Fishing For Fun switches to them and deletes its copies. Behavior stays the same; the tests
   prove it (they'd load the core first).
2. UI pieces: stats-pane rows and window chrome, then the collection grid and the Blizzard-tab host.
3. Data: zones and expansions, generalized skill lines.

Each step is a branch and PR in each repo, with `/reload` vs restart noted (adding the core is a restart).

## Open decisions (Jeremy)

1. **Required or optional core?** Required: simpler code, one more addon to install (CurseForge installs
   it automatically as a dependency). Optional: every addon keeps a small fallback copy of what it uses.
   My suggestion: required.
2. **One XpieUI settings category** for the whole family, with each addon as a page under it?
3. **Family-wide settings** (debug, font, accent color): wanted now, later, or never?
4. **Where dev tooling lives:** the core repo, used by the others as a submodule or a copy?
5. **Name of the core's folder and TOC title:** `XpieUI_Core` / "XpieUI - Core"?
