# Secret of Mana companion: where the numbers come from

All addresses are in bank `$7E` (the pack adds `0x7E0000`). Each hero has a 0x200-byte block at `$E000`,
`$E200` and `$E400`; the graphic byte at +0x180 says who it is (0x80 boy, 0x81 girl, 0x82 sprite), so the
pack doesn't assume an order and skips a block that isn't filled in yet.

| What | Offset in the hero block |
|---|---|
| Level | +0x181 |
| HP, max HP (u16) | +0x182, +0x184 |
| MP, max MP | +0x186, +0x187 |
| Strength, agility, constitution, intelligence, wisdom | +0x188-+0x18C |
| Experience (3 bytes) | +0x18D |
| Hit %, attack, evade %, defense, magic defense | +0x197, +0x198, +0x1A4, +0x1A5, +0x1A8 |
| Weapon levels, two per byte (glove/sword, axe/spear, whip/bow, boomerang/javelin) | +0x1C0-+0x1C3 |
| Magic levels, two per byte (gnome/undine, salamando/sylphid, luna/dryad, shade/wisp) | +0x1C4-+0x1C7 |
| Weapon skill 0-99, glove to javelin | +0x1D0-+0x1D7 |
| Magic skill 0-99, gnome to wisp | +0x1D8-+0x1DF |
| Equipped weapon type (0 glove ... 7 javelin) | +0x1E4 |

Money (3 bytes) is at `$CC6A`.

Not shown yet: the heroes' names (the encoding isn't documented), status effects (the bits aren't
documented), and experience to the next level (that table is in the ROM, which packs can't read).

Sources: [SFC Development Wiki: Seiken Densetsu 2](https://wiki.superfamicom.org/seiken-densetsu-2),
[Data Crystal: Secret of Mana RAM map](https://datacrystal.tcrf.net/wiki/Secret_of_Mana/RAM_map).
