# C — Multiplayer — EXECUTED-PASS (loopback, one PC) (2026-10-13)

Package: `experiments/packages/WoTModC` (original) — `CGame extends giMPArena` + `CProbe`
(replicated per-player probe). Runner: `python -m wotlab mp …` (server + N clients, all
started from the working copy, logs/screenshots collected).

## Runs

| Run | Command (abridged) | Result |
|---|---|---|
| Dedicated + 1 client | `wotlab mp --mode dedicated --clients 1 --exit-after 45` | Client joined (`PostLogin #1 P1 class=WOTPawns.AesSedai`), 11 client→server RPCs received, server→client values seen (`counter` follows server ticks), clean exits (rc 0) |
| Listen host + 3 clients (**4 players**) | `wotlab mp --mode listen --clients 3 --client-classes WOTPawns.Forsaken WOTPawns.Hound WOTPawns.Whitecloak` | Server roster `humans=4`: Host:AesSedai, P1:Forsaken, P2:Hound, P3:Whitecloak (all hp100); every client's RPCs arrived; all four processes exited cleanly in 52 s |
| Dedicated + 2 clients, invisible desktop | `wotlab mp --clients 2` (hidden desktop) | `humans=2`, clean exits, screenshots captured — no window on the user's monitor |

Evidence directories: `<cache>\evidence\*-c-*` (logs, `session.json`, screenshots; not in Git).

## Verified facts

- **Dedicated server**: `UCC.exe server Arena_05?Game=WoTModC.CGame` runs headless (`netmode=1`), binds UDP 7777 (game), 7778 (query), 7779 (uplink). GameSpy master lookup fails (`master.gamespy.com` not found) — harmless.
- **Listen server**: `WoT.exe "Arena_05?Game=…?Listen"` (`netmode=2`).
- **Package distribution**: clients loaded our package via `ServerPackages=WoTModC` (copy's `WoT.ini`).
- **Replication**: server→client variables (`reliable if (Role == ROLE_Authority)`), client→server functions (`reliable if (Role < ROLE_Authority)`), probe `role=2` (SimulatedProxy) on clients; pawns of other players replicate according to relevancy (client 2 saw the host's Aes Sedai).
- **Characters**: all four playable classes selectable by URL `?Class=WOTPawns.<Class>`.
- **Mutators** are wired at runtime: server log `Base Mutator is Arena_05.Mutator0`.
- **Max players**: `MaxPlayers=6` (InitGame log); 4 simultaneous humans verified.

## Problems found and solved

1. **UE1 single-instance forwarding**: a second `WoT.exe` finds the `UnrealIsRunning` mutex, forwards its command line to the running instance and exits (rc 0) — the host then travelled to the client's URL. Fix: `-NewWindow` on every instance (UE1 launcher keyword, present in the GOG exe). Only relevant for several instances on one PC.
2. **Recovery Mode dialog**: `System\Running.ini` is the engine's "not shut down properly" sentinel; a killed/concurrent instance leaves it and the next start blocks on a modal dialog. The harness deletes it before each start (copy only).
3. **Log buffering**: the engine flushes logs in 4 KB blocks; readiness is detected by the bound UDP port instead of log text.
4. `ConsoleCommand("exit")` from a GameInfo exits a UCC dedicated server but not a listen host; the local player's console must be used.

## Not tested (UNKNOWN)

- Two physical machines over LAN/Internet, Windows Firewall prompts, NAT.
- Master-server listing (GameSpy dead; 333networks untested).
- Bandwidth/latency under real network conditions (all runs were loopback).
