// Original work for the WheelOfTimeMod project (Milestone 1A; own visuals Milestone 4).
// Projectile of the Lance of Air. Flight, hits, damage and their replication are the game's
// generic projectile (Angreal.GenericProjectile); the look is ours (M4 B5): a pale core of
// compressed Air with the caster's source threads twisting around the flight path (saidin:
// jumping warm-white arcs; saidar: a smooth neutral-white helix) and an air burst with source
// sparks on impact. The fireball look of M1A (lava rock, flames) is gone.
// M4.6 (new look, WoTD3D11Drv): a helix of real woven threads trails the compressed Air (CoopStrandFx, AssetPipeline
// strand set) and pale pressure rings open along the path - the sprite arcs of saidin's trail are gone.
class CoopLanceProjectile extends GenericProjectile;

const NT = 20;
const SRC_SAIDIN = 1;

var byte Source;			// caster's source (replicated)
var float Thick;			// visual scale (the circle lance is larger)
var CoopFxMote Head, Glow;
var CoopFxMote Tr[20];
var float TrAge[20];
var int TrNext;
var float TrAcc, T;
var Texture Arcs[8];
var CoopLight Lit;		// M4.2: pale travelling highlight (per pixel with WoTD3D11Drv)
var CoopStrandFx Trail;		// M4.6
// M4.7.1 (owner: "the threads look disconnected between one stage and the next, e.g. the Lance"): the gesture's threads
// stay joined to the Lance - a braided tether from the weave's focus to the flying Lance for its first moments - and the
// wake behind it is the same organic braid (link_flow) instead of the M4.6 helix
var CoopStrandFx Tether;
var bool bOrgTrail;
var CoopDistort Push;		// M4.7: the air the Lance drives before it
var bool bStrands;
var float RingAcc;
var vector StartLoc;

replication
{
	reliable if (Role == ROLE_Authority)
		Source;
}

simulated function PostBeginPlay()
{
	local ChannelerInfo C;

	Super.PostBeginPlay();
	if (Role == ROLE_Authority && Instigator != None)
		foreach AllActors(class'ChannelerInfo', C)
			if (C.Owner == Instigator)
				Source = C.Source;
}

simulated function MakeVisuals()
{
	Head = Spawn(class'CoopFxMote', self,, Location);
	Head.Texture = Texture'WoTCoop.Fx.AirMote';
	Head.DrawScale = 0.9 * Thick;
	Head.ScaleGlow = 2.2;
	Glow = Spawn(class'CoopFxMote', self,, Location);
	if (Source == SRC_SAIDIN)
		Glow.Texture = Texture'WoTCoop.Fx.SaidinSpark';
	else
		Glow.Texture = Texture'WoTCoop.Fx.SaidarSpark';
	Glow.DrawScale = 0.45 * Thick;
	Glow.ScaleGlow = 1.6;
	if (Source == SRC_SAIDIN)
	{
		LightHue = 22;
		LightSaturation = 205;
	}
	// M4.2: a pale, travelling highlight (Air is not fire: dim, cool white, no warm glow)
	Lit = class'CoopLight'.static.Mirror(self, self, vect(0,0,0), 0.86, 0.91, 1.0, 300 * Thick, 40, 0.5);
	// M4.6: the woven trail (6 = CoopStrandFx SP_LANCE_TRAIL)
	if (class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self))
	{
		Push = class'CoopDistort'.static.Make(self, Location, 1, 20 * Thick, 20 * Thick, 7.0, 0);	// M4.7 pressure
		bOrgTrail = class'CoopStrandFx'.static.Organic(self, 12, Source) > 0;
		if (bOrgTrail)
		{
			Trail = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.Organic(self, 12, Source), Location, rotator(-Velocity), Thick,
				class'CoopStrandFx'.static.ThreadTint(Source, 1, 1.4), 1.0, 0, 1.6, 0.06, 0.3);
			if (Instigator != None)
			{
				Tether = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.Organic(self, 12, Source), TetherFrom(), rot(0,0,0), 1.0,
					class'CoopStrandFx'.static.ThreadTint(Source, 1, 1.4), 0.9, 0.38, 2.0, 0.0, 0.25);
				if (Tether != None)
					Tether.SetBetween(TetherFrom(), Location, 100, 1.0);
			}
		}
		else
			Trail = class'CoopStrandFx'.static.Make(self, 6, Location, rotator(Velocity), 1.15 * Thick,
				class'CoopStrandFx'.static.ThreadTint(Source, 1, 1.4), 1.0, 0, 1.0, 0.06, 0.3);
		bStrands = Trail != None;
		StartLoc = Location;
		if (bStrands)
		{
			Head.DrawScale = 1.1 * Thick;
			Glow.DrawScale = 0.6 * Thick;
		}
	}
}

simulated function Tick(float DeltaTime)
{
	local vector Dir, Up, Side, Off;
	local float Ph, R;
	local int i;

	if (Level.NetMode == NM_DedicatedServer)
		return;
	if (Head == None)
		MakeVisuals();
	T += DeltaTime;
	if (Lit != None)
	{
		Lit.PeakIntensity = 1.0 * Thick;
		Lit.LitIntensity = Lit.PeakIntensity;
		if (class'CoopLight'.static.PerPixel(self))
			LightType = LT_None;
		else
			LightType = LT_Steady;
	}
	Head.SetLocation(Location);
	Glow.SetLocation(Location);
	Head.DrawScale = Thick * (0.85 + 0.1 * Sin(T * 40.0));
	Dir = Normal(Velocity);
	Side = Normal(Dir cross vect(0,0,1));
	Up = Dir cross Side;
	if (bStrands)
	{
		if (Trail != None && !Trail.bDeleteMe)
		{
			if (bOrgTrail)
				Trail.SetFrame(Location, rotator(-Velocity), Thick, 2.4);
			else
				Trail.SetFrame(Location, rotator(Velocity), 1.15 * Thick);
		}
		if (Tether != None && !Tether.bDeleteMe && Instigator != None)
			Tether.SetBetween(TetherFrom(), Location, 100, 1.0);
		if (Push != None && !Push.bDeleteMe)
			Push.SetLocation(Location);
		Head.DrawScale = Thick * (1.05 + 0.1 * Sin(T * 40.0));
		// pressure rings opening along the path (read face-on from behind the caster)
		RingAcc += DeltaTime;
		if (RingAcc > 0.06 && VSize(Location - StartLoc) > 220 && !bOrgTrail)	// never at the caster's face; M4.7.1: with the organic
			// wake the rings read as loose bright dots along the path - the distortion carries the pushed air
		{
			RingAcc = 0;
			Ring();
		}
		return;
	}
	// trail: a source thread twisting around the path
	TrAcc += DeltaTime;
	while (TrAcc > 0.012)
	{
		TrAcc -= 0.012;
		Ph = T * 22.0 + TrNext * 0.7;
		R = 9.0 * Thick;
		if (Source == SRC_SAIDIN)
			R *= 0.6 + 0.9 * FRand();		// turbulent
		Off = (Side * Cos(Ph) + Up * Sin(Ph)) * R;
		if (Tr[TrNext] == None)
			Tr[TrNext] = Spawn(class'CoopFxMote', self,, Location + Off);
		else
			Tr[TrNext].SetLocation(Location + Off);
		if (Source == SRC_SAIDIN)
			Tr[TrNext].Texture = Arcs[Rand(8)];
		else
			Tr[TrNext].Texture = Texture'WoTCoop.Fx.SaidarMote';
		TrAge[TrNext] = 0;
		TrNext = (TrNext + 1) % NT;
	}
	for (i = 0; i < NT; i++)
		if (Tr[i] != None)
		{
			TrAge[i] += DeltaTime;
			Tr[i].ScaleGlow = FMax(0, 1.4 * (1.0 - TrAge[i] / 0.24));
			Tr[i].DrawScale = 0.2 * Thick * (1.0 - TrAge[i] / 0.4);
		}
}

// where the Lance's threads come from: the weave's focus (first person: below the crosshair) or before the caster's chest
simulated function vector TetherFrom()
{
	if (class'CoopPresent'.static.LocalFirstPerson(Instigator))
		return class'CoopPresent'.static.FocusFP(Instigator, class'CoopPresent'.static.ViewOf(Instigator));
	return class'CoopPresent'.static.FocusTP(Instigator, class'CoopPresent'.static.ViewOf(Instigator));
}

// M4.6: one pale ring of pushed air, left behind to open and fade (client-local)
simulated function Ring()
{
	local CoopFx F;

	F = Spawn(class'CoopFx', self,, Location - Normal(Velocity) * 20);
	if (F != None)
		F.Setup(22, Source, Normal(Velocity), 0.55 * Thick);	// FX_AIR_RING
}

simulated function Explode(vector HitLocation, vector HitNormal)
{
	local CoopFx F;
	local Pawn P;

	// M4.7.1: the struck Shadowspawn is driven back along the Lance's flight and checked for a moment (server)
	if (Role == ROLE_Authority)
		foreach RadiusActors(class'Pawn', P, 70 * Thick, HitLocation)
			if (PlayerPawn(P) == None && P.Health > 0)
				class'CoopReact'.static.Push(P, Velocity, 280 * Thick, 90, 0.3 * Thick, Source);

	if (Level.NetMode != NM_DedicatedServer)
	{
		F = Spawn(class'CoopFx',,, HitLocation + HitNormal * 8);
		if (F != None)
			F.Setup(2, Source, vect(0,0,0), Thick);	// FX_LANCE_IMPACT
	}
	Super.Explode(HitLocation, HitNormal);
}

simulated function Destroyed()
{
	local int i;

	if (Head != None)
		Head.Destroy();
	if (Glow != None)
		Glow.Destroy();
	if (Lit != None)
		Lit.Destroy();
	if (Trail != None)
		Trail.FadeAway(0.22);		// the wake lingers a moment where the Lance struck
	if (Tether != None)
		Tether.FadeAway(0.1);
	if (Push != None)
	{
		Push.Destroy();
		class'CoopDistort'.static.Make(self, Location, 3, 16, 120 * Thick, 9.0, 0.35);	// M4.7: the blow's pressure ring
	}
	for (i = 0; i < NT; i++)
		if (Tr[i] != None)
			Tr[i].Destroy();
	Super.Destroyed();
}

defaultproperties
{
	Thick=1.0
	DamageType=Axxxx
	Damage=20.000000
	DamageRadius=100.000000
	speed=1700.000000
	MaxSpeed=1700.000000
	MomentumTransfer=6000
	SpawnSound=Sound'Angreal.AirBurst.ActivateAB'
	ImpactSound=Sound'Angreal.AngrealInventoryDart.HitLevelDT'
	HitPawnSound=Sound'Angreal.AngrealInventoryDart.HitPawnDT'
	HitWaterSound=Sound'Angreal.AngrealInventoryDart.HitWaterDT'
	HitWaterClass=Class'ParticleSystems.WaterSplash'
	AmbientSound=Sound'Angreal.AngrealInventoryDart.LoopDT'
	SoundRadius=160
	SoundVolume=140
	DrawType=DT_None
	CollisionRadius=6.000000
	CollisionHeight=12.000000
	LightType=LT_Steady
	LightEffect=LE_NonIncidence
	LightBrightness=200
	LightHue=0
	LightSaturation=255
	LightRadius=8
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
}
