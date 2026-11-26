// Original work for the WheelOfTimeMod project (Milestone 1A, channeling foundations).
// Per-player channeling state, owned by the player's pawn and replicated to everyone.
//
// Lore basis (see docs/architecture/channeling-and-circles.md): men touch saidin, women saidar;
// both can weave all five Powers (Air, Water, Fire, Earth, Spirit). Elemental affinities are
// tendencies (multipliers), never restrictions. Capacity/strength vary per person.
// Gameplay adaptations (numbers, regeneration, exhaustion) are ours, not canon.
//
// Server functions are the only way to change state; clients call them through the HUD's exec
// commands ("embrace", "release", "circle ...", "weave ...") or, in tests, through the same
// console commands issued by the client-side script below.
class ChannelerInfo extends Info;

const SRC_NONE = 0;
const SRC_SAIDIN = 1;
const SRC_SAIDAR = 2;

const CS_IDLE = 0;
const CS_HOLDING = 1;
const CS_LINKED = 2;
const CS_EXHAUSTED = 3;

// Element bits (also the order of Affinity[]): Air, Water, Fire, Earth, Spirit.
const EL_AIR = 1;
const EL_WATER = 2;
const EL_FIRE = 4;
const EL_EARTH = 8;
const EL_SPIRIT = 16;

var string PlayerName;
var byte Source;
var float Strength;			// individual strength (1.0 = average)
var float Capacity, Power, RegenPerSecond;
var float Affinity[5];
var byte ChannelState;
var float ExhaustedUntil;
var CoopCircle Circle;
var ChannelerInfo PendingInviteFrom;
var int Casts, RefusedCasts;
var string LastRefusal;
// Milestone 2 (B2/B3)
var float ShieldUntil;			// Air Shield active until (Level.TimeSeconds)
var int ShieldAbsorbed;			// damage turned aside so far
var float Contributed;			// power given to circle weaves so far
var float InviteTime;			// when PendingInviteFrom was set (invitations expire)
var float RelinkAt;			// cannot join a circle again before this time
var CoopGlow LinkGlow, ShieldGlow;
// Milestone 3.3 (One Power visuals): the channeler's pawn (replicated) and the client-local effects
var Pawn ChannelerPawn;
var CoopAura LocalAura;
var CoopAirShieldFx LocalShieldFx;
var byte LocalAuraState;
var CoopLinkFx LinkFx, SigilFx, InviteFx;	// M4 circle visuals (client-local)
var byte SeenLeaderCast;
var bool bOwnerHidden;
var int FxWhyLogged;
var Pawn CachedPawn;
var float NextPawnSearch;
var bool bAlive;			// server: IsAlive(), replicated - a remote pawn's Health is not replicated to other clients
var Pawn LastTarget;			// server: target chosen for the last aimed weave
var float DiedAt;			// server: time of the last fall (automatic respawn outside waves)
// Milestone 4 (HUD and feedback): server-computed, replicated as small numbers so every client
// can draw cooldowns, shield/exhaustion timers, party health and hit/absorb/cast feedback without
// comparing clocks (a client's Level.TimeSeconds differs from the server's).
var byte Cool[9], CoolMax[9];		// remaining / full cooldown per HUD slot, tenths of a second (M4.2: 8 weave slots; M4.7.1: + the Fireball)
// Milestone 4.8: in-run upgrades (CoopUpgrades rows; stacks per row), the three offered after a wave, the choice
var byte UpStacks[12];
var byte Offer[3];		// row + 1 (0 = nothing offered)
var byte OfferSerial;		// changes when a new offer arrives (the client opens the choice)
var byte UpgradesTaken;
var string TestNote;		// M4.8 tests (client-local)
var CoopBalefire Balefire;		// M4.7.3: the sustained Balefire of this channeler (server)
const BALEFIRE_COST = 30;
// M4.7.2 chat (server): the rate limit of this channeler's messages
var float ChatWindowStart;
var int ChatInWindow, ChatDropped;
var float TestNoteAt;
var byte ShieldTenths, ShieldMaxTenths, ExhaustTenths;
var byte HealthNow, HealthMax;
var byte HitSerial, AbsorbSerial, CastSerial, LastCastSlot;	// counters: the client reacts to changes
var string DeathCause;
var int StatKills, StatDamage, StatTaken, StatDeaths, StatAbsorbed;
var float ShieldSeconds;		// server: duration of the current shield
// Milestone 4 (lobby): readiness and host flag (server-authoritative, replicated)
var bool bReady, bHost;
var bool bShieldUp;			// server: the shield stood last tick (end effect)
// Milestone 4.1: Spirit Ward the player stands in, refused casts (the HUD shows why, on the slot)
var byte WardTenths, WardMaxTenths;
var byte FailSerial, FailSlot;
var string FailReason;
// Milestone 4.2: the player's Light Orb (time left) and how the last one ended (HUD feedback)
var byte OrbHalves, OrbMaxHalves, OrbEndSerial, OrbEndReason;	// half-seconds
var bool bOrbUp;
// Milestone 4.5: consequences of holding the Source, magical detection and the original game's
// ter'angreal (docs/research/SOURCE_AND_DETECTION.md, docs/research/TERANGREAL_INTEGRATION.md)
var byte SigLevel;			// magical signature 0..255: the value capable enemies sense (server truth)
var byte SensedBy;			// capable enemies sensing this channeler at the last check
var float LastCastAt, LastItemAt;	// server: last weave / last ter'angreal use (both flare the signature)
var float StreamSig;			// server: a held weave (Fire Stream) keeps the signature up
var byte InterruptSerial;		// the hold or the link was broken by something other than the player
var string InterruptWhy;
var byte PrevChanState;			// server: last tick's ChannelState (interruption detection)
var bool bSelfRelease;			// server: the player released / left on purpose this tick
var string TerName[6], TerTitle[6];	// original items carried: class name, display name
var int TerCharges[6], TerMaxCharges[6];
var byte TerCount;
var byte TerUseSerial;			// a ter'angreal was used or refused (HUD feedback)
var string TerUseText;
var float TerBonus[5];			// server: weave cost factor per element from carried ter'angreal (1 = none)
var int TerChargesSeen[6];		// server: charges at the last tick (logged when they change)
var byte SeenFormCast;			// client: cast counter already shown as a weave taking form (M4.5 D7)
var float ShotAt[3];			// tests: screenshots a fraction of a second after an action
var int BurstLeft, BurstN;		// M4.7.1 tests: a burst of screenshots (motion evidence)
var float BurstNext, BurstEvery, BurstStart;
var string BurstTag;
var CoopFxMote SoftMote;		// M4.6 soft-particle test sprite
var bool bNavLogged;
var bool bFormInit;

const INVITE_SECONDS = 15.0;

// client-side test script state
var CoopState ClientState;
var int LastScriptTick;
var bool bRespondedToInvite, bExitSent, bShotInWave, bDeclinedOnce;
var int LobbyStep, EndTicks;
var bool bSawMatch, bTriedAfter;

replication
{
	reliable if (Role == ROLE_Authority)
		PlayerName, Source, Strength, Capacity, Power, Affinity, ChannelState, Circle,
		PendingInviteFrom, Casts, RefusedCasts, LastRefusal, ShieldUntil, ShieldAbsorbed, Contributed, ChannelerPawn, bAlive,
		Cool, CoolMax, ShieldTenths, ShieldMaxTenths, ExhaustTenths, HealthNow, HealthMax, HitSerial, AbsorbSerial,
		CastSerial, LastCastSlot, DeathCause, StatKills, StatDamage, StatTaken, StatDeaths, StatAbsorbed, bReady, bHost,
		WardTenths, WardMaxTenths, FailSerial, FailSlot, FailReason, OrbHalves, OrbMaxHalves, OrbEndSerial, OrbEndReason,
		SigLevel, SensedBy, InterruptSerial, InterruptWhy, TerName, TerTitle, TerCharges, TerMaxCharges, TerCount, TerUseSerial, TerUseText,
		UpStacks, Offer, OfferSerial, UpgradesTaken;
	reliable if (Role < ROLE_Authority)
		ServerEmbrace, ServerInvite, ServerRespond, ServerLeaveCircle, ServerDissolveCircle, ServerWeave,
		ServerPassLeadership, ServerRequestRespawn, ServerSetSource, ServerSetReady, ServerLobbyOption, ServerLobbyStart,
		ServerAfterMatch, ServerUseTerAngreal, ServerStopTerAngreal, ServerFireRelease, ServerChooseUpgrade, ServerChat, ServerBalefire;
	reliable if (Role == ROLE_Authority)
		ClientChat;
}

// ---------------------------------------------------------------------------------------------
// Setup and rules (server)

function Setup(PlayerPawn P, byte InSource, float InStrength)
{
	local int i;

	PlayerName = P.PlayerReplicationInfo.PlayerName;
	ChannelerPawn = P;
	Source = InSource;
	Strength = FClamp(InStrength, 0.5, 2.0);
	Capacity = 100 * Strength;
	Power = Capacity;
	RegenPerSecond = 6;
	SetAffinities();
	ApplyUpgrades();
	Log("WOTMOD-COOP: channeler " $ PlayerName $ " source=" $ SourceName() $ " strength=" $ Strength
		$ " capacity=" $ int(Capacity) $ " affinity A/W/F/E/S=" $ Affinity[0] $ "/" $ Affinity[1] $ "/"
		$ Affinity[2] $ "/" $ Affinity[3] $ "/" $ Affinity[4]);
}

// Elemental tendencies of the source (multipliers, never restrictions).
function SetAffinities()
{
	local int i;

	for (i = 0; i < 5; i++)
		Affinity[i] = 1.0;
	// Tendencies only: men lean to Fire/Earth, women to Air/Water; Spirit is shared.
	if (Source == SRC_SAIDIN)
	{
		Affinity[2] = 1.15;
		Affinity[3] = 1.15;
		Affinity[0] = 0.9;
		Affinity[1] = 0.9;
	}
	else if (Source == SRC_SAIDAR)
	{
		Affinity[0] = 1.15;
		Affinity[1] = 1.15;
		Affinity[2] = 0.9;
		Affinity[3] = 0.9;
	}
}

simulated function string SourceName()
{
	if (Source == SRC_SAIDIN)
		return "saidin";
	if (Source == SRC_SAIDAR)
		return "saidar";
	return "none";
}

simulated function bool IsWoman()
{
	return Source == SRC_SAIDAR;
}

simulated function bool IsMan()
{
	return Source == SRC_SAIDIN;
}

// M4.8: the total of an upgrade kind over this channeler's stacks, capped (CoopUpgrades.Cap)
simulated function float UpgradeTotal(int Kind, optional int Element)
{
	local int i;
	local float T;

	for (i = 0; i < 12; i++)
		if (class'CoopUpgrades'.default.Kinds[i] == Kind && (Element == 0 || class'CoopUpgrades'.default.Elements[i] == Element))
			T += class'CoopUpgrades'.default.Amounts[i] * Min(UpStacks[i], class'CoopUpgrades'.default.MaxStacks[i]);
	return FMin(T, class'CoopUpgrades'.static.Cap(Kind));
}

// M4.8: capacity, regeneration and the element affinities from the upgrades (server; replicated values follow)
function ApplyUpgrades()
{
	local int i;
	local float Was;

	Was = Capacity;
	Capacity = 100 * Strength + UpgradeTotal(1);
	if (Capacity > Was)
		Power += Capacity - Was;		// the new depth is filled at once
	RegenPerSecond = 6 * (1.0 + UpgradeTotal(2));
	SetAffinities();
	for (i = 0; i < 5; i++)
		Affinity[i] *= 1.0 + UpgradeTotal(4, 1 << i);
}

simulated function float CostFactor()
{
	return 1.0 - UpgradeTotal(3);
}

simulated function float CooldownFactor()
{
	return 1.0 - UpgradeTotal(7);
}

// M4.8: the three offers after a wave - rows still open to this channeler, drawn from the director's seed (the same
// match offers the same choices); an objective held adds a fourth chance at a rarer row (circle, utility)
function MakeOffer(int Seed, bool bObjective)
{
	local int i, k, Row, Tries;
	local bool bTaken;

	for (i = 0; i < 3; i++)
		Offer[i] = 0;
	k = 0;
	for (Tries = 0; Tries < 40 && k < 3; Tries++)
	{
		Seed = (Seed * 1103 + 12345 + Tries * 7) % 65536;
		Row = Seed % 12;
		if (bObjective && k == 2 && Tries < 6)
			Row = 10 + Seed % 2;
		if (UpStacks[Row] >= class'CoopUpgrades'.default.MaxStacks[Row])
			continue;
		bTaken = false;
		for (i = 0; i < k; i++)
			if (Offer[i] == Row + 1)
				bTaken = true;
		if (bTaken)
			continue;
		Offer[k++] = Row + 1;
	}
	OfferSerial++;
	Log("WOTMOD-COOP: upgrades offered to " $ PlayerName $ ": " $ class'CoopUpgrades'.static.Title(Offer[0] - 1) $ " / "
		$ class'CoopUpgrades'.static.Title(Offer[1] - 1) $ " / " $ class'CoopUpgrades'.static.Title(Offer[2] - 1));
}

function bool HasOffer()
{
	return Offer[0] != 0 || Offer[1] != 0 || Offer[2] != 0;
}

// a client's choice (0..2), server-authoritative; anything stale or invalid is ignored
function ServerChooseUpgrade(int Pick)
{
	local int Row, i;

	if (Pick < 0 || Pick > 2 || Offer[Pick] == 0)
		return;
	Row = Offer[Pick] - 1;
	if (UpStacks[Row] >= class'CoopUpgrades'.default.MaxStacks[Row])
		return;
	UpStacks[Row]++;
	UpgradesTaken++;
	for (i = 0; i < 3; i++)
		Offer[i] = 0;
	ApplyUpgrades();
	Log("WOTMOD-COOP: upgrade " $ class'CoopUpgrades'.static.Title(Row) $ " taken by " $ PlayerName $ " stacks=" $ UpStacks[Row]
		$ " capacity=" $ int(Capacity) $ " regen=" $ RegenPerSecond $ " cost=" $ CostFactor() $ " cooldown=" $ CooldownFactor());
	if (CoopGame(Level.Game) != None)
		CoopGame(Level.Game).NoteUpgradeChosen();
}

// Average affinity over the elements a weave uses (1.0 when none are set).
simulated function float ElementFactor(int Mask)
{
	local int i, n;
	local float Sum;

	for (i = 0; i < 5; i++)
		if ((Mask & (1 << i)) != 0)
		{
			Sum += Affinity[i];
			n++;
		}
	if (n == 0)
		return 1.0;
	return Sum / n;
}

function bool IsAlive()
{
	return Pawn(Owner) != None && Pawn(Owner).Health > 0 && !Owner.bDeleteMe;
}

// Validate and pay for a weave. bCircleWeave: the cost is shared by the whole circle.
function bool TryCast(float BaseCost, int Mask, bool bCircleWeave, out string Reason)
{
	local float Cost;

	Reason = "";
	if (Source == SRC_NONE)
		Reason = "cannot channel";
	else if (!IsAlive())
		Reason = "dead";
	else if (ChannelState == CS_EXHAUSTED && Level.TimeSeconds < ExhaustedUntil)
		Reason = "exhausted";
	else if (bCircleWeave && (Circle == None || Circle.Leader != self))
		Reason = "only a circle leader can direct the circle's flows";
	else if (!bCircleWeave && Circle != None && Circle.Leader != self)
		Reason = "linked: the circle leader controls this channeler's flows";
	if (Reason == "")
	{
		Cost = BaseCost / ElementFactor(Mask) * TerCostFactor(Mask) * CostFactor();	// M4.5 B3: resonant ter'angreal; M4.8 upgrades
		if (bCircleWeave)
		{
			if (!Circle.PayShared(Cost))
				Reason = "the circle lacks the power";
		}
		else if (Power < Cost)
			Reason = "not enough power (" $ int(Power) $ "/" $ int(Cost) $ ")";
		else
			Spend(Cost);
	}
	if (Reason != "")
	{
		RefusedCasts++;
		LastRefusal = Reason;
		Log("WOTMOD-COOP: cast refused for " $ PlayerName $ ": " $ Reason);
		return false;
	}
	Casts++;
	LastCastAt = Level.TimeSeconds;	// M4.5 C4: a weave flares the signature
	if (ChannelState == CS_IDLE)
	{
		class'CoopFxEvent'.static.Send(self, 12, Source, Owner.Location);
		ChannelState = CS_HOLDING;
	}
	Log("WOTMOD-COOP: cast ok by " $ PlayerName $ " cost=" $ int(Cost) $ " circle=" $ bCircleWeave
		$ " power=" $ int(Power) $ "/" $ int(Capacity));
	return true;
}

function Spend(float Cost)
{
	Power -= Cost;
	if (Power < 0.05 * Capacity)	// drawing to the dregs: brief burnout (gameplay adaptation)
	{
		Power = FMax(Power, 0);
		ChannelState = CS_EXHAUSTED;
		ExhaustedUntil = Level.TimeSeconds + 4;
		Log("WOTMOD-COOP: " $ PlayerName $ " is exhausted");
	}
}

// Backlash or burnout: the Source is out of reach for a few seconds (gameplay adaptation).
function Exhaust(float Seconds, string Why)
{
	if (Circle != None)
		return;
	ChannelState = CS_EXHAUSTED;
	ExhaustedUntil = FMax(ExhaustedUntil, Level.TimeSeconds + Seconds);
	Log("WOTMOD-COOP: " $ PlayerName $ " is exhausted for " $ Seconds $ "s (" $ Why $ ")");
}

function RaiseShield(float Seconds)
{
	Seconds *= 1.0 + UpgradeTotal(5);		// M4.8: Enduring Wards
	ShieldUntil = Level.TimeSeconds + Seconds;
	ShieldSeconds = Seconds;
	if (ShieldGlow != None)
		ShieldGlow.Destroy();
	ShieldGlow = Spawn(class'CoopGlow', Owner,, Owner.Location);
	ShieldGlow.Follow(Pawn(Owner), 140, 228, 120, 8, Seconds);	// Air: pale, almost colourless (M3.3)
	Log("WOTMOD-COOP: air shield raised by " $ PlayerName $ " for " $ Seconds $ "s");
}

simulated function bool ShieldActive()
{
	return ShieldUntil > Level.TimeSeconds;
}

simulated function Tick(float DeltaTime)
{
	if (ClientState != None && ClientState.TestPlan == "m48key" && PlayerPawn(Owner) != None)
		class'CoopTest48'.static.KeyTick(self, PlayerPawn(Owner));		// M4.8: a tap released within the frame budget
	if (Role == ROLE_Authority)
	{
		bAlive = IsAlive();
		if (PendingInviteFrom != None && Level.TimeSeconds - InviteTime > INVITE_SECONDS)
		{
			Log("WOTMOD-COOP: invitation from " $ PendingInviteFrom.PlayerName $ " to " $ PlayerName $ " expired");
			PendingInviteFrom = None;
		}
		if (ChannelState == CS_EXHAUSTED && Level.TimeSeconds >= ExhaustedUntil)
			ChannelState = CS_IDLE;
		if (ChannelState != CS_EXHAUSTED)
			Power = FMin(Capacity, Power + RegenPerSecond * DeltaTime);
		UpdateNetState();
	}
	if (Level.NetMode != NM_DedicatedServer)
		UpdateFx();
	if (Level.NetMode != NM_DedicatedServer && IsLocallyOwned())
		ClientScript();
}

// M4: HUD slot of a weave item (-1 = not one of ours).
static function int SlotOf(Inventory Inv)
{
	if (Inv == None)
		return -1;
	if (Inv.Class.Name == 'CoopWeaveLance')
		return 0;
	if (Inv.Class.Name == 'CoopWeaveShield')
		return 1;
	if (Inv.Class.Name == 'CoopWeaveShockwave')
		return 2;
	if (Inv.Class.Name == 'CoopWeaveBind')
		return 3;
	if (Inv.Class.Name == 'CoopCircleLance')
		return 4;
	if (Inv.Class.Name == 'CoopWeaveFire')
		return 5;
	if (Inv.Class.Name == 'CoopWeaveWard')
		return 6;
	if (Inv.Class.Name == 'CoopWeaveOrb')
		return 7;
	if (Inv.Class.Name == 'CoopWeaveFireball')
		return 8;		// M4.7.1: the Fire ability's second mode (shown on the Fire slot)
	return -1;
}

static function byte Tenths(float Seconds)
{
	return Clamp(int(Seconds * 10.0 + 0.99), 0, 255);
}

// Server: refresh the replicated HUD numbers (only changed values are sent).
function UpdateNetState()
{
	local Pawn P;
	local Inventory Inv;
	local int i;
	local float Left;

	P = Pawn(Owner);
	if (P == None)
		return;
	HealthNow = Clamp(P.Health, 0, 255);
	HealthMax = Clamp(Max(P.default.Health, 1), 1, 255);
	for (Inv = P.Inventory; Inv != None; Inv = Inv.Inventory)
	{
		i = SlotOf(Inv);
		if (i < 0)
			continue;
		if (CoopWeave(Inv) != None)
			Left = CoopWeave(Inv).NextReady - Level.TimeSeconds;
		else
			Left = CoopWeaveLance(Inv).NextCastTime - Level.TimeSeconds;
		Cool[i] = Tenths(Left);
		if (Cool[i] > CoolMax[i] || Cool[i] == 0)
			CoolMax[i] = Max(Cool[i], 1);
	}
	ShieldTenths = Tenths(ShieldUntil - Level.TimeSeconds);
	if (ShieldTenths == 0 && bShieldUp)
		class'CoopFxEvent'.static.Send(self, 5, Source, P.Location);
	bShieldUp = ShieldTenths > 0;
	ShieldMaxTenths = Tenths(ShieldSeconds);
	if (ChannelState == CS_EXHAUSTED)
		ExhaustTenths = Tenths(ExhaustedUntil - Level.TimeSeconds);
	else
		ExhaustTenths = 0;
	UpdateWardState(P);
	UpdateOrbState();
	UpdateTerAngreal(P);
	// M4.5 C7: a hold or link that ends without the player asking (circle broken, leader gone) is an
	// interruption; exhaustion and death have their own feedback
	if (!bSelfRelease && IsAlive() && ((PrevChanState == CS_LINKED && ChannelState == CS_HOLDING)
		|| ((PrevChanState == CS_HOLDING || PrevChanState == CS_LINKED) && ChannelState == CS_IDLE)))
	{
		InterruptSerial++;
		if (ChannelState == CS_HOLDING)
			InterruptWhy = "THE LINK WAS BROKEN - YOU STILL HOLD THE SOURCE";
		else
			InterruptWhy = "YOUR HOLD ON THE SOURCE WAS BROKEN";
		Log("WOTMOD-COOP: " $ PlayerName $ " interrupted: " $ InterruptWhy);
	}
	PrevChanState = ChannelState;
	bSelfRelease = false;
}

// ---------------------------------------------------------------------------------------------
// Milestone 4.5: magical signature and the original game's ter'angreal

// How strongly this channeler's use of the One Power can be sensed (0..1). Holding the Source: a
// faint steady signature; linked flows are stronger; a weave flares it for three seconds; a held
// weave (Fire Stream) keeps it up. Released: only the quickly fading flare of the last weave or
// ter'angreal. Gameplay adaptation - see docs/research/SOURCE_AND_DETECTION.md.
function float MagicSignature()
{
	local float S, Since;

	if (!IsAlive() || Source == SRC_NONE)
		return 0;
	if (ChannelState == CS_HOLDING)
		S = 0.35;
	else if (ChannelState == CS_LINKED)
		S = 0.5;
	else if (ChannelState == CS_EXHAUSTED)
		S = 0.1;
	Since = Level.TimeSeconds - LastCastAt;
	if (ChannelState == CS_IDLE)
	{
		if (Since < 1.5)
			S += 0.4 * (1.0 - Since / 1.5);
	}
	else if (Since < 3.0)
		S += 0.6 * (1.0 - Since / 3.0);
	Since = Level.TimeSeconds - LastItemAt;
	if (Since < 2.0)
		S += 0.3 * (1.0 - Since / 2.0);
	return FClamp(S + StreamSig, 0.0, 1.0);
}

// An original item of the game (not one of the co-op weaves, which are AngrealInventory too).
static function bool IsTerAngreal(Inventory Inv)
{
	return AngrealInventory(Inv) != None && SlotOf(Inv) < 0;
}

// B3: weave cost factor of one carried item: the element it resonates with and the factor. Ter'angreal
// are not angreal - they never raise capacity or strength; information and trickery items have no
// Power effect at all. Table and reasons: docs/research/TERANGREAL_INTEGRATION.md.
static function float TerItemFactor(name ItemClass, out int Element)
{
	Element = -1;
	switch (ItemClass)
	{
		case 'AngrealInvFireball':
			Element = 2;	// Fire
			return 0.85;
		case 'AngrealInvDart':
			Element = 0;	// Air (the darts are Fire and Air; Fire resonance is the Fireball's)
			return 0.93;
		case 'AngrealInvShield':
			Element = 0;	// Air (a defensive Air ward)
			return 0.88;
		case 'AngrealInvExpWard':
			Element = 3;	// Earth
			return 0.90;
		case 'AngrealInvSoulBarb':
			Element = 4;	// Spirit
			return 0.90;
		// the rare elemental shields: their own element's weaves
		case 'AngrealInvAirShield':
			Element = 0;
			return 0.88;
		case 'AngrealInvWaterShield':
			Element = 1;
			return 0.88;
		case 'AngrealInvFireShield':
			Element = 2;
			return 0.88;
		case 'AngrealInvEarthShield':
			Element = 3;
			return 0.88;
		case 'AngrealInvSpiritShield':
			Element = 4;
			return 0.88;
	}
	// none: the starting Air Burst (everyone carries it), Absorb (all five at once), information and
	// trickery items (Distant Eye, Trap Detect, Illusion, Disguise), Heal and the rest
	return 1.0;
}

// Best factor of the carried items for the weave's elements (items of one element do not stack).
function float TerCostFactor(int Mask)
{
	local int i;
	local float F;

	F = 1.0;
	for (i = 0; i < 5; i++)
		if ((Mask & (1 << i)) != 0 && TerBonus[i] > 0)
			F = FMin(F, TerBonus[i]);
	return F;
}

static function string TerDisplayName(Inventory Inv)
{
	local string N;

	local int i;
	local string R, Ch;

	N = Inv.ItemName;
	if (N != "" && N != "None" && N != string(Inv.Class.Name))
		return N;
	// the game leaves most item names at the class name: "AngrealInvAirBurst" -> "Air Burst"
	N = string(Inv.Class.Name);
	if (Left(N, 10) == "AngrealInv")
		N = Mid(N, 10);
	for (i = 0; i < Len(N); i++)
	{
		Ch = Mid(N, i, 1);
		if (i > 0 && Ch == Caps(Ch) && Ch != "-" && Mid(N, i - 1, 1) != Caps(Mid(N, i - 1, 1)))
			R = R $ " ";
		R = R $ Ch;
	}
	return R;
}

// Server: the original items carried, for every client's HUD (name, charges) and the cost factors.
function UpdateTerAngreal(Pawn P)
{
	local Inventory Inv;
	local int i, El, Ch;
	local float F;

	for (i = 0; i < 5; i++)
		TerBonus[i] = 1.0;
	i = 0;
	for (Inv = P.Inventory; Inv != None && i < 6; Inv = Inv.Inventory)
		if (IsTerAngreal(Inv))
		{
			Ch = AngrealInventory(Inv).CurCharges;
			if (TerName[i] != string(Inv.Class.Name))
			{
				Log("WOTMOD-COOP: ter'angreal " $ Inv.Class.Name $ " (" $ TerDisplayName(Inv) $ ") carried by " $ PlayerName $ " charges=" $ Ch
					$ " max=" $ AngrealInventory(Inv).MaxCharges);
				TerChargesSeen[i] = Ch;
			}
			else if (TerChargesSeen[i] != Ch)
			{
				Log("WOTMOD-COOP: ter'angreal " $ Inv.Class.Name $ " of " $ PlayerName $ " charges " $ TerChargesSeen[i] $ " -> " $ Ch);
				TerChargesSeen[i] = Ch;
			}
			TerName[i] = string(Inv.Class.Name);
			TerTitle[i] = TerDisplayName(Inv);
			TerCharges[i] = Ch;
			TerMaxCharges[i] = AngrealInventory(Inv).MaxCharges;
			F = TerItemFactor(Inv.Class.Name, El);
			if (El >= 0 && Ch > 0)
				TerBonus[El] = FMin(TerBonus[El], F);
			i++;
		}
	if (TerCount != i)
		Log("WOTMOD-COOP: " $ PlayerName $ " carries " $ i $ " ter'angreal");
	TerCount = i;
	for (i = TerCount; i < 6; i++)
	{
		TerName[i] = "";
		TerTitle[i] = "";
		TerCharges[i] = 0;
	}
}

// Client request: use one carried original item through the game's own path (WOTPlayer's
// UseSpecifiedAngreal: selection, reflectors, charges, effects - all original, on the server).
function ServerUseTerAngreal(string ClassName)
{
	local Inventory Inv;
	local WOTPlayer W;

	W = WOTPlayer(Owner);
	if (W == None || !IsAlive())
		return;
	for (Inv = W.Inventory; Inv != None; Inv = Inv.Inventory)
		if (IsTerAngreal(Inv) && string(Inv.Class.Name) ~= ClassName)
			break;
	if (Inv == None)
	{
		TerUseText = "NOT CARRIED";
		TerUseSerial++;
		Log("WOTMOD-COOP: ter'angreal use refused for " $ PlayerName $ ": " $ ClassName $ " not carried");
		return;
	}
	if (AngrealInventory(Inv).CurCharges <= 0)
	{
		TerUseText = Caps(TerDisplayName(Inv)) $ " IS SPENT";
		TerUseSerial++;
		Log("WOTMOD-COOP: ter'angreal use refused for " $ PlayerName $ ": " $ ClassName $ " has no charges");
		return;
	}
	LastItemAt = Level.TimeSeconds;
	TerUseText = Caps(TerDisplayName(Inv));
	TerUseSerial++;
	Log("WOTMOD-COOP: ter'angreal " $ ClassName $ " used by " $ PlayerName $ " charges=" $ AngrealInventory(Inv).CurCharges);
	W.UseSpecifiedAngreal(Inv.Class.Name);
}

function ServerStopTerAngreal()
{
	if (WOTPlayer(Owner) != None)
		WOTPlayer(Owner).CeaseUsingAngreal();
}

// M4.2: this player's Light Orb (HUD timer, active slot, and why it ended).
function UpdateOrbState()
{
	local CoopLightOrb O, Mine;

	foreach AllActors(class'CoopLightOrb', O)
		if (O.Chan == self)
		{
			if (!O.bEnded)
				Mine = O;
			else if (bOrbUp && O.EndReason != 0)
			{
				OrbEndReason = O.EndReason;
				OrbEndSerial++;
				bOrbUp = false;
			}
		}
	if (Mine == None)
	{
		OrbHalves = 0;
		return;
	}
	bOrbUp = true;
	OrbHalves = Max(Mine.LeftHalves, 1);
	OrbMaxHalves = Mine.MaxHalves;
}

// M4.1: the Spirit Ward this player stands in (HUD timer and the protected-state indicator).
function UpdateWardState(Pawn P)
{
	local CoopWard W;

	W = class'CoopWard'.static.WardAt(self, P.Location);
	if (W == None || P.Health <= 0)
	{
		WardTenths = 0;
		return;
	}
	WardTenths = Max(W.LeftTenths, 1);
	WardMaxTenths = W.MaxTenths;
}

// M4.1: a refused cast (no power, cooldown, no target, exhausted, linked...) - the HUD flashes
// the slot and says why, instead of a console line only.
function NoteRefusal(int Slot, string Why)
{
	FailSlot = Clamp(Slot, 0, 254);
	FailReason = Why;
	FailSerial++;
}

// Server: a weave of HUD slot Slot was cast (visual feedback on every client).
function NoteCast(int Slot)
{
	LastCastSlot = Slot;
	CastSerial++;
}

// M3.3: One Power visuals on every client from replicated state (ChannelState, Source,
// ShieldUntil). The local player's own effects are hidden from its first-person view
// (bOwnerNoSee); everybody else sees them.
simulated function UpdateFx()
{
	local Pawn P;
	local bool bHolding;
	local byte Want;

	P = ChannelerPawn;
	if (P == None)
		P = Pawn(Owner);
	if (P == None || P.bDeleteMe)
		P = FindRelevantPawn();
	bHolding = P != None && !P.bDeleteMe && bAlive && Source != SRC_NONE
		&& (ChannelState == CS_HOLDING || ChannelState == CS_LINKED);
	if (!bHolding && FxWhyLogged < 3 && (ChannelState == CS_HOLDING || ChannelState == CS_LINKED))
	{
		FxWhyLogged++;
		Log("WOTMOD-COOP: fx no aura for " $ PlayerName $ " pawn=" $ P $ " alive=" $ bAlive $ " source=" $ Source $ " netmode=" $ Level.NetMode);
	}
	Want = 0;
	if (bHolding && ChannelState == CS_LINKED)
		Want = 2;
	else if (bHolding)
		Want = 1;
	// M4.5 D7: every weave takes form at the channeler's hands (AssetPipeline Arcane Weaving), and taking
	// the Source flares briefly - on every client, from the replicated cast counter and state
	if (!bFormInit)
	{
		bFormInit = true;
		SeenFormCast = CastSerial;
	}
	else if (CastSerial != SeenFormCast)
	{
		SeenFormCast = CastSerial;
		SpawnWeaveForm(P, false);
	}
	if (Want != 0 && LocalAuraState == 0)
		SpawnWeaveForm(P, true);
	if (Want != LocalAuraState)
	{
		if (LocalAura != None)
			LocalAura.FadeOut();
		LocalAura = None;
		if (Want != 0)
		{
			LocalAura = Spawn(class'CoopAura', P,, P.Location);
			if (LocalAura != None)
			{
				if (Want == 2)
					LocalAura.Init(P, Source, 1.0, HideForOwner(P));
				else
					LocalAura.Init(P, Source, 0.8, HideForOwner(P));
			}
			Log("WOTMOD-COOP: fx aura " $ SourceName() $ " on " $ PlayerName $ " state=" $ ChannelState $ " netmode=" $ Level.NetMode);
		}
		LocalAuraState = Want;
	}
	if (ShieldTenths > 0 && P != None && !P.bDeleteMe && bAlive)
	{
		if (LocalShieldFx == None)
		{
			LocalShieldFx = Spawn(class'CoopAirShieldFx', P,, P.Location);
			if (LocalShieldFx != None)
				LocalShieldFx.Init(P, Source, HideForOwner(P));
			Log("WOTMOD-COOP: fx air shield " $ SourceName() $ " on " $ PlayerName $ " netmode=" $ Level.NetMode);
		}
	}
	else if (LocalShieldFx != None)
	{
		LocalShieldFx.FadeOut();
		LocalShieldFx = None;
	}
	// own effects: hidden in first person (the HUD draws them at the screen edges), visible when
	// the player looks at themselves from behind (behindview)
	if (P != None && HideForOwner(P) != bOwnerHidden)
	{
		bOwnerHidden = HideForOwner(P);
		if (LocalAura != None)
			LocalAura.SetOwnerHidden(bOwnerHidden);
		if (LocalShieldFx != None)
			LocalShieldFx.SetOwnerHidden(bOwnerHidden);
	}
	UpdateCircleFx(P, bHolding);
}

simulated function SpawnWeaveForm(Pawn P, bool bEmbrace)
{
	local CoopWeaveForm F;

	if (P == None || P.bDeleteMe || !bAlive || Source == SRC_NONE)
		return;
	// M4.5 forms need the AssetPipeline frames; the M4.6 forms the renderer's woven strands
	if (!class'CoopApFx'.static.Use() && !(class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self)))
		return;
	F = Spawn(class'CoopWeaveForm', P,, P.Location);
	if (F != None)
		F.Init(P, Source, bEmbrace, LastCastSlot);
	if (FxWhyLogged < 6)
	{
		FxWhyLogged++;
		Log("WOTMOD-COOP: fx weave form " $ SourceName() $ " on " $ PlayerName $ " embrace=" $ bEmbrace $ " netmode=" $ Level.NetMode
			$ " wanted=" $ class'CoopApFx'.static.Wanted() $ " strands=" $ class'CoopStrandFx'.static.Drawn(self) $ " strandsform=" $ (F != None && F.bStrands));
	}
}

// M4 B7: circle visuals from the replicated circle state - a member's power flows to the leader,
// the leader carries a sigil, a pending offer shows a pulsing thread from the inviter.
simulated function UpdateCircleFx(Pawn P, bool bHolding)
{
	local Pawn L;
	local bool bMember, bLeader;

	bMember = Circle != None && Circle.Leader != None && P != None && bAlive;
	bLeader = bMember && Circle.Leader == self;
	if (bMember && !bLeader)
		L = Circle.Leader.GetPawn();
	if (bMember && !bLeader && L != None)
	{
		if (LinkFx == None || LinkFx.To != L)
		{
			if (LinkFx != None)
				LinkFx.Destroy();
			LinkFx = Spawn(class'CoopLinkFx', P,, P.Location);
			LinkFx.Init(0, P, L, Source);
		}
		if (Circle.Leader.CastSerial != SeenLeaderCast)
			LinkFx.Flash();
	}
	else if (LinkFx != None)
	{
		LinkFx.FadeOut();
		LinkFx = None;
	}
	if (bLeader)
	{
		if (SigilFx == None)
		{
			SigilFx = Spawn(class'CoopLinkFx', P,, P.Location);
			SigilFx.Init(1, P, None, Source);
		}
		if (CastSerial != SeenLeaderCast)
			SigilFx.Flash();
	}
	else if (SigilFx != None)
	{
		SigilFx.FadeOut();
		SigilFx = None;
	}
	if (PendingInviteFrom != None && P != None && PendingInviteFrom.GetPawn() != None)
	{
		if (InviteFx == None)
		{
			InviteFx = Spawn(class'CoopLinkFx', P,, P.Location);
			InviteFx.Init(2, PendingInviteFrom.GetPawn(), P, PendingInviteFrom.Source);
		}
	}
	else if (InviteFx != None)
	{
		InviteFx.FadeOut();
		InviteFx = None;
	}
	if (Circle != None && Circle.Leader != None)
		SeenLeaderCast = Circle.Leader.CastSerial;
}

simulated function Pawn GetPawn()
{
	if (ChannelerPawn != None && !ChannelerPawn.bDeleteMe)
		return ChannelerPawn;
	if (Pawn(Owner) != None && !Owner.bDeleteMe)
		return Pawn(Owner);
	return FindRelevantPawn();
}

// True when P is this client's own pawn seen in first person.
simulated function bool HideForOwner(Pawn P)
{
	return IsViewedBy(P) && !PlayerPawn(P).bBehindView;
}

// A replicated pawn reference arrives as None while that pawn is not relevant to this client and is
// not re-sent later; once the pawn becomes visible it is found by its player name (every 0.5 s).
simulated function Pawn FindRelevantPawn()
{
	local Pawn Q;

	if (Level.TimeSeconds < NextPawnSearch)
		return CachedPawn;
	NextPawnSearch = Level.TimeSeconds + 0.5;
	CachedPawn = None;
	foreach AllActors(class'Pawn', Q)
		if (Q.PlayerReplicationInfo != None && Q.PlayerReplicationInfo.PlayerName == PlayerName && !Q.bDeleteMe)
		{
			CachedPawn = Q;
			break;
		}
	return CachedPawn;
}

// True when P is the pawn this client views from (its own first-person view).
simulated function bool IsViewedBy(Pawn P)
{
	return PlayerPawn(P) != None && Viewport(PlayerPawn(P).Player) != None;
}

simulated function Destroyed()
{
	if (LocalAura != None)
		LocalAura.Destroy();
	if (LocalShieldFx != None)
		LocalShieldFx.Destroy();
	if (LinkFx != None)
		LinkFx.Destroy();
	if (SigilFx != None)
		SigilFx.Destroy();
	if (InviteFx != None)
		InviteFx.Destroy();
	Super.Destroyed();
}

// ---------------------------------------------------------------------------------------------
// Client requests (validated on the server)

function ServerEmbrace(bool bHold)
{
	if (Source == SRC_NONE || !IsAlive())
		return;
	if (ChannelState == CS_EXHAUSTED)
		return;
	if (Circle != None)
	{
		if (bHold)
			return;
		// M4.5 C6: releasing the Source lets go of the link (a linked channeler holds it for the circle)
		bSelfRelease = true;
		Circle.RemoveMember(self, "released the Source");
		class'CoopFxEvent'.static.Send(self, 13, Source, Owner.Location);
		ChannelState = CS_IDLE;
		Log("WOTMOD-COOP: " $ PlayerName $ " releases the Source and leaves the circle");
		return;
	}
	if (!bHold)
		bSelfRelease = true;
	if (bHold && ChannelState == CS_IDLE)
		class'CoopFxEvent'.static.Send(self, 12, Source, Owner.Location);
	else if (!bHold && ChannelState == CS_HOLDING)
		class'CoopFxEvent'.static.Send(self, 13, Source, Owner.Location);
	if (bHold)
		ChannelState = CS_HOLDING;
	else
		ChannelState = CS_IDLE;
	Log("WOTMOD-COOP: " $ PlayerName $ " " $ Eval(bHold, "embraces", "releases") $ " the Source");
}

function ServerInvite(string TargetName)
{
	local ChannelerInfo T;
	local string Why;

	T = CoopGame(Level.Game).FindChannelerByName(TargetName);
	if (T == None)
		Why = "no such channeler";
	else if (T == self)
		Why = "cannot link with oneself";
	else
		Why = class'CoopCircle'.static.InviteError(self, T);
	if (Why != "")
	{
		Log("WOTMOD-COOP: invite " $ PlayerName $ " -> " $ TargetName $ " rejected: " $ Why);
		PlayerPawn(Owner).ClientMessage("Link refused: " $ Why);
		FailReason = Why;	// M4.5: the HUD says why (e.g. the Source is not held)
		FailSlot = 255;
		FailSerial++;
		return;
	}
	T.PendingInviteFrom = self;
	T.InviteTime = Level.TimeSeconds;
	Log("WOTMOD-COOP: invite " $ PlayerName $ " -> " $ T.PlayerName $ " pending consent");
	PlayerPawn(T.Owner).ClientMessage(PlayerName $ " offers to link. Type: circle accept / circle decline");
}

function ServerRespond(bool bAccept)
{
	local ChannelerInfo From;
	local string Why;

	From = PendingInviteFrom;
	PendingInviteFrom = None;
	if (From == None || From.bDeleteMe)
	{
		Log("WOTMOD-COOP: " $ PlayerName $ " answered but no invitation is pending");
		return;
	}
	if (Level.TimeSeconds - InviteTime > INVITE_SECONDS)
	{
		Log("WOTMOD-COOP: " $ PlayerName $ " answered too late: the invitation expired");
		return;
	}
	if (!bAccept)
	{
		Log("WOTMOD-COOP: " $ PlayerName $ " declined the link with " $ From.PlayerName);
		return;
	}
	// M4.5 C6: only a channeler holding the Source can be linked; the offer stays open meanwhile
	// (embracing to cast never accepts a link by itself)
	if (ChannelState != CS_HOLDING)
	{
		PendingInviteFrom = From;
		PlayerPawn(Owner).ClientMessage("Embrace the Source to accept the link.");
		FailReason = "embrace the Source to accept the link";
		FailSlot = 255;
		FailSerial++;
		Log("WOTMOD-COOP: accept by " $ PlayerName $ " deferred: the Source is not held (state " $ ChannelState $ ")");
		return;
	}
	Why = class'CoopCircle'.static.InviteError(From, self);	// state may have changed meanwhile
	if (Why != "")
	{
		Log("WOTMOD-COOP: accept by " $ PlayerName $ " rejected: " $ Why);
		return;
	}
	if (From.Circle == None)
	{
		From.Circle = Spawn(class'CoopCircle');
		From.Circle.Form(From);
	}
	From.Circle.AddMember(self);
}

function ServerLeaveCircle()
{
	bSelfRelease = true;
	if (Circle != None)
		Circle.RemoveMember(self, "left the circle");
}

function ServerDissolveCircle()
{
	if (Circle != None && Circle.Leader == self)
		Circle.Dissolve("released by the leader " $ PlayerName);
}

// The player asks to stand up again: allowed outside waves, refused during a wave (the fallen
// wait for the respite). WoT's own multiplayer Dying state does not respawn on fire, so the
// game handles respawn explicitly (also automatically, see CoopGame.AutoRespawn).
function ServerRequestRespawn()
{
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	if (P == None || P.Health > 0)
		return;
	if (!CoopGame(Level.Game).RespawnAllowed())
	{
		Log("WOTMOD-COOP: respawn refused for " $ PlayerName $ " until the respite (phase " $ CoopGame(Level.Game).Coop.PhaseName() $ ")");
		P.ClientMessage("The fallen rise again at the respite.");
		return;
	}
	Log("WOTMOD-COOP: respawn requested by " $ PlayerName);
	P.ServerReStartPlayer();
}

function ServerPassLeadership(string TargetName)
{
	local ChannelerInfo T;

	T = CoopGame(Level.Game).FindChannelerByName(TargetName);
	if (Circle == None || Circle.Leader != self)
		Log("WOTMOD-COOP: pass refused for " $ PlayerName $ ": only the circle leader can pass the lead");
	else if (T == None || T.Circle != Circle || T == self)
		Log("WOTMOD-COOP: pass refused for " $ PlayerName $ ": " $ TargetName $ " is not another member of the circle");
	else
		Circle.PassLeadership(T);
}

// ---------------------------------------------------------------------------------------------
// Lobby and end-of-match requests (M4). The server checks who asks and in which phase; a client
// can only change its own source and readiness, and only the host changes the match settings.

function ServerSetSource(byte NewSource)
{
	if (CoopGame(Level.Game) == None || !CoopGame(Level.Game).InLobby() || (NewSource != SRC_SAIDIN && NewSource != SRC_SAIDAR))
	{
		Log("WOTMOD-COOP: source change refused for " $ PlayerName $ " (" $ NewSource $ ")");
		return;
	}
	if (Circle != None)
		Circle.RemoveMember(self, "left the circle");
	Source = NewSource;
	SetAffinities();
	bReady = false;
	Log("WOTMOD-COOP: lobby " $ PlayerName $ " chooses " $ SourceName());
}

function ServerSetReady(bool bNewReady)
{
	if (CoopGame(Level.Game) == None || !CoopGame(Level.Game).InLobby())
		return;
	bReady = bNewReady;
	CoopGame(Level.Game).Coop.ReadyCount = CoopGame(Level.Game).CountReady();
	Log("WOTMOD-COOP: lobby " $ PlayerName $ " ready=" $ bReady);
}

function ServerLobbyOption(name Opt, int Dir)
{
	if (!bHost)
	{
		Log("WOTMOD-COOP: lobby option refused for " $ PlayerName $ " (not the host)");
		return;
	}
	CoopGame(Level.Game).LobbyOption(Opt, Dir);
}

function ServerLobbyStart()
{
	if (!bHost)
	{
		Log("WOTMOD-COOP: lobby start refused for " $ PlayerName $ " (not the host)");
		return;
	}
	CoopGame(Level.Game).LobbyStart(self);
}

// Choice 1: fight again with the same settings; 2: return to the lobby.
function ServerAfterMatch(byte Choice)
{
	if (!bHost)
	{
		Log("WOTMOD-COOP: after-match choice refused for " $ PlayerName $ " (not the host)");
		return;
	}
	CoopGame(Level.Game).AfterMatch(Choice);
}

// Server: back to a fresh state for a new match (retry / lobby).
function ResetForMatch()
{
	if (Circle != None)
		Circle.RemoveMember(self, "left the circle");
	Power = Capacity;
	ChannelState = CS_IDLE;
	ShieldUntil = 0;
	ExhaustedUntil = 0;
	Casts = 0;
	RefusedCasts = 0;
	Contributed = 0;
	ShieldAbsorbed = 0;
	StatKills = 0;
	StatDamage = 0;
	StatTaken = 0;
	StatDeaths = 0;
	StatAbsorbed = 0;
	DeathCause = "";
	RelinkAt = 0;
}

// Casting request from a client: the server aims and casts (server-authoritative).
function ServerWeave(name WeaveName)
{
	local Inventory Inv;

	if (!IsAlive())
		return;
	for (Inv = Pawn(Owner).Inventory; Inv != None; Inv = Inv.Inventory)
		if (Inv.Class.Name == WeaveName)	// exact class: CoopCircleLance is a CoopWeaveLance
		{
			// aim assist for projectile weaves: nearest Shadowspawn in sight, else where the player looks
			if (CoopWeaveLance(Inv) != None || CoopWeaveFireball(Inv) != None)
			{
				LastTarget = CoopGame(Level.Game).FindTarget(Pawn(Owner), 4000);
				if (LastTarget != None)
					CoopGame(Level.Game).AimAt(Pawn(Owner), LastTarget);
				else
					Log("WOTMOD-COOP: " $ PlayerName $ " has no Shadowspawn in sight, weaving where they look");
			}
			AngrealInventory(Inv).Cast();
			AngrealInventory(Inv).UnCast();
			return;
		}
	Log("WOTMOD-COOP: " $ PlayerName $ " has no weave " $ WeaveName);
}

// ---------------------------------------------------------------------------------------------
// M4.7.2: chat. The server takes the sender from this ChannelerInfo (never from the client), limits the length and the rate,
// and delivers to the channel's audience: 0 everyone, 1 the defenders (team), 2 the sender's circle, 3 one player (whisper).
// Every message reaches clients through ClientChat on their own ChannelerInfo (reliable, owner-only).

const CHAT_MAX = 160;
const CHAT_PER_WINDOW = 6;		// messages per 5 s

function ServerChat(string Msg, byte Channel, string To)
{
	local ChannelerInfo C;
	local int n;

	Msg = Left(Msg, CHAT_MAX);
	while (Left(Msg, 1) == " ")
		Msg = Mid(Msg, 1);
	if (Msg == "" || Channel > 3)
		return;
	if (Level.TimeSeconds - ChatWindowStart > 5.0)
	{
		ChatWindowStart = Level.TimeSeconds;
		ChatInWindow = 0;
	}
	if (++ChatInWindow > CHAT_PER_WINDOW)
	{
		ChatDropped++;
		if (ChatInWindow == CHAT_PER_WINDOW + 1)
			ClientChat("", "You are sending messages too fast - wait a moment.", 4);
		return;
	}
	if (Channel == 3)
	{
		foreach AllActors(class'ChannelerInfo', C)
			if (C.PlayerName ~= To && C != self)
			{
				C.ClientChat(PlayerName, Msg, 3);
				ClientChat("to " $ C.PlayerName, Msg, 3);
				Log("WOTMOD-COOP: chat whisper " $ PlayerName $ " -> " $ C.PlayerName $ " (" $ Len(Msg) $ " chars)");
				return;
			}
		ClientChat("", "No player called '" $ Left(To, 24) $ "' here.", 4);
		return;
	}
	if (Channel == 2 && Circle == None)
	{
		ClientChat("", "You are not in a circle.", 4);
		return;
	}
	foreach AllActors(class'ChannelerInfo', C)
		if (Channel != 2 || C.Circle == Circle)
		{
			C.ClientChat(PlayerName, Msg, Channel);
			n++;
		}
	Log("WOTMOD-COOP: chat " $ PlayerName $ " channel=" $ Channel $ " to " $ n $ " (" $ Len(Msg) $ " chars)");
}

// a line for this channeler's own chat (Kind: 0 all, 1 team, 2 circle, 3 whisper, 4 system/feedback, 5 wave, 6 circle event)
simulated function ClientChat(string Who, string Msg, byte Kind)
{
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	if (P != None && CoopHUD(P.myHUD) != None)
		CoopHUD(P.myHUD).AddChat(Who, Msg, Kind);
}

// M4.7.3: Balefire (Fogo Devastador) - command-only (/cast balefire, /cast fogodevastador; /stop), never a weave slot, never
// unlocked: anyone who can channel and has the Power may weave it. Takes the Source if it is not held (the usual embrace -
// an exhausted or linked channeler is refused as for any weave), pays an initial cost through TryCast (the same rules as every
// weave: Source, life, exhaustion, circle leadership, element affinity), then the beam (CoopBalefire) drains Power every tick.
function ServerBalefire(bool bStart)
{
	local string Why;

	if (!bStart)
	{
		if (Balefire != None && !Balefire.bDeleteMe && !Balefire.bEnded)
			Balefire.Finish("stopped by the channeler");
		else
			ClientChat("", "Balefire is not woven.", 4);
		return;
	}
	if (Balefire != None && !Balefire.bDeleteMe && !Balefire.bEnded)
	{
		ClientChat("", "Balefire is already woven - /stop ends it.", 4);
		return;
	}
	if (!IsAlive())
	{
		ClientChat("", "Balefire: you cannot channel now.", 4);
		return;
	}
	// after Victory or Defeat only (M4.8 fix: "Phase >= 3" also refused it in the lobby, phase 5 - the owner's first try)
	if (CoopGame(Level.Game) != None && CoopGame(Level.Game).Coop != None
		&& (CoopGame(Level.Game).Coop.Phase == 3 || CoopGame(Level.Game).Coop.Phase == 4))
	{
		ClientChat("", "Balefire: the defence is over.", 4);
		return;
	}
	if (ChannelState == CS_IDLE && Circle == None)
		ServerEmbrace(true);		// the Source taken first, as the owner asked
	if (!TryCast(BALEFIRE_COST, 4, false, Why))
	{
		ClientChat("", "Balefire: " $ Why, 4);
		NoteRefusal(254, Why);	// no weave slot: the reason only
		return;
	}
	Balefire = Spawn(class'CoopBalefire', Owner,, Owner.Location);
	if (Balefire == None)
		return;
	Balefire.Start(self, Pawn(Owner));
	LastCastAt = Level.TimeSeconds;
	ClientChat("", "Balefire - /stop to end it.", 4);
}

// M4.7.1: the Fire key released after holding - the Fire Stream stops (tap/hold input, CoopHUD). No refund, as before.
function ServerFireRelease()
{
	local Inventory Inv;

	if (Pawn(Owner) == None)
		return;
	for (Inv = Pawn(Owner).Inventory; Inv != None; Inv = Inv.Inventory)
		if (CoopWeaveFire(Inv) != None && CoopWeaveFire(Inv).Stream != None && !CoopWeaveFire(Inv).Stream.bDeleteMe)
		{
			CoopWeaveFire(Inv).Stream.Finish("the key was released");
			CoopWeaveFire(Inv).Stream = None;
		}
}

// ---------------------------------------------------------------------------------------------
// Client side

simulated function bool IsLocallyOwned()
{
	// a Viewport, not a NetConnection: on a listen server remote players also have a Player
	return PlayerPawn(Owner) != None && Viewport(PlayerPawn(Owner).Player) != None;
}

// Automated tests only: performs the scenario's player actions through real console commands
// (exec in CoopHUD -> replicated server function), so the network path is the one players use.
simulated function ClientScript()
{
	local PlayerPawn P;
	local int T;

	if (ClientState == None)
		foreach AllActors(class'CoopState', ClientState)
			break;
	if (ClientState == None)
		return;
	P = PlayerPawn(Owner);
	// consent is asked from the invited player; tests answer through the console
	if (PendingInviteFrom == None)
		bRespondedToInvite = false;
	else if (!bRespondedToInvite && ClientState.TestPlan != "" && InStr(ClientState.TestPlan, "noanswer-" $ PlayerName) < 0
		&& InStr(ClientState.TestPlan, "m45") != 0)
	{
		bRespondedToInvite = true;
		if (InStr(ClientState.TestPlan, "decline-" $ PlayerName) >= 0 && !bDeclinedOnce)
		{
			bDeclinedOnce = true;
			P.ConsoleCommand("circle decline");
		}
		else
		{
			if (ChannelState == CS_IDLE)
				P.ConsoleCommand("embrace");	// M4.5: only a channeler holding the Source can accept
			P.ConsoleCommand("circle accept");
		}
	}
	for (T = 0; T < 3; T++)
		if (ShotAt[T] > 0 && Level.TimeSeconds >= ShotAt[T])
		{
			ShotAt[T] = 0;
			TestShot(P);
		}
	if (BurstLeft > 0 && Level.TimeSeconds >= BurstNext)
	{
		Log("WOTMOD-COOP: m461 shot " $ BurstTag $ "-f" $ BurstN $ " dt=" $ int(1000 * (Level.TimeSeconds - BurstStart)) $ "ms");
		TestShot(P);
		BurstN++;
		BurstLeft--;
		BurstNext = Level.TimeSeconds + BurstEvery;
	}
	T = ClientState.SessionTick;
	if (T == LastScriptTick)
		return;
	LastScriptTick = T;
	if (T % 5 == 0)
		Log("WOTMOD-COOP: client " $ PlayerName $ " sees t=" $ T $ " phase=" $ ClientState.PhaseName()
			$ " wave=" $ ClientState.Wave $ " enemies=" $ ClientState.EnemiesLeft $ " alive=" $ ClientState.PlayersAlive
			$ "/" $ ClientState.PlayersTotal $ " myhp=" $ P.Health $ " power=" $ int(Power) $ "/" $ int(Capacity)
			$ " state=" $ ChannelState $ " circle=" $ Circle $ " event=" $ ClientState.LastEvent);
	// M4.5: offering and accepting a link need the Source held - the circle scenarios embrace first
	if ((InStr(ClientState.TestPlan, "circle") == 0 || InStr(ClientState.TestPlan, "range") == 0 || ClientState.TestPlan == "vfx")
		&& ClientState.ScriptTick == 2 && ChannelState == CS_IDLE)	// vfx2 takes the Source itself (t=3)
		P.ConsoleCommand("embrace");
	if (ClientState.TestPlan == "circlecombat" && ClientState.ScriptTick >= 0)
		CircleCombatScript(P, ClientState.ScriptTick, T);
	else if (InStr(ClientState.TestPlan, "circle") == 0 && ClientState.ScriptTick >= 0)
		CircleScript(P, ClientState.ScriptTick);
	if (InStr(ClientState.TestPlan, "range") == 0 && ClientState.ScriptTick >= 0)
		RangeScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "weaves" && ClientState.Phase == 1 && P.Health > 0)
		WeavesScript(P, T);
	if (ClientState.TestPlan == "vfx" && ClientState.ScriptTick >= 0)
		VfxScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "ui" && ClientState.ScriptTick >= 0)
		UiScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m41" && ClientState.ScriptTick >= 0)
		M41Script(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "fogab" && ClientState.ScriptTick >= 0)
		FogScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "orb" && ClientState.ScriptTick >= 0)
		OrbScript(P, ClientState.ScriptTick);
	if (InStr(ClientState.TestPlan, "m42") == 0 && ClientState.ScriptTick >= 0)
		M42Script(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "hudres" && ClientState.ScriptTick >= 0)
		HudResScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m43" && ClientState.ScriptTick >= 0)
		M43Script(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "aoab" && ClientState.ScriptTick >= 0)
		AOABScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m45" && ClientState.ScriptTick >= 0)
		M45Script(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m45mp" && ClientState.ScriptTick >= 0)
		M45MPScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m45vfx" && ClientState.ScriptTick >= 0)
		M45VfxScript(P, ClientState.ScriptTick);
	if (InStr(ClientState.TestPlan, "m46orb") == 0 && ClientState.ScriptTick >= 0)
		M46OrbScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m46strands" && ClientState.ScriptTick >= 0)
		M46StrandScript(P, ClientState.ScriptTick);
	if (InStr(ClientState.TestPlan, "m46weaves") == 0 && ClientState.ScriptTick >= 0)
		M46WeavesScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m46soft" && ClientState.ScriptTick >= 0)
		M46SoftScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m461orb" && ClientState.ScriptTick >= 0)
		class'CoopTest461'.static.Orb(self, P, ClientState.ScriptTick);		// M4.6.1
	if (InStr(ClientState.TestPlan, "m48") == 0 && ClientState.ScriptTick >= 0)
		class'CoopTest48'.static.Waves(self, P, ClientState.ScriptTick, T);		// M4.8
	if (ClientState.TestPlan == "m471fx" && ClientState.ScriptTick >= 0)
		class'CoopTest471'.static.Fx(self, P, ClientState.ScriptTick);		// M4.7.1
	if (ClientState.TestPlan == "m473solo" && ClientState.ScriptTick >= 0)
		class'CoopTest473'.static.Solo(self, P, ClientState.ScriptTick);		// M4.7.3
	if (ClientState.TestPlan == "m473boss" && ClientState.ScriptTick >= 0)
		class'CoopTest473'.static.Boss(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m473mp" && ClientState.ScriptTick >= 0)
		class'CoopTest473'.static.Multi(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m48key" && ClientState.ScriptTick >= 0)
		class'CoopTest48'.static.Key(self, P, ClientState.ScriptTick);		// M4.8 Fire key
	if (ClientState.TestPlan == "m49world" && ClientState.ScriptTick >= 0)
		class'CoopTest47'.static.World(self, P, ClientState.ScriptTick);		// M4.9 audit captures
	if (ClientState.TestPlan == "m473reg" && ClientState.ScriptTick >= 0)
		class'CoopTest473'.static.Reg(self, P, ClientState.ScriptTick);		// M4.8 regressions
	if (ClientState.TestPlan == "m473mash" && ClientState.ScriptTick >= 0)
		class'CoopTest473'.static.Mash(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m472solo" && ClientState.ScriptTick >= 0)
		class'CoopTest472'.static.Solo(self, P, ClientState.ScriptTick);		// M4.7.2
	if (ClientState.TestPlan == "m472mp" && ClientState.ScriptTick >= 0)
		class'CoopTest472'.static.Multi(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m471seq" && ClientState.ScriptTick >= 0)
		class'CoopTest471'.static.Seq(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m471rig" && ClientState.ScriptTick >= 0)
		class'CoopTest471'.static.Rig(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m47glow" && ClientState.ScriptTick >= 0)
		class'CoopTest47'.static.Glow(self, P, ClientState.ScriptTick);		// M4.7
	if (ClientState.TestPlan == "m47fx" && ClientState.ScriptTick >= 0)
		class'CoopTest47'.static.Fx(self, P, ClientState.ScriptTick);		// M4.7
	if (ClientState.TestPlan == "m47env" && ClientState.ScriptTick >= 0)
		class'CoopTest47'.static.Env(self, P, ClientState.ScriptTick);		// M4.7
	if (ClientState.TestPlan == "m461camera" && ClientState.ScriptTick >= 0)
		class'CoopTest461'.static.Camera(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m461myrd" && ClientState.ScriptTick >= 0)
		class'CoopTest461'.static.Myrd(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m461weaves" && ClientState.ScriptTick >= 0)
		class'CoopTest461'.static.Weaves(self, P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "m46nav" && ClientState.ScriptTick == 2 && !bNavLogged)
	{
		bNavLogged = true;
		NavLog();
	}
	// M4 perf: real combat with every weave, no screenshots (clean frame-time measurement)
	// M4.1 D3: "perfquiet" is the same fight without any screenshot (spike attribution)
	if (InStr(ClientState.TestPlan, "perf") == 0 && ClientState.ScriptTick == 3)
		P.ConsoleCommand("ToggleSource");
	// M4.2/M4.3 perf: a Light Orb in both runs; "perfquiet-off" turns AO, dynamic shadows and the
	// per-pixel spell lights off (the M4.1-equivalent renderer cost) for the comparison
	if (InStr(ClientState.TestPlan, "perf") == 0 && ClientState.ScriptTick == 4)
		P.ConsoleCommand("weave light");
	if (ClientState.TestPlan == "perfquiet-off" && ClientState.ScriptTick == 1)
	{
		P.ConsoleCommand("WOTLOOK AO 0");
		P.ConsoleCommand("WOTLOOK SHADOWS 0");
		P.ConsoleCommand("WOTLOOK SPELL 0");
	}
	if (InStr(ClientState.TestPlan, "perf") == 0 && ClientState.Phase == 1 && ClientState.ScriptTick % 31 == 0)
		P.ConsoleCommand("weave light");
	// M4.8 performance: perfquiet-bale - the same quiet fight (no screenshots) with Balefire held the whole wave (the Power kept full), its cost
	// measured against perfquiet under the same conditions
	if (ClientState.TestPlan == "perfquiet-bale" && ClientState.Phase == 1 && P.Health > 0)
	{
		AimAtNearest(P, 3000);
		if (Role == ROLE_Authority)
			Power = Capacity;
		if (Balefire == None && T % 2 == 0)
			ServerBalefire(true);
	}
	else if ((InStr(ClientState.TestPlan, "perf") == 0 || InStr(ClientState.TestPlan, "m48") == 0) && ClientState.Phase == 1 && P.Health > 0)
		WeavesScript(P, T);
	if (ClientState.TestPlan == "mash" && ClientState.Phase == 1 && T % 2 == 0)
		TestShot(P);
	if (ClientState.TestPlan == "lobby" && ClientState.ScriptTick >= 0)
		LobbyScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "lobbysolo" && ClientState.ScriptTick >= 0)
		LobbySoloScript(P, ClientState.ScriptTick);
	if (ClientState.TestPlan == "vfx2" && ClientState.ScriptTick >= 0)
		Vfx2Script(P, ClientState.ScriptTick, T);
	if (ClientState.TestPlan == "combat" && ClientState.Phase == 1 && P.Health > 0 && T % 2 == 0)
		P.ConsoleCommand("weave lance");
	if (ClientState.TestPlan == "atmo" && PlayerName == "P1" && (T == 6 || ClientState.Phase == 1 && T % 9 == 0
		|| ClientState.Phase == 3 && T % 4 == 0))
		TestShot(P);
	if (ClientState.TestPlan == "waves" && ClientState.Phase == 1 && P.Health > 0 && T % 2 == 0
		&& (PlayerName == "P1" || PlayerName == "P3"))
		P.ConsoleCommand("weave lance");
	if ((ClientState.TestPlan == "waves" || ClientState.TestPlan == "respawn") && P.Health <= 0)
	{
		Log("WOTMOD-COOP: client " $ PlayerName $ " is down and asks to respawn (t=" $ T $ ")");
		P.ConsoleCommand("fire");
		P.ConsoleCommand("respawn");
	}
	if (PlayerName == "P1" && ClientState.TestPlan != "" && InStr(ClientState.TestPlan, "perfquiet") != 0 && (ClientState.Phase == 1 && !bShotInWave
		|| T == ClientState.ClientExitTick - 2))
	{
		if (ClientState.Phase == 1)
			bShotInWave = true;
		TestShot(P);
	}
	if (Level.NetMode == NM_Client && ClientState.ClientExitTick > 0 && T >= ClientState.ClientExitTick && !bExitSent)
	{
		bExitSent = true;
		Log("WOTMOD-COOP: client " $ PlayerName $ " exiting at tick " $ T);
		P.ConsoleCommand("exit");
	}
}

// Milestone 2 scenarios (P1, P2 saidar; P3, P4 saidin). Expectations: experiments/M2-coop/RESULTS.md.
// weaves: every new weave against the real wave, in sight.
simulated function WeavesScript(PlayerPawn P, int T)
{
	// anyone with Shadowspawn at arm's length heaves the ground (cooldown permitting)
	if (EnemyNear(P, 380) && T % 2 == 1)
	{
		P.ConsoleCommand("weave shockwave");
		return;
	}
	if (PlayerName == "P1")
	{
		if (T % 8 == 3)
			P.ConsoleCommand("weave stream");		// M4.7.1: the Fire Stream and the Fireball in the fight too
		else if (T % 8 == 7)
			P.ConsoleCommand("weave fireball");
		else if (T % 4 == 0)
			P.ConsoleCommand("weave bind");
		else if (T % 2 == 0)
			P.ConsoleCommand("weave lance");
	}
	if (PlayerName == "P2")
	{
		if (T % 8 == 3)
			P.ConsoleCommand("weave fireball");
		else if (T % 8 == 0)
			P.ConsoleCommand("weave shield");
		else if (T % 2 == 1)
			P.ConsoleCommand("weave lance");
	}
	if (PlayerName == "P3")
	{
		// as a player would: the shockwave when Shadowspawn are close, the lance otherwise
		if (EnemyNear(P, 400))
			P.ConsoleCommand("weave shockwave");
		else if (T % 2 == 0)
			P.ConsoleCommand("weave lance");
	}
	if (PlayerName == "P4")
	{
		if (T % 5 == 0)
			P.ConsoleCommand("weave bind");
		else if (T % 2 == 1)
			P.ConsoleCommand("weave lance");
	}
	// M4.1: the Spirit Ward when Shadowspawn come close, the Fire Stream aimed at the nearest one
	if (PlayerName == "P2" && EnemyNear(P, 600) && T % 6 == 2)
		P.ConsoleCommand("weave ward");
	if ((PlayerName == "P1" || PlayerName == "P3") && AimAtNearest(P, 720) && T % 7 == 3)
		P.ConsoleCommand("weave fire");
}

// Tests only: a screenshot, logged so frame spikes can be attributed (M4.1 D3: each costs ~120 ms).
// M4.7.1 tests: N screenshots every Every seconds from Delay on, tagged <Tag>-f0.. with their time since the start
simulated function Burst(string Tag, int N, float Every, optional float Delay)
{
	BurstTag = Tag;
	BurstLeft = N;
	BurstN = 0;
	BurstEvery = Every;
	BurstStart = Level.TimeSeconds;
	BurstNext = Level.TimeSeconds + Delay;
}

simulated function TestShot(PlayerPawn P)
{
	Log("WOTMOD-COOP: screenshot requested t=" $ ClientState.SessionTick);
	P.ConsoleCommand("shot");
}

// Tests only: turn the view to the nearest Shadowspawn in reach (as a player aiming would).
simulated function bool AimAtNearest(PlayerPawn P, float Dist)
{
	local Pawn E, Best;
	local float D, BestD;
	local rotator R;

	foreach P.RadiusActors(class'Pawn', E, Dist)
		if (PlayerPawn(E) == None && E.Health > 0 && P.LineOfSightTo(E))
		{
			D = VSize(E.Location - P.Location);
			if (Best == None || D < BestD)
			{
				Best = E;
				BestD = D;
			}
		}
	if (Best == None)
		return false;
	R = rotator(Best.Location - (P.Location + vect(0,0,1) * P.EyeHeight * 0.6));
	P.ViewRotation = R;
	P.SetRotation(R);
	return true;
}

// M4.1 C4 comparison: the same two views without mist, with the first-wave, last-wave and
// Mashadar mist (the values the HUD's progression uses), then the original look.
simulated function FogScript(PlayerPawn P, int S)
{
	local int K;
	local rotator R;

	if (S == 1)
		P.ConsoleCommand("ToggleAtmosphere");	// the HUD stops driving the fog; the test sets it
	if (S < 2 || S > 25)
		return;
	K = (S - 2) % 12;
	if (K == 0)
	{
		R = P.ViewRotation;
		R.Pitch = 64800;
		if (S >= 14)
			R.Yaw += 32768;
		P.ViewRotation = R;
		P.ConsoleCommand("WOTLOOK FOG 0");
	}
	if (K == 2)
		P.ConsoleCommand("WOTLOOK FOG 0.00045 180 0.45 0.115 0.122 0.132");
	if (K == 4)
		P.ConsoleCommand("WOTLOOK FOG 0.0012 180 0.75 0.115 0.122 0.132");
	if (K == 6)
		P.ConsoleCommand("WOTLOOK FOG 0.0014 180 0.78 0.105 0.118 0.112");
	if (K == 8)
		P.ConsoleCommand("ToggleLook");
	if (K == 10)
		P.ConsoleCommand("ToggleLook");
	if (K == 1 || K == 3 || K == 5 || K == 7 || K == 9)
		TestShot(P);
}

// M4.1 solo review scenario: holding the Source, the Spirit Ward (first and third person), the Fire
// Stream aimed at real Shadowspawn, a refused cast (cooldown) and the exhaustion screen.
simulated function M41Script(PlayerPawn P, int S)
{
	if (S == 2)
		P.ConsoleCommand("ToggleSource");
	if (S == 3)
		P.ConsoleCommand("weave ward");
	if (S == 4 || S == 7)
		TestShot(P);
	if (S == 6)
		P.ConsoleCommand("behindview 1");
	if (S == 8)
		P.ConsoleCommand("behindview 0");
	if (S == 9)
		P.ConsoleCommand("weave ward");		// on cooldown: refused, the HUD says why
	if (S == 10)
		TestShot(P);
	if (S == 12)
		P.ConsoleCommand("weave lance");	// exhausted (forced by the server at 11): refused
	if (S == 12 || S == 14)
		TestShot(P);
	if (ClientState.Phase == 1 && P.Health > 0 && S >= 17)
	{
		if (AimAtNearest(P, 740))
		{
			if (S % 8 == 3)
				P.ConsoleCommand("weave fire");
			if (S % 8 == 4 || S % 8 == 5)
				TestShot(P);
			if (S % 8 == 6)
				P.ConsoleCommand("weave shockwave");
			if (S % 8 == 0)
				P.ConsoleCommand("weave lance");
		}
		else if (S % 3 == 0)
			P.ConsoleCommand("weave lance");
	}
}

// M4.2 multiplayer: every player weaves a Light Orb; P1 dismisses it and is refused a quick recast
// (cooldown), weaves it again later; P2 lets it run out; P3 falls with it lit (server) and weaves a
// new one after rising; P4 leaves the game with it lit. P1 watches the others (placed in front).
simulated function OrbScript(PlayerPawn P, int S)
{
	if (S == 2)
		P.ConsoleCommand("ToggleSource");
	if (PlayerName == "P1")
	{
		if (S == 3 || S == 9 || S == 25)
			P.ConsoleCommand("weave light");
		if (S == 8)
		{
			P.ConsoleCommand("weave light");	// dismiss
			P.ConsoleCommand("weave light");	// at once again: refused (cooldown), never two orbs
		}
		if (S == 6 || S == 10 || S == 27)
			TestShot(P);
		if (S == 12)
			P.ConsoleCommand("behindview 1");
		if (S == 13)
			TestShot(P);
		if (S == 14)
			P.ConsoleCommand("behindview 0");
	}
	if (PlayerName == "P2" && S == 3)
		P.ConsoleCommand("weave light");
	if (PlayerName == "P2" && S == 5)
	{
		P.ConsoleCommand("weave light");	// a quick double press: dismiss, then refused
		P.ConsoleCommand("weave light");
	}
	if (PlayerName == "P2" && S == 26)
		P.ConsoleCommand("weave light");	// cooldown over: a new orb that runs out
	if (PlayerName == "P3" && (S == 4 || S == 26))
		P.ConsoleCommand("weave light");
	if (PlayerName == "P3" && S >= 15 && S <= 18 && P.Health <= 0)
	{
		P.ConsoleCommand("respawn");
		P.ConsoleCommand("fire");
	}
	if (PlayerName == "P3" && S == 20)
		P.ConsoleCommand("ToggleSource");
	if (PlayerName == "P4" && S == 4)
		P.ConsoleCommand("weave light");
	if (PlayerName == "P4" && S == 11 && Level.NetMode == NM_Client && !bExitSent)
	{
		bExitSent = true;
		Log("WOTMOD-COOP: client P4 leaves with its Light Orb lit (t=" $ ClientState.SessionTick $ ")");
		P.ConsoleCommand("exit");
	}
}

// M4.3 review: one camera with ambient occlusion off / low / high and the occlusion buffer, dynamic
// shadows on / off (Light Orb lit; first and third person), a second view, then the mist and the
// ambience as the waves advance (the server ends each wave after a few seconds).
simulated function M43Script(PlayerPawn P, int S)
{
	local rotator R;

	if (S == 2)
		P.ConsoleCommand("ToggleSource");
	if (S == 3)
		P.ConsoleCommand("weave light");
	if (S == 5)
		P.ConsoleCommand("WOTLOOK AO 0");
	if (S == 7)
		P.ConsoleCommand("WOTLOOK AO 1");
	if (S == 9)
		P.ConsoleCommand("WOTLOOK AO 2");
	if (S == 10)
		P.ConsoleCommand("WOTLOOK AOVIEW 1");
	if (S == 12)
		P.ConsoleCommand("WOTLOOK AOVIEW 0");
	if (S == 13 || S == 18)
		P.ConsoleCommand("WOTLOOK SHADOWS 0");
	if (S == 15 || S == 20)
		P.ConsoleCommand("WOTLOOK SHADOWS 1");
	if (S == 16)
		P.ConsoleCommand("behindview 1");
	if (S == 21)
		P.ConsoleCommand("behindview 0");
	if (S == 22)
	{
		R = P.ViewRotation;
		R.Yaw += 16384;
		P.ViewRotation = R;
		P.SetRotation(R);
	}
	if (S == 24)
		P.ConsoleCommand("WOTLOOK AO 0");
	if (S == 26)
		P.ConsoleCommand("WOTLOOK AO 2");
	if (S == 6 || S == 8 || S == 10 || S == 11 || S == 14 || S == 17 || S == 19 || S == 23 || S == 25)
		TestShot(P);
	if (S == 4)
		TestShot(P);
	// the mist wave by wave (same view)
	if (S > 27 && ClientState.Phase == 1 && S % 6 == 0)
		TestShot(P);
}

// M4.3 controlled ambient-occlusion comparison: night mist and ambience off, no Light Orb, the view
// tilted down to the street; per direction: AO off, AO high, the occlusion buffer (same frame state).
simulated function AOABScript(PlayerPawn P, int S)
{
	local rotator R;
	local int K;

	if (S == 1)
		P.ConsoleCommand("ToggleAtmosphere");
	if (S < 3 || S > 26)
		return;
	K = (S - 3) % 8;
	if (K == 0)
	{
		R = P.ViewRotation;
		R.Pitch = 63000;
		if (S > 3)
			R.Yaw += 21845;
		P.ViewRotation = R;
		P.SetRotation(R);
		P.ConsoleCommand("WOTLOOK AO 0");
	}
	if (K == 2)
		P.ConsoleCommand("WOTLOOK AO 2");
	if (K == 4)
		P.ConsoleCommand("WOTLOOK AOVIEW 1");
	if (K == 6)
		P.ConsoleCommand("WOTLOOK AOVIEW 0");
	if (K == 1 || K == 3 || K == 5)
		TestShot(P);
}

// M4.5 solo: original ter'angreal (picked up at t=2/4 by the server) used through the co-op path, then
// magical detection: released (t<14), holding (t=14), a weave (t=18, Air Shield), released again (t=22).
simulated function M45Script(PlayerPawn P, int S)
{
	if (S == 1 || S == 6 || S == 19 || S == 24)
		TestShot(P);
	if (S == 7)
		P.ConsoleCommand("TerAngreal use");
	if (S == 8)
		P.ConsoleCommand("TerAngreal stop");
	if (S == 10)
		P.ConsoleCommand("TerAngreal next");
	if (S == 11)
		P.ConsoleCommand("TerAngreal use");
	if (S == 12)
		P.ConsoleCommand("TerAngreal stop");
	if (S == 14)
		P.ConsoleCommand("ToggleSource");
	if (S == 18)
		P.ConsoleCommand("weave shield");
	if (S == 22)
		P.ConsoleCommand("ToggleSource");
	if (S >= 9 && S % 2 == 1)
		Log("WOTMOD-COOP: client " $ PlayerName $ " t=" $ S $ " state=" $ ChannelState $ " signature=" $ SigLevel $ " sensed-by=" $ SensedBy
			$ " ter=" $ TerCount $ " " $ TerName[0] $ ":" $ TerCharges[0] $ " " $ TerName[1] $ ":" $ TerCharges[1]);
}

// M4.5 D: the AssetPipeline effects and the classic ones at the same moments (first person, then
// behind view): taking the Source, a weave taking form (Air Shield), the Fire Stream starting and
// pouring at a wall. Shots a fraction of a second after each action (ShotAt).
simulated function M45VfxScript(PlayerPawn P, int S)
{
	local int K;

	if (S == 1)
		P.ConsoleCommand("ToggleAtmosphere");	// no mist: the effects themselves
	if (S == 34)
		P.ConsoleCommand("ToggleVfx");		// back to the new effects (the choice is saved in the user ini)
	if (S < 2 || S > 33)
		return;
	K = (S - 2) % 16;
	if (S == 18)
		P.ConsoleCommand("ToggleVfx");		// second half: the classic (M4.4) effects
	if (K == 0)
	{
		P.ConsoleCommand("ToggleSource");
		ShotAt[0] = Level.TimeSeconds + 0.22;
	}
	if (K == 2)
	{
		P.ConsoleCommand("weave shield");
		ShotAt[0] = Level.TimeSeconds + 0.30;
	}
	if (K == 5)
	{
		P.ConsoleCommand("weave fire");
		ShotAt[0] = Level.TimeSeconds + 0.25;
		ShotAt[1] = Level.TimeSeconds + 0.9;
	}
	if (K == 8)
		P.ConsoleCommand("behindview 1");
	if (K == 9)
	{
		P.ConsoleCommand("weave ward");
		ShotAt[0] = Level.TimeSeconds + 0.30;
	}
	if (K == 12)
	{
		P.ConsoleCommand("weave fire");
		ShotAt[0] = Level.TimeSeconds + 0.9;
	}
	if (K == 14)
	{
		P.ConsoleCommand("behindview 0");
		P.ConsoleCommand("ToggleSource");
	}
}

// M4.6 B6: the Light Orb before/after at one fixed pose (the carved passage of the M4.5 lighting rig, a dark
// stone corridor; no enemies): no orb, the M4.5 orb (F3 = previous look: formation, first person, third
// person, dismissal), the 20 s cooldown, then the M4.6 globe in the same order. Screenshots are logged with
// a tag; experiments/M4.6/orb_m46.py measures the light on the same surfaces. Ends in the new look.
simulated function M46OrbScript(PlayerPawn P, int S)
{
	local rotator R;
	local int K;

	if (S == 1 || S == 13)
	{
		P.SetLocation(vect(-8420, 5700, -1100));
		R.Yaw = 49152;
		R.Pitch = 64000;		// a little down: floor and both walls in view
		P.SetRotation(R);
		P.ViewRotation = R;
		P.Velocity = vect(0,0,0);
	}
	if (S == 1 && !class'CoopHUD'.default.bClassicVfx)
		P.ConsoleCommand("ToggleVfx");		// first half: the previous (M4.5) look
	if (S == 2)
		P.ConsoleCommand("embrace");
	if (S == 4)
		OrbShot(P, "none");
	K = -1;
	if (S >= 5 && S <= 12)
		K = S - 5;
	else if (S >= 27 && S <= 34)
		K = S - 27;
	if (S == 26 && class'CoopHUD'.default.bClassicVfx)
		P.ConsoleCommand("ToggleVfx");		// second half: the new look
	if (K == 0)
	{
		P.ConsoleCommand("weave light");
		ShotAt[0] = Level.TimeSeconds + 0.15;	// forming
		ShotAt[1] = Level.TimeSeconds + 0.45;
		Log("WOTMOD-COOP: m46orb tag form look=" $ OrbLook());
	}
	if (K == 3)
		OrbShot(P, "fp");
	if (K == 4)
		P.ConsoleCommand("behindview 1");
	if (K == 5)
		OrbShot(P, "tp");
	if (K == 6)
		P.ConsoleCommand("behindview 0");
	if (K == 7)
	{
		P.ConsoleCommand("weave light");		// dismissed: it unravels / contracts
		ShotAt[0] = Level.TimeSeconds + 0.25;
		ShotAt[1] = Level.TimeSeconds + 0.6;
		Log("WOTMOD-COOP: m46orb tag end look=" $ OrbLook());
	}
	if (S == 37)
		OrbShot(P, "after");
}

// M4.6 D: every woven strand pattern once, in front of the camera at the corridor pose (renderer + data +
// orientation smoke test); a screenshot while each plays. Ground patterns lie on the floor ahead.
simulated function M46StrandScript(PlayerPawn P, int S)
{
	local rotator R;
	local vector X, Y, Z, At;
	local int Id;
	local float Scale, Life;
	local CoopStrandFx F;

	if (S == 1)
	{
		P.SetLocation(vect(-8400, 6300, -1150));	// the courtyard: open floor ahead
		R.Yaw = 16384;
		R.Pitch = 63000;
		P.SetRotation(R);
		P.ViewRotation = R;
		P.Velocity = vect(0,0,0);
		Log("WOTMOD-COOP: m46strands renderer " $ P.ConsoleCommand("WOTSTRANDS"));
	}
	if (S < 3 || S > 34 || (S % 2) == 0)
		return;
	Id = (S - 3) / 2 + 1;
	GetAxes(P.ViewRotation, X, Y, Z);
	R = P.ViewRotation;
	R.Pitch = 0;
	At = P.Location + vect(0,0,1) * P.EyeHeight + Normal(X * vect(1,1,0)) * 150 - vect(0,0,10);
	Scale = 1.4;
	Life = 1.6;
	switch (Id)
	{
		case 6: R.Yaw += 16384; At += Normal(X * vect(1,1,0)) * 30; break;	// a trail seen from the side
		case 7: case 8: Scale = 1.0; break;
		case 9: At = P.Location - vect(0,0,1) * P.CollisionHeight + Normal(X * vect(1,1,0)) * 160; Scale = 0.6; break;
		case 10: case 11: Scale = 0.9; At.Z = P.Location.Z; break;
		case 12: case 13: At = P.Location - vect(0,0,1) * P.CollisionHeight + Normal(X * vect(1,1,0)) * 200; Scale = 0.8; break;
		case 14: case 15: R.Yaw += 12000; break;
		case 16: R.Yaw += 16384; At -= Normal(Y * vect(1,1,0)) * 26; break;
	}
	F = class'CoopStrandFx'.static.Make(self, Id, At, R, Scale, class'CoopStrandFx'.static.SourceTint(Source), 1.0, Life);
	ShotAt[0] = Level.TimeSeconds + 0.35;
	Log("WOTMOD-COOP: m46strands pattern " $ Id $ " made=" $ (F != None) $ " at " $ At $ " scale " $ Scale);
}

// M4.6 C: every upgraded weave in real play (courtyard, the first wave coming), first person with a third-person
// look at the sustained ones; screenshots at the weave's stages, each logged with a tag (WeaveShot). "m46weaves" =
// new look, "m46weaves-classic" = the M4.5 look (F3) for the same moments.
simulated function M46WeavesScript(PlayerPawn P, int S)
{
	local rotator R;

	if (S == 1)
	{
		P.SetLocation(vect(-8400, 6300, -1150));
		R.Yaw = 16384;
		R.Pitch = 64500;
		P.SetRotation(R);
		P.ViewRotation = R;
		P.Velocity = vect(0,0,0);
		if ((InStr(ClientState.TestPlan, "classic") > 0) != class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
	}
	if (S == 2)
		WeaveCast(P, "embrace", "embrace", 0.2, 0.45, 0.0);
	if (S == 4)
		WeaveCast(P, "weave shield", "shield-fp", 0.15, 0.4, 1.2);
	if (S == 6)
		P.ConsoleCommand("behindview 1");
	if (S == 7)
		WeaveShot(P, "shield-tp");
	if (S == 8)
		P.ConsoleCommand("behindview 0");
	if (S == 10)
	{
		AimAtNearest(P, 2600);
		WeaveCast(P, "weave lance", "lance", 0.12, 0.3, 0.5);
	}
	if (S == 12)
		WeaveCast(P, "weave shockwave", "shockwave", 0.12, 0.35, 0.6);
	if (S == 15)
	{
		AimAtNearest(P, 2600);
		WeaveCast(P, "weave bind", "bind", 0.2, 0.6, 1.2);
	}
	if (S == 17)
		P.ConsoleCommand("behindview 1");
	if (S == 18)
		WeaveShot(P, "bind-tp");
	if (S == 19)
		P.ConsoleCommand("behindview 0");
	if (S == 21)
	{
		AimAtNearest(P, 2600);
		WeaveCast(P, "weave fire", "fire-fp", 0.2, 0.8, 1.6);
	}
	if (S == 25)
		P.ConsoleCommand("behindview 1");
	if (S == 30)
	{
		AimAtNearest(P, 2600);
		WeaveCast(P, "weave fire", "fire-tp", 0.3, 1.0, 1.8);
	}
	if (S == 33)
		P.ConsoleCommand("behindview 0");
	if (S == 34)
		WeaveCast(P, "weave ward", "ward-fp", 0.3, 0.9, 2.0);
	if (S == 37)
		P.ConsoleCommand("behindview 1");
	if (S == 38)
		WeaveShot(P, "ward-tp");
	if (S == 39)
		P.ConsoleCommand("behindview 0");
	if (S == 41)
	{
		AimAtNearest(P, 2600);
		WeaveCast(P, "weave lance", "lance2", 0.12, 0.3, 0.5);
	}
	if (S == 43 && class'CoopHUD'.default.bClassicVfx)
		P.ConsoleCommand("ToggleVfx");		// the choice is saved in the user ini: leave the new look on
}

// M4.6 E: where the map's navigation points are (positions only: the remaster scouts a new area)
simulated function NavLog()
{
	local NavigationPoint N;

	foreach AllActors(class'NavigationPoint', N)
		Log("WOTMOD-COOP: m46nav " $ N.Class.Name $ " " $ int(N.Location.X) $ " " $ int(N.Location.Y) $ " " $ int(N.Location.Z));
}

// M4.6 D5: soft particles - dust of a shockwave on the floor and fire smoke against a wall, at a fixed view; run
// once with SoftParticles=True and once with False (experiments/M4.6/soft_m46.py)
simulated function M46SoftScript(PlayerPawn P, int S)
{
	local rotator R;
	local vector X, Y, Z, HitL, HitN, Ahead;
	local CoopFx F;
	local int i;

	if (S == 1)
	{
		P.SetLocation(vect(-8400, 6300, -1150));
		R.Yaw = 16384;
		R.Pitch = 63000;
		P.SetRotation(R);
		P.ViewRotation = R;
		P.Velocity = vect(0,0,0);
		Log("WOTMOD-COOP: m46soft renderer " $ P.ConsoleCommand("WOTSTRANDS"));
	}
	GetAxes(P.ViewRotation, X, Y, Z);
	Ahead = P.Location + Normal(X * vect(1,1,0)) * 260;
	if (S == 3 || S == 7)
	{
		if (Trace(HitL, HitN, Ahead - vect(0,0,300), Ahead, false) != None)
			Ahead = HitL;
		F = Spawn(class'CoopFx', P,, Ahead + vect(0,0,4));
		if (F != None)
			F.Setup(6, Source, vect(1,0,0) * 320, 0.8);		// FX_SHOCKWAVE: dust and stones on the floor
		ShotAt[0] = Level.TimeSeconds + 0.45;
		ShotAt[1] = Level.TimeSeconds + 0.9;
		Log("WOTMOD-COOP: m46soft dust at " $ Ahead);
	}
	if (S == 5)
	{
		if (Trace(HitL, HitN, Ahead - vect(0,0,300), Ahead, false) != None)		// on the floor ahead: the smoke meets it
			for (i = 0; i < 4; i++)
			{
				F = Spawn(class'CoopFx', P,, HitL + HitN * 6 + VRand() * 20);
				if (F != None)
					F.Setup(16, Source, vect(0,0,0), 1.4);	// FX_FIRE_HIT: flames and smoke against the wall
			}
		ShotAt[0] = Level.TimeSeconds + 0.6;
		ShotAt[1] = Level.TimeSeconds + 1.1;
		Log("WOTMOD-COOP: m46soft smoke at " $ HitL);
	}
	if (S == 9 && SoftMote == None)
	{
		// deterministic: one large translucent glow half sunk into the floor, the same in both runs
		if (Trace(HitL, HitN, Ahead - vect(0,0,300), Ahead, false) != None)
			Ahead = HitL;
		SoftMote = Spawn(class'CoopFxMote', P,, Ahead + vect(0,0,6));
		SoftMote.Texture = Texture'WoTCoop.Fx.SaidarGlow';
		SoftMote.DrawScale = 1.4;
		SoftMote.ScaleGlow = 1.2;
		SoftMote.LifeSpan = 3.0;
		ShotAt[0] = Level.TimeSeconds + 0.4;
		Log("WOTMOD-COOP: m46soft fixed sprite at " $ Ahead);
	}
}

// a weave cast and up to three screenshots at the given delays (seconds; 0 = none)
simulated function WeaveCast(PlayerPawn P, string Cmd, string Tag, float A, float B, float C)
{
	P.ConsoleCommand(Cmd);
	Log("WOTMOD-COOP: m46weaves cast " $ Tag $ " shots " $ A $ " " $ B $ " " $ C $ " look=" $ OrbLook() $ " power=" $ int(Power));
	if (A > 0)
		ShotAt[0] = Level.TimeSeconds + A;
	if (B > 0)
		ShotAt[1] = Level.TimeSeconds + B;
	if (C > 0)
		ShotAt[2] = Level.TimeSeconds + C;
}

simulated function WeaveShot(PlayerPawn P, string Tag)
{
	Log("WOTMOD-COOP: m46weaves shot " $ Tag $ " look=" $ OrbLook());
	TestShot(P);
}

simulated function string OrbLook()
{
	if (class'CoopHUD'.default.bClassicVfx)
		return "m45";
	return "m46";
}

simulated function OrbShot(PlayerPawn P, string Tag)
{
	Log("WOTMOD-COOP: m46orb tag " $ Tag $ " look=" $ OrbLook() $ " at " $ P.Location $ " view " $ P.ViewRotation);
	TestShot(P);
}

// M4.5 four players: circles need the Source held. P1 (woman) offers while released (refused), embraces
// and offers to P2 (released: the accept is deferred), P2 embraces and accepts, P2 releases (leaves the
// circle), P3 casts with auto-embrace (must not join anything), P4 picks up a ter'angreal.
simulated function M45MPScript(PlayerPawn P, int S)
{
	if (PlayerName == "P1")
	{
		if (S == 3)
			P.ConsoleCommand("circle invite P2");
		if (S == 5)
			P.ConsoleCommand("ToggleSource");
		if (S == 6)
			P.ConsoleCommand("circle invite P2");
		if (S == 16)
			P.ConsoleCommand("circle invite P3");
	}
	if (PlayerName == "P2")
	{
		if (S == 8)
			P.ConsoleCommand("circle accept");
		if (S == 9)
			P.ConsoleCommand("ToggleSource");
		if (S == 10)
			P.ConsoleCommand("circle accept");
		if (S == 14)
			P.ConsoleCommand("ToggleSource");
	}
	if (PlayerName == "P3")
	{
		if (S == 12)
			P.ConsoleCommand("weave shield");
		if (S == 17)
			P.ConsoleCommand("circle accept");
	}
	if (PlayerName == "P4" && S == 12)
		P.ConsoleCommand("TerAngreal use");
	if (PlayerName == "P4" && S == 13)
		P.ConsoleCommand("TerAngreal stop");
	if (S % 2 == 0 && S <= 20)
		Log("WOTMOD-COOP: client " $ PlayerName $ " t=" $ S $ " state=" $ ChannelState $ " circle=" $ Circle $ " pending=" $ PendingInviteFrom
			$ " signature=" $ SigLevel $ " ter=" $ TerCount);
	if (PlayerName == "P1" && (S == 7 || S == 11 || S == 15))
		TestShot(P);
}

// M4.2: the HUD with nine slots (Light Orb lit) at 1280x720, 2560x1440 and 1920x1080, and the
// controls panel at 1280x720 (the window is resized with SETRES on the invisible desktop).
simulated function HudResScript(PlayerPawn P, int S)
{
	if (S == 2)
		P.ConsoleCommand("ToggleSource");
	if (S == 3)
		P.ConsoleCommand("weave light");
	if (S == 4)
		P.ConsoleCommand("SETRES 1280x720");
	if (S == 6)
		P.ConsoleCommand("SETRES 2560x1440");
	if (S == 8)
		P.ConsoleCommand("SETRES 1920x1080");
	if (S == 10)
		P.ConsoleCommand("SETRES 1280x720");
	if (S == 11)
		P.ConsoleCommand("CoopHelp");
	if (S == 5 || S == 7 || S == 9 || S == 12)
		TestShot(P);
	if (S == 13)
		P.ConsoleCommand("CoopHelp");
}

// M4.2 solo review: the Light Orb in first and third person, the original look (engine light
// fallback) and the remaster without spell lights at the same view, four directions, then the
// spell lights of a real fight (Fire Stream, Lance, Shockwave). "m42" = one run; screenshots logged.
simulated function M42Script(PlayerPawn P, int S)
{
	local rotator R;

	if (S == 2)
		P.ConsoleCommand("ToggleSource");
	if (S == 3 || S == 6 || S == 8 || S == 11 || S == 14 || S == 16 || S == 18 || S == 20)
		TestShot(P);
	if (S == 4)
		P.ConsoleCommand("weave light");
	if (S == 7)
		P.ConsoleCommand("ToggleLook");		// original look: the engine's own dynamic light
	if (S == 9)
		P.ConsoleCommand("ToggleLook");
	if (S == 10)
		P.ConsoleCommand("WOTLOOK SPELL 0");	// remaster without the spell lights
	if (S == 12)
		P.ConsoleCommand("WOTLOOK SPELL 1");
	if (S == 13 || S == 15)
	{
		R = P.ViewRotation;
		R.Yaw += 16384;
		P.ViewRotation = R;
		P.SetRotation(R);
	}
	if (S == 17)
		P.ConsoleCommand("behindview 1");
	if (S == 19)
	{
		R = P.ViewRotation;
		R.Yaw += 24000;
		P.ViewRotation = R;
		P.SetRotation(R);
	}
	if (S == 21)
		P.ConsoleCommand("behindview 0");
	if (ClientState.Phase == 1 && P.Health > 0 && S >= 22)
	{
		if (AimAtNearest(P, 760))
		{
			if (S % 6 == 0)
				P.ConsoleCommand("weave fire");
			if (S % 6 == 1)
				TestShot(P);
			if (S % 6 == 3)
				P.ConsoleCommand("weave lance");
			if (S % 6 == 4)
				TestShot(P);
			if (S % 6 == 5)
				P.ConsoleCommand("weave shockwave");
		}
		else if (S % 3 == 0)
			P.ConsoleCommand("weave lance");
		if (S == 36 && Power > 30)
			P.ConsoleCommand("weave light");
	}
}

// Client view of the fight: a living non-player pawn within Dist (replicated, relevant pawns).
simulated function bool EnemyNear(PlayerPawn P, float Dist)
{
	local Pawn E;

	foreach P.RadiusActors(class'Pawn', E, Dist)
		if (PlayerPawn(E) == None && E.Health > 0)
			return true;
	return false;
}

// M3.3 vfx: everyone gathered next to P1 embraces the Source; P2 (saidar) and P3 (saidin) raise
// the Air Shield; P1 watches from behind (third person) and takes screenshots. Every client
// logs the effects it spawns for the others (fx lines), so replication is visible in the logs.
simulated function VfxScript(PlayerPawn P, int S)
{
	if (S == 3)
		P.ConsoleCommand("embrace");
	if (PlayerName == "P1" && S == 4)
		P.ConsoleCommand("behindview 1");
	if (PlayerName == "P2" && S == 7)
		P.ConsoleCommand("weave shield");
	if (PlayerName == "P3" && S == 8)
		P.ConsoleCommand("weave shield");
	if (PlayerName == "P1" && (S == 6 || S == 9 || S == 10 || S == 12))
		TestShot(P);
}

// M4 vfx2: four channelers (P1, P2 saidar; P3, P4 saidin) next to P1, who watches from behind.
// Auras, the Air Shield, a circle (P1 leads P2 and P3: streams to the leader, the sigil), then the
// real wave: P1 directs the circle lance, P4 weaves shockwave / bind / lance.
simulated function Vfx2Script(PlayerPawn P, int S, int T)
{
	if (S == 3 && PlayerName != "P1")
		P.ConsoleCommand("ToggleSource");
	if (PlayerName == "P3" && S == 6)
		P.ConsoleCommand("weave shield");
	if (PlayerName == "P2" && S == 8)
		P.ConsoleCommand("circle invite P3");
	if (PlayerName == "P2" && S == 10)
		P.ConsoleCommand("circle invite P4");
	if (PlayerName == "P1" && (S == 2 || S == 4 || S == 5 || S == 7 || S == 9 || S == 11 || S == 13))
		TestShot(P);
	if (ClientState.Phase != 1 || P.Health <= 0)
		return;
	if (PlayerName == "P2" && T % 2 == 0)
		P.ConsoleCommand("circle cast");
	if (PlayerName == "P1")
	{
		if (T % 6 == 0)
			P.ConsoleCommand("weave shockwave");
		else if (T % 6 == 2)
			P.ConsoleCommand("weave bind");
		else if (T % 2 == 1)
			P.ConsoleCommand("weave lance");
		TestShot(P);
	}
}

// M4 lobby (dedicated server, four clients; P1 joined first and hosts). Every request goes
// through the replicated server functions; the refusals are part of the test.
simulated function LobbyScript(PlayerPawn P, int S)
{
	if (ClientState.Phase == 1)
		bSawMatch = true;
	if (!bSawMatch)
	{
		if ((S == 2 || S == 6) && (PlayerName == "P1" || PlayerName == "P2"))
			TestShot(P);
		if (S == 3 && PlayerName == "P2")
			ServerSetSource(3 - Source);				// own source: allowed
		if (S == 3 && PlayerName == "P4")
			ServerLobbyOption('Waves', 1);				// not the host: refused
		if (S == 3 && PlayerName == "P3")
			ServerLobbyStart();					// not the host: refused
		if (S == 4 && PlayerName == "P1")
		{
			ServerLobbyStart();					// not everyone ready: refused
			ServerLobbyOption('Waves', -3);
			ServerLobbyOption('Difficulty', 1);
		}
		if (S == 5)
			ServerSetReady(true);
		if (S == 7 && PlayerName == "P1")
			ServerLobbyStart();
		return;
	}
	if (ClientState.Phase == 3 || ClientState.Phase == 4)
	{
		EndTicks++;
		if (EndTicks == 4 && (PlayerName == "P1" || PlayerName == "P2"))
			TestShot(P);
		if (EndTicks == 5 && PlayerName == "P2" && !bTriedAfter)
		{
			bTriedAfter = true;
			ServerAfterMatch(1);					// not the host: refused
		}
		if (EndTicks == 6 && PlayerName == "P1")
			ServerAfterMatch(2);					// back to the lobby
	}
	if (ClientState.Phase == 5)
	{
		LobbyStep++;
		if (LobbyStep == 2 && PlayerName == "P1")
			TestShot(P);
		if (LobbyStep == 3 && PlayerName == "P3" && !bExitSent)
		{
			bExitSent = true;
			Log("WOTMOD-COOP: client P3 leaves the lobby");
			P.ConsoleCommand("disconnect");
		}
		if (LobbyStep == 6 && PlayerName == "P1" && !bExitSent)
		{
			bExitSent = true;
			Log("WOTMOD-COOP: client P1 (host) leaves the lobby");
			P.ConsoleCommand("disconnect");
		}
		if (LobbyStep == 9 && PlayerName == "P2")
			TestShot(P);
	}
}

// M4 lobbysolo: the host of a menu-created lobby goes through the lobby, a match, the results,
// "fight again", a second result and "return to the lobby". M4.6: with the mouse - the cursor is put on
// the row the screen drew and the button goes through CoopConsole's KeyEvent, as a real click (the
// menus' own functions are the fallback when another console is configured).
simulated function bool MouseRow(PlayerPawn P, int Row, float Fx)
{
	local CoopConsole K;

	K = CoopConsole(P.Player.Console);
	if (K == None || Row < 0 || Row >= K.NumRows || K.RowMenu != P.myHUD.MainMenu)
		return false;
	K.SimMoveTo(K.RX[Row] + K.RW[Row] * Fx, K.RY[Row] + K.RH[Row] * 0.5);
	K.SimKey(1, 1);		// left button: press, release
	K.SimKey(1, 3);
	Log("WOTMOD-COOP: lobbysolo mouse click row " $ (Row + 1) $ " in " $ P.myHUD.MainMenu.Class $ " -> " $ K.LastAction);
	return true;
}

simulated function LobbySoloScript(PlayerPawn P, int S)
{
	local CoopMenu M;
	local int i;

	M = CoopMenu(P.myHUD.MainMenu);
	if (S == 2 || S == 4 || S == 7)
		TestShot(P);
	if (S == 3 && CoopMenuLobby(M) != None)
	{
		if (!MouseRow(P, 0, 0.85))	// the other half of the Power (a click on the value)
		{
			M.Selection = 1;
			M.ProcessRight();
		}
	}
	if (S == 5 && CoopMenuLobby(M) != None)
	{
		if (!MouseRow(P, 1, 0.3))	// ready
			M.Activate(1);
		for (i = 0; i < 4; i++)		// waves 5 -> 1: clicks on the value's left side
			if (!MouseRow(P, 3, 0.5))
			{
				M.Selection = 4;
				M.ProcessLeft();
			}
	}
	if (S == 8 && CoopMenuLobby(M) != None)
	{
		Log("WOTMOD-COOP: lobbysolo starts: menu=" $ M.Class $ " ready=" $ bReady $ " host=" $ bHost);
		if (!MouseRow(P, 5, 0.5))	// start the defence
			M.Activate(5);
	}
	if (CoopMenuResults(M) != None && LobbyStep < 2)
	{
		LobbyStep++;
		TestShot(P);
		Log("WOTMOD-COOP: lobbysolo results " $ LobbyStep);
		if (LobbyStep == 1 && !MouseRow(P, 0, 0.5))
			M.Activate(0);			// fight again
		else if (LobbyStep == 2 && !MouseRow(P, 1, 0.5))
			M.Activate(1);			// back to the lobby
	}
	if (LobbyStep == 2 && CoopMenuLobby(M) != None && CoopMenuResults(M) == None)
	{
		LobbyStep = 3;
		TestShot(P);
		Log("WOTMOD-COOP: lobbysolo back in the lobby");
	}
}

// M4 ui: one player in first person goes through the HUD states (screenshots at each).
simulated function UiScript(PlayerPawn P, int S)
{
	if (S == 3)
		P.ConsoleCommand("ToggleSource");
	if (S == 5)
		P.ConsoleCommand("weave shield");
	if (S == 6)
		P.ConsoleCommand("weave lance");
	if (S == 9)
		P.ConsoleCommand("behindview 1");
	if (S == 11)
		P.ConsoleCommand("behindview 0");
	if (S == 14)
		P.ConsoleCommand("weave shockwave");
	if (S == 18 || S == 20)
		P.ConsoleCommand("CoopHelp");
	if (S == 16 || S == 22)
		P.ConsoleCommand("ToggleLook");
	if (S == 24 || S == 27)
		P.ConsoleCommand("ToggleFullscreen");
	if (S == 26 || S == 29)
		TestShot(P);
	if (S == 2 || S == 4 || S == 6 || S == 8 || S == 10 || S == 15 || S == 17 || S == 19 || S == 23)
		TestShot(P);
}

// circlecombat: P1 links P2 and P3 before the wave, directs the circle lance at the real wave,
// then passes the lead to P3, who directs it; P4 fights alone.
simulated function CircleCombatScript(PlayerPawn P, int S, int T)
{
	if (PlayerName == "P1")
	{
		if (S == 3)
			P.ConsoleCommand("circle invite P2");
		if (S == 5)
			P.ConsoleCommand("circle invite P3");
		if (ClientState.Phase == 1 && Circle != None && Circle.Leader == self && T % 2 == 0)
			P.ConsoleCommand("circle cast");
		if (ClientState.Phase == 1 && ClientState.Wave == 2 && Circle != None && Circle.Leader == self)
			P.ConsoleCommand("circle pass P3");
	}
	if (PlayerName == "P3" && ClientState.Phase == 1 && Circle != None && Circle.Leader == self && T % 2 == 0)
		P.ConsoleCommand("circle cast");
	if (PlayerName == "P4" && ClientState.Phase == 1 && T % 2 == 1)
		P.ConsoleCommand("weave lance");
}

// range[-noanswer-P4]: link range, re-link cooldown, composition, lead hand-over, invite expiry.
// The server moves P2 far away at S=8 (CoopGame.ServerScript).
simulated function RangeScript(PlayerPawn P, int S)
{
	if (PlayerName == "P1")
	{
		if (S == 3)
			P.ConsoleCommand("circle invite P2");
		if (S == 5)
			P.ConsoleCommand("circle invite P3");
		if (S == 14)
			P.ConsoleCommand("circle invite P2");	// too far apart now
		if (S == 16)
			P.ConsoleCommand("circle invite P4");	// 1 woman + 2 men: men may not outnumber women
		if (S == 18)
			P.ConsoleCommand("circle pass P3");
		if (S == 25)
			P.ConsoleCommand("circle invite P2");	// P2 drifted away: too far apart
		if (S == 30)
			P.ConsoleCommand("circle invite P4");	// P4 never answers: expires after 15 s
	}
	if (PlayerName == "P3")
	{
		if (S == 20)
			P.ConsoleCommand("circle cast");	// the new leader directs the circle
		if (S == 24)
			P.ConsoleCommand("circle release");
	}
}

// P1, P2: women (saidar); P3, P4: men (saidin). Timeline and expectations:
// experiments/M1A-coop/RESULTS.md. The server adds the death tests (CoopGame.ServerScript).
simulated function CircleScript(PlayerPawn P, int T)
{
	if (PlayerName == "P1")
	{
		if (T == 6 || T == 18 || T == 23)
			P.ConsoleCommand("circle invite P2");
		if (T == 8)
			P.ConsoleCommand("circle invite P3");
		if (T == 24 || T == 26)
			P.ConsoleCommand("circle invite P4");	// 24: P4 declines (consent), 26: accepts
		if (T >= 10 && T <= 12)
			P.ConsoleCommand("circle cast");
		if (T == 21)
			P.ConsoleCommand("circle release");
	}
	if (PlayerName == "P2")
	{
		if (T == 11)
			P.ConsoleCommand("weave lance");	// linked, not leader: must be refused
		if (T == 13)
			P.ConsoleCommand("circle leave");
		if (T == 15)
			P.ConsoleCommand("weave lance");	// free again: must work
		if (T == 25 && !bExitSent)
		{
			bExitSent = true;
			Log("WOTMOD-COOP: client " $ PlayerName $ " disconnecting on purpose at tick " $ T);
			P.ConsoleCommand("exit");
		}
	}
	if (PlayerName == "P3")
	{
		if (T == 7)
			P.ConsoleCommand("circle invite P4");	// two men cannot form a link
	}
	if (PlayerName == "P4")
	{
		if (T == 9)
			P.ConsoleCommand("circle cast");	// not in a circle: refused
		if (T == 20)
			P.ConsoleCommand("circle invite P1");	// a man cannot form a link: refused
	}
}

static function string Eval(bool b, string T, string F)
{
	if (b)
		return T;
	return F;
}

defaultproperties
{
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=True
	NetPriority=2.0
}
