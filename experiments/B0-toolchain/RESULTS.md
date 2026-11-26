# B0 — UnrealScript toolchain probe — EXECUTED-PASS (2026-10-13)

Goal: prove that our own UnrealScript package compiles with the shipped toolchain, loads in
the real game, and that its code actually executes.

## Setup

- Working copy `<cache>\workcopy` created by robocopy from the
  read-only original; `wotaudit verify-copy` → 276/276 files identical (SHA-256); marked with
  `wotlab init`.
- Copy-only config changes (`wotlab` IniFile): `[WinDrv.WindowsClient] StartupFullscreen=False`,
  1024×768 window; `EditPackages=WoTModB0` appended by `wotlab build`.
- Source: `experiments/packages/WoTModB0/Classes/B0Game.uc` (original; `extends giMPArena`).

## Steps and evidence

| Step | Command | Result |
|---|---|---|
| UCC available headless | `UCC.exe help` (in the copy) | Commandlets: `batchexport`, `conform`, `make`, `master`, `masterserver`, `mergedxt`, `server`, `updateserver`, `HelloWorld`. `UCC.log`: `Base directory: <cache>\workcopy\System\` (no registry redirect to `D:`) |
| Compile (1st try) | `python -m wotlab build experiments/packages/WoTModB0` | Real semantic error: `Unrecognized member 'Name' in class 'PlayerPawn'` — this engine build does not expose `Object.Name` to script |
| Compile (fixed) | same | `Success - 0 error(s), 0 warnings`, 0.7 s; `WoTModB0.u` 2,173 bytes; our parser: class `B0Game` super `WOT.giMPArena`, functions `PostBeginPlay`, `Timer`, imports `Core`, `Engine`, `WOT` |
| Load + execute in game | `python -m wotlab run --label b0-standalone -- "Arena_05?Game=WoTModB0.B0Game" -nosound` | `WoT.exe` (GOG build) ran 9.0 s and **exited itself via our code**, return code 0 |

`WoT.log` lines written by our code:

```
ScriptLog: WOTMOD-B0: B0Game.PostBeginPlay executed; map=Aridhol Awakens netmode=0
ScriptLog: WOTMOD-B0: tick 1 … tick 7
ScriptLog: WOTMOD-B0: requesting screenshot from Arena_05.AesSedai0
ScriptLog: WOTMOD-B0: requesting exit
```

Screenshot `b0-standalone-Shot0000.png` (evidence dir
`<cache>\evidence\20261013-195715-b0-standalone\`, not in Git):
Arena_05 interior, software renderer 1024×768, Aes Sedai HUD (health 100, dart ter'angreal ×25),
and our HUD message **"WOTMOD-B0: custom UnrealScript is running"** top-left. Reviewed visually.

## Conclusions

- **VERIFIED:** new packages compile against WoT's packages with the shipped `UCC make`,
  subclassing WoT game classes works, the GOG `WoT.exe` loads a game type from our package via
  the URL (`?Game=Pkg.Class`), and our code runs (logging, timers, `ClientMessage`,
  `ConsoleCommand("shot")`, `ConsoleCommand("exit")`).
- Runs are fully automatable: the probe takes its own screenshot and quits; `wotlab run`
  enforces a hard timeout and collects `WoT.log` and screenshots.
- No original package or the original install was modified.
