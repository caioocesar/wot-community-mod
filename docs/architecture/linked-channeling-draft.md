# Linked channeling — technical draft (PROPOSED ONLY)

Status: design draft for Experiment E. Nothing implemented. Depends on Experiments B
(script extensibility) and C (replication in the GOG build) passing.

## Goal

Two (later up to four) players join a link; the **leader** casts weaves using the
combined strength; the server is the only authority on who is linked and how strong the
link is. Lore constraints (to be refined by the owner): women can link without men up to a
limit; a link that includes men must be led by a man in some configurations; members
cannot cast independently while linked.

## Building blocks that already exist (VERIFIED identifiers)

- Server→client and client→server RPCs via `replication` blocks (`reliable if (Role < ROLE_Authority)` for requests).
- Per-owner replicated state on inventory items (`CurCharges`, `bTainted` with `bNetOwner`).
- Hook points on casting through `Reflector`s installed on pawns (`DefaultWOTPlayerCastReflector`, `UseAngreal`, `NotifyCastFailed`).
- Timed effects attached to pawns through `Leech`es.

## Proposed classes (new package, nothing in original packages changes)

| Class | Extends | Role |
|---|---|---|
| `LinkInfo` | `ReplicationInfo` (Engine) | Server-owned record per link: leader, members (≤ 4), combined strength, state (`Forming`, `Active`, `Broken`). Replicated to all clients (`Role == ROLE_Authority`) for HUD display |
| `LinkReflector` | `WOT.Reflector` | Installed on every member: blocks members' own casts (`NoCastReflector` pattern), routes the leader's casts through `LinkInfo` to scale effect/cost |
| `LinkLeech` | `WOT.Leech` | Visual/feedback effect on members; drains the shared resource over time |
| `giCoopSurvival` additions | — | Server functions `ServerRequestLink(Pawn Target)`, `ServerAcceptLink`, `ServerLeaveLink` (client→server, `reliable if (Role < ROLE_Authority)` on the player class subclass) |

## Server rules (authoritative)

1. A request is valid only if both pawns are alive, within range (e.g. 600 uu), on the same
   team, not already in another link, and the composition is allowed by the lore rules.
2. The server creates/updates `LinkInfo`; clients only display it.
3. Strength = f(member strengths), capped; cost of a leader cast is split across members.
4. Any member dying, disconnecting, moving out of range or being stunned breaks the link
   (server `Timer` check, e.g. 4 Hz).
5. All validation happens in server functions; clients never set link state.

## Open questions

- Per-player channeling resource does not exist today (charges are per item) — Experiment B decides whether to add one.
- Male channeler pawn: needs a new `WOTPlayer` subclass and art (meshes are vertex-animated; see graphics audit).
- Bandwidth: `LinkInfo` is tiny; fine.
