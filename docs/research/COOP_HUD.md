# Cooperative Survival HUD and first-person feedback (Milestone 4, Track A5/A6, B3)

The M3.3 HUD was one line of small text; the owner could not tell when they held the Source, how
much Power was left or what a key did. M4 replaces it (`mod/WoTCoop/Classes/CoopHUD.uc`).

## Art and text

* All art is original and procedural (`tools/wotlab/coopui.py`, regenerated at every build):
  dark modulated panels with a stone/vellum grain, restrained pale-metal frames with interlaced
  thread knots in the corners, an ornamental divider, a woven bar fill (two threads twisting), a
  chamfered ability socket, 16 line-art icons (lance, shield, shockwave, bind, circle, source,
  Shadowspawn, crown, link, host, fallen, ready, heart, hourglass, saidin and saidar emblems), the
  first-person vignette and edge-thread strips, a cursor.
* Text: two SIL Open Font License faces (Cinzel for titles, EB Garamond for text) rasterised into
  six glyph atlases; `CoopFont` draws glyph by glyph with `Canvas.DrawTile`, so text scales with
  the screen (the engine's bitmap fonts do not). Fonts stay in the private cache; only metrics
  classes are generated at build time.
* Blend rules: translucent for glows/text/line art, modulated for darkening, DrawColor tints the
  white art (source colours: saidin 255/227/198, saidar 255/247/249).
* Scale: reference layout 1920x1080, scale = height/1080 x `HUDScale` (User INI, 0.7-1.6).
  Verified at 1920x1080 and 2560x1440 (invisible desktop); 1280x720 uses the same code path
  (owner review).

## Layout (information hierarchy)

| Where | What |
|---|---|
| top centre | wave banner: WAVE n OF N + Shadowspawn remaining / PREPARE or RESPITE + countdown / LOBBY + ready count |
| centre, briefly | announcements: WAVE n, WAVE REPELLED (3 s) |
| top left | party frames (up to 4): source emblem, name (fitted), host / link / leader crown / ready marks, health and power bars, "Fallen" |
| bottom centre | state line (SAIDAR - HOLDING THE SOURCE, LINKED - X DIRECTS THE FLOWS, YOU LEAD A CIRCLE OF N - x2.0, EXHAUSTED 2.4s, THE SOURCE IS RELEASED - [Q] EMBRACE), power bar with emblem and numbers, six ability slots: icon, key (from the player's real bindings via KEYNAME/KEYBINDING), cost (red when unaffordable), cooldown overlay with seconds, glow when active/just cast |
| bottom left | health bar; Air Shield bar with seconds left (flashes when it absorbs) |
| centre-lower | offer to link: "X OFFERS TO LINK - [F] Accept [V] Decline" |
| full screen | fallen: darkened view, YOU HAVE FALLEN, the cause (Slain by a Trolloc / Consumed by Mashadar), when you rise; victory/defeat banner, then the results screen |
| on demand | F1 controls panel (also shown once before the first wave) |

Replicated numbers that drive it (`ChannelerInfo`, server-computed, small): cooldowns and their
full length per slot (tenths of a second), shield and exhaustion time left, health, cast / hit /
absorb serials (the client reacts to a change), death cause, per-player statistics.

## First-person feedback

See `ONE_POWER_VISUAL_IDENTITY.md` §7: edge glow and threads in the source's white, motes at the
hands, activation flare, release, cast burst, hit marker, Air Shield currents and absorb flash.
Nothing is drawn in the central 55 % of the view.

Evidence: `m4-ui-saidar`, `m4-ui-saidin`, `m4-ui-look`, `m4-mp-vfx2`. Artistic acceptance:
**pending owner review**.
