// Original work for the WheelOfTimeMod project (Milestone 4.2).
// A Light Orb. Server: one per channeler, ends when its time runs out, when it is dismissed (the
// weave cast again), when its channeler falls or leaves the game; the replicated state is tiny
// (caster, source, time left, end flag and reason). Clients: the orb's motion, its woven threads
// and its light are simulated locally from the caster's replicated position and facing - it floats
// above and beside the caster's shoulder, eases after them, hovers, never passes through walls and
// stays out of the centre of its owner's first-person view.
// Look (docs/research/ONE_POWER_VISUAL_IDENTITY.md): saidin - a warm-white heart, restless broken
// threads crackling around it on irregular orbits; saidar - a neutral-white heart, smooth threads
// on two calm interlaced rings. Both light the world (CoopLight, per pixel with WoTD3D11Drv,
// shadow-casting).
// M4.6 (owner review of M4.5: "a simple floating globe of light", docs/research/LIGHT_ORB_SPEC.md):
// the new look is a clean luminous sphere - the threads only converge while it forms and are gone
// once it shines; no arcs, rays, trail or bursts; it contracts and fades when it ends; slightly
// warm white for saidin, neutral white for saidar; and it lights a little more (2.0 / 1200 units).
// The classic look (F3) keeps the M4.5 orb for comparison.
// M4.6.1 (owner review of M4.6: the globe was "too transparent" - an additive sprite lets the wall behind show
// through): with WoTD3D11Drv the globe is a CoopGlobe - an opaque, shaded luminous sphere (white-hot heart, the
// Source's colour towards the rim, round limb) with a soft restrained halo; its light is unchanged (2.0 / 1200).
// Opacity, not more light, is what makes it read as a globe. Other renderers keep the M4.6 sprite globe.
class CoopLightOrb extends Effects;

const SRC_SAIDIN = 1;
const NT = 8;
const NTR = 8;

var Pawn Caster;
var byte Source;
var byte LeftHalves, MaxHalves;	// time left / full, half-seconds (30 s does not fit in tenths)
var bool bEnded;
var byte EndReason;		// 1 expired, 2 dismissed, 3 its channeler fell, 4 its channeler left
// server
var ChannelerInfo Chan;
var string ChanName;
var float EndTime;
// client
var vector OrbPos;
var bool bPlaced, bVisuals, bLogged, bEndFx;
var float T, Form, Fade, Speed;
var CoopFxMote Core, Halo, Th[8], Tr[8];
var float TrAge[8], ThPhase[8], ThRate[8], ThRad[8];
var int NextTrail;
var float TrailAcc;
var CoopLight Lit;
var Texture Arcs[8], SThreads[4];
var bool bClean;		// M4.6 globe (false: the classic M4.5 orb, F3)
var CoopStrandFx Weave;	// M4.6: the threads that close into the globe while it forms (woven strands)
var CoopGlobe Globe;		// M4.6.1: the opaque luminous body (WoTD3D11Drv); None: the sprite globe

replication
{
	reliable if (Role == ROLE_Authority)
		Caster, Source, LeftHalves, MaxHalves, bEnded, EndReason;
}

static function byte Halves(float Seconds)
{
	return Clamp(int(Seconds * 2.0 + 0.99), 0, 255);
}

function Start(ChannelerInfo C, Pawn P, float Seconds)
{
	Chan = C;
	ChanName = C.PlayerName;
	Caster = P;
	Source = C.Source;
	EndTime = Level.TimeSeconds + Seconds;
	MaxHalves = Halves(Seconds);
	LeftHalves = MaxHalves;
	Log("WOTMOD-COOP: light orb by " $ C.PlayerName $ " for " $ Seconds $ "s source=" $ C.SourceName());
}

function Finish(byte Reason, string Why)
{
	if (bEnded)
		return;
	bEnded = true;
	EndReason = Reason;
	LeftHalves = 0;
	AmbientSound = None;
	LifeSpan = 1.4;		// clients see bEnded and let the orb unravel
	Log("WOTMOD-COOP: light orb by " $ ChanName $ " ends (" $ Why $ ")");
}

simulated function Tick(float DeltaTime)
{
	if (Role == ROLE_Authority && !bEnded)
	{
		if (Chan == None || Chan.bDeleteMe || Caster == None || Caster.bDeleteMe)
			Finish(4, "its channeler left");
		else if (Caster.Health <= 0)
			Finish(3, "its channeler fell");
		else if (Level.TimeSeconds >= EndTime)
			Finish(1, "expired");
		else
			LeftHalves = Halves(EndTime - Level.TimeSeconds);
	}
	if (Level.NetMode != NM_DedicatedServer)
		UpdateVisuals(DeltaTime);
	else if (Caster != None && !Caster.bDeleteMe)
		SetLocation(Caster.Location + vect(0,0,60));	// relevancy and sound follow the caster
}

// Is the local viewer the caster (first-person rules apply)?
simulated function bool IsLocalCaster()
{
	return PlayerPawn(Caster) != None && Viewport(PlayerPawn(Caster).Player) != None;
}

simulated function vector Target(float DeltaTime)
{
	local rotator R;
	local vector X, Y, Z, Eye, Want, HitLoc, HitNorm;

	if (Caster == None || Caster.bDeleteMe)
		return OrbPos;
	R = Caster.Rotation;
	if (IsLocalCaster())
		R = PlayerPawn(Caster).ViewRotation;
	R.Pitch = 0;	// follow the facing, not the look up/down: the orb stays steady while aiming
	R.Roll = 0;
	GetAxes(R, X, Y, Z);
	Eye = Caster.Location + vect(0,0,1) * Caster.BaseEyeHeight;
	Want = Eye + X * 78 + Y * 46 + vect(0,0,16) + vect(0,0,1) * 4.0 * Sin(T * 1.7);
	if (Trace(HitLoc, HitNorm, Want, Eye, false) != None)
		Want = HitLoc + HitNorm * 16;
	return Want;
}

static function float Smooth(float X)
{
	X = FClamp(X, 0, 1);
	return X * X * (3 - 2 * X);
}

simulated function Texture ThreadTex(int i)
{
	if (Source == SRC_SAIDIN)
		return Arcs[Rand(8)];
	return SThreads[i % 4];
}

simulated function MakeVisuals()
{
	local int i;

	bVisuals = true;
	bClean = class'CoopApFx'.static.Wanted();
	OrbPos = Target(0);
	if (Caster != None)
		OrbPos = Caster.Location + vect(0,0,1) * Caster.BaseEyeHeight + vector(Caster.Rotation) * 30;	// formed at the hands
	Halo = Spawn(class'CoopFxMote', self,, OrbPos);
	Core = Spawn(class'CoopFxMote', self,, OrbPos);
	if (Source == SRC_SAIDIN)
	{
		Halo.Texture = Texture'WoTCoop.Fx.SaidinGlow';
		Core.Texture = Texture'WoTCoop.Fx.OrbSaidin';
		if (bClean)
			Core.Texture = Texture'WoTCoop.Fx.GlobeSaidin';
	}
	else
	{
		Halo.Texture = Texture'WoTCoop.Fx.SaidarGlow';
		Core.Texture = Texture'WoTCoop.Fx.OrbSaidar';
		if (bClean)
			Core.Texture = Texture'WoTCoop.Fx.GlobeSaidar';
	}
	if (bClean)
	{
		Globe = class'CoopGlobe'.static.Make(self, OrbPos);
		if (Globe != None)
		{
			// warm white with a very restrained golden undertone (saidin) / neutral white (saidar): the colour shows
			// towards the rim, the heart is white in both
			if (Source == SRC_SAIDIN)
			{
				Globe.GlobeColor = vect(1.0, 0.90, 0.74);
				Globe.GlobeHaloColor = vect(1.0, 0.86, 0.66);
			}
			else
			{
				Globe.GlobeColor = vect(0.92, 0.96, 1.0);
				Globe.GlobeHaloColor = vect(0.88, 0.93, 1.0);
			}
			Globe.GlobeHaloSize = 3.2;
			Globe.GlobeIntensity = 0.95;
		}
	}
	if (bClean && class'CoopStrandFx'.static.Drawn(self))		// 3/4 = SP_EMBRACE_SAIDIN/SAIDAR: arcs closing on a point
	{
		if (Source == SRC_SAIDIN)
			Weave = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 11, Source, 3), OrbPos, rot(0,0,0), 0.8, class'CoopStrandFx'.static.ThreadTint(Source, 2, 1.3, 0.2), 1.0, 0.75, 1.0, 0.0, 0.15);
		else
			Weave = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 11, Source, 4), OrbPos, rot(0,0,0), 0.8, class'CoopStrandFx'.static.ThreadTint(Source, 2, 1.3, 0.2), 1.0, 0.75, 1.0, 0.0, 0.15);
	}
	for (i = 0; i < NT && Weave == None; i++)
	{
		Th[i] = Spawn(class'CoopFxMote', self,, OrbPos);
		Th[i].Texture = ThreadTex(i);
		if (bClean)
			Th[i].Texture = SThreads[i % 4];		// formation only: smooth strands for both halves
		ThPhase[i] = i * 6.2832 / NT;
		if (Source == SRC_SAIDIN)
		{
			ThRate[i] = (1.6 + 1.8 * FRand()) * (1 - 2 * (i & 1));	// unequal speeds, both directions
			ThRad[i] = 8 + 4 * FRand();
		}
		else
		{
			ThRate[i] = 1.25;	// one calm direction, one speed
			ThRad[i] = 9.5;
		}
	}
	for (i = 0; i < NTR; i++)
		TrAge[i] = 99;
	if (bClean)
	{
		// M4.6: a little more useful light - reach 1000 -> 1200, body 130 -> 145 (peak 1.5 -> 2.0 below)
		if (Source == SRC_SAIDIN)
			Lit = class'CoopLight'.static.Make(self, OrbPos, 1.0, 0.92, 0.81, 0.0, 1200, 145, 0.6, true);
		else
			Lit = class'CoopLight'.static.Make(self, OrbPos, 0.97, 0.98, 1.0, 0.0, 1200, 145, 0.6, true);
		if (Lit != None && Source == SRC_SAIDIN)
			Lit.Flicker(0.02, 7.0);		// barely alive, never crackling
		PlaySound(Sound(DynamicLoadObject("Angreal.LightGlobe.ActivateLG", class'Sound')), SLOT_Misc, 1.0);
	}
	else
	{
		if (Source == SRC_SAIDIN)
			Lit = class'CoopLight'.static.Make(self, OrbPos, 1.0, 0.90, 0.78, 0.0, 1000, 130, 0.6, true);
		else
			Lit = class'CoopLight'.static.Make(self, OrbPos, 0.97, 0.98, 1.0, 0.0, 1000, 130, 0.6, true);
		if (Lit != None && Source == SRC_SAIDIN)
			Lit.Flicker(0.07, 23.0);
		Burst(20, OrbPos, Target(0));
	}
	Log("WOTMOD-COOP: fx light orb " $ Eval(Source == SRC_SAIDIN, "saidin", "saidar") $ " netmode=" $ Level.NetMode $ " local=" $ IsLocalCaster()
		$ " look=" $ Eval(bClean, Eval(Globe != None, "globe-solid", "globe-sprite"), "classic"));
}

simulated function Burst(byte Kind, vector At, vector EndAt)
{
	local CoopFx F;

	F = Spawn(class'CoopFx', self,, At);
	if (F != None)
		F.Setup(Kind, Source, EndAt, 1.0);
}

static function string Eval(bool bCond, string A, string Bv)
{
	if (bCond)
		return A;
	return Bv;
}

simulated function UpdateVisuals(float DeltaTime)
{
	local int i;
	local vector Want, Old, V, Ax, Ay, View, Dir;
	local float K, A, Rad, Tilt, Near, Glow, P, Sz;
	local PlayerPawn LP;

	if (Caster == None && !bVisuals)
		return;
	if (!bVisuals)
		MakeVisuals();
	T += DeltaTime;
	if (bEnded && !bEndFx)
	{
		bEndFx = true;
		if (!bClean)
			Burst(21, OrbPos, OrbPos);		// M4.6 globe: no burst - it contracts and fades
		Log("WOTMOD-COOP: fx light orb unravels reason=" $ EndReason $ " netmode=" $ Level.NetMode);
	}
	if (bEnded)
		Fade = FMax(0, Fade - DeltaTime / 1.0);
	else
	{
		Form = FMin(1, Form + DeltaTime / 0.7);
		Fade = FMin(1, Fade + DeltaTime / 0.25);
	}
	// critically damped follow: eases after the caster, no overshoot through walls
	Old = OrbPos;
	Want = Target(DeltaTime);
	OrbPos += (Want - OrbPos) * FMin(1.0, DeltaTime * 5.5);
	Speed = VSize(OrbPos - Old) / FMax(DeltaTime, 0.001);
	SetLocation(OrbPos);
	K = Fade * (0.35 + 0.65 * Form);
	// the last three seconds: the weave thins and wavers before it unravels
	if (!bEnded && LeftHalves > 0 && LeftHalves < 6)
		K *= 0.6 + 0.4 * Abs(Sin(T * 7.0));
	// in its owner's first-person view the orb never covers the crosshair
	Near = 1.0;
	if (IsLocalCaster() && !PlayerPawn(Caster).bBehindView)
	{
		LP = PlayerPawn(Caster);
		View = vector(LP.ViewRotation);
		Dir = Normal(OrbPos - (LP.Location + vect(0,0,1) * LP.EyeHeight));
		Near = FClamp(((View Dot Dir) - 0.99) / -0.03, 0.15, 1.0);	// dim inside ~8-14 degrees of the centre
	}
	Core.SetLocation(OrbPos);
	Halo.SetLocation(OrbPos);
	if (Weave != None && !Weave.bDeleteMe)
		Weave.SetFrame(OrbPos, rot(0,0,0), 0.8);
	if (Globe != None && !class'CoopStrandFx'.static.GlobesDrawn(self))
	{
		Globe.GlobeOpacity = 0;		// the renderer stopped drawing globes (WOTGLOBES 0 for an A/B, F7): the sprite globe
		Globe.GlobeHalo = 0;
	}
	if (Globe != None && class'CoopStrandFx'.static.GlobesDrawn(self))
	{
		// M4.6.1: the opaque globe, 13 units across; swells into shape while forming (the threads close on it),
		// breathes very slightly, contracts to nothing as it fades; dims and wavers in its last seconds (K)
		Sz = (0.2 + 0.8 * Smooth(Form)) * (1.0 + 0.015 * Sin(T * 1.6));
		if (bEnded)
			Sz *= 0.15 + 0.85 * Fade;
		Globe.SetLocation(OrbPos);
		Globe.GlobeRadius = 6.5 * Sz;
		Globe.GlobeOpacity = 0.96 * FMin(1.0, K * 1.05) * (0.6 + 0.4 * Smooth(Form)) * Near;
		Globe.GlobeHalo = 0.55 * K * Near;
		Core.ScaleGlow = 0;
		Halo.ScaleGlow = 0;
	}
	else if (bClean)
	{
		// a globe about 10 units across (texture 128, the sphere fills half of it), steady; it swells
		// into shape while forming and contracts to nothing as it fades. Glow 0.62: the renderer draws
		// actor sprites x1.5, so the sphere's own shading (bright middle, softer limb) is kept.
		Core.DrawScale = 0.16 * (0.25 + 0.75 * Smooth(Form)) * (1.0 + 0.012 * Sin(T * 1.6));
		if (bEnded)
			Core.DrawScale *= 0.15 + 0.85 * Fade;
		Core.ScaleGlow = 0.62 * K * Near;
		Halo.DrawScale = 0.30 * (0.5 + 0.5 * Form);
		Halo.ScaleGlow = 0.14 * K * Fade * Near;
	}
	else
	{
		Core.DrawScale = 0.13 * (0.4 + 0.6 * Form) * (1.0 + 0.04 * Sin(T * 3.1));
		if (bEnded)
			Core.DrawScale *= 0.5 + 0.5 * Fade;
		Core.ScaleGlow = 1.15 * K * Near;
		Halo.DrawScale = 0.38 + 0.03 * Sin(T * 2.3);
		Halo.ScaleGlow = 0.38 * K * Near;
	}
	// threads: converge while forming, circle while it shines, fly apart when it unravels
	for (i = 0; i < NT; i++)
	{
		if (Th[i] == None)
			continue;
		if (bClean && Form >= 1.0)
		{
			Th[i].Destroy();		// formed: only the globe remains
			Th[i] = None;
			continue;
		}
		Rad = ThRad[i] * (1.0 + 3.0 * (1.0 - Form));
		if (bEnded)
			Rad *= 1.0 + 3.5 * (1.0 - Fade);
		if (Source == SRC_SAIDIN)
		{
			A = ThPhase[i] + T * ThRate[i] + 0.6 * Sin(T * 2.7 + i * 1.9);
			Rad *= 1.0 + 0.22 * Sin(T * 5.3 + i * 2.1);
			Tilt = 0.7 * Sin(T * 0.9 + i * 0.8);
			if (FRand() < DeltaTime * 14.0)
				Th[i].Texture = Arcs[Rand(8)];
		}
		else
		{
			A = ThPhase[i] + T * ThRate[i] * (1 - 2 * (i & 1));	// two interlaced rings turning opposite ways
			Tilt = 0.55 * (1 - 2 * (i & 1)) + 0.12 * Sin(T * 0.6);
		}
		Ax = vect(1,0,0) * Cos(A) + vect(0,1,0) * Sin(A);
		Ay = vect(0,0,1) * Sin(A) * Tilt;
		V = (Ax + Ay) * Rad;
		Th[i].SetLocation(OrbPos + V);
		Th[i].DrawScale = 0.17;
		if (Source == SRC_SAIDIN)
			Glow = 0.9 + 0.3 * FRand();
		else
			Glow = 0.85 + 0.15 * Sin(T * 2.0 + i);
		Th[i].ScaleGlow = Glow * K * Near * (0.5 + 0.5 * Form);
		if (bClean)
		{
			Th[i].ScaleGlow = Glow * Fade * Near * 1.2 * (1.0 - Form) * (1.0 - Form);	// gone as the globe closes
			Th[i].DrawScale = 0.15;
		}
	}
	// a faint trail of motes while the orb moves (classic look only)
	if (!bClean)
		TrailAcc += DeltaTime * FClamp(Speed / 120.0, 0.0, 1.0) * 18.0 * Fade;
	while (TrailAcc >= 1.0)
	{
		TrailAcc -= 1.0;
		i = NextTrail;
		NextTrail = (NextTrail + 1) % NTR;
		if (Tr[i] == None)
			Tr[i] = Spawn(class'CoopFxMote', self,, OrbPos);
		if (Tr[i] == None)
			continue;
		if (Source == SRC_SAIDIN)
			Tr[i].Texture = Texture'WoTCoop.Fx.SaidinSpark';
		else
			Tr[i].Texture = Texture'WoTCoop.Fx.SaidarMote';
		Tr[i].SetLocation(OrbPos + VRand() * 6);
		TrAge[i] = 0;
	}
	for (i = 0; i < NTR; i++)
	{
		if (Tr[i] == None)
			continue;
		TrAge[i] += DeltaTime;
		P = TrAge[i] / 0.6;
		if (P >= 1.0)
		{
			Tr[i].ScaleGlow = 0;
			continue;
		}
		Tr[i].DrawScale = 0.14 * (1.0 - 0.6 * P);
		Tr[i].ScaleGlow = 0.8 * (1.0 - P) * Near;
		Tr[i].SetLocation(Tr[i].Location + vect(0,0,10) * DeltaTime);
	}
	if (Lit != None)
	{
		Lit.SetLocation(OrbPos);
		// usable light without flooding: about lightmap level 0.68 at 100 units, 0.22 at 300, 0.07 at 600
		// M4.6 globe: 0.87 / 0.32 / 0.09 (+27 % / +50 % / +80 %), reach 1200 (measured: experiments/M4.6/orb_m46.py)
		Lit.PeakIntensity = 1.5 * Fade * (0.45 + 0.55 * Form);
		if (bClean)
			Lit.PeakIntensity = 2.0 * Fade * (0.45 + 0.55 * Form);
		if (Source != SRC_SAIDIN)
			Lit.PeakIntensity *= 1.0 + 0.03 * Sin(T * 1.3);
		Lit.LitIntensity = Lit.PeakIntensity;
		if (Fade <= 0 && bEnded)
		{
			Lit.Destroy();
			Lit = None;
		}
	}
	if (!bLogged && Form >= 1.0)
	{
		bLogged = true;
		Log("WOTMOD-COOP: fx light orb formed at " $ OrbPos $ " caster=" $ Caster $ " local=" $ IsLocalCaster());
	}
}

simulated function Destroyed()
{
	local int i;

	if (Level.NetMode == NM_Client)
		Log("WOTMOD-COOP: fx light orb gone on this client ended=" $ bEnded $ " reason=" $ EndReason);

	if (Core != None)
		Core.Destroy();
	if (Halo != None)
		Halo.Destroy();
	if (Globe != None)
		Globe.Destroy();
	if (Weave != None)
		Weave.FadeAway(0.1);
	for (i = 0; i < NT; i++)
		if (Th[i] != None)
			Th[i].Destroy();
	for (i = 0; i < NTR; i++)
		if (Tr[i] != None)
			Tr[i].Destroy();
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
	AmbientSound=Sound'Angreal.LightGlobe.LoopLG'
	SoundRadius=14
	SoundVolume=70
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
	SThreads(0)=Texture'WoTCoop.Fx.SaidarThread0'
	SThreads(1)=Texture'WoTCoop.Fx.SaidarThread1'
	SThreads(2)=Texture'WoTCoop.Fx.SaidarThread2'
	SThreads(3)=Texture'WoTCoop.Fx.SaidarThread3'
}
