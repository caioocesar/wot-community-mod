// Original work for the WheelOfTimeMod project (Milestone 4.5, Track D7).
// A weave taking form at the channeler's hands, from AssetPipeline's Arcane Weaving v004 (strands that
// converge into a core, motes along them), adapted to the co-op weaves: about 0.7 s instead of the
// recipe's 1.65 s, smaller, anchored at the hands, and in first person kept low and to the side so the
// crosshair stays clear. Client-local and cosmetic: spawned on every client when the replicated cast
// counter of a channeler changes (ChannelerInfo.UpdateFx); never replicated, never on a server.
//
// The two halves differ in motion and colour, not only in tint (ONE_POWER_VISUAL_IDENTITY.md): saidin
// warm white, turbulent - strands jitter, play fast and flare unevenly, motes dart; saidar neutral white,
// fluid - strands play slower and steadier, motes follow one calm spiral. The art's own hue is dropped
// by the renderer (desaturated sets APSaidin / APSaidar, see wotlab.vfx).
//
// M4.6 (owner review: the M4.5 forms were not noticed in play): with the new look and WoTD3D11Drv the weave forms
// from real woven strands (CoopStrandFx, AssetPipeline strand sets) instead of flipbook sprites, and each weave
// its own way - the Lance's threads twist into a braid and are released forward, Fire's spiral out in a cone,
// the other weaves' threads are drawn in from around the hands (turbulent, uneven for saidin; calm, synchronised
// for saidar) - the Source taken shows short arcs closing on the hands. In first person it plays ahead of the
// camera, a little below the crosshair, large enough to read; a small light flashes as the weave is released.
// F3 (the previous look) keeps the M4.5 sprites.
class CoopWeaveForm extends Effects;

const NM = 10;

var Pawn Caster;
var byte Source;
var bool bEmbrace;			// a smaller flare when the Source is taken (no weave)
var string Group;
var Texture Strands[16], Core[13], Motes[8];
var CoopFxMote Strand[3], CoreM, Mote[10];
var float MA[10], MR[10], MS[10];
var float Age, Life;
// M4.6 woven strands
var int Slot;
var CoopStrandFx Weave;
var bool bStrands, bFlashed;
var float ScaleFP, ScaleTP, ReleaseAt;
var int Element;
var rotator SmoothRot;		// M4.6.1: the view with a short lag (the formation's frame)

simulated function Init(Pawn P, byte InSource, bool bInEmbrace, optional int InSlot)
{
	local int i;

	Caster = P;
	Source = InSource;
	bEmbrace = bInEmbrace;
	Slot = InSlot;
	if (class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self))
	{
		InitStrands();
		return;
	}
	if (Source == 1)
		Group = "APSaidin";
	else
		Group = "APSaidar";
	for (i = 0; i < 16; i++)
		Strands[i] = class'CoopApFx'.static.Frame(Group, "strands", i);
	for (i = 0; i < 13; i++)
		Core[i] = class'CoopApFx'.static.Frame(Group, "core", i);
	for (i = 0; i < 8; i++)
		Motes[i] = class'CoopApFx'.static.Frame(Group, "mote", i);
	if (Strands[15] == None || Core[12] == None || Motes[7] == None)
	{
		Destroy();
		return;
	}
	if (bEmbrace)
		Life = 0.55;
	else if (Source == 1)
		Life = 0.62;	// saidin: seized, quick
	else
		Life = 0.78;	// saidar: guided, unhurried
	for (i = 0; i < 3; i++)
		if (!bEmbrace || i == 0)
			Strand[i] = Spawn(class'CoopFxMote', self,, Location);
	CoreM = Spawn(class'CoopFxMote', self,, Location);
	for (i = 0; i < NM; i++)
	{
		MA[i] = FRand() * 6.283;
		MR[i] = 18 + 14 * FRand();
		MS[i] = 0.7 + 0.6 * FRand();
		if (Source != 1)
		{
			MA[i] = i * 0.628;	// saidar: evenly spaced on one spiral
			MR[i] = 24;
			MS[i] = 1.0;
		}
		Mote[i] = Spawn(class'CoopFxMote', self,, Location);
	}
}

// M4.6: the weave's own strands (see the class comment). Patterns: tools/wotlab/strands.py.
// M4.6.1 (owner: "strange ribbons crossing the first-person camera"): every weave forms as a gesture (strand
// generation v002) - threads drawn from both hands into a focus, interlaced there into the weave's own motif, then
// released: the Lance a tightening vortex streaking forward, the Fire a knot thrown into the flame, the Shield
// interlaced loops widening round the caster, the Shockwave a ring driven into the ground, the Bind a double curl sent
// at the target, the Ward a precise ring laid on the ground. First person: at a focus below the crosshair, the hands
// just below the edges of the view (CoopPresent); others: in front of the chest. Saidin turbulent, saidar fluid.
// M4.7.1 (owner: "too geometric, like wireframes"): with the organic patterns (strand generation v4) every gesture is
// made of braided bundles of fine threads (filaments) with the Source's motion - saidin turbulent, saidar harmonious;
// the Fire's threads condense and flare as the flame is born (ignite), the Fireball's wrap a sphere and let go. F4 (or a
// renderer without them) keeps the M4.7 gestures.
simulated function InitStrands()
{
	local int Pat, Org;
	local float Sc, Dur, A, PlayRate;

	bStrands = true;
	Element = 0;
	if (bEmbrace)
	{
		Pat = 4;	// CoopStrandFx SP_EMBRACE_SAIDAR
		if (Source == 1)
			Pat = 3;	// CoopStrandFx SP_EMBRACE_SAIDIN
		Life = 0.75;
		ScaleFP = 0.75;
		ScaleTP = 1.5;
		Org = class'CoopStrandFx'.static.Organic(self, 0, Source);	// ORG_EMBRACE
		if (Org > 0)
		{
			Pat = Org;
			Life = 0.9;
		}
	}
	else
	{
		ScaleFP = 1.0;
		ScaleTP = 1.15;
		switch (Slot)
		{
			case 0:		// Air Lance (and the circle's lance): a vortex streaking forward
			case 4:
				Pat = 17;	// CoopStrandFx SP_GESTURE_SPIRAL_FORWARD
				Dur = 0.5;
				Element = 1;
				break;
			case 5:		// Fire Stream: a knot thrown into the flame
				Pat = 19;	// CoopStrandFx SP_GESTURE_KNOT_FORWARD
				Dur = 0.55;
				Element = 2;
				break;
			case 1:		// Air Shield: interlaced loops widening round the caster
				Pat = 21;	// CoopStrandFx SP_GESTURE_KNOT_EXPAND
				Dur = 0.8;
				Element = 1;
				break;
			case 2:		// Earth Shockwave: a ring driven into the ground
				Pat = 23;	// CoopStrandFx SP_GESTURE_RING_DOWN
				Dur = 0.6;
				Element = 3;
				break;
			case 3:		// Water Bind: a double curl sent at the target
				Pat = 25;	// CoopStrandFx SP_GESTURE_CURL_FORWARD
				Dur = 0.6;
				Element = 4;
				break;
			case 6:		// Spirit Ward: a precise ring laid on the ground
				Pat = 27;	// CoopStrandFx SP_GESTURE_RING_SETTLE
				Dur = 0.8;
				Element = 5;
				break;
			case 7:		// Light Orb: it forms where it will float (CoopLightOrb)
				Destroy();
				return;
			case 8:		// M4.7.1 Fireball: threads wrap a sphere of fire at the hand, then let it go
				Pat = 19;	// CoopStrandFx SP_GESTURE_KNOT_FORWARD (M4.7 fallback)
				Dur = 0.45;
				Element = 2;
				break;
			default:
				Pat = 17;	// CoopStrandFx SP_GESTURE_SPIRAL_FORWARD
				Dur = 0.5;
		}
		if (Source != 1)
			Pat += 1;		// saidar: the fluid set
		else
			Dur *= 0.9;		// saidin: seized, quicker
		Life = Dur;
		Org = class'CoopStrandFx'.static.Organic(self, OrganicFamily(Slot), Source);
		if (Org > 0)
		{
			Pat = Org;
			Life = OrganicLife(Slot);
			if (Source == 1)
				Life *= 0.92;
			PlayRate = 1.0;
			if (Slot == 0 || Slot == 4)
			{
				PlayRate = 1.7;		// M4.7.1: the Lance leaves at once - its gesture releases with it, not after it
				Life /= PlayRate;
			}
		}
	}

	ReleaseAt = Life * 0.6;
	Sc = ScaleTP;
	if (FirstPerson())
		Sc = ScaleFP;
	SmoothRot = StrandRot();
	A = 1.0;
	if (Org > 0 && FirstPerson())
		A = 0.55;		// M4.7.1: seen from just behind the hands the many filaments add up to white - dimmer there
	Weave = class'CoopStrandFx'.static.Make(self, Pat, StrandAt(), SmoothRot, Sc,
		class'CoopStrandFx'.static.ThreadTint(Source, Element, 1.35, 0.4), A, Life + 0.05, FMax(PlayRate, 1.0), 0.0, 0.1);
	CoreM = None;
	LifeSpan = Life + 0.4;
}

// M4.7.1: HUD slot -> organic family (CoopStrandFx ORG_*) and its set's duration
static function int OrganicFamily(int InSlot)
{
	switch (InSlot)
	{
		case 0: case 4: return 1;	// ORG_SPIRAL_FORWARD
		case 5: return 2;		// ORG_IGNITE
		case 8: return 2;		// ORG_IGNITE (M4.7.1 review: a sphere of threads before the eyes read as a wire ball)
		case 1: return 4;		// ORG_EXPAND
		case 2: return 6;		// ORG_GROUND_DRIVE
		case 3: return 7;		// ORG_CURL_FORWARD
		case 6: return 9;		// ORG_RING_SETTLE
	}
	return 1;
}

static function float OrganicLife(int InSlot)
{
	switch (InSlot)
	{
		case 5: return 0.45;
		case 8: return 0.45;
		case 1: return 0.6;
		case 2: return 0.55;
		case 6: return 0.6;
	}
	return 0.5;
}

static function string Eval(bool b, string T, string F)
{
	if (b)
		return T;
	return F;
}

// M4.6.1: where the gesture forms - in first person at a focus below the crosshair (the Fire's towards the right hand,
// where the stream pours from), for everybody else in front of the chest. The frame follows SmoothRot (the view with a
// short lag) so the weave has weight instead of being pinned to the screen.
simulated function vector StrandAt()
{
	if (FirstPerson())
	{
		if ((Slot == 5 || Slot == 8) && !bEmbrace)
			return class'CoopPresent'.static.FocusFP(Caster, SmoothRot, 8, 6);
		return class'CoopPresent'.static.FocusFP(Caster, SmoothRot);
	}
	return class'CoopPresent'.static.FocusTP(Caster, StrandRot());
}

simulated function rotator StrandRot()
{
	local rotator R;

	R = class'CoopPresent'.static.ViewOf(Caster);
	if (!FirstPerson() && (bEmbrace || (Slot != 0 && Slot != 4 && Slot != 5 && Slot != 8)))
		R.Pitch = 0;		// seen from outside, formations stay level; the Lance and the Fire follow the aim
	R.Roll = 0;
	return R;
}

simulated function TickStrands(float DeltaTime)
{
	local vector X, Y, Z, Knot;
	local float Sc;

	SmoothRot = class'CoopPresent'.static.Ease(SmoothRot, StrandRot(), DeltaTime, 14.0);
	Sc = ScaleTP;
	if (FirstPerson())
		Sc = ScaleFP;
	if (Weave != None && !Weave.bDeleteMe)
		Weave.SetFrame(StrandAt(), SmoothRot, Sc);
	GetAxes(SmoothRot, X, Y, Z);
	Knot = StrandAt();
	if (!bFlashed && Age >= ReleaseAt && Weave != None)
	{
		bFlashed = true;
		class'CoopLight'.static.Flash(self, Knot + X * 6, Weave.StrandTint.X / 1.35, Weave.StrandTint.Y / 1.35, Weave.StrandTint.Z / 1.35,
			0.9, 240, 0.35, 0.06, 30);
	}
}

simulated function bool FirstPerson()
{
	local PlayerPawn P;

	P = PlayerPawn(Caster);
	return P != None && Viewport(P.Player) != None && !P.bBehindView && P.ViewTarget == None;
}

simulated function vector HandsAt(out vector X, out vector Y, out vector Z)
{
	local rotator R;

	R = Caster.ViewRotation;
	if (PlayerPawn(Caster) == None || Viewport(PlayerPawn(Caster).Player) == None)
		R = Caster.Rotation;
	GetAxes(R, X, Y, Z);
	if (FirstPerson())
		return Caster.Location + vect(0,0,1) * Caster.EyeHeight + X * 46 + Y * 14 - Z * 22;	// low right: crosshair clear
	return Caster.Location + vect(0,0,1) * Caster.EyeHeight * 0.5 + X * 34;
}

simulated function Tick(float DeltaTime)
{
	local vector C, X, Y, Z, Off;
	local float P, Conv, Glow, Fps, Wob, A;
	local int i, Fr;
	local bool bFP;

	if (Caster == None || Caster.bDeleteMe)
	{
		Destroy();
		return;
	}
	Age += DeltaTime;
	if (bStrands)
	{
		if (Age >= Life + 0.3)
			Destroy();
		else
			TickStrands(DeltaTime);
		return;
	}
	P = Age / Life;
	if (P >= 1.0)
	{
		Destroy();
		return;
	}
	C = HandsAt(X, Y, Z);
	bFP = FirstPerson();
	SetLocation(C);
	// strands: the recipe's 16 frames compressed into the weave's life; saidin faster and uneven
	if (Source == 1)
		Fps = 16.0 / (Life * 0.8);
	else
		Fps = 16.0 / Life;
	Fr = Min(int(Age * Fps), 15);
	Conv = FClamp(P / 0.7, 0, 1);		// strands converge during the first 70%, the core then flares
	for (i = 0; i < 3; i++)
	{
		if (Strand[i] == None)
			continue;
		Strand[i].Texture = Strands[Clamp(Fr + i * 2 - 2, 0, 15)];
		Off = vect(0,0,0);
		if (Source == 1)
		{
			Wob = 1.0 - Conv;
			Off = (Y * (FRand() - 0.5) + Z * (FRand() - 0.5)) * 9 * Wob;	// turbulent
			Glow = (0.55 + 0.45 * FRand()) * (1.0 - P);
		}
		else
		{
			A = Age * 3.0 + i * 2.09;
			Off = (Y * Cos(A) + Z * Sin(A)) * 5 * (1.0 - Conv);		// fluid
			Glow = 0.8 * (1.0 - P * P);
		}
		Strand[i].SetLocation(C + Off - X * 6 * i);
		Strand[i].DrawScale = 0.30 * (1.0 - 0.3 * Conv);
		if (bFP)
			Strand[i].DrawScale *= 0.65;
		Strand[i].ScaleGlow = Glow * 1.1;
	}
	// the core forms where the strands meet
	if (CoreM != None)
	{
		CoreM.SetLocation(C + X * 4);
		CoreM.Texture = Core[Clamp(int(FMax(P - 0.35, 0) / 0.65 * 13.0), 0, 12)];
		CoreM.DrawScale = 0.12 + 0.30 * FClamp((P - 0.35) / 0.4, 0, 1);
		if (bFP)
			CoreM.DrawScale *= 0.7;
		CoreM.ScaleGlow = FClamp((P - 0.3) / 0.2, 0, 1) * (1.0 - P) * 2.2;
	}
	// motes drawn in along the strands
	for (i = 0; i < NM; i++)
	{
		if (Mote[i] == None)
			continue;
		if (Source == 1)
			MA[i] += DeltaTime * (6.0 + 6.0 * FRand()) * MS[i];
		else
			MA[i] += DeltaTime * 4.0;
		Off = (Y * Cos(MA[i]) + Z * Sin(MA[i])) * MR[i] * (1.0 - Conv * 0.9);
		Mote[i].SetLocation(C + Off);
		Mote[i].Texture = Motes[int(Age * 16.0 + i) % 8];
		Mote[i].DrawScale = 0.16;
		Mote[i].ScaleGlow = (1.0 - P) * 0.9;
		if (bEmbrace && i > 4)
			Mote[i].ScaleGlow = 0;
	}
}

simulated function Destroyed()
{
	local int i;

	if (Weave != None)
		Weave.FadeAway(0.12);
	for (i = 0; i < 3; i++)
		if (Strand[i] != None)
			Strand[i].Destroy();
	if (CoreM != None)
		CoreM.Destroy();
	for (i = 0; i < NM; i++)
		if (Mote[i] != None)
			Mote[i].Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	bCollideActors=False
	bCollideWorld=False
	LifeSpan=2.0
}
