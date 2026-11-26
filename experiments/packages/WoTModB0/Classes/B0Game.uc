// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment B0).
// Minimal game type proving that our own UnrealScript package compiles, loads and runs.
class B0Game extends giMPArena;

var int ProbeTicks;

function PostBeginPlay()
{
	Super.PostBeginPlay();
	Log("WOTMOD-B0: B0Game.PostBeginPlay executed; map=" $ Level.Title $ " netmode=" $ Level.NetMode);
	SetTimer(1.0, true);
}

function Timer()
{
	local PlayerPawn P;

	Super.Timer();
	ProbeTicks++;
	Log("WOTMOD-B0: tick " $ ProbeTicks);
	foreach AllActors(class'PlayerPawn', P)
	{
		if (ProbeTicks == 3)
			P.ClientMessage("WOTMOD-B0: custom UnrealScript is running");
		if (ProbeTicks == 5)
		{
			Log("WOTMOD-B0: requesting screenshot from " $ string(P));
			P.ConsoleCommand("shot");
		}
		if (ProbeTicks == 7)
		{
			Log("WOTMOD-B0: requesting exit");
			P.ConsoleCommand("exit");
		}
	}
}
