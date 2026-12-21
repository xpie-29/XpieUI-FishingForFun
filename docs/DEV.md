# Development

## Repo layout

| Folder | Ships | What |
|---|---|---|
| `XpieUI_FishingForFun/` | yes | Core addon: logic, UI, SavedVariables, public API |
| `XpieUI_FishingForFun_Classic/` | yes | Data pack: Vanilla + Cataclysm (old world on retail) |
| `docs/` | no | Handoff, decisions, data notes |
| `tools/` | no | Dev scripts (junctions, data builders) |
| `references/` | no | Gitignored. Dev-only exports, notes, screenshots |

## Dev loop: junctions into the game

Link the addon folders into your retail AddOns folder once. After that, edits in the repo show up
in game after `/reload` (new files and TOC changes need a full client restart).

From the repo root in PowerShell:

```powershell
.\tools\link-addons.ps1 -WowPath "<your World of Warcraft folder>"
```

The script makes one junction per `XpieUI_FishingForFun*` folder in `<WowPath>\_retail_\Interface\AddOns`.
It skips anything already there that isn't a junction. `-Unlink` removes only the junctions.

Manual equivalent from `cmd`:

```bat
mklink /J "<WoW>\_retail_\Interface\AddOns\XpieUI_FishingForFun" "<repo>\XpieUI_FishingForFun"
mklink /J "<WoW>\_retail_\Interface\AddOns\XpieUI_FishingForFun_Classic" "<repo>\XpieUI_FishingForFun_Classic"
```

If PowerShell blocks the script, run it once with
`powershell -ExecutionPolicy Bypass -File .\tools\link-addons.ps1 -WowPath "..."`.

## Interface number

TOCs use `## Interface: 120107` (retail 12.1.7). Source: the retail client's `.build.info`, cross-checked
against installed addons on 2026-12-20. When a patch lands, check in game with
`/dump select(4, GetBuildInfo())` and update every TOC.

## Architecture decisions

- **Public API global: `XpieFFF`.** Data packs are separate addons and can't see the core's private
  addon table, so the core publishes `XpieFFF` (matching the `XpieFFF_` SavedVariables prefix).
  Packs call `XpieFFF.RegisterPack(info)` and `XpieFFF.RegisterFish(packId, fishTable)`.
- **Data packs load normally, not LoadOnDemand.** Each pack has `## Dependencies: XpieUI_FishingForFun`
  and loads at login right after the core. Tooltips, the journal and catch logging all need fish data
  from the start, and pack data is small, so on-demand loading would add complexity for no real
  saving. Revisit only if packs get large enough to matter for memory.
- **Unknown fish:** `XpieFFF.GetFish(itemID)` returns nil for fish no pack knows. Callers log them
  anyway and use `XpieFFF.DEFAULT_SIZE_CLASS`.
- **SavedVariables:** `XpieFFF_DB` (account) and `XpieFFF_CharDB` (character, session history only).
  Each has its own `schemaVersion` and migration list in `Database.lua`. To change a schema, bump the
  constant and add `MIGRATIONS[n] = function(db) ... end`. Data saved by a newer build is left untouched,
  and `FFF.dbWritable` is set to false.
- **Localization:** all user-facing strings go through `L["English text"]`. Missing keys fall back to
  the English text. Locale files live in `XpieUI_FishingForFun/Locales/`.

## Packaging

`.pkgmeta` targets the BigWigs packager. It builds one zip with both addon folders at its root
(`move-folders`) and leaves out `docs`, `tools`, `references` and `CLAUDE.md`.

It has **not been dry-run**. It was checked against the packager's `release.sh` source (2026-12-20):
- The packager finds both TOCs through the `move-folders` keys. No root TOC is needed.
- Moving `XpieUI_FishingForFun/XpieUI_FishingForFun` up into its own parent is guarded:
  the source isn't deleted before the move.

Both TOCs must keep the same `## Interface` flavor (retail). If they don't, the packager treats the
build as multi-version and rejects `@version-*@` keywords. Check the first packaged zip by hand.

## In-game smoke test (Phase 0)

1. Both addons appear in the AddOns list as **XpieUI - Fishing For Fun** and
   **XpieUI - Fishing For Fun: Classic**, without an "out of date" warning.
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
| `LogWindow.lua` | Rough session log window. Placeholder look. |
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
9. Key Bindings shows the two **XpieUI - Fishing For Fun** bindings (note which section).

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
