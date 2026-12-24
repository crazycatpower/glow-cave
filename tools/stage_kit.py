"""Shared pieces of the stage map generators (tools/gen_stages.py).

A stage is carved out of solid rock with inclusive (column, row) coordinates, then its
corners are softened and its connections checked before it is written.
Legend:  # rock   = slick crystal   . air   / \\ ramps   ^ thorns   ~ water   _ crystal bridge
  P start   X exit   S sealed shortcut   T chest   Z boss   G arena gate   B spring
  o light orb   g ram gate   d shadow membrane   c glow crystal   k anchor crystal
  m mushroom   - ferry   | lift   e crawler   v bat   w wisp   f fireflies   L lantern
"""
import sys
from collections import deque
from pathlib import Path

from auto_slopes import candidates

SHOW = "--show" in sys.argv
LEVELS = Path(__file__).resolve().parent.parent / "levels"


class Stage:
    def __init__(self, number, width, height):
        self.n, self.w, self.h = number, width, height
        self.grid = [list("#" * width) for _ in range(height)]

    def room(self, left, top, right, bottom, tile="."):
        assert 0 < left <= right < self.w - 1 and 0 < top <= bottom < self.h - 1, (left, top, right, bottom)
        for row in self.grid[top:bottom + 1]:
            row[left:right + 1] = [tile] * (right - left + 1)

    def put(self, tile, *points):
        for x, y in points:
            assert self.grid[y][x] == ".", (self.n, tile, x, y, self.grid[y][x])
            self.grid[y][x] = tile

    def ramp(self, x, y, length, falls):
        """`length` slope cells going down toward `falls` ("right" or "left") from the
        air cell (x, y), with rock under them and headroom above."""
        s = 1 if falls == "right" else -1
        for i in range(length):
            cx, cy = x + s * i, y + i
            self.grid[cy][cx] = "\\" if s == 1 else "/"
            for up in range(1, 4):
                if self.grid[cy - up][cx] in "#":
                    self.grid[cy - up][cx] = "."

    def soften(self, keep=()):
        """Rounds square corners the way the big cave does, except over thorns (a sloped
        lip would roll the slime in) and within the `keep` rectangles."""
        done = set()
        for x, y, ch, _kind in candidates(self.grid):
            if any(a <= x <= c and b <= y <= d for a, b, c, d in keep):
                continue
            if any("^" in self.grid[r][max(0, x - 2):x + 3] for r in range(y, min(y + 9, self.h))):
                continue
            if any((x + dx, y + dy) in done for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                continue
            self.grid[y][x] = ch
            done.add((x, y))

    def flood(self, start, walls):
        seen, queue = {start}, deque([start])
        while queue:
            x, y = queue.popleft()
            for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if p not in seen and self.grid[p[1]][p[0]] not in walls:
                    seen.add(p)
                    queue.append(p)
        return seen

    def find(self, tiles):
        return [(x, y) for y in range(self.h) for x in range(self.w) if self.grid[y][x] in tiles]

    def write(self, on_the_way="", orbs=8):
        """Checks the loop and writes the map. Each barrier kind in `on_the_way` must
        stand between the start and the goal while the seal is shut."""
        if SHOW:
            self.show()
        start, goal = self.find("P")[0], self.find("TZ")[0]
        reach = self.flood(start, "#=S")
        lost = [p for p in self.find("oBcTZXevkm") if p not in reach]
        assert not lost, (self.n, "cut off", lost)
        for barrier in on_the_way:
            assert goal not in self.flood(start, "#=S" + barrier), (self.n, "way round", barrier)
        home = self.flood(goal, "#=gd")
        assert start in home, (self.n, "no way home")
        assert len(self.find("o")) == orbs, (self.n, "orbs", len(self.find("o")))
        assert self.find("S") and self.find("X")
        edge = [(x, y) for x, y in self.find("".join(set("".join(map("".join, self.grid))) - {"#"}))
                if x < 4 or y < 2 or x > self.w - 4 or y > self.h - 4]
        assert not edge, (self.n, "too near the edge", edge[:4])
        path = LEVELS / ("stage_%d.txt" % self.n)
        path.write_text("\n".join("".join(r) for r in self.grid) + "\n", encoding="utf-8", newline="\n")
        print("%s: %d x %d" % (path.name, self.w, self.h))

    def show(self):
        print("    " + "".join(str(i // 10 % 10) for i in range(self.w)))
        print("    " + "".join(str(i % 10) for i in range(self.w)))
        for i, row in enumerate(self.grid):
            print("%3d %s" % (i, "".join(row)))
