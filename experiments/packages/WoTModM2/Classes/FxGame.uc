// Original work for the WheelOfTimeMod project (Milestone 2, Track A: renderer correctness).
// Effects scene for renderer comparison: from the fixed first view, spawns WoT's own particle
// and decal classes (loaded by name, so nothing is copied) at fixed offsets in front of the
// camera, photographs the scene at fixed times, then tests the screen flash (ClientFlash). Use with ?FixedView=1?CastAt=100 (no weave duel).
class FxGame extends FGame;

var vector Eye, Fwd, Right;
var float ShotTimes[8];
var int NumShotTimes, ShotsTaken;

function Actor SpawnFx(string ClassName, vector Loc, rotator Rot)
{
	local class<Actor> C;
	local Actor A;

	C = class<Actor>(DynamicLoadObject(ClassName, class'Class'));
	if (C == None)
	{
		Log("WOTMOD-X: no class " $ ClassName);
		return None;
	}
	A = Spawn(C,,, Loc, Rot);
	Log("WOTMOD-X: spawned " $ ClassName $ " -> " $ A);
	return A;
}

// Decal on the first surface along Dir from the eye.
function DecalAt(string ClassName, vector Dir)
{
	local vector HitLoc, HitNorm;

	if (Trace(HitLoc, HitNorm, Eye + Dir * 3000, Eye, false) == None)
	{
		Log("WOTMOD-X: no surface for " $ ClassName);
		return;
	}
	SpawnFx(ClassName, HitLoc + HitNorm * 2, rotator(HitNorm));
}

function QueueShot(float Delay)
{
	if (NumShotTimes < 8)
		ShotTimes[NumShotTimes++] = Level.TimeSeconds + Delay;
}

function Timer()
{
	local rotator R;
	local vector P;

	Super.Timer();
	if (Caster == None)
		return;
	if (SessionTicks == 4)
	{
		Caster.SetPhysics(PHYS_None);
		Eye = Caster.Location + vect(0,0,1) * Caster.EyeHeight;
		R = Caster.ViewRotation;
		R.Pitch = 0;
		Caster.ViewRotation = R;
		Fwd = vector(R);
		R.Yaw += 16384;
		Right = vector(R);
		Log("WOTMOD-X: eye=" $ Eye $ " fwd=" $ Fwd);
	}
	if (SessionTicks == 5)
	{
		// Decals on the floor ahead (down-forward) and on surfaces left/right.
		DecalAt("ParticleSystems.BloodDecalRed", Normal(Fwd * 2 - vect(0,0,1)));
		DecalAt("ParticleSystems.BurnDecal", Normal(Fwd * 3 + Right - vect(0,0,1)));
		DecalAt("ParticleSystems.ScorchMark", Normal(Fwd * 3 - Right - vect(0,0,1)));
		DecalAt("ParticleSystems.CrackDecal", Normal(Fwd * 4 - vect(0,0,1)));
	}
	if (SessionTicks == 6)
	{
		P = Eye + Fwd * 320;
		SpawnFx("ParticleSystems.Flame01", P + Right * 120 - vect(0,0,30), rot(0,0,0));
		SpawnFx("ParticleSystems.Smoke01", P + Right * 60, rot(0,0,0));
		SpawnFx("ParticleSystems.AppearSprayer", P, rot(0,0,0));
		SpawnFx("ParticleSystems.WaterSplash", P - Right * 60, rot(0,0,0));
		SpawnFx("ParticleSystems.LampFlame01", P + Right * 160 + vect(0,0,40), rot(0,0,0));
		QueueShot(0.5);
	}
	if (SessionTicks == 8)
	{
		P = Eye + Fwd * 320;
		SpawnFx("ParticleSystems.BloodSprayRed", P - Right * 40 + vect(0,0,20), rotator(-Fwd));
		SpawnFx("ParticleSystems.BloodBurstRed", P - Right * 100 + vect(0,0,20), rotator(-Fwd));
		SpawnFx("ParticleSystems.Firework01", P + vect(0,0,120), rot(0,0,0));
		QueueShot(0.15);
		QueueShot(0.6);
	}
	if (SessionTicks == 10)
		QueueShot(0.0);
	if (SessionTicks == 11)
	{
		Caster.ClientFlash(0.5, vect(300,100,0));
		Log("WOTMOD-X: flash scale=0.5 fog=(300,100,0)");
		QueueShot(0.0);
	}
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	if (ShotsTaken < NumShotTimes && Level.TimeSeconds >= ShotTimes[ShotsTaken])
	{
		ShotsTaken++;
		Log("WOTMOD-X: screenshot " $ ShotsTaken);
		Caster.ConsoleCommand("shot");
	}
}
