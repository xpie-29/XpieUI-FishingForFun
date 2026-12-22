# XpieUI: Fishing For Fun — Specimen Tier Tuning

**Status:** v1 spec, 2026-12-21 · **Owner:** Jeremy · **For:** Claude Code

## Goals (Jeremy)

- An **actively fishing** player sees **at least 6 rares, 3 epics and 1 legendary per hour**. A legendary may be an upgrade of one they already own.
- A player fishing actively for **100 hours** collects **at least 80% of all legendaries across every expansion**.
- Fishing should feel rewarding as a light mini-game, never like a grind. Pity protects against bad luck.

## Key point: the rates are per hour, not per catch

The targets are in hours, so the addon converts them to per-catch chances using the player's **measured catch rate** (`CPH`, catches per hour of active fishing):

- **Measuring it:** `CPH` comes from the catch log's session timing, smoothed as a rolling average of active sessions. It is clamped to 40–300 and defaults to 60 until there's data.
- **Why:** If a fast angler using the one-key cast makes 150 catches an hour, the per-catch chances shrink, so everyone gets the same rewards per hour.
- **Pity thresholds:** these are also stored in minutes and converted with `CPH`.

## 1. Tier rates per hour

| Tier | Per hour (`R_tier`) | Per-catch chance |
|---|---|---|
| Legendary | `max(1, LEGENDARY_FISH_COUNT / 100)` | `R / CPH` |
| Epic | 3 | `3 / CPH` (5% at 60) |
| Rare | 6 | `6 / CPH` (10% at 60) |
| Uncommon | 15 | `15 / CPH` (25% at 60) |
| Common | the rest | `1 − sum of the above` |

- `LEGENDARY_FISH_COUNT` is the number of distinct fish that can roll a legendary, counted across **all installed data packs**. Recompute it when packs load.
- **Why legendary scales with fish count:** A simulation assumed 60 catches per hour, zones of about 10 fish, a player who always fishes the zone missing the most legendaries, and the pity rules below. With a base of 1 per hour, 100 fish reaches 90% in 100 hours, but 200 fish only reaches 61%. Using `fish ÷ 100` per hour keeps the 100-hour result at about 80–90% for any fish count.

| Legendary fish | Base rate per hour | Actual rate with pity | Collected after 100 hours |
|---|---|---|---|
| 100 | 1.0 | ~1.4 | 90% |
| 150 | 1.5 | ~1.8 | 85% |
| 200 | 2.0 | ~2.2 | 80% |

## 2. Rolling a catch

The game decides which fish is caught, and the addon only rolls the tier. The roll goes from the top tier down: legendary → epic → rare → uncommon → common, and the first success wins. Each tier's chance for the caught fish `x` in zone `z` is:

```
P_tier(x) = p_tier × w_tier(x) / Σ_{y in z} share(y) × w_tier(y)
```

Here `p_tier` is the per-catch chance from §1 (with pity from §3 applied).

The zone-wide rate stays exactly `p_tier`. The weights only change **which fish** receives the tier.

| Tier | Weight `w(x)` | Effect |
|---|---|---|
| Legendary | `(1 / share(x)) × (0.4 if the player owns x's legendary else 1)` | Every fish in the zone is about equally likely to be the next legendary, and missing ones come first |
| Epic | `1 / sqrt(share(x))` | Rarer fish get a fair share |
| Rare / Uncommon | `1` | These follow normal catch rates |

Every `P_tier(x)` is capped at **0.5**.

## 3. Pity

Pity is counted **account-wide**, matching the collection, and **per tier** (not per fish). Store the counters in the account-wide saved data so they carry over when the player switches characters. Each counter holds the minutes of active fishing since the last catch of that tier or higher, converted with `CPH`.

| Tier | Ramp starts | Guaranteed by |
|---|---|---|
| Rare | 10 min | 20 min |
| Epic | 20 min | 40 min |
| Legendary | 60 min | 120 min |

- **During the ramp,** `p_tier` rises linearly from its base value to 1.0 at the guarantee point.
- **A tier won through pity** still uses the §2 weights.
- **Resetting:** Catching a tier resets its counter and the counters of every lower tier. An epic also counts as a rare for pity.
- **Active time only:** AFK, loading screens and time away from water don't count. Use the same "active session" definition the catch log uses.

## 4. Duplicates

A tier the player already owns for a fish rolls that specimen's size or weight. It replaces the stored specimen only if it's better, and the log shows "Upgrade!" or "New record" the way it does today.

## 5. Fish share per zone

```
share(x, z) = max(0.005, (wago_count(x,z) + player_count(x,z)) / (wago_total(z) + player_total(z)))
```

- Wago counts come from the data packs. Player counts come from the catch log (account-wide, so the data improves faster).
- The 0.5% floor stops a fish caught once from getting an extreme weight.
- Pools and open water: use zone-level shares for v1. Splitting by pool or open water can come later if the data supports it.

## 6. Constants (one table, easy to tune)

```lua
TIER_TUNING = {
  perHour      = { legendaryMin = 1, legendaryPerFish = 1/100, epic = 3, rare = 6, uncommon = 15 },
  pityMinutes  = { rare = {10, 20}, epic = {20, 40}, legendary = {60, 120} },
  ownedLegendaryWeight = 0.4,
  epicWeightExponent   = 0.5,
  maxTierChance        = 0.5,
  minShare             = 0.005,
  cph = { default = 60, min = 40, max = 300 },
}
```

## 7. Tests (on the harness)

- **Simulation test:** run 100 simulated hours with N = 100, 150 and 200 fish. The result must reach at least 80% legendaries collected and at least 6 rares, 3 epics and 1 legendary per hour, at both 60 and 150 catches per hour.
- **Pity test:** with all randomness forced to fail, each tier lands exactly at its guarantee time.
- **Weighting test:** in one zone, the share of legendaries by fish (excluding owned fish) is roughly even over 10,000 rolls.

## 8. Claude Code tasks for `LEGENDARY_FISH_COUNT`

Nobody knows this number yet. It has to be computed, never hard-coded.

1. **At runtime:** Once all installed data packs have registered through `XpieFFF.RegisterPack`, count the distinct fish that can roll a legendary, across every expansion and zone, then cache the result. Recompute it whenever a pack registers later (for example, a pack loaded on demand).
   - Count each item ID once, even if the fish appears in several zones.
   - Leave out anything that isn't a specimen (junk, treasure, quest items, and so on).
2. **At build time:** Add a small report to the data build script (`tools/`), or a test, that prints the count for each expansion pack and the total. Jeremy can then see the number and how it affects the legendary rate.
3. **In the PR description:** Post the current total and the resulting legendary rate per hour (`max(1, count / 100)`).
4. **Optional, in the debug output:** Show the count, the player's measured `CPH`, and the current per-catch chances, so tuning can be checked in-game.

## Decisions (Jeremy, 2026-12-21)

- Pity is account-wide, like the collection.
- `LEGENDARY_FISH_COUNT` is computed by the addon from the installed data packs (§8).
- **Weight inside the tier's band** (review, 2026-12-21): the tier rolls first (§2), then the weight rolls inside
  that tier's slice of the species' range, so a Legendary is always heavier than an Epic of the same fish and
  the heaviest fish keeps its best tier. The bands are in `TIER_TUNING`.
- **Legendary stays native-waters only** (HANDOFF §2): the §2 weighting picks among the zone's native fish, and
  Legendary pity only counts catches made where at least one fish is native.
- **Shares (§5): an even start plus the account's catches.** wago.tools has no catch or drop rates, so instead of
  `wago_count` every fish the packs list for a zone starts with the same small prior, and real catch counts take
  over as the player fishes there.
- **Best specimen per tier** (§4): each fish keeps its heaviest specimen at every tier (weight, place, date).
  "Owns a Legendary" means it has one. It also feeds the trophies page later.
- **Clear specimen data once**: a one-time migration clears the tiers, citations and Legendaries from the
  by-weight playtest system. Weights, personal bests and the journal stay.
- **Built on PR #13**, replacing the by-weight roll before it reaches main.

## Implementation notes (Claude Code)

Choices the spec left open, made while building. Each can change.

- **Catch rate (`CPH`)** counts catches of fish only (no junk or treasure: they never roll a tier), per hour of
  active fishing: a session's first cast to its last cast or catch, so idle time before a session times out
  doesn't count. It's the last 10 sessions (account-wide) plus the one running now, and the default 60 until
  there are 10 minutes of data.
- **Pity** counts catches, with the minutes converted by `CPH` (20 minutes at 60 catches an hour = 20 catches).
  The counter includes the catch being rolled, so with every roll failing, a Rare lands on catch 20 exactly.
- **The guarantee and the caught fish.** The game picks the fish, so at the guarantee point pity gives the tier to
  whatever fish was caught. For Legendary, that is only if the fish is native here and you don't own its
  Legendary yet (or you own every native fish's Legendary here). Otherwise it waits for a fish that qualifies,
  and the weights make that likely soon. Before the guarantee, during the ramp, the §2 weights and the 0.5 cap
  apply as written.
- **Each tier hits its own rate.** The roll goes top down and the first win stops it, so a tier only gets the
  catches the tiers above it left. Each tier's chance is divided by that share (base chances, without pity, at
  least 0.5), so Rare stays at 6 an hour even when Legendaries are frequent. Without it, 200 fish at 60 catches
  an hour gave 5.9 Rares an hour, under the goal.
- **Shares**: each fish the packs list for a zone (its `zones` and `native` waters) starts with 3 virtual
  catches (`sharePrior`); the account's real catches there are added.

## Results (tests, 2026-12-21)

- `LEGENDARY_FISH_COUNT`: Classic 42 of its 44 fish (Raw Slitherskin Mackerel and Raw Bristle Whisker Catfish have
  no native waters), total 42. That gives `max(1, 42 / 100)` = **1 Legendary an hour**.
- 100 simulated hours (zones of 10 fish with uneven shares, always fishing the zone missing the most):

  | Legendary fish | Catches/h | Legendaries collected | Rare/h | Epic/h | Legendary/h |
  |---|---|---|---|---|---|
  | 100 | 60 | 93% | 6.5 | 3.9 | 1.34 |
  | 100 | 150 | 98% | 7.2 | 3.7 | 1.49 |
  | 150 | 60 | 88% | 6.7 | 3.6 | 1.93 |
  | 150 | 150 | 87% | 7.3 | 3.6 | 1.85 |
  | 200 | 60 | 80% | 6.1 | 3.5 | 2.18 |
  | 200 | 150 | 82% | 7.0 | 3.7 | 2.21 |

Jeremy's own 100-hour run (Classic stand-ins, 170–240 catches an hour) is `docs/FFF-100h-Simulation.md`: it matches
these rates (1.5 Legendary, 4.0 Epic, 7.0 Rare an hour). Two differences from the addon: it lets every fish roll a
Legendary (here, 2 of Classic's 44 fish have no native waters and can't), and its shares are stand-ins (the addon's
start even and learn from your catches, since wago.tools has no catch rates). Tuning called done for now
(Jeremy, 2026-12-21).
