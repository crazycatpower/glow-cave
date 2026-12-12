"""Softens the blocky cave map by turning square corners into 45-degree slopes.

    python tools/auto_slopes.py [levels/cave_map.txt] [--dry-run]

Rewrites the map in place (keeping its BOM and line endings) and prints what it
changed. It only touches plain rock '#' and plain air '.', and stays well away
from gates, water, bridges, platforms, slick crystal and every prop marker, so
hand-placed features keep working. Run it again after editing the map: cells it
already turned into slopes are left alone.

Three kinds of corner are softened:
  1. Inside corners of one-cell steps, on floors and ceilings: the air cell at the
     foot of the step becomes a ramp up to the step's top.
  2. Outer corners of thick rock: the corner cell of a platform lip or of an
     overhang (at least three cells wide) is shaved off along the diagonal.
No two changed cells touch, even diagonally, so ramps never meet in a notch.

The air left open stays connected exactly as before: the script checks that
every open region of the map still links to the same others, and refuses to
write the map if anything changed.
"""

import sys
from collections import deque

# Cells that carry a structure or prop: nothing near them is changed.
KEEP_CLEAR = set("~_-|gd=PB^Lt123HmcrevTXSGZ")  # floating markers (o k w f) are fine


def load(path):
    raw = open(path, "rb").read()
    bom = raw.startswith(b"\xef\xbb\xbf")
    text = raw.decode("utf-8-sig")
    nl = "\r\n" if "\r\n" in text else "\n"
    rows = text.split(nl)
    trailing = rows and rows[-1] == ""
    if trailing:
        rows = rows[:-1]
    return [list(r) for r in rows], bom, nl, trailing


def save(path, grid, bom, nl, trailing):
    text = nl.join("".join(r) for r in grid) + (nl if trailing else "")
    open(path, "wb").write((b"\xef\xbb\xbf" if bom else b"") + text.encode("utf-8"))


def make_get(grid):
    h = len(grid)

    def get(c, r):
        if r < 0 or r >= h or c < 0 or c >= len(grid[r]):
            return "#"
        return grid[r][c]

    return get


def near_clear(get, c, r, rad=1):
    for dr in range(-rad, rad + 1):
        for dc in range(-rad, rad + 1):
            if get(c + dc, r + dr) in KEEP_CLEAR or get(c + dc, r + dr) in "/\\":
                return False
    return True


def candidates(grid):
    """(c, r, new_char, kind) for every corner that may be softened."""
    get = make_get(grid)
    out = []
    for r in range(len(grid)):
        for c in range(len(grid[r])):
            k = get(c, r)
            for s in (1, -1):  # s = side the rock is on
                if k == ".":
                    # 1. Floor step: rock below and on side s, open above and on the
                    # other side; the step is one cell high and the low floor goes on.
                    if (get(c, r + 1) == "#" and get(c + s, r) == "#" and get(c, r - 1) == "."
                            and get(c - s, r) == "." and get(c + s, r - 1) == "."
                            and get(c - s, r + 1) == "#" and near_clear(get, c, r)):
                        out.append((c, r, "/" if s == 1 else "\\", "floor step"))
                    # 1. Ceiling step, mirrored.
                    elif (get(c, r - 1) == "#" and get(c + s, r) == "#" and get(c, r + 1) == "."
                            and get(c - s, r) == "." and get(c + s, r + 1) == "."
                            and get(c - s, r - 1) == "#" and near_clear(get, c, r)):
                        out.append((c, r, "\\" if s == 1 else "/", "ceiling step"))
                elif k == "#":
                    # 2. Platform lip: open above, on side -s and diagonally; thick rock
                    # below and behind; the flat top goes on for 2+ more cells.
                    if (get(c, r - 1) == "." and get(c - s, r) == "." and get(c - s, r - 1) == "."
                            and get(c, r + 1) == "#" and get(c + s, r) == "#" and get(c + 2 * s, r) == "#"
                            and get(c + s, r + 1) == "#" and get(c + s, r - 1) == "." and get(c + 2 * s, r - 1) == "."
                            and near_clear(get, c, r - 1) and near_clear(get, c - s, r)):
                        out.append((c, r, "/" if s == 1 else "\\", "lip"))
                    # 2. Overhang underside, mirrored.
                    elif (get(c, r + 1) == "." and get(c - s, r) == "." and get(c - s, r + 1) == "."
                            and get(c, r - 1) == "#" and get(c + s, r) == "#" and get(c + 2 * s, r) == "#"
                            and get(c + s, r - 1) == "#" and get(c + s, r + 1) == "." and get(c + 2 * s, r + 1) == "."
                            and near_clear(get, c, r + 1) and near_clear(get, c - s, r)):
                        out.append((c, r, "\\" if s == 1 else "/", "overhang"))
    return out


def regions(grid):
    """Label each open cell (anything but rock) with its connected region."""
    get = make_get(grid)
    label = {}
    n = 0
    for r in range(len(grid)):
        for c in range(len(grid[r])):
            if get(c, r) in "#=" or (c, r) in label:
                continue
            n += 1
            q = deque([(c, r)])
            label[(c, r)] = n
            while q:
                x, y = q.popleft()
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    p = (x + dx, y + dy)
                    if p not in label and get(*p) not in "#=":
                        label[p] = n
                        q.append(p)
    return label


def same_connectivity(before, after, grid_before, grid_after):
    """Every pair of originally open cells is connected after iff it was before."""
    get_b = make_get(grid_before)
    pairs = {}
    for cell, lab in before.items():
        if get_b(*cell) == ".":
            pairs.setdefault(lab, set()).add(after.get(cell))
    seen = {}
    for lab, after_labels in pairs.items():
        if len(after_labels) != 1:
            return False  # a region was split
        a = next(iter(after_labels))
        if a in seen and seen[a] != lab:
            return False  # two regions were joined
        seen[a] = lab
    return True


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    path = args[0] if args else "levels/cave_map.txt"
    dry = "--dry-run" in sys.argv
    grid, bom, nl, trailing = load(path)
    original = [row[:] for row in grid]
    changed = set()
    counts = {}
    for c, r, ch, kind in candidates(grid):
        if any((c + dc, r + dr) in changed for dr in (-1, 0, 1) for dc in (-1, 0, 1)):
            continue
        grid[r][c] = ch
        changed.add((c, r))
        counts[kind] = counts.get(kind, 0) + 1
    if not same_connectivity(regions(original), regions(grid), original, grid):
        print("Refusing to write: open regions would split or join.")
        sys.exit(1)
    print("%d corners softened: %s" % (len(changed), ", ".join("%s %d" % kv for kv in sorted(counts.items()))))
    if not dry:
        save(path, grid, bom, nl, trailing)


if __name__ == "__main__":
    main()
