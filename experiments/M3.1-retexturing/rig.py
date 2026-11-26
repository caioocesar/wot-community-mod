"""M3.1 camera rig: world poses on the actual Arena_05 surface that uses the target material.

Derived from the world-space locator survey (2026-10-15): the material covers a sunken,
slightly cambered street patch at Z ~ -1285 (X -8557..-8100, Y 8290..8717), partly under
rubble meshes. Camera = Location + EyeHeight (42); a standing player's Location is floor+46.
"""
from capture import step

FLOOR = -1285.0
STAND = FLOOR + 46          # standing player Location (camera ~88 above the floor)
X, Y = -8328.0, 8472.0      # centre of the visible patch
SOUTH = 49152               # yaw towards -Y


def floor_steps():
    return [
        step('gameplay', (X, Y + 60, STAND), -2200, SOUTH),          # normal walking view
        step('oblique', (X, Y + 40, STAND), -5200, SOUTH),           # looking down the patch
        step('cross', (-8650, Y - 60, STAND), -3800, 0),             # from the west, other light angle
        step('close', (X, Y - 40, FLOOR + 6), -9500, SOUTH),         # ~48 units from the floor
        step('top', (X, Y - 110, FLOOR + 118), -16384, SOUTH),       # top-down, camera 160 above
        step('wide', (X, Y + 200, FLOOR + 260), -7000, SOUTH),       # repeats over the whole patch
    ]


PANEL_ORIGIN = (-8328.1, 8472.0, -977.6)   # M3's verified empty panel position
PANEL_YAW = 49600


def panel_steps(slots, origin=PANEL_ORIGIN):
    """Unlit review panels for slots 0..n-1 (one block per slot), placed in empty space above
    the patch. Close-up tiles map texels ~1:1 for a 2048 override at 1920 px width."""
    out = []
    for i in range(slots):
        out += [step(f'slot{i}-1x1', origin, 0, PANEL_YAW, i, 1, 1, 400.0, 230.0),
                step(f'slot{i}-detail', origin, 0, PANEL_YAW, i, 1, 1, 427.0, 200.0),
                step(f'slot{i}-2x2', origin, 0, PANEL_YAW, i, 2, 1, 205.0, 230.0),
                step(f'slot{i}-4x4', origin, 0, PANEL_YAW, i, 4, 1, 105.0, 230.0)]
    return out


def side_by_side(slot, count, label, size=150.0, dist=260.0, origin=PANEL_ORIGIN):
    """`count` slots in a row (1x1 each); one screenshot."""
    return [step(label, origin, 0, PANEL_YAW, slot, 1, count, size, dist)]
