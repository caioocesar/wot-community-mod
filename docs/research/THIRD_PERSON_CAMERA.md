# Third-person camera (Milestone 4.6.1)

Updated 2026-10-23. Camera feel: **PENDING_OWNER_REVIEW**. ADR-063. Captures: gallery **wot-m4.6.1**, section 3.

## Audit (what existed)

* Engine: `PlayerPawn.BehindView` (console `behindview 1`) and `CalcBehindView` - a rigid, centred view at a fixed distance
  with a simple trace. No key bound, no menu entry; WoT's `WOTPlayer` overrides neither `PlayerCalcView` nor `CalcBehindView`
  (identifier scan). WoT's own `NextView`/`PrevView` (keys `=`/`-`) are zone views, not a camera.
* Co-op: the test scripts used `behindview 1`; the effects already distinguish first person (`!bBehindView && ViewTarget == None`).
* Verdict: no user-accessible third-person mode -> implemented.

## Implementation

* `CoopAesSedai` / `CoopForsaken` (WoTCoop): subclasses of the game's channeler classes, spawned by `CoopGame.Login`; only
  `PlayerCalcView` is overridden - in behind view (and not watching someone else) it asks `CoopHUD.ShoulderCamera`. Everything
  else is the original class (mesh, skins, inventory, rules); the engine still sees its behind view (pawn drawn, no first-person
  hands), so every existing first/third-person rule keeps working.
* `CoopHUD.ShoulderCamera`: pivot at the eyes (height eased, horizontal exact so the aim stays true), a box trace (8 units) to the
  shoulder (24 units to the side), then back by the distance; a hit pulls the camera in at once, free space lets it out eased.
  Very close (< 45 units) the player is drawn see-through, locally. Rotation = the view rotation (no lag on aim).
* `ToggleCamera` (key **V**): not while dead or spectating; a short label says which view and which key. Decline a link moved
  from V to **N**. F1 lists the key.
* Aim: unchanged and server-authoritative - the weaves leave from the eyes along the view. In third person a small marker shows
  where that aim lands when it is visibly off the screen centre (near walls, the shoulder offset). The camera can see a little
  round corners; it cannot make a weave go there.
* Settings: Cooperative Survival > **Controls** (`CoopMenuControls`, globalconfig in the co-op user ini): key (capture by
  keyboard or mouse button), distance 60-260 (140), shoulder right/left/centred, smoothing off/soft/medium/tight;
  "restore camera defaults". Sensitivity is the game's own mouse setting (Controls of the original menu).
* Multiplayer: purely local; nothing replicated. Other clients see the same pawn and effects.

## Camera / VFX alignment

| Effect | First person | Third person |
|---|---|---|
| Weave formation | focus below the crosshair, hands below the view | beside the right shoulder at chest height (CoopPresent.FocusTP) |
| Air Shield | gesture only; lattice hidden from the owner | lattice round the body (M4.6) |
| Bind thread | from the focus | from the event origin (the caster) |
| Fire Stream | threads stretched along the flame, no root cone | cone at the hands + helix along the stream |
| Light Orb | shoulder-adjacent, dimmed near the crosshair | same position, full opacity |

## Validation (invisible desktop, loopback)

`CoopTest=m461camera` (`experiments/M4.6.1`): courtyard, a lance cast in third person, the passage, backed against two walls
(distance 140 -> 26 / 13, no clipping), left shoulder, far (230), looking down/up, back to first person. MP campaign (13 scenarios)
with the subclasses: see RESULTS. Not testable here: the feel with a real mouse on the owner's desktop.
