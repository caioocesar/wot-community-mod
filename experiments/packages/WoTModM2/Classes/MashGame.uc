// Original work for the WheelOfTimeMod project (Milestone 2: renderer check + Shadar Logoth atmosphere).
// Tries to wake Mashadar in Arena_05 from the fixed first view: spawns WoT's own Mashadar arena
// classes (by name) ahead of the camera, counts Mashadar actors every second and photographs the
// view at fixed ticks. Use with ?FixedView=1?CastAt=100.
// URL: ?MashMode=0 spawner+focus pawn, 1 focus pawn only, 2 spawner only,
//      3 (default) give the Guardian angreal and cast it like a player
class MashGame extends FGame;

var int MashMode;
var vector Eye, Fwd;

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	MashMode = GetIntOption(Options, "MashMode", 3);
}

function Actor SpawnByName(string ClassName, vector Loc)
{
	local class<Actor> C;
	local Actor A;

	C = class<Actor>(DynamicLoadObject(ClassName, class'Class'));
	if (C != None)
		A = Spawn(C,,, Loc);
	Log("WOTMOD-M: spawn " $ ClassName $ " -> " $ A);
	return A;
}

function CastGuardian()
{
	local Inventory Inv;

	GivePawnAngreal(Caster, "Angreal.AngrealInvGuardian", 1);
	for (Inv = Caster.Inventory; Inv != None; Inv = Inv.Inventory)
		if (Inv.IsA('AngrealInvGuardian'))
		{
			Log("WOTMOD-M: casting " $ Inv);
			AngrealInventory(Inv).Cast();
			AngrealInventory(Inv).UnCast();
			return;
		}
	Log("WOTMOD-M: no Guardian angreal in inventory");
}

function CountMashadar()
{
	local Actor A;
	local int Seg, Tip, Other;
	local float Nearest;

	Nearest = 100000;
	foreach AllActors(class'Actor', A)
		if (InStr(Caps(string(A.Class.Name)), "MASHADAR") >= 0)
		{
			if (A.IsA('MashadarSegment'))
				Seg++;
			else if (A.IsA('MashadarTip'))
				Tip++;
			else
				Other++;
			if (!A.IsA('MashadarPathNode') && !A.IsA('MashadarManager') && VSize(A.Location - Eye) < Nearest)
				Nearest = VSize(A.Location - Eye);
		}
	Log("WOTMOD-M: t=" $ SessionTicks $ " segments=" $ Seg $ " tips=" $ Tip $ " other=" $ Other $ " nearest=" $ int(Nearest));
}

function Timer()
{
	local rotator R;

	Super.Timer();
	if (Caster == None)
		return;
	if (SessionTicks == 4)
	{
		Eye = Caster.Location + vect(0,0,1) * Caster.EyeHeight;
		R = Caster.ViewRotation;
		R.Pitch = 0;
		Fwd = vector(R);
		if (MashMode == 3)
			CastGuardian();
		else
		{
			if (MashMode != 2)
				SpawnByName("WOTPawns.MashadarFocusPawnArena", Eye + Fwd * 400);
			if (MashMode != 1)
				SpawnByName("WOTPawns.MashadarArenaSpawner", Eye + Fwd * 300);
		}
	}
	if (SessionTicks >= 4)
		CountMashadar();
	if (SessionTicks == 7 || SessionTicks == 11 || SessionTicks == 15 || SessionTicks == 19)
	{
		Log("WOTMOD-M: screenshot t=" $ SessionTicks);
		Caster.ConsoleCommand("shot");
	}
}
