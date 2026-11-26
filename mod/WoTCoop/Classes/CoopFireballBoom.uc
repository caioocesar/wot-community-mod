// Original work for the WheelOfTimeMod project (Milestone 4.7.1).
// The Fireball's explosion as fire volumes (CoopFlame, WoTD3D11Drv): a ball of flame that swells to the blast radius in
// a third of a second, hollows into a rolling shell and rises while it cools into smoke, and a low fire left burning on
// the ground for a moment. Client-local and cosmetic (spawned by CoopFx FX_FIREBALL_BOOM); the damage is the server's.
class CoopFireballBoom extends Effects;

var CoopFlame Ball, Ground;
var float Age, Radius;
var vector Origin;

static function CoopFireballBoom Make(Actor Ctx, vector Loc, float R)
{
	local CoopFireballBoom B;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer || !class'CoopFlame'.static.Drawn(Ctx))
		return None;
	B = Ctx.Spawn(class'CoopFireballBoom',,, Loc);
	if (B == None)
		return None;
	B.Radius = R;
	B.Origin = Loc;
	B.Ball = class'CoopFlame'.static.Make(B, 2, Loc, vect(0,0,1), 0, R * 0.3, R * 0.3, 1.25, 1.5, 1.35, 0.0, 0.6);
	B.Ground = class'CoopFlame'.static.Make(B, 1, Loc - vect(0,0,30), vect(0,0,1), R * 0.55, R * 0.45, R * 0.15, 0.85, 0.7, 1.7, 0.2, 0.7);
	B.Tick(0);
	return B;
}

simulated function Tick(float DeltaTime)
{
	local float P, G;

	Age += DeltaTime;
	if (Age > 2.0)
	{
		Destroy();
		return;
	}
	if (Ball != None && !Ball.bDeleteMe)
	{
		G = FMin(1.0, Age / 0.32);
		G = 1.0 - (1.0 - G) * (1.0 - G);
		P = FMin(1.0, Age / 1.3);
		Ball.FlameR0 = Radius * (0.3 + 0.75 * G + 0.15 * P);
		Ball.SetLocation(Origin + vect(0,0,1) * (Radius * 0.55 * P * P));
		Ball.FlameHeat = 1.25 - 0.95 * P;		// white-yellow heart at the burst, deep red as it rolls away
		Ball.FlameSmoke = 0.15 + 0.75 * P;
		Ball.FlameShell = 0.55 * FMin(1.0, Age / 0.6);
	}
	if (Ground != None && !Ground.bDeleteMe)
	{
		Ground.FlameHeat = 0.85 - 0.4 * FMin(1.0, Age / 1.7);
		Ground.FlameSmoke = 0.3 + 0.4 * FMin(1.0, Age / 1.7);
	}
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	bCollideActors=False
	bCollideWorld=False
	LifeSpan=3.0
}
