# tools/

Dev-only scripts. Nothing here ships (see `ignore` in `.pkgmeta`). All Lua tools run with LuaJIT from the
repo root.

The XpieUI family's shared dev tools live in XpieUI-Core's `tools/` (the test harness, the link script,
the wago fetch and the CSV reader). The scripts here find the core next to this repo (`..\XpieUI-Core`), or
at the `XPIEUI_CORE` environment variable (for a core worktree): `XPIEUI_CORE=<path> luajit tools/test/test.lua ...`.

- Junctions into the game: `..\XpieUI-Core\tools\link-addons.ps1 -WowPath "..." -Repo .` (see `docs/DEV.md`).
- `fetch-wago.ps1`: downloads the client tables the builds below read from wago.tools into the gitignored
  `references/wago/`, with the core's fetch script (this file only lists the tables). Add
  `-Build 12.1.7.71586` to pin a build.
- `build-pack.lua`: `luajit tools/build-pack.lua classic` builds `XpieUI-FishingForFun/Packs/Classic/Fish.lua`
  from `packs/classic.lua`, checking every ID, name and zone against the client tables. It writes
  `references/classic-candidates.txt` with fish-type items the pack doesn't list. See `docs/DEV.md`.
- `build-core-data.lua`: `luajit tools/build-core-data.lua` builds the addon's `Data/Lures.lua` (lure enchants,
  bonuses, items, tackle) and `Data/Recipes.lua` (cooking recipes with fish) from the client tables. Zones and
  each expansion's skill line are XpieUI: Core's data (its `tools/build-data.lua`).
- `packs/`: hand-written pack sources. Edit these, never the generated `Fish.lua`.
- `test/`: behavior tests for the addon and the Classic pack on the core's fake WoW API (the core loads first,
  like in game). `luajit tools/test/test.lua XpieUI-FishingForFun`. They check logic only; behavior in game still needs
  the in-game tests in `docs/DEV.md`.
