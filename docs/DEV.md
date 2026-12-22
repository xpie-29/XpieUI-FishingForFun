# Development

## Repo layout

| Folder | Ships | What |
|---|---|---|
| `XpieUI-FishingForFun/` | yes | The addon: logic, UI, SavedVariables, public API |
| `XpieUI-FishingForFun/Packs/<Expansion>/` | yes | Data packs, one per expansion (Classic covers Cataclysm too), loaded from the addon's TOC |
| `docs/` | no | Handoff, decisions, data notes |
| `tools/` | no | Data builders and tests; the shared dev tools (harness, junctions, wago fetch, CSV reader) are XpieUI-Core's |
| `references/` | no | Gitignored. Dev-only exports, notes, screenshots |

## Dev loop: junctions into the game

Link the addon folders into your retail AddOns folder once. After that, edits in the repo show up
in game after `/reload` (new files and TOC changes need a full client restart).

The link script is XpieUI-Core's (the core repo sits next to this one). From this repo's root in PowerShell:

```powershell
..\XpieUI-Core\tools\link-addons.ps1 -WowPath "<your World of Warcraft folder>" -Repo .
```

The script makes one junction per `XpieUI-*` addon folder in `<WowPath>\_retail_\Interface\AddOns`.
It skips anything already there that isn't a junction. `-Unlink` removes only the junctions. Link the core
the same way from its own repo (`.\tools\link-addons.ps1 -WowPath "..."` there): Fishing For Fun needs it.

Manual equivalent from `cmd`:

```bat
mklink /J "<WoW>\_retail_\Interface\AddOns\XpieUI-FishingForFun" "<repo>\XpieUI-FishingForFun"
```

If PowerShell blocks the script, run it once with
`powershell -ExecutionPolicy Bypass -File ..\XpieUI-Core\tools\link-addons.ps1 -WowPath "..." -Repo .`.

## Interface number

TOCs use `## Interface: 120107` (retail 12.1.7). Source: the retail client's `.build.info`, cross-checked
against installed addons on 2026-12-20. When a patch lands, check in game with
`/dump select(4, GetBuildInfo())` and update every TOC.

## Architecture decisions

- **One addon, packs inside it** (Xpie, 2026-12-22). The packs were separate addons (one AddOns list line each);
  they're small (14–22 KB), so they now ship inside the addon, in `Packs/<Expansion>/`, and the AddOns list shows
  one line. The TOC lists each pack's `Fish.lua`, `Waters.lua`, `Pack.lua` after every file of the addon, in
  release order. `Fish.lua` and `Waters.lua` fill `ns.fish` and `ns.waters`; `Pack.lua` registers them and clears
  them for the next pack (one addon, one namespace).
- **Public API global: `XpieFFF`.** Packs register through it, as they did as separate addons:
  `XpieFFF.RegisterPack(info)`, `XpieFFF.RegisterFish(packId, fishTable)`, `XpieFFF.RegisterWaters(packId, waters)`.
  Registering needs no saved variables, so it's fine that the packs run before the addon's ADDON_LOADED.
- **Packs load at login, not on demand.** Tooltips, the journal and catch logging all need fish data from the
  start, and pack data is small.
- **Tests load only the packs they ask for.** `tools/test/test.lua` filters the TOC (Classic alone by default;
  `H.midnight`, `H.allPacks`) so fish counts stay those of the Classic pack.
- **Unknown fish:** `XpieFFF.GetFish(itemID)` returns nil for fish no pack knows. Callers log them
  anyway and use `XpieFFF.DEFAULT_SIZE_CLASS`.
- **Built on XpieUI: Core** (`## Dependencies: XpieUI-Core`, see `docs/XPIEUI-CORE.md`). `Core.lua` makes the
  addon object with `XpieUI:NewAddon("fff", ...)`: events, the message bus (`FFF:Fire("CATCH")` also reaches
  other XpieUI addons as `"fff.CATCH"`), `Print`/`Debug`, saved data and the `/xui fff` route. The core's
  libs do the shared work: `Settings` (Options.lua), `Format` (durations, DD/MM/YYYY dates), `ItemCache`
  (item names; windows redraw on `core.ITEMS_LOADED`), `Keys` (key names) and `Style` (the log's fonts).
- **SavedVariables:** `XpieFFF_DB` (account) and `XpieFFF_CharDB` (character, session history only).
  Each has its own `schemaVersion`, defaults and migration list in `Database.lua`, which the core's DB lib
  applies before `DB_READY`. To change a schema, bump its number and add `migrations[n] = function(db) ... end`.
  Data saved by a newer build is left untouched, and `FFF.dbWritable` is set to false.
- **Core too old:** `Core.lua` lists every core lib the addon looks up (`libs = { Map = 1, ... }`) for
  `XpieUI:NewAddon`. A missing or too-old lib keeps the addon (and its packs) off, with no Lua error.
  It says so ("needs a newer XpieUI: Core", and which lib) only with `/xui debug` on: no addon name in game
  (XpieUI-Core #10). So: a new lib lookup, or a higher version, goes in
  that list too, and a new file after `Core.lua` starts with `if not FFF then return end` before any lookup.
  A test checks both.
- **Localization:** all user-facing strings go through `L["English text"]` (the core's Locale lib). Missing
  keys fall back to the English text. Locale files live in `XpieUI-FishingForFun/Locales/`.

## Slash commands (XpieUI family rule)

Every XpieUI addon uses `/xui <name><Command>`: this addon is `fff`, so `/xui fff` opens its settings and
`/xui fffJournal`, `/xui fffLog`, `/xui fffKey SPACE` run its commands (case-insensitive; `/xui fff journal`
works too). XpieUI: Core owns `/xui`: bare `/xui` opens the XpieUI settings page, `/xui list` lists the
installed XpieUI addons and `/xui debug` turns debug output on for all of them. `NewAddon` registers the
`fff` route and `FFF:OnSlash` (Slash.lua) handles it. `/fff` stays as a shortcut for this addon's commands.

## Packaging

`.pkgmeta` targets the BigWigs packager. It builds one zip with one folder, `XpieUI-FishingForFun`, the packs inside
it (`move-folders` lifts it to the root) and leaves out `docs`, `tools`, `references`, `CLAUDE.md` and the Atlas dev helpers
(`AtlasDev.lua`, `AtlasDevNames.lua`; the TOC's `#@do-not-package@` block also drops them from the load list).

**Dry-run 2026-12-22** (packager master, on a clean clone of main, `release.sh -d -z -t <clone> -r <out>`; Git Bash
has no `zip`, so `-z`): "Packaging complete", game version 12.1.7, the TOC's
dev block stripped, files written with CRLF. With no tag, the version is the commit hash. Release notes are the
hand-written `CHANGELOG.md` (`manual-changelog`): without it the packager writes one from the whole git history.
Add a section to it for every release.
Again after the packs moved inside the addon (2026-12-22): one folder at the root, one TOC, all eleven packs in
`Packs/`.

It was first checked against the packager's `release.sh` source (2026-12-20):
- The packager finds the TOC through the `move-folders` key. No root TOC is needed.
- Moving `XpieUI-FishingForFun/XpieUI-FishingForFun` up into its own parent is guarded:
  the source isn't deleted before the move.

**The version is set by hand** (`## Version: 1.0.0`, 2026-12-21), not by the packager's `@project-version@`, so
the AddOns list shows a version in development too. The addon requires the core (`## Dependencies: XpieUI-Core`).

## In-game smoke test (Phase 0)

1. Both addons appear in the AddOns list as **XpieUI: Fishing For Fun** and
   **XpieUI: Fishing For Fun - Classic**, without an "out of date" warning.
2. `/fff` prints the version and command list. `/fff log`, `/fff journal` and `/fff export` each say
   they aren't built yet.
3. `/dump XpieFFF.packs.classic` shows the Classic pack.
4. `/reload`, then `/dump XpieFFF_DB.schemaVersion` shows `1`.
5. BugSack shows no errors from either addon.

## Core loop (Phase 1)

| File | What |
|---|---|
| `Fishing.lua` | Detects the fishing channel and fishing loot. Fires `FISHING_START`, `FISHING_STOP`, `CATCH`. |
| `Session.lua` | Session model, inactivity timeout, learned zone/pool data and collection counts. |
| `OneKey.lua` | One-key cast and reel through override bindings, and fishing mode. |
| `LogWindow.lua` | The Fishing log window (session log): Reputation-window look, skill bar, sections. |
| `Collection.lua` | The journal's Collection page: a tab on the game's Fishing window. `Journal.lua` holds the journal data. |
| `Options.lua` | Settings page in Options > AddOns (`/xui fff`; one page: `/xui fffOptions log`, `journal`, `other`). |
| `Libs/XpieUI_Slash.lua` | The XpieUI family's shared `/xui` command. Copied unchanged into every XpieUI addon. |
| `Bindings.xml` | Key Bindings entries: toggle fishing mode, show/hide the log. |

- **Internal messages:** each game event has one handler (`FFF:EVENT_NAME`). Modules talk through
  `FFF:On(message, fn)` / `FFF:Fire(message, ...)`. `DB_READY` fires once SavedVariables are set up.
- **Fishing mode = a session.** While one runs, the fishing key is active and the log is open. It starts
  with `/fff mode`, the key binding, or any fishing cast (action bar, macro or the key; `settings.autoMode`).
  It ends, closing the log and printing a one-line summary to chat, when:
  - the player gets more than `settings.leaveDistance` yards (default 100, `/fff distance N`) from the
    spot of the **last cast**, on foot, swimming, mounted or flying, or changes instance. Position comes
    from `UnitPosition` (yards, open world only; in instances only the timeout applies). The spot moves
    with every cast, so walking along a shore cast by cast keeps fishing going;
  - `settings.sessionTimeout` seconds (default 300) pass with no cast or catch;
  - the player turns it off: `/fff mode`, `/fff stop` or the key binding.

  It never ends mid-cast. Checked once a second. The active session is saved in `XpieFFF_CharDB` and
  resumes after `/reload` if still inside the timeout. Turning it on and off without casting keeps no
  history entry.
- **Catches** record item ID, quantity, `uiMapID`, zone, subzone and the loot source's game object ID
  (the bobber, or the pool). No localized names are stored. Money and currency slots are skipped.
- **One key:** while fishing mode is on, the key from `/fff key` casts when idle and sends `INTERACTTARGET` during the
  channel. Override bindings are never saved and never touch the player's own bindings.
  `SoftTargetInteract` and `SoftTargetInteractRange` are raised so the bobber can be soft-targeted
  (`settings.manageSoftTarget`). The player's values are saved in `settings.savedCVars` and restored
  when the mode ends, or on the next load. The key is released in combat.
- **The key is the fishing key:** with fishing mode on, Space casts instead of jumping on land. It is
  released only where fishing is impossible: swimming or flying (polled every 0.2 s; there is no
  swimming event). There Space works as swim/fly up again. Coming out of water, the key is taken back
  after 0.5 s: re-binding a key while it is held loses its key-up, which in game left swim-up stuck on.
- **Fishing spell:** casts use spell 131474. The channel event reports 131476 (seen in game). Both are accepted, and so is any spell
  whose name matches it (remembered for the session), in case retail reports a variant ID.

## In-game test (Phase 1)

The reel uses soft-target interact. Retail defaults block it on keyboard and mouse (`SoftTargetInteract` 1 =
gamepad only, range 10 yd), so fishing mode raises it to 3 and 30 yd and restores your values after.
`/fff debug` prints the soft target and these CVars 2 seconds into each cast.

1. `/fff key SPACE` (or any key you don't mind borrowing; no angle brackets), then `/fff debug`.
2. `/fff mode`: the log opens. Press the key to cast, and again on the splash to reel in. Also cast
   once from the action bar and reel once by right-clicking the bobber: both are logged.
3. Turn, strafe and step around, and walk along the shore casting as you go: fishing stays on.
   `/fff debug` shows yards from the last cast.
4. Walk into water and swim up with Space: nothing gets stuck. Back on land the key casts again.
5. `/reload` mid-session: the log comes back with the same session, and the key still casts.
6. Get into combat: the key goes back to its normal binding, and it returns after combat.
7. Walk, swim, mount or fly more than 100 yards from your last cast: fishing ends, the log closes and
   chat prints the summary. `/fff debug` then shows `SoftTargetInteract` back to your own value.
8. Also try ending it with `/fff mode`, and by waiting 5 minutes without casting.
9. Key Bindings shows the two **XpieUI: Fishing For Fun** bindings (note which section).

**Confirmed in game (2026-12-20, 12.1.7):**
- The fishing channel reports spell ID 131476. Casting uses 131474.
- `IsFishingLoot()`, `GetLootSourceInfo()` and the other loot globals work. The loot source is the bobber,
  game object 35591.
- `INTERACTTARGET` reels in through soft targeting only with `SoftTargetInteract` 3 and the range raised.
  The defaults (1 and 10 yd) don't reach the bobber. `UnitName("softinteract")` returns "Fishing Bobber",
  but `UnitExists("softinteract")` is false for game objects.
- `UnitPosition("player")` returns y, x, z, instanceID in yards in the open world.
- The full Phase 1 loop: casting and reeling with the key, the action bar and right-click, swimming with Space,
  repositioning, and fishing mode ending with the chat summary when riding away. A 100 yd leave distance feels
  right as the default.

## Data packs, journal and records (Phase 2)

- **Pack source → generated table.** Each pack's fish list is written by hand in `tools/packs/<pack>.lua`
  with enUS item and zone names for review. `luajit tools/build-pack.lua <pack>` checks every item ID and
  name against the client tables (wago.tools exports, fetched by `tools/fetch-wago.ps1` into the
  gitignored `references/wago/`), turns zone names into uiMapIDs, and writes the pack's `Fish.lua`.
  It also lists every fish-type item it didn't use in `references/<pack>-candidates.txt`.
- **What's a fish.** The client marks raw fish with the "Fish" pet-food type (`Item.ItemPetFoodID` 2),
  but that also covers cooked dishes and brews, and `ExpansionID` is wrong for many fish. So the list is
  curated: real fishing catches only. Junk (Old Boot, Weeds) is logged as loot and never collected.
- **Zones are seeded, then learned.** Client tables don't say where a fish is caught. Seeds come from
  warcraft.wiki.gg item pages (zones it names, nothing more). Where a page only gives general guidance, the
  fish gets a `hint` line instead of invented zones. Real catches add zones (`learned.zones`, raw map IDs,
  shown per zone in the journal) and pools (`learned.pools`, by loot game object; the bobber 35591 is open
  water). `/fff export` prints all of it as Lua to feed back into `tools/packs/`.
- **Zone maps.** Catch maps can be sub-zone maps (New Tinkertown, 469). XpieUI: Core's `Map.GetZoneMapID` climbs
  `C_Map.GetMapInfo` parents to the zone map (type 3), so records and the journal group by zone.
- **Weights and records:** see `docs/WEIGHTS.md`. `XpieFFF_DB.records[itemID]` keeps the species best (weight,
  date, zone, character) and the best per zone. Records, the collection and learned data are account-wide.
  Nothing is announced in chat: new fish and personal bests show in the collection and the tooltips only
  (Xpie, 2026-12-21). Saved data from before (schema 1) loses its old announce settings.
- **Tooltips** use `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)`: personal best,
  weight range and times caught, on pack fish and on any fish you've caught. No real-world dates or addon title.
- **Spots** (`XpieFFF_DB.spots`): every catch counts toward its zone + subzone, forever and account-wide. The
  journal shows each fish's best spots and, with nothing selected, your top spots. Character schema 2
  backfills them from that character's saved sessions. Subzone names are the client's localized text (the
  game gives no subzone ID for the player's position).
- **Fishing log** (the session log window) looks like Blizzard's Reputation window: `ButtonFrameTemplate`
  with the fishing icon as portrait, a skill bar where Reputation has its filter dropdown, and sections
  (Session, Catches) with Reputation's header art and +/-: click to collapse, remembered in
  `settings.log.collapsed`. Under the bar, a full-width title in the header font: where you're fishing
  (the subzone only, or the zone when there is none; the last catch's spot once the session ended; where you stand with no session).
  Session: one colored Status line (most important first: in combat, swimming / flying, applying lure (the
  lure's cast is running), bobber out, moving away N / 100 yd, idle with a countdown to the timeout, lure on
  next press (auto-lure queued), no fishing key, ready to cast; after
  the session "Ended: moved away / idle / stopped"), then time | fish/hour and casts | caught in two columns,
  then the pole and its own bonus (`Data/Lures.lua` FISHING_GEAR, from equip effects), the lure, and the
  gear bonus (skill modifier minus lure and pole). Rows aren't indented under their headers.
  Label/value rows copy the Character window's stats pane (`CharacterStatFrameTemplate`), but with white labels
  (gold is for headers): labels end in a colon (`STAT_FORMAT`), values sit on the right, a `UI-Character-Info-Line-Bounce` stripe (30%) on
  every other row. Stat labels never shorten; a long value does.
  Catches: the session's top catches (default 5, setting 1-20), rarest first (item quality), then most
  valuable (vendor sell price until the value system), then most caught.
  It moves and resizes (corner grip, 260x200 to 600x900) unless locked.
  The skill bar is a StatusBar in the cast bar's art
  (`ui-castingbar-background` / `-frame`, and `-filling-applyingcrafting`: the blue fill of a tradeskill cast like
  applying a lure), no spark.
- **Settings** (`Options.lua`, Options > AddOns, `/fff options`): a main category that expands to pages.
  Main: auto-lure. Fishing Log: lock, show when fishing starts, reset position and size, header / text /
  skill bar font sizes (8-20, default 12), line spacing (0-16, default 8; rows are text size + spacing).
  Spot title color (the game's ColorPickerFrame; cancel restores; reset to gold) and catches shown (1-20).
  Fishing Journal: Opens to, Reveal all uncollected items. Session holds status, time, casts, fish, fish/hour, the lure (always:
  None, or its name, bonus and timer) and the gear bonus (only when above 0).
- **Lures** are temporary enchants on the pole (every lure item's spell is "Enchant Item Temporary"). Retail
  poles sit in the fishing tool slot, which `C_Item.GetWeaponEnchantInfo` doesn't cover, so the log reads
  `C_PaperDollInfo.GetTemporaryEnchantmentInfo` on `"FishingToolSlot"`. `tools/build-core-data.lua` builds
  `Data/Lures.lua` (enchant → bonus, items) from the client tables.
- **Auto-lure** (setting, on by default): in fishing mode with a pole equipped and no lure on it, the
  fishing key applies the best lure in your bags for this zone, and the next press casts. The cast button
  switches to `type=item` + `target-slot=<pole slot>` (SecureActionButtonTemplate uses the item, then sends
  its item-target to that slot). Lures tied to another expansion's line, equippable lures (fishing hats),
  lures on cooldown and lures your skill is too low for are skipped. A press with a lure queued must start
  the lure's cast (UNIT_SPELLCAST_START) within 2 s; if not, chat says so, that lure is skipped for 5 minutes
  and the key casts again, so it's never stuck. Every press of the fishing key counts as session activity. Skill requirements come from
  ItemSparse.RequiredSkill/RequiredSkillRank (`Data/Lures.lua` LURE_REQUIREMENTS): an expansion line
  (Aquadynamic Fish Attractor: Classic Fishing 100) or Fishing itself, 356 (Nightcrawlers: 50). For 356 the
  check uses the higher of what the game reports for 356 and your best expansion line (unverified: `/fff
  debug` prints both); nothing is offered for 5 s after a lure lands. The log's Lure row shows
  "<lure> (+N)  next press" while one is queued.
- **Fishing skill** is per expansion (Classic Fishing ... Midnight Fishing). XpieUI: Core's data maps every zone
  to its expansion (`UiMap.ContentTuningID` → `ContentTuning.ExpansionID`; old capitals count as Classic) and
  every profession's expansion to its line (`Map.GetZoneExpansion`, `Professions.ZoneSkillLine`), and
  `C_TradeSkillUI.GetProfessionInfoBySkillLineID` gives level, max and the skill modifier. The gear bonus is
  that modifier minus an active lure that raises the same line.

## In-game test (Phase 2)

1. `/xui fffJournal` (or the key binding) opens the game's Fishing window on a **Collection** tab (see 15).
   Names and icons may take a moment to load. Click a few fish: the card shows the weight range and where
   to find it.
2. Fish somewhere with real fish. Each new species shows up in the Collection (no chat line, see 19).
   The session log shows each fish's heaviest weight.
3. Keep fishing until you land a heavier one of a species you've caught: its personal best goes up.
4. Click that fish in the Collection: its card has the caught count, first-caught date, personal best.
   The zone you fished has a green `*` if it was seeded, or appears under "Also caught by you in".
5. Hover the fish in your bags: the tooltip shows our lines (after a blank line, no addon title). Hover a fish
   you haven't caught (Auction House or a link): weight range and "Times caught 0". Junk shows nothing.
6. `/reload`: the journal, records and tooltips still have everything.
7. `/fff export`: a window with your learned data, already selected. Ctrl+C, paste it into a chat with
   Claude or a file, and it can go back into the pack.
8. Key Bindings shows the third binding, **Show or hide the journal**.
9. The window is titled "Fishing log": fishing icon in the portrait circle, a skill bar reading e.g.
   "Classic Fishing 42/300", the spot title under it, and Session / Catches headers that collapse with +/-.
   Drag it, resize it from the bottom-right grip (it stops at the min and max), `/reload`: same place and size.
   `/fff options`: lock it (no drag, grip hidden), change each font size and watch the log follow, Reset.
10. Lure: "None" without one. Apply a lure: its name, bonus and a counting-down timer. In Midnight or
    Khaz Algar zones the bar switches to that expansion's fishing line.
11. Gear bonus appears only with fishing gear on. `/fff debug` prints the raw skill modifier: check whether it
    includes the lure (if a lure makes the gear bonus drop, tell Claude).
13. Auto-lure: take the lure off (or let it run out) with a lure in your bags, fishing key set, fishing mode on.
    The log reads "Lure: <name> (+N)  next press". Press the key: the lure goes onto the pole (no cursor
    targeting). Press again: you cast. Try with the pole in the fishing tool slot and, if you have one, an old
    pole in the main hand. Turn it off under `/fff options` > Fishing: the key just casts.
12. The title under the bar reads only the subzone (the zone where there's none) and follows you into a
    new subzone. A fish's card lists its best spots.
14. `/xui fff` opens the settings; `/xui fffOptions journal` opens the Fishing Journal page; `/xui fffLog`
    toggles the log; `/xui` alone lists the XpieUI addons. `/fff` still works.
15. **Collection tab** (Collection.lua). Before testing, turn on taint logging: `/console taintLog 1`, then
    `/reload`.
    - `/xui fffJournal` opens the Fishing window on **Collection**; the bottom tabs read Journal, Collection.
      Switching between them must not resize the window (both 942 wide; minimized mode hides the tabs).
    - Same layout as Blizzard's Journal page: the left column (search and filter at its top, every other
      row striped), Blizzard's own skill bar at the top (showing **Classic Fishing**, not whatever the
      native page has selected), the expansion dropdown left of it (only "Classic" until more packs
      exist; wide enough for "Wrath of the Lich King"), and Fish / Equipment / Recipes buttons right of it:
      the selected one in full color, the others grayed. No counts in the corners.
    - Fish: **All waters x/44** and a zone per water with caught/total. Toy Box-style slots: caught fish
      with gold border, name, "Best x lb" under it with a little room. Three full columns.
    - Uncollected items (all three kinds): a faded question mark and no name. Settings > Fishing
      Journal > **Reveal all uncollected items** shows their icons and names, faded; search finds them
      only then.
    - Settings > Fishing Journal > **Opens to**: Journal (default) or Collection. Try both with the
      journal key and by opening Fishing from the spellbook; with Journal, reopening after leaving it on
      Collection goes back to Journal.
    - Equipment: All / Fishing poles / Fishing gear / Lures. Tackle you carry, wear, or have in the bank
      (open it once) shows collected. Just the name, no type line.
      Click one: a card with its bonus.
      Expansions come from the client data (by item ID for old items): tell me anything misplaced.
    - Recipes: All recipes / Classic / Cataclysm, cooking recipes that use one of the pack's fish. Known
      ones are collected; the card lists the fish each uses ("???" for fish you haven't caught).
      **Please check:** open Cooking once, then the Collection's Recipes. Fish recipes you know should
      show as known. If they don't, `/dump C_SpellBook.IsSpellKnown(7751)` with Brilliant Smallfish
      known tells me which of the two checks works.
    - Hover an uncaught slot: "Not caught yet / Lives in N waters". Hover a caught one: its normal item
      tooltip (with our lines). No "click" hint either way.
    - Click a slot: a card opens to the right of the window: a field-guide page (XpieUI: Core's `GuideCard`). Escape
      closes it; so does leaving the tab.
    - Search only finds fish you've caught. The filter button (top right) toggles Caught / Not caught yet.
    - Open Cooking (or any other profession): no Collection tab. Back to Fishing: it's there again.
    - `/xui fffJournal` again closes the window.
    - **Taint check:** with the window opened through our tab, go into combat and open/close your bags,
      spellbook and talents, and use action bars. Any "Interface action failed because of an AddOn" or a
      red error naming XpieUI? Afterwards check `Logs/taint.log` in the WoW folder for `XpieUI-FishingForFun`.
      Turn taint logging off afterwards: `/console taintLog 0`.
16. **Travel checkbox** (fishing log title bar, left of the close button). Hover: "Check here to leave the fishing
    log running while you travel." Checked: walk well past 100 yd; the session stays open and Status reads
    "Traveling" (idle still ends it after the timeout). It stays checked through /reload until you uncheck it;
    unchecked, moving away ends the session again. (New species no longer print a chat line.)
17. **Every fishing key applies lures.** In fishing mode, with no lure on: press a key bound to the Fishing
    button on an action bar (or to a Fishing macro on a bar, or bound straight to Fishing). It applies the
    lure like the Fishing For Fun key, then casts. While the bobber is out those keys do what they do
    natively. Clicking the bar button with the mouse can't be covered (only keys). Also check nothing else
    on those keys breaks after fishing mode ends.
18. **Closing the log ends fishing mode.** Click the log's close button while fishing: fishing mode ends
    with the usual chat summary.
19. **No announcements.** Catch a new fish and beat a personal best: no chat line for either (the collection
    and tooltips still update). Settings > Fishing Journal has no announce option; `/fff announce` is gone.
20. **Skill bar after a full client restart** (not `/reload`). Log in, open nothing, start fishing: the bar
    should read e.g. "Classic Fishing 120/300". If it reads just "Fishing", run `/fff debug` and send the
    "zone line" and "spellbook Fishing" lines, then see whether opening the Fishing window fixes the bar.
21. **Collection on a fresh client start** (full restart, not `/reload`: after a reload item names are
    already cached and none of this shows). With Settings > Fishing Journal > Opens to: Collection:
    - The very first open (journal key, spellbook or action bar) lands on Collection, not Journal.
    - Fish, then Equipment, then Recipes, without clicking anything else: each page already sorted with
      every name showing, no visible redraw (names are loaded in the first seconds after login).
    - Click a few groups on the left, back and forth: long names (Nat's ... FC-5000) keep both lines.

## In-game test (XpieUI: Core, step 1)

Fishing For Fun now runs on XpieUI: Core (`docs/XPIEUI-CORE.md`). Needs a **full client restart** (new and
removed files). Everything in the Phase 1 and Phase 2 tests should behave exactly as before; these are the
parts that moved:

1. **Dependency.** In the AddOns list, disable **XpieUI: Core**: Fishing For Fun shows "Dependency missing"
   and doesn't load. Turn the core back on.
2. **Settings.** Options > AddOns has one **XpieUI** entry. Under it: **Fishing For Fun**, and under that
   **Fishing Log** and **Fishing Journal**, with the same settings as before. Change a few
   (lock the log, Catches shown, Opens to) and `/reload`: they stick.
3. **Slash commands.** `/xui` opens the XpieUI page. `/xui fff` opens the Fishing For Fun page;
   `/xui fffOptions log` the Fishing Log page; `/xui list` lists the XpieUI addons; `/fff` lists the commands.
4. **XpieUI font.** With the fishing log open, on the XpieUI page: set Text size to +2, then a Font (say
   Morpheus). The log's text, headers, skill bar and spot title change at once, and the rows grow to fit
   (no overlap). Headers stay gold. Set them back (Game default, 0): the log looks exactly as before.
5. **Log font sliders.** Settings > Fishing Log > Text font size 16: the log's rows grow, as before.
6. **Debug.** `/xui debug`, then cast: chat shows `fff debug:` lines. `/xui debug` again stops them.
7. **Fresh client start** (full restart, not `/reload`): steps 20 and 21 of the Phase 2 test again (skill
   bar, Collection names with no redraw). Item names now arrive through the core.
   The skill bar must fill in **without opening the journal first**. If it doesn't, `/fff debug`: the "zone
   line" line names the zone's line, e.g. `2592 (Classic Fishing)`, and "spellbook Fishing" should show the
   same name.
8. BugSack shows no errors from XpieUI: Core or either Fishing For Fun addon.

## In-game test (XpieUI: Core, step 2a)

The fishing log's window and its sections list are now XpieUI: Core's (`Window`, `StatsList`). Needs a **full
client restart** (new core files). The log should look and behave exactly as before:

1. Open the log (`/fff log`): same rock window, fishing portrait, title, skill bar, spot title, travel checkbox.
2. Session and Catches headers: gold, Reputation-style, with - when open. Click each: it collapses (+), click
   again: it opens. `/reload`: the collapsed state is remembered.
3. Rows: "Status: Ready to cast", Time / Fish per hour and Casts / Caught in two columns, Pole and Lure with
   their bonus at the right edge, every other row striped. A long pole name is shortened, never its bonus.
4. Drag the window and resize it from the corner grip; `/reload`: same place and size. Lock it in Settings >
   Fishing Log: the grip goes and it won't drag. Reset (Window position and size): back to the default place.
5. Text font size and Line spacing still change the row heights; the XpieUI Text size too (step 1, step 4).
6. BugSack: no errors.

## In-game test (XpieUI: Core, step 2b)

The journal's list column, slot grid, skill bar and Fishing window tab are now XpieUI: Core's
(`CollectionGrid`, `RankBar`, `ProfessionTab`). Needs a **full client restart** (new core files). The
journal should look and behave exactly as before:

1. **Fresh start, Opens to Journal** (the default): the journal key opens Blizzard's Journal page. Click the
   Collection tab: the page, with the skill bar filled for the pack and no window resize.
2. List column: search box and filter at its top, waters with x/y counts, every other row striped, the picked
   water gold. Pick one: the grid narrows. Type in search: only caught fish match. Filter: Caught / Not caught yet.
3. Grid: three columns of slots, caught fish with their border, gold name and "Best ..." line; uncaught a faded
   question mark with no name. Long names wrap to two lines. Hover: tooltip; click: the card opens beside the window.
4. Equipment and Recipes buttons: their lists and slots; names arrive without a visible redraw.
5. Open Cooking: no Collection tab. Back to Fishing: it's there.
6. Settings > Fishing Journal > Opens to **Collection**, then close and open Fishing any way (key, spellbook):
   it opens on Collection. Set it back to Journal.
7. Settings > Fishing Journal has no "Open in its own window" any more (removed: the journal is always the
   Fishing window's tab). If you had it on, the journal key now opens the Fishing window.
8. BugSack: no errors.

## In-game test (XpieUI: Core, step 3)

Zones, expansion names, every profession's skill line per expansion and the map helpers are now XpieUI: Core's
(`Map`, `Professions`). Needs a **full client restart** (new core files). Everything should work as before:

1. Fish in a Classic zone (and, if you can, one from another expansion): the log's skill bar names that
   expansion's line ("Classic Fishing 120/300") with the right numbers.
2. `/fff debug`: "zone map" is the zone's map ID and "zone line" the right line, with its name in brackets.
3. Auto-lure still picks a lure for the zone (the lure line on the log).
4. Journal > Collection: waters named, the expansion dropdown lists expansion names, the skill bar shows the
   chosen pack's line. Recipes: groups named by expansion; a recipe card says "Cooking, <expansion>".
5. A catch's tooltip names its zone; a sub-zone catch (a town map) counts in its zone.
6. BugSack: no errors.

## In-game test (native feel: keys in settings, game-style messages)

The "no XpieUI in game" rule: player messages look like the game's own, and the keys are set in our settings.
Needs a **full client restart** (a new core file, `Libs\Notify.lua`).

1. Options > AddOns > XpieUI > Fishing For Fun: a **Keys** section under Fishing. **Fishing key** shows Space (or
   the key you set before). Click it: it says "Press a key"; press F (or Shift+F, or a side mouse button) and it
   shows the new key. Click, then right-click: "Not Bound". Click, then Escape: unchanged. Set it back.
2. Under it, Blizzard's binding rows for **Toggle fishing mode**, **Show or hide the fishing log** and **Show or
   hide the journal**, blank. Bind the journal one, close Options, press it: the journal opens. `/reload`: still
   bound. Game Menu > Options > Keybindings lists them under a **Fishing** header (not the addon's name).
3. Cast Fishing: "Fishing mode on." in yellow in the middle of the screen, no chat line. Space casts while
   fishing mode is on and jumps again once it ends.
4. Stop (walk away, or your toggle key): "You stopped fishing. This session was ... and you caught N fish." in
   chat as a plain yellow system line, no "XpieUI: Fishing For Fun:" prefix.
5. A lure that doesn't go on (optional, hard to cause): a yellow notice in the middle of the screen.
6. BugSack: no errors.

## In-game test (XpieUI: Core too old)

With an up-to-date XpieUI: Core nothing changes: everything works as before (a quick look at the log and
journal, BugSack empty). `/reload` is enough: no new files, only changed ones.

To see the message itself (optional): in `XpieUI-FishingForFun/Core.lua`, change `Map = 1` in `libs` to
`Map = 99` and `/reload`. There's no Fishing For Fun log, journal tab or `/fff`, nothing in chat, and BugSack stays
empty. `/xui debug`, then `/reload`: debug lines say it needs a newer XpieUI: Core and name `Map`. Put `Map = 1`
back, `/xui debug` again to turn it off, and `/reload`. (A core
from before this change ignores `libs`, so an old core checkout still shows the old Lua error.)

## In-game test (journal cards: field guide)

The journal's cards are field-guide pages now, XpieUI: Core's new `GuideCard`: a quest-style parchment
(Blizzard's `questbg-fishing` for fish and tackle, `questbg-cooking` for recipes) with the quest frame's fonts
and ink colors. Needs a **full client restart** (a new core file).

1. Journal > Collection, click a caught fish: the card opens beside the Fishing window on the fishing
   parchment. The fish's name heads the page in dark ink; then "Caught N times. First caught <date>.", the
   weight range, and headed sections: Personal best, Best by zone, Where to find it, Your best spots. Side
   notes ("Caught by ...", "* you've caught it here") are lighter. Nothing is gold, gray or green on the page.
2. An uncaught fish: "???" heading, the "Not caught yet. Land one to turn this card over." note under it,
   then where it lives.
3. Tackle: the fishing parchment, its kind and bonus. A recipe: the cooking parchment, "Cooking, <expansion>",
   and a Uses section listing the fish ("???" for ones you haven't caught).
4. A fish with a lot of text: the mouse wheel scrolls the page.
5. Escape closes the card; clicking another slot replaces it. BugSack: no errors.

## In-game test (specimen tiers, Phase 3a)

Needs XpieUI: Core with `Notify` v2 (core PR #11, merged). **Full restart**: `Specimens.lua` is a new file.
The first load clears the tiers from the by-weight playtest (schema 4); weights and personal bests stay.

1. `/fff debug odds` before fishing: "legendary fish: 42 (classic 42), so 1.00 Legendaries per hour", the catch
   rate "60 (default...)", per-catch chances (Uncommon 25%, Rare 10%, Epic 5%, Legendary about 1.7% at 60), pity
   counters at 0, and the fish shares where you stand ("native" marks fish that can be Legendary there).
2. Fish for 20 minutes or more in a zone where a fish is native (the Classic pack's zones mostly are). Aim: about
   6 Rares, 3 Epics and 1 Legendary per hour; pity means no Rare-less 20 minutes and no Epic-less 40.
3. The log colors each fish's best weight by its tier; a better tier is always heavier.
4. Toasts (the game's loot toast): "Added to your journal" for a first catch; "New personal best: <weight>" for any
   new best; "Epic specimen: <weight>" / "Legendary specimen: <weight>" for every Epic or Legendary, or
   "..., new best: <weight>" when it's both.
5. Tooltip "Best specimen" and the journal's colored "Best" line show your best tier; the card shows "Best
   specimen" and "Citations" (Rare or better).
6. `/fff debug odds` again after 10+ minutes: the catch rate says "measured" with your own number (fish per hour
   of active fishing), and the per-catch chances have shrunk if you fish fast.
7. BugSack: no errors, no "blocked an action".

## In-game test (ranks and titles, Phase 3b)

Needs XpieUI: Core with `Notify` v3, `StandingBar` (core PR #13, merged), `AchievementStyle` (core PR #15, merged) and `Notify` v4 (core PR #16, movable toasts). **Full restart** (new files).
Ranks start fresh (saved data schema 5): everyone starts at 0 XP.

1. The fishing log: a reputation-style bar fixed at the bottom, under the list, no header. It fills with your XP
   toward the next rank. Hover it: the bar shows "<rank>: <XP> / <XP needed> XP", and the tooltip your rank,
   "Next rank: <name>", Experience and the next rank's gates (Species cited, Species at Epic, Legendary species).
   Resizing the log keeps it at the bottom, clear of the grip.
2. Your first fish: "Rank reached: Greenhorn", the game's achievement popup with the profession fanfare. No points
   shield; clicking it opens nothing. Deckhand comes at 200 XP and one species cited (about 15 minutes).
3. A title (your first Legendary: "Leviathan Hunter", with the Legendary sound; 10 citations of one fish: "<Fish>
   Specialist", no "Raw"): the same popup, "Title earned". A fish you're a Specialist of shows "Title" in its tooltip.
4. `/fff debug odds`: the last lines show your rank, XP, this session's XP per hour (about 550-600 at 170-200
   catches an hour) and what the next rank still needs.
5. `/reload`: no popups for anything already earned; XP and the session's XP are kept.
6. The Collection page: a fourth button, Trophies (a trophy icon), after Recipes. The page keeps its shape:
   the expansion dropdown and skill bar stay, and the waters list and grid give way to two panels in the same
   frames and backgrounds. Only the rows look like achievements.
   - Change the expansion: the trophies and titles are that expansion's (Leviathan Hunter and Teller of Tall
     Tales show on every one).
   - Right: "Fishing Rank", your rank and total XP toward the next rank (the same numbers as the log's bar and its tooltip) above a rank bar like the log's (hover: the tooltip),
     and the line under it ("Next: ... · 1 species cited (0)"). Then "Titles" with "n / 47 earned" and a scrolling list (mouse wheel):
     earned rows in full color with their date and shield, the rest greyed with a small progress bar. Hover a row:
     the title and requirement; a Specialist also shows its citations and best tier.
   - Left: "Legendary Trophies": one row per species with a Legendary, newest first, the weight in orange on the
     shield badge and the date under it; long names end in "...". None yet: "No Legendary trophies yet". Hover: name, weight, zone and subzone, date, "Best of N".
   - Back to Fish: the usual page. A catch while it's open updates it.
   - `/fff debug trophies`: a few made-up Legendary trophies (that expansion's first fish, top weight) to see the
     list without catching one. Nothing is saved; run it again to turn it off.
   - Please take screenshots of both states (some progress, and a fresh account) for the PR.
7. Options > AddOns > XpieUI > Fishing For Fun > Fishing Journal > Toasts:
   - Catch toasts > Preview: three toasts (Added to your journal, New personal best, Epic specimen, new best).
   - Rank toast > Preview: the achievement popup, "Rank reached" and your rank, with its sound.
   - Untick Lock toast positions: a sample of each toast appears with a gold outline where it shows (both
     with the game's toasts at first). Drag each somewhere else, then tick Lock: the samples go.
   - Preview again: each kind now shows at its new spot, and still stacks when several come at once; the
     game's own toasts (loot, achievements) stay where they were. `/reload`: the spots are kept.
   - Toast positions > Reset: both back with the game's toasts.
   - Untick Lock again and close Options: the pictures go (closing Options locks them).
8. Title rows look like the achievement window's: as tall, the icon top left, the shield top right at the
   window's size with the date under it. Hovering one lights its edge yellow.
   Legendary trophies (`/fff debug trophies`) follow Xpie's row v2 (docs/Legendary trophy row v2 – draft.png):
   62 tall, 7 in view; the icon ring left; the name without "Raw" (two lines at most, then "...") and the zone
   and the date centered together, the date on its own line under the zone; the shield on the right, as tall as the
   row allows, with the weight (never more than 4 characters: 2.49, 34.7, 118) and "lb" under it, both inside its
   dark middle and clear of the gold rim. The tooltip keeps the full weight.
9. Your title in the fishing log (once you have one; `/fff debug trophies` doesn't give titles):
   - It sits over the rank bar in gold (14 point), centered, with a thin plain line under it (the one under an
     Options page's title); the list is a little shorter to make room. A capstone wears your name in white
     ("Name the Unsinkable", "Name, Leviathan Hunter"); a Specialist title stands alone.
   - Narrow the log: when it no longer fits on one line it goes to two, centered: the fish over "Specialist"
     (or your name over the title). Widen it again: back to one line.
   - Options > AddOns > XpieUI > Fishing For Fun > Fishing Log > Title shown: Newest earned (default), None
     (the line goes and the list gets its room back), or any title you've earned.
10. Options > AddOns > XpieUI > Fishing For Fun > Trophies, ranks and titles: untick it.
   - Journal > Collection: no Trophies button; Fish, Equipment and Recipes move back to the right.
   - Fishing log: no title and no rank bar; the list runs to the window's usual bottom edge.
   - Fishing Log settings > Title shown: greyed out; hovering it says it's turned off with Trophies, ranks and titles.
   - A fish tooltip shows no Title line. Fish a while: no rank or title popups.
   - Tick it again: everything is back, with any rank or title earned meanwhile (quietly, no popup).
11. A title earned while fishing pops up like a rank: "Title earned", the same popup and sound.
    Each catch that earns XP: "+N XP" in green fades in over the middle of the log's rank bar and fades out
    after about two seconds; a second catch while it shows adds to it. Nothing in chat.
12. BugSack: no errors, no "blocked an action".

## Atlas: placing fishing areas (dev builds only)

The Classic pack's `Waters.lua` is generated: `luajit tools/atlas-candidates.lua classic waters >
XpieUI-FishingForFun/Packs/Classic/Waters.lua` (the hybrid, `docs/Atlas-Tab-Handoff.md` §3.1). Players find the rest by
fishing. The steps below are only for fixing a zone by hand (a place for a pin, a water with no subzone, an area
that can't be fished). `AtlasDev.lua` is in the TOC between `#@do-not-package@` lines, so release builds leave it out.

1. The review list: `docs/Atlas-Classic-Review.md` (built by `luajit tools/atlas-candidates.lua classic`
   from `references/wago`; refresh those tables with `tools/fetch-wago.ps1`). ✱ marks subzones whose names
   suggest water.
2. In game, stand at a water you fish:
   - `/fff atlas mark` adds a pin there, named by the subzone you're in (its AreaTable ID is looked up by name).
   - `/fff atlas mark Eastvale River` is for a water with no subzone of its own (our name, through `L`).
   - `/fff atlas radius 0.04` sets the last pin's catch radius (default 0.05, in map widths).
   - `/fff atlas list`, `/fff atlas undo` and `/fff atlas clear` work on the zone you're in. Pins are saved
     across sessions.
3. `/fff atlas export` puts the zone's list, in `Waters.lua` form, in the export window. Paste it into
   `XpieUI-FishingForFun/Packs/Classic/Waters.lua`. If a subzone name matches several AreaTable IDs, the comment
   lists them: keep the right one.
4. Tick the zone in the review list. Regenerating `Waters.lua` overwrites hand fixes: put them back after.

## In-game test (Atlas data)

- Full restart once (new files: `Atlas.lua`, `AtlasDev.lua`, the Classic pack's `Waters.lua`).
- Fish anywhere outside an instance, then `/dump XpieFFF_CharDB.sessions[#XpieFFF_CharDB.sessions].catches[1]`:
  the catch has `x` and `y` (0-1). In an instance they should be nil. Note either result here.
- `/dump XpieFFF_DB.atlas.visited`: the zones you've fished before (from your saved spots) and the zone you're in.
- Mark a water with `/fff atlas mark`, export it, paste it into `Waters.lua`, `/reload`, and fish there: "New
  fishing area found: <name>" in the middle of the screen, once.

## In-game test (Atlas page)

Needs the core at `c9b51a1` or later (PRs #22 to #25; pull the core folder), and a **full restart** (new
files in both addons, and the core's first XML file).

- Open Fishing: the tabs are Journal, Collection, Atlas. Atlas opens on the zone you're in, open in the list, gold,
  with the player mark and "Current zone" at the right end of the title's line.
- The map is the zone's own map, fitted. The wheel zooms toward the cursor in about four steps, and stops at the
  art's own size (never blurry). It never zooms out past the fit. Drag pans while zoomed, never past the edges.
  Another zone resets to fit. Your arrow shows only on your own zone.
- Found areas: a check mark in a ring (orange where a Legendary is possible, brown elsewhere). Hover a pin: its
  row lights, and the tooltip shows the name, "Legendaries possible here" and the fish caught there. Hover a found
  row: its pin grows with a gold glow, and pans into view if you're zoomed away from it.
- A zone you haven't visited: grey with a lock in the list, with the tooltip. The map is darkened with "Visit <zone>
  to unlock its fishing areas", and the tiles show dashes. The fish row still shows.
- A zone with no areas yet (none in the pack, none of your own): "No fishing areas found yet" under it; the areas tile
  is a dash.
- Fish where the minimap shows only the zone's name (Eversong Woods' river at 43, 36): "New fishing area found: Open
  waters", a pin there, and "Open waters" under the zone. Catches like that from before this build are found at login.
- Fish in a subzone the pack doesn't list (Undercity's Canals): "New fishing area found: Canals" in the middle of the
  screen, the row with a check, and a pin where you caught it. Subzones you fished before this build are found at
  login, from your saved spots; their pin appears at your next catch there.
- Fish here: a question mark for fish never caught, grey for fish caught elsewhere, full color for fish caught
  here. An orange border where a Legendary is possible. The tooltip is the Collection's, plus "Caught in this zone:
  N". Clicking one opens the Collection on its card.
- Settings > Fishing Journal > Opens to: Atlas opens the window on the Atlas.
- Change zones with the page open: it follows you.


## In-game test (Midnight pack)

The Midnight pack is a new addon folder: run the core's link script once (`..\XpieUI-Core\tools\link-addons.ps1
-WowPath "..." -Repo .`), then a **full restart**. Built with `luajit tools/build-pack.lua midnight` (fish) and
`luajit tools/atlas-candidates.lua midnight waters` (areas).

- The AddOns list shows "XpieUI: Fishing For Fun - Midnight". The pack dropdown lists Classic, then Midnight.
- Journal and Collection on Midnight: 37 fish (20 from the launch zones, 17 from The Coiled Isle).
- Fish in a Midnight zone: the log and skill bar show Midnight Fishing; the catch counts in the Midnight pack.
- Atlas on Midnight: landmass Quel'Thalas with Eversong Woods, Harandar, The Coiled Isle, Voidstorm, Zul'Aman.
  Eversong lists 6 waters, Zul'Aman 4, The Coiled Isle 2; Harandar and Voidstorm fill in as you fish.
- **Which map you're on:** in Eversong Woods, Zul'Aman and Silvermoon City, `/dump C_Map.GetBestMapForUnit("player")`
  where you fish. Expected 2395, 2437 and 2393. If it's 2594 (Eversong) or 2585 (Zul'Aman), tell Claude: those
  inner maps aren't in the pack, so catches there wouldn't count for the zone. Silvermoon City (2393) is a zone of
  its own with no listed fish: fishing there shouldn't visit Eversong.
## In-game test (expansion packs)

Nine new addon folders (The Burning Crusade to The War Within): run the core's link script once, then a **full
restart**. Each is built like Midnight: `luajit tools/build-pack.lua <pack>` and
`luajit tools/atlas-candidates.lua <pack> waters`. Every pack's fish were drafted from the client tables and checked
against warcraft.wiki.gg item pages; zones marked `-- zones unconfirmed` in `tools/packs/<pack>.lua` want a look.

- The AddOns list shows all eleven packs (Classic covers Cataclysm too); the Collection's pack dropdown lists them in release order, under the
  game's own expansion names. Long ones ("Wrath of the Lich King", "Warlords of Draenor") must fit the dropdown.
- In one zone of each expansion you can reach: the Collection and Atlas open on that expansion, the skill bar shows
  its Fishing skill, a catch lands in its pack and puts a pin on the Atlas.
- `/dump C_Map.GetBestMapForUnit("player")` where you fish, when the Atlas doesn't list the zone: some cities are maps
  of their own (Boralus, Dazar'alor, Dalaran), and their catches don't count for the zone around them.
- Known gaps, by design: the Zul'Aman raid fish (Bloodfin Catfish, Crescent-Tail Skullfish) and the 8.3 assault fish
  (Malformed Gnasher, Aberrant Voidfin) have no seeded zone; The Frozen Sea (Wrath) has no map of its own, so its
  fish are listed under Borean Tundra and Dragonblight; Korthia, K'aresh, the Forbidden Reach, Zaralek Cavern and the
  Emerald Dream aren't seeded (no source names their fish).

## In-game test (one addon)

The packs moved inside the addon (2026-12-22). The old pack junctions in your AddOns folder now point at folders
that are gone: delete the eleven `XpieUI-FishingForFun-<Expansion>` junctions there (only the junctions; the files
are in the repo), then a **full restart**. The main `XpieUI-FishingForFun` junction stays as it is.

- The AddOns list shows one line, "XpieUI: Fishing For Fun", and no packs.
- The Collection's pack dropdown still lists all eleven, in release order. Journal, Collection, Atlas and tooltips
  work as before; a catch lands in its expansion's pack.
- No Lua errors at login or `/reload`.

## Atlas: will every name fit the zone list? (dev builds only)

`/fff atlas widths [w]` measures, in the zone list's own fonts, every name the list could ever show, for a list `w`
wide (default 240, the list's width; at the Auction House's 168, 84 zone names and 102 water-named areas were cut):
- every continent (landmass rows);
- every zone map (zone rows);
- every subzone of a zone (area rows), with water-named ones on their own.

All of these come from every expansion. It reports, in the export window, each kind of row:
- how much room the name has (with a count, a lock or a check mark at the right, as the row has);
- how many names don't fit, and the 15 widest;
- the narrowest list width at which they all fit.

The IDs come from `tools/atlas-width-names.lua` (Wago's tables; dev leftovers left out), written to
`XpieUI-FishingForFun/AtlasDevNames.lua`. Regenerate after `tools/fetch-wago.ps1` with
`luajit tools/atlas-width-names.lua > XpieUI-FishingForFun/AtlasDevNames.lua`. No site lists every fishing area
(Wowhead's fishing guides are per expansion and partial), so every subzone stands in for them.
