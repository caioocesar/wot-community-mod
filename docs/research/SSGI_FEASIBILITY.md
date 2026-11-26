# Screen-space GI and ray tracing - feasibility (M4.3)

## What exists after M4.3

The AO pass provides, per pixel and every frame: linear view depth, a depth-reconstructed normal and
the baked-lighting colour of opaque lit surfaces (RGBA16F), plus the projection constants. That is the
input set of a one-bounce screen-space GI (SSGI): march the depth buffer along cosine-distributed
directions (or reuse the AO horizon slices), take the hit's colour as incoming light, accumulate.

## Assessment

| Factor | Finding |
|---|---|
| Data | available (no new targets needed except a half-resolution GI buffer) |
| Cost | estimated 1-2 ms more at 1080p for a half-resolution 4-direction trace + denoise (AO high is ~2 ms) |
| Double counting | the lightmaps already contain the level's bounce light (UE1 radiosity-free but artist-placed fill lights); screen-space bounce of baked light adds it a second time |
| Energy | the night scenes are dark (mean luma 10-20); little light to bounce except from spell lights and lamps - the spell lights are where GI would show (orange fire bounce on stone) |
| Artefacts | light vanishes at the screen edge and behind occluders; needs temporal accumulation (not present) to be stable |

**Decision (ADR-047): not built in M4.3.** The most visible use - bounce of the spell lights - is better
served later by a cheap, view-independent term: a second, very soft, unshadowed copy of each spell
light tinted by the dominant surface colour (a "fill" approximation), which costs nothing extra in the
existing per-pixel loop. A focused SSGI prototype stays possible on the current foundation if the owner
wants it after reviewing the spell lights.

## Ray tracing (DXR / D3D12)

Separate research topic, not started: WoTD3D11Drv is D3D11 (no DXR); a D3D12 backend would need its own
device, descriptor management and acceleration structures for BSP (static, easy) and per-frame skinned
UE1 meshes (CPU-transformed by the engine, rebuilt every frame). RTX Remix remains blocked for the
original renderer (M1). No backend work was done in M4.x.
