# Mouse in every menu (Milestone 4.6, Track A)

Updated 2026-10-22. Labels: VERIFIED (ran in the working copy, invisible desktop) / LIKELY / UNKNOWN.

## Audit (identifiers only, `wotaudit scan-scripts`; array sizes added to the scan for this)

* The game's menus are **keyboard menus**: `Engine.Menu` <- `WOT.menuWOT` <- `menuLong`/`menuShort` <-
  `menuMain`, `menuSinglePlayer`, `menuMultiPlayer`, `menuOptions` (the main menu's **Controls**),
  `menuConfiguration` (**Hardware**), `menuKeyboard` (Customize Controls), `menuPlayer`, `menuSlot`
  (load/save), `menuStartGame` (start server). Input arrives through the console's `Menuing` state as key
  presses (`MenuProcessInput`: Up/Down/Left/Right/Enter/Escape); `MenuTyping` and `KeyMenuing` handle text
  entry and key binding.
* The front end's console is `WOT.uiConsole` <- `WOTConsole` <- `UBrowserConsole` <- `UWindow.WindowConsole`.
  UWindow mouse handling exists only in its `UWindow` state (the server browser); the menus never get the
  mouse. `uiHUD` has a `uiMouse` for the in-game item windows, not for menus (the M4 co-op screens' hover code
  depended on it and was never verified).
* `menuWOT` keeps **every entry's screen position** (`MenuListPosX[32]`, `MenuListPosY[32]`) and the
  label/value column offsets (`LeftMenuListOffsetX`, `RightMenuListOffsetX`). Option screens hold their
  *values* in `MenuList` (labels come from elsewhere in their code). VERIFIED by logging them at 3 resolutions:
  main menu entries at (ClipX/2 - 187, ClipY/2 - 148 + 39 n), fixed-pixel font; option screens' labels at
  ClipX/2 - 160, values at ClipX/2 + 80.
* `Engine.Player` exposes `bWindowsMouseAvailable` (set by WinDrv when windowed), `bShowWindowsMouse` (writable)
  and `WindowsMouseX/Y` (the cursor in viewport pixels).

## Implementation: `WoTCoop.CoopConsole` (extends `WOT.uiConsole`, set by the co-op profile)

One layer for **all** menus - original and co-op - without replacing them:

| Input | Effect |
|---|---|
| mouse moves over an entry | selects it (only when the mouse actually moved: keyboard selection stays until the mouse moves again) |
| left click on an entry | Enter, through the menu's own `MenuProcessInput` |
| left click on an option's value | one step (Right; Left on its left 30 %); an action row whose value cannot step gets Enter (e.g. Customize Controls) |
| left click on a co-op value (`<  Saidar  >`, waves, difficulty ...) | `Change(+1)`, or `-1` on its left part; text fields start typing |
| left click while typing | commits the text (Enter), then acts on the click |
| right click | Escape (back) |
| wheel | over a value: change it; elsewhere: Up/Down |
| click outside every entry | nothing |

* Hit boxes: original menus are measured each frame from their own layout (per-entry position, entry text width
  in the menu's own font, label + value columns); co-op screens publish the rows they draw (`CoopMenu.PublishRows`).
* Pointer: windowed/borderless -> the **Windows cursor**, shown while a menu is up (`bShowWindowsMouse`), read
  every frame (`WindowsMouseX/Y`, viewport pixels; WinDrv maps client -> viewport, so 125 % DPI needs nothing).
  Fullscreen (no Windows mouse) -> a cursor drawn by the console, moved by the mouse axes (speed scales with
  resolution, `CursorSpeed`). Mouse axes in a menu are consumed: **the camera never turns**.
* Leaving a menu: capture returns to WinDrv (cursor hidden, aiming); the next 0.35 s of mouse buttons are
  swallowed so the click that closed a menu never casts a weave.
* `KeyMenuing` (binding a key) is untouched: mouse buttons can still be bound.
* Config (`[WoTCoop.CoopConsole]` in WoTCoopUser.ini): `bMenuMouse`, `bUseWindowsCursor`, `CursorSpeed`,
  `bMouseDebug` (draws the hit boxes; tests).

## Verification

* `WoTModM46.M46MouseTest` (front end, `experiments/M4.6/mouse_m46.py script`): **36/36 checks at 1280x720,
  1920x1080 and 2560x1440** - hover, keyboard <-> mouse hand-over, clicks outside, Cooperative Survival (2nd
  entry), source switch by value click, Join (address field typing, commit by clicking Back), Host (value right/
  left, wheel), right-click back through every level, original Controls (hover, Invert Mouse toggled and
  restored by clicks on its value, Customize Controls opened by click, key-binding screen hover), Hardware
  (hover only - resolution untouched), drawn fullscreen cursor moved by mouse axes, camera not turned, click
  after closing swallowed. Screenshots with hit boxes drawn: every box matches its drawn entry.
* Real window messages (`mouse_m46.py winmouse`): `WM_MOUSEMOVE`/`WM_LBUTTONDOWN` posted to the game window on the
  invisible desktop (client 1536x864 logical for a 1920x1080 viewport = this PC's 125 % scaling): the reported
  cursor follows, hover selects rows 1/3/5/7, a click opens Cooperative Survival. VERIFIED (WinDrv path).
* A menu-created listen session (`lobbysolo`, now by mouse): lobby source switch, ready, waves 5 -> 1 (four
  clicks), start, results "fight again", results "return to the lobby" - all by clicks through the console.
* Keyboard-only comparison (mouse layer off) shows the same `menuOptions.DrawValues` "Accessed None" log spam:
  pre-existing in the original front end, not caused by this layer.

## Not verified here (needs the owner's desktop)

The visible Windows cursor itself, Alt+Tab focus/capture return, real fullscreen (WoTD3D11Drv fullscreen still
crashes in WinDrv, M3.3 defect; F12 borderless is the supported mode), a second monitor, and the UWindow server
browser behind Multiplayer (its own UWindow mouse, untouched). DPI: the 125 % mapping is verified through WinDrv
messages; other scale factors use the same mapping.
