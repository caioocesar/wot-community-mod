// Original work for the WheelOfTimeMod project (Milestone 4.6, Tracks C/D).
// One woven strand pattern in the world - the threads of the One Power as real ribbons, drawn by WoTD3D11Drv
// (WoTStrands.cpp reads the Strand* fields below through the engine's reflection every frame; the engine itself
// draws nothing: DrawType none). The patterns are AssetPipeline strand sets (engine-neutral animated polylines,
// HDTextures\WoTCoop.strands.bin written by `wotlab strands`); the ids below are the mod's (tools/wotlab/strands.py).
//
// Client-local and cosmetic, like every co-op visual: spawned on each client from replicated gameplay state or
// events (never on a dedicated server, never replicated), so no particle or strand data crosses the network.
// The owner moves it (SetFrame / follow), it plays its pattern time and fades in and out on its own.
// Without WoTD3D11Drv (or with its strands off) nothing draws it: Drawn() lets effects keep their sprites then.
class CoopStrandFx extends Effects;

// pattern ids (tools/wotlab/strands.py PATTERNS)
const SP_FORM_SAIDIN = 1;
const SP_FORM_SAIDAR = 2;
const SP_EMBRACE_SAIDIN = 3;
const SP_EMBRACE_SAIDAR = 4;
const SP_LANCE_BRAID = 5;
const SP_LANCE_TRAIL = 6;
const SP_SHIELD_FORM = 7;
const SP_SHIELD_HOLD = 8;
const SP_SHOCK_RADIAL = 9;
const SP_BIND_FORM = 10;
const SP_BIND_HOLD = 11;
const SP_WARD_FORM = 12;
const SP_WARD_HOLD = 13;
const SP_FIRE_FORM = 14;
const SP_FIRE_HOLD = 15;
const SP_LINK_ARC = 16;
// M4.6.1 (strand generation v002, AssetPipeline composition "gesture"): threads drawn from both hands into a focus,
// interlaced there, then released - saidin (turbulent) first, saidar (fluid) + 1
const SP_GESTURE_SPIRAL_FORWARD = 17;	// Air Lance, circle lance
const SP_GESTURE_KNOT_FORWARD = 19;	// Fire Stream
const SP_GESTURE_KNOT_EXPAND = 21;	// Air Shield
const SP_GESTURE_RING_DOWN = 23;		// Earth Shockwave
const SP_GESTURE_CURL_FORWARD = 25;	// Water Bind
const SP_GESTURE_RING_SETTLE = 27;	// Spirit Ward

// M4.7.1 (strand generation v4, AssetPipeline composition "organic"): bundles of fine threads, each strand drawn by the
// renderer as several filaments. Id = SP_ORG + 2 x family (+ 1 for saidar, the harmonious profile); Organic() below.
const SP_ORG = 30;
const ORG_EMBRACE = 0;
const ORG_SPIRAL_FORWARD = 1;	// Air Lance
const ORG_IGNITE = 2;		// Fire Stream ignition
const ORG_SPHERE_FORM = 3;	// Fireball formation
const ORG_EXPAND = 4;		// Air Shield formation
const ORG_SURFACE_HOLD = 5;	// Air Shield held; wisps round the Fire Stream's hand
const ORG_GROUND_DRIVE = 6;	// Earth Shockwave
const ORG_CURL_FORWARD = 7;	// Water Bind formation
const ORG_COIL_HOLD = 8;		// Water Bind held
const ORG_RING_SETTLE = 9;	// Spirit Ward formation
const ORG_GROUND_HOLD = 10;	// Spirit Ward held
const ORG_ORB_FORM = 11;		// Light Orb forming
const ORG_LINK_FLOW = 12;	// circle links, Water Bind's thread
// M4.8 (AssetPipeline "silk" sets, ADR-161): the same 13 families, slower layered flow, 12 filaments per strand, deeper volume
const SP_SILK = 60;

const CM = 0.525;		// world units per centimetre (1 / 1.905): strand sets arrive converted to world units

// --- read by the renderer -----------------------------------------------------------------------------
var int StrandPattern;
var float StrandTime;			// seconds into the pattern (looping patterns wrap in the renderer)
var float StrandAlpha;
var vector StrandX, StrandY, StrandZ;	// the pattern's +X (forward), +Y (left), +Z (up) in the world, scaled
var vector StrandTint;			// linear RGB multiplier
var float StrandWidth;			// ribbon width over the thread width (the halo around the core; default 4)
var float StrandSeed;
var int StrandFlags;

// --- driven here -----------------------------------------------------------------------------------------
var float Age, Life, Rate, FadeIn, FadeOut, PeakAlpha;
var bool bEnding, bForever;
var float EndAge;
var byte RendererState;		// client-wide (default): 0 unknown, 1 the renderer draws strands, 2 it does not
var byte GlobeState;		// client-wide (default, M4.6.1): 1 the renderer draws luminous globes (CoopGlobe), 2 it does not
var byte OrganicState;		// client-wide (default, M4.7.1): 1 the renderer has the organic patterns (filaments), 2 it does not
var byte SilkState;		// client-wide (default, M4.8): 1 the renderer has the silk patterns too
var float NextRendererCheck;

// Spawns a pattern at Loc with the orientation R (X = R's forward) and the given scale (1 = the set's own size,
// already in world units). Life <= 0: until FadeAway() is called. Nothing on a dedicated server.
static function CoopStrandFx Make(Actor Ctx, int Pattern, vector Loc, rotator R, float Scale, vector Tint, float Alpha,
	float InLife, optional float InRate, optional float InFadeIn, optional float InFadeOut)
{
	local CoopStrandFx F;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer || !Drawn(Ctx))
		return None;
	F = Ctx.Spawn(class'CoopStrandFx', Ctx,, Loc);
	if (F == None)
		return None;
	F.StrandPattern = Pattern;
	F.SetFrame(Loc, R, Scale);
	F.StrandTint = Tint;
	F.PeakAlpha = Alpha;
	F.Life = InLife;
	if (IsSilk(Pattern) && InLife > 0)
		F.Life = InLife * 1.35;
	F.bForever = InLife <= 0;
	F.Rate = 1.0;
	if (InRate > 0)
		F.Rate = InRate;
	F.FadeIn = InFadeIn;
	F.FadeOut = 0.25;
	if (InFadeOut > 0)
		F.FadeOut = InFadeOut;
	F.StrandSeed = FRand() * 6.283;
	F.Update(0);
	return F;
}

// Place and orient the pattern: X along R's forward, Y to its left, Z up; Scale on all three axes.
simulated function SetFrame(vector Loc, rotator R, float Scale, optional float LengthScale)
{
	local vector X, Y, Z;

	GetAxes(R, X, Y, Z);
	if (LengthScale <= 0)
		LengthScale = 1.0;
	SetLocation(Loc);
	StrandX = X * (Scale * LengthScale);
	StrandY = -Y * Scale;		// the engine's Y points right; strand sets use +Y = left
	StrandZ = Z * Scale;
}

// A pattern laid between two points (+X from A to B, its length in centimetres given): links, beams.
simulated function SetBetween(vector A, vector B, float PatternLengthCm, float Scale)
{
	local vector X, Y, Z, D;
	local float L;

	D = B - A;
	L = VSize(D);
	if (L < 1)
		return;
	X = D / L;
	Y = Normal(vect(0,0,1) Cross X);
	if (VSize(Y) < 0.1)
		Y = vect(0,1,0);
	Z = X Cross Y;
	SetLocation(A);
	StrandX = X * (L / (PatternLengthCm * CM));		// the whole length, whatever the distance
	StrandY = Y * Scale;
	StrandZ = Z * Scale;
}

simulated function FadeAway(optional float Seconds)
{
	if (bEnding)
		return;
	bEnding = true;
	EndAge = Age;
	if (Seconds > 0)
		FadeOut = Seconds;
}

simulated function Tick(float DeltaTime)
{
	Update(DeltaTime);
}

simulated function Update(float DeltaTime)
{
	local float A;

	Age += DeltaTime;
	StrandTime += DeltaTime * Rate;		// accumulated: a change of rate never jumps the pattern
	A = PeakAlpha;
	if (FadeIn > 0)
		A *= FMin(1.0, Age / FadeIn);
	if (!bForever && !bEnding && Life > 0 && Age >= Life - FadeOut)
	{
		bEnding = true;
		EndAge = Age;
	}
	if (bEnding)
	{
		A *= FMax(0.0, 1.0 - (Age - EndAge) / FMax(FadeOut, 0.01));
		if (Age - EndAge >= FadeOut)
		{
			Destroy();
			return;
		}
	}
	StrandAlpha = A;
}

// Does the renderer draw strands (WoTD3D11Drv with WeaveStrands, remastered look)? Asked once a second through
// the WOTSTRANDS console reply, client-wide.
static function bool Drawn(Actor Ctx)
{
	local PlayerPawn P;
	local string R;

	if (Ctx.Level.TimeSeconds < default.NextRendererCheck && default.RendererState != 0)
		return default.RendererState == 1;
	default.NextRendererCheck = Ctx.Level.TimeSeconds + 1.0;
	foreach Ctx.AllActors(class'PlayerPawn', P)
		if (Viewport(P.Player) != None)
			break;
	if (P == None)
		return default.RendererState == 1;
	R = P.ConsoleCommand("WOTSTRANDS");
	if (InStr(R, "strands=1") >= 0 && InStr(R, "patterns=0") < 0 && InStr(R, "look=original") < 0)
		default.RendererState = 1;
	else
		default.RendererState = 2;
	if (InStr(R, "strands=1") >= 0 && InStr(R, "globes=1") >= 0 && InStr(R, "look=original") < 0)
		default.GlobeState = 1;
	else
		default.GlobeState = 2;
	if (InStr(R, "filaments=") >= 0 && int(Mid(R, InStr(R, "patterns=") + 9)) >= 54)	// 28 earlier patterns + 26 organic
		default.OrganicState = 1;
	else
		default.OrganicState = 2;
	if (InStr(R, "filaments=") >= 0 && int(Mid(R, InStr(R, "patterns=") + 9)) >= 80)	// + 26 silk (M4.8)
		default.SilkState = 1;
	else
		default.SilkState = 2;
	return default.RendererState == 1;
}

// M4.6.1: does the renderer draw luminous globes (the Light Orb's opaque body)? Same reply as Drawn().
static function bool GlobesDrawn(Actor Ctx)
{
	Drawn(Ctx);
	return default.GlobeState == 1;
}

// M4.7.1: the organic pattern of a family for a Source (saidin turbulent, saidar harmonious); -1 when the renderer lacks
// them or the player chose the M4.7 gestures (F4, CoopHUD.bClassicStrands) - the caller keeps its previous pattern then.
static function int Organic(Actor Ctx, int Family, byte Source)
{
	local int Base;

	if (Ctx == None || class'CoopHUD'.default.bClassicStrands || !Drawn(Ctx) || default.OrganicState != 1)
		return -1;
	// M4.8: the silk sets (same families, slower layered flow, dense filaments in depth) unless the player chose the
	// M4.7.1 organic ones (F4) or the renderer's file predates them
	Base = SP_ORG;
	if (!class'CoopHUD'.default.bOrganicStrandsV1 && default.SilkState == 1)
		Base = SP_SILK;
	if (Source == 1)
		return Base + 2 * Family;
	return Base + 2 * Family + 1;
}

// M4.8: silk patterns run longer than the organic ones (formations x 1.35, see AssetPipeline ADR-161): a formation's
// life is stretched to match, so the threads keep flowing past the moment the weave goes off (gameplay is not delayed)
static function bool IsSilk(int Pattern)
{
	return Pattern >= SP_SILK && Pattern < SP_SILK + 26;
}

// The organic pattern if there is one, else the given previous one.
static function int OrganicOr(Actor Ctx, int Family, byte Source, int Previous)
{
	local int P;

	P = Organic(Ctx, Family, Source);
	if (P < 0)
		return Previous;
	return P;
}

// Source colours of the threads (the element tints multiply these): saidin warm white with a restrained golden
// undertone, saidar neutral white (docs/research/ONE_POWER_VISUAL_IDENTITY.md).
static function vector SourceTint(byte Source, optional float Gain)
{
	local vector V;

	if (Gain <= 0)
		Gain = 1.0;
	// M4.7.1: a clearer (still restrained) golden undertone for saidin, a faintly cool neutral white for saidar - with the
	// renderer's core no longer running to pure white, the two read apart side by side
	if (Source == 1)
		V = vect(1.0, 0.86, 0.64);
	else
		V = vect(0.90, 0.95, 1.0);
	return V * Gain;
}

// The element's cast over the source's white (35 %): Air pale cool, Fire warm, Earth amber dust, Water
// sea-green, Spirit silver - the threads stay mostly white, the element only colours them.
// Elements: 1 air, 2 fire, 3 earth, 4 water, 5 spirit.
static function vector ElementTint(int Element)
{
	switch (Element)
	{
		case 1: return vect(0.86, 0.93, 1.0);
		case 2: return vect(1.0, 0.66, 0.36);
		case 3: return vect(0.96, 0.80, 0.56);
		case 4: return vect(0.62, 0.95, 0.88);
		case 5: return vect(0.90, 0.92, 1.0);
	}
	return vect(1, 1, 1);
}

static function vector ThreadTint(byte Source, int Element, optional float Gain, optional float Cast)
{
	local vector S, E;

	if (Cast <= 0)
		Cast = 0.35;
	S = SourceTint(Source, Gain);
	E = ElementTint(Element);
	S.X *= 1.0 + (E.X - 1.0) * Cast;
	S.Y *= 1.0 + (E.Y - 1.0) * Cast;
	S.Z *= 1.0 + (E.Z - 1.0) * Cast;
	return S;
}

// The local player's own effect seen from inside (first person): the owner hides or dims it.
static function bool FirstPersonOwner(Actor A)
{
	local PlayerPawn P;

	P = PlayerPawn(A);
	return P != None && Viewport(P.Player) != None && !P.bBehindView && P.ViewTarget == None;
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	StrandWidth=4.0
	StrandAlpha=0.0
	StrandTint=(X=1.0,Y=1.0,Z=1.0)
	LifeSpan=0.0
}
