"""Reachability contracts for the three independent tributaries."""
from collections import deque


def verify(grid):
    def cells(tile):
        return {(x,y) for y,row in enumerate(grid) for x,ch in enumerate(row) if ch in tile}

    def distances(start, opened=None, basic=False):
        todo = deque([start])
        steps = {start:0}
        while todo:
            x,y = p = todo.popleft()
            for q in [(x+1,y),(x-1,y),(x,y+1),(x,y-1)]:
                a,b = q
                ch = grid[b][a]
                if (basic and ch in "gd") or q in steps or ch in "#=/\\^~" or (ch == "R" and a != opened):
                    continue
                steps[q] = steps[p]+1
                todo.append(q)
        return steps

    start, = cells("P")
    assert len(cells("o")) == 36 and len(cells("t")) == 13
    basic = distances(start, basic=True)
    assert cells("BH123") <= basic.keys()
    assert len(cells("o") & basic.keys()) == 34
    closed = distances(start)
    assert not cells("oBH123t") - closed.keys(), cells("oBH123t") - closed.keys()
    for tile,column in [("1",75),("2",53),("3",71)]:
        shrine, = cells(tile)
        new = distances(shrine,column)[start]
        print(tile, "out",closed[shrine],"return",new)
        assert new < closed[shrine]
    for x,y in cells("tB123HPm"):
        assert grid[y+1][x] == "#", (x,y,grid[y][x],"needs solid landing")

