# The original ter'angreal in Cooperative Survival (Milestone 4.5, Track B)

Updated 2026-10-22. Labels: VERIFIED / LIKELY / UNKNOWN. Sources: identifier-level script metadata
(`wotaudit scan-scripts`, `classes`), privately exported default properties (`wotaudit defaults`),
map actor counts (`wotaudit maps`) and runs in the working copy. No script text was read.

## What the original game has (VERIFIED, metadata)

* Every collectible artifact is a subclass of `WOT.AngrealInventory` (super `WOTInventory`), 60+ classes in
  package `Angreal` (`AngrealInvFireball`, `AngrealInvDart`, `AngrealInvShield`, `AngrealInvHeal`,
  `AngrealInvSeeker`, the five elemental shields, `AngrealInvAbsorb`, ...). Fields: charges
  (`CurCharges`, `MaxCharges`, `Min/MaxInitialCharges`, `ChargeCost`), duration type
  (`DT_Charge/Lifespan/Shield/None`), element flags (`bElementFire/Water/Air/Earth/Spirit`), rarity
  (`bCommon/bUncommon/bRare`), usage class (`bOffensive/bDefensive/bCombat/bTraps/bInfo/bMisc`),
  respawn (`bPuzzleRespawn`, `NPCRespawnTime`). Functions: `Cast`, `UnCast`, `UseCharge`,
  `HaveEnoughCharges`, `AddCharges`, `GiveTo`, `BecomePickup`, `GoEmpty`, `DrawStatusIconAt`, ...
  Families: `ProjectileLauncher` (Fireball, Dart, Seeker, Ice, Soul Barb, ...), `ReflectorInstaller`
  (the shields, Absorb, Reflect, Fork, Target), `LeechAttacher` (Trap Detect, Remove Curse),
  `ResourceSpawner` (Guardian, Minion).
* Placement: `AngrealSpawnPool` (`Pool` classes, `Weight`, `RespawnTime`, states `Active`/`Waiting`,
  `Touch`). Arena_05 ("Aridhol Awakens", the co-op map) has **30 `CommonAngrealSpawnPool`** actors.
  Class defaults: common pool = Dart, Fireball, Distant Eye, Shield, Trap Detect, Exploding Ward,
  Illusion, Soul Barb, respawn 20 s; uncommon 40 s; rare 80 s. In play the Arena_05 pools also hand out
  rare items (Spirit Shield, Water Shield, Absorb were collected) - LIKELY per-actor pool overrides in
  the map.
* Player side (`WOT.WOTPlayer`): `exec UseAngreal`, `exec UseSpecifiedAngreal(name)`, `exec
  CeaseUsingAngreal`, `exec SelectHand/NextHand/PrevHand`, hands (`AngrealHandSet`,
  `AngrealHandOrder`), replicated `ServerUseAngreal`/`ServerSelectItem` (client -> server). Every
  multiplayer player starts with **Air Burst (999 charges)** and **Dart (25)** (`DefaultAngrealInventory`).

## Why they were useless in co-op (VERIFIED)

Pickups worked (the original touch path gives the item), but the co-op HUD replaced the game's hand of
angreal (`CoopHUD.DrawHands` empty) and the co-op profile bound LeftMouse to `weave lance`; the original
`Fire` alias (`UseAngreal | onrelease CeaseUsingAngreal`) remained only on Joy1. The items were carried,
invisible and unusable.

## What M4.5 does (VERIFIED in the working copy, solo and 4-player loopback)

* **Use through the original path.** `G` = `TerAngreal use` (held; release = `TerAngreal stop`),
  `H` = `TerAngreal next`. The client asks the server (`ChannelerInfo.ServerUseTerAngreal`), which calls
  the game's own `WOTPlayer.UseSpecifiedAngreal(<class>)` - selection, reflectors, charges, effects and
  their replication are the original code, on the server. Release calls `CeaseUsingAngreal`.
  Evidence: Absorb used and consumed (4 -> 3 items), Water Shield 2 -> 1 charges, Fireball 15 -> 14, by a
  solo player and by a network client (P4, `m45mp`).
* **Pickups unchanged:** the game's spawn pools and `Touch`; respawn per pool. A pickup of an item already
  carried adds charges (observed: Water Shield 1 -> 3 standing on a respawned pool).
* **The nine weave slots are untouched.** A separate compact panel (bottom right): the selected item with
  the game's own status icon (`DrawStatusIconAt`), readable name ("Air Burst", "Water Shield"), charges
  ("14 / 35"; "UNLIMITED" for 999), keys, the resonance bonus, small marks for the other items, a flash
  on use/refusal ("... IS SPENT", "NOT CARRIED").
* **Server mirror:** `ChannelerInfo` replicates up to six carried items (class, name, charges, max) and
  logs every pickup and charge change.

## Bonuses to the Source-based system (B3)

The books keep three things apart: **angreal** and **sa'angreal** amplify how much of the Power a
channeler can draw (sa'angreal far more); **ter'angreal** do one specific thing and do not amplify.
The game's items are all used through the "angreal" code but behave like ter'angreal (each casts one
effect). Arena_05 has no genuine angreal/sa'angreal, so **no item raises capacity or strength**.

Deliberate gameplay adaptation ("resonance"): while an item with charges is carried, weaves of the
item's element cost less Power. Items of one element do not stack (the best factor counts).

| Item (class) | Element | Weave cost | Reason |
|---|---|---|---|
| Fireball | Fire | -15 % | a Fire item: Fire Stream |
| Dart | Air (Fire/Air darts) | -7 % | small; the Fire share is the Fireball's |
| Shield (common Air ward) | Air | -12 % | Air Shield, Lance |
| Air / Water / Fire / Earth / Spirit Shield (rare) | own element | -12 % | the element's weaves |
| Exploding Ward | Earth | -10 % | Earth Shockwave |
| Soul Barb | Spirit | -10 % | Spirit Ward |
| Air Burst (starting item), Absorb (all five), Distant Eye, Trap Detect, Illusion, Disguise, Heal, ... | - | none | everyone carries Air Burst; Absorb would be universal; information/trickery items have no Power link |

## Not done / limits

* The original "hand" selection (`[`/`]`, mouse wheel) is not shown by the co-op HUD; the co-op panel has
  its own selection (`H`). The original keys still change the game's internal selection.
* Items' own HUD messages (the game's hand messages) are hidden with the hand UI. UNKNOWN which items
  rely on them for feedback.
* Death/respawn: the game's own drop/respawn rules apply (the co-op respawn gives the weaves back; items
  carried before a fall follow the original `DropFrom`/inventory reset - observed only indirectly).
* Not every item was used in a test (the pools are random); verified: Absorb, Water Shield, Fireball,
  Air Burst (no charge change: unlimited).
