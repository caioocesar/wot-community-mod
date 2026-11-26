# Fullscreen and window placement (Milestone 4, Track D1/D2)

## Findings

1. **Off-screen window (M3.3, VERIFIED on the owner's PC)**: with `UseDirectDraw=True`, WinDrv
   parks the window off-screen on this 2-monitor (secondary at negative X), 125 %-DPI desktop and
   saves the broken size back. `UseDirectDraw=False` fixes it. WoT.exe is already per-monitor DPI
   aware (embedded manifest: `True/PM`, `PerMonitor`), so windows are in physical pixels.
2. **Fullscreen crash (M3.3, owner's PC, "Critical Error in WinDrv, SetRes 640x480 fullscreen")**:
   the original fullscreen path is WinDrv's `ResizeViewport(BLIT_Fullscreen)` (an exclusive mode
   switch) - the path DirectDraw serves, which (1) turns off. Not reproducible on the invisible
   desktop: there `SetFullscreenState` simply fails and the game stays windowed (LIKELY cause:
   exclusive fullscreen without DirectDraw). The log of the owner's crash was not kept.
3. Test artefact worth knowing: a wrong `-ini=` argument (PowerShell splits `-ini=X.ini` unless
   quoted) makes the engine create a default INI named `X`, which selects GlideDrv and retries
   Glide forever, and a stray `System\WoTCoop` file even shadows the `WoTCoop` package.

## Fix (renderer, `FullscreenMode`, default 0)

`FullscreenMode=0` (borderless): a fullscreen request keeps WinDrv in its windowed path; the
renderer makes the window a borderless popup covering its monitor at the monitor's resolution - no
display mode switch, no DirectDraw, alt-tab safe. WinDrv never sees `BLIT_Fullscreen`, so its F12
toggle always re-creates the device asking for fullscreen; a request right after a borderless
device exited means "back to the window" (2 s window), which restores the saved style and size.
`FullscreenMode=1` keeps the original exclusive path. The co-op profile starts windowed
(`StartupFullscreen=False`); F12 switches.

Verified on the invisible desktop (`m4-fs-borderless`, `m4-fs-f12`): fullscreen start ->
borderless 2560x1440 at (0,0), 120 fps; F12 -> window restored; F12 -> borderless again; clean
exit. **Not yet verified on the visible desktop** (needs the owner's monitor; asked before use).
Alt+Enter is disabled by the renderer (DXGI) as before.
