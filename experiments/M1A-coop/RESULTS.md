# Milestone 1A — Cooperative survival prototype — results (2026-10-13)

Package: `mod/WoTCoop` (original work; compiled with the shipped `UCC make`, 0 errors / 0
warnings). Map: `Arena_05` (Aridhol). All runs in the working copy, SoftDrv, every game window
on the invisible desktop. Evidence: `<cache>\evidence\*-m1a-*`
(server/host/client logs, client screenshots, `session.json`).

**Scope of validation: loopback only (one PC). No test between separate machines was run, so
nothing here proves LAN/Internet play.**

## Runs

| Run (evidence folder suffix) | Setup | Result |
|---|---|---|
| `m1a-waves-final` | dedicated `UCC server` + 4 clients (2 × AesSedai saidar, 2 × Forsaken saidin), `?CoopTest=waves?Waves=3` | **PASS** — 3 waves (3/5/7 spawned, Trolloc tiers + a Myrddraal leading the last), wave completion → respite → next wave → **Victory**; P2 killed in wave 2 stays down (fire pressed every second on the client, no respawn) and is **revived at the respite**; clients take real damage from the AI (hp 60–85); casts from clients validated and paid server-side (`cost=10` saidar / `13` saidin for the Air lance); all 4 clients exit with code 0 |
| `m1a-defeat` | dedicated + 4 clients incl. Hound/Whitecloak as non-channelers | **PASS** — all players down during wave 1 → **Defeat**; non-channelers get `source=none` |
| `m1a-listen3` | listen server (host AesSedai) + 3 clients | **PASS** — same phase flow to Victory; host runs only its own client script; clients exit 0 |
| `m1a-circle-final` | dedicated + 4 clients (P1, P2 women; P3, P4 men), `?CoopTest=circle-decline-P4` | **PASS** — every case below |

Circle scenario (actions are real console commands typed by each client's script →
`CoopHUD` exec → replicated server function; server log lines quoted in short):

| t | Action | Expected | Observed |
|---|---|---|---|
| 6 | P1 `circle invite P2`; P2 `circle accept` | woman forms a link with consent | `circle formed by P1`, `members=2 women=2` |
| 7 | P3 `circle invite P4` | two men cannot link | `rejected: a link must be formed by a woman` |
| 8 | P1 `circle invite P3`; P3 accepts | 2 women + 1 man valid | `members=3 women=2 men=1` |
| 9 | P4 `circle cast` | not a leader | `cast refused: only a circle leader can direct the circle's flows` |
| 10–12 | P1 `circle cast` ×3 | shared cost, boosted damage, cadence respected | 2 casts: `shared cost 29 paid by P1:9 P2:9 P3:9`, `circle lance damage=60 (members=3)`; 1 `not ready (no power spent)` |
| 11 | P2 `weave lance` while linked | refused | `linked: the circle leader controls this channeler's flows` |
| 13 | P2 `circle leave` | circle continues with 1 woman + 1 man | `members=2 women=1 men=1` |
| 15 | P2 `weave lance` | free again | `cast ok by P2 cost=10` |
| 16 | server kills P3 (member death) | removed → too small → dissolved | `circle member P3 died`, `dissolved: a circle needs at least two channelers` |
| 18 | P1 invites P2 again | new circle | formed |
| 20 | P4 `circle invite P1` | a man cannot form a link | `rejected: a link must be formed by a woman` |
| 21 | P1 `circle release` | leader dissolves | `dissolved: released by the leader P1` |
| 23–24 | P1 invites P2 (accepts) and P4 (**declines**) | consent can be refused | `P4 declined the link with P1` |
| 25 | P2's client disconnects | member removed at logout | `circle member P2 disconnected`, dissolved, `Logout P2` |
| 26 | P1 invites P4 (accepts) | 1 woman + 1 man valid | `women=1 men=1` |
| 28 | server kills P1 (leader death) | dissolved | `dissolved: the leader died` |

HUD: client screenshot (`m1a-waves2/Shot0001.png`) shows the overlay — phase, countdown,
alive, kills, last event and the `Saidar [##########] 100/100` power bar.

## Bugs found and fixed during the runs

1. `State` and `Event` are reserved/used identifiers in UnrealScript → renamed.
2. Test timeline started before all clients joined → scenario clock starts when 4 players are in.
3. `weave lance` matched the circle lance (subclass, `IsA`) → exact class match.
4. Circle cast paid its cost when the launcher was still on cooldown → readiness checked first.
5. On a listen server, remote players' pawns also have a `Player` (a NetConnection), so the
   client script ran for them on the host → local ownership now requires a `Viewport`.
6. The host executed the client-exit step and ended the session early → only real clients exit.

## Not yet validated / known gaps

- **Weave hits during waves**: casts were validated and paid, but in this scenario no Lance hit
  was logged (spawn points are 600–3000 units away, mostly behind geometry; the server aims at
  the nearest enemy without a line-of-sight check). Weave damage itself was verified in
  Milestone 0.5 E (25 per hit, replicated). Circle-lance damage on a target: **not observed**.
- Respawn refusal: the dead client's `fire` did not respawn it during the wave (observed), but
  our `RestartPlayer` refusal log never fired — the engine's dying state did not call it within
  the test window. The rule holds in practice; the code path is UNKNOWN.
- Real network (two machines, NAT/firewall), more than 4 players, late join during a wave with a
  full server, bots, balance, art/VFX for the new weaves (they reuse the fireball look), leader
  hand-over, range limits.
