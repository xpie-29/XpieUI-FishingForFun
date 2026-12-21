# tools/

Dev-only scripts. Nothing here ships (see `ignore` in `.pkgmeta`). All Lua tools run with LuaJIT from the
repo root.

- `link-addons.ps1`: junctions the addon folders into the game's AddOns folder. See `docs/DEV.md`.
- `fetch-wago.ps1`: downloads the client tables (`Item`, `ItemSparse`, `UiMap`) from wago.tools into the
  gitignored `references/wago/`. Add `-Build 12.1.7.71586` to pin a build.
- `build-pack.lua`: `luajit tools/build-pack.lua classic` builds `XpieUI-FishingForFun-Classic/Fish.lua`
  from `packs/classic.lua`, checking every ID, name and zone against the client tables. It writes
  `references/classic-candidates.txt` with fish-type items the pack doesn't list. See `docs/DEV.md`.
- `build-core-data.lua`: `luajit tools/build-core-data.lua` builds the core's `Data/Lures.lua` (lure enchants,
  bonuses, items) and `Data/Zones.lua` (zone → expansion, expansion → fishing skill line) from the client tables.
- `packs/`: hand-written pack sources. Edit these, never the generated `Fish.lua`.
- `test/`: behavior tests for the core addon and the Classic pack against a fake WoW API.
  `luajit tools/test/test.lua XpieUI-FishingForFun`. They check logic only; behavior in game still needs
  the in-game tests in `docs/DEV.md`.
