// Original work for the WheelOfTimeMod project (Milestone 4.1, Track B5).
// The Fire Stream while it pours. Server: follows the caster's aim, burns every living Shadowspawn
// in the cone that it can see (one damage tick every TickSeconds, real Pawn.TakeDamage events) and
// stops when the caster falls, releases the Source, becomes exhausted or is linked under another
// leader. Clients: the same actor (replicated caster, source, aim, end flag) emits locally
// simulated flame tongues, embers and the source's threads wound around the stream's root, and
// carries a warm light that moves with the fire. Nothing per-particle is replicated.
// M4.6 (new look, WoTD3D11Drv): woven threads give the flame its structure and direction - a cone of threads held
// around the root at the hands, and a long helix of fire-tinted threads flowing from the hands along the stream
// and widening with it (CoopStrandFx); the flame puffs (Fireball v005) are emitted a little denser so they read
// as one body; the saidin arc sprites are gone.
// M4.7.1 (owner: "a glowing coil, not fire"): with WoTD3D11Drv's procedural flames the fire itself dominates - two
// ray-marched flame volumes (CoopFlame: a turbulent outer cone and a hotter inner core) pour from the hand, rise with
// their heat and are cut by the walls they reach; where they strike a wall a rolling ball of flame, impact flipbooks,
// embers and heat shimmer; when the channelling stops the flame cools and collapses. The threads stay only where the
// fire is made: the ignition gesture (CoopWeaveForm) and a few organic wisps round the hand while it pours - the helix
// along the stream and the cone of threads are gone, the flipbook puffs too (embers and impacts stay).
class CoopFireStream extends Effects;

const NF = 44;
const SRC_SAIDIN = 1;

var Pawn Caster;
var ChannelerInfo Chan;
var byte Source;
var int AimPitch, AimYaw;		// replicated aim (other players' view rotation is not replicated)
var bool bEnded;
// server
var float EndTime, NextTick, Dmg, TickS, Reach, Cone;
var name DmgType;
var int BurnTicks, BurnHits;
var bool bStartedExhausted;
// client
var CoopFxMote F[44];
var vector FV[44];
var float FAge[44], FLife[44], FS0[44], FS1[44], FGlow[44];
var int FKind[44];			// 0 flame, 1 ember, 2 source thread
var float EmitAcc, T, Fade;
var Texture Flames[4], Arcs[8];
var CoopLight Lit;			// M4.2: the fire's light (per pixel, shadow-casting with WoTD3D11Drv)
// M4.5 D6: AssetPipeline Fireball v005 components (CoopApFx) adapted to a held, aimed stream: its flame
// puffs as the tongues (animated over their life), its looping core near the hand, its conjuration at
// the hand when the stream starts, small impact bursts where the stream meets a wall, its dissipation
// when it ends. FKind 3 core, 4 conjuration, 5 impact, 6 dissipation. Classic look: F3.
var bool bApChecked, bAp, bDissipated;
var bool bNew;			// M4.6
var CoopStrandFx Root, Body;
var CoopDistort Heat[3];		// M4.7: heat shimmer over the flame
var Texture ApPuff[8], ApCore[8], ApConj[8], ApImpact[10], ApDissip[16], ApEmber;
var float NextImpact;
// M4.7.1 procedural flames
var bool bFlames;
var CoopFlame Outer, Inner, Splash;
var CoopStrandFx Wisps;
var float Ignite;

replication
{
	reliable if (Role == ROLE_Authority)
		Caster, Source, AimPitch, AimYaw, bEnded;
}

function Start(ChannelerInfo C, Pawn P, float Seconds, float DamagePerTick, float TickSeconds, float InRange, float InCone, name InType)
{
	Chan = C;
	Caster = P;
	Source = C.Source;
	EndTime = Level.TimeSeconds + Seconds;
	Dmg = DamagePerTick;
	TickS = TickSeconds;
	Reach = InRange;
	Cone = InCone;
	DmgType = InType;
	NextTick = Level.TimeSeconds + 0.1;
	bStartedExhausted = C.ChannelState == 3;
	UpdateAim();
	Log("WOTMOD-COOP: fire stream by " $ C.PlayerName $ " for " $ Seconds $ "s dmg/tick=" $ int(Dmg) $ " range=" $ int(Reach));
}

function Finish(string Why)
{
	if (bEnded)
		return;
	bEnded = true;
	AmbientSound = None;
	LifeSpan = 0.9;		// clients see bEnded, stop emitting and let the last flames burn out
	if (Chan != None)
		Log("WOTMOD-COOP: fire stream by " $ Chan.PlayerName $ " ends (" $ Why $ ") ticks=" $ BurnTicks $ " hits=" $ BurnHits);
}

function UpdateAim()
{
	local rotator R;

	R = Caster.ViewRotation;
	AimPitch = R.Pitch & 65535;
	AimYaw = R.Yaw & 65535;
}

function Burn()
{
	local Pawn P;
	local vector Hand, Dir, V;
	local float D;

	BurnTicks++;
	Hand = Caster.Location + vect(0,0,1) * Caster.EyeHeight * 0.6;
	Dir = vector(Caster.ViewRotation);
	foreach RadiusActors(class'Pawn', P, Reach, Hand)
		if (P != Caster && PlayerPawn(P) == None && P.Health > 0)
		{
			V = P.Location - Hand;
			D = VSize(V);
			if (D > P.CollisionRadius * 2.5 && ((V / FMax(D, 1)) dot Dir) < Cone)
				continue;
			if (!Caster.LineOfSightTo(P))
				continue;
			P.TakeDamage(int(Dmg + 0.5), Caster, P.Location, Dir * 4000, DmgType);
			BurnHits++;
			if (BurnTicks % 2 == 1)
				class'CoopFxEvent'.static.Send(self, 16, Source, P.Location);
		}
}

simulated function Tick(float DeltaTime)
{
	if (Role == ROLE_Authority && !bEnded)
	{
		if (Caster == None || Caster.bDeleteMe || Caster.Health <= 0)
			Finish("the channeler fell");
		else if (Chan == None || Chan.bDeleteMe)
			Finish("no channeler state");
		else if (Chan.ChannelState == 0)
			Finish("the Source was released");
		else if (Chan.ChannelState == 3 && !bStartedExhausted)
			Finish("exhausted");
		else if (Chan.Circle != None && Chan.Circle.Leader != Chan)
			Finish("linked under another leader");
		else if (Level.TimeSeconds >= EndTime)
			Finish("finished");
		else
		{
			UpdateAim();
			if (Level.TimeSeconds >= NextTick)
			{
				NextTick += TickS;
				Burn();
			}
		}
	}
	if (Level.NetMode != NM_DedicatedServer)
		UpdateVisuals(DeltaTime);
}

// ---------------------------------------------------------------------------------------------
// Client visuals

simulated function bool IsLocalFirstPerson()
{
	local PlayerPawn P;

	P = PlayerPawn(Caster);
	return P != None && Viewport(P.Player) != None && !P.bBehindView && P.ViewTarget == None;
}

simulated function GetStream(out vector Hand, out vector Dir)
{
	local rotator R;
	local vector X, Y, Z;

	if (PlayerPawn(Caster) != None && Viewport(PlayerPawn(Caster).Player) != None)
		R = Caster.ViewRotation;	// the local caster: its own, smooth view
	else
	{
		R.Pitch = AimPitch;
		R.Yaw = AimYaw;
	}
	GetAxes(R, X, Y, Z);
	Dir = X;
	if (IsLocalFirstPerson())
		Hand = Caster.Location + vect(0,0,1) * Caster.EyeHeight + X * 38 + Y * 9 - Z * 16;
	else
		Hand = Caster.Location + vect(0,0,1) * Caster.EyeHeight * 0.6 + X * 30;
}

simulated function int Emit(int Kind, vector Loc, vector Vel, float Life, float S0, float S1, float Glow, Texture Tex)
{
	local int i;

	for (i = 0; i < NF; i++)
		if (F[i] == None)
			break;
	if (i >= NF)
		return -1;
	F[i] = Spawn(class'CoopFxMote', self,, Loc);
	if (F[i] == None)
		return -1;
	F[i].Texture = Tex;
	F[i].DrawScale = S0;
	FV[i] = Vel;
	FAge[i] = 0;
	FLife[i] = Life;
	FS0[i] = S0;
	FS1[i] = S1;
	FGlow[i] = Glow;
	FKind[i] = Kind;
	return i;
}

simulated function LoadAp()
{
	local int i;

	for (i = 0; i < 8; i++)
	{
		ApPuff[i] = class'CoopApFx'.static.Frame("APFire", "puff", i);
		ApCore[i] = class'CoopApFx'.static.Frame("APFire", "core", i);
		ApConj[i] = class'CoopApFx'.static.Frame("APFire", "conj", i);
		if (ApPuff[i] == None || ApCore[i] == None || ApConj[i] == None)
			bAp = false;
	}
	for (i = 0; i < 10; i++)
		ApImpact[i] = class'CoopApFx'.static.Frame("APFire", "impact", i);
	for (i = 0; i < 16; i++)
		ApDissip[i] = class'CoopApFx'.static.Frame("APFire", "dissip", i);
	ApEmber = class'CoopApFx'.static.Frame("APFire", "ember", 0);
	if (ApImpact[9] == None || ApDissip[15] == None || ApEmber == None)
		bAp = false;
	Log("WOTMOD-COOP: fx fire stream look=" $ class'CoopApFx'.static.Eval(bAp, "assetpipeline-fireball-v005", "classic"));
}

simulated function vector Jitter(float A)
{
	local vector V;

	V.X = (FRand() * 2 - 1) * A;
	V.Y = (FRand() * 2 - 1) * A;
	V.Z = (FRand() * 2 - 1) * A;
	return V;
}

simulated function UpdateVisuals(float DeltaTime)
{
	local int i, n;
	local vector Hand, Dir, X, Y, Z, HitLoc, HitNorm;
	local float P, Env, Near, A;
	local bool bFP;

	if (Caster == None || Caster.bDeleteMe)
		return;
	T += DeltaTime;
	GetStream(Hand, Dir);
	bFP = IsLocalFirstPerson();
	if (!bApChecked)
	{
		bApChecked = true;
		bAp = class'CoopApFx'.static.Use();
		if (bAp)
			LoadAp();
		bNew = class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self);
		bFlames = class'CoopApFx'.static.Wanted() && class'CoopFlame'.static.Drawn(self);
		if (bAp && !bFlames)
			Emit(4, Hand, vect(0,0,0), 0.56, 0.62, 0.95, 1.0, ApConj[0]);	// the flames are conjured at the hand
	}
	if (bAp && bEnded && !bDissipated)
	{
		bDissipated = true;
		Emit(6, Hand + Dir * 260, vect(0,0,40), 0.85, 0.3, 0.55, 0.75, ApDissip[0]);
	}
	if (bFlames)
		TickFlames(DeltaTime, Hand, Dir, bFP);
	if (bAp && !bEnded && T >= NextImpact)
	{
		NextImpact = T + 0.16;
		if (Trace(HitLoc, HitNorm, Hand + Dir * 700, Hand, false) != None)
			Emit(5, HitLoc + HitNorm * 14, HitNorm * 40 + vect(0,0,30), 0.5, 0.16, 0.34, 0.85, ApImpact[0]);
	}
	if (bEnded)
		Fade = FMax(0, Fade - DeltaTime / 0.35);
	else
		Fade = FMin(1, Fade + DeltaTime / 0.15);
	if (bNew)
	{
		if (bFlames)
			TickWisps(Hand, Dir, bFP);
		else
			TickStrands(Hand, Dir, bFP);
		TickHeat(Hand, Dir, bFP);
	}
	// emit: flame tongues, embers and the source's threads wound around the root of the stream
	if (!bEnded)
	{
		EmitAcc += DeltaTime * 48.0;
		if (bNew)
			EmitAcc += DeltaTime * 14.0;		// denser: the tongues overlap into one body
		n = int(EmitAcc);
		EmitAcc -= n;
		GetAxes(rotator(Dir), X, Y, Z);
		for (i = 0; i < n; i++)
		{
			if (bFlames)
			{
				// the flame volumes are the fire: only sparks and embers thrown off it
				if (bAp && FRand() < 0.16)
					Emit(1, Hand + Dir * (60 + 200 * FRand()), Dir * (420 + 300 * FRand()) + Jitter(200) + vect(0,0,140), 0.8, 0.16, 0.05, 1.3, ApEmber);
			}
			else if (bAp)
			{
				Emit(0, Hand + Dir * 8 * FRand(), Dir * (820 + 220 * FRand()) + Jitter(110), 0.5 + 0.15 * FRand(),
					0.45, 2.2 + 0.6 * FRand(), 0.95, ApPuff[0]);
				if (FRand() < 0.22)
					Emit(3, Hand + Dir * 18, Dir * (300 + 120 * FRand()) + Jitter(40), 0.36, 0.42, 0.85, 0.9, ApCore[Rand(8)]);
				if (FRand() < 0.18)
					Emit(1, Hand + Dir * 40, Dir * (500 + 300 * FRand()) + Jitter(220) + vect(0,0,90), 0.7, 0.22, 0.08, 1.2, ApEmber);
			}
			else
			{
				Emit(0, Hand + Dir * 8 * FRand(), Dir * (820 + 220 * FRand()) + Jitter(110), 0.5 + 0.15 * FRand(),
					0.14, 1.15 + 0.35 * FRand(), 0.9, Flames[Rand(4)]);
				if (FRand() < 0.18)
					Emit(1, Hand + Dir * 40, Dir * (500 + 300 * FRand()) + Jitter(220) + vect(0,0,90), 0.7, 0.10, 0.04, 1.2,
						Texture'WoTCoop.Fx.Ember');
			}
			if (FRand() < 0.3 && !bNew && !bFlames)
			{
				A = T * 14.0 + FRand() * 6.28;
				if (Source == SRC_SAIDIN)
					Emit(2, Hand + (Y * Cos(A) + Z * Sin(A)) * 10, Dir * 520 + (Y * Cos(A + 1.6) + Z * Sin(A + 1.6)) * 160
						+ Jitter(60), 0.28, 0.22, 0.05, 1.3, Arcs[Rand(8)]);
				else
					Emit(2, Hand + (Y * Cos(A) + Z * Sin(A)) * 10, Dir * 480 + (Y * Cos(A + 1.6) + Z * Sin(A + 1.6)) * 120,
						0.32, 0.20, 0.06, 1.2, Texture'WoTCoop.Fx.SaidarMote');
			}
		}
	}
	for (i = 0; i < NF; i++)
	{
		if (F[i] == None)
			continue;
		FAge[i] += DeltaTime;
		if (FAge[i] >= FLife[i])
		{
			F[i].Destroy();
			F[i] = None;
			continue;
		}
		P = FAge[i] / FLife[i];
		if (FKind[i] == 0)
		{
			FV[i] = FV[i] * (1.0 - 1.6 * DeltaTime) + vect(0,0,160) * DeltaTime;	// flames slow and rise
			Env = FMin(P / 0.12, 1.0) * (1.0 - P) * (1.0 - P) * 1.5;
			if (bAp)
				F[i].Texture = ApPuff[Min(int(P * 8.0), 7)];	// the puff's own life: kindling, billow, smoke
			else if (FRand() < DeltaTime * 10)
				F[i].Texture = Flames[Rand(4)];
		}
		else if (FKind[i] >= 3)
		{
			Env = FMin(P / 0.1, 1.0) * (1.0 - P * P);
			if (FKind[i] == 3)
				F[i].Texture = ApCore[int(FAge[i] * 16.0) % 8];
			else if (FKind[i] == 4)
			{
				F[i].Texture = ApConj[Min(int(P * 8.0), 7)];
				FV[i] = vect(0,0,0);
				F[i].SetLocation(Hand);
			}
			else if (FKind[i] == 5)
				F[i].Texture = ApImpact[Min(int(P * 10.0), 9)];
			else
				F[i].Texture = ApDissip[Min(int(P * 16.0), 15)];
		}
		else if (FKind[i] == 1)
		{
			FV[i] = FV[i] * (1.0 - 0.8 * DeltaTime) + vect(0,0,-260) * DeltaTime;
			Env = (1.0 - P) * (0.7 + 0.3 * Sin(T * 40 + i));
		}
		else
		{
			Env = FMin(P / 0.08, 1.0) * (1.0 - P);
			if (Source == SRC_SAIDIN && FRand() < DeltaTime * 14)
				F[i].Texture = Arcs[Rand(8)];
		}
		F[i].SetLocation(F[i].Location + FV[i] * DeltaTime);
		F[i].DrawScale = FS0[i] + (FS1[i] - FS0[i]) * P;
		// in first person the root of the stream stays dim so the crosshair and targets remain clear
		Near = 1.0;
		if (bFP)
			Near = FClamp(VSize(F[i].Location - Hand) / 180.0, 0.18, 1.0);
		F[i].ScaleGlow = FGlow[i] * Env * Near;
	}
	// the fire lights the street around it: a warm, flickering light that rides along the flames
	// (stopped short of a wall in the way) and dies with them
	SetLocation(Hand + Dir * 220);
	if (Lit == None && !bEnded)
	{
		Lit = class'CoopLight'.static.Make(self, Hand + Dir * 160, 1.0, 0.52, 0.18, 0.0, 720, 130, 0.5, true);
		if (Lit != None)
			Lit.Flicker(0.22, 31.0);
	}
	if (Lit != None)
	{
		if (Trace(HitLoc, HitNorm, Hand + Dir * 240, Hand, false) != None)
			Lit.SetLocation(HitLoc - Dir * 24 + vect(0,0,10));
		else
			Lit.SetLocation(Hand + Dir * 200 + vect(0,0,14));
		Lit.PeakIntensity = 3.2 * Fade;
		if (Fade <= 0 && bEnded)
		{
			Lit.Destroy();
			Lit = None;
		}
	}
}

// M4.7.1: the fire itself - two flame volumes from the hand along the aim: a wide turbulent outer cone and a hotter,
// narrower inner core (layered flame); ignition grows them out of the hand over a quarter second; they stop at the first
// wall (plus a little: the renderer cuts the rest exactly), where a rolling ball of flame splashes; when the stream ends
// they cool (heat falls, smoke rises) and collapse towards the far end.
simulated function TickFlames(float DeltaTime, vector Hand, vector Dir, bool bFP)
{
	local vector HitLoc, HitNorm, Far;
	local float L, Flick, K, Cool;
	local bool bHit;

	if (!bEnded)
		Ignite = FMin(1.0, Ignite + DeltaTime / 0.28);
	Far = Hand + Dir * Reach;
	bHit = Trace(HitLoc, HitNorm, Far, Hand, false) != None;
	L = Reach * 0.82;
	if (bHit)
		L = FMin(L, VSize(HitLoc - Hand) + 40);
	K = Ignite * Ignite * (3 - 2 * Ignite);
	Flick = 0.92 + 0.08 * Sin(T * 23.0) * Sin(T * 7.3 + 1.1);
	Cool = 0;
	if (bEnded)
		Cool = 1.0 - Fade;
	if (Outer == None && !bEnded)
	{
		Outer = class'CoopFlame'.static.Make(self, 1, Hand, Dir, 20, 6, 58, 1.0, 1.15, 0, 0.0, 0.45);
		Inner = class'CoopFlame'.static.Make(self, 1, Hand, Dir, 20, 3, 26, 1.3, 1.6, 0, 0.0, 0.3);
	}
	if (Outer != None && !Outer.bDeleteMe)
	{
		Outer.SetLocation(Hand);
		Outer.FlameDir = Dir;
		Outer.FlameLength = FMax(20, L * K);
		Outer.FlameR1 = 24 + 34 * K;
		Outer.FlameHeat = (1.0 - 0.45 * Cool) * Flick;
		Outer.FlameSmoke = 0.25 + 0.5 * Cool;
		Outer.FlameSpeed = 560;
		Outer.FlameBend = 0.07;
		if (bEnded)
			Outer.FadeAway(0.45);
	}
	if (Inner != None && !Inner.bDeleteMe)
	{
		Inner.SetLocation(Hand + Dir * 4);
		Inner.FlameDir = Dir;
		Inner.FlameLength = FMax(16, L * K * 0.72);
		Inner.FlameR1 = 12 + 16 * K;
		Inner.FlameHeat = (1.3 - 0.7 * Cool) * Flick;
		Inner.FlameSmoke = 0.05;
		Inner.FlameSpeed = 760;
		Inner.FlameBend = 0.05;
		if (bEnded)
			Inner.FadeAway(0.3);
	}
	// the splash where the stream strikes a wall
	if (bHit && !bEnded && K > 0.7 && VSize(HitLoc - Hand) < Reach * 0.85)
	{
		if (Splash == None || Splash.bDeleteMe)
			Splash = class'CoopFlame'.static.Make(self, 2, HitLoc + HitNorm * 20, vect(0,0,1), 0, 30, 30, 0.95, 0.9, 0, 0.15, 0.4);
		if (Splash != None)
		{
			Splash.SetLocation(HitLoc + HitNorm * 22 + vect(0,0,6));
			Splash.FlameR0 = 30 + 6 * Sin(T * 9.0);
			Splash.FlameSmoke = 0.45;
		}
	}
	else if (Splash != None && !Splash.bDeleteMe)
	{
		Splash.FadeAway(0.4);
		Splash = None;
	}
}

// M4.7.1: a few organic wisps of thread round the hand while the stream pours (where the fire is made), never along it
simulated function TickWisps(vector Hand, vector Dir, bool bFP)
{
	local int Pat;
	local float A;

	Pat = class'CoopStrandFx'.static.Organic(self, 5, Source);	// surface_hold: wisps sliding over an unseen sphere
	A = 0.55;
	if (bFP)
		A = 0.35;
	if (Wisps == None && !bEnded && Pat > 0)
		Wisps = class'CoopStrandFx'.static.Make(self, Pat, Hand, rotator(Dir), 0.16, class'CoopStrandFx'.static.ThreadTint(Source, 2, 1.4, 0.5), A, 0, 1.0, 0.25, 0.3);
	if (Wisps != None && !Wisps.bDeleteMe)
	{
		Wisps.SetFrame(Hand - Dir * 2, rotator(Dir), 0.16);
		Wisps.PeakAlpha = A * Fade;
		if (bEnded)
			Wisps.FadeAway(0.25);
	}
}

// M4.7: heat shimmer along the stream - three patches at a third, two thirds and the end of its reach, larger further out;
// in first person the nearest one starts farther from the eyes (no warping of the view itself)
simulated function TickHeat(vector Hand, vector Dir, bool bFP)
{
	local int i;
	local float K, D;

	for (i = 0; i < 3; i++)
	{
		K = 0.3 + 0.32 * i;
		D = Reach * K;
		if (bFP)
			D = FMax(D, 90 + 60 * i);
		if (Heat[i] == None && !bEnded)
			Heat[i] = class'CoopDistort'.static.Make(self, Hand + Dir * D, 2, 26 + 40 * K, 26 + 40 * K, 4.0 + 2.0 * K, 0);
		if (Heat[i] != None && !Heat[i].bDeleteMe)
		{
			Heat[i].SetLocation(Hand + Dir * D + vect(0,0,10));
			Heat[i].S0 = (4.0 + 2.0 * K) * Fade;
			if (bFP)
				Heat[i].S0 *= 0.7;
			if (bEnded && Fade <= 0.01)
			{
				Heat[i].Destroy();
				Heat[i] = None;
			}
		}
	}
}

// M4.6: the woven threads of the stream. Root: 15 = SP_FIRE_HOLD (cone, 80 cm long) at the hands. Body:
// 6 = SP_LANCE_TRAIL (a helix trailing back along -X from its origin) laid with -X along the stream from the
// hands, so it widens away from them and its twist flows outward.
simulated function TickStrands(vector Hand, vector Dir, bool bFP)
{
	local float A, Sc;
	local vector Tint;

	Tint = class'CoopStrandFx'.static.ThreadTint(Source, 2, 1.5, 0.6);
	Sc = 1.6;
	A = 1.0;
	if (bFP)
	{
		Sc = 0.8;
		A = 0.45;		// the crosshair stays readable; seen end-on the helices must not read as a spring
	}
	// M4.6.1: in first person no cone at the hands (seen from behind it is a ring of coils round the root); the
	// threads run along the flame instead, stretched long and narrow so they read as strands in the fire, not a spring
	if (Root == None && !bEnded && !bFP)
		Root = class'CoopStrandFx'.static.Make(self, 15, Hand, rotator(Dir), Sc, Tint, A, 0, 1.0, 0.12, 0.3);
	if (Body == None && !bEnded)
		Body = class'CoopStrandFx'.static.Make(self, 6, Hand, rotator(-Dir), 3.0, Tint, 0.8 * A, 0, 0.8, 0.2, 0.35);
	if (Root != None && !Root.bDeleteMe)
	{
		Root.SetFrame(Hand, rotator(Dir), Sc);
		Root.PeakAlpha = A * Fade;
	}
	if (Body != None && !Body.bDeleteMe)
	{
		if (bFP)
		{
			Body.SetFrame(Hand + Dir * 40, rotator(-Dir), 1.1, 2.8);
			Body.PeakAlpha = 1.1 * A * Fade;
		}
		else
		{
			Body.SetFrame(Hand + Dir * 10, rotator(-Dir), 3.0, 1.25);
			Body.PeakAlpha = 0.8 * A * Fade;
		}
	}
	if (bEnded)
	{
		if (Root != None)
			Root.FadeAway(0.35);
		if (Body != None)
			Body.FadeAway(0.35);
	}
}

simulated function Destroyed()
{
	local int i;

	for (i = 0; i < 3; i++)
		if (Heat[i] != None)
			Heat[i].Destroy();

	if (Root != None)
		Root.FadeAway(0.15);
	if (Body != None)
		Body.FadeAway(0.15);
	if (Wisps != None)
		Wisps.FadeAway(0.15);
	if (Outer != None)
		Outer.FadeAway(0.3);
	if (Inner != None)
		Inner.FadeAway(0.2);
	if (Splash != None)
		Splash.FadeAway(0.3);
	for (i = 0; i < NF; i++)
		if (F[i] != None)
			F[i].Destroy();
	if (Lit != None)
		Lit.Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_SimulatedProxy
	bNetTemporary=False
	bAlwaysRelevant=True
	bCollideActors=False
	bCollideWorld=False
	LightType=LT_None
	AmbientSound=Sound'Angreal.AngrealInventoryFireball.LoopFB'
	SoundRadius=48
	SoundVolume=220
	Flames(0)=Texture'WoTCoop.Fx.Flame0'
	Flames(1)=Texture'WoTCoop.Fx.Flame1'
	Flames(2)=Texture'WoTCoop.Fx.Flame2'
	Flames(3)=Texture'WoTCoop.Fx.Flame3'
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
}
