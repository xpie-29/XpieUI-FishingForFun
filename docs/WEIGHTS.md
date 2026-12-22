# Fish weights

Weights are our own invention, not game data. Every pack uses the same rules so records stay
comparable across expansions. The code is in `XpieUI-FishingForFun/Weights.lua`.

## Size classes

| Class  | Range (lb)  | Use for |
|--------|-------------|---------|
| small  | 0.1 to 2.5  | minnows, smallfish, guppies, small panfish |
| medium | 0.5 to 10   | most ordinary fish: snapper, trout, salmon, catfish, lobster |
| large  | 3 to 35     | big eels, mightfish, large predators |
| huge   | 15 to 120   | legendary-sized trophies (Old Ironjaw, Old Crafty) |

A pack can override the range for one fish with `weight = { min = n, max = n }`. Use it sparingly, for fish
whose name promises a size the class doesn't fit.

Fish no pack knows (any fished-up cooking trade good: item class 7, subclass 8) use `medium`
(`FFF.DEFAULT_SIZE_CLASS`). Junk and other loot get no weight.

## The roll

```
weight = min + (max - min) * u ^ 2.5        u uniform in [0, 1), rounded to 0.01 lb
```

The exponent (`FFF.WEIGHT_SKEW`) makes light fish common and heavy fish rare.
`P(fraction > f) = 1 - f ^ (1 / 2.5)`:

| Share of catches   | Lands in the range's |
|--------------------|----------------------|
| half               | bottom 18%           |
| one in ten         | top 23%              |
| about one in 60    | top 4%               |

A looted stack of several fish rolls each one and keeps the heaviest. The weight is stored with the catch
(`catch.weight`) and drives personal records.

## Specimen tiers (Phase 3)

A catch's tier comes from its weight, like a real trophy citation (Jeremy, 2026-12-21): the heavier the
fish for its species, the better the tier. Tiers use the game's item quality ladder, names and colors
(`ITEM_QUALITY<n>_DESC`, `ITEM_QUALITY_COLORS`): 1 Common, 2 Uncommon, 3 Rare, 4 Epic, 5 Legendary.

Each tier starts where `FFF.SPECIMEN_CHANCE[tier]` percent of catches get to, as a fraction of the range:
`line = (1 - chance / 100) ^ 2.5`. Tune the chances in `Weights.lua`: nothing else needs to change.

| Tier      | Chance (this tier or better) | About one catch in | Starts at (share of the range) |
|-----------|------------------------------|--------------------|--------------------------------|
| Uncommon  | 33%                          | 3                  | 37%                            |
| Rare      | 13%                          | 8                  | 71%                            |
| Epic      | 5.5%                         | 18                 | 87%                            |
| Legendary | 0.33%, native waters only    | 300                | 99.2%                          |

Tuning history:
- 2026-12-21, first playtest (Jeremy, 30 minutes in Undercity, Eastern Plaguelands and the Arathi Highlands):
  "OK, didn't feel great". Rare 10% → 13% and Epic 2.5% → 5.5%; Uncommon and Legendary unchanged.

- **Native waters** are the pack's `native` zones for the fish. Elsewhere, a roll that lands in the
  Legendary band is folded back into the Epic band: Epic keeps its 1 in 40, and the heaviest fish of a
  species is always its best tier. A fish with no native waters has no Legendary.
- **Citation**: a catch of Rare or better. Records keep the best tier, the citation count and where each
  Legendary was caught (see `Records.lua`); ranks and titles (Phase 3b) count from those.
- **Fresh start**: catches from before Phase 3 have weights but no tier, and count toward nothing.
- A stack keeps its heaviest roll, so its tier is that fish's.
- `/fff debug odds` simulates 100,000 catches in and out of native waters and prints the odds per tier.
