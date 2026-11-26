// Original work for the WheelOfTimeMod project (Milestone 4.8).
// "Purification" (an objective wave, CoopWaveDirector): a taint of the dead city - a column of black, slow-burning smoke
// over a sickly glow on the ground (procedural flame volumes at low heat and heavy smoke) - that the defenders cleanse by
// holding the Source beside it (the director counts channelers within reach; a circle cleanses faster but is never
// needed). Gameplay adaptation inspired by Shadar Logoth's lingering evil; not an event of the books. Progress is the
// server's (Progress / Cleansing replicated); clients see the smoke thin as it is cleansed, threads of the Source drawn
// into it while someone channels, and it burn away in white when done.
class CoopTaint extends Effects;

var float Progress;			// 0..1 (replicated)
var byte Cleansing;			// channelers cleansing it now (replicated)
var bool bCleansed;
// client
var bool bVisuals;
var CoopFlame Smoke, Core;
var CoopStrandFx Draw;
var CoopLight Lit;
var float T;

replication
{
	reliable if (Role == ROLE_Authority)
		Progress, Cleansing, bCleansed;
}

function Cleanse()
{
	bCleansed = true;
	Progress = 1.0;
	class'CoopFxEvent'.static.Send(self, 17, 2, Location, vect(1,0,0) * 160);	// a ward's light where it was
}

simulated function MakeVisuals()
{
	bVisuals = true;
	Smoke = class'CoopFlame'.static.Make(self, 1, Location - vect(0,0,30), vect(0,0,1), 220, 46, 70, 0.25, 0.9, 0, 0.6, 1.0);
	Core = class'CoopFlame'.static.Make(self, 2, Location - vect(0,0,20), vect(0,0,1), 0, 34, 34, 0.35, 0.8, 0, 0.6, 1.0);
	Lit = class'CoopLight'.static.Make(self, Location, 0.55, 0.12, 0.22, 1.2, 420, 80, 0.2, false);
	if (Lit != None)
		Lit.Flicker(0.25, 3.0);
}

simulated function Tick(float DeltaTime)
{
	local float K;

	if (Level.NetMode == NM_DedicatedServer)
		return;
	if (!bVisuals)
		MakeVisuals();
	T += DeltaTime;
	K = 1.0 - Progress;
	if (Smoke != None && !Smoke.bDeleteMe)
	{
		Smoke.FlameHeat = 0.22 * K + 0.02;
		Smoke.FlameSmoke = 1.0;
		Smoke.PeakDensity = 0.35 + 0.65 * K;
		Smoke.FlameSpeed = 60;
		Smoke.FlameBend = 0.0;
		if (bCleansed)
			Smoke.FadeAway(1.2);
	}
	if (Core != None && !Core.bDeleteMe)
	{
		Core.FlameHeat = 0.3 * K + 0.9 * (1.0 - K) * float(Cleansing > 0);	// cleansing: it burns white-hot from inside
		Core.FlameSmoke = 0.8 * K;
		Core.PeakDensity = 0.4 + 0.5 * K;
		if (bCleansed)
			Core.FadeAway(0.8);
	}
	if (Cleansing > 0 && !bCleansed && Draw == None)
		Draw = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 0, 2, 4), Location + vect(0,0,10), rot(0,0,0), 1.6,
			class'CoopStrandFx'.static.SourceTint(2, 1.2), 0.8, 0, 1.0, 0.2, 0.3);
	if (Draw != None && !Draw.bDeleteMe)
	{
		if (Draw.StrandTime > 0.8)
			Draw.StrandTime = 0.25;		// the drawing-in part of the pattern, again and again while someone channels
		if (Cleansing == 0 || bCleansed)
		{
			Draw.FadeAway(0.3);
			Draw = None;
		}
	}
	if (Lit != None)
	{
		Lit.PeakIntensity = 1.2 * K;
	}
}

simulated function Destroyed()
{
	if (Smoke != None)
		Smoke.FadeAway(0.5);
	if (Core != None)
		Core.FadeAway(0.5);
	if (Draw != None)
		Draw.FadeAway(0.3);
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
	LifeSpan=0.0
}
