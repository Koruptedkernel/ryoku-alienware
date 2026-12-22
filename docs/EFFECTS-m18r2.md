# Keyboard firmware effects on the Alienware m18 R2

`alienwarectl kbd effect <name> <tempo> [c1 [c2]]` (patch in `nixos/patches/kbd-effect.patch`),
AlienFX APIv5 effect frame from T-Troll/alien-tools. Tested 2026-12-21 on an m18 R2
(Darfon 0d62:aab1), watched on the machine:

| Effect | Type | Result | Notes |
|---|---|---|---|
| breathing | 2 | works | tempo 10 ≈ 5 s/cycle with smooth fades; 128 ≈ 3 s, 255 ≈ 2 s, abrupt |
| wave | 3 | works | a curved band moving right to left |
| dual-wave | 4 | **freezes** | animation stops mid-keyboard (cyan + magenta, tempo 64) |
| pulse | 8 | works | hard flash; tempo 64 several per second, 5 ≈ once a second |
| mixed-pulse | 9 | works | alternates the two colours (tempo 5) |
| night-rider | 10 | works | a sweeping band, a bit blocky |
| laser | 11 | **freezes** | (cyan, tempo 64) |

Tempo: higher is faster. Recovery from a frozen effect: `kbd effect none 0`, then repaint
(`kbd set-all` / `set-map`); typing keeps working throughout. Untested: other tempos or
colour counts for dual-wave and laser, and types 5-7 (marked "off?" upstream).
