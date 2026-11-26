# Building

Everything below was executed on 2026-11-26 from a clean copy of this tree (Windows 11 Pro,
Python 3.12.10, Visual Studio 2022). Steps that need the proprietary game say so.

## 0. Layout of your machine

Nothing is hard-coded. Two environment variables decide where things live
([`tools/wotpaths.py`](../tools/wotpaths.py)):

| Variable | Meaning | Default |
|---|---|---|
| `WOT_GAME_DIR` | Your own installation of the game. Read-only: the tools never write there. | `C:\GOG Games\The Wheel of Time` |
| `WOT_CACHE_DIR` | Working copy, build output, third-party clones, evidence. Must be **outside** this repository (the build refuses to write inside it). | `~\wot-community-mod-cache` |
| `WOT_STRANDS_DIR` | Optional external strand-set data (not published). | `<cache>\strand-sets` |

Run every tool with `PYTHONPATH=tools` (PowerShell: `$env:PYTHONPATH = "tools"`).

## 1. Python tools and tests (no game needed)

```powershell
python -m venv .venv ; .\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
python -m unittest discover -s tests -t .
```

Expected: `Ran 140 tests ... OK`. The HLSL tests need Windows' `d3dcompiler_47.dll` and are skipped elsewhere
(on other systems those tests skip). Static checks used by CI:

```powershell
python -m wotaudit.repoguard --all        # no proprietary content, size/type limits, own-script header
python scripts/check_public_tree.py       # secrets, machine paths, broken relative links
```

## 2. Native code (needs MSVC x86 and the game's DLL export names)

Prerequisites:

* Visual Studio 2022 (or Build Tools) with the **x86** C++ toolset and a Windows SDK.
* A clone of the upstream renderer **at the pinned commit**, inside your cache:

```powershell
git clone https://github.com/dpjudas/UT99VulkanDrv "$env:WOT_CACHE_DIR\thirdparty\dpjudas-UT99VulkanDrv"
git -C "$env:WOT_CACHE_DIR\thirdparty\dpjudas-UT99VulkanDrv" checkout a29e9ac0df1c60ad302d91bc3a51ab026c1a307c
```

* A verified working copy of the game (section 3), because the build generates `Core.lib` and `Engine.lib`
  from the **export names** of the copy's `Core.dll` and `Engine.dll` (`<cache>\workcopy\System`).

```powershell
python native/build.py wotd3d11drv    # -> <cache>\build\wotd3d11drv\WoTD3D11Drv.dll   (632,832 bytes on 2026-11-26)
python native/build.py wotgl32        # -> <cache>\build\wotgl32\opengl32.dll          (153,600 bytes)
python native/build.py wotprobedrv    # -> <cache>\build\wotprobedrv\WoTProbeDrv.dll   (135,680 bytes)
```

What `wotd3d11drv` does (see [architecture.md](architecture.md#3-the-engine-abi-facts-the-renderer-depends-on)):
verify the clone's commit, copy Epic's `Core/Inc` and `Engine/Inc` into `<cache>\build\wotd3d11drv\sdk`,
apply two anchored header patches, generate the import libraries, compile all `*.cpp` with
`/Zp4 /Zc:wchar_t- /DUNREALGOLD /DWOT` and link against `d3d11`, `dxgi`, `d3dcompiler`.
It prints `built <path>` on success and exits non-zero otherwise.

## 3. The working copy and the UnrealScript packages (needs the game)

```powershell
# 1. copy your installation (read-only source); the copy is the only place anything is built or run
robocopy "$env:WOT_GAME_DIR" "$env:WOT_CACHE_DIR\workcopy" /E /COPY:DAT /R:0

# 2. verify it byte for byte against the install and mark it as the working copy
python -m wotlab init                      # expect: "marked ... as working copy (276 files verified)"

# 3. generate the mod's textures and HUD atlases (needs the OFL fonts, see below)
python -m wotlab.coopui "$env:WOT_CACHE_DIR\assets"

# 4. compile the mod with the game's own UCC
python -m wotlab build mod/WoTCoop --assets "$env:WOT_CACHE_DIR\assets"
```

Step 4 printed `Success - 0 error(s), 0 warnings` for all 73 classes. A first build prints three
"Can't find file 'WoTCoop.u'" warnings because the package does not exist yet; they are harmless.

**Fonts.** `coopui` bakes glyph atlases from Cinzel and EB Garamond (SIL OFL). Put
`cinzel/Cinzel-VF.ttf` and `ebgaramond/EBGaramond-VF.ttf` under `<cache>\materials\fonts\`.
They are not included here.

**Game edition.** The `276` file count and every measurement refer to the GOG release, build 333.
Other editions have not been examined; `wotlab init` will tell you if your copy differs from the install,
but it cannot tell you whether the mod works on another edition.

## 4. Running (developer flow)

```powershell
python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json   # installs WoTD3D11Drv in the copy
python -m wotlab coop-profile                                               # own INIs + launcher, your settings untouched
```

The profile's `{CACHE}` placeholder resolves to `WOT_CACHE_DIR`; copy `WoTD3D11Drv.dll` to where the profile
expects it (`<cache>\build\wotd3d11drv\`). Multiplayer regressions and captures live under `experiments/`
and drive the game on an invisible desktop; they need the game and a GPU and are **not** part of CI.

## 5. Troubleshooting

| Symptom | Cause |
|---|---|
| `MSVC (vcvarsall.bat) not found` | The x86 C++ toolset is not installed under `%ProgramFiles%\Microsoft Visual Studio\<year>\<edition>` |
| `... is not at the pinned commit` | The third-party clone is on another commit; check out `a29e9ac...` |
| `refusing to build inside the repository` | `WOT_CACHE_DIR` / `--out` points inside this checkout |
| `copy is not identical to the original; not marking it` | The copy differs from the install (partial copy or edited files). Re-run `robocopy` without exclusions. |
| `ModuleNotFoundError: wotpaths` | `PYTHONPATH=tools` is not set |
