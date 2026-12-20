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
