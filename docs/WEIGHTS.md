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

Tiers follow Jeremy's tuning spec, `docs/Specimen-Tier-Tuning.md`; the code is `XpieUI-FishingForFun/Specimens.lua`.
They use the game's item quality ladder, names and colors (`ITEM_QUALITY<n>_DESC`, `ITEM_QUALITY_COLORS`):
1 Common, 2 Uncommon, 3 Rare, 4 Epic, 5 Legendary.

The tier rolls first, from per-hour targets and pity. Then the weight rolls inside that tier's band of the
species' range, with the same skew, so a better tier is always a heavier fish:

| Tier      | Band (share of the range) |
|-----------|---------------------------|
| Common    | 0 to 40%                  |
| Uncommon  | 40 to 70%                 |
| Rare      | 70 to 87%                 |
| Epic      | 87 to 97%                 |
| Legendary | 97 to 100%                |

The bands live in `FFF.TIER_TUNING.bands`, next to every other tuning number.

Tuning history:
- 2026-12-21, first playtest of the by-weight system (Jeremy, 30 minutes in Undercity, Eastern Plaguelands and
  the Arathi Highlands): "OK, didn't feel great". Rare 10% → 13%, Epic 2.5% → 5.5%.
- 2026-12-21: replaced by the tuning spec (per-hour rates, zone weights, pity). The by-weight playtest's tiers
  were cleared once (schema 4).
