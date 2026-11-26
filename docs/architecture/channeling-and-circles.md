# Channeling and circles — architecture (Milestone 1A, implemented)

Status: **implemented and tested in multiplayer on loopback** (`mod/WoTCoop`, results in
`experiments/M1A-coop/RESULTS.md`). Supersedes the proposal in `linked-channeling-draft.md`
(kept for history: the implementation chose plain replicated `Info` actors instead of
reflectors/leeches, because that needed no knowledge of the original classes' internals).

## Lore basis vs. gameplay adaptation

Canonical points we respect (summary of the books' general rules; the owner should review the
wording, it is a summary, not a quotation):

| Rule | Source of the rule | In the prototype |
|---|---|---|
| Men channel *saidin*, women *saidar* | canon | `ChannelerInfo.Source` = saidin / saidar / none |
| Both can weave all five Powers: Air, Water, Fire, Earth, Spirit | canon | every weave is open to every channeler; no gender-exclusive element |
| Men tend to be stronger in Fire and Earth, women in Air and Water; Spirit is shared | canon (tendency) | **affinity multipliers** 1.15 / 0.9 / 1.0 — tendencies, never restrictions |
| Individual strength varies | canon | `Strength` per player (`?StrengthPct=`), scales capacity |
| Non-channelers exist (e.g. Children of the Light) | canon | Whitecloak/Hound default to `none` unless `?Source=` is given; Aes Sedai default to saidar |
| A link is formed by women; men cannot link on their own | canon | the first link must be started by a woman; man→man invitation refused |
| Up to 13 women can link without men; men may join; men do not outnumber women (except one man with one woman) | canon (simplified) | composition check: ≥ 1 woman, men ≤ women, ≤ 13 members |
| While linked, the leader directs everyone's flows; members cannot weave alone | canon | members' own casts are refused while linked |
| Joining a link needs the joiner's consent (surrender to it) | canon (spirit of) | invitation + explicit `circle accept` / `circle decline` |

Deliberate **gameplay adaptations** (not canon): power as a 0–100 × strength pool that
regenerates 6/s; weave costs divided by the element affinity; 4 s "exhaustion" when a channeler
spends below 5 % of capacity; circle weave cost shared in proportion to each member's remaining
power; circle weave damage × (1 + 0.5 × (members − 1)); fallen players wait for the next respite.
Not modelled yet: passing leadership to a man, circles larger than 13, *saidin* taint, shielding,
stilling, angreal/sa'angreal boosting, range limits.

## Classes (`mod/WoTCoop/Classes`, original work)

| Class | Extends | Role |
|---|---|---|
| `CoopGame` | `WOT.giMPArena` | game type: phases, waves, victory/defeat, respawn rule, friendly-fire off, source assignment at `Login`, test scenarios |
| `CoopState` | `Info` | replicated match state (phase, wave, enemies, players, kills, last event, test clock) |
| `ChannelerInfo` | `Info` | per-player channeling state (source, strength, capacity, power, affinities, state, circle, pending invitation); **all changes through server functions** (`ServerEmbrace`, `ServerInvite`, `ServerRespond`, `ServerLeaveCircle`, `ServerDissolveCircle`, `ServerWeave`) |
| `CoopCircle` | `Info` | replicated circle: leader, members, composition counts; `CompositionError`, `InviteError`, `PayShared`, `RemoveMember`, `Dissolve`; drops dead/disconnected members every tick |
| `CoopWeaveLance` | `Angreal.ProjectileLauncher` | Lance of Air: paid with the caster's power (charges refilled), validated by `TryCast` |
| `CoopCircleLance` | `CoopWeaveLance` | Air + Fire circle weave: leader only, shared cost, boosted projectile |
| `CoopLanceProjectile`, `CoopCircleLanceProjectile` | `AngrealFireballProjectile` | projectiles (the circle one scales its damage server-side) |
| `CoopHUD` | `WOT.MainHUD` | overlay (phase, wave, enemies, alive, kills, event, source power bar, circle, invitation) and the player commands as `exec` functions |

## Network model

- Server only: wave spawning, phase changes, damage, all channeling/circle state.
- Client → server: `ChannelerInfo` server functions (`reliable if (Role < ROLE_Authority)`),
  reachable from the console through `CoopHUD` exec commands: `embrace`, `release`,
  `weave lance`, `circle invite <name>|accept|decline|leave|release|cast`.
- Server → client: `CoopState`, `ChannelerInfo`, `CoopCircle` replicated variables
  (`bAlwaysRelevant`; ≤ 4 players, so bandwidth is negligible).
- Tests drive players through the **same console commands** from client-side scripts.

## Milestone 2 additions (2026-10-14, `experiments/M2-coop/RESULTS.md`)

Gameplay adaptations (not canon): link range 1600 units with a 3 s grace; a 3 s re-link pause for
those who leave or drift out of range; invitations expire after 15 s; `circle pass <name>` hands
the lead to any member (in the books a mixed circle may be led by a man once a woman has formed
it); a link torn by the leader's death exhausts the others for 2.5 s (backlash); per-member
contribution and circle power panel; link glow lights. Combat: weaves aim at the nearest
Shadowspawn **in sight**; respawn is handled by `CoopGame` (ADR-018). New weaves on a shared
`CoopWeave` base: Earth Shockwave, Water Bind, Air Shield (proposals, not canonical weave names).

| Class (new) | Extends | Role |
|---|---|---|
| `CoopWeave` | `WOT.AngrealInventory` | non-projectile weave base: TryCast payment, cooldown, free checks before paying |
| `CoopWeaveShockwave` / `CoopWeaveBind` / `CoopWeaveShield` | `CoopWeave` | Earth area damage + knockback / Water slow / Air damage reduction |
| `CoopBindEffect` | `Effects` | bind state on one pawn (speeds scaled and restored), replicated light |
| `CoopGlow` | `Effects` | replicated light following a pawn (link, shield) |

Commands added: `weave shockwave|bind|shield`, `circle pass <name>`, `respawn`.
