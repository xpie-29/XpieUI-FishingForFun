# Fish weights

Weights are our own invention, not game data. Every pack uses the same rules so records stay
comparable across expansions. The code is in `XpieUI_FishingForFun/Weights.lua`.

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

Phase 3 adds specimen tiers. They roll separately and don't change the weight formula.
