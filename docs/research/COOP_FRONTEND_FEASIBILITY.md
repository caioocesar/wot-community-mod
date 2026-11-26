# Cooperative frontend feasibility (Milestone 3.3, Track D)

Bounded investigation + a small prototype, not a lobby. Evidence comes from the identifier-level
script scan (`python -m wotaudit scan-scripts`, `classes` — names, signatures and counts only;
no script text was read) and from a driven in-game test in the working copy.

## 1. Original menu architecture (VERIFIED from identifiers)

* The game's menus are **UnrealScript actors on the old Unreal 1 `Engine.Menu` system**, not
  UWindow and not native code: `Engine.Menu` <- `WOT.menuWOT` (abstract; layout, fonts, help
  panel) <- `menuLong` / `menuShort` <- concrete screens: `menuMain`, `menuSinglePlayer`,
  `menuMultiPlayer`, `menuStartGame` (abstract) <- `menuStartArenaServer`,
  `menuStartBattleServer`, plus load/save/options/keyboard screens.
* Navigation: each screen's `ProcessSelection()` (bool) spawns the next screen (`menuMain` has 4
  spawn calls, `menuMultiPlayer` 3); `menuLong.StartMap(string Map, optional bool bMultiPlayer)`
  starts a level. Entries are the localized arrays `MenuList[]` / `HelpMessage[]` with
  `MenuLength` and a 1-based `Selection`.
* `menuStartGame` holds `GameClass: class<giWOT>` and `GameType: giWOT` — the server screens are
  parameterised by a game class. `WoTCoop.CoopGame` extends `giMPArena` <- `giMP` <- `giCombatBase`
  <- `giWOT`, so it is a valid `GameClass`.
* The main menu is opened by the HUD: `Engine.HUD.MainMenuType: class<menu>`; the front end uses
  `WOT.MenuHUD` (`CreateMenu`), gameplay uses `MainHUD`; `PlayerPawn` has `exec ShowMenu()`.
* The front end level is `[URL] LocalMap=WheelOfTime.wot`; its game is `WOT.giEntry`.
* UWindow (`UWindow`, `UBrowser`, `WoTBrowser`) exists only for the server browser and the
  console (`uiConsole` extends `WOTBrowser.WOTConsole`); no `UMenuModMenuItem`-style mod hook
  exists (that is Unreal Tournament's), so there is **no data-driven way to list a new game type**
  — the menu classes must be subclassed.
* Native UI dependencies: none found for the menu flow (all `menu*` classes are script classes;
  only `Engine.Menu` is native-flagged for its base fields).

## 2. Prototype (implemented in `mod/WoTCoop`)

| Class | Extends (original) | Change |
|---|---|---|
| `CoopMenuMain` | `WOT.menuMain` | appends one entry "Cooperative Survival" (index `MenuLength+1`); that entry opens `CoopMenuStartServer`; every other entry -> `Super.ProcessSelection()` |
| `CoopMenuStartServer` | `WOT.menuStartArenaServer` | `GameClass = CoopGame` (the original arena server screen and its start logic) |
| `CoopMenuHUD` | `WOT.MenuHUD` | `CreateMenu`: replaces the `menuMain` the original creates by `CoopMenuMain` (keeps owner/player/parent) |
| `CoopEntryGame` | `WOT.giEntry` | `HUDType = CoopMenuHUD` |

No game file changes: the front end is selected with the working copy's URL/INI (e.g. starting
`WheelOfTime.wot?Game=WoTCoop.CoopEntryGame`, or `[URL] LocalMap` with that option).

## 3. Test (results: see §5)

`experiments/packages/WoTModM33/Classes/M33MenuTest.uc` (a `CoopEntryGame` with a driver, run on
the invisible desktop): `ShowMenu` -> screenshot -> select the appended entry through the menu's own
`ProcessSelection` -> screenshot of the server screen -> `StartMap` (original `menuLong` code) with
the co-op URL -> the co-op game must start (`WOTMOD-COOP: InitGame`).

## 5. Result (VERIFIED in the working copy, 2026-10-15, evidence `evidence\*m33-menu-test`)

1. First attempt: `MainMenuType` alone is NOT used by `MenuHUD.CreateMenu` - the original creates
   `WOT.menuMain` by a fixed class (measured: the menu after `ShowMenu` was `WOT.menuMain`). Fixed by
   overriding `CreateMenu` in `CoopMenuHUD` and replacing the created menu.
2. Second run: `ShowMenu` -> `CoopMenuMain` with 8 entries, the appended one at index 8; the
   screenshot shows "Cooperative Survival" under the original entries, in the original font and
   layout. Selecting it through the menu's own `ProcessSelection` opened `CoopMenuStartServer`
   (`GameClass = WoTCoop.CoopGame`); its screenshot is the original arena server screen (map list,
   limits, server name, passwords, dedicated server).
3. `StartMap` (original `menuLong` code) loaded `Arena_05?...?Game=WoTCoop.CoopGame`;
   `CoopGame.InitGame` ran and the co-op session started (Prepare phase, HUD events).
4. Not yet done: the server screen still shows the arena title and arena-only fields (kills to win,
   time limit); the test hook started a standalone game (no `?Listen`), so the original "start"
   item of the server screen (listen/dedicated) was not exercised; keyboard/mouse navigation
   was not tested (invisible desktop); no join flow.

Conclusion: **an integrated menu entry is feasible without a launcher and without changing game
files** (subclasses + an opt-in front-end game type).

## 4. Milestone 4 plan (proposal)

1. Front end: ship `CoopEntryGame` as an opt-in INI profile (`wotlab profile`), keep the original
   front end as default; verify the appended entry draws within the original layout at 640x480 ..
   2560x1440 and with keyboard/mouse navigation (owner test on the visible desktop).
2. Server screen: map list restricted to co-op-capable maps; options page for waves, difficulty,
   respite, max players (4), source selection per player.
3. Join: reuse the original multiplayer/join flow and the UBrowser LAN tab (CoopGame already
   reports as an arena game type); add game-type filtering to the browser list.
4. Player configuration: saidin/saidar choice (today `?Source=` URL option) as a menu screen.
5. In-game menu: `CoopHUD.MainMenuType` -> the same `CoopMenuMain` for leave/disconnect/settings.
6. A launcher only if a blocker appears (none found).
7. Real LAN test with two machines before any claim of network compatibility.

## 6. Milestone 4 — implemented front end, lobby and launch profile (VERIFIED in the working copy)

Journey without console commands: `Play Cooperative Survival.cmd` -> original main menu with
"Cooperative Survival" -> **Cooperative Survival** screen (Host a game / Join a game / your
channeler saidin|saidar with both emblems / your name) -> **Host a game** (map, players 1-4,
difficulty Easy/Normal/Hard, waves 1-10, Mashadar in the last wave on/off, local-network hosting
on port 7777, "Create the lobby" = listen server) or **Join a game** (address typed in the menu,
connection progress and failures from the engine's progress messages, a 12 s "no answer" message)
-> **lobby** in the level (four player cards: emblem, name, source, ready, host mark; your source
and readiness; host-only difficulty/waves/Mashadar/start; walk the ruins and come back with F2;
leave) -> Prepare -> waves -> victory/defeat -> **results** (per player: kills, damage, damage
turned aside, falls, weaves; host: fight again / return to the lobby) .

| Class | Role |
|---|---|
| `CoopMenu` (menuLong) | base: the game's menu input (keys, typing), our art; mouse hover/click when the HUD cursor (`uiHUD.Mouse`) exists |
| `CoopMenuCoop`, `CoopMenuHost`, `CoopMenuJoin` | front-end screens; choices kept in the co-op User INI |
| `CoopMenuLobby`, `CoopMenuResults` | in-level screens opened by `CoopHUD` (lobby phase, 3 s after the end) |
| `CoopGame` phase 5 (Lobby) | server state: `ChannelerInfo.bReady/bHost`, `CoopState.HostName/Difficulty/ReadyCount/bMashadar` |

Server rules: a player changes only their own source (lobby only) and readiness; only the host
(listen server: the local player; dedicated: the first player, then the next one when the host
leaves) changes difficulty/waves/Mashadar, starts (refused until everyone is ready) and chooses
retry/lobby. Names are made unique (`P1_2`). Waves scale with the players actually present
(1: 0.45, 2: 0.65, 3: 0.85, 4: 1.0 of the base size) and the difficulty (0.7 / 1.0 / 1.3);
blows on players x0.6 / 1.0 / 1.35; Easy keeps the strong Trollocs out.

Launch profile (`python -m wotlab coop-profile`): `System\WoTCoop.ini` + `System\WoTCoopUser.ini`
created from the player's own files (which stay untouched), started with `-ini= -userini=` (both
supported by Core.dll): WoTD3D11Drv for all three render device keys, `UseDirectDraw=False`,
windowed at the largest 16:9 size fitting the primary monitor's work area, the co-op front end as
`LocalMap`, co-op key bindings (Q source, 1-5 weaves, LMB lance, C link, F/V accept/decline,
Z leave circle, R rise, F1 controls, F2 lobby/results, F7 look, F8 moon), moonlight 0.20.

Evidence: `m4-menu-host` (menus -> listen lobby -> match -> results -> fight again -> results ->
lobby), `m4-menu-join` (unreachable address -> error on screen), `m4-menu-join-ok` (dedicated
lobby joined from the menu), `m4-mp-lobby` (four players: refusals, host options, ready, start,
results, back to the lobby, a player leaving, host hand-over). Not verified: mouse in the menus
(no input on the invisible desktop; owner test), LAN between machines, LAN discovery (not offered:
the game's LAN browser lists arena servers, not lobbies).
