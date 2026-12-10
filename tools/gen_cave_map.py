"""Generates levels/cave_map.txt - the expanded interconnected ASCII cave layout.

One character = one 2 x 2 m cell.
World bounds: x in [-124, 244) (W = 184), y in [-56, 100) (H = 78).
Preserves the exact world coordinates of the original 5 core regions while seamlessly
integrating 6 iconic stages adapted from devourer-slime:
  1. West Wing   〈斷柱水廊 & 雙柱遺跡〉 (designer Slots 6 & 18)
  2. NW Labyrinth〈琉璃迷宮〉            (designer Slots 36 & 38 - World 4 Glass)
  3. NE Summit   〈折返冰晶塔〉          (mechanism Slots 64 & 67 - World 7 Ice)
  4. East Chasm  〈孢子長廊 & 巨菇豎井〉 (designer Slots 28 & 26 - World 3 Bouncy)
  5. SE Caverns  〈浮空晶軌井〉          (mechanism Slots 81 & 85 - World 9 Rails)
  6. Deep South  〈虛空聖堂〉            (designer Slots 45 & 47 - World 5 Void)

Legend
  #  rock (sticky)                  =  slick crystal rock (cannot stick)
  /  45-degree slope rising right   \\  45-degree slope falling right
     (rock below it makes a floor ramp, rock above it a ceiling slope)
  .  air
  P  player start                   B  healing spring (save point)
  o  light orb (collectible)        m  bounce mushroom
  c  glow crystal (absorbable)      k  sticky anchor crystal (mid-air grab)
  L  root lantern (hangs from rock above, checkpoint)
  1  relic: 倒掛 (ceiling)          2  relic: 彈性 (elastic)
  3  relic: 同化 (assimilate)
  g  impact gate (break with a fast elastic launch)
  d  shadow membrane (absorb with 同化)
  ^  thorns (on the floor below)    w  wisp       r  drip
  ~  water (air cell filled by a glowing pool)
  f  fireflies
  _  crumbling crystal ledge (World 4 glass bridge)
  -  horizontal moving crystal platform (World 9 ferry)
  |  vertical moving crystal lift (World 9 elevator)
  t  ancient lore tablet (〈失聲的光脈〉inscription)
  H  Heart of the Leyline (〈地脈之心〉sanctum centerpiece)
  e  shade crawler 影爬蟲 (patrols the floor it stands on)
  v  shade bat 影蝠 (hangs from the rock above, dives at the slime)
"""
from collections import deque

X0, Y_TOP, CELL = -124, 100, 2
W, H = 184, 78  # x: -124..244 (368m), y: -56..100 (156m)
g = [['#'] * W for _ in range(H)]


def col(x):
    return int((x - X0) // CELL)


def row(y):
    return int((Y_TOP - y) // CELL)


def rect(x0, y0, x1, y1, ch='.'):
    """Fill world-metre rect [x0,x1) x [y0,y1) (y up)."""
    for r in range(H):
        cy = Y_TOP - r * CELL - CELL / 2
        if not (y0 <= cy < y1):
            continue
        for c in range(W):
            cx = X0 + c * CELL + CELL / 2
            if x0 <= cx < x1:
                g[r][c] = ch


def tunnel(pts, half, ch='.'):
    """Carve a rounded tube of half-width `half` metres along a polyline."""
    for r in range(H):
        cy = Y_TOP - r * CELL - CELL / 2
        for c in range(W):
            cx = X0 + c * CELL + CELL / 2
            for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                dx, dy = bx - ax, by - ay
                L2 = dx * dx + dy * dy or 1e-9
                t = max(0.0, min(1.0, ((cx - ax) * dx + (cy - ay) * dy) / L2))
                px, py = ax + t * dx - cx, ay + t * dy - cy
                if px * px + py * py <= half * half:
                    g[r][c] = ch
                    break


def put(x, y, ch):
    r, c = row(y), col(x)
    assert 1 <= r < H - 1 and 1 <= c < W - 1, f"Out of bounds put({x}, {y}, {ch}) -> ({c}, {r})"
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
# CORE 1: 幽光入口 (Start Crossroads, x = 2..46, y = 10..28)
# ==============================================================================
rect(2, 10, 46, 24)
rect(20, 10, 26, 12, '#')
rect(6, 20, 14, 24, '#')
rect(28, 20, 34, 24, '#')
rect(14, 24, 28, 28)
put(9, 11, 'P'); put(29, 11, 'B'); put(33, 11, 't')
put(23, 13, 'o'); put(20, 27, 'o')
put(36, 11, 'c'); put(42, 11, 'm')
put(11, 19, 'L'); put(36, 15, 'w'); put(26, 23, 'f')

# West descent shaft into Sunken Grotto
tunnel([(3, 12), (-6, 12)], 2.0)
rect(-10, -8, -2, 14)
rect(-10, 4, -6, 6, '#'); rect(-6, -2, -2, 0, '#')
put(-4, 13, 'r')

# ==============================================================================
# CORE 2: 沉沒水窟 (Sunken Grotto, x = -46..-2, y = -18..4)
# ==============================================================================
rect(-46, -12, -2, -2)
rect(-30, -18, -14, -12)
rect(-30, -18, -14, -14, '~')
rect(-38, -4, -32, -2, '#')
rect(-46, -2, -40, 4)
put(-42, -11, '2')                      # 彈性 relic
put(-22, -13, 'm')
put(-27, -13, 'o'); put(-44, 1, 'o')
put(-36, -11, 'c'); put(-8, -11, 'B'); put(-12, -11, 't')
put(-18, -5, 'L'); put(-26, -7, 'w'); put(-12, -5, 'f')

# Gate tunnel & chimney back up to Crossroads + Shadow Membrane into Dark Abyss
rect(-2, -12, 18, -6)
vgate(5, -12, -6, 'g')
rect(14, -6, 18, 10)
rect(18, -12, 22, -8)
vgate(21, -12, -8, 'd')

# ==============================================================================
# CORE 3: 幽暗深淵 (Dark Abyss, x = 22..58, y = -22..-8)
# ==============================================================================
rect(22, -22, 58, -8)
rect(30, -22, 36, -16, '#'); rect(44, -14, 50, -8, '#')
put(28, -21, 'o'); put(40, -21, 'o'); put(54, -21, 'o'); put(47, -15, 'o')
put(33, -15, 'c'); put(52, -21, 'c'); put(25, -21, 't')

# ==============================================================================
# CORE 4: 菌絲深谷 (Fungal Valley, x = 44..152, y = 2..40)
# ==============================================================================
tunnel([(44, 13), (64, 13)], 3.0)
rect(50, 2, 58, 10)
rect(48, 2, 50, 10, '='); rect(58, 2, 60, 10, '=')
thorns(50, 58, 3)
put(54, 14, 'k')

rect(62, 8, 122, 20)
rect(74, 8, 80, 12, '#'); rect(92, 8, 96, 12, '#'); rect(110, 8, 114, 11, '#')
put(70, 9, 'B'); put(84, 9, 'm'); put(108, 9, 'm'); put(116, 9, 'c'); put(65, 9, 't')
put(88, 17, 'o'); put(118, 15, 'w'); put(66, 15, 'f'); put(98, 15, 'f')
put(78, 19, 'L')

# Ceiling chimney up to Crystal Spire
rect(100, 20, 106, 40)
rect(100, 26, 102, 28, '#'); rect(104, 32, 106, 34, '#')

# Relic chamber (倒掛)
rect(122, 8, 152, 22)
rect(126, 2, 140, 8)
rect(124, 2, 126, 8, '='); rect(140, 2, 142, 8, '=')
thorns(128, 138, 3)
put(146, 9, '1')                        # 倒掛 relic
put(133, 12, 'k'); put(150, 20, 'o'); put(144, 15, 'w')

# ==============================================================================
# CORE 5: 水晶尖塔 (Crystal Spire, x = 14..140, y = 24..70)
# ==============================================================================
rect(60, 40, 140, 56)
rect(70, 40, 74, 46, '#'); rect(118, 40, 122, 48, '#')
rect(84, 40, 90, 52, '=')
put(78, 41, 'B'); put(96, 41, 'c'); put(130, 41, 'o'); put(110, 47, 'k'); put(66, 41, 't')
put(112, 55, 'L'); put(126, 45, 'w'); put(100, 52, 'f')

rect(14, 46, 40, 70)
rect(40, 58, 62, 70)
rect(56, 54, 62, 58)
rect(14, 46, 22, 52, '#')
put(26, 47, '3')                        # 同化 relic
put(18, 53, 'o'); put(50, 60, 'o'); put(30, 60, 'c'); put(34, 66, 'f')
put(28, 69, 'L'); put(52, 69, 'L')

rect(36, 24, 40, 46)
vgate(39, 42, 46, 'd')


# ==============================================================================
# EXPANSION 1:〈斷柱水廊 & 雙柱遺跡〉(West Wing, devourer-slime Slots 6 & 18)
# ==============================================================================
# Connects west from Sunken Grotto (-46, -12..-6) out to x = -120
tunnel([(-45, -9), (-54, -9)], 3.0)
rect(-120, -16, -52, 0)                 # Panoramic Slot-6 stepped-pillar hall
# Sunken water basins & bramble troughs between stepped stone pillars (Slot 6 DNA!)
rect(-74, -22, -62, -16)
rect(-74, -22, -62, -18, '~')
rect(-94, -22, -82, -16)
rect(-94, -22, -82, -18, '~')
# Stepped pillars rising westward (2m -> 4m -> 6m -> 8m -> 10m, like Slot 6!)
rect(-60, -16, -56, -12, '#')
rect(-78, -16, -74, -10, '#')
rect(-98, -16, -94, -8, '#')
thorns(-92, -84, -15)                   # Reef rock with thorns above mid-hall
rect(-92, -16, -84, -14, '#'); thorns(-90, -86, -13)
# Tall Slot-6 guardian wall with upper window + shrine chamber at far west (-118..-102)
rect(-104, -12, -100, -2, '#')          # Tall divider pillar (pass under at -16..-12 or over at -2..0!)
rect(-118, -16, -108, -10, '#')         # Stepped inner altar pedestal
rect(-116, -8, -110, -6, '#')           # Shrine roof cap (hollow treasure nook inside!)
put(-113, -9, 'o')                      # Slot 6's lower inner-shrine '$' goal!
put(-102, -1, 'o')                      # Slot 6's upper pillar-top '$' goal!
put(-68, -17, 'm')                      # Underwater bounce mushroom
put(-106, -15, 'B'); put(-64, -15, 't')                     # Sanctuary spring + Ruins lore tablet
put(-80, -1, 'L'); put(-96, -3, 'w'); put(-64, -7, 'f'); put(-114, -3, 'c')

# Above West Shrine: Slot 18〈雙柱遺跡井〉(x = -118..-76, y = 0..24)
rect(-114, -2, -108, 4)                 # Shaft climbing up from West Shrine
rect(-118, 2, -76, 24)                  # Slot 18's grand square hall
# Slot 18's signature twin vertical inner walls (@....@.............@....@) + bottom pit
rect(-110, 8, -106, 20, '#')            # Left inner column
rect(-88, 8, -84, 20, '#')              # Right inner column
rect(-104, 2, -90, 4, '#')              # Central raised sill above thorn trough
thorns(-102, -92, 5)
put(-97, 13, 'k')                       # Mid-air anchor crystal between twin columns
put(-115, 21, 'o')                      # Slot 18's top-left '$' goal alcove!
put(-97, 23, 'L'); put(-82, 15, 'w'); put(-100, 9, 'r')

# Return shortcut gallery east from Slot 18 -> Crossroads upper-west wall!
tunnel([(-76, 18), (-14, 18), (4, 18)], 2.6)
rect(-48, 14, -32, 22)                  # Mid-corridor rest chamber
put(-40, 15, 'c'); put(-44, 21, 'f')
vgate(-15, 16, 21, 'g')                 # Breakable impact shortcut gate into Crossroads!


# ==============================================================================
# EXPANSION 2:〈琉璃迷宮〉(NW Glass Tower & Maze, devourer-slime Slots 38 & 36)
# ==============================================================================
# Connects down to West Return Gallery (-42, 22..36) AND east to Crystal Spire (14, 56..62)
rect(-44, 22, -38, 38)
vgate(-41, 28, 34, 'g')                 # Crystal gate sealing lower entry

# Slot 38: 4-Story Crumbling Glass-Tier Tower (x = -68..-36, y = 36..90)
rect(-68, 36, -36, 90)
# Divide into 4 vertical stories using crumbling crystal floors ('_') + rock side-ledges!
for tier_y, gap_left in [(48, False), (60, True), (72, False), (82, True)]:
    if gap_left:
        rect(-58, tier_y, -36, tier_y + 2, '#')
        crumble(-66, -58, tier_y + 1)
        thorns(-52, -44, tier_y + 3)
    else:
        rect(-68, tier_y, -46, tier_y + 2, '#')
        crumble(-46, -38, tier_y + 1)
        thorns(-60, -52, tier_y + 3)
put(-62, 37, 'c'); put(-42, 37, 'm')
put(-63, 85, 'o')                       # Slot 38 top-floor '$' goal!
put(-52, 89, 'L'); put(-48, 66, 'w'); put(-58, 54, 'f')

# Slot 36: Multi-Chamber Fractured Crystal Labyrinth (x = -36..14, y = 46..86)
tunnel([(-37, 54), (-28, 54)], 2.8)
tunnel([(-37, 78), (-28, 78)], 2.8)
rect(-32, 46, 12, 86)
# Carve Slot 36's cellular crystal maze walls & internal chambers
rect(-22, 54, -18, 76, '#')             # West maze divider
rect(-10, 46, -6, 68, '#')              # Central maze divider
rect(0, 56, 4, 80, '#')                 # East maze divider
rect(-32, 64, -18, 68, '#')             # Horizontal shelf W
rect(-10, 66, 4, 70, '#')               # Horizontal shelf E
# Open labyrinth passages gated by breakable crystal walls ('g') & crumble bridges ('_')!
rect(-22, 58, -18, 64, '.')
vgate(-20, 58, 64, 'g')
rect(-10, 52, -6, 58, '.')
vgate(-8, 52, 58, 'g')
rect(0, 70, 4, 76, '.')
crumble(-18, -10, 67)
crumble(-6, 0, 57)
put(-26, 47, 'B'); put(-30, 47, 't')                       # Sanctuary spring + Prism lore tablet
put(8, 81, 'o')                         # Slot 36's top-right '$' maze prize!
put(-15, 73, 'o')                       # Hidden upper-mid labyrinth orb
put(-26, 69, 'c'); put(8, 47, 'm'); put(-14, 85, 'L'); put(-2, 75, 'w')

# Connect East side of Glass Labyrinth cleanly into Crystal Spire West Summit (x = 14, y = 56..64)!
tunnel([(10, 60), (16, 60)], 3.0)


# ==============================================================================
# EXPANSION 3:〈折返冰晶塔〉(NE Frost Switchback Peak, Slots 64 & 67)
# ==============================================================================
# Ascend from east end of Crystal Spire (x = 132..138, y = 56..64)
rect(132, 56, 138, 66)
put(135, 59, 'k')

# Slot 64〈兩段冰跳〉(x = 64..132, y = 62..76): Two-stage slick crystal sky-bridge!
rect(64, 64, 138, 76)
rect(68, 62, 130, 64, '=')              # Continuous slick crystal floor
# Two thorn pits cut into the slick bridge + safe sticky rock landing pads!
rect(82, 60, 92, 64, '.'); rect(82, 58, 92, 60, '#'); thorns(84, 90, 61)
rect(94, 62, 100, 64, '#')              # Safe sticky brake pad between the two pits!
rect(106, 60, 116, 64, '.'); rect(106, 58, 116, 60, '#'); thorns(108, 114, 61)
rect(66, 62, 72, 64, '#')               # West sticky landing pad
put(69, 66, 'o')                        # Slot 64's far-end '$' prize!
put(97, 65, 'c'); put(87, 75, 'L'); put(112, 71, 'w'); put(76, 70, 'f')

# Slot 67〈冰塔折返〉(x = 138..174, y = 60..96): 4-Story Zigzag Slick-Crystal Switchback Tower!
rect(138, 60, 174, 96)
# Tier 1 shelf (gap on RIGHT, x = 166..174)
rect(138, 68, 164, 70, '=')
rect(164, 68, 166, 70, '#')             # Sticky lip at turn
# Tier 2 shelf (gap on LEFT, x = 138..146)
rect(148, 76, 174, 78, '=')
rect(146, 76, 148, 78, '#')             # Sticky lip at turn
# Tier 3 shelf (gap on RIGHT, x = 166..174)
rect(138, 84, 164, 86, '=')
rect(164, 84, 166, 86, '#')             # Sticky lip at turn
# Summit sanctuary shelf at y = 90..96
put(170, 65, 'k'); put(142, 73, 'k'); put(170, 81, 'k')
put(144, 61, 'B'); put(150, 61, 't')                       # Base camp Healing Spring + Frost lore tablet
put(144, 87, 'o'); put(160, 91, 'o')    # Summit crown orbs!
put(152, 87, 'c'); put(156, 95, 'L'); put(164, 73, 'w')


# ==============================================================================
# EXPANSION 4:〈孢子長廊 & 巨菇豎井〉(East Wing, devourer-slime Slots 28 & 26)
# ==============================================================================
# Opens east from Fungal Valley 倒掛 chamber (x = 152, y = 12..20)
tunnel([(150, 15), (160, 15)], 3.0)

# Slot 28: Horizontal Spore-Bounce Gauntlet (x = 158..208, y = 8..24)
rect(158, 8, 208, 24)
rect(162, 6, 204, 8, '#')
# Alternating mushroom pedestals & sunken thorn beds along the 50m gallery!
for mx in [164, 176, 188, 200]:
    rect(mx - 2, 8, mx + 2, 12, '#')
    put(mx, 13, 'm')
for tx in [168, 180, 192]:
    thorns(tx, tx + 6, 9)
rect(172, 20, 178, 24, '#'); rect(190, 20, 196, 24, '#')
put(182, 19, 'k'); put(194, 17, 'o')
put(160, 9, 'c'); put(170, 23, 'L'); put(186, 15, 'f'); put(202, 19, 'w')

# Slot 26: 62m Vertical Giant Mushroom Shaft (x = 208..238, y = -38..24)
rect(208, -38, 238, 24)
# Slick side-wall bands forcing exhilarating bounce/stick rhythm down & up the 62m chasm!
rect(208, -28, 210, 12, '='); rect(236, -28, 238, 12, '=')
# Staggered mid-shaft mushroom islands & thorn outcrops (faithful to Slot 26's 5 tiers!)
for sy, sx in [(10, 222), (-2, 216), (-14, 228), (-26, 218)]:
    rect(sx - 4, sy - 2, sx + 4, sy, '#')
    put(sx, sy + 1, 'm')
    put(sx + (-3 if sx > 222 else 3), sy + 5, 'o' if sy in (-2, -26) else 'k')
# Bottom shrine of Slot 26 flanked by water/bramble troughs!
rect(210, -40, 218, -38, '#'); thorns(212, 216, -37)
rect(228, -40, 236, -38, '#'); thorns(230, 234, -37)
put(223, -37, 'B'); put(219, -37, 't')                      # Deep Spore-Shaft Healing Spring + lore tablet
put(223, -31, 'm')                      # Launch mushroom back up the shaft
put(233, -33, 'o')                      # Slot 26 bottom '$' treasure!
put(214, 23, 'L'); put(232, 3, 'L'); put(214, -19, 'L'); put(226, -9, 'f')


# ==============================================================================
# EXPANSION 5:〈浮空晶軌井〉(SE Moving-Lift Caverns, Slots 81 & 85)
# ==============================================================================
# Connects bottom of Giant Mushroom Shaft (x = 208, y = -36..-28) westward to Void Sanctum!
tunnel([(209, -33), (198, -33)], 3.0)
rect(142, -44, 200, -14)
# Glowing subterranean lake spanning the cavern floor (safe scenic splash + bounce out)
rect(148, -48, 194, -44)
rect(148, -48, 194, -44, '~')
put(162, -47, 'm'); put(182, -47, 'm')
# Stepped stone piers + World-9 style horizontal ferries ('-') & vertical crystal lifts ('|')!
rect(192, -38, 200, -34, '#')           # East boarding dock
put(182, -35, '-')                      # Ferry 1 (horizontal moving platform)
rect(170, -36, 176, -32, '#')           # Mid transfer pier (Slot 84/85 transfer stop!)
put(174, -31, 't')                      # Rail Depths lore tablet on mid transfer pier!
put(163, -28, '|')                      # Vertical crystal lift rising to upper vault!
put(154, -33, '-')                      # Ferry 2 carrying across to west dock
rect(142, -36, 148, -32, '#')           # West dock leading into Void Sanctum
# Upper crystal-rail treasure balcony (reached via the '|' vertical lift, like Slot 81!)
rect(166, -20, 196, -18, '#')
crumble(176, 184, -19)
put(192, -17, 'o'); put(170, -17, 'c')
put(173, -31, 'c'); put(188, -15, 'L'); put(156, -15, 'L'); put(166, -25, 'w'); put(184, -29, 'f')


# ==============================================================================
# EXPANSION 6:〈虛空聖堂〉(Deep South Void Cathedral, Slots 45 & 47)
# ==============================================================================
# Connects SE Lift Caverns (142, -33) <-> Void Cathedral <-> Dark Abyss (58, -18)!
tunnel([(143, -31), (134, -31)], 3.0)

# Slot 47: Grand Void Cathedral (x = 86..136, y = -50..-12)
rect(86, -50, 136, -12)
# Symmetrical lower towers & central Shadow-Membrane sealed Void Core (@OO@ in Slot 47!)
rect(92, -50, 98, -40, '#')             # Left lower tower
rect(124, -50, 130, -40, '#')           # Right lower tower
rect(106, -50, 116, -38, '#')           # Central sealed sanctum walls
rect(108, -48, 114, -40, '.')           # Sanctum interior!
rect(106, -46, 108, -42, '.'); vgate(107, -46, -42, 'd')  # Left shadow membrane door
rect(114, -46, 116, -42, '.'); vgate(115, -46, -42, 'd')  # Right shadow membrane door
put(111, -47, 'H')                      # Heart of the Leyline (地脈之心) inside the sanctum!
put(111, -41, 'o')                      # Inner sanctum prize orb!
put(101, -49, 'B'); put(121, -49, 't')  # Sanctuary Spring & Void Sanctum lore tablet flanking the Heart!
put(90, -49, 'm'); put(132, -49, 'm')   # Slot 47's corner bounce pads ('**')!
put(104, -49, 'c'); put(118, -49, 'c')  # Absorbable violet crystals to light the dark hall!

# Slot 47's signature rhythmic matrix of suspended obsidian blocks across the upper vault!
for gy in [-32, -24, -18]:
    for gx in [94, 104, 118, 128]:
        rect(gx, gy, gx + 4, gy + 2, '=' if (gx + gy) % 4 == 0 else '#')
put(111, -26, 'k'); put(111, -18, 'k')
put(89, -15, 'o'); put(133, -15, 'o')   # Slot 47's twin top-left & top-right '$' vault goals!
put(96, -13, 'L'); put(126, -13, 'L'); put(102, -35, 'w'); put(120, -29, 'w')

# Slot 45: Diamond Monolith Passage linking Void Cathedral (86, -24) -> Dark Abyss (58, -18)
tunnel([(87, -24), (80, -24)], 3.0)
rect(60, -32, 82, -14)
# Central spiked diamond monolith (<@> with thorns on top) + bounce mushroom launch!
rect(68, -28, 74, -20, '#')
thorns(68, 74, -19)
put(64, -31, 'm'); put(78, -31, 'c')
put(71, -16, 'o')
# Connect into East wall of Dark Abyss (x = 58..60, y = -20..-14) gated by Shadow Membrane!
rect(56, -20, 62, -14)
vgate(59, -20, -14, 'd')


# ==============================================================================
# EXPANSION 7:〈琥珀砂井〉(NW Amber Sandstone Wells, World 8 Slots 72 & 74)
# ==============================================================================
# Connects top of Slot 18 Twin-Shaft Ruin (-98, 22..30) up to Prism Tower (-68, 76..82)
rect(-102, 22, -94, 34)
rect(-118, 32, -74, 86)
# Carve stepped amber wells & crumbling sandstone-crystal bridges (Slots 72 & 74!)
rect(-118, 48, -94, 52, '#')
crumble(-94, -82, 51)
rect(-82, 48, -74, 52, '#')
thorns(-110, -100, 53)
rect(-118, 66, -106, 70, '#')
crumble(-106, -92, 69)
rect(-92, 66, -74, 70, '#')
thorns(-88, -78, 71)
# Deep amber sand-basin at bottom-left of chamber
rect(-116, 32, -106, 36, '#')
thorns(-90, -80, 33)
put(-112, 37, 'B'); put(-108, 37, 't')  # Amber Wells spring + lore tablet
put(-86, 53, 'm'); put(-112, 71, 'm')
put(-98, 60, 'k'); put(-114, 81, 'o'); put(-78, 37, 'o')
put(-80, 71, 'c'); put(-96, 85, 'L'); put(-104, 44, 'f')
# East bridge at top into Prism Tower (-74..-66, 76..82)
tunnel([(-75, 78), (-66, 78)], 2.8)


# ==============================================================================
# EXPANSION 8:〈星穹觀測台〉(High Sky Observatory, Slots 29 & 39)
# ==============================================================================
# Bridges high sky vault between Prism Labyrinth (10, 78..84) and Frost Bridge (66, 68..74)
tunnel([(10, 80), (18, 80)], 2.8)
rect(16, 74, 62, 96)
# Slot 29's symmetrical colonnades + central suspended crystal-star vault!
rect(24, 80, 28, 90, '#'); rect(50, 80, 54, 90, '#')
rect(34, 82, 44, 88, '=')               # Central floating slick-crystal core
rect(36, 84, 42, 86, '.')               # Hollow star-pocket!
put(22, 75, 'm'); put(39, 75, 'm'); put(56, 75, 'm')
put(39, 91, 'o'); put(20, 91, 'o')
put(31, 75, 'B'); put(35, 75, 't')      # Sky Observatory spring + lore tablet
put(39, 95, 'L'); put(26, 95, 'L'); put(52, 95, 'L'); put(45, 81, 'w')
# Skylight shaft down to Crystal Spire gallery (46..50, 68..75) + East tunnel to Frost Bridge!
rect(46, 68, 50, 76)
vgate(48, 70, 74, 'g')
tunnel([(60, 76), (68, 70)], 2.8)


# ==============================================================================
# EXPANSION 9:〈古脈樞紐〉(East-Central Leyline Conduits, World 6 Slots 55 & 58)
# ==============================================================================
# Connects Fungal Valley (86..90, 2..10) <-> Conduit Ruins <-> SE Lift Caverns (142, -18)
rect(86, 0, 92, 10)
vgate(89, 2, 6, 'g')
rect(66, -8, 140, 4)
# Slot 55〈開的是地板〉hatch shaft into Void Sanctum upper vault + Slot 58 conduit ferry!
rect(76, -8, 80, -2, '#'); rect(104, -8, 108, 0, '#'); rect(126, -8, 130, -2, '#')
thorns(94, 102, -7)
put(98, -2, '-')                        # Horizontal crystal conduit ferry over brambles!
# Hatch shaft down into Void Sanctum top-mid (112..118, -14..-6) covered by crumble bridge!
rect(112, -14, 118, -6)
crumble(112, 118, -7)
put(70, -7, 't'); put(74, -7, 'c'); put(134, -7, 'o'); put(82, 1, 'o')
put(116, 3, 'L'); put(90, 3, 'w'); put(122, -3, 'f')
# East connection into SE Lift Caverns upper gallery (138..146, -18..-4)
tunnel([(138, -5), (146, -16)], 2.8)


# ==============================================================================
# SOLID WORLD BORDER & AUTOMATED REACHABILITY VERIFICATION
# ==============================================================================
for r in range(H):
    g[r][0] = g[r][W - 1] = '#'
for c in range(W):
    g[0][c] = g[H - 1][c] = '#'

with open('levels/cave_map.txt', 'w', encoding='utf-8') as f:
    for line in g:
        f.write(''.join(line) + '\n')

# Verify via BFS from 'P' that EVERY orb ('o'), relic ('1','2','3'), and spring ('B') is reachable!
start = None
targets = []
counts = {}
for r in range(H):
    for c in range(W):
        ch = g[r][c]
        counts[ch] = counts.get(ch, 0) + 1
        if ch == 'P':
            start = (r, c)
        elif ch in ('o', '1', '2', '3', 'B', 't', 'H'):
            targets.append((ch, r, c))

assert start is not None, "Missing player start P!"
seen = {start}
q = deque([start])
while q:
    r, c = q.popleft()
    for dr, dc in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        nr, nc = r + dr, c + dc
        if 0 <= nr < H and 0 <= nc < W and (nr, nc) not in seen:
            if g[nr][nc] not in ('#', '='):
                seen.add((nr, nc))
                q.append((nr, nc))

unreachable = [(ch, X0 + c * CELL, Y_TOP - r * CELL) for (ch, r, c) in targets if (r, c) not in seen]
print(f"Generated cave_map.txt: {W}x{H} cells ({W*CELL}m x {H*CELL}m), air-reachable cells: {len(seen)}")
print(f"Summary: springs(B)={counts.get('B',0)}, relics=3, orbs(o)={counts.get('o',0)}, "
      f"lore(t)={counts.get('t',0)}, heart(H)={counts.get('H',0)}, "
      f"mushrooms(m)={counts.get('m',0)}, crumble(_)={counts.get('_',0)}, lifts(-/|)={counts.get('-',0)+counts.get('|',0)}")
assert not unreachable, f"UNREACHABLE TARGETS: {unreachable}"
print("ALL targets (100% of relics, healing springs, and collectible orbs) verified reachable!")
