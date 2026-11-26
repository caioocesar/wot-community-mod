// Original work for the WheelOfTimeMod project (Milestone 3.3, Track C).
// Visual of the Air Shield weave. Two layers, never mixed:
//   * the ELEMENT (Air): faint, nearly colourless streaks circling the channeler in two tilted
//     rings - a secondary layer, dim and desaturated;
//   * the SOURCE threads that hold the weave: saidin = warm-white crackling arcs jumping along
//     the rings; saidar = neutral-white motes gliding smoothly in and out of them.
// Client-local and cosmetic: ChannelerInfo spawns it on every client while ShieldUntil (a
// replicated value) lies in the future. Textures: CoopAura's #exec imports.
// M4.6 (new look, WoTD3D11Drv): the weave itself is a lattice of real woven threads around the channeler
// (CoopStrandFx: drawn in over half a second, then held, turning slowly); a blow flares it (the absorbed force
// made visible), it widens and fades when the shield ends. In first person its owner sees it form around them
// and flare when struck, otherwise it stays out of their view; the saidin arc sprites are gone.
class CoopAirShieldFx extends Effects;

const SRC_SAIDIN = 1;
const NAIR = 14;
const NSRC = 6;

var Actor Followed;
var byte Source;
var float T, Fade;
var bool bFadingOut;
var CoopFxMote Air[14];
var CoopFxMote Thread[6];
var float AirSeed[14], ThreadSwap[6];
var Texture Streaks[4];
var Texture Arcs[8];
var CoopLight Lit;		// M4.2: a faint pale light around the defensive threads
var bool bNew;			// M4.6 woven lattice
var CoopStrandFx Form, Hold;
var float HitGlow;

simulated function Init(Actor A, byte InSource, bool bHideFromOwner)
{
	local int i;

	Followed = A;
	Source = InSource;
	bNew = class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self);
	// 7 = SP_SHIELD_FORM. M4.6.1: not in its owner's first-person view - a lattice drawn round the body is drawn round
	// the camera (lines across the whole screen); the owner sees the gesture widen from the hands instead (CoopWeaveForm)
	if (bNew && !class'CoopStrandFx'.static.FirstPersonOwner(A))
		Form = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 5, Source, 7), LatticeAt(), LatticeRot(), LatticeScale(), LatticeTint(), FormAlpha(), 0.65, 1.0, 0.0, 0.15);
	for (i = 0; i < NAIR; i++)
	{
		Air[i] = Spawn(class'CoopFxMote', A,, A.Location);
		Air[i].bOwnerNoSee = bHideFromOwner;
		Air[i].Texture = Streaks[i % 4];
		if (i % 5 == 4)
			Air[i].Texture = Texture'WoTCoop.Fx.AirMote';
		AirSeed[i] = FRand() * 6.2832;
	}
	for (i = 0; i < NSRC && !bNew; i++)
	{
		Thread[i] = Spawn(class'CoopFxMote', A,, A.Location);
		Thread[i].bOwnerNoSee = bHideFromOwner;
		if (Source == SRC_SAIDIN)
			Thread[i].Texture = Arcs[Rand(8)];
		else
			Thread[i].Texture = Texture'WoTCoop.Fx.SaidarMote';
	}
	Lit = class'CoopLight'.static.Make(self, A.Location, 0.88, 0.93, 1.0, 0.0, 240, 70, 0.4);
	if (Lit != None)
		Lit.Follow(A, vect(0,0,20));
}

simulated function SetOwnerHidden(bool bHide)
{
	local int i;

	for (i = 0; i < NAIR; i++)
		if (Air[i] != None)
			Air[i].bOwnerNoSee = bHide;
	for (i = 0; i < NSRC; i++)
		if (Thread[i] != None)
			Thread[i].bOwnerNoSee = bHide;
}

simulated function FadeOut()
{
	bFadingOut = true;
}

// M4.6 helpers: the lattice is centred on the body, a little wider than the M4.5 rings
simulated function vector LatticeAt()
{
	return Followed.Location + vect(0,0,4);
}

simulated function rotator LatticeRot()
{
	local rotator R;

	R.Yaw = Followed.Rotation.Yaw;
	return R;
}

simulated function float LatticeScale()
{
	local float S;

	S = FMax(Followed.CollisionRadius, 14.0) * 2.1 * 1.25 / 32.5;		// pattern radius 62 cm = 32.5 units
	if (class'CoopStrandFx'.static.FirstPersonOwner(Followed))
		S *= 1.12;		// from inside: the threads pass around the edges of the view
	if (bFadingOut)
		S *= 1.0 + 0.25 * (1.0 - FMax(Fade, 0));
	return S;
}

simulated function vector LatticeTint()
{
	return class'CoopStrandFx'.static.ThreadTint(Source, 1, 1.25, 0.45);
}

simulated function float FormAlpha()
{
	if (class'CoopStrandFx'.static.FirstPersonOwner(Followed))
	{
		if (class'CoopStrandFx'.default.SilkState == 1 && !class'CoopHUD'.default.bOrganicStrandsV1 && !class'CoopHUD'.default.bClassicStrands)
			return 0.4;		// M4.8: the denser silk lattice, drawn round its owner's own view
		return 0.7;
	}
	return 1.0;
}

// a blow struck the shield: the lattice flares (CoopFx FX_SHIELD_HIT)
simulated function Pulse(vector At)
{
	HitGlow = 1.0;
}

simulated function Tick(float DeltaTime)
{
	local vector Base, P;
	local float R, H, A, Tilt, Z, G, Jit;
	local int i, Ring;

	if (Followed == None || Followed.bDeleteMe)
	{
		Destroy();
		return;
	}
	T += DeltaTime;
	if (bFadingOut)
		Fade -= DeltaTime / 0.6;
	else
		Fade = FMin(1.0, Fade + DeltaTime / 0.3);
	if (Fade <= 0.0)
	{
		Destroy();
		return;
	}
	Base = Followed.Location;
	SetLocation(Base);
	R = FMax(Followed.CollisionRadius, 14.0) * 2.1;
	H = FMax(Followed.CollisionHeight, 30.0);
	if (bNew)
		TickLattice(DeltaTime);
	// Air: two rings tilted against each other, turning in opposite directions
	for (i = 0; i < NAIR; i++)
	{
		Ring = i % 2;
		A = AirSeed[i] + T * (1.7 - 3.4 * Ring);
		Tilt = 0.35 - 0.7 * Ring;
		Z = H * (0.15 - 0.3 * Ring) + Sin(A) * R * Tilt;
		P = vect(1,0,0) * Cos(A) * R + vect(0,1,0) * Sin(A) * R + vect(0,0,1) * Z;
		Air[i].SetLocation(Base + P);
		Air[i].DrawScale = 0.42;
		Air[i].ScaleGlow = Fade * (0.32 + 0.08 * Sin(T * 2.3 + AirSeed[i]));
		if (bNew)
			Air[i].ScaleGlow *= 0.6;		// the woven lattice carries the shield now
	}
	if (bNew)
	{
		if (Lit != None)
		{
			Lit.PeakIntensity = (0.45 + 0.9 * HitGlow) * Fade;
			Lit.LitIntensity = Lit.PeakIntensity;
		}
		return;
	}
	// Source threads
	for (i = 0; i < NSRC; i++)
	{
		Ring = i % 2;
		A = i * 1.0472 + T * (1.7 - 3.4 * Ring);
		if (Source == SRC_SAIDIN)
		{
			Jit = 0.25 * Sin(T * 23.0 + i * 5.0);			// jumpy, turbulent
			A += Jit;
			ThreadSwap[i] += DeltaTime;
			if (ThreadSwap[i] > 0.06)
			{
				ThreadSwap[i] = 0.0;
				Thread[i].Texture = Arcs[Rand(8)];
			}
			G = 0.85 + 0.15 * Sin(T * 19.0 + i);
			Thread[i].DrawScale = 0.26;
		}
		else
		{
			G = 0.8;									// steady
			Thread[i].DrawScale = 0.17;
		}
		Tilt = 0.35 - 0.7 * Ring;
		Z = H * (0.15 - 0.3 * Ring) + Sin(A) * R * Tilt;
		P = vect(1,0,0) * Cos(A) * R * (0.92 + 0.08 * Sin(T * 1.3 + i))
			+ vect(0,1,0) * Sin(A) * R * (0.92 + 0.08 * Sin(T * 1.3 + i)) + vect(0,0,1) * Z;
		Thread[i].SetLocation(Base + P);
		Thread[i].ScaleGlow = Fade * G * 0.75;
	}
	if (Lit != None)
	{
		Lit.PeakIntensity = 0.45 * Fade;
		Lit.LitIntensity = Lit.PeakIntensity;
	}
}

// M4.6: the woven lattice - drawn in, then held; a blow flares it; it widens as the shield ends
simulated function TickLattice(float DeltaTime)
{
	local float A;
	local bool bFP;

	HitGlow = FMax(0, HitGlow - DeltaTime / 0.4);
	bFP = class'CoopStrandFx'.static.FirstPersonOwner(Followed);
	if (Form != None && !Form.bDeleteMe)
		Form.SetFrame(LatticeAt(), LatticeRot(), LatticeScale());
	if (Hold == None && T >= 0.5 && !bFadingOut)		// 8 = SP_SHIELD_HOLD
		Hold = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 5, Source, 8), LatticeAt(), LatticeRot(), LatticeScale(), LatticeTint(), 0.0, 0, 1.0, 0.0, 0.3);
	if (Hold != None && !Hold.bDeleteMe)
	{
		Hold.SetFrame(LatticeAt(), LatticeRot(), LatticeScale());
		A = 0.5 + 1.1 * HitGlow;
		if (bFP)
			A = 0.4 * HitGlow;		// out of its owner's view unless struck (a brief shimmer at the edges of the view)
		if (bFP && class'CoopStrandFx'.static.IsSilk(Hold.StrandPattern))
			A *= 0.3;		// M4.8: the silk lattice is twice as dense - struck, it covered the whole view from inside

		Hold.PeakAlpha = A * FMax(Fade, 0) * FMin(1.0, (T - 0.5) / 0.25);
	}
}

simulated function Destroyed()
{
	local int i;

	if (Form != None)
		Form.FadeAway(0.1);
	if (Hold != None)
		Hold.FadeAway(0.15);
	for (i = 0; i < NAIR; i++)
		if (Air[i] != None)
			Air[i].Destroy();
	for (i = 0; i < NSRC; i++)
		if (Thread[i] != None)
			Thread[i].Destroy();
	if (Lit != None)
		Lit.Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	Physics=PHYS_None
	bCollideActors=False
	bCollideWorld=False
	Streaks(0)=Texture'WoTCoop.Fx.AirStreak0'
	Streaks(1)=Texture'WoTCoop.Fx.AirStreak1'
	Streaks(2)=Texture'WoTCoop.Fx.AirStreak2'
	Streaks(3)=Texture'WoTCoop.Fx.AirStreak3'
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
}
