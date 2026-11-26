// Original work for the WheelOfTimeMod project (Milestone 4.7.1).
// The Fireball's ball of fire in flight. Flight, the direct hit and their replication are the game's generic projectile
// (Angreal.GenericProjectile, like the Lance); the blast is ours and the server's: every Shadowspawn within BlastRadius
// in sight of the burst takes fire damage with fall-off and is thrown back (CoopReact) - players are never hurt by it.
// Clients: a churning ball of flame with a cooling tongue of fire behind it (procedural flames, CoopFlame), sparks, a
// warm moving light, heat shimmer; without WoTD3D11Drv's flames the AssetPipeline Fireball v005 core flipbook instead.
// On impact every client plays the explosion locally (CoopFx FX_FIREBALL_BOOM). Nothing per-particle is replicated.
class CoopFireballProjectile extends GenericProjectile;

var byte Source;			// caster's source (replicated)
var float BlastDamage, BlastRadius, BlastPush;
var CoopFlame Ball, Tail;
var CoopFxMote Core;
var CoopLight Lit;
var CoopDistort Heat;
var Texture CoreFrames[8];
var bool bVisuals, bFlames;
var float T;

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
	local int i;

	bVisuals = true;
	bFlames = class'CoopApFx'.static.Wanted() && class'CoopFlame'.static.Drawn(self);
	if (bFlames)
	{
		Ball = class'CoopFlame'.static.Make(self, 2, Location, vect(0,0,1), 0, 15, 15, 1.15, 1.6, 0, 0.08, 0.15);
		Tail = class'CoopFlame'.static.Make(self, 1, Location, -Velocity, 110, 12, 4, 0.85, 0.9, 0, 0.1, 0.2);
		Heat = class'CoopDistort'.static.Make(self, Location, 2, 30, 30, 4.0, 0);
	}
	else
	{
		for (i = 0; i < 8; i++)
			CoreFrames[i] = class'CoopApFx'.static.Frame("APFire", "core", i);
		Core = Spawn(class'CoopFxMote', self,, Location);
		if (Core != None)
		{
			Core.Texture = CoreFrames[0];
			if (Core.Texture == None)
				Core.Texture = Texture'WoTCoop.Fx.Flame0';
			Core.DrawScale = 0.9;
			Core.ScaleGlow = 1.6;
		}
	}
	Lit = class'CoopLight'.static.Mirror(self, self, vect(0,0,0), 1.0, 0.55, 0.2, 520, 90, 0.4);
}

simulated function Tick(float DeltaTime)
{
	local vector Back;

	if (Level.NetMode == NM_DedicatedServer)
		return;
	if (!bVisuals)
		MakeVisuals();
	T += DeltaTime;
	Back = -Normal(Velocity);
	if (Ball != None && !Ball.bDeleteMe)
	{
		Ball.SetLocation(Location);
		Ball.FlameR0 = 15 + 1.5 * Sin(T * 17.0);
	}
	if (Tail != None && !Tail.bDeleteMe)
	{
		Tail.SetLocation(Location + Back * 6);
		Tail.FlameDir = Back + vect(0,0,0.18);	// the tongue of fire behind it rises as it cools
		Tail.FlameSpeed = 260;
		Tail.FlameSmoke = 0.35;
		Tail.FlameBend = 0.12;
	}
	if (Heat != None && !Heat.bDeleteMe)
		Heat.SetLocation(Location + Back * 30);
	if (Core != None)
	{
		Core.SetLocation(Location);
		if (CoreFrames[0] != None)
			Core.Texture = CoreFrames[int(T * 16.0) % 8];
	}
	if (Lit != None)
	{
		Lit.PeakIntensity = 2.6;
		Lit.LitIntensity = Lit.PeakIntensity;
		if (class'CoopLight'.static.PerPixel(self))
			LightType = LT_None;
		else
			LightType = LT_Steady;
	}
}

simulated function Explode(vector HitLocation, vector HitNormal)
{
	local CoopFx F;

	if (Role == ROLE_Authority)
		Blast(HitLocation + HitNormal * 16);
	if (Level.NetMode != NM_DedicatedServer)
	{
		F = Spawn(class'CoopFx',,, HitLocation + HitNormal * 16);
		if (F != None)
			F.Setup(23, Source, vect(1,0,0) * BlastRadius, 1.0);	// FX_FIREBALL_BOOM
	}
	Super.Explode(HitLocation, HitNormal);
}

// Server: the blast - fire damage with fall-off to every living Shadowspawn in sight of the burst, thrown back from it.
function Blast(vector At)
{
	local Pawn P;
	local vector D, HL, HN;
	local float Dist, K;
	local int Hits;

	foreach RadiusActors(class'Pawn', P, BlastRadius, At)
		if (PlayerPawn(P) == None && P.Health > 0 && Trace(HL, HN, P.Location, At, false) == None)
		{
			D = P.Location - At;
			Dist = VSize(D);
			K = FClamp(1.0 - Dist / BlastRadius, 0.35, 1.0);
			P.TakeDamage(int(BlastDamage * K + 0.5), Instigator, P.Location, Normal(D) * 2000, 'xxFxx');
			class'CoopReact'.static.Push(P, D, BlastPush * K, 160 * K, 0.45 * K, Source);
			class'CoopFxEvent'.static.Send(self, 25, Source, P.Location, vect(0,0,0), 1.2);	// FX_BURN
			Hits++;
		}
	Log("WOTMOD-COOP: fireball blast hit " $ Hits $ " within " $ int(BlastRadius));
}

simulated function Destroyed()
{
	if (Ball != None)
		Ball.FadeAway(0.12);
	if (Tail != None)
		Tail.FadeAway(0.25);
	if (Heat != None)
		Heat.Destroy();
	if (Core != None)
		Core.Destroy();
	if (Lit != None)
		Lit.Destroy();
	Super.Destroyed();
}

defaultproperties
{
	BlastDamage=22.000000
	BlastRadius=190.000000
	BlastPush=320.000000
	DamageType=xxFxx
	Damage=24.000000
	DamageRadius=0.000000
	speed=1350.000000
	MaxSpeed=1350.000000
	MomentumTransfer=8000
	SpawnSound=Sound'Angreal.AngrealInventoryFireball.LaunchFB'
	ImpactSound=Sound'Angreal.AngrealInventoryFireball.HitPawnFB'
	HitPawnSound=Sound'Angreal.AngrealInventoryFireball.HitPawnFB'
	HitWaterSound=Sound'Angreal.AngrealInventoryDart.HitWaterDT'
	HitWaterClass=Class'ParticleSystems.WaterSplash'
	AmbientSound=Sound'Angreal.AngrealInventoryFireball.LoopFB'
	SoundRadius=160
	SoundVolume=170
	DrawType=DT_None
	CollisionRadius=8.000000
	CollisionHeight=8.000000
	LightType=LT_Steady
	LightEffect=LE_NonIncidence
	LightBrightness=220
	LightHue=20
	LightSaturation=80
	LightRadius=10
}
