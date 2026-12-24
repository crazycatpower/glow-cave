"""Builds levels/stage_2.txt ... stage_8.txt (stage 1 has its own gen_stage_1.py).

    python tools/gen_stages.py [numbers...] [--show]

Rewrites the maps, so hand edits to them are lost: edit either this file or the map,
not both. Every stage is a loop: a way out that needs its own trick, a treasure or a
boss at the far end, and a sealed shortcut S that opens from there back to the exit X.
"""
import sys

from stage_kit import Stage


def stage_2():
    """沉沒水廊: slick crystal pillars standing in drowned halls. Only launches cross.
    Out along the top, down a well, up a crystal stair, home along the low gallery."""
    s = Stage(2, 84, 44)
    # Start room and the first hall: three pillars, each a cell higher than the last.
    s.room(8, 9, 20, 13)
    s.room(7, 11, 7, 13, "S")
    s.room(21, 5, 50, 13)
    s.room(21, 4, 50, 4, "=")
    s.room(23, 14, 43, 16)
    for left, top in ((26, 14), (32, 13), (38, 12)):
        s.room(left, top, left + 2, 17, "=")
    for left in (23, 29, 35, 41):
        s.room(left, 15, left + 2, 15, "~")
        s.room(left, 16, left + 2, 16, "^")
    s.room(44, 12, 50, 13, "#")
    s.put("X", (10, 13))
    s.put("P", (14, 13))
    s.put("L", (16, 10), (47, 6))
    s.put("o", (30, 10), (41, 9))
    s.put("w", (24, 8), (36, 7))
    s.put("B", (47, 11))
    # The well: rock on the left, slick on the right, a nook half-way down.
    s.room(51, 5, 54, 29)
    s.room(55, 4, 55, 24, "=")
    s.room(48, 17, 50, 19)
    s.put("o", (48, 18))
    s.put("v", (53, 5))
    # The stair: two crystal blocks and a ledge, each two cells up, thorns between them.
    s.room(55, 19, 78, 29)
    s.room(55, 18, 74, 18, "=")
    s.room(60, 28, 63, 29, "=")
    s.room(67, 26, 70, 29, "=")
    s.room(74, 24, 78, 29, "#")
    s.room(74, 25, 74, 29, "=")
    s.room(64, 29, 66, 29, "^")
    s.room(71, 29, 73, 29, "^")
    s.put("o", (72, 21))
    s.put("L", (57, 21), (76, 20))
    s.put("f", (65, 22))
    # Down the right side into the gallery.
    s.room(77, 20, 79, 37)
    s.put("w", (78, 28))
    # The gallery home: a crawler, two thorn pits under a low slick roof, a pond between.
    s.room(33, 34, 76, 37)
    s.put("e", (66, 37))
    s.put("L", (70, 35), (46, 35))
    s.put("B", (59, 37))
    s.room(52, 38, 55, 39)
    s.room(52, 39, 55, 39, "^")
    s.room(50, 33, 57, 33, "=")
    s.room(43, 38, 47, 39, "~")
    s.put("o", (45, 34))
    s.room(36, 38, 39, 39)
    s.room(36, 39, 39, 39, "^")
    s.room(34, 33, 41, 33, "=")
    s.put("v", (49, 34))
    s.put("o", (37, 35))
    # Chest room and the shaft home.
    s.room(9, 32, 32, 37)
    s.room(9, 37, 17, 37, "#")
    s.put("e", (25, 37))
    s.put("L", (21, 34), (12, 33))
    s.put("f", (13, 34))
    s.put("o", (28, 33))
    s.put("T", (12, 36))
    s.room(7, 34, 8, 36)
    s.room(4, 11, 6, 36)
    s.put("o", (4, 22))
    s.put("w", (5, 16))
    s.soften()
    s.write()
    return s


def stage_3():
    """琉璃迷宮: crystal bridges that shatter underfoot and gates that only stone breaks.
    Along the glass hall, through its floor into the amber wells, and home underneath."""
    s = Stage(3, 82, 52)
    s.room(8, 8, 20, 12)
    s.room(7, 10, 7, 12, "S")
    s.put("X", (10, 12))
    s.put("P", (14, 12))
    s.put("L", (16, 9))
    # The glass hall. First short bridges between stones; crawling is quick enough.
    s.room(21, 5, 41, 12)
    s.room(21, 4, 45, 4, "=")
    s.room(23, 13, 31, 16)
    s.room(23, 16, 31, 16, "^")
    for c in range(23, 32, 2):
        s.room(c, 13, c, 13, "_")
    for c in range(24, 32, 2):
        s.room(c, 13, c, 14, "#")
    s.put("o", (27, 10))
    s.put("w", (25, 7))
    # Then a run-up ramp and a bridge too long to crawl: roll over it as rubber.
    s.room(33, 10, 36, 12, "#")
    s.ramp(37, 10, 3, "right")
    s.room(42, 5, 58, 12)
    s.room(42, 13, 44, 16)
    s.room(42, 16, 44, 16, "^")
    s.room(42, 13, 44, 13, "_")
    s.put("o", (43, 10))
    s.put("L", (49, 7))
    # The gate chamber: its floor is the third bridge, the lid of a well.
    s.put("B", (48, 12))
    s.room(54, 5, 58, 9, "#")
    s.room(54, 10, 54, 12, "g")
    s.room(57, 13, 58, 25)
    s.room(57, 13, 58, 13, "_")
    s.room(59, 10, 62, 12)
    s.put("o", (62, 12))
    # Amber wells: a tall cavern. Right a nook, left a ramp to the second gate.
    s.room(50, 24, 74, 33)
    s.room(66, 30, 74, 33, "#")
    s.put("e", (62, 33))
    s.put("L", (62, 26), (70, 26))
    s.put("o", (73, 29))
    s.put("f", (56, 28))
    s.put("v", (66, 24))
    s.room(50, 30, 53, 33, "#")
    s.room(43, 26, 49, 29)
    s.room(43, 30, 48, 32)
    s.ramp(49, 30, 3, "left")
    s.room(43, 26, 43, 32, "g")
    s.room(36, 27, 42, 32)
    s.put("B", (39, 32))
    # Two slick towers of glass: bridge to bridge, over thorns, under a slick roof.
    s.room(15, 25, 35, 32)
    s.room(15, 24, 35, 24, "=")
    s.room(18, 33, 35, 36)
    s.room(18, 36, 35, 36, "^")
    s.room(32, 33, 34, 33, "_")
    s.room(28, 33, 30, 36, "=")
    s.room(24, 32, 26, 32, "_")
    s.room(20, 32, 22, 36, "=")
    s.put("o", (30, 30))
    s.put("w", (23, 28))
    s.put("L", (16, 27))
    # Down again through a lid, to the last ramp and gate, and the treasure.
    s.room(13, 26, 14, 41)
    s.room(13, 33, 14, 33, "_")
    s.room(13, 39, 34, 44)
    s.room(30, 38, 34, 44)
    s.put("e", (24, 44))
    s.put("L", (20, 41), (32, 40))
    s.put("o", (33, 39))
    s.put("c", (33, 44))
    s.room(8, 39, 12, 44)
    s.room(12, 39, 12, 44, "g")
    s.room(8, 44, 11, 44, "#")
    s.put("T", (9, 43))
    s.put("f", (9, 40))
    s.room(7, 41, 7, 43)
    s.room(4, 10, 6, 43)
    s.put("o", (4, 26), (22, 28))
    s.put("w", (5, 18))
    s.soften()
    s.write("g_")
    return s


def stage_4():
    """折返冰晶塔: back and forth up a tower, one trick a floor, the husk at the top.
    Its seal lets the slime fall the whole way back down to the start."""
    s = Stage(4, 56, 78)
    # Floor 1: walk right past a crawler.
    s.room(8, 68, 49, 73)
    s.room(7, 71, 7, 73, "S")
    s.put("X", (10, 73))
    s.put("P", (14, 73))
    s.put("e", (30, 73))
    s.put("L", (17, 69), (35, 69))
    s.put("o", (24, 68))
    # Up a slick shaft from anchor crystal to anchor crystal.
    s.room(43, 53, 49, 67)
    s.room(42, 59, 42, 70, "=")
    s.room(50, 53, 50, 73, "=")
    s.put("k", (45, 71), (47, 69), (45, 67), (47, 65), (45, 63), (47, 61), (45, 59))
    s.put("o", (46, 64))
    # Floor 2: left, swinging from stone to stone under a slick roof.
    s.room(10, 51, 49, 58)
    s.room(12, 50, 47, 50, "=")
    s.room(16, 59, 35, 61)
    s.room(16, 61, 35, 61, "^")
    for left in (31, 25, 19, 13):
        s.room(left, 51, left + 2, 55, "#")
    s.put("B", (40, 58))
    s.put("o", (28, 57))
    s.put("L", (45, 52))
    s.put("w", (21, 57))
    # Climb the left wall with a bat above.
    s.room(9, 40, 13, 58)
    s.put("v", (12, 40))
    # Floor 3: a ferry over the gap, then a mushroom under a slick cliff.
    s.room(14, 41, 49, 47)
    s.room(16, 40, 46, 40, "=")
    s.room(18, 48, 29, 50)
    s.room(18, 50, 29, 50, "^")
    s.put("-", (24, 48))
    s.put("o", (19, 45))
    s.put("L", (33, 42))
    s.put("e", (35, 47))
    s.put("m", (42, 47))
    s.room(44, 44, 49, 47, "=")
    s.room(45, 32, 49, 43)
    s.put("f", (47, 40))
    # Floor 4: left again, a ramp and a ram gate, and a lit alcove.
    s.room(24, 30, 49, 33)
    s.room(24, 34, 41, 36)
    s.ramp(43, 34, 3, "left")
    s.room(34, 30, 34, 36, "g")
    s.put("L", (47, 33), (27, 31))
    s.put("o", (48, 31))
    s.room(14, 30, 23, 36)
    s.put("c", (20, 36))
    # Floor 5: right, over glass bridges.
    s.room(14, 18, 17, 29)
    s.room(14, 18, 49, 22)
    s.room(19, 17, 44, 17, "=")
    s.room(22, 23, 34, 25)
    s.room(22, 25, 34, 25, "^")
    for left in (22, 27, 32):
        s.room(left, 23, left + 2, 23, "_")
    s.room(25, 23, 26, 25, "=")
    s.room(30, 23, 31, 25, "=")
    s.put("o", (28, 20))
    s.put("L", (38, 19))
    # The summit: up on the right, then the arena between its two gates.
    s.room(40, 10, 49, 14)
    s.room(46, 10, 49, 22)
    s.put("B", (43, 14))
    s.room(20, 10, 39, 14)
    s.room(20, 10, 20, 14, "G")
    s.room(39, 10, 39, 14, "G")
    s.put("Z", (26, 14))
    s.put("L", (24, 11), (35, 11))
    s.put("f", (30, 11))
    # Behind it the long way down, all the height of the tower at once.
    s.room(8, 11, 19, 14)
    s.room(4, 11, 6, 73)
    s.room(7, 11, 7, 14)
    s.put("o", (11, 11), (5, 44))
    s.put("w", (5, 30), (5, 58))
    s.soften()
    s.write("gG", orbs=8)


def stage_5():
    """孢子長廊: mushrooms throw the slime over a sea of thorns and up into the canopy;
    the way home hangs from the ceiling of the thorn tunnel below."""
    s = Stage(5, 92, 46)
    s.room(8, 14, 23, 18)
    s.room(7, 16, 7, 18, "S")
    s.put("X", (10, 18))
    s.put("P", (13, 18))
    s.put("L", (17, 15))
    # A cliff four cells high with a cap at its foot.
    s.room(20, 8, 30, 14)
    s.room(24, 15, 30, 18, "=")
    s.put("m", (22, 18))
    s.put("o", (22, 10))
    # The sea of thorns: four caps on stalks, each a bounce apart.
    s.room(31, 7, 45, 14)
    s.room(24, 6, 47, 6, "=")
    s.room(31, 15, 43, 19)
    s.room(31, 19, 43, 19, "^")
    for c in (32, 35, 38, 41):
        s.room(c, 17, c, 19, "=")
        s.put("m", (c, 16))
    s.put("o", (37, 12), (40, 12))
    s.put("w", (34, 9), (43, 8))
    # The far bank, then terraces down through the great hall.
    s.room(44, 9, 58, 14)
    s.put("B", (48, 14))
    s.put("L", (50, 10))
    s.room(56, 6, 84, 14)
    s.room(63, 15, 84, 20)
    s.room(71, 21, 84, 26)
    s.room(79, 27, 84, 38)
    s.put("e", (54, 14), (75, 26))
    s.put("m", (68, 20))
    s.put("o", (68, 16))
    s.put("v", (72, 6))
    s.put("f", (66, 14), (80, 22))
    s.put("w", (77, 12), (82, 30))
    s.put("L", (61, 7), (79, 7))
    # Thorn tunnel: only its ceiling is safe, and bats sleep on it.
    s.room(34, 34, 78, 38)
    s.room(56, 39, 73, 40)
    s.room(56, 40, 73, 40, "^")
    s.put("v", (66, 34), (59, 34))
    s.put("o", (62, 36))
    s.put("B", (52, 38))
    s.put("L", (76, 35), (51, 35))
    s.room(40, 39, 47, 40)
    s.room(40, 40, 47, 40, "^")
    s.room(38, 33, 49, 33, "=")
    s.room(44, 39, 44, 40, "=")
    s.put("m", (44, 38))
    s.put("o", (44, 35))
    # The bud behind a membrane.
    s.put("c", (36, 38))
    s.room(33, 33, 33, 38, "d")
    s.room(8, 32, 32, 38)
    s.room(8, 38, 15, 38, "#")
    s.put("e", (25, 38))
    s.put("L", (20, 33), (13, 33))
    s.put("f", (12, 34))
    s.put("o", (29, 32))
    s.put("T", (12, 37))
    s.room(7, 35, 7, 37)
    s.room(4, 16, 6, 37)
    s.put("o", (4, 27))
    s.put("w", (5, 21))
    s.soften()
    s.write("d")
    return s


def stage_6():
    """巨菇豎井: down a slick shaft from crystal to crystal between shelves of thorns, over
    the river on hanging ferries, and back up to the bud on a lift."""
    s = Stage(6, 66, 68)
    s.room(8, 6, 21, 10)
    s.room(7, 8, 7, 10, "S")
    s.put("X", (10, 10))
    s.put("P", (14, 10))
    s.put("L", (17, 7))
    # The shaft.
    s.room(22, 4, 33, 33)
    s.room(21, 11, 21, 33, "=")
    s.room(34, 4, 34, 33, "=")
    s.room(22, 3, 33, 3, "=")
    s.room(22, 11, 27, 11, "=")
    s.room(25, 10, 27, 10, "^")
    for top, left, right in ((21, 28, 33), (29, 22, 27)):
        s.room(left, top + 1, right, top + 1, "=")
        s.room(left, top, right, top, "^")
    s.put("k", (33, 14), (23, 18), (23, 24), (33, 28))
    s.put("o", (26, 8), (29, 14), (23, 21))
    s.put("w", (27, 18), (29, 26))
    # The river: two ferries hung from roots, an island between them.
    s.room(22, 34, 60, 41)
    s.room(28, 33, 52, 33, "=")
    s.room(28, 42, 37, 44)
    s.room(41, 42, 50, 44)
    for left in (28, 41):
        s.room(left, 43, left + 9, 43, "~")
        s.room(left, 44, left + 9, 44, "^")
        s.put("-", (left + 5, 42))
    s.put("o", (38, 38))
    s.put("v", (46, 34))
    s.put("f", (39, 37))
    s.put("B", (54, 41))
    s.put("L", (24, 35), (56, 35))
    # Down to the lowest hall: a gate to ram, then caps over the thorns.
    s.room(58, 42, 61, 56)
    s.room(14, 49, 61, 56)
    s.put("e", (50, 56))
    s.put("L", (54, 50), (21, 50))
    s.room(48, 49, 48, 56, "g")
    s.room(29, 57, 41, 61)
    s.room(29, 61, 41, 61, "^")
    s.room(24, 48, 45, 48, "=")
    s.room(42, 57, 42, 61, "=")
    for c in (40, 37, 34, 31):
        s.room(c, 59, c, 61, "=")
        s.put("m", (c, 58))
    s.put("o", (35, 54), (60, 47))
    s.put("w", (37, 53))
    s.put("c", (24, 56))
    # The lift.
    s.room(9, 27, 11, 58)
    s.room(12, 53, 13, 56)
    s.room(8, 34, 8, 58, "=")
    s.room(12, 34, 12, 52, "=")
    s.room(7, 27, 19, 32)
    for r in range(32, 57):
        s.put("|", (10, r))
    s.put("o", (10, 28))
    s.put("T", (17, 32))
    s.put("L", (14, 28))
    s.put("f", (15, 29))
    s.room(4, 8, 6, 32)
    s.put("o", (4, 19))
    s.put("w", (5, 14))
    s.soften()
    s.write("g", orbs=8)
    return s


def stage_7():
    """幽暗深淵: the membranes only give way to a slime carrying light, and the light runs
    out. Every hall is a run from a crystal, or a swallowed shade, to the next membrane."""
    s = Stage(7, 80, 54)
    s.room(8, 11, 24, 15)
    s.room(7, 13, 7, 15, "S")
    s.put("X", (10, 15))
    s.put("P", (14, 15))
    s.put("c", (19, 15))
    s.put("w", (12, 12))
    s.room(25, 11, 25, 15, "d")
    # Second run: from the crystal over a gap, up and along.
    s.room(26, 9, 45, 17)
    s.put("c", (28, 17))
    s.room(33, 18, 38, 20)
    s.room(33, 20, 38, 20, "^")
    s.room(35, 9, 37, 14, "#")
    s.room(41, 14, 45, 17, "#")
    s.put("o", (31, 10))
    s.put("f", (30, 13))
    s.room(46, 9, 46, 13, "d")
    # Third run: the crystal is at the top of the shaft, the membrane at its foot.
    s.room(47, 6, 70, 13)
    s.put("B", (50, 13))
    s.put("o", (64, 7))
    s.put("c", (68, 13))
    s.put("e", (59, 13))
    s.room(71, 9, 74, 36)
    s.room(66, 20, 70, 22)
    s.put("o", (66, 22))
    s.put("w", (73, 18))
    s.room(70, 31, 70, 36, "d")
    # The abyss: a long hall of shades. Swallow one for its light.
    s.room(47, 27, 69, 36)
    s.put("c", (67, 36))
    s.room(57, 37, 62, 39)
    s.room(57, 39, 62, 39, "^")
    s.room(58, 27, 60, 33, "#")
    s.put("o", (59, 34))
    s.put("v", (54, 27))
    s.put("f", (64, 30))
    s.room(46, 31, 46, 36, "d")
    s.room(30, 29, 45, 42)
    s.room(38, 37, 45, 42, "#")
    s.put("B", (42, 36))
    s.put("o", (31, 30), (50, 28))
    s.put("c", (39, 36))
    s.put("e", (34, 42))
    s.put("w", (40, 31))
    s.room(29, 38, 29, 42, "d")
    # The treasure.
    s.room(8, 36, 28, 42)
    s.room(8, 42, 14, 42, "#")
    s.put("v", (22, 36))
    s.put("f", (13, 38))
    s.put("o", (18, 39))
    s.put("T", (11, 41))
    s.room(7, 39, 7, 41)
    s.room(4, 13, 6, 41)
    s.put("o", (4, 27))
    s.put("w", (5, 20))
    s.soften()
    s.write("d")
    return s


def stage_8():
    """虛空聖堂: every trick once more on the way down, then the mother of shadows before
    the Leyline Heart."""
    s = Stage(8, 88, 56)
    s.room(8, 11, 20, 15)
    s.room(7, 13, 7, 15, "S")
    s.put("X", (10, 15))
    s.put("P", (14, 15))
    s.put("L", (12, 12))
    # Elastic: from crystal to crystal across the void.
    s.room(21, 6, 48, 15)
    s.room(21, 5, 48, 5, "=")
    s.room(22, 16, 43, 18)
    s.room(22, 18, 43, 18, "^")
    s.put("k", (24, 13), (29, 13), (34, 13), (39, 13))
    s.put("o", (32, 11), (42, 11))
    s.put("w", (29, 9))
    # Hardened: a ramp and a gate.
    s.room(44, 13, 48, 15, "#")
    s.room(49, 9, 70, 15)
    s.ramp(49, 13, 3, "right")
    s.room(56, 9, 56, 15, "g")
    s.put("B", (60, 15))
    s.put("L", (52, 10), (64, 10))
    # A cap up to a high shelf, with a light on it, and the drop beyond.
    s.put("m", (66, 15))
    s.room(63, 5, 82, 10)
    s.room(68, 11, 74, 15, "=")
    s.room(66, 4, 76, 4, "=")
    s.put("o", (66, 7))
    s.put("f", (72, 8))
    s.room(75, 9, 82, 32)
    s.room(75, 11, 78, 26, "#")
    s.put("v", (81, 5))
    s.put("o", (82, 21))
    # Assimilate: light, then the membrane.
    s.room(62, 27, 82, 32)
    s.put("c", (78, 32))
    s.put("e", (72, 32))
    s.put("o", (70, 28))
    s.room(65, 27, 65, 32, "d")
    s.put("B", (62, 32))
    # The sanctum.
    s.room(53, 28, 61, 32)
    s.room(53, 28, 58, 41)
    s.room(50, 34, 57, 41)
    s.room(26, 37, 49, 41)
    s.room(26, 37, 26, 41, "G")
    s.room(49, 37, 49, 41, "G")
    s.put("Z", (34, 41))
    s.put("H", (38, 41))
    s.put("c", (29, 41), (47, 41))
    s.put("B", (53, 41))
    s.put("L", (31, 38), (44, 38))
    s.put("w", (55, 36))
    s.put("o", (56, 30))
    # Home past the quiet side of the sanctum.
    s.room(8, 36, 25, 41)
    s.put("o", (18, 37))
    s.put("L", (14, 37))
    s.put("f", (20, 39))
    s.room(4, 13, 6, 41)
    s.room(7, 38, 7, 41)
    s.put("o", (4, 26))
    s.soften()
    s.write("gdG")
    return s


STAGES = {2: stage_2, 3: stage_3, 4: stage_4, 5: stage_5, 6: stage_6, 7: stage_7, 8: stage_8}

if __name__ == "__main__":
    wanted = [int(a) for a in sys.argv[1:] if a.isdigit()] or list(STAGES)
    for n in wanted:
        STAGES[n]()
