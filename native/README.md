# native/ — our own native helpers (original work, MIT licence)

Built with the x86 MSVC toolset into `<cache>\build\` (never into the
repository; `*.dll` is git-ignored):

    python native/build.py wotgl32
    python native/build.py wotprobedrv
    python native/build.py wotd3d11drv    # Milestone 2 D3D11 render device, see wotd3d11drv/README.md

## wotd3d11drv — Direct3D 11 render device for WoT (Milestone 2)

Fork of dpJudas' D3D11Drv (**zlib**, altered files marked) with a `WOT` configuration plus our
MIT glue (`WoTCompat.*`, `WoTHDTextures.*`). Details, licences and the WoT ABI facts it relies on:
`wotd3d11drv/README.md`; results: `experiments/M2-renderer/RESULTS.md`. The MIT notice below
applies to our own files only.

## wotgl32 — pass-through `opengl32.dll` for the 1999 `OpenGlDrv`

Placed only in a working copy's `System\` folder (profile
`experiments/B-hd-textures/profiles/ogl-shim.json`). Forwards every export to the system
OpenGL library; changes only:

| Hook | Why |
|---|---|
| `glGetString(GL_EXTENSIONS)` | returns only the 8 extensions the 1999 renderer knows; the full modern list overflows its buffer (crash `0xC0000005` at start-up, Milestone 0.5 A) |
| `wglSwapBuffers` | `FPSLimit` frame cap (engine runs too fast above ~200 fps); periodic/armed back-buffer capture to `ShotGLnnnn-HHMMSSmmm.bmp` (the 1999 renderer's own `shot` returns garbage) |
| `wglMakeCurrent` | `Offscreen=1`: render into an FBO (blitted to the window at each swap) so tests work on an invisible desktop, where the window owns no pixels |
| `glTexImage2D` | counts level-0 uploads by size → `wotgl32.log` (evidence of the real texture size reaching the GPU) |

Settings (`wotgl32.ini` next to the DLL, section `[wotgl32]`): `FPSLimit` (default 120, 0 = off),
`CaptureEveryMs` (0 = off), `Offscreen`, `OffscreenWidth`, `OffscreenHeight`.

MIT License — Copyright (c) 2026 Wheel of Time Community Mod contributors. Permission is hereby
granted, free of charge, to any person obtaining a copy of this software and associated
documentation files, to deal in the software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies,
subject to including this notice. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.
