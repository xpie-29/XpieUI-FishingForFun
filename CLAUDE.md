# XpieUI – Fishing For Fun

Retail WoW fishing addon (core + per-expansion data packs). Jeremy's personal addon, likely published later.

- **Start here:** `docs/HANDOFF.md` has the scope, architecture, build order and open decisions.
- `references/` is gitignored and dev-only. Never ship it, and never copy code from the reference addons
  (The Fishing Log and Forever Fishing are All Rights Reserved: use them as behavior references only).
- Verify retail API behavior in-game or against current docs. Don't guess.
- Work in phases on branches and open PRs for review. Ask Jeremy before deciding anything listed under "Open decisions".
- **No XpieUI in the game itself** (family rule, XpieUI-Core design doc §1 and §10). A player should feel these
  features were always part of the game. Only the AddOns list and Options > AddOns may name XpieUI or Fishing For
  Fun. Everywhere else: no addon name in frame titles, tooltip lines or headers, chat prefixes or messages, and no
  "click to..." hints or other addon-style instructions. Word every string the way Blizzard would for a native
  feature. Tell the player things with the core's `Notify` (`Alert`: middle of the screen; `System`: a chat line in
  the system color); `FFF:Print` is for slash replies and debug only. Exception (Jeremy): an export (`/fff export`)
  may name the addon in its header, since it identifies where the data came from.

## XpieUI-Core (family core addon, required dependency)

- Core repo: `C:\Users\xanec\Documents\Projects\XpieUI-Core`. Plan and contract: `docs/XPIEUI-CORE.md`.
- **At the start of a session**, run `sh tools/core-changes.sh`. If the core's main has new commits, tell Jeremy
  what changed and what Fishing For Fun should adopt, then follow `docs/CORE-SYNC.md`.
- **Shared code goes in the core, built alongside the feature that needs it** (Jeremy's rule): don't add a
  family-wide helper here first. To change the core, work in an Orca worktree of XpieUI-Core on its own branch
  and open a PR there. Never edit the core's main checkout, where the core's own session works. Tell Jeremy the
  core PR and the Fishing For Fun PR that depends on it go together.
