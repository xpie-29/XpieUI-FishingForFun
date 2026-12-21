# XpieUI-Core sync

Which XpieUI-Core version Fishing For Fun has caught up with. Core repo:
`C:\Users\xanec\Documents\Projects\XpieUI-Core` (github.com/xpie-29/XpieUI-Core); what moves there and how the two
talk: `docs/XPIEUI-CORE.md`.

Last reviewed core commit: `7e9541b` (2026-12-21: README only, nothing to use yet)

## How to catch up

1. `sh tools/core-changes.sh` lists the core's new commits on main and the files they changed (exit 1: none).
2. Read them (and the core's changelog / handoff docs). For each: does Fishing For Fun use it, need to change for
   it (a raised API version, a renamed call), or still carry its own copy that can now go?
3. Do that work on a branch here, like any other change.
4. Update the commit above to the newest core commit reviewed, with a one-line note of what was adopted.

## Adopted from the core

(nothing yet)
