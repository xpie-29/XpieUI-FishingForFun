# Fishing For Fun — 100-hour simulation (Classic only)

**Setup:** 15 Classic zones, 20 distinct fish, Classic data pack only (LEGENDARY_FISH_COUNT = 20, so legendary base = 1/hour). Catch rate drawn each hour between 170 and 240. Each hour the angler fishes the zone with the most missing legendaries. Spec: Specimen-Tier-Tuning.md v1 (per-hour rates, missing-first legendary weighting, account-wide pity 20/40/120 min).

> **Fish tables are stand-ins.** Real zone fish lists and shares come from the Wago data packs; these are realistic approximations so the shape of the results is right. The tier math is the real spec.

## Summary (this run, seed 7)

| | Total | Per hour |
|---|---|---|
| Legendary | 146 | 1.5 |
| Epic | 402 | 4.0 |
| Rare | 695 | 7.0 |
| Uncommon | 1,374 | 13.7 |
| Common | 18,095 | 180.9 |
| **All catches** | **20,712** | **207** |

- New legendaries: **20 of 20** · legendary upgrades (duplicates): 126
- Legendary collection milestones: 50% by hour 7, 80% by hour 11, 100% by hour 21
- Hours with no legendary: 6 of 100

## Zones fished

| Zone | Hours |
|---|---|
| Elwynn Forest | 5 |
| Dun Morogh | 3 |
| Durotar | 6 |
| Westfall | 11 |
| Loch Modan | 4 |
| Redridge Mountains | 7 |
| Silverpine Forest | 6 |
| Wetlands | 5 |
| Hillsbrad Foothills | 10 |
| Duskwood | 8 |
| Arathi Highlands | 7 |
| Stranglethorn Vale | 9 |
| The Hinterlands | 4 |
| Western Plaguelands | 6 |
| Eastern Plaguelands | 9 |

## Catches by fish and specimen tier

| Fish | Caught | Common | Uncommon | Rare | Epic | Legendary |
|---|---|---|---|---|---|---|
| Raw Bristle Whisker Catfish | 2,888 | 2,558 | 174 | 102 | 46 | 8 |
| Raw Mithril Head Trout | 2,842 | 2,486 | 187 | 106 | 45 | 18 |
| Raw Longjaw Mud Snapper | 1,891 | 1,676 | 106 | 57 | 38 | 14 |
| Oily Blackmouth | 1,701 | 1,480 | 119 | 59 | 32 | 11 |
| Raw Spotted Yellowtail | 1,369 | 1,211 | 96 | 35 | 21 | 6 |
| Raw Slitherskin Mackerel | 1,332 | 1,151 | 95 | 51 | 25 | 10 |
| Raw Rainbow Fin Albacore | 1,242 | 1,088 | 73 | 42 | 26 | 13 |
| Raw Brilliant Smallfish | 1,231 | 1,069 | 84 | 39 | 32 | 7 |
| Raw Redgill | 1,130 | 983 | 73 | 48 | 19 | 7 |
| Raw Rockscale Cod | 1,064 | 917 | 76 | 29 | 29 | 13 |
| Firefin Snapper | 1,001 | 865 | 76 | 30 | 23 | 7 |
| Raw Sagefish | 651 | 558 | 48 | 20 | 17 | 8 |
| Raw Glossy Mightfish | 589 | 502 | 47 | 23 | 14 | 3 |
| Raw Sunscale Salmon | 462 | 411 | 32 | 12 | 5 | 2 |
| Raw Nightfin Snapper | 436 | 383 | 26 | 12 | 7 | 8 |
| Raw Loch Frenzy | 307 | 274 | 21 | 9 | 2 | 1 |
| Raw Greater Sagefish | 221 | 186 | 16 | 12 | 5 | 2 |
| Raw Whitescale Salmon | 183 | 159 | 11 | 5 | 5 | 3 |
| Stonescale Eel | 87 | 69 | 9 | 2 | 4 | 3 |
| Darkclaw Lobster | 85 | 69 | 5 | 2 | 7 | 2 |

## Consistency check: 40 runs of 100 hours

| | Average | Lowest run |
|---|---|---|
| Legendary per hour | 1.5 | 1.2 |
| Epic per hour | 3.9 | 3.6 |
| Rare per hour | 6.9 | 6.5 |
| Hour reaching 80% of legendaries | 13.4 | worst: 17 |
| Hour reaching 100% of legendaries | 20.4 | worst: 27 |

## Hour by hour (this run)

| Hour | Zone | Catches | Uncommon | Rare | Epic | Legendary |
|---|---|---|---|---|---|---|
| 1 | Eastern Plaguelands | 211 | 14 | 6 | 2 | 1 |
| 2 | Eastern Plaguelands | 207 | 16 | 7 | 6 | 1 |
| 3 | Stranglethorn Vale | 240 | 11 | 7 | 5 | 2 |
| 4 | Eastern Plaguelands | 233 | 24 | 8 | 3 | 1 |
| 5 | Eastern Plaguelands | 181 | 7 | 4 | 3 | 4 |
| 6 | Hillsbrad Foothills | 181 | 5 | 9 | 2 | 1 |
| 7 | Loch Modan | 237 | 14 | 8 | 4 | 3 |
| 8 | Westfall | 215 | 13 | 8 | 6 | 1 |
| 9 | Elwynn Forest | 197 | 5 | 6 | 5 | 1 |
| 10 | Westfall | 233 | 12 | 11 | 2 | 2 |
| 11 | Arathi Highlands | 192 | 9 | 9 | 5 | 1 |
| 12 | Elwynn Forest | 227 | 22 | 6 | 3 | 1 |
| 13 | Eastern Plaguelands | 174 | 12 | 5 | 4 | 1 |
| 14 | Arathi Highlands | 220 | 12 | 9 | 4 | 1 |
| 15 | The Hinterlands | 231 | 19 | 7 | 4 | 1 |
| 16 | Duskwood | 224 | 11 | 4 | 4 | 1 |
| 17 | Western Plaguelands | 229 | 8 | 6 | 4 | 3 |
| 18 | The Hinterlands | 211 | 12 | 8 | 3 | 0 |
| 19 | Eastern Plaguelands | 181 | 17 | 4 | 5 | 2 |
| 20 | Eastern Plaguelands | 190 | 15 | 6 | 3 | 1 |
| 21 | Western Plaguelands | 204 | 16 | 8 | 1 | 2 |
| 22 | Eastern Plaguelands | 179 | 12 | 9 | 4 | 1 |
| 23 | Loch Modan | 196 | 9 | 11 | 3 | 1 |
| 24 | Hillsbrad Foothills | 214 | 11 | 11 | 3 | 1 |
| 25 | Duskwood | 186 | 17 | 5 | 5 | 1 |
| 26 | Duskwood | 211 | 16 | 6 | 5 | 1 |
| 27 | Loch Modan | 199 | 13 | 7 | 7 | 1 |
| 28 | Western Plaguelands | 224 | 9 | 8 | 4 | 1 |
| 29 | Arathi Highlands | 215 | 19 | 10 | 5 | 2 |
| 30 | Silverpine Forest | 206 | 11 | 9 | 3 | 1 |
| 31 | Hillsbrad Foothills | 231 | 13 | 6 | 3 | 1 |
| 32 | Redridge Mountains | 195 | 19 | 6 | 4 | 1 |
| 33 | Silverpine Forest | 239 | 14 | 7 | 4 | 1 |
| 34 | Hillsbrad Foothills | 226 | 12 | 12 | 2 | 1 |
| 35 | Silverpine Forest | 231 | 14 | 6 | 2 | 2 |
| 36 | Dun Morogh | 196 | 14 | 8 | 6 | 1 |
| 37 | Dun Morogh | 226 | 10 | 6 | 4 | 2 |
| 38 | Redridge Mountains | 207 | 10 | 7 | 5 | 1 |
| 39 | Hillsbrad Foothills | 190 | 22 | 6 | 4 | 1 |
| 40 | Westfall | 198 | 10 | 7 | 5 | 2 |
| 41 | Redridge Mountains | 219 | 10 | 5 | 2 | 1 |
| 42 | Arathi Highlands | 209 | 19 | 6 | 7 | 1 |
| 43 | Westfall | 219 | 12 | 6 | 8 | 1 |
| 44 | Duskwood | 208 | 16 | 8 | 2 | 2 |
| 45 | Stranglethorn Vale | 174 | 15 | 5 | 5 | 2 |
| 46 | Arathi Highlands | 216 | 22 | 9 | 2 | 1 |
| 47 | Wetlands | 187 | 15 | 6 | 5 | 1 |
| 48 | Westfall | 190 | 18 | 5 | 9 | 1 |
| 49 | Stranglethorn Vale | 195 | 13 | 3 | 4 | 1 |
| 50 | Hillsbrad Foothills | 204 | 11 | 10 | 3 | 1 |
| 51 | Westfall | 208 | 14 | 10 | 6 | 1 |
| 52 | Westfall | 227 | 20 | 9 | 4 | 4 |
| 53 | Durotar | 197 | 15 | 8 | 5 | 1 |
| 54 | Duskwood | 191 | 12 | 7 | 4 | 2 |
| 55 | Western Plaguelands | 215 | 15 | 8 | 4 | 3 |
| 56 | Elwynn Forest | 233 | 10 | 4 | 4 | 1 |
| 57 | Elwynn Forest | 210 | 12 | 7 | 3 | 1 |
| 58 | Redridge Mountains | 202 | 15 | 5 | 4 | 1 |
| 59 | Duskwood | 172 | 10 | 9 | 7 | 1 |
| 60 | Eastern Plaguelands | 232 | 9 | 5 | 4 | 4 |
| 61 | Hillsbrad Foothills | 190 | 18 | 7 | 2 | 3 |
| 62 | Wetlands | 211 | 11 | 12 | 5 | 0 |
| 63 | Arathi Highlands | 171 | 9 | 7 | 4 | 2 |
| 64 | Durotar | 216 | 20 | 12 | 2 | 3 |
| 65 | Wetlands | 186 | 16 | 6 | 4 | 1 |
| 66 | Stranglethorn Vale | 189 | 22 | 8 | 4 | 1 |
| 67 | Redridge Mountains | 183 | 8 | 10 | 4 | 1 |
| 68 | Westfall | 185 | 14 | 7 | 3 | 1 |
| 69 | Stranglethorn Vale | 203 | 13 | 7 | 5 | 2 |
| 70 | The Hinterlands | 215 | 13 | 9 | 4 | 1 |
| 71 | Stranglethorn Vale | 239 | 9 | 9 | 4 | 2 |
| 72 | Redridge Mountains | 176 | 14 | 4 | 4 | 3 |
| 73 | Hillsbrad Foothills | 183 | 4 | 9 | 2 | 1 |
| 74 | Westfall | 232 | 16 | 3 | 4 | 1 |
| 75 | Silverpine Forest | 176 | 15 | 5 | 1 | 3 |
| 76 | Silverpine Forest | 228 | 15 | 6 | 4 | 3 |
| 77 | Arathi Highlands | 229 | 18 | 6 | 4 | 1 |
| 78 | Durotar | 230 | 17 | 5 | 4 | 1 |
| 79 | The Hinterlands | 201 | 18 | 7 | 3 | 2 |
| 80 | Elwynn Forest | 239 | 10 | 6 | 4 | 1 |
| 81 | Dun Morogh | 176 | 12 | 4 | 5 | 1 |
| 82 | Stranglethorn Vale | 187 | 17 | 8 | 3 | 0 |
| 83 | Westfall | 204 | 13 | 7 | 3 | 5 |
| 84 | Durotar | 206 | 13 | 6 | 8 | 1 |
| 85 | Stranglethorn Vale | 205 | 16 | 4 | 7 | 0 |
| 86 | Wetlands | 183 | 14 | 5 | 6 | 1 |
| 87 | Redridge Mountains | 209 | 11 | 7 | 3 | 1 |
| 88 | Loch Modan | 229 | 17 | 5 | 3 | 1 |
| 89 | Duskwood | 238 | 9 | 8 | 4 | 2 |
| 90 | Western Plaguelands | 202 | 14 | 6 | 5 | 1 |
| 91 | Stranglethorn Vale | 224 | 15 | 4 | 6 | 2 |
| 92 | Hillsbrad Foothills | 200 | 16 | 3 | 4 | 2 |
| 93 | Westfall | 194 | 12 | 6 | 3 | 4 |
| 94 | Hillsbrad Foothills | 218 | 14 | 7 | 3 | 0 |
| 95 | Western Plaguelands | 171 | 17 | 7 | 2 | 3 |
| 96 | Wetlands | 228 | 15 | 8 | 4 | 0 |
| 97 | Durotar | 173 | 13 | 7 | 3 | 1 |
| 98 | Durotar | 228 | 15 | 7 | 5 | 1 |
| 99 | Duskwood | 232 | 10 | 6 | 3 | 1 |
| 100 | Silverpine Forest | 228 | 19 | 7 | 3 | 1 |