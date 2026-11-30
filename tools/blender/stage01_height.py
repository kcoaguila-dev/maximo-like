"""Shared Stage 1 terrain height field + old-floor field.

Single source of truth for the v2 rebuild: build_stage01_terrain.py
samples H() for the mesh and vertex colors; reseat_stage01.py samples
H()/OLDH() to re-seat every kept gameplay node (new_y = old_y - OLDH
+ H). Pure math, no bpy — runs in Blender and in system python3.

Heights follow the v2 map's ascending curve on the built stage's
existing X/Z geography: Courtyard 0 -> Meadow rolling +1..+3 ->
Acid Causeway bog -1.6 -> Tomb Terraces 2/3.5/5 -> Z4 bowl 5 ->
Catacombs (roofed, under the hill) floor 6 -> Summit 10.
"""
import math

# (xmin, xmax, zmin, zmax, height, feather)
REGIONS = [
    (-23, 11, -7, 8, 0.0, 2.0),      # courtyard + starter pocket
    (11, 46, -16, 8, 1.2, 3.0),      # meadow base (rolling added later)
    (2, 17, -31, -7, -1.6, 1.5),     # acid causeway bog
    (-4, 2, -38, -28, -0.7, 1.5),    # undercroft dip
    (2, 14, -38, -28, 2.0, 1.8),     # terrace 1
    (2, 14, -45.5, -39.5, 3.5, 1.8), # terrace 2
    (2, 14, -55, -48, 5.0, 1.8),     # terrace 3
    (14, 23, -52, -48, 5.0, 1.8),    # Z3 bridge
    (23, 42, -55, -31, 5.0, 2.2),    # Z4 tomb bowl
    (30, 34, -55, -35, 3.1, 1.2),    # Z4 trench
    (37, 46, -15, -8, 1.0, 1.5),     # cliff-cave alcove floor (Chest5)
    (23, 31, -59, -54.5, 6.8, 1.5),  # catacomb landing
    (22, 38, -90, -59, 12.5, 2.0),   # catacomb hill (roofed tunnel under)
    (41, 45, -48, -40, 7.5, 1.8),    # summit approach ramp
    (44, 63, -53, -35, 10.0, 2.0),   # bell-tower summit
    (11, 17.5, -8, 8, 0.25, 1.6),    # courtyard<->meadow saddle (low seam)
    (17, 26, -28, -19, 0.4, 1.5),    # acid-branch nook (east of the bog)
    (17.5, 24, -94, -56, 5.9, 1.5),  # return-path shelf (west of catacombs)
    (36, 50, -78, -66, 5.8, 1.5),    # vault + relic nook shelf (east)
    (24.5, 31.5, -62, -56.5, 5.4, 1.2),  # catacomb mouth corridor (LAST:
    # dips under the room's floor slab so the doorway stays walkable)
]
GRID = (-30, 74, -100, 18)  # x0, x1, z0, z1 of the terrain mesh
MEADOW_RECT = (11, 46, -16, 8)
TRAP_HOLE = (27.6, 34.4, -15.4, -6.6)     # terrain faces skipped here
UNDERCROFT_HOLE = (-3.2, 2.2, -37.2, -28.8)

# Dirt-path polylines (also flatten H slightly toward path height).
PATHS = [
    [(-13, 0), (0, -2), (8, -6), (8, -19), (8, -30), (8, -43), (8, -51),
     (18, -50), (27, -45), (30, -38)],
    [(13, -9), (20, -4), (27, -5), (34, -8), (40, -11)],
    [(30, -38), (28, -50), (28, -56), (30, -74), (30, -90)],
    [(36, -44), (42, -44), (53, -44)],
]


def _smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def _rect_influence(x, z, r):
    xmin, xmax, zmin, zmax, _h, f = r
    dx = max(xmin - x, 0.0, x - xmax)
    dz = max(zmin - z, 0.0, z - zmax)
    d = math.hypot(dx, dz)
    return _smoothstep(f, 0.0, d) if d > 0 else 1.0


def _dist_to_path(x, z):
    best = 1e9
    for line in PATHS:
        for i in range(len(line) - 1):
            ax, az = line[i]
            bx, bz = line[i + 1]
            vx, vz = bx - ax, bz - az
            t = max(0.0, min(1.0, ((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz)))
            px, pz = ax + vx * t, az + vz * t
            best = min(best, math.hypot(x - px, z - pz))
    return best


def _plateau(x, z):
    """Sequential plateau painting: later regions paint over earlier
    ones by their feathered influence (nested areas like the Z4 trench
    win over the bowl around them). Returns (height, mask)."""
    h = 0.0
    mask = 0.0
    for r in REGIONS:
        w = _rect_influence(x, z, r)
        if w > 0.0:
            h = h * (1.0 - w) + r[4] * w
            mask = max(mask, w)
    return h, mask


def H(x, z):
    """New terrain height at (x, z)."""
    h, mask = _plateau(x, z)
    # Rolling meadow hills (kept off the dirt path).
    mx0, mx1, mz0, mz1 = MEADOW_RECT
    if mx0 - 3 < x < mx1 + 3 and mz0 - 3 < z < mz1 + 3:
        hills = 0.9 * math.sin(x * 0.16 + 1.3) * math.cos(z * 0.21) \
            + 0.7 * math.sin(x * 0.07 - z * 0.11)
        path_w = _smoothstep(1.2, 3.2, _dist_to_path(x, z))
        # Hills fade out toward the courtyard saddle (calm gateway).
        h += hills * path_w * mask * _smoothstep(15.0, 22.0, x)
    # Cliff rise outside the playable mask, then valley skirt falloff.
    cliff = 17.0 * _smoothstep(0.92, 0.25, mask)
    h += cliff
    edge = min(x - GRID[0], GRID[1] - x, z - GRID[2], GRID[3] - z)
    skirt = _smoothstep(9.0, 0.0, edge)
    h = h * (1.0 - skirt) + (-4.0) * skirt
    return h


# Old floor heights (pre-rebuild stage) for re-seating kept nodes.
OLD_REGIONS = [
    (-17, 11, -7, 7, 0.0),
    (11, 46, -16, 8, 0.0),        # meadow floor
    (20, 30, -6.5, 2.5, 0.5),     # meadow terrace A top
    (31, 41, -1, 7, 0.8),         # meadow terrace B top
    (2, 17, -31, -7, -1.6),       # causeway pit floor
    (-3, 2, -37, -29, -0.7),      # undercroft floor
    (2, 14, -38, -28, 1.5),
    (2, 14, -45.5, -39.5, 3.0),
    (2, 14, -55, -48, 4.5),
    (14, 23, -52, -48, 4.5),
    (23, 42, -55, -31, 4.5),
    (30, 34, -55, -35, 2.6),      # trench floor
    (23, 37, -90, -57, 3.7),      # catacomb floor top
    (44, 63, -53, -35, 6.0),      # summit top
    # NOTE: no trap-room entry — trap-room nodes stand 3 m below the
    # meadow surface, so their floor reference is the meadow (0) and
    # the re-seat formula lands them at H - 3 automatically.
]


def OLDH(x, z):
    """Last matching region wins (specific areas listed after broad ones)."""
    val = 0.0
    for xmin, xmax, zmin, zmax, h in OLD_REGIONS:
        if xmin <= x <= xmax and zmin <= z <= zmax:
            val = h
    return val


def vertex_color(x, z, h, slope):
    """(r, g, b) PS2 palette by zone/slope. Grass default."""
    grass = (0.16, 0.34, 0.10)
    dirt = (0.40, 0.30, 0.18)
    cobble = (0.42, 0.42, 0.46)
    cliff = (0.20, 0.21, 0.29)
    bog = (0.10, 0.17, 0.08)
    if slope > 0.45 or h > 11.0:
        return cliff
    if 2 <= x <= 17 and -31 <= z <= -7:
        return bog
    if (-17 <= x <= 11 and -7 <= z <= 7) or (44 <= x <= 63 and -53 <= z <= -35):
        base = cobble
    else:
        base = grass
    if _dist_to_path(x, z) < 2.3 and base == grass:
        return dirt
    return base
