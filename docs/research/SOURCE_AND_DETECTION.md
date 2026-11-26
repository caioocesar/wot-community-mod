# Holding the Source, magical detection and circles (Milestone 4.5, Track C)

Updated 2026-10-22. Labels: VERIFIED / LIKELY / UNKNOWN; LORE (supported by the books) vs ADAPTATION
(deliberate gameplay choice).

## States

| State | How | Effects |
|---|---|---|
| Released | start; `Q`; leaving a circle by releasing | no aura, signature 0 (only a fading flare of the last weave, 1.5 s), cannot offer/accept/lead a link; tied-off weaves keep running |
| Embracing | the moment the Source is taken (Q or any weave) | 0.6 s visual transition: HUD "EMBRACING THE SOURCE", the AssetPipeline weave flare at the hands; no delay before the weave (no balance reason found for one) |
| Holding | after embracing | aura (saidin/saidar), signature 35 %, can link; **no drain for holding** - Power is spent only by weaves |
| Linked | accepted an offer (needs Holding) | signature 50 %, the leader directs the flows |
| Exhausted | burnout/backlash (unchanged rules) | signature 10 %, the Source out of reach |
| Interrupted | the hold or the link ended without the player asking | HUD message for 2.5 s ("THE LINK WAS BROKEN - YOU STILL HOLD THE SOURCE") |

Auto-embrace on casting is kept (owner's wish). Weaves that need the Source held: the **Fire Stream**
ends when the Source is released (M4.1 rule). Tied-off weaves - Air Shield, Spirit Ward, Water Bind,
Light Orb - run to their timer (LORE: weaves can be tied off).

## Magical signature (ADAPTATION)

`ChannelerInfo.MagicSignature()` (server, 0..1): Holding 0.35, Linked 0.5, Exhausted 0.1; a weave adds a
flare of 0.6 decaying over 3 s (0.4 over 1.5 s if the Source was released right after); a ter'angreal
use 0.3 over 2 s; a held Fire Stream +0.25. Replicated as `SigLevel`.

## Who can sense it

LORE: in the books only channelers sense channeling - a man senses saidin being woven near him, a woman
saidar (and Forsaken/Black Ajah are channelers). Trollocs have no such sense; the books do not
establish that Myrddraal sense channeling.

ADAPTATION (`CoopGame.SenseRange`): the co-op waves contain Trollocs, Myrddraal and Mashadar - no enemy
channeler. Without an adaptation nothing would ever sense the players, so **Myrddraal sense either half
of the Power being wielded within 2600 units x signature** (holding alone: ~910 units; casting: ~2400).
**Trollocs and Mashadar never do** (sight and hearing only). The rule is a table per enemy class, ready
for genuine channelers (e.g. same-sex sensing) if they are ever added.

## How the AI reacts (VERIFIED)

Physical perception is the original AI, untouched. A capable enemy that senses a channeler (and is not
already fighting that player) gets the engine's own `HearNoise(signature, player)` - the original AI
(`WOT.Grunt` implements `HearNoise` in several states) turns to investigate the source, and normal
sight takes over. Per-enemy cooldown 4 s. Nothing is erased when the signature fades.

Solo test `CoopTest=m45` (Myrddraal at 1611 units and a Trolloc at 1315 units, both without line of sight):

| t | player | signature | Myrddraal | Trolloc |
|---|---|---|---|---|
| 9-14 | released | 0-10 % | WaitingIdle | WaitingIdle |
| 15-17 | holding | 35 % (reach ~910 < 1611) | WaitingIdle (not sensed) | WaitingIdle |
| 18 | casts Air Shield | 88 % (reach ~2290) | **senses: WaitingIdle -> SearchingUnNavigable** | WaitingIdle (cannot sense) |
| 22+ | released | 0 % | back to WaitingIdle (no path to the spot in this placement) | WaitingIdle |

The HUD's "SENSED" cue is the server's count of enemies sensing this player (`SensedBy`) - shown only
while it is true. LIKELY limitation: a Fade spawned off the navigation network cannot path to the
sensed spot (state `...UnNavigable`); wave Fades spawn on navigation points.

## Circles (VERIFIED, 4-player loopback `m45mp`)

* Offering a link needs the Source held: "embrace the Source before offering a link" (refused twice).
* Accepting needs it too: the offer stays open, the HUD says "[Q] Embrace the Source, then [F] Accept";
  after embracing, the accept succeeded and the circle formed (P1 + P2, both saidar).
* Releasing the Source while linked leaves the circle ("P2 releases the Source and leaves the circle");
  a two-member circle then dissolves; the remaining member **keeps holding the Source** (changed: since
  M2 a freed member dropped to released) and sees "THE LINK WAS BROKEN - YOU STILL HOLD THE SOURCE".
* Auto-embrace for a weave never joins a circle (P3 cast while an offer was elsewhere).
* Unchanged: consent, composition (a woman forms; men may not outnumber women), distance, leadership,
  exhaustion/backlash, disconnect handling (full regression `mp_m45.py`).
