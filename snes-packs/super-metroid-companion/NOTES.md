# Super Metroid companion: where the numbers come from

All addresses are in bank `$7E` (the pack adds `0x7E0000`).

| What | Address | Source |
|---|---|---|
| Game state (8 = playing) | `$0998` | LiveSplit autosplitter |
| Area (0 Crateria ... 6 Ceres) | `$079F` | autosplitter |
| Room (room header pointer) | `$079B` | autosplitter; names from its `roomIDEnum` (`rooms.lua`) |
| Items equipped / collected | `$09A2` / `$09A4` | Data Crystal RAM map; bits from the autosplitter |
| Beams equipped / collected | `$09A6` / `$09A8` | same |
| Energy, max | `$09C2`, `$09C4` | Data Crystal; max confirmed by the autosplitter |
| Missiles, supers, power bombs (current, max) | `$09C6`-`$09D0` | same |
| Reserve max, reserve | `$09D4`, `$09D6` | same |
| Game time (frames, seconds, minutes, hours) | `$09DA`-`$09E0` | autosplitter |
| Boss flags, one byte per area | `$D828`+area | autosplitter `bossFlagEnum` |

The item percentage is worked out the way the game counts it: energy tanks, reserve tanks, missile,
super and power bomb packs (5 each), plus every item and beam collected: 100 in all.

Sources: [Data Crystal: Super Metroid](https://datacrystal.tcrf.net/wiki/Super_Metroid),
[LiveSplit.SuperMetroid.asl](https://github.com/UNHchabo/AutoSplitters/blob/master/SuperMetroid/LiveSplit.SuperMetroid.asl).
