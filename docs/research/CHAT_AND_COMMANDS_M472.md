# Multiplayer chat and slash commands (Milestone 4.7.2)

Updated 2026-10-23. ADR-075. Results: `experiments/M4.7.2/RESULTS.md`; gallery **wot-m4.7.2**. Art: PENDING_OWNER_REVIEW.

## The chat

* **Where**: bottom left, just above the health block; never wider than the space left of the weave bar (it wraps long lines at
  spaces), 8 rows, newest at the bottom. Closed: the last lines stay 10 s on a faint strip and fade over 2 s. Open: a darker panel
  (`/chat opacity 0.2..1`, kept in the co-op user ini as `ChatOpacity`), the line being typed with a caret, the completion hint.
* **Channels and colours**: everyone (plain), `[team]` (green), `[circle]` (the Source's colour), `[whisper]` (violet), system and
  command feedback (grey), waves and match events (amber), circle events (pale blue). The game's own broadcasts (joins, circles,
  links) and every wave announcement land in the log too; a refused weave's reason (from a key or a command) appears once.
* **Keys** (CoopConsole state `CoopChat`): **Enter** opens (in play, no menu), **Enter** sends, **Escape** closes without sending,
  **Up/Down** walk the last 16 lines sent, **Tab** completes (commands, weave names after `/cast`, player names after `/w` and
  `/circle invite`; several matches are listed as a hint), **mouse wheel / PageUp/PageDown** scroll the log. While open every key
  press belongs to the chat - nothing reaches the game's bindings (typing 1, 8, V, G, Q casts, lights, turns, uses, releases
  nothing); key releases still pass (a movement key held when it opened is let go) and the mouse still aims. The key that
  closes it fires nothing (the 0.25 s guard the menus already use).

## Networking (server-authoritative)

`ChannelerInfo.ServerChat(Msg, Channel, To)`: the sender is the server's own record of that player (never a name sent by the
client), at most 160 characters, at most 6 messages per 5 s (then one "too fast" notice, the rest dropped), delivered by the server
to the channel's audience through `ClientChat` on each recipient's own ChannelerInfo (reliable, owner-only): everyone, the defenders,
the sender's circle, one player (the sender gets a copy "to X"). A whisper to a name not present answers "no player called ...".
Disconnected players simply have no ChannelerInfo. Nothing is kept on the server; each client keeps its last 48 lines.

## Slash commands (`CoopChat`, an explicit registry)

A line starting with `/` is parsed against the registry (data rows: names, aliases, usage, help) and routed to the **same server
functions** the keys and menus call - `ServerWeave`, `ServerEmbrace`, `ServerInvite`/`ServerRespond`/`ServerLeaveCircle`,
`ServerFireRelease`, `ServerChat` - so Power, cooldowns, the Source, circle consent and targets are validated by the server as for a
key press, and a refusal answers in the chat. **No chat text ever reaches the engine's console**: there is no call from chat to
`ConsoleCommand`, anything not in the registry is refused ("Unknown command"), and text after a command is only ever an argument
of that command (`/cast airlance; quit` -> "Unknown weave 'airlance;'"). Commands are not broadcast as chat.

| Command (aliases) | Does |
|---|---|
| `/help [command]` (`/?`, `/ajuda`) | lists the commands / one command's usage |
| `/cast <weave>` (`/c`, `/lancar`) | airlance (lance), airshield (shield), earthshockwave (shockwave), waterbind (bind), firestream (stream), fireball, spiritward (ward), lightorb (orb, light), circlelance, balefire (fogodevastador, M4.7.3) |
| `/stop [balefire\|firestream]` (`/parar`) | ends a sustained weave |
| `/embrace`, `/release` | the Source |
| `/circle invite <player> \| accept \| decline \| leave \| release \| pass <player> \| cast` | circles, with the same consent rules |
| `/team <msg>` (`/t`), `/cc <msg>`, `/w <player> <msg>` (`/whisper`, `/tell`, `/msg`), `/say <msg>` | channels |
| `/chat opacity <0..1> \| clear`, `/who` | the chat itself, the defenders and their Source |

## Known limits

* The game's own developer console (the `'`/`~` key) is unchanged; it is not part of the chat and stays a developer tool.
* No mouse clicks on chat lines (the wheel scrolls); no chat in the front-end menus (only in play).
