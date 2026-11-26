# Milestone 4.7.3 results - Balefire / Fogo Devastador

Date: 2026-10-23. Isolated working copy, invisible desktop, WoTD3D11Drv; multiplayer on loopback only. Design:
`docs/research/BALEFIRE_M473.md`, ADR-076; AssetPipeline beam profile ADR-158 (delivery `integrations/assetpipeline/beam_m473`).
Gallery **wot-m4.7.3**. Nothing here is ART_APPROVED.

| Item | State |
|---|---|
| Command only (`/cast balefire`, `/cast fogodevastador`, `/stop`, `/stop balefire`); no slot, unlock or key | COMPLETE, RUNTIME_VALIDATED |
| Auto-embrace with the Source released | COMPLETE, RUNTIME_VALIDATED (state 0 -> channelling) |
| Continuous drain; ends on exhaustion; never unlimited | COMPLETE, RUNTIME_VALIDATED (100 -> 20 in 4 s; "exhausted" after 5 s, after 11 s with one refill) |
| Ends on /stop, death, disconnect, end of the defence | COMPLETE, RUNTIME_VALIDATED (all four seen in the logs) |
| Ends on /release, link under another leader, stilling | in code, not exercised by a test |
| Beam stops at walls, destroys nothing | COMPLETE, RUNTIME_VALIDATED (lengths 235-2832 against the level) |
| Ordinary enemies unmade: white flash, no corpse, counted as kills, attributed | COMPLETE, RUNTIME_VALIDATED |
| Boss rule (burn 120/s, last health unmade); Mashadar immune | COMPLETE; boss RUNTIME_VALIDATED (350 -> 230 -> 206 -> 85 -> unmade); Mashadar by code only |
| Visual: thin liquid white beam, formation threads, no explosion at the hand | COMPLETE, RUNTIME_VALIDATED; look PENDING_OWNER_REVIEW |
| Replication (4 players: two at once, every client draws every beam) | COMPLETE, RUNTIME_VALIDATED (loopback) |
| Performance | measured at 1080p only (below) |
| LAN | not tested |

## Solo (`balefire_m473.py solo`, CoopTest=m473solo)

0 script errors. Source released, `/cast balefire`: embraced, opening cost (100 -> 73), beam for 4 s over the Shadowspawn, `/stop`
("stopped by the channeler", Power 20); third person `/cast fogodevastador` held until the Power ran out ("exhausted"). Three
enemies unmade, each "enemy down ... type=Balefire" with the caster's kill count. Bursts (animated WebP + strips): first-person
start / sustain / stop, third-person start / sustain, and a fixed side camera showing the whole beam.

Found and fixed in these runs:
1. The far beam vanished: 16 samples over thousands of units stepped over it. The kind-3 march is now confined to the part of each
   ray near the axis.
2. First person read as a fat cone. The beam is now thin at the hand, wider with distance (about constant on screen), and its
   first 30-110 units are faded.
3. An enemy unmade right in front of the camera filled the screen with white. The flash, column, ring and light are smaller now.
4. Enemies were unmade on the first tick, before the beam had visibly grown. Nothing is touched for the first 0.4 s.
5. `?Waves=` passed by a test was shadowed by the harness default (`?Waves=1` came first) - `m461lib.run` adds it only when absent.

## Boss rule (`balefire_m473.py boss`, CoopTest=m473boss, ?Director=1?Plan=2)

The Elite Assault's leading Myrddraal, burnt in the beam (Power kept full by the test): health 350 -> 230 -> 206 -> 85, then
unmade (`unmade=1`, no corpse). Found on the way: with a small budget (solo, Difficulty 0) the Elite Assault spawned no Myrddraal
at all although the banner promises one. The Wave Director now always spawns its leader (M4.8 fix). The test also showed a Balefire
accepted after the defence had ended (30 Power for nothing); it is now refused ("the defence is over").

## Four players (`balefire_m473.py mp`, dedicated server + 4 clients)

Server and all clients: 0 script errors. P1 and P3 cast at once, P2 a second later; P1 `/stop balefire` ("stopped by the
channeler"); P3 ran out ("exhausted"); P2 killed by the test while channelling ("the channeler fell"); P4 cast, then disconnected
("disconnected"). The client's close did not reach the server over loopback, so the server learned at its 15 s connection
timeout; the test kept P4's Power full so that only the disconnect could end the beam. 3 enemies unmade and attributed. Each client
logged the beams it received every second, with their lengths. Its own beam came by name; the others came as "(not relevant)" when
that caster's pawn was out of its view. Before the fix those beams were not drawn at all; now the beam's own replicated origin and
aim draw them.

## Performance (solo, 1920x1080, WOT_GPU_TIMING=1, FlameQuality 2)

Whole run with the beam on for about 15 s: GPU render span p50 3.50 / p95 4.63 / p99 5.03 ms. Effects pass (strands, globes,
glow, distortion, flames incl. the beam) p95 1.42 / p99 1.76 / max 2.08 ms. CPU frame average 10.7 ms (93.5 fps; the p99 of 100 ms
is the screenshot bursts). 720p / 1440p not measured for the beam; the flame volume's cost at 1440p was measured in M4.7.1
(half-resolution march, 3.8 ms p99 for the Fire Stream).

## Evidence

`<cache>\evidence\*-m473-{solo,boss,mp}` (latest), summary `private\m4_7_3\balefire.json`, gallery
`private\galleries\wot-m4.7.3` (dashboard: Evidências externas -> wot-m4.7.3).
