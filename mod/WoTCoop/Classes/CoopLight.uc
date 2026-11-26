// Original work for the WheelOfTimeMod project (Milestone 4.2, dynamic spell lighting).
// A light cast by a weave, simulated on each client (never replicated, never on a dedicated server).
// With WoTD3D11Drv the renderer lights it per pixel on walls, floors, characters and normal-mapped
// materials (LitR/G/B, LitIntensity, LitRadius, LitSourceRadius, LitSpecular, bLitShadows are read
// through the engine's reflection; see docs/research/DYNAMIC_SPELL_LIGHTING.md). With any other
// renderer, or in the original look (F7), the renderer reports that it does not handle these lights
// and the same values drive an ordinary engine dynamic light instead (coarser, lightmap resolution).
//
// Uses: Make() for a light that the owner effect moves and fades (SetLit, Follow), Flash() for a
// short burst that fades out and destroys itself.
class CoopLight extends Effects;

var float LitR, LitG, LitB;	// linear colour (brightest channel ~1)
var float LitIntensity;		// peak, in lightmap units at the light (falls off with distance)
var float LitRadius;		// world units; nothing beyond it is lit
var float LitSourceRadius;	// size of the glowing body: the falloff is inverse-square beyond it
var float LitSpecular;		// highlight strength on surfaces facing the light
var bool bLitShadows;		// shadow-casting (the renderer keeps maps for at most two lights)
// motion and life
var Actor FollowActor;
var vector FollowOffset;
var float PeakIntensity, FlashAge, FlashLife, FlashAttack, FlickerAmp, FlickerRate, T;
var bool bFlash;
var bool bNoFallback;		// the owner keeps its own engine light for other renderers / the original look
// renderer handshake (client-wide): 0 unknown, 1 the renderer lights CoopLights, 2 engine lights
var byte RenderMode;
var float NextModeCheck;

static function CoopLight Make(Actor Ctx, vector Loc, float R, float G, float B, float Intensity, float Radius,
	optional float SourceRadius, optional float Spec, optional bool bShadows)
{
	local CoopLight L;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer)
		return None;
	L = Ctx.Spawn(class'CoopLight', Ctx,, Loc);
	if (L == None)
		return None;
	L.LitR = R;
	L.LitG = G;
	L.LitB = B;
	L.PeakIntensity = Intensity;
	L.LitIntensity = Intensity;
	L.LitRadius = Radius;
	if (SourceRadius <= 0)
		SourceRadius = Radius * 0.12;
	L.LitSourceRadius = SourceRadius;
	L.LitSpecular = Spec;
	L.bLitShadows = bShadows;
	L.ApplyMode();
	return L;
}

// A burst of light (impacts, activations): rises in Attack seconds, fades out over Life, then the
// light destroys itself.
static function CoopLight Flash(Actor Ctx, vector Loc, float R, float G, float B, float Intensity, float Radius,
	float Life, optional float Attack, optional float SourceRadius)
{
	local CoopLight L;

	L = Make(Ctx, Loc, R, G, B, Intensity, Radius, SourceRadius, 0.3);
	if (L == None)
		return None;
	L.bFlash = true;
	L.FlashLife = FMax(Life, 0.05);
	L.FlashAttack = FClamp(Attack, 0.0, Life * 0.5);
	L.LitIntensity = 0;
	if (L.FlashAttack <= 0)
		L.LitIntensity = Intensity;
	L.ApplyMode();
	return L;
}

simulated function SetLit(float Intensity)
{
	PeakIntensity = Intensity;
	LitIntensity = Intensity;
	ApplyMode();
}

simulated function Follow(Actor A, vector Offset)
{
	FollowActor = A;
	FollowOffset = Offset;
}

simulated function Flicker(float Amp, float Rate)
{
	FlickerAmp = Amp;
	FlickerRate = Rate;
}

// Client-wide renderer handshake: every WOTLOOK reply of WoTD3D11Drv ends with "spell=1" while it
// lights CoopLights itself (off in the original look or with SpellLights=False).
static function byte CheckRenderer(Actor Ctx)
{
	local PlayerPawn P;
	local string R;

	if (Ctx.Level.TimeSeconds < default.NextModeCheck && default.RenderMode != 0)
		return default.RenderMode;
	default.NextModeCheck = Ctx.Level.TimeSeconds + 1.0;
	foreach Ctx.AllActors(class'PlayerPawn', P)
		if (Viewport(P.Player) != None)
			break;
	if (P == None)
		return default.RenderMode;
	R = P.ConsoleCommand("WOTLOOK");
	if (InStr(R, "spell=1") >= 0)
		default.RenderMode = 1;
	else
		default.RenderMode = 2;
	return default.RenderMode;
}

// True while the renderer lights CoopLights per pixel (owners then switch their engine lights off).
static function bool PerPixel(Actor Ctx)
{
	return CheckRenderer(Ctx) == 1;
}

// A light that mirrors an effect which keeps its own engine light for the fallback.
static function CoopLight Mirror(Actor Ctx, Actor FollowA, vector Offset, float R, float G, float B, float Radius, float SourceRadius,
	optional float Spec)
{
	local CoopLight L;

	L = Make(Ctx, FollowA.Location + Offset, R, G, B, 0.0, Radius, SourceRadius, Spec);
	if (L == None)
		return None;
	L.bNoFallback = true;
	L.Follow(FollowA, Offset);
	L.ApplyMode();
	return L;
}

// Engine fallback values (hue/saturation/brightness/radius) from the linear colour.
simulated function ApplyMode()
{
	local float Mx, Mn, H, Br;

	if (default.RenderMode == 1 || bNoFallback)
	{
		LightType = LT_None;
		return;
	}
	Mx = FMax(LitR, FMax(LitG, LitB));
	Mn = FMin(LitR, FMin(LitG, LitB));
	if (Mx <= 0 || LitIntensity <= 0.001)
	{
		LightType = LT_None;
		return;
	}
	if (Mx == Mn)
		H = 0;
	else if (Mx == LitR)
		H = (LitG - LitB) / (Mx - Mn);
	else if (Mx == LitG)
		H = 2.0 + (LitB - LitR) / (Mx - Mn);
	else
		H = 4.0 + (LitR - LitG) / (Mx - Mn);
	if (H < 0)
		H += 6.0;
	LightType = LT_Steady;
	LightEffect = LE_None;
	LightHue = int(H / 6.0 * 255.0) & 255;
	LightSaturation = Clamp(int(255.0 * Mn / Mx), 0, 255);	// UE1: 255 = white, 0 = fully saturated
	Br = LitIntensity * Mx * 70.0;
	LightBrightness = Clamp(int(Br), 0, 255);
	LightRadius = Clamp(int(LitRadius / 25.0) - 1, 1, 255);
}

simulated function Tick(float DeltaTime)
{
	local float K;
	local byte Mode;

	T += DeltaTime;
	Mode = CheckRenderer(self);
	if (FollowActor != None)
	{
		if (FollowActor.bDeleteMe)
		{
			Destroy();
			return;
		}
		SetLocation(FollowActor.Location + FollowOffset);
	}
	if (bFlash)
	{
		FlashAge += DeltaTime;
		if (FlashAge >= FlashLife)
		{
			Destroy();
			return;
		}
		if (FlashAge < FlashAttack)
			K = FlashAge / FlashAttack;
		else
			K = 1.0 - (FlashAge - FlashAttack) / FMax(FlashLife - FlashAttack, 0.01);
		LitIntensity = PeakIntensity * K * K;
	}
	else if (FlickerAmp > 0)
		LitIntensity = PeakIntensity * (1.0 - FlickerAmp * (0.5 + 0.5 * Sin(T * FlickerRate) * Sin(T * FlickerRate * 0.37 + 1.3)));
	if (Mode != 1 || LightType != LT_None)
		ApplyMode();
}

defaultproperties
{
	DrawType=DT_None
	bHidden=True
	RemoteRole=ROLE_None
	Physics=PHYS_None
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	LightType=LT_None
	LightEffect=LE_None
	LitR=1.0
	LitG=1.0
	LitB=1.0
	LitIntensity=1.0
	LitRadius=600.0
	LitSourceRadius=60.0
}
