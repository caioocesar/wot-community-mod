// Original work for the WheelOfTimeMod project (Milestone 2).
// Observer mutator for the maps' own game types: once per second counts Mashadar actors, takes a
// screenshot every 5 s from the first player's view and exits after 40 s.
// URL: ?Mutator=WoTModM2.ShotMutator
class ShotMutator extends Mutator;

var int Ticks;

function PostBeginPlay()
{
	Super.PostBeginPlay();
	SetTimer(1.0, true);
	Log("WOTMOD-SM: observer active, game=" $ Level.Game.Class);
}

function Timer()
{
	local Actor A;
	local PlayerPawn P;
	local int Seg, Tip, Other;

	Ticks++;
	foreach AllActors(class'Actor', A)
		if (InStr(Caps(string(A.Class.Name)), "MASHADAR") >= 0)
		{
			if (A.IsA('MashadarSegment'))
				Seg++;
			else if (A.IsA('MashadarTip'))
				Tip++;
			else
				Other++;
		}
	Log("WOTMOD-SM: t=" $ Ticks $ " mashadar segments=" $ Seg $ " tips=" $ Tip $ " other=" $ Other);
	foreach AllActors(class'PlayerPawn', P)
		break;
	if (P != None && Ticks % 5 == 0)
		P.ConsoleCommand("shot");
	if (P != None && Ticks >= 40)
		P.ConsoleCommand("exit");
}
