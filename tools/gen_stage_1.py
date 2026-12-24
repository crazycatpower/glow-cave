"""Builds levels/stage_1.txt, stage 1 "苔光小徑" (80 x 48 cells, 2 m each).

    python tools/gen_stage_1.py

Rewrites the map, so hand edits to stage_1.txt are lost: edit either this file or
the map, not both. Coordinates are inclusive (column, row).

The stage is one loop. The way out runs along the top and down the right side, the
grotto leads back left along the bottom, and the chest opens the seal S on the
shaft that climbs back to the exit portal X beside the start.

  1 crawl      up a wall, along a ceiling over thorns
  2 tentacle   slick crystal breaks the ceiling route: swing over the pit
  3 enemy      one crawler on a flat floor
  4 elastic    two slick cliffs that can only be launched up
  5 hardened   roll down a ramp and ram the crystal gate
  6 assimilate dissolve the membrane in front of the chest room
"""
from collections import deque
from pathlib import Path

from auto_slopes import candidates

W, H = 80, 48
grid = [list("#" * W) for _ in range(H)]


def room(left, top, right, bottom, tile="."):
    assert 0 < left <= right < W - 1 and 0 < top <= bottom < H - 1
    for row in grid[top:bottom + 1]:
        row[left:right + 1] = [tile] * (right - left + 1)


def put(tile, *points):
    for x, y in points:
        assert grid[y][x] == ".", (tile, x, y, grid[y][x])
        grid[y][x] = tile


# Start room. The seal on its left wall is the far end of the shortcut.
room(8, 19, 21, 23)
room(7, 21, 7, 23, "S")
put("X", (10, 23))
put("P", (14, 23))
put("L", (15, 20))

# 1. Out through a low door, up the right wall and back left along the ceiling.
room(22, 21, 24, 23)
room(25, 12, 27, 23)
room(9, 12, 24, 15)
room(14, 15, 22, 15, "^")
put("o", (18, 12))
put("w", (26, 17))

# Up into the top corridor.
room(9, 9, 11, 11)
room(9, 5, 30, 8)
put("L", (20, 6))
put("f", (14, 6))

# 2. A slick crystal block hangs from the ceiling; past it a low rock roof to grab.
room(24, 2, 29, 4, "=")
room(27, 5, 28, 5, "=")
room(31, 6, 36, 13)
room(31, 13, 36, 13, "^")
put("o", (34, 8))
room(37, 5, 48, 8)
put("B", (41, 8))
put("L", (39, 6))

# Down the shaft, with a nook in its left wall.
room(45, 9, 48, 20)
room(41, 12, 44, 14)
put("o", (42, 14))
put("w", (47, 12))

# 3. The crawler's floor sits one step above the landing.
room(49, 15, 61, 19)
put("e", (56, 19))
put("L", (52, 16))

# 4. Two cliffs of slick crystal under a high roof. The lintel is slick as well, so
# nothing can crawl in along the ceiling.
room(62, 10, 75, 19)
room(58, 9, 61, 14, "=")
room(66, 18, 75, 19, "=")
room(71, 16, 75, 17, "=")
put("o", (73, 13))
put("f", (68, 13))

# 5. Over the top, down the right-hand shaft, then a ramp down to the gate.
room(74, 16, 76, 24)
room(68, 23, 73, 25)
room(60, 25, 70, 28)
room(71, 25, 73, 25)
for x, y in ((73, 25), (72, 26), (71, 27), (70, 28)):
    grid[y][x] = "/"
    for up in range(1, 4):
        if grid[y - up][x] == "#":
            grid[y - up][x] = "."
room(62, 25, 62, 28, "g")

# Grotto: a tall cavern with a pond, a mushroom nook, a secret alcove in the roof, and
# a thorn bed crossed by swinging under a floating rock (lesson 2 again).
room(54, 25, 61, 28)
put("B", (58, 28))
room(34, 27, 53, 40)
room(47, 41, 53, 42, "~")
room(54, 33, 57, 40)
put("m", (55, 40))
put("o", (57, 33))
room(39, 41, 43, 43)
room(39, 43, 43, 43, "^")
room(39, 36, 43, 37, "#")
put("o", (41, 35))
room(37, 23, 41, 26)
put("o", (38, 23))
put("v", (46, 27))
put("w", (50, 31))
put("L", (44, 29))
put("f", (36, 32))

# 6. A glow crystal beside the shadow membrane.
put("c", (35, 40))
room(33, 37, 33, 40, "d")

# Chest room, on a dais the crawler can't step onto.
room(8, 34, 32, 40)
room(8, 40, 17, 40, "#")
put("e", (25, 40))
put("L", (21, 36), (12, 36))
put("f", (12, 37))
put("T", (12, 39))

# Shortcut back up to the start.
room(7, 37, 7, 39)
room(4, 21, 6, 39)
put("o", (4, 30))
put("w", (5, 25))


def above_thorns(x, y):
    """A sloped lip here would roll the elastic slime into the pit."""
    return any("^" in grid[r][x - 1:x + 2] for r in range(y, min(y + 6, H)))


# Soften square corners the same way as the big cave.
sloped = set()
for x, y, ch, _kind in candidates(grid):
    if not above_thorns(x, y) and not any((x + dx, y + dy) in sloped for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
        grid[y][x] = ch
        sloped.add((x, y))


# ---------------------------------------------------------------- checks

def flood(start, walls):
    seen, queue = {start}, deque([start])
    while queue:
        x, y = queue.popleft()
        for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if p not in seen and grid[p[1]][p[0]] not in walls:
                seen.add(p)
                queue.append(p)
    return seen


cells = {(x, y): grid[y][x] for y in range(H) for x in range(W)}
start = next(p for p, k in cells.items() if k == "P")
chest = next(p for p, k in cells.items() if k == "T")
goals = [p for p, k in cells.items() if k in "oBcTXev"]
reach = flood(start, "#=S")
assert all(p in reach for p in goals), [p for p in goals if p not in reach]
# With the seal shut, the gate and the membrane each stand between start and chest.
for barrier in "gd":
    assert chest not in flood(start, "#=S" + barrier), barrier
# With both shut the opened seal is the way home.
assert start in flood(chest, "#=gd")
assert all(k == "#" for (x, y), k in cells.items() if x < 4 or y < 2 or x > W - 4 or y > H - 5)

out = Path(__file__).resolve().parent.parent / "levels" / "stage_1.txt"
out.write_text("\n".join("".join(r) for r in grid) + "\n", encoding="utf-8", newline="\n")
print("%s: %d x %d, %d orbs" % (out.name, W, H, sum(k == "o" for k in cells.values())))
