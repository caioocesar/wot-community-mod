// Original work for the WheelOfTimeMod project (Milestone 4.7.1).
// A volume of fire in the world, drawn by WoTD3D11Drv (WoTFlames.cpp ray-marches it; it reads the Flame* fields below
// through the engine's reflection every frame; the engine draws nothing). Kind 1 tube: a cone from Location along
// FlameDir, FlameR0 at the origin to FlameR1 at FlameLength, rising by FlameBend x its length (the Fire Stream, a
// fireball's trail, a burning body); kind 2 ball: a churning sphere of radius FlameR0 (a fireball; with FlameShell an
// explosion's rolling shell). FlameHeat drives the colour (cool deep red .. hot yellow), FlameSmoke darkens the cool
// parts, FlameDensity is the opacity, FlameSpeed the outward flow (units/s).
// Client-local and cosmetic like every co-op visual: no flame data crosses the network. Without the renderer support
// (another renderer, WOTFLAMES 0, F7) nothing is spawned and the effects keep their flipbook flames.
class CoopFlame extends Effects;

const FK_TUBE = 1;
const FK_BALL = 2;
const FK_BEAM = 3;		// M4.7.3: a thin beam of white liquid fire (Balefire)

// --- read by the renderer -----------------------------------------------------------------------------
var int FlameKind;
var vector FlameDir;
var float FlameLength, FlameR0, FlameR1, FlameHeat, FlameSmoke, FlameDensity, FlameSpeed, FlameSeed, FlameShell, FlameAge, FlameBend;

// --- driven here -----------------------------------------------------------------------------------------
var float Life, FadeIn, FadeOut, PeakDensity, EndAge;
var bool bEnding;
var byte RendererState;		// client-wide (default): 0 unknown, 1 the renderer draws flames, 2 it does not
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
	R = P.ConsoleCommand("WOTFLAMES");
	if (InStr(R, "flames=1") >= 0 && InStr(R, "look=original") < 0)
		default.RendererState = 1;
	else
		default.RendererState = 2;
	return default.RendererState == 1;
}

// Life <= 0: until FadeAway() (or the owner destroys it).
static function CoopFlame Make(Actor Ctx, int Kind, vector Loc, vector Dir, float Length, float R0, float R1, float Heat, float Density,
	float InLife, optional float InFadeIn, optional float InFadeOut)
{
	local CoopFlame F;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer || !Drawn(Ctx))
		return None;
	F = Ctx.Spawn(class'CoopFlame', Ctx,, Loc);
	if (F == None)
		return None;
	F.FlameKind = Kind;
	F.FlameDir = Normal(Dir);
	F.FlameLength = Length;
	F.FlameR0 = R0;
	F.FlameR1 = R1;
	F.FlameHeat = Heat;
	F.PeakDensity = Density;
	F.FlameSpeed = 300;
	F.FlameSmoke = 0.25;
	F.FlameBend = 0.08;
	F.FlameSeed = FRand() * 50.0;
	F.Life = InLife;
	F.FadeIn = InFadeIn;
	F.FadeOut = 0.25;
	if (InFadeOut > 0)
		F.FadeOut = InFadeOut;
	F.Update(0);
	return F;
}

simulated function FadeAway(optional float Seconds)
{
	if (bEnding)
		return;
	bEnding = true;
	EndAge = FlameAge;
	if (Seconds > 0)
		FadeOut = Seconds;
}

simulated function Tick(float DeltaTime)
{
	Update(DeltaTime);
}

simulated function Update(float DeltaTime)
{
	local float D;

	FlameAge += DeltaTime;
	if (!bEnding && Life > 0 && FlameAge >= Life - FadeOut)
	{
		bEnding = true;
		EndAge = FlameAge;
	}
	D = PeakDensity;
	if (FadeIn > 0)
		D *= FMin(1.0, FlameAge / FadeIn);
	if (bEnding)
	{
		D *= FMax(0.0, 1.0 - (FlameAge - EndAge) / FMax(FadeOut, 0.01));
		if (FlameAge - EndAge >= FadeOut)
		{
			Destroy();
			return;
		}
	}
	FlameDensity = D;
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
	FlameDir=(X=1.0,Y=0.0,Z=0.0)
}
