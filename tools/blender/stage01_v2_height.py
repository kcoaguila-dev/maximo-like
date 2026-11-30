"""Stage 1 v2 (clean-slate) heightfield: organic distance-field terrain.

Pure Python, shared by the terrain builder (Blender) and the scene
generator (seating). The v2 map is an S-curve of bowls/plateaus, NOT the
old rectangular grid: each playable area is a disc or capsule region
with a target height, regions blend by smooth weights, the route
polyline carves walkable ramps between plateaus, and outside the union
of regions the valley wall rises into cliffs.

Godot space: x east, z south (so -z is north). Heights in metres.
"""
import math

GRID = (-80.0, 86.0, -112.0, 46.0)  # x0, x1, z0, z1
STEP = 1.75  # terrain mesh resolution (must match build_stage01_v2_terrain.py)

# (cx, cz, radius, height) playable discs.
DISCS = [
    (-34.0, 16.0, 11.0, 0.0),    # Z1 courtyard plaza
    (-48.0, 18.0, 6.0, 0.0),     # Z1 starter pocket
    (-30.0, -14.0, 13.0, 2.2),   # Z2 meadow bowl
    (-15.0, -30.0, 4.0, 5.5),    # Z2 overlook ledge (golden chest)
    (-4.0, -20.0, 10.0, -1.4),   # Z3 acid bog (sunken)
    (-11.0, -33.0, 2.5, 4.6),    # Z3 alcove shelf in the bog's N cliff
    (8.0, -24.0, 5.0, 0.2),      # Z3 east shore landing
    (16.0, -6.0, 5.0, -1.5),     # Z4 undercroft pit
    (14.0, -20.0, 6.0, 2.0),     # Z4 terrace tier 1
    (22.0, -24.0, 5.5, 3.5),     # Z4 terrace tier 2
    (28.0, -30.0, 5.0, 5.0),     # Z4 terrace tier 3
    (32.0, -56.0, 17.0, 6.0),    # Z5 catacomb mesa (interior sits on it)
    (15.5, -60.0, 2.4, 3.9),     # Z5 trap-room pit (under the trap floor)
    (62.0, -76.0, 11.0, 10.0),   # Z7 summit arena
]

# (ax, az, bx, bz, radius, ha, hb) capsule regions (ramps/ledges).
SEGMENTS = [
    (50.0, -56.0, 54.0, -60.0, 3.5, 6.2, 8.0),   # catacomb exit -> bridge ramp
    (59.0, -69.0, 61.5, -73.0, 3.5, 8.6, 9.8),   # bridge end -> summit landing
    # Progression ridges: unclimbable spurs that make the Bell gate and
    # the acid causeway mandatory — no walking around them.
    (13.0, -34.5, 23.5, -34.5, 3.0, 11.0, 11.0),  # gate ridge, west arm
    (36.5, -35.0, 54.0, -39.0, 3.0, 11.0, 11.0),  # gate ridge, east arm
    (-6.0, -34.5, 16.0, -35.5, 3.0, 10.0, 10.0),  # bog north rim ridge
]

# The gorge under the Belfry Gauntlet bridge: terrain falls away so the
# bridge is a real bridge. (disc with negative pull, applied last)
GORGE = (56.0, -64.0, 7.5, -3.0)

# Route polyline with target heights: carves walkable ramps.
PATH = [
    (-38.0, 20.0, 0.0), (-26.0, 10.0, 0.2), (-28.0, -2.0, 1.8),
    (-30.0, -14.0, 2.4), (-18.0, -19.0, 1.6), (-13.0, -19.0, 0.2),
    (-4.0, -21.0, -0.9), (8.0, -24.0, 0.2), (14.0, -20.0, 2.0),
    (22.0, -24.0, 3.5), (28.0, -30.0, 5.0), (30.0, -34.0, 5.4),
    (30.0, -40.0, 6.0),
]

FEATHER = 2.6


def _smoothstep(a, b, x):
    if a == b:
        return 1.0 if x >= b else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def _dist_seg(px, pz, ax, az, bx, bz):
    dx, dz = bx - ax, bz - az
    L2 = dx * dx + dz * dz
    if L2 == 0.0:
        t = 0.0
    else:
        t = max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / L2))
    qx, qz = ax + t * dx, az + t * dz
    return math.hypot(px - qx, pz - qz), t


def _path_height(x, z):
    """(distance to route, carved height) for the route polyline."""
    best_d, best_h = 1e9, 0.0
    for i in range(len(PATH) - 1):
        ax, az, ha = PATH[i]
        bx, bz, hb = PATH[i + 1]
        d, t = _dist_seg(x, z, ax, az, bx, bz)
        if d < best_d:
            best_d, best_h = d, ha + (hb - ha) * t
    return best_d, best_h


def _regions(x, z):
    """(blended height, min signed distance outside, weights dict)."""
    # Base weight is tiny so plateau centres hit their target
    # heights almost exactly; it only fills the ground between regions.
    base_h = 0.4 + 0.3 * math.sin(x * 0.11) * math.cos(z * 0.09)
    total_w, h = 0.02, 0.02 * base_h
    min_sd = 1e9
    for cx, cz, r, rh in DISCS:
        sd = math.hypot(x - cx, z - cz) - r
        min_sd = min(min_sd, sd)
        w = _smoothstep(FEATHER, -FEATHER, sd)
        if w > 0.0:
            total_w += w
            h += w * rh
    for ax, az, bx, bz, r, ha, hb in SEGMENTS:
        d, t = _dist_seg(x, z, ax, az, bx, bz)
        sd = d - r
        min_sd = min(min_sd, sd)
        w = _smoothstep(FEATHER, -FEATHER, sd)
        if w > 0.0:
            total_w += w
            h += w * (ha + (hb - ha) * t)
    return h / total_w, min_sd


def H(x, z):
    """Terrain height at (x, z) in Godot space."""
    h, min_sd = _regions(x, z)
    # Meadow hills (gentle, inside the meadow bowl only).
    md = math.hypot(x + 30.0, z + 14.0)
    if md < 13.0:
        mw = _smoothstep(13.0, 8.0, md)
        h += mw * (0.8 * math.sin(x * 0.22 + 1.1) * math.cos(z * 0.19)
                   + 0.5 * math.sin(x * 0.09 - z * 0.13))
    # Gorge under the gauntlet bridge.
    gd = math.hypot(x - GORGE[0], z - GORGE[1])
    if gd < GORGE[2] + FEATHER:
        gw = _smoothstep(GORGE[2] + FEATHER, GORGE[2] - FEATHER, gd)
        h = h * (1.0 - gw) + GORGE[3] * gw
    # Valley wall: outside the playable union the cliffs rise.
    if min_sd > 0.0:
        h += 13.0 * _smoothstep(2.0, 12.0, min_sd)
    # Route carve: pull toward the path profile near the route so every
    # plateau transition is a walkable ramp, never a wall.
    pd, ph = _path_height(x, z)
    if pd < 3.2:
        pw = _smoothstep(3.2, 1.0, pd) * 0.85
        h = h * (1.0 - pw) + ph * pw
    # Acid bog bowl: hold the whole bowl floor below the acid surface
    # (-1.25) so the pools read as glowing sheets over a sunken floor —
    # the route carve's dirt ridge (-0.9) otherwise buries them.
    bd = math.hypot(x + 4.0, z + 20.0)
    if bd < 10.5:
        bw = _smoothstep(10.5, 7.5, bd)
        h = h * (1.0 - bw) + min(h, -1.62) * bw
    # Outer skirt: fall away beyond the grid so the world ends in mist.
    gx0, gx1, gz0, gz1 = GRID
    edge = min(x - gx0, gx1 - x, z - gz0, gz1 - z)
    if edge < 6.0:
        h -= (6.0 - edge) * 1.4
    return h


def H_mesh(x, z):
    """Terrain height as the built mesh actually renders it: triangle
    interpolation of H over the builder's vertex grid. Analytic H has
    sub-grid features (saddles between discs) the 1.75 m mesh bridges
    over, so seating props by H can bury or float them by a metre —
    seat by H_mesh instead. Blender's quad triangulation splits each
    cell on the (+x)-(+z) diagonal (h10-h01); verified against in-engine
    raycasts to <5 mm on 2026-11-30."""
    x0, x1, z0, z1 = GRID
    nx = int((x1 - x0) / STEP) + 1
    nz = int((z1 - z0) / STEP) + 1
    fx = min(max((x - x0) / STEP, 0.0), nx - 1.001)
    fz = min(max((z - z0) / STEP, 0.0), nz - 1.001)
    i, j = int(fx), int(fz)
    tx, tz = fx - i, fz - j
    gx, gz = x0 + i * STEP, z0 + j * STEP
    h00 = H(gx, gz)
    h10 = H(gx + STEP, gz)
    h01 = H(gx, gz + STEP)
    h11 = H(gx + STEP, gz + STEP)
    if tx + tz <= 1.0:
        return h00 * (1.0 - tx - tz) + h10 * tx + h01 * tz
    return h11 * (tx + tz - 1.0) + h10 * (1.0 - tz) + h01 * (1.0 - tx)


def blend_weights(x, z, h):
    """(grass, dirt, cobble, bog) weights for the terrain shader."""
    pd, _ = _path_height(x, z)
    dirt = _smoothstep(3.0, 1.4, pd)
    cobble = 0.0
    for cx, cz, r in ((-34.0, 16.0, 10.0), (62.0, -76.0, 10.5),
                      (32.0, -56.0, 16.0)):
        d = math.hypot(x - cx, z - cz)
        cobble = max(cobble, _smoothstep(r, r - 3.0, d))
    bog = _smoothstep(9.0, 6.0, math.hypot(x + 4.0, z + 20.0))
    dirt *= (1.0 - cobble) * (1.0 - bog)  # no dirt stripe across the bog
    grass = max(0.0, 1.0 - dirt - cobble)
    return (grass, dirt, cobble, bog)


if __name__ == "__main__":
    for name, x, z in (("spawn", -38, 20), ("courtyard", -34, 16),
                       ("meadow", -30, -14), ("overlook", -15, -30),
                       ("bog", -4, -20), ("alcove", -11, -33),
                       ("undercroft", 16, -6), ("t3", 28, -30),
                       ("mouth", 30, -40), ("mesa", 32, -56),
                       ("gorge", 56, -64), ("summit", 62, -76),
                       ("ridge_w", 18, -34.5), ("ridge_e", 45, -37),
                       ("ridge_bog", 5, -35), ("bypass_w", 20, -44),
                       ("rim_w", -58, -14), ("rim_n", 0, -98)):
        print(f"{name:10s} H={H(x, z):6.2f} w={tuple(round(v,2) for v in blend_weights(x, z, H(x, z)))}")
