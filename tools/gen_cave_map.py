"""Build Three Tributaries from solid rock. Coordinates are inclusive (column, row).
P spawn, B spring, t inscription, o light, 1/2/3 fireflies, H heart,
R automatic return sluice, | lift, - ferry, m cap, ^ thorns, ~ water.
"""
from pathlib import Path
from auto_slopes import candidates
from spring_routes import verify

grid = [list("#" * 128) for _ in range(68)]


def room(left, top, right, bottom, tile="."):
    assert 0 < left <= right < 127 and 0 < top <= bottom < 67
    for row in grid[top:bottom+1]:
        row[left:right+1] = [tile] * (right-left+1)


def put(tile, *points):
    for x,y in points:
        assert grid[y][x] == ".", (tile, x,y,grid[y][x])
        grid[y][x] = tile


# The spring sits above the heart. Side drains meet the central shaft.
room(52,32,76,38)
room(57,29,69,35)
room(61,28,68,30)
room(55,37,57,46)
room(71,37,73,46)
room(54,43,74,46)
room(62,44,66,57)
room(59,49,64,52)
room(65,53,69,56)
room(51,57,77,62)
room(55,55,60,59)
room(68,55,73,59)
room(52,63,54,64,"~")
room(74,63,76,64,"~")
put("P",(64,38))
put("B",(60,38),(56,62))
put("H",(64,62))
put("t",(68,38),(60,46),(59,62),(72,62))
put("L",(64,32),(64,48),(64,57))
put("o",(56,41),(72,41),(60,51),(68,54),(52,60),(76,60))
put("m",(66,62))
put("c",(61,52))

# North: a lift in a split belfry. The side chapel rewards leaving
# the lift halfway. The bell keeper opens a straight descent in the east.
room(51,24,56,34)
room(48,19,57,25)
room(52,11,55,23)
room(43,16,51,20)
room(39,13,45,20)
room(41,11,44,14)
room(47,7,55,13)
room(54,4,69,10)
room(61,8,80,12)
room(68,6,78,10)
room(73,11,77,29)
room(67,26,75,29)
room(71,26,71,29,"R")
room(76,18,82,21)
put("|",(53,26))
put("m",(49,25),(49,13))
put("3",(70,12))
put("B",(58,10))
put("t",(56,10),(41,20),(78,12))
put("L",(53,14),(69,8),(75,24))
put("o",(51,28),(49,21),(40,16),(43,12),(49,9),(59,6),(65,10),(76,8),(81,20),(74,26))
put("k",(54,16))
put("f",(63,7))

# West: dry bank, ferry crossing, then a dive down the old spillway.
# The low canal is a safe continuous route back, with a flooded alcove.
room(40,34,53,38)
room(35,30,43,36)
room(19,26,36,34)
room(23,24,31,31)
room(24,35,32,36,"~")
room(10,29,22,33)
room(6,30,15,45)
room(3,35,9,42)
room(9,43,53,46)
room(53,43,53,46,"R")
room(15,40,21,45)
room(25,41,32,44)
room(34,45,38,51)
room(25,49,37,53)
room(26,54,30,55,"~")
room(43,41,49,44)
room(23,46,30,46,"#")
room(25,45,28,45,"#")
room(41,46,44,46,"#")
put("-",(28,33))
put("2",(11,46))
put("B",(18,46))
put("t",(44,38),(8,45),(32,53))
put("L",(28,28),(11,38),(36,48))
put("m",(21,34),(36,53),(39,36))
put("o",(39,33),(31,27),(25,31),(17,32),(7,32),(4,40),(20,42),(28,51),(35,47),(46,43))

# East: two mushroom vaults. The first is safe. In the second the
# player can cling under the arch or bounce over the thorn bed.
room(75,34,89,38)
room(82,29,89,37)
room(90,30,92,34)
room(87,25,96,31)
room(93,22,104,28)
room(100,24,113,29)
room(106,21,117,28)
room(113,25,121,35)
room(109,31,123,39)
room(114,38,119,45)
room(75,43,117,46)
room(75,43,75,46,"R")
room(87,41,95,44)
room(98,45,103,52)
room(96,50,111,54)
room(106,48,113,53)
room(99,29,103,30)
room(99,30,103,30,"^")
room(104,29,107,29,"#")
room(85,46,92,46,"#")
room(87,45,90,45,"#")
room(107,46,111,46,"#")
put("m",(88,38),(91,34),(94,31),(97,28),(110,29),(100,54))
put("1",(112,39))
put("B",(121,39))
put("t",(80,38),(110,39),(108,54))
put("L",(91,27),(115,35),(100,49))
put("o",(84,32),(88,27),(96,24),(102,27),(109,23),(120,33),(113,44),(111,50),(99,52),(89,43))
put("f",(106,26))

# Optional caches off the two return channels.
room(31,49,31,53,"d")
room(105,50,105,54,"g")

# Keep neighbouring corners from cutting the same seam.
changed = set()
for x,y,tile,_ in candidates(grid):
    if any((x+i,y+j) in changed for i in (-1,0,1) for j in (-1,0,1)):
        continue
    if any("R" in row[x-1:x+2] for row in grid[y-1:y+2]):
        continue
    grid[y][x] = tile
    changed.add((x,y))
verify(grid)
path = Path(__file__).resolve().parents[1] / "levels/cave_map.txt"
path.write_text("".join("".join(row)+"\n" for row in grid),encoding="utf-8",newline="\n")
