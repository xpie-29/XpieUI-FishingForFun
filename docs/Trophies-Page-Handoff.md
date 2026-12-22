# XpieUI: Fishing For Fun — Trophies Page (Journal) Handoff

**Status:** v1, approved by Jeremy, 2026-12-21 · **For:** Claude Code
**Mockup:** https://claude.ai/artifact/Xhx1dCM36JSN3fLe77yXBv (two views: "in progress" and "first visit"). The mockup's art is drawn to match; in game, use only Blizzard's own art (rule in `docs/XPIEUI-CORE.md` / Core design §1).
**Depends on:** `docs/Rank-XP-Tuning.md` (rank, XP, gates), HANDOFF §10 (titles, citations), `Specimens.lua` (Legendary catches).

## 1. Where it lives

- It is a new **fourth category button, "Trophies"**, in the Collection page's top-right row, after Fish, Equipment and Recipes. It uses the same `CATEGORY_SIZE`/`CATEGORY_GAP`, at `TOPRIGHT -26, -31` (Collection.lua). Icon: a trophy or cup icon from the game's own icon set.
- **Selecting Trophies:**
  - **Hidden:** the expansion dropdown, the skill bar (RankBar) and the fish card.
  - **Shown:** two panels in the same space as the list column and the grid area.
    - **Sidebar** (where the waters list is): `TOPLEFT 5, -72`, `LIST_WIDTH` (274) wide, down to the bottom inset.
    - **Main panel** (the grid area): from x = 284 to the right inset (about 648 wide), same top and bottom.
- `settings.journal` remembers the last category as it does today.

## 2. Look: the native achievement window inside our frame

| Piece | Blizzard art |
|---|---|
| Panel border (both panels) | atlases `achievement-wood-nineslice-cornertopleft/-cornertopright/-cornerbottomleft/-cornerbottomright`, `_achievement-wood-nineslice-edgetop/-edgebottom`, `!achievement-wood-nineslice-edgeleft/-edgeright` (NineSlice) |
| Panel background | the Achievement UI parchment (Blizzard_AchievementUI, `Interface\AchievementFrame\…`). **VERIFY** the exact file names in the 12.1.7 source, since they are files, not atlases. The summary page's background is the reference. |
| Section headers ("Fishing Rank", "Titles", "Legendary Trophies") | the summary page's header band, as behind "Recent Achievements" / "Progress Overview". **VERIFY** its texture in the summary template. Text: GameFontNormalLarge (gold). |
| Title rows | the achievement row template's look. **Earned:** full-color parchment and title band. **Not earned:** the desaturated parchment, as in the native "not earned" state. Reuse the textures the template uses; don't inherit the template, which needs Blizzard_AchievementUI loaded. **VERIFY** the names. |
| Icon ring (rows and trophies) | atlas `ui-achievement-iconframe` (74×74, scaled to the icon) |
| Title-row shield | atlas `ui-achievement-shield-nopoints` (earned), `ui-achievement-shield-nopoints-desaturated` (not earned), 60×56, scaled to about 34 wide |
| Trophy badge | atlas `ui-achievement-shield-1` (63×56, the points shield with the side flourishes). `ui-achievement-shield-2` is the alternate if it reads better in game. |
| Rank bar | the summary progress bar, as `AchievementFrameSummaryCategoriesStatusBar` (its border, fill and background). **VERIFY**. |

- All atlas names above are confirmed in `references/wago/UiTextureAtlasMember.csv`. Items marked **VERIFY** are plain texture files: confirm their paths before use. If one isn't usable without loading Blizzard_AchievementUI, say so in the PR rather than drawing a substitute.
- Fonts: XpieUI: Core's font objects (`XpieUI_Font_*`). Colors: `NORMAL_FONT_COLOR` (gold) for headers and labels, `HIGHLIGHT_FONT_COLOR` for values, and `ITEM_QUALITY_COLORS[5]` (Legendary orange) for trophy weights.

## 3. Main panel, top: Fishing Rank

- **Header:** "Fishing Rank".
- **Bar:** full panel width minus about 10 px each side, about 40 tall.
  - **Left label:** the current rank name, gold and larger.
  - **Right label:** total XP / XP the next rank needs, for example "21,450 / 34,000 XP" (Trophy Angler II). **Jeremy (in game, replacing XP into this rank):** XP shows the same numbers everywhere: this page, the log's rank bar, its tooltip and `/fff`.
  - **Fill:** the same fraction.
- **Line under the bar** (small, dark text): what the next rank also needs, for example "Next: Trophy Angler III · 18 species cited (16) · 8 at Epic (6) · 1 Legendary (4)". Show only gates that rank has.
- **At Grand Angler** (top rank): the bar is full, the right label shows total XP, and the line reads "Highest rank reached".

## 4. Main panel, bottom: Titles

- **Header:** "Titles", with a right-aligned count such as "3 / 6 earned".
- **Rows:** a scrolling list (ScrollBox) of every title from HANDOFF §10. That covers each "[Fish] Specialist" for species in installed packs plus the capstones. Each row is full width, about 60 tall, with about 4 px gaps.
  - **Left:** a 46 px icon in `ui-achievement-iconframe`. For Specialist titles this is the fish's item icon; for capstones, pick a fitting game icon.
  - **Center:** the title name (large, white with shadow) and its requirement under it (small, dark).
  - **Earned:** the date earned (gold, small) above the nopoints shield, on the right.
  - **Not earned:** the desaturated row, plus a thin progress bar under the requirement (for example "7 / 10"); greyed-out shield, no date.
- **Order:** earned first, newest first. Then not earned, by percent complete (highest first), then by name.
- **Tooltip** on a row: the title name and requirement. For a Specialist, also the species' citation count and best tier.

## 5. Sidebar: Legendary Trophies

- **Header:** "Legendary Trophies".
- **One row per species with a Legendary,** showing that species' best (heaviest) Legendary (**Jeremy: approved**). Upgrades replace the row's weight, zone and date.
- **Order:** newest first, by the date of the shown specimen.
- **Row** (about 60 tall, full sidebar width minus padding, earned-row look):
  - **Left:** a 40 px fish item icon in `ui-achievement-iconframe`.
  - **Middle:** fish name (white with shadow; truncate with "…") and, under it, the zone where that specimen was caught (small, dark).
  - **Right, right-aligned:** the `ui-achievement-shield-1` badge, with the **weight** in Legendary orange in the middle (number, with a small "lb" under it), and the **date caught** under the badge (gold, small, like the native achievement date).
- **Tooltip:** fish name, weight, zone and subzone, date, and "Legendary specimen". If there were earlier Legendaries of the species, add "Best of N".
- **Empty state** (no Legendaries yet): a greyed-out shield (`ui-achievement-shield-nopoints-desaturated`), "No Legendary trophies yet", and under it "Every Legendary specimen you catch earns a trophy here."

## 6. Data

- **Rank and XP:** `XpieFFF_DB.rank` (Rank-XP-Tuning §6).
- **Titles:** earned date per title. If the store doesn't record it yet, add `db.titles[key] = time()` when each title is earned. This is a schema bump with a migration; titles already met count as earned on first load, dated that day.
- **Trophies:** for each species, its best Legendary specimen: weight, zone map, subzone and time. If records don't keep the Legendary's zone and time today, store them from the next Legendary on. Older entries show the zone as "Unknown" (no guessing).
- **Updates:** refresh live on `RANK_UP`, on title earned, and on a Legendary catch while the page is open.

## 7. Done when

- The page matches the mockup's layout in game, using only Blizzard art. The PR includes screenshots of both states: some progress, and a fresh account with no Legendaries.
- Long fish names truncate cleanly, and the title list scrolls with the mouse wheel.
- Tests on the harness cover title sorting, the trophy list (best per species, newest first), the rank label math (within-rank numbers) and the top-rank state.

## 8. Implementation notes (Claude Code, 2026-12-21)

**Revised 2026-12-22 after Jeremy saw it in game.** The achievement-window frames looked wrong in the journal,
so they're gone: no wood border, panel background, header bands or "Achievements Earned" bar. The page is
the Collection page as on every other category:
- It keeps the expansion dropdown and skill bar. Each expansion has its own trophies: the Legendary
  Trophies list and the titles (Specialists, the Unsinkable) are the selected expansion's. Leviathan Hunter and
  Teller of Tall Tales are account-wide and show on every expansion.
- Left: the waters list's inset and background. Right: the grid's inset and tiled background.
- Fishing Rank: a plain heading, the rank name, the XP at the right, and the fishing log's rank bar
  (the reputation bar look) at 24 tall, then the "Next:" line.
- Only the rows are the achievement window's (AchievementStyle `CreateRow`).

The original notes follow; the panel, header and bar items no longer apply.


Built in `Trophies.lua` (data and view) and `Collection.lua` (the fourth category). The art pieces are a new
XpieUI: Core library, `AchievementStyle` v1 (core PR #15), since the achievement window's look is family-wide.

- **VERIFY items, checked against `Blizzard_AchievementUI` 12.1.7:** all are plain files under
  `Interface\AchievementFrame\` and usable without loading the achievement window.
  - Panel background: `UI-Achievement-AchievementBackground`, top half (tex coords 0–0.5), as the summary page shows it.
  - Header band: `UI-Achievement-RecentHeader` (tex coords 0–0.71875), as behind "Recent Achievements".
  - Rows: `UI-Achievement-Parchment-Horizontal` (earned) or `-Desaturated`, with the title band from
    `UI-Achievement-Borders`, red border (0.7, 0.15, 0.05) or grey, as `AchievementTemplateMixin:Saturate` / `Desaturate`.
  - Rank bar: the "Achievements Earned" bar: `UI-Achievement-Header` caps, the skills bar fill
    (`Interface\PaperDollInfoFrame\UI-Character-Skills-Bar`), its caps scaled to 40 tall.
  - No game NineSlice layout uses the wood atlases, so the core applies its own table of the 8 atlases at
    their own size (64).
- **Icons:**
  - The Trophies button: 311945 (the 7th Place Fishing Trophy).
  - Capstones, from the game's own fishing achievements: Leviathan Hunter 132107 (The Lurker Above),
    Teller of Tall Tales 133892 (Master Angler of Azeroth), the Unsinkable 4620674 (Accomplished Angler).
- **Wording:**
  - "the Unsinkable" reads "Catch a Legendary of every fish from Classic.", naming the expansion and not a
    "data pack", by the no-addon-wording rule. It counts the installed pack closest to complete.
  - Teller of Tall Tales reads "Catch Legendaries in 5 different waters.".
- **Titles listed:** the 3 capstones plus a Specialist for every non-junk fish in the installed packs (47 with
  Classic). Earned dates come from the existing `angler.titles[key] = time()`; no new schema was needed.
- **Trophies:**
  - Specimens now store the zone and subzone names.
  - Older ones fall back to their map's name and then to "Unknown".
  - "Best of N" counts the species' Legendary catches.
- **Not done here:** screenshots. They need the game; please take both states in-game for the PR.
