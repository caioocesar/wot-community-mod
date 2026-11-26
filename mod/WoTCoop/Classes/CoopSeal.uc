// Original work for the WheelOfTimeMod project (Milestone 4.8).
// "Defend the Seal" (a Siege wave's objective, CoopWaveDirector): one of the seals on the Dark One's prison, set down on its
// altar among the defenders - the game's own Seal and SealAltar meshes worn by this stand-in (their classes are the game's;
// nothing is copied). Shadowspawn beside it wear it down (the director counts them every second); a Spirit Ward over it
// halves that. Health is the server's; clients see it through CoopState.ObjProgress and the seal's own pulse: woven
// threads of Spirit round it (organic ground ring), a cold light that dims and flickers as it weakens, cracks of dust
// and a burst when it breaks. It does not block or collide; it is not a target of the AI.
class CoopSeal extends Effects;

var float Health, MaxHealth;
var byte HealthPct;			// replicated: drives the client look
var bool bBroken;
// client
var bool bVisuals;
var CoopProp SealProp;
var CoopStrandFx Ring;
var CoopLight Lit;
var float T, LastPct;

replication
{
	reliable if (Role == ROLE_Authority)
		HealthPct, bBroken;
}

function Init(float InHealth)
{
	MaxHealth = InHealth;
	Health = InHealth;
	HealthPct = 100;
}

function Strike(float Dps)
{
	if (bBroken)
		return;
	Health = FMax(0, Health - Dps);
	HealthPct = Clamp(int(100 * Health / FMax(MaxHealth, 1) + 0.5), 0, 100);
}

// a Spirit Ward standing over the seal halves the harm
function float WardFactor()
{
	local CoopWard W;

	foreach RadiusActors(class'CoopWard', W, 260)
		return 0.5;
	return 1.0;
}

function Break()
{
	bBroken = true;
	HealthPct = 0;
	class'CoopFxEvent'.static.Send(self, 6, 2, Location, vect(1,0,0) * 220);	// the ground heaves where it breaks
}

simulated function MakeVisuals()
{
	local class<Actor> K;
	local Mesh M;

	bVisuals = true;
	K = class<Actor>(DynamicLoadObject("WOT.SealAltar", class'Class'));
	if (K != None && K.default.Mesh != None)
	{
		SealProp = class'CoopProp'.static.Wear(self, K, Location - vect(0,0,24), rot(0,0,0), 1.0);
	}
	K = class<Actor>(DynamicLoadObject("WOT.Seal", class'Class'));
	if (K != None && K.default.Mesh != None)
	{
		M = K.default.Mesh;
		Mesh = M;
		DrawType = DT_Mesh;
		Skin = K.default.Skin;
		DrawScale = K.default.DrawScale * 1.4;
	}
	Ring = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 10, 2, 13), Location - vect(0,0,26), rot(0,0,0), 0.55,
		class'CoopStrandFx'.static.ThreadTint(2, 5, 1.2, 0.5), 0.8, 0);
	Lit = class'CoopLight'.static.Make(self, Location + vect(0,0,30), 0.78, 0.86, 1.0, 1.6, 380, 80, 0.4, false);
}

simulated function Tick(float DeltaTime)
{
	local float K;
	local CoopFx F;

	if (Level.NetMode == NM_DedicatedServer)
		return;
	if (!bVisuals)
		MakeVisuals();
	T += DeltaTime;
	K = HealthPct / 100.0;
	if (bBroken)
		K = 0;
	SetRotation(rot(0,1,0) * int(T * 3000));
	if (Ring != None && !Ring.bDeleteMe)
		Ring.PeakAlpha = 0.25 + 0.6 * K;
	if (Lit != None)
		Lit.PeakIntensity = (0.4 + 1.4 * K) * (1.0 - 0.35 * (1.0 - K) * FRand());		// weakening: it flickers
	if (HealthPct < LastPct - 9)
	{
		LastPct = HealthPct;
		F = Spawn(class'CoopFx',,, Location);
		if (F != None)
			F.Setup(7, 2, vect(0,0,0), 1.0);		// dust of a crack
	}
	if (LastPct == 0 && HealthPct > 0)
		LastPct = HealthPct;
}

simulated function Destroyed()
{
	if (SealProp != None)
		SealProp.Destroy();
	if (Ring != None)
		Ring.FadeAway(0.5);
	if (Lit != None)
		Lit.Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=True
	bNetTemporary=False
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	LastPct=100
	LifeSpan=0.0
}
