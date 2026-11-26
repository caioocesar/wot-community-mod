# Lighting stability under camera rotation (Milestone 4.5, Track A)

Updated 2026-10-22. Labels: VERIFIED / LIKELY / UNKNOWN.

## Owner report

Playing the M4.4 build, looking down or straight ahead changed the apparent lighting of the whole
environment. The lighting has to stay attached to world surfaces when only the camera turns.

## Method: same surfaces, not screen averages

`experiments/M4.5/lighting_a45.py`: the frozen-viewer rig (`WoTModM33.M33Game`, now with an optional
Light-Orb light on a model behind each eye) holds three eye positions (start area, carved passage,
courtyard) and changes **only the pitch** (0, -3000, -6000, -10000, +3000 rotator units). With the eye
fixed, a pure rotation maps every pixel of one shot onto the other independently of depth (homography
`K R_b R_a^-1 K^-1`), so each pixel pair shows the **same world surface**. Measured per pair: median
brightness ratio and the share of pixels more than 10 % / 25 % off. FOV calibration on the original look:
90 deg, mean error 0.003 (the reprojection is exact). The owner's co-op settings (`System/WoTCoop.ini`
renderer section) were used; one run per condition of the A2 matrix: original, full, AO off, shadows off,
normal maps off, moonlight off, spell lights off (orb light on otherwise), character shadows off.

Runs whose viewer died at the start (intermittent "fell out of the world" on the rig) show the scoreboard
and a different camera; they are detected in the log and repeated (`run_valid`).

## Root causes (VERIFIED)

1. **Material constants from the sky-zone scene node.** WoTD3D11Drv filled its per-node constants (camera
   origin and basis, moon direction, fog, spell-light and relief-light positions in camera space, the
   centre for character-shadow casters) only in `SetSceneNode`. The engine draws the sky zone through a
   child scene node (camera ~5100 units up, same rotation); main-level surfaces were then drawn with the
   sky node's constants. Log evidence after the fix: "draw on scene node 0B3B0008 (eye -9177 7963 -1189)
   while the constants were built for 0B3B92D0 (eye -9607 11007 3934): refreshed" - 136-238 refreshes per
   600 frames when sky is in view. Everything reconstructed in world space depended on whether a sky
   polygon was visible: moon shadows (whole walls switched between lit and shadowed), spell-light
   positions (the Light Orb's light), ground-mist height and character-shadow casters. The original
   renderers never noticed because they only use camera-space positions.
   **Fix:** every 3D draw (`DrawComplexSurface`, `DrawGouraudPolygon`, `DrawGouraudTriangles`) checks its
   own `FSceneNode` and rebuilds the constants when it differs (`WoTEnsureFrame`); the count is logged.
2. **Half-float view depth in the ambient-occlusion buffer.** The AO base target stored linear depth as
   R16 float (1-2 units of resolution at 1000-4000 units). A wall facing the camera has constant depth at
   pitch 0; once the camera pitches, its depth varies across the screen, quantises into stair steps and
   GTAO reads them as creases: a uniform 4-5 % darkening of the AO term at any pitch other than 0
   (AO buffer itself, `WOT_AO_VIEW=1`: ratio 0.95-0.96). **Fix:** R32G32B32A32 (+16 MB at 1080p).

Not causes (measured): normals (debug views 1 and 5 stable to 97-99 %), exposure/tone mapping (none in
this renderer), fog (radial distance by construction), spell-light selection (camera-distance ordering,
unchanged; the orb's sphere is never culled at these distances).

## Results (VERIFIED, in the working copy, 1920x1080)

Median ratio of the same surfaces between level view and pitched view, owner's settings:

| Pose / pitch change | M4.4 build | M4.5 build | Original renderer (reference) |
|---|---|---|---|
| start, 0 -> +3000 (look up) | 0.739, 54 % of pixels > 25 % off | 0.992, 2.7 % | 0.988, 1.1 % |
| start, 0 -> -3000 | 0.955 | 0.998 | 0.992 |
| passage, 0 -> -3000 | 0.935 | 0.989 | 0.987 |
| court, 0 -> +3000 | 0.948 | 0.985 | 0.987 |
| all 9 pairs | 0.739 - 0.998 | **0.985 - 1.000** | 0.986 - 1.000 |

Share of pixels more than 10 % off, mean over the 9 pairs: 0.27 (M4.4, after fix 1 only) -> **0.18**
(both fixes) vs 0.145 for the original renderer - the remainder is texture filtering at different
angles and legitimately view-dependent specular. Every condition of the matrix is now within
0.984-1.012 median.

One intermittent outlier (one shot of a run, median ratio ~1.0 but high-frequency texture differences) is
**LIKELY** an HD texture still streaming in asynchronously when the shot was taken; a control run with
`AsyncTextureLoading=False` and its repeat were both clean. It is not a lighting change.

## Still to check in play

The rig has no HUD, mist or real fights. The co-op regression (`perfquiet`, `m45`) runs with mist, the
orb and Fire Stream on the fixed renderer; the owner should confirm in play (checklist item 1).
Evidence: `<cache>\private\m4_5\lighting-*.json` (M4.4 build in `before\`),
gallery **wot-m4.5**, section 1.
