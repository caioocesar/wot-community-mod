// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment C).
// Server-side game type that hands each player a replicated CProbe and logs the session.
class CGame extends giMPArena;

var int SessionTicks;
var int ExitAfter;		// seconds; URL option ?ExitAfter=N (0 = never)
var int Logins;
var int ClientLen;		// client session length in 2 s reports; URL option ?ClientLen=N (0 = probe default)

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	ExitAfter = GetIntOption(Options, "ExitAfter", 0);
	ClientLen = GetIntOption(Options, "ClientLen", 0);
	Log("WOTMOD-C: InitGame netmode=" $ Level.NetMode $ " maxplayers=" $ MaxPlayers $ " exitafter=" $ ExitAfter);
}

function PostBeginPlay()
{
	Super.PostBeginPlay();
	SetTimer(1.0, true);
}

event PostLogin(PlayerPawn NewPlayer)
{
	local CProbe Probe;

	Super.PostLogin(NewPlayer);
	Logins++;
	Probe = Spawn(class'CProbe', NewPlayer);
	Log("WOTMOD-C: PostLogin #" $ Logins $ " " $ NewPlayer.PlayerReplicationInfo.PlayerName
		$ " class=" $ NewPlayer.Class $ " probe=" $ string(Probe));
}

function Timer()
{
	local CProbe Probe;
	local Pawn P;
	local int Humans;
	local string Roster;

	Super.Timer();
	SessionTicks++;
	foreach AllActors(class'CProbe', Probe)
	{
		Probe.ServerCounter = SessionTicks;
		Probe.ServerNote = "tick" $ SessionTicks;
		if (ClientLen > 0)
			Probe.ServerNote = Probe.ServerNote $ " len=" $ ClientLen;
	}
	if (SessionTicks % 5 == 0)
	{
		for (P = Level.PawnList; P != None; P = P.NextPawn)
			if (PlayerPawn(P) != None)
			{
				Humans++;
				Roster = Roster $ " " $ P.PlayerReplicationInfo.PlayerName $ ":" $ P.Class $ ":hp" $ P.Health;
			}
		Log("WOTMOD-C: server tick " $ SessionTicks $ " humans=" $ Humans $ " roster=" $ Roster);
	}
	if (SessionTicks == 15)
		BroadcastMessage("WOTMOD-C: server broadcast at tick 15");
	if (ExitAfter > 0 && SessionTicks >= ExitAfter)
	{
		Log("WOTMOD-C: server exiting after " $ SessionTicks $ "s");
		ExitSession();
	}
}

// A dedicated server (UCC) honours "exit" from any actor; in WoT.exe (listen server) it
// must go through the local player's console.
function ExitSession()
{
	local PlayerPawn P;

	foreach AllActors(class'PlayerPawn', P)
		if (P.Player != None && InStr(string(P.Player), "Viewport") >= 0)	// local, not a NetConnection
		{
			P.ConsoleCommand("exit");
			return;
		}
	ConsoleCommand("exit");
}
