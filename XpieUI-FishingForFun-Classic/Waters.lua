-- Fishing areas of the Classic pack's zones, for the Atlas (docs/Atlas-Tab-Handoff.md §3.1).
-- Hand-kept: Jeremy reviews each zone in game, and only reviewed zones go in. A zone not listed shows
-- "Fishing areas not mapped yet". Placed with the dev helper: /fff atlas mark, then /fff atlas export.
--   [zoneMapID] = {
--     { area = AreaTableID, x = 0-1, y = 0-1, r = 0-1 },        -- named by the game (C_Map.GetAreaInfo)
--     { name = "Our name", x = 0-1, y = 0-1, r = 0-1 },         -- a water with no subzone of its own (via L)
--   }
-- x, y: the pin on the zone map; r: how near (in map widths) a catch counts as fishing there.
-- Names in comments are enUS, for review only.
local _, ns = ...

ns.waters = {
}
