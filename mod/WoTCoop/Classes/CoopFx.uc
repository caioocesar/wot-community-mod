// Original work for the WheelOfTimeMod project (Milestone 4, Track B).
// A short burst of One Power sprites, simulated locally on each client (never replicated).
// Spawned by CoopFxEvent (the replicated trigger) or directly by client-side code (projectile
// impacts, shield ripples). Every kind follows the visual language of
// docs/research/ONE_POWER_VISUAL_IDENTITY.md: the SOURCE (saidin warm-white turbulent arcs /
// saidar neutral-white smooth motes) carries the weave, the ELEMENT (Air pale, Earth dust, Water
// sea-green) is a secondary layer.
// M4.6 (new look): the woven threads are real strands now (CoopStrandFx; the shockwave's and the bind's are spawned
// here, the others by their effects), so these bursts keep only their physical layers - air, dust, stone, water,
// flame, spirit motes, lights - and the source sparks become soft motes (no arcs: saidin is restless, not
// electric). F3 (the previous look) keeps every M4.5 sprite.
class CoopFx extends Effects;

#exec TEXTURE IMPORT NAME=Dust0 FILE=Textures\wotcoop_fx_dust0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Dust1 FILE=Textures\wotcoop_fx_dust1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Dust2 FILE=Textures\wotcoop_fx_dust2.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Debris0 FILE=Textures\wotcoop_fx_debris0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Debris1 FILE=Textures\wotcoop_fx_debris1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Debris2 FILE=Textures\wotcoop_fx_debris2.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=WaterMote FILE=Textures\wotcoop_fx_watermote.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidinSpark FILE=Textures\wotcoop_fx_saidinspark.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidarSpark FILE=Textures\wotcoop_fx_saidarspark.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=AirRing FILE=Textures\wotcoop_fx_airring.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=WhiteRing FILE=Textures\wotcoop_fx_whitering.bmp GROUP=Fx MIPS=ON
// M4.1: Fire Stream and Spirit Ward
#exec TEXTURE IMPORT NAME=Flame0 FILE=Textures\wotcoop_fx_flame0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Flame1 FILE=Textures\wotcoop_fx_flame1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Flame2 FILE=Textures\wotcoop_fx_flame2.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Flame3 FILE=Textures\wotcoop_fx_flame3.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Ember FILE=Textures\wotcoop_fx_ember.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Smoke0 FILE=Textures\wotcoop_fx_smoke0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Smoke1 FILE=Textures\wotcoop_fx_smoke1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SpiritMote FILE=Textures\wotcoop_fx_spiritmote.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Glyph0 FILE=Textures\wotcoop_fx_glyph0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Glyph1 FILE=Textures\wotcoop_fx_glyph1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Glyph2 FILE=Textures\wotcoop_fx_glyph2.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=Glyph3 FILE=Textures\wotcoop_fx_glyph3.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SpiritRing FILE=Textures\wotcoop_fx_spiritring.bmp GROUP=Fx MIPS=ON
// M4.2: Light Orb
#exec TEXTURE IMPORT NAME=OrbSaidin FILE=Textures\wotcoop_fx_orbsaidin.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=OrbSaidar FILE=Textures\wotcoop_fx_orbsaidar.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidarThread0 FILE=Textures\wotcoop_fx_saidarthread0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidarThread1 FILE=Textures\wotcoop_fx_saidarthread1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidarThread2 FILE=Textures\wotcoop_fx_saidarthread2.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidarThread3 FILE=Textures\wotcoop_fx_saidarthread3.bmp GROUP=Fx MIPS=ON
// M4.6: the Light Orb as a clean globe (WoTD3D11Drv draws HDTextures\WoTCoop.Fx.Globe*.png instead)
#exec TEXTURE IMPORT NAME=GlobeSaidin FILE=Textures\wotcoop_fx_globesaidin.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=GlobeSaidar FILE=Textures\wotcoop_fx_globesaidar.bmp GROUP=Fx MIPS=ON
// M4.6: saidin's threads without the crackle (aura, hand motes in the new look)
#exec TEXTURE IMPORT NAME=SaidinThread0 FILE=Textures\wotcoop_fx_saidinthread0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidinThread1 FILE=Textures\wotcoop_fx_saidinthread1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidinThread2 FILE=Textures\wotcoop_fx_saidinthread2.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=SaidinThread3 FILE=Textures\wotcoop_fx_saidinthread3.bmp GROUP=Fx MIPS=ON

const FX_LANCE_LAUNCH = 1;
const FX_LANCE_IMPACT = 2;
const FX_SHIELD_UP = 3;
const FX_SHIELD_HIT = 4;
const FX_SHIELD_END = 5;
const FX_SHOCKWAVE = 6;
const FX_SHOCK_HIT = 7;
const FX_BIND_CAST = 8;
const FX_BIND_END = 9;
const FX_LINK = 10;
const FX_UNLINK = 11;
const FX_EMBRACE = 12;
const FX_RELEASE = 13;
const FX_CIRCLE_CAST = 14;
const FX_FIRE_START = 15;	// M4.1
const FX_FIRE_HIT = 16;
const FX_WARD_UP = 17;
const FX_WARD_END = 18;
const FX_WARD_HIT = 19;
const FX_ORB_UP = 20;		// M4.2 (client-local: spawned by CoopLightOrb itself)
const FX_ORB_END = 21;
const FX_AIR_RING = 22;		// M4.6: a ring of pushed air left by the Lance (client-local)
const FX_FIREBALL_BOOM = 23;	// M4.7.1: the Fireball's explosion (EndLoc.X = blast radius)
const FX_KNOCK = 24;		// M4.7.1: a Shadowspawn thrown back / staggered (EndLoc = push direction)
const FX_BURN = 25;		// M4.7.1: a Shadowspawn set burning (follows it a moment)
const FX_UNMADE = 26;		// M4.7.3: a Shadowspawn unmade by Balefire (EndLoc.X = its height)

const NP = 48;
const SRC_SAIDIN = 1;

var byte Kind, Source;
var vector EndLoc;
var float FxScale;
var CoopFxMote M[48];
var vector PV[48], PAcc[48];
var float PAge[48], PLife[48], PSize0[48], PSize1[48], PGlow[48], PDrag[48], PDelay[48];
var int PFlags[48];		// 1 = saidin crackle (texture swaps), 2 = modulated (dark) sprite, 4 = sharp fade-in
var int N;
var Texture Arcs[8], Dusts[3], Debris[3], Flames[4], Smokes[2];
var float T;
var bool bNew;		// M4.6 look: woven strands carry the threads
var bool bDots;		// M4.7.1: the loose source sparks (owner: "disconnected glowing dots") - only in the previous looks

// Called right after spawning: Kind and parameters, then the burst is built.
simulated function Setup(byte InKind, byte InSource, vector InEnd, float InScale)
{
	Kind = InKind;
	Source = InSource;
	EndLoc = InEnd;
	FxScale = InScale;
	if (FxScale <= 0)
		FxScale = 1.0;
	bNew = class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self);
	bDots = !bNew || class'CoopStrandFx'.static.Organic(self, 0, Source) < 0;
	if (bNew)
		Strands();
	Build();
	PlayFxSound();
	FlashLight();
}

// M4.2: the light of the event itself (impacts, activations), per pixel with WoTD3D11Drv. Air stays
// a pale, brief highlight (never fire-coloured); Fire is warm; Earth a dim amber of dust; Water a
// restrained sea-green; Spirit silver; the source's own events white (warm for saidin).
simulated function FlashLight()
{
	local float SR, SG, SB;

	if (Source == SRC_SAIDIN)
	{
		SR = 1.0; SG = 0.90; SB = 0.78;
	}
	else
	{
		SR = 0.97; SG = 0.98; SB = 1.0;
	}
	switch (Kind)
	{
	case FX_LANCE_LAUNCH:
		class'CoopLight'.static.Flash(self, Location, SR, SG, SB, 1.3 * FxScale, 380, 0.22, 0.03, 60);
		break;
	case FX_CIRCLE_CAST:
		class'CoopLight'.static.Flash(self, Location, SR, SG, SB, 2.2, 520, 0.35, 0.04, 80);
		break;
	case FX_LANCE_IMPACT:
		class'CoopLight'.static.Flash(self, Location, 0.86, 0.91, 1.0, 1.8 * FxScale, 420, 0.28, 0.02, 70);
		break;
	case FX_SHIELD_UP:
		class'CoopLight'.static.Flash(self, Location, SR, SG, SB, 1.1, 360, 0.6, 0.08, 90);
		break;
	case FX_SHIELD_HIT:
		class'CoopLight'.static.Flash(self, Location, 0.88, 0.93, 1.0, 1.6, 320, 0.25, 0.02, 70);
		break;
	case FX_SHOCKWAVE:
		class'CoopLight'.static.Flash(self, Location + vect(0,0,30), 0.95, 0.78, 0.55, 1.4, 700, 0.55, 0.05, 160);
		class'CoopLight'.static.Flash(self, Location + vect(0,0,40), SR, SG, SB, 1.2, 300, 0.25, 0.02, 60);
		break;
	case FX_SHOCK_HIT:
		class'CoopLight'.static.Flash(self, Location, 0.95, 0.78, 0.55, 0.6, 220, 0.4, 0.04, 60);
		break;
	case FX_BIND_CAST:
		class'CoopLight'.static.Flash(self, EndLoc, 0.62, 0.95, 0.88, 1.0, 300, 0.6, 0.12, 70);
		break;
	case FX_BIND_END:
		class'CoopLight'.static.Flash(self, Location, 0.62, 0.95, 0.88, 0.6, 240, 0.5, 0.03, 60);
		break;
	case FX_LINK:
	case FX_EMBRACE:
		class'CoopLight'.static.Flash(self, Location, SR, SG, SB, 1.0, 320, 0.6, 0.1, 80);
		break;
	case FX_UNLINK:
	case FX_RELEASE:
		class'CoopLight'.static.Flash(self, Location, SR, SG, SB, 0.6, 260, 0.45, 0.03, 70);
		break;
	case FX_FIRE_START:
		class'CoopLight'.static.Flash(self, Location, 1.0, 0.55, 0.2, 2.2, 520, 0.3, 0.03, 90);
		break;
	case FX_FIRE_HIT:
		class'CoopLight'.static.Flash(self, Location + vect(0,0,20), 1.0, 0.5, 0.18, 1.3, 300, 0.45, 0.05, 70);
		break;
	case FX_FIREBALL_BOOM:
		class'CoopLight'.static.Flash(self, Location + vect(0,0,40), 1.0, 0.55, 0.2, 4.5, 900, 0.7, 0.03, 120);
		break;
	case FX_UNMADE:
		// M4.8: rises with the body's kindling (CoopUnmade, 0.42 s), peaks with its flash, then dies
		class'CoopLight'.static.Flash(self, Location, 1.0, 0.94, 0.82, 4.2, 420, 0.7, 0.42, 60);
		break;
	case FX_WARD_UP:
		class'CoopLight'.static.Flash(self, Location + vect(0,0,40), 0.84, 0.86, 1.0, 1.5, 480, 0.8, 0.15, 140);
		break;
	case FX_WARD_HIT:
		class'CoopLight'.static.Flash(self, Location, 0.84, 0.86, 1.0, 0.9, 260, 0.3, 0.03, 60);
		break;
	case FX_ORB_UP:
		class'CoopLight'.static.Flash(self, Location, SR, SG, SB, 2.0, 420, 0.5, 0.08, 70);
		break;
	case FX_ORB_END:
		class'CoopLight'.static.Flash(self, Location, SR, SG, SB, 1.4, 380, 0.45, 0.02, 70);
		break;
	}
}

// M4.6: the woven strands of this event (new look only)
simulated function Strands()
{
	local vector HitL, HitN, Ground;
	local rotator R;
	local float Radius, Sc;
	local CoopStrandFx F;
	local PlayerPawn Me;
	local vector From;


	switch (Kind)
	{
	case FX_SHOCKWAVE:
		// threads driven into the ground at the feet and racing out to the weave's radius (9 = SP_SHOCK_RADIAL)
		Ground = Location;
		if (Trace(HitL, HitN, Location - vect(0,0,400), Location, false) != None)
			Ground = HitL;
		Radius = FMax(VSize(EndLoc), 300) * FxScale;
		Sc = Radius / 226.0;
		R.Yaw = Rand(65536);
		// M4.7.1: with the organic threads the gesture itself ends racing out along the ground - no second, separate pattern
		if (class'CoopStrandFx'.static.Organic(self, 6, Source) < 0)
			class'CoopStrandFx'.static.Make(self, 9, Ground, R, Sc, class'CoopStrandFx'.static.ThreadTint(Source, 3, 1.5, 0.45), 1.0, 0.95, 1.0, 0.0, 0.2);
		class'CoopDistort'.static.Make(self, Ground + vect(0,0,20), 3, 40, Radius * 1.1, 11.0, 0.6);	// M4.7: the pressure wave
		break;
	case FX_BIND_CAST:
		// the binding flows from the hands to the target: a braided thread of Water (16 = SP_LINK_ARC). M4.6.1: the
		// caster in first person sees it leave the weave's focus below the crosshair, never from under the camera
		Me = class'CoopPresent'.static.LocalCasterAt(self, Location);
		From = Location;
		if (Me != None)
			From = class'CoopPresent'.static.FocusFP(Me, Me.ViewRotation);
		F = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 12, Source, 16), From, rot(0,0,0), 1.0, class'CoopStrandFx'.static.ThreadTint(Source, 4, 1.4, 0.55), 1.0, 0.45, 1.6, 0.04, 0.2);
		if (F != None)
			F.SetBetween(From, EndLoc, 100, 1.4);
		break;
	}
}

// M4.6: a Shadowspawn seared by a ward flares its woven sigil
simulated function SearWards(vector At)
{
	local CoopWard W;

	foreach AllActors(class'CoopWard', W)
		if (VSize((W.Location - At) * vect(1,1,0)) <= W.Radius + 80)
			W.Sear();
}

// M4.6: a blow against an Air Shield brightens the woven lattice of every shield it struck
simulated function PulseShields(vector At)
{
	local CoopAirShieldFx S;

	foreach RadiusActors(class'CoopAirShieldFx', S, 220, At)
		S.Pulse(At);
}

simulated function int Add(vector Loc, vector Vel, float Life, float Size0, float Size1, float Glow, Texture Tex, optional int Flags,
	optional float Drag, optional vector Acc, optional float Delay)
{
	local int i;

	if (N >= NP)
		return -1;
	i = N++;
	M[i] = Spawn(class'CoopFxMote', Owner,, Loc);
	if (M[i] == None)
	{
		N--;
		return -1;
	}
	M[i].Texture = Tex;
	if ((Flags & 2) != 0)
		M[i].Style = STY_Modulated;
	M[i].DrawScale = Size0;
	M[i].ScaleGlow = 0;
	PV[i] = Vel;
	PLife[i] = Life;
	PSize0[i] = Size0;
	PSize1[i] = Size1;
	PGlow[i] = Glow;
	PFlags[i] = Flags;
	PDrag[i] = Drag;
	PAcc[i] = Acc;
	PDelay[i] = Delay;
	return i;
}

simulated function Texture SourceTex()
{
	if (Source == SRC_SAIDIN && bNew)
		return Texture'WoTCoop.Fx.SaidinMote';	// M4.6: no arcs
	if (Source == SRC_SAIDIN)
		return Arcs[Rand(8)];
	return Texture'WoTCoop.Fx.SaidarMote';
}

simulated function Texture SparkTex()
{
	if (Source == SRC_SAIDIN)
		return Texture'WoTCoop.Fx.SaidinSpark';
	return Texture'WoTCoop.Fx.SaidarSpark';
}

simulated function int SourceFlags()
{
	if (Source == SRC_SAIDIN && !bNew)
		return 1;		// the M4.5 crackle (arc texture swaps); the new look has none
	return 0;
}

simulated function vector RandDir()
{
	local vector V;

	V.X = FRand() * 2 - 1;
	V.Y = FRand() * 2 - 1;
	V.Z = FRand() * 2 - 1;
	return Normal(V);
}

simulated function vector Ring(float A, float R)
{
	local vector V;

	V.X = Cos(A) * R;
	V.Y = Sin(A) * R;
	return V;
}

simulated function Build()
{
	local int i;
	local vector L, D, Dir;
	local float A, R, Len;

	L = Location;
	switch (Kind)
	{
	case FX_LANCE_LAUNCH:
	case FX_CIRCLE_CAST:
		// threads of the source gather into the hand, then the air is thrown forward
		for (i = 0; i < 12 && !bNew; i++)
		{
			D = RandDir() * 60 * FxScale;
			Add(L + D, -D / 0.22, 0.24, 0.30 * FxScale, 0.12, 1.4, SourceTex(), SourceFlags() | 4);
		}
		Dir = Normal(EndLoc - L);
		for (i = 0; i < 8; i++)
			Add(L + Dir * 20 * i, Dir * (900 + 300 * FRand()) + RandDir() * 80, 0.25, 0.5 * FxScale, 0.8 * FxScale, 0.5,
				Texture'WoTCoop.Fx.AirMote', 0, 3.0);
		if (bNew)		// at the hands: small, the pushed air shows along the flight instead
			Add(L, vect(0,0,0), 0.25, 0.1 * FxScale, 0.35 * FxScale, 0.5, Texture'WoTCoop.Fx.AirRing', 4);
		else
			Add(L, vect(0,0,0), 0.3, 0.15 * FxScale, 0.9 * FxScale, 1.0, Texture'WoTCoop.Fx.AirRing', 4);
		Add(L, vect(0,0,0), 0.2, 0.25 * FxScale, 0.6 * FxScale, 1.2, SparkTex(), 4);
		break;
	case FX_LANCE_IMPACT:
		Add(L, vect(0,0,0), 0.35, 0.3 * FxScale, 1.6 * FxScale, 1.1, Texture'WoTCoop.Fx.AirRing', 4);
		Add(L, vect(0,0,0), 0.18, 0.6 * FxScale, 1.2 * FxScale, 1.5, SparkTex(), 4);
		for (i = 0; i < 14; i++)
			Add(L, RandDir() * (380 + 260 * FRand()) * FxScale, 0.35 + 0.2 * FRand(), 0.42 * FxScale, 0.15, 0.6,
				Texture'WoTCoop.Fx.AirStreak0', 0, 4.0);
		for (i = 0; i < 10 && bDots; i++)
			Add(L, RandDir() * (200 + 200 * FRand()) * FxScale, 0.3 + 0.25 * FRand(), 0.22 * FxScale, 0.05, 1.3,
				SourceTex(), SourceFlags(), 3.0);
		if (bNew)		// the pushed air of the strike, larger and slower than the M4.5 ring
			Add(L, vect(0,0,0), 0.5, 0.5 * FxScale, 2.6 * FxScale, 0.9, Texture'WoTCoop.Fx.AirRing', 4, 0, vect(0,0,0), 0.04);
		break;
	case FX_SHIELD_UP:
		// air rings expand around the channeler, source threads close them
		for (i = 0; i < 3; i++)
			Add(L, vect(0,0,0), 0.45, 0.4, 2.6 + i * 0.4, 0.9 - i * 0.2, Texture'WoTCoop.Fx.AirRing', 4, 0, vect(0,0,0), i * 0.08);
		for (i = 0; i < 16 && !bNew; i++)
		{
			A = i * 0.3927;
			Add(L + Ring(A, 90), Ring(A + 1.57, 260) + vect(0,0,40), 0.45, 0.3, 0.1, 1.2, SourceTex(), SourceFlags(), 1.0);
		}
		break;
	case FX_SHIELD_HIT:
		Add(L, vect(0,0,0), 0.3, 1.2, 2.8, 1.4, Texture'WoTCoop.Fx.AirRing', 4);
		if (bNew)
			PulseShields(L);
		for (i = 0; i < 10 && bDots; i++)
		{
			D = RandDir();
			Add(L + D * 70, D * 240, 0.3, 0.35, 0.1, 1.2, SparkTex(), 0, 3.0);
		}
		break;
	case FX_SHIELD_END:
		Add(L, vect(0,0,0), 0.5, 1.8, 3.4, 0.7, Texture'WoTCoop.Fx.AirRing', 0);
		for (i = 0; i < 12; i++)
		{
			A = i * 0.5236;
			Add(L + Ring(A, 80), Ring(A, 320) + vect(0,0,60), 0.5, 0.45, 0.2, 0.5, Texture'WoTCoop.Fx.AirStreak1', 0, 2.0);
		}
		break;
	case FX_SHOCKWAVE:
		// the ground heaves: a ring of dust running out to the weave's radius, stones thrown up,
		// and the source's threads flashing into the ground at the feet
		R = FMax(VSize(EndLoc), 300) * FxScale;
		for (i = 0; i < 28; i++)
		{
			A = i * 0.2244 + FRand() * 0.1;
			Add(L + Ring(A, 30) + vect(0,0,8), Ring(A, R / 0.5), 0.75 + 0.25 * FRand(), 0.7, 1.9, 0.75, Dusts[i % 3], 0, 1.6,
				vect(0,0,20));
		}
		for (i = 0; i < 12; i++)
		{
			A = FRand() * 6.28;
			Add(L + Ring(A, 60 + 80 * FRand()), Ring(A, 160 + 160 * FRand()) + vect(0,0,1) * (300 + 250 * FRand()), 0.9 + 0.3 * FRand(),
				0.22 + 0.15 * FRand(), 0.18, 1.0, Debris[i % 3], 2, 0.2, vect(0,0,-950));
		}
		for (i = 0; i < 16 && !bNew; i++)
		{
			A = i * 0.3927;
			Add(L + Ring(A, 70) + vect(0,0,40), Ring(A, -120) + vect(0,0,-260), 0.28, 0.35, 0.1, 1.4, SourceTex(), SourceFlags() | 4);
		}
		Add(L + vect(0,0,10), vect(0,0,0), 0.35, 0.6, 3.6, 0.8, Texture'WoTCoop.Fx.WhiteRing', 4);
		break;
	case FX_SHOCK_HIT:
		for (i = 0; i < 6; i++)
			Add(L + RandDir() * 20, RandDir() * 120 + vect(0,0,160), 0.6, 0.5, 1.1, 0.6, Dusts[i % 3], 0, 1.5);
		for (i = 0; i < 4; i++)
			Add(L, RandDir() * 160 + vect(0,0,240), 0.7, 0.16, 0.12, 1.0, Debris[i % 3], 2, 0.2, vect(0,0,-900));
		break;
	case FX_BIND_CAST:
		// a stream of source threads and water from the channeler's hand to the target
		D = EndLoc - L;
		Len = VSize(D);
		for (i = 0; i < 18 && !bNew; i++)
			Add(L, D / 0.35 + RandDir() * 30, 0.35, 0.28, 0.18, 1.2, SourceTex(), SourceFlags(), 0, vect(0,0,0), i * 0.015);
		for (i = 0; i < 12; i++)
			Add(L, D / 0.4 + RandDir() * 60, 0.4, 0.45, 0.3, 0.8, Texture'WoTCoop.Fx.WaterMote', 0, 0, vect(0,0,0), i * 0.02);
		break;
	case FX_BIND_END:
		for (i = 0; i < 14; i++)
			Add(L + RandDir() * 30, RandDir() * 160 + vect(0,0,80), 0.6, 0.4, 0.15, 0.8, Texture'WoTCoop.Fx.WaterMote', 0, 0.5,
				vect(0,0,-500));
		break;
	case FX_LINK:
		Add(L, vect(0,0,0), 0.45, 0.3, 1.1, 0.8, Texture'WoTCoop.Fx.WhiteRing', 4);
		for (i = 0; i < 18 && !bNew; i++)
		{
			A = i * 0.349;
			Add(L + Ring(A, 70) + vect(0,0,-30), Ring(A + 1.2, 140) + vect(0,0,180), 0.6, 0.3, 0.12, 1.3, SourceTex(), SourceFlags(), 0.8);
		}
		break;
	case FX_UNLINK:
		for (i = 0; i < 14 && bDots; i++)
			Add(L + RandDir() * 30, RandDir() * 300, 0.45, 0.3, 0.05, 1.2, SparkTex(), SourceFlags(), 2.0, vect(0,0,-300));
		break;
	case FX_EMBRACE:
		// threads rise from the ground and close around the body
		for (i = 0; i < 20 && !bNew; i++)
		{
			A = i * 0.314;
			Add(L + Ring(A, 60) + vect(0,0,-40), Ring(A + 1.57, 140) + vect(0,0,190), 0.6, 0.32, 0.14, 1.4, SourceTex(), SourceFlags() | 4, 0.6);
		}
		Add(L, vect(0,0,0), 0.4, 0.3, 1.3, 0.7, Texture'WoTCoop.Fx.WhiteRing', 4);
		break;
	case FX_RELEASE:
		for (i = 0; i < 16 && bDots; i++)
			Add(L + RandDir() * 40, RandDir() * 120 + vect(0,0,120), 0.7, 0.25, 0.05, 0.9, SourceTex(), SourceFlags(), 1.0);
		break;
	case FX_FIRE_START:
		// the source's threads gather at the hands and catch fire
		for (i = 0; i < 14 && !bNew; i++)
		{
			D = RandDir() * 50;
			Add(L + D, -D / 0.2, 0.22, 0.28, 0.1, 1.4, SourceTex(), SourceFlags() | 4);
		}
		Dir = Normal(EndLoc - L);
		for (i = 0; i < 8; i++)
			Add(L + Dir * 12, Dir * (300 + 200 * FRand()) + RandDir() * 120, 0.35, 0.3, 0.9, 1.0, Flames[i % 4], 0, 3.0,
				vect(0,0,150));
		Add(L, vect(0,0,0), 0.25, 0.2, 0.7, 1.1, SparkTex(), 4);
		break;
	case FX_FIRE_HIT:
		if (!bNew || !class'CoopBurn'.static.Ignite(self, L, 0.9))
		{
			for (i = 0; i < 6; i++)
				Add(L + RandDir() * 18, RandDir() * 90 + vect(0,0,140), 0.45 + 0.2 * FRand(), 0.35, 0.8, 0.9, Flames[i % 4], 0, 2.0,
					vect(0,0,120));
			for (i = 0; i < 2; i++)
				Add(L + vect(0,0,20), RandDir() * 30 + vect(0,0,70), 1.1, 0.5, 1.4, 1.0, Smokes[i], 2, 0.8, vect(0,0,30));
		}
		for (i = 0; i < 5; i++)
			Add(L, RandDir() * 260 + vect(0,0,160), 0.6, 0.09, 0.03, 1.3, Texture'WoTCoop.Fx.Ember', 0, 0.6, vect(0,0,-500));
		break;
	case FX_WARD_UP:
		// the ring is woven outward from the channeler's feet, Spirit rising along it
		R = FMax(VSize(EndLoc), 150);
		Add(L + vect(0,0,8), vect(0,0,0), 0.5, 0.4, R / 64.0, 1.0, Texture'WoTCoop.Fx.SpiritRing', 4);
		for (i = 0; i < 24 && !bNew; i++)
		{
			A = i * 0.2618;
			Add(L + Ring(A, 20) + vect(0,0,10), Ring(A, R / 0.45), 0.45, 0.35, 0.25, 1.2, SourceTex(), SourceFlags() | 4, 1.2);
		}
		for (i = 0; i < 12; i++)
		{
			A = i * 0.5236;
			Add(L + Ring(A, R) + vect(0,0,10), vect(0,0,260), 0.8, 0.4, 0.15, 1.0, Texture'WoTCoop.Fx.SpiritMote', 0, 0.8,
				vect(0,0,0), 0.25 + 0.02 * i);
		}
		break;
	case FX_WARD_END:
		R = FMax(VSize(EndLoc), 150);
		for (i = 0; i < 18; i++)
		{
			A = i * 0.349;
			Add(L + Ring(A, R) + vect(0,0,14), Ring(A, 60) + vect(0,0,90), 0.7, 0.35, 0.05, 0.9, Texture'WoTCoop.Fx.SpiritMote', 0, 1.0);
		}
		break;
	case FX_WARD_HIT:
		Add(L, vect(0,0,0), 0.3, 0.5, 1.6, 1.0, Texture'WoTCoop.Fx.SpiritRing', 4);
		if (bNew)
			SearWards(L);
		for (i = 0; i < 8; i++)
			Add(L + RandDir() * 40, RandDir() * 160, 0.35, 0.3, 0.08, 1.1, Texture'WoTCoop.Fx.SpiritMote', 0, 2.0);
		break;
	case FX_ORB_UP:
		// threads of Fire and Air drawn from the hands into one point, a ring as the orb catches
		Dir = EndLoc - L;
		for (i = 0; i < 16 && bDots; i++)
			Add(L + RandDir() * 22, Dir / 0.45 + RandDir() * 40, 0.45, 0.26, 0.12, 1.3, SourceTex(), SourceFlags() | 4, 0.0, vect(0,0,0), i * 0.012);
		Add(EndLoc, vect(0,0,0), 0.45, 0.1, 0.55, 1.0, Texture'WoTCoop.Fx.WhiteRing', 4, 0, vect(0,0,0), 0.4);
		Add(EndLoc, vect(0,0,0), 0.3, 0.2, 0.55, 1.3, SparkTex(), 4, 0, vect(0,0,0), 0.4);
		break;
	case FX_AIR_RING:
		Add(L, vect(0,0,0), 0.32, 0.12 * FxScale, 0.75 * FxScale, 0.4, Texture'WoTCoop.Fx.AirRing', 4);
		break;
	case FX_FIREBALL_BOOM:
		BuildFireball(L);
		break;
	case FX_KNOCK:
		// thrown back: dust kicked up at the feet, a few stones, a short pressure ring
		for (i = 0; i < 5; i++)
			Add(L + RandDir() * 14 + vect(0,0,-30), RandDir() * 90 - EndLoc * 120 + vect(0,0,90), 0.55, 0.35, 0.9, 0.55, Dusts[i % 3], 0, 1.8);
		for (i = 0; i < 3; i++)
			Add(L + vect(0,0,-30), RandDir() * 140 + vect(0,0,220), 0.6, 0.12, 0.1, 1.0, Debris[i % 3], 2, 0.2, vect(0,0,-900));
		if (bNew)
			class'CoopDistort'.static.Make(self, L, 3, 10, 70 * FxScale, 5.0, 0.25);
		break;
	case FX_BURN:
		class'CoopBurn'.static.Ignite(self, L, FxScale);
		break;
	case FX_UNMADE:
		// unmade: a column of white fire where the body stands, growing while it kindles and flaring with its flash
		// (M4.8: 0.42 s in, then 0.25 s out); no blood, no debris
		if (bNew)
			class'CoopFlame'.static.Make(self, 3, L - vect(0,0,1) * FMax(EndLoc.X, 40) * 0.9, vect(0,0,1), FMax(EndLoc.X, 40) * 2.0,
				10, 6, 1.3, 1.2, 0.68, 0.42, 0.26);
		Add(L, vect(0,0,0), 0.28, 0.35, 1.2, 0.9, Texture'WoTCoop.Fx.WhiteRing', 4);
		if (bNew)
			class'CoopDistort'.static.Make(self, L, 1, 24, 50, 5.0, 0.3);
		break;
	case FX_ORB_END:
		// the weave unravels: its threads spring loose and fade
		for (i = 0; i < 14 && bDots; i++)
			Add(L + RandDir() * 10, RandDir() * (140 + 90 * FRand()), 0.6, 0.28, 0.05, 1.1, SourceTex(), SourceFlags(), 1.6, vect(0,0,-40));
		Add(L, vect(0,0,0), 0.35, 0.25, 0.75, 0.8, Texture'WoTCoop.Fx.WhiteRing', 4);
		break;
	}
}

// M4.7.1: the Fireball's explosion - a rolling ball of flame that swells and cools into smoke (procedural flames), the
// AssetPipeline Fireball v005 impact flipbook, debris, embers, smoke, a pressure ring and a strong short light. Without the
// flame volumes the flipbooks and classic flames carry it alone.
simulated function BuildFireball(vector L)
{
	local int i;
	local float R;
	local Texture Imp;

	R = FMax(EndLoc.X, 120) * FxScale;
	if (bNew)
		class'CoopFireballBoom'.static.Make(self, L, R);
	Imp = None;
	if (class'CoopApFx'.static.Use())
		Imp = class'CoopApFx'.static.Frame("APFire", "impact", 0);
	if (Imp != None)
		Add(L + vect(0,0,20), vect(0,0,30), 0.55, 1.2 * FxScale, 2.6 * FxScale, 1.0, Imp, 4);
	else
		for (i = 0; i < 10; i++)
			Add(L + RandDir() * 30, RandDir() * 260 + vect(0,0,120), 0.6 + 0.3 * FRand(), 0.6, 1.8, 1.0, Flames[i % 4], 0, 2.5, vect(0,0,160));
	for (i = 0; i < 10; i++)
		Add(L, RandDir() * (400 + 500 * FRand()) + vect(0,0,260), 0.7 + 0.4 * FRand(), 0.1, 0.04, 1.5, Texture'WoTCoop.Fx.Ember', 0, 1.4, vect(0,0,-700));
	for (i = 0; i < 6; i++)
		Add(L, RandDir() * 260 + vect(0,0,380), 0.9, 0.2 + 0.12 * FRand(), 0.16, 1.0, Debris[i % 3], 2, 0.2, vect(0,0,-950));
	for (i = 0; i < 3; i++)
		Add(L + vect(0,0,40) + RandDir() * 30, RandDir() * 40 + vect(0,0,90), 1.6, 0.8, 2.6, 0.7, Smokes[i % 2], 2, 0.5, vect(0,0,40), 0.25 + 0.1 * i);
	if (bNew)
		class'CoopDistort'.static.Make(self, L, 3, 20, R * 1.6, 10.0, 0.4);
}

simulated function PlayFxSound()
{
	local string S;
	local Sound Snd;

	switch (Kind)
	{
		case FX_LANCE_LAUNCH: S = "Angreal.AirBurst.ActivateAB"; break;
		case FX_CIRCLE_CAST: S = "Angreal.AirBurst.ActivateAB"; break;
		case FX_LANCE_IMPACT: S = "Angreal.AngrealInventoryDart.HitLevelDT"; break;
		case FX_SHIELD_UP: S = "Angreal.AirShield.ActivateAS"; break;
		case FX_SHIELD_HIT: S = "Angreal.AirShield.DeflectAS"; break;
		case FX_SHIELD_END: S = "Angreal.WallOfAir.DeActivateWA"; break;
		case FX_SHOCKWAVE: S = "Angreal.EarthTremor.LaunchET"; break;
		case FX_BIND_CAST: S = "Angreal.WaterShield.ActivateWS"; break;
		case FX_BIND_END: S = "Angreal.Ice.DeActivateIC"; break;
		case FX_LINK: S = "Angreal.Fork.ActivateFK"; break;
		case FX_UNLINK: S = "Angreal.Shift.ActivateSF"; break;
		case FX_EMBRACE: S = "Angreal.LightGlobe.ActivateLG"; break;
		case FX_RELEASE: S = "Angreal.Levitate.DeActivateLT"; break;
		case FX_FIRE_START: S = "Angreal.AngrealInventoryFireball.LaunchFB"; break;
		case FX_FIRE_HIT: S = "Angreal.AngrealInventoryFireball.HitPawnFB"; break;
		case FX_WARD_UP: S = "Angreal.SpiritShield.ActivateSS"; break;
		case FX_WARD_END: S = "Angreal.Levitate.DeActivateLT"; break;
		case FX_WARD_HIT: S = "Angreal.SpiritShield.DeflectSS"; break;
		case FX_ORB_UP: S = "Angreal.LightGlobe.ActivateLG"; break;
		case FX_ORB_END: S = "Angreal.Levitate.DeActivateLT"; break;
		case FX_FIREBALL_BOOM: S = "Angreal.AngrealInventoryFireball.HitPawnFB"; break;
		case FX_KNOCK: S = "Angreal.AngrealInventoryDart.HitPawnDT"; break;
		case FX_UNMADE: S = "Angreal.LightGlobe.ActivateLG"; break;
	}
	if (S == "")
		return;
	Snd = Sound(DynamicLoadObject(S, class'Sound'));
	if (Snd != None)
		PlaySound(Snd, SLOT_None, 1.0,, 1600);
}

simulated function Tick(float DeltaTime)
{
	local int i, Alive;
	local float P, Env;

	T += DeltaTime;
	for (i = 0; i < N; i++)
	{
		if (M[i] == None)
			continue;
		if (PDelay[i] > 0)
		{
			PDelay[i] -= DeltaTime;
			Alive++;
			continue;
		}
		PAge[i] += DeltaTime;
		if (PAge[i] >= PLife[i])
		{
			M[i].Destroy();
			M[i] = None;
			continue;
		}
		Alive++;
		P = PAge[i] / PLife[i];
		if ((PFlags[i] & 4) != 0)
			Env = FMin(P / 0.08, 1.0) * (1.0 - P);
		else
			Env = FMin(P / 0.2, 1.0) * (1.0 - P) * (1.0 - P) * 1.6;
		PV[i] += (PAcc[i] - PV[i] * PDrag[i]) * DeltaTime;
		M[i].SetLocation(M[i].Location + PV[i] * DeltaTime);
		M[i].DrawScale = PSize0[i] + (PSize1[i] - PSize0[i]) * P;
		if ((PFlags[i] & 2) != 0)
			M[i].ScaleGlow = 1.0;
		else
			M[i].ScaleGlow = PGlow[i] * Env;
		if ((PFlags[i] & 1) != 0 && FRand() < DeltaTime * 14.0)
			M[i].Texture = Arcs[Rand(8)];
	}
	if (Alive == 0 && T > 0.1)
		Destroy();
}

simulated function Destroyed()
{
	local int i;

	for (i = 0; i < N; i++)
		if (M[i] != None)
			M[i].Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	Physics=PHYS_None
	bCollideActors=False
	bCollideWorld=False
	LifeSpan=4.0
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
	Dusts(0)=Texture'WoTCoop.Fx.Dust0'
	Dusts(1)=Texture'WoTCoop.Fx.Dust1'
	Dusts(2)=Texture'WoTCoop.Fx.Dust2'
	Debris(0)=Texture'WoTCoop.Fx.Debris0'
	Debris(1)=Texture'WoTCoop.Fx.Debris1'
	Debris(2)=Texture'WoTCoop.Fx.Debris2'
	Flames(0)=Texture'WoTCoop.Fx.Flame0'
	Flames(1)=Texture'WoTCoop.Fx.Flame1'
	Flames(2)=Texture'WoTCoop.Fx.Flame2'
	Flames(3)=Texture'WoTCoop.Fx.Flame3'
	Smokes(0)=Texture'WoTCoop.Fx.Smoke0'
	Smokes(1)=Texture'WoTCoop.Fx.Smoke1'
}
