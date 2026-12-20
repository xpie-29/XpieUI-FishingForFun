# tools/

Dev-only scripts. Nothing here ships (see `ignore` in `.pkgmeta`).

- `link-addons.ps1`: junctions the addon folders into the game's AddOns folder. See `docs/DEV.md`.
- Phase 2 adds the script that builds data-pack Lua tables from wago.tools DB2 exports
  (raw exports live in the gitignored `references/`).
