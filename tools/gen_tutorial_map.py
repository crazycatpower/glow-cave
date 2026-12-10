"""Generate levels/tutorial_map.txt — a scenic 5-stage Tutorial Course for 幽光洞窟.
Coordinate system matches CaveLevel: X0 = -124.0, Y_TOP = 100.0, CELL = 2.0.
Grid: 64 x 18 cells (128m x 36m), spanning x in [-124, 4], y in [64, 100].
"""
from collections import deque

W, H = 64, 18
X0, Y_TOP, CELL = -124, 100, 2

g = [['#' for _ in range(W)] for _ in range(H)]


def col(x): return int((x - X0) // CELL)
def row(y): return int((Y_TOP - y) // CELL)


def rect(x0, y0, x1, y1, ch='.'):
    c0, c1 = max(1, col(x0)), min(W - 1, col(x1))
    r0, r1 = max(1, row(y1)), min(H - 1, row(y0))
    for r in range(r0, r1):
        for c in range(c0, c1):
            g[r][c] = ch


def put(x, y, ch):
    c, r = col(x), row(y)
    if 1 <= c < W - 1 and 1 <= r < H - 1:
        g[r][c] = ch


def thorns(x0, x1, y):
    for x in range(x0, x1, 2):
        put(x + 1, y, '^')


def vgate(x, y0, y1, ch='g'):
    for y in range(y0, y1, 2):
        put(x, y + 1, ch)


def crumble(x0, x1, y):
    for x in range(x0, x1, 2):
        put(x + 1, y, '_')


# ==============================================================================
# STAGE 1: 黏性爬行與倒掛 (x = -120..-96, y = 74..86)
# ==============================================================================
rect(-120, 74, -96, 86)
# Climbable stone step-pillar in the middle so holding Right smoothly climbs UP, across, and DOWN!
rect(-110, 74, -104, 78, '#')
put(-117, 75, 'P')
put(-113, 75, 't')
put(-107, 79, 'o')
put(-116, 85, 'L')
put(-100, 81, 'w')

# Connecting corridor 1 -> 2
rect(-98, 74, -94, 82)

# ==============================================================================
# STAGE 2: 觸手擺盪與收線黏附 (x = -94..-70, y = 70..83)
# ==============================================================================
rect(-94, 74, -70, 83)
# Subterranean glowing water basin in the middle (y = 70..74)
rect(-88, 70, -76, 74)
rect(-88, 70, -76, 72, '~')
put(-82, 71, 'm')
put(-91, 75, 't')
put(-82, 81, 'o')
put(-88, 82, 'L')
put(-76, 82, 'L')
put(-80, 77, 'f')

# Connecting corridor 2 -> 3
rect(-72, 74, -68, 82)

# ==============================================================================
# STAGE 3: 彈性形態與彈弓破門 (x = -68..-44, y = 74..90)
# ==============================================================================
rect(-68, 74, -44, 90)
put(-64, 75, 't')
put(-54, 81, 'o')
put(-56, 89, 'L')
put(-60, 81, 'w')
# Connecting corridor 3 -> 4 sealed by Impact Crystal Gate ('g')!
rect(-46, 74, -42, 82)
vgate(-45, 74, 82, 'g')

# ==============================================================================
# STAGE 4: 硬化形態重擊破障 (x = -42..-20, y = 70..92)
# ==============================================================================
rect(-42, 74, -20, 92)
# Upper crumble-bridge shelf + lower impact gate
rect(-36, 82, -26, 84, '.')
crumble(-36, -28, 83)
put(-39, 75, 't')
put(-32, 85, 'o')
put(-34, 91, 'L')
put(-26, 81, 'f')
# Connecting corridor 4 -> 5 sealed by second Impact Crystal Gate ('g') for Hardened smash!
rect(-22, 74, -18, 82)
vgate(-21, 74, 82, 'g')

# ==============================================================================
# STAGE 5: 同化吸收與終點靈泉 (x = -18..-2, y = 74..90)
# ==============================================================================
rect(-18, 74, -2, 90)
# Shadow membrane ('d') dividing absorb crystal from final Sanctuary!
rect(-12, 82, -10, 90, '#')
vgate(-11, 74, 82, 'd')
put(-16, 75, 't')
put(-14, 75, 'c')
put(-7, 75, 'B')
put(-5, 79, 'o')
put(-6, 89, 'L')
put(-8, 83, 'w')

# Solid world border
for r in range(H):
    g[r][0] = g[r][W - 1] = '#'
for c in range(W):
    g[0][c] = g[H - 1][c] = '#'

with open('levels/tutorial_map.txt', 'w', encoding='utf-8') as f:
    for line in g:
        f.write(''.join(line) + '\n')

# BFS reachability verification
start = None
targets = []
for r in range(H):
    for c in range(W):
        if g[r][c] == 'P':
            start = (r, c)
        elif g[r][c] in ('o', 'B', 't', 'c'):
            targets.append((g[r][c], r, c))
assert start is not None
seen = {start}
q = deque([start])
while q:
    r, c = q.popleft()
    for dr, dc in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        nr, nc = r + dr, c + dc
        if 0 <= nr < H and 0 <= nc < W and (nr, nc) not in seen and g[nr][nc] not in ('#', '='):
            seen.add((nr, nc))
            q.append((nr, nc))
unreachable = [t for t in targets if (t[1], t[2]) not in seen]
print(f"Generated levels/tutorial_map.txt: {W}x{H}, reachable={len(seen)}, targets={len(targets)}")
assert not unreachable, f"UNREACHABLE: {unreachable}"
print("ALL tutorial targets verified reachable!")
