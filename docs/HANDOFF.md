# XpieUI – Fishing For Fun: Build Handoff

Planning handoff for Claude Code. Written 2026-12-20 from a planning session with Xpie.
Read this whole file before writing code. Anything marked **VERIFY** must be checked in-game or
against current docs before you build on it. Don't guess.

## Where we are (2026-12-22, read this first in a new session)

- **Phase 3b is merged** (PR #14, 2026-12-22): ranks, titles, the Trophies page (Legendary trophy rows approved in
  game), the log's rank bar and "+N XP", the toast movers, the "Trophies, ranks and titles" switch. 501 checks pass
  (`luajit tools/test/test.lua XpieUI-FishingForFun`).
- **Phase 4 (Extras) is removed from scope** (Xpie, 2026-12-22): no events reminder, no catch value or
  Auctionator. Nothing had been built for it.
- **Every phase is merged; the addon stays local for now** (Xpie, 2026-12-22). No public release until the
  core and a full set of XpieUI addons are ready to go out together; CurseForge/Wago is a future step, not the next
  one. Ready for it: the packaging dry run passed (PR #21: hand-written `CHANGELOG.md`, Atlas dev helpers left out of
  the zip; DEV.md "Packaging"). Left for release day: the projects (the core first), project IDs in the TOCs, an
  upload token, a tag-triggered packaging workflow, then tags. Meanwhile, as Xpie fishes: the zones marked "zones
  unconfirmed" in `tools/packs/`, and The Frozen Sea `/dump` check.
- **One addon** (Xpie, 2026-12-22): the eleven packs moved inside it (`XpieUI-FishingForFun/Packs/`), one TOC, one
  line in the AddOns list, same behavior. In-game test: DEV.md "In-game test (one addon)".
- **Done: all eleven packs (Phase 5).** The Atlas was the last Fishing For Fun feature before them (Xpie).
  - **Midnight** (first, Xpie's pick; then the rest in release order): branch `midnight-pack`. 37 fish from the
    client tables (20 launch fish; 17 from The Coiled Isle, 12.1.0), zones from wow-professions.com and
    warcraft.wiki.gg (sources in `tools/packs/midnight.lua`). Waters generated (12). Tests: section 42. In-game
    test: DEV.md "In-game test (Midnight pack)". Map check done: Zul'Aman 2437, outside Silvermoon 2395.
  - **The other nine** (Xpie, 2026-12-22, during server maintenance): branch `more-packs`, stacked on
    `midnight-pack`. The Burning Crusade to The War Within, each named with the game's `EXPANSION_NAMEn`. Fish
    drafted from the client tables, zones from warcraft.wiki.gg item pages (sources and what was left out, and why,
    in each `tools/packs/<pack>.lua`). Tests: section 43 (all eleven packs). In-game test: DEV.md "In-game test (expansion
    packs)".
- **Done: the Atlas tab** (`docs/Atlas-Tab-Handoff.md`, v1.2 plus decisions and research in its §7). PR #16 merged
  (`e5008f5`, 2026-12-22) after every in-game check passed (DEV.md "In-game test (Atlas page)"), with the map
  coordinates (core PR #30) checked against the world map. A new pack needs its `Waters.lua`:
  `luajit tools/atlas-candidates.lua <pack> waters` (the folder comes from the pack source, as for build-pack). Its history:
  1. **Done** (`c55738f`, `33abe98`): catch position (schema 6), visited zones and found areas with backfill,
     `Waters.lua`, the `/fff atlas` dev helper (DEV.md "Atlas: placing fishing areas"), and Xpie's zone
     checklist `docs/Atlas-Classic-Review.md` (52 zones). Core PR #21 (`Map` 2, harness fakes) is **merged** (`2274022`; Orca
     worktree `C:\Users\xanec\orca\workspaces\XpieUI-Core\atlas-pieces`, branch `xpie-29/atlas-pieces`):
     the local core checkout must be pulled to it before testing in game or running the tests.
  2. **Merged:** core PR #22 (`d007c96`): `TreeList`, `MapView`,
     two `ProfessionTab` tabs. Fishing For Fun PR #16 is the Atlas tab.
  3. **Built, in screenshot rounds:** the Atlas page (`AtlasPage.lua`, tests in test.lua section 41). Done and
     approved in game (2026-12-22): the zone list in the Auction House look, 240 wide (`/fff atlas widths`
     measured every zone and subzone in the game: at 168, 84 zone names were cut; at 240 all fit), its bars in three
     pieces with even gaps, the map at 674 x 449. Still to check in game: a zone not visited, a zone with mapped
     fishing areas (found and not found), the pins and atlas art (ring, check, lock, player mark), zoom and drag, the
     fish row's border art. Then merge PR #16. Test steps: DEV.md "In-game test (Atlas page)".
  4. **Fishing areas, the hybrid** (Xpie, 2026-12-22, Atlas-Tab-Handoff.md §3.1): `Waters.lua` is generated
     from the client tables (129 water-named subzones in 41 zones); any other subzone you catch fish in is added
     as your own (Undercity's Canals has no AreaTable entry at all); pins go at the first catch. No zone needs
     hand review to ship.
- **Core:** main is at `12773a9` (PRs #21 to #33 merged; #29 reverts #28; #30 adds map coordinates; #31 grid border and list background; #32 selected glow under the border; #33 no rank bar for an unlearned line); nothing pending. `docs/CORE-SYNC.md` is
  current.
- **Test steps:** "In-game test (ranks and titles, Phase 3b)" in `docs/DEV.md`. Trophies page design and its
  revisions: `docs/Trophies-Page-Handoff.md`.
- **Lesson from this phase:** for an in-game layout change, measure the game's own template geometry before
  changing anything, make one measured change per round, and never enlarge text Xpie asked to fit.

Update or remove this section when the state changes.

---

## 1. What we're building

A **retail WoW fishing addon**, for Xpie's own use first and probably published on CurseForge later.
It turns fishing into a personal collection-and-records game, plus one-key fishing.

- Inspired by *The Fishing Log* (WoW: Forever) and the one-key flow in *Forever Fishing* (WoW: Forever).
- It is **not** a port or clone of either. Both are "All Rights Reserved": use them only as behavior
  references. Never copy their code, art, names or formulas into this repo.
- Look and feel follow **Xpie's own vision**. Build clean, skinnable placeholder UI and leave the final
  aesthetics to him. Don't commit to a visual style on your own.
- **Solo only.** No competitions, tournaments, leaderboards, realm sharing or addon messaging.

Because it will probably be published, build to a publishable standard from the start: clean structure,
no hardcoded personal paths, an options panel, and localization-ready strings (`L["..."]`).

---

## 2. Scope

### Must (v1)
1. **Session log** (compact window shown while fishing): catches, weights, fish/hour, session time,
   haul total, spots ranked for this session. Starts on the first cast and ends after inactivity or manually.
2. **Journal** (full window): a collection of every fish, organized by expansion data pack.
   Caught/uncaught, where to find each fish, your stats per fish.
3. **Personal records**: heaviest fish per species and per spot/zone, with date.
4. **Tooltips** on fish items: your personal best, the species weight range, times caught, and best specimen tier.
5. **One-key cast and reel**: one keybind casts and then reels in (see §5).

### Should
6. **Specimens**: each catch rolls a tier using WoW's quality ladder and colors:
   Common → Uncommon → Rare → Epic → Legendary. This is the addon's own roll, separate from the fish
   item's real quality. Legendary is only possible in the species' native waters.
7. **Ranks and titles**: real-world-style angler ranks and Legendary-based titles. Full spec in §10.
   Keep names and thresholds in a single editable data table.

### Out of scope
Daily bounties, made-up "feeding frenzies", and anything social or multiplayer. That includes chat
announcements of any kind, even in your own chat window (removed 2026-12-21).
Also removed by Xpie (2026-12-22): the **fishing events reminder** in the journal, and **catch value** (value
per fish, gold per hour, Auctionator prices). No Auctionator dependency of any kind.

---

## 3. Architecture: core plus data packs (BtWQuests-style)

One repo, one addon folder; the packs are inside it (Xpie, 2026-12-22: they were separate addons until then):

```
XpieUI-FishingForFun/            (repo root)
├─ XpieUI-FishingForFun/         the addon: logic, UI, SavedVariables, public API
│  └─ Packs/<Expansion>/         data packs, Classic (with Cataclysm) to Midnight, loaded from the addon's TOC
├─ docs/                         this handoff, data notes, decisions
├─ tools/                        scripts that build data tables from wago.tools exports
├─ references/                   gitignored: dev-only notes, screenshots, exports
└─ .pkgmeta                      packager config (one folder)
```

- The **core** knows nothing about specific fish. It exposes a registration API, for example
  `FFF.RegisterPack(packInfo)` and `FFF.RegisterFish(packId, fishTable)`, and handles unknown fish
  gracefully: it still logs them, with a default size class.
- **Data packs** are pure data plus one registration call, and depend on the core. Mark them
  `LoadOnDemand` with `LoadWith` the core, or load them all if that's simpler at first. Pick one approach and document it.
- The old world is post-Cataclysm on retail, so **Vanilla + Cata = one pack**. The first pack covers the
  Eastern Kingdoms and Kalimdor zones plus the Cataclysm zones.
- **TOC interface number:** **VERIFY** the current retail build (`/dump select(4, GetBuildInfo())`) and use it.

### Fish data shape (draft — refine it)
```lua
[itemID] = {
  sizeClass = "small" | "medium" | "large" | "huge",
  weight    = { min = 0.4, max = 3.2 },   -- lb, addon-invented
  native    = { [mapID]=true, ... },      -- where Legendary specimens can appear
  zones     = { [mapID]=true, ... },      -- where it's known to be caught (seeded, then learned)
  pools     = { "Oily Blackmouth School", ... }, -- optional
  junk      = false,
}
```
Names and icons come from the client (`C_Item`) at runtime. Don't store localized names.

---

## 4. Data sourcing

- **Item lists, IDs and zones:** Blizzard client tables from **wago.tools** (DB2 exports), processed by a
  script in `tools/` into Lua tables. Save the raw exports in `references/`.
- **Wowhead:** fine for looking things up by hand. **Do not bulk-scrape it.** Its terms restrict automated
  harvesting, and its drop rates are its own crowd-sourced data.
- **Our own logging:** the core records every catch (item, mapID, subzone, pool name if any). Over time
  this produces real zone and pool data and observed catch rates. Provide a `/fff export` dump so
  learned data can go back into the packs.
- **Weights are invented.** Set them by size class with sensible real-world-ish ranges. Use a skewed
  distribution so heavy fish are rare. Document the formula in `docs/` so it stays consistent across packs.

---

## 5. One-key cast and reel

Target behavior (modeled on Forever Fishing): press the key to cast; when the bobber splashes, press the
same key to reel in. Normal bindings come back when fishing ends.

- Retail already has native bindings for this: **Settings → Keybindings → Better Fishing → Cast /
  Interact**. Reeling in uses soft-target Interact on the bobber. **VERIFY** the current native options
  and build on them instead of fighting them.
- Expected approach: an owner frame plus a `SecureActionButtonTemplate` that casts Fishing.
  - Idle: `SetOverrideBindingClick(owner, true, KEY, button)` → cast.
  - While the fishing channel is active: `SetOverrideBinding(owner, true, KEY, "INTERACTTARGET")` → reel in.
  - Clear with `ClearOverrideBindings(owner)` when fishing mode ends.
  - Bindings can't change in combat: check `InCombatLockdown()` and defer or disable.
- A "fishing mode" toggle (manual, or automatic when a fishing pole is equipped) controls when the override is active.
- Optional, later: a pre-cast step that equips fishing gear and applies a lure.
- Must work with a mouse button or modifier combination, not just Space. Provide a fallback jump binding if the key is Space.

---

## 6. Catch detection (VERIFY all against the current API)

- Fishing cast: `UNIT_SPELLCAST_CHANNEL_START/STOP` for `player`, filtered to fishing spell IDs.
  Retail has several; build the list carefully.
- Loot: `LOOT_READY`/`LOOT_OPENED` with `IsFishingLoot()`, then read the slots (`GetLootSlotLink`, quantity).
  `GetLootSourceInfo` may help identify pool objects.
- Location: `C_Map.GetBestMapForUnit("player")` + `GetSubZoneText()`.
- Midnight's combat "secret values" restrictions shouldn't affect any of this, but confirm.

---

## 7. SavedVariables (draft)

- `XpieFFF_DB` (account): settings, learned zone and pool data, records, journal collection.
- `XpieFFF_CharDB` (character): per-character session history only. Rank, titles, citations and records are account-wide in `XpieFFF_DB`.
- Include a `schemaVersion` and a migration function from the start.

---

## 8. Build order

**Phase 0 – Scaffolding**
- Repo layout above, TOCs, `.pkgmeta`, `.gitignore` (already ignores `references/`).
- Dev loop: directory junctions from the repo addon folders into `_retail_/Interface/AddOns`
  (e.g. `mklink /J`). Document it in `docs/DEV.md`. Don't hardcode Xpie's install path in code.
- Slash commands: `/fff` (help), `/fff log`, `/fff journal`, `/fff export`.

**Phase 1 – The core loop**
- Catch detection → session model → SavedVariables.
- One-key cast and reel.
- A rough session log window.
- ✅ Done when Xpie can fish with one key and see a live log that survives `/reload`.

**Phase 2 – First data pack and journal**
- `tools/` script plus Classic (Vanilla + Cata) pack.
- Journal window, personal records, item tooltips.

**Phase 3 – The game layer**
- Weight formula, specimen tiers (with native-water Legendary), ranks and titles (placeholder names).

**Phase 4 – Extras: removed from scope** (Xpie, 2026-12-22; see §2 "Out of scope"). The numbering stays.

**Phase 5 – More packs**
- One expansion at a time. Midnight is a strong second pack (see D2).

**Phase 6 – Publish polish**
- Options panel, localization, edge cases, CurseForge page. Check the name (see D4).

Work on a branch per phase and open a PR for Xpie to review. Keep commits small.

---

## 9. Open decisions for Xpie

- **D1 – Auctionator: WITHDRAWN** (Xpie, 2026-12-22). Catch value is out of scope, so there is no Auctionator
  dependency, optional or otherwise.
- **D2 – Native systems: DECIDED.** Our systems run **beside** Blizzard's, never over them. Never override,
  replace, hide, restyle or compete with a built-in system: Midnight's Anglin' Score and fishing journal, the native
  Fishing Journal, achievements, or titles. Our weights, specimens and ranks are our own layer. Don't reuse names of
  existing in-game fishing titles or achievements. Showing a native value read-only (e.g. in a tooltip) is fine,
  as long as it's clearly labeled as Blizzard's.
- **D3 – Ranks and titles: DECIDED.** See §10. Rank and titles are **account-wide** (one angler career across all characters, Warband-style).
- **D4 – Public name: DECIDED.** Display name **"XpieUI: Fishing For Fun"** (TOC `## Title`; the family
  pattern is "XpieUI: <Name>", 2026-12-21; the packs are inside it since 2026-12-22, so it's the only name in the AddOns list); folder and
  SavedVariables prefix `XpieUI-FishingForFun` / `XpieFFF_`. Note: a WoW: Forever-only addon called
  "Fishing's Fun" exists. The XpieUI prefix and retail flavor keep them distinct. Always show the full name, never just "Fishing For Fun".

---

## 10. Progression spec: ranks and titles (Phase 3)

Modeled on real-world US state **angler recognition programs** (e.g. Virginia's: trophy citations, Master Angler
levels for breadth, Expert Angler for depth). Design goal: **earned by actively hunting trophy fish, not passive
catch counts.** Challenging, more so than The Fishing Log, but reachable.

**No slams or set-collection titles.** They overlap too much with Blizzard's achievement system (see D2).
Titles are shown **only inside this addon** (journal, tooltips, session log). Never touch the native title system.

### Citations
A **citation** = a catch whose specimen roll is **Rare or better**. Only citations count toward ranks.
Track citations per species, plus the best tier per species.

### Rank ladder (breadth = cited *different* species)
| Rank | Requirement |
|---|---|
| Greenhorn | Starting rank (first catch logged) |
| Deckhand | First citation |
| Angler | Citations in 5 different species |
| Seasoned Angler | 10 species cited, including 1 Epic |
| Trophy Angler I | 15 species cited, 3 species at Epic |
| Trophy Angler II | 20 species cited, 5 species at Epic |
| Trophy Angler III | 25 species cited, 8 species at Epic, 1 Legendary |
| Grand Angler | 30 species cited, 12 species at Epic, 3 Legendaries of different species |

- Thresholds are **starting values**: tune them in playtesting. Keep them in one data table.
- "Master Angler I–III" was renamed **Trophy Angler I–III** (Xpie, 2026-12-21): too close to the game's
  "Grand Master Angler" title and "Master Angler of Azeroth" achievement (D2). The other names have no match in
  12.1.7's CharTitles or Achievement tables.
- Junk items never count.
- The journal shows progress toward the next rank ("12 / 15 species, 2 / 3 Epic").
- **Built (phase 3b, `Ranks.lua`):**
  - **Thresholds: `docs/Rank-XP-Tuning.md`** (Xpie) replaces the ladder above: XP from every fish plus light
    gates, paced for Grand Angler at about 100 hours at 170-200 catches an hour. One table, `FFF.RANK_TUNING`.
  - Where they show (Xpie): a reputation-style rank bar fixed at the bottom of the fishing log, filled with XP
    toward the next rank (hover: the next rank, the XP and its gates); "Title: <Fish> Specialist" in that fish's
    tooltip; the Trophies page (`docs/Trophies-Page-Handoff.md`), the Collection page's fourth category, drawn like the game's
    achievement window: rank, titles and Legendary trophies.
  - Reaching a rank (event `RANK_UP`) or title: the game's achievement popup (Xpie), through XpieUI: Core
    `Notify.AchievementToast`, with no points and nothing to click through to. Sounds: the profession fanfare; the
    Legendary loot sound for the Legendary capstones. Only from a catch: login catches up quietly.
  - Specialist titles drop a leading "Raw " in English (Xpie): "Sagefish Specialist".

### Titles
**Depth: "[Fish] Specialist"**: 10 citations of the same species. One title per species.

**Capstones: all tied to Legendary specimens**
| Title | Requirement |
|---|---|
| Leviathan Hunter | Catch your first Legendary specimen |
| Teller of Tall Tales | Legendaries in 5 different native waters |
| the Unsinkable | Every Legendary in one data pack |

More capstones can be added later, but they must always be Legendary-based. Run every name against existing in-game
titles and achievements (D2) and rename on any collision.

### Specimen tiers (decided 2026-12-21)
- A catch's tier comes **from its weight** (see `docs/WEIGHTS.md`), not a separate roll.
- **Fresh start**: tiers, citations and ranks count from Phase 3 on; older catches have no tier.
- The **game's own loot toast** (Xpie, through XpieUI: Core's `Notify.ItemToast`) for: a fish new to the
  journal, every new personal best whatever its tier, and every Epic or Legendary specimen even when it isn't a
  personal best (an Epic new best is one toast saying both).
- A rank or title reached gets **a bigger, more elaborate toast** than those (Xpie; Phase 3b).
- Odds: Xpie's tuning spec, `docs/Specimen-Tier-Tuning.md` (per-hour rates, zone weights, pity).

### Specimen pacing targets (tune in Phase 3)
Superseded by `docs/Specimen-Tier-Tuning.md`: at least 6 Rares, 3 Epics and 1 Legendary per hour of active fishing.
Legendary is **only possible in native waters**.
Goal: Trophy Angler I in a few weeks of regular fishing; Grand Angler is a long-term pursuit (months).
Add a dev-only `/fff debug odds` readout to validate pacing.

---

## 11. References (gitignored `references/`)

Put dev-only material here: notes on The Fishing Log and Forever Fishing behavior (in our own words, no
copied code), screenshots, wago.tools exports, API notes. Nothing in `references/` ships.
