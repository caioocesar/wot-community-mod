# Installation

**There is no end-user installer and no release.** This project is at the stage where the supported way
to try it is a developer working copy. This page says what exists, what the tools do to your game,
and what they never do.

## What the tools guarantee

* The original installation is **read-only** to every tool. Files are opened with `rb`; any output path inside it
  is refused (`wotaudit.inventory.ensure_safe_output`). The tools never start `WoT.exe`, `WoTEd.exe` or `UCC.exe`
  from the installation, only from the copy.
* Everything that is built or run lives in a **working copy** that `wotlab init` has verified to be
  SHA-256-identical to the installation (276 of 276 files for the GOG build 333) and then marked with
  `.wotlab-workcopy`.
* Renderer **profiles** (`wotlab profile apply <spec.json>`) are reversible: applying one first restores overwritten
  files from the installation and deletes added ones.
* The co-op **launch profile** (`wotlab coop-profile`) writes its own `WoTCoop.ini` / `WoTCoopUser.ini` and a
  launcher; your `WoT.ini` / `User.ini` are not edited.

## Steps

1. Own a legitimate copy of *The Wheel of Time*. This project does not provide or link to one.
2. Follow [building.md](building.md) sections 1-3: tests, native build (optional if you only want the
   UnrealScript), working copy, generated assets, `ucc make`.
3. `python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json` to select `WoTD3D11Drv` in the copy.
4. `python -m wotlab coop-profile` to create the co-op launcher in the copy, then start the launcher from the copy.

The result of step 2 is a game folder containing your original files plus `WoTCoop.u` (compiled from
`mod/WoTCoop`) and, after step 3, `WoTD3D11Drv.dll`. Distributing that folder would redistribute the game and is not
what this repository is for.

## Optional data

| What | Where it goes | Without it |
|---|---|---|
| HD texture overrides (`<Package>.<Group>.<Name>.png`) and `.material.ini` descriptors | `<copy>\HDTextures\` | The original paletted textures are used. **No HD or retextured art is distributed** by this project. |
| `WoTCoop.strands.bin` (from `wotlab strands`, needs external strand-set data) | `<copy>\HDTextures\` | The renderer logs `woven strands off` and the effects keep their sprites. |

## Uninstalling

Delete the working copy folder. The original installation was never touched.

## Not supported

Installing into the original game folder, patching `WoT.exe` or any shipped DLL, distributing modified copies of
game files, or bypassing any licence or copy protection. See [legal.md](legal.md).
