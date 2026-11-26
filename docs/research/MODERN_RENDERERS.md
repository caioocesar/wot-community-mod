# Modern UE1 render devices — options for Wheel of Time (2026-10-13)

Full research notes, licences and commit hashes of the inspected repositories:
`notes/modern-renderers-research.md` (shallow clones in
`<cache>\thirdparty\`, read-only, nothing built from them).

## Candidates

| Candidate | Source / licence | Targets | Textures | WoT fit | Verdict |
|---|---|---|---|---|---|
| darknovismc D3D11Drv 1.6.2 | **closed**, no licence (Kentie-derived) | UT, Unreal, Rune, Deus Ex; a "WoT" download exists | HD, HDR, AO, SSR, POM (claimed) | the only one claimed for WoT; untested (download blocked by bot protection, F) | user-side option only; never a base for our code |
| **dpJudas UT99VulkanDrv (D3D11Drv / VulkanDrv / D3D12Drv)** | **zlib**; upstream OldUnreal fork, active (2026-10-07) | UT 469, **Unreal 226 Gold** and Deus Ex configurations with their own headers | up to 16384; P8 → RGBA on CPU | WoT's interface is **Unreal-226-shaped** (VERIFIED below) → closest existing configuration | **recommended base** |
| ICBINDx11Drv (Metallicafan212) | MIT | HP2, UT 469 (Rune/DX macros unimplemented) | up to 16384, BC formats | 469-centric | second reference |
| UTGLR (Chris Dohnal) OpenGL/D3D9 | no licence, Epic headers | UT 436, Deus Ex, Rune | S3TC | reference for Rune-specific behaviour | reference only |
| Kentie D3D10Drv | no licence | Unreal, UT, Deus Ex, Rune | dds overrides | not working with WoT (M0 audit) | reference only |
| OldUnreal XOpenGLDrv | BSD-3 | 227/469 only | HD, BC | deep 227/469 coupling | not practical |
| WoT's own OpenGlDrv + our `wotgl32` shim | game binary + our MIT shim | WoT | **1024** (2048 → 1024) | works today, but blue tint and particle blend artefacts | technical stop-gap, visually rejected (`HD_TEXTURE_SUPPORT.md`) |

No open-source renderer or public C++ headers for WoT exist (LIKELY).

## WoT's render-device interface — measured (VERIFIED)

From the game's own export tables (`tools/wotaudit/abi.py`) and our probe device run:

| Fact | WoT | Unreal 226 public headers | UT 432 / Deus Ex |
|---|---|---|---|
| `URenderDevice` virtual order | no `Placeholder`; `Init, SetRes, Exit, Flush(void), Lock, Unlock, DrawComplexSurface, DrawGouraudPolygon, DrawTile, Draw3DLine, Draw2DClippedLine, Draw2DLine, Draw2DPoint, ClearZ, PushHit, PopHit, GetStats, ReadPixels, EndFlash, DrawStats, SetSceneNode, PrecacheTexture, vtblPad0..7` | same | adds `Placeholder`, `Flush(UBOOL)` |
| `FExec::Exec` of the device | pure in `URenderDevice` (device must implement it) | pure | has a base |
| `UObject` virtuals | 226 list **+ 7 Legend additions** after the destructor: `Constructed, Destructed, DeleteUObject, AttachDestroyObserver, DetachDestroyObserver, NotifyDestroyObservers, SubjectDestroyed` | — | — |
| `sizeof` UObject / USubsystem / UTexture | 40 / 44 / 192 | 40 / 44 / 192 | — |
| `sizeof` URenderDevice / UViewport / UClient | 184 / 244 / 164 | 168 / 228 / 140 | — |
| `URenderDevice::Viewport` offset | 0x34 | 0x34 | — |
| `FTextureInfo` (USize@48, VSize@52, NumMips@64, Mips@80) and `FSurfaceInfo::Texture@12` | **matches** (1 585 498 textures checked at run time, 0 mismatches) | — | — |
| `UViewport::ResizeViewport` | vtable slot 32; blit flags: D3DDrv `0x10`, OpenGlDrv `0x180`, `+1` fullscreen | — | — |

So WoT ≈ Unreal 226 + Legend extensions: 7 extra `UObject` virtuals (shift every virtual slot
of every class by 7), +16 bytes at the end of `URenderDevice` and `UViewport`, +24 in `UClient`.

## Porting plan (recommended): fork D3D11Drv, add a `WOT` configuration

1. Headers: start from the **Unreal 226 header set already bundled in UT99VulkanDrv**, patched
   with the measured WoT differences (7 `UObject` virtuals, sizes/flags above). These headers
   derive from Epic's public source (non-commercial terms) → keep them in a clearly attributed
   third-party folder, never relicensed; our renderer code stays zlib/MIT.
2. Import libraries for `Core.dll` / `Engine.dll` generated from the game's export names
   (`lib /def`), as other UE1 ports did.
3. Device-specific WoT details: `BLIT` flags, `Viewport` at 0x34, `Exec` implemented, the 16
   extra `URenderDevice` bytes left zero until identified.
4. Bring-up order (as in the brief): init → world geometry → HUD → textures → dynamic lights →
   particles → multiplayer client; then the mip-probe at 256/512/1024/2048 with
   `wotlab.mipclass` and the B3 comparison scenes.

Effort: LIKELY 1–3 weeks to first correct frame, longer for WoT-specific effects (ParticleSprayer
flags, coronas, fog, detail textures). Risk is now much lower than before this milestone because
the interface was measured and a device of ours already runs a full session.
