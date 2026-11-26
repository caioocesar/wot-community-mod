// Original work for the WheelOfTimeMod project (Milestone 4.7.1).
// A Shadowspawn caught by fire burns a moment: a tapered flame volume (CoopFlame) licking up its body, following it,
// with a warm flickering light. Client-local and cosmetic: spawned from the replicated fire hits (CoopFx FX_FIRE_HIT /
// FX_BURN); a body hit again while burning keeps burning instead of gaining a second flame. Without the renderer's
// flame volumes Ignite() returns false and the caller keeps its flipbook flames.
class CoopBurn extends Effects;

var Pawn Victim;
var CoopFlame Flame;
var CoopLight Lit;
var float Age, Life;

static function bool Ignite(Actor Ctx, vector Loc, float Scale)
{
	local Pawn P, Best;
	local CoopBurn B;
	local float D, BestD;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer || !class'CoopFlame'.static.Drawn(Ctx))
		return false;
	BestD = 110;
	foreach Ctx.RadiusActors(class'Pawn', P, 110, Loc)
		if (PlayerPawn(P) == None && P.Health > 0)
		{
			D = VSize(P.Location - Loc);
			if (D < BestD)
			{
				BestD = D;
				Best = P;
			}
		}
	if (Best == None)
		return false;
	foreach Ctx.AllActors(class'CoopBurn', B)
		if (B.Victim == Best && !B.bDeleteMe)
		{
			B.Life = FMax(B.Life, B.Age + 1.1 * FMax(Scale, 0.5));	// still burning: it burns on
			return true;
		}
	B = Ctx.Spawn(class'CoopBurn',,, Best.Location);
	if (B == None)
		return false;
	B.Victim = Best;
	B.Life = 1.1 * FMax(Scale, 0.5);
	return true;
}

simulated function Tick(float DeltaTime)
{
	local vector Feet;
	local float H, R, K;

	Age += DeltaTime;
	if (Victim == None || Victim.bDeleteMe || Age >= Life + 0.5)
	{
		Destroy();
		return;
	}
	H = Victim.CollisionHeight;
	R = Victim.CollisionRadius;
	Feet = Victim.Location - vect(0,0,1) * H * 0.85;
	SetLocation(Feet);
	K = 1.0;
	if (Age >= Life)
		K = FMax(0, 1.0 - (Age - Life) / 0.5);
	if (Victim.Health <= 0)
		K *= 0.7;
	if (Flame == None)
	{
		Flame = class'CoopFlame'.static.Make(self, 1, Feet, vect(0,0,1), H * 1.9, R * 0.75, R * 0.3, 0.9, 0.85, 0, 0.15, 0.4);
		Lit = class'CoopLight'.static.Make(self, Victim.Location, 1.0, 0.5, 0.16, 0.0, 300, 60, 0.3, false);
		if (Lit != None)
			Lit.Flicker(0.3, 27.0);
	}
	if (Flame != None && !Flame.bDeleteMe)
	{
		Flame.SetLocation(Feet);
		Flame.FlameDir = Normal(vect(0,0,1) - Victim.Velocity * 0.0012);	// the flames trail as it runs
		Flame.FlameLength = H * (1.5 + 0.4 * K);
		Flame.FlameHeat = 0.65 + 0.3 * K;
		Flame.FlameSmoke = 0.35 + 0.3 * (1.0 - K);
		Flame.PeakDensity = 0.85 * K;
		Flame.FlameSpeed = 140;
		Flame.FlameBend = 0;
	}
	if (Lit != None)
	{
		Lit.SetLocation(Victim.Location);
		Lit.PeakIntensity = 1.6 * K;
	}
}

simulated function Destroyed()
{
	if (Flame != None)
		Flame.FadeAway(0.3);
	if (Lit != None)
		Lit.Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	bCollideActors=False
	bCollideWorld=False
	LifeSpan=8.0
}
