// Original work for the WheelOfTimeMod project (Milestone 4.7).
// A patch of distorted air in the world, drawn by WoTD3D11Drv (WoTDistort.cpp reads the Distort* fields through the
// engine's reflection; the engine draws nothing). Kinds: 1 pressure (Air - a push outward in a soft shell), 2 heat (a
// rising shimmer over flame), 3 ring (a pressure ring, e.g. an Earth Shockwave racing outward). Strength is in pixels
// at 1080p. Client-local and cosmetic like every co-op visual; without the renderer support nothing is spawned.
class CoopDistort extends Effects;

const DK_PRESSURE = 1;
const DK_HEAT = 2;
const DK_RING = 3;

// --- read by the renderer -----------------------------------------------------------------------------
var float DistortRadius;		// world units
var float DistortStrength;		// pixels at 1080p
var int DistortKind;
var float DistortPhase;

// --- driven here -----------------------------------------------------------------------------------------
var float Age, Life, R0, R1, S0, FadeIn;
var byte RendererState;		// client-wide (default): 0 unknown, 1 the renderer distorts, 2 it does not
var float NextCheck;

static function bool Drawn(Actor Ctx)
{
	local PlayerPawn P;
	local string R;

	if (Ctx.Level.TimeSeconds < default.NextCheck && default.RendererState != 0)
		return default.RendererState == 1;
	default.NextCheck = Ctx.Level.TimeSeconds + 1.0;
	foreach Ctx.AllActors(class'PlayerPawn', P)
		if (Viewport(P.Player) != None)
			break;
	if (P == None)
		return default.RendererState == 1;
	R = P.ConsoleCommand("WOTSTRANDS");
	if (InStr(R, "distort=1") >= 0 && InStr(R, "look=original") < 0)
		default.RendererState = 1;
	else
		default.RendererState = 2;
	return default.RendererState == 1;
}

// Life <= 0: until the owner destroys it. The radius goes from InR0 to InR1 over the life (rings), the strength fades
// out over the last third (or stays for a held one).
static function CoopDistort Make(Actor Ctx, vector Loc, int Kind, float InR0, float InR1, float Strength, float InLife)
{
	local CoopDistort D;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer || !Drawn(Ctx))
		return None;
	D = Ctx.Spawn(class'CoopDistort', Ctx,, Loc);
	if (D == None)
		return None;
	D.DistortKind = Kind;
	D.R0 = InR0;
	D.R1 = InR1;
	D.S0 = Strength;
	D.Life = InLife;
	D.FadeIn = 0.06;
	D.DistortPhase = FRand() * 10.0;
	D.Update(0);
	return D;
}

simulated function Tick(float DeltaTime)
{
	Update(DeltaTime);
}

simulated function Update(float DeltaTime)
{
	local float P, K;

	Age += DeltaTime;
	if (Life > 0 && Age >= Life)
	{
		Destroy();
		return;
	}
	P = 0;
	if (Life > 0)
		P = Age / Life;
	DistortRadius = R0 + (R1 - R0) * (1.0 - (1.0 - P) * (1.0 - P));
	K = FMin(1.0, Age / FMax(FadeIn, 0.01));
	if (Life > 0 && P > 0.66)
		K *= (1.0 - P) / 0.34;
	DistortStrength = S0 * K;
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	LifeSpan=0.0
}
