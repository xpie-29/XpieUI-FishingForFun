# XpieUI: Fishing For Fun — Rank XP Tuning

**Status:** v1 spec, 2026-12-21 · **Owner:** Jeremy · **For:** Claude Code
**Replaces:** the rank ladder thresholds in `docs/HANDOFF.md` §10. The titles, citations, toasts and account-wide rank all stay as they are.

## Goal (Jeremy)

An angler fishing actively for **100 hours** at **170–200 catches per hour** reaches the **highest rank (Grand Angler) by the end of those 100 hours**. Earlier ranks come along the way, quickly at first and then more slowly.

## Why the current ladder doesn't work

I simulated the §10 ladder with the real Classic pack (`XpieUI-FishingForFun-Classic/Fish.lua`) and the specimen tier rules as built in `Specimens.lua`. The setup was 15 Classic zones, 170–200 catches per hour, and 60 runs.

| Rank | Median time | Worst run |
|---|---|---|
| Deckhand | 0.1 h | 0.3 h |
| Angler | 0.6 h | 1.1 h |
| Seasoned Angler | 1.9 h | 2.6 h |
| Trophy Angler I | 3.2 h | 5.0 h |
| Trophy Angler II | 5.2 h | 7.3 h |
| Trophy Angler III | 8.1 h | 10.2 h |
| Grand Angler | **never** | **never** |

- **Everything below Grand Angler comes far too fast.** With 6 rares and 3 epics an hour, species gates fill in a few hours.
- **Grand Angler can be impossible.** It needs 30 cited species, but the 15 zones tested only hold **27** different fish. The Classic pack has 42 Legendary-capable fish in total, but some live only in Cataclysm zones, capitals or the Stranglethorn event.
- Species-count gates depend on which zones and packs a player uses, so they can't produce a reliable 100-hour pace.

## The new system: XP drives rank, light gates keep the flavor

### 1. XP per catch

| Source | XP |
|---|---|
| Common catch | 1 |
| Uncommon catch | 4 |
| Rare catch (citation) | 12 |
| Epic catch | 30 |
| Legendary catch (new or upgrade) | 100 |
| First catch of a species, ever | +20 |
| New best tier on a species (per tier step, e.g. Uncommon → Epic = 2 steps) | +10 per step |

Junk never gives XP (as today).

**Why the pace barely depends on catch rate:** Uncommon, Rare, Epic and Legendary are already fixed **per hour** by the tier spec. Catch rate only changes the number of Common catches, which are worth 1 XP each. In the simulation, 170 catches per hour earned about **549 XP an hour** and 200 earned about **583**, only about 6% apart.

### 2. Rank thresholds (total XP, account-wide)

These were calibrated against the simulation at 170 catches per hour, the slow end of the target range.

| Rank | Total XP | Plus gates (cited species / species at Epic / Legendary species) | Pace at 170–200 catches per hour |
|---|---|---|---|
| Greenhorn | 0 | first catch logged | immediately |
| Deckhand | 200 | 1 / – / – | ~15 min |
| Angler | 750 | 5 / – / – | ~1 h |
| Seasoned Angler | 3,000 | 10 / 1 / – | ~4 h |
| Trophy Angler I | 8,000 | 12 / 3 / – | ~12 h |
| Trophy Angler II | 18,000 | 15 / 5 / – | ~30 h |
| Trophy Angler III | 34,000 | 18 / 8 / 1 | ~58–61 h |
| Grand Angler | **53,000** | 20 / 10 / 3 | **~91–97 h** |

- **The gates are lowered** so they're always met before the XP is, even when someone fishes only a handful of zones. In every simulated run, the Grand Angler gates were met by hour 100. The gates stay because they make the rank feel like an angler-program award ("10 species at Epic") and not just a grind meter.
- **A rank is reached when both the XP and the gates are met.**
- **The journal shows progress toward the next rank as XP plus gates,** for example "41,200 / 53,000 XP · 20 / 20 species · 9 / 10 Epic · 3 / 3 Legendary".

### 3. Simulation results with these numbers

These are 60 runs at each catch rate, in 15 Classic zones from the real pack. The angler picks the zone with the most species not yet at Epic.

| Catches per hour | Trophy Angler I | Trophy Angler II | Trophy Angler III | Grand Angler (median / worst) |
|---|---|---|---|---|
| 170 | 13 h | 31 h | 61 h | ~95 h / ~98 h |
| 185 | 12 h | 30 h | 59 h | ~92 h / ~96 h |
| 200 | 12 h | 29 h | 57 h | ~89 h / ~93 h |
| 170–200, mixed by the hour | 12 h | 29 h | 58 h | ~91 h / ~95 h |

(These times are rounded to the hour. Grand Angler was measured at 54,000 XP and then lowered to 53,000 for a few hours of margin.)

### 4. Known effects

- **More packs means a slightly faster pace.** With all expansions installed, the Legendary rate goes up (`legendary fish / 100` per hour, about 2 per hour at 200 fish). That adds about 100 XP an hour, so Grand Angler comes at about 85 hours. This is acceptable: it's a reward for collecting widely. If it isn't wanted, divide Legendary XP by the current Legendary rate per hour.
- **Below 170 catches per hour** (for example, slow manual reeling), Grand Angler lands a few hours past 100. That's fine, since the goal is defined for 170–200.

## 5. Constants (one table)

```lua
FFF.RANK_TUNING = {
  xp = { [1] = 1, [2] = 4, [3] = 12, [4] = 30, [5] = 100, newSpecies = 20, newBestTierStep = 10 },
  ranks = {
    { key = "greenhorn",  xp = 0 },
    { key = "deckhand",   xp = 200,   cited = 1 },
    { key = "angler",     xp = 750,   cited = 5 },
    { key = "seasoned",   xp = 3000,  cited = 10, epic = 1 },
    { key = "trophy1",    xp = 8000,  cited = 12, epic = 3 },
    { key = "trophy2",    xp = 18000, cited = 15, epic = 5 },
    { key = "trophy3",    xp = 34000, cited = 18, epic = 8,  legendary = 1 },
    { key = "grand",      xp = 53000, cited = 20, epic = 10, legendary = 3 },
  },
}
```

## 6. Claude Code tasks

1. **Saved data:** Add account-wide `rank = { xp = n, key = "..." }` to `XpieFFF_DB`. This is a schema bump, so add a migration. Ranks start fresh, matching the "fresh start" rule in HANDOFF §10.
2. **Award XP** on every specimen roll (Specimens.lua already knows the tier, the species' previous best tier and whether the species is new).
3. **Check for a rank-up** after each award. Fire `RANK_UP` so the bigger toast (HANDOFF §10, Phase 3b) can listen for it.
4. **Journal:** show progress as XP plus gates.
5. **Debug:** add rank, XP, XP per hour this session, and the next rank's gaps to `/fff debug odds`.
6. **Test on the harness:** a 100-hour simulation with the Classic pack at 170 and 200 catches per hour must reach Grand Angler by hour 100 in at least 95% of seeds, and Trophy Angler I must not come before hour 8.
7. **Update HANDOFF §10** to point here for thresholds.

## 7. Implementation notes (Claude Code, 2026-12-21)

Built in `Ranks.lua` (constants exactly as in section 5), on the phase 3b branch.

- **Readings of the XP table:**
  - Every Legendary catch gives 100 XP, whether or not it's a new or heavier specimen.
  - The new-best-tier steps on a species' first catch count up from Common, so a first catch at Rare gives
    12 + 20 + 2 × 10 = 52 XP.
  - Junk gives nothing, since only fish reach the records.
- **A rank, once reached, is kept,** even if the numbers would say less.
- **The rank bar** fills with total XP against the next rank's total, the same numbers as its text
  ("Seasoned Angler: 4,100 / 8,000 XP"). It could instead fill only within the current rank's band, the way the
  game's reputation bar does.
- **Saved data:** `rank = { xp, key }` (schema 5, fresh start). Titles already toasted are kept in
  `angler.titles`. The session keeps `xp` for XP per hour.
- **Harness simulation:** Classic pack, the 15 zones with the most fish, 20 seeds per rate. All 40 runs reach
  Grand Angler by hour 100, and none reaches Trophy Angler I before hour 8:

  | Catches per hour | XP per hour | Trophy I | Trophy II | Trophy III | Grand (median / worst) |
  |---|---|---|---|---|---|
  | 170 | 568 | 12.1 h | 30.1 h | 58.4 h | 93.0 h / 95.3 h |
  | 200 | 598 | 11.3 h | 28.4 h | 55.7 h | 88.1 h / 90.8 h |
