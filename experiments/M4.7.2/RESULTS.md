# Milestone 4.7.2 results - multiplayer chat and slash commands

Date: 2026-10-23. Isolated working copy, invisible desktop, WoTD3D11Drv; multiplayer on loopback only. Design:
`docs/research/CHAT_AND_COMMANDS_M472.md`, ADR-075. Gallery **wot-m4.7.2**. Nothing here is ART_APPROVED.

| Item | State |
|---|---|
| Translucent chat (bottom left, fade, open panel, wrap, channel colours, opacity) | COMPLETE, RUNTIME_VALIDATED at 1280x720, 1920x1080, 2560x1440; look PENDING_OWNER_REVIEW |
| Keyboard: Enter / Escape / Up-Down history / Tab completion / wheel and PageUp/Down scroll | COMPLETE, RUNTIME_VALIDATED (the console's own KeyEvent/KeyType path) |
| Gameplay keys suspended while typing | COMPLETE, RUNTIME_VALIDATED ("1 8 v g q" typed: 0 casts, Source unchanged, camera unchanged) |
| Server-validated delivery: all, team, circle, whisper; sender from the server; 160 chars; 6 per 5 s | COMPLETE, RUNTIME_VALIDATED (4 loopback clients) |
| Slash-command registry (12 commands, aliases as data), routed to the server functions of the keys | COMPLETE, RUNTIME_VALIDATED |
| No console execution from chat | COMPLETE (no code path; `/exit`, `/cast airlance; quit`, `\| quit` refused as unknown) |
| `/cast balefire` / `/cast fogodevastador` | registered; the weave itself is M4.7.3 |
| LAN | not tested (no second machine) |

## Solo (`chat_m472.py solo|res`, CoopTest=m472solo, three resolutions)

0 script errors. Typing with the chat open: casts 0 -> 0, ChannelState 0 -> 0, behind view unchanged. Escape closed without sending.
Feedback lines: "Unknown weave 'nothing' - weaves: ...", "Unknown command /frobnicate", "Usage: /circle INVITE <player>",
"Unknown command /exit", "Unknown weave 'airlance;'", "No player called 'Nobody' here.", and the server's own refusal of
`/cast earthshockwave` with 3 Power: "Earth Shockwave: not enough power (3/26)". Captures: typing (with the caret), Tab completion
(`/ca` -> `/cast`, `fi` -> the hint "firestream fireball"), Up history, closed (fading), 12 s later (gone).
First capture set found: the open panel not in the screenshots (a shot grabs the frame already drawn - now taken 0.35 s later), long
lines cut and running over the weave bar (now wrapped and limited to the space left of it), a refusal shown twice (now once).

## Four players (`chat_m472.py mp`, dedicated server + 4 clients)

Server and all 4 clients: 0 script errors. Every plain line delivered to 4; `/team` to 4 as [team]; `/w P1 ...` from P3 reached P1
only (P3 got its copy); P2's 10 lines in one second: 6 delivered, one "too fast" notice, 4 dropped; `/w P9` answered "no player";
`/embrace` through chat took the Source on the server; `/circle invite P2` validated by the server like the key ("too far apart to
link (2419 > 1600)") and `/circle accept` then answered "no invitation pending" - the same rules, so no circle formed in this
layout (the players stand apart). Command text was never broadcast.
