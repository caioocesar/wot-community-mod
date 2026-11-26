// Original work for the WheelOfTimeMod project (Milestone 0.5, experiments C and D).
// Replicated per-player probe: server -> client variables, client -> server functions,
// client-side view of replicated pawns (players and NPCs), client frame rate, screenshot, exit.
class CProbe extends Info;

var int ServerCounter;
var string ServerNote;
var int PingsReceived;
var string LastRequest;		// server side: last request received from the owning client

var float ClientClock, NextReport, FrameClock;
var int ClientReports, Frames;
var bool bShotTaken, bExitSent;

replication
{
	reliable if (Role == ROLE_Authority)
		ServerCounter, ServerNote;
	reliable if (Role < ROLE_Authority)
		ServerPing, ServerRequest;
}

function ServerPing(int N, string Seen)
{
	PingsReceived++;
	Log("WOTMOD-C: server got ping " $ N $ " from " $ PlayerPawn(Owner).PlayerReplicationInfo.PlayerName
		$ " (total " $ PingsReceived $ ") client-sees:" $ Seen);
}

// Clients may only *ask*; the game type decides (see WoTModD.DGame).
function ServerRequest(string What)
{
	LastRequest = What;
	Log("WOTMOD-C: server got request '" $ What $ "' from " $ PlayerPawn(Owner).PlayerReplicationInfo.PlayerName);
}

simulated function bool IsLocallyOwned()
{
	return PlayerPawn(Owner) != None && PlayerPawn(Owner).Player != None;
}

simulated function Tick(float DeltaTime)
{
	local Pawn P;
	local int Seen, Npcs, NpcHealth;
	local string Roster;

	if (Level.NetMode != NM_Client || !IsLocallyOwned())
		return;
	ClientClock += DeltaTime;
	FrameClock += DeltaTime;
	Frames++;
	if (ClientClock < NextReport)
		return;
	NextReport = ClientClock + 2.0;
	ClientReports++;
	foreach AllActors(class'Pawn', P)
	{
		if (PlayerPawn(P) != None)
		{
			Seen++;
			Roster = Roster $ " " $ P.Class;
		}
		else if (P.Health > 0)
		{
			Npcs++;
			NpcHealth += P.Health;
		}
	}
	Log("WOTMOD-C: client report " $ ClientReports $ " counter=" $ ServerCounter $ " note=" $ ServerNote
		$ " role=" $ Role $ " fps=" $ int(Frames / FrameClock) $ " myhp=" $ PlayerPawn(Owner).Health
		$ " npcs-seen=" $ Npcs $ "/hp" $ NpcHealth $ " players-seen=" $ Seen $ Roster);
	Frames = 0;
	FrameClock = 0;
	ServerPing(ClientReports, string(Seen));
	if (ClientReports == 3)
		ServerRequest("spawn-wave-now");
	if (ClientReports == 8 && !bShotTaken)
	{
		bShotTaken = true;
		PlayerPawn(Owner).ClientMessage("WOTMOD-C: client sees server counter " $ ServerCounter);
	}
	if (ClientReports == ScreenshotAtReport())
		PlayerPawn(Owner).ConsoleCommand("shot");
	if (ClientReports >= ExitAtReport() && !bExitSent)
	{
		bExitSent = true;
		Log("WOTMOD-C: client exiting");
		PlayerPawn(Owner).ConsoleCommand("exit");
	}
}

// Session length on the client side, in 2-second reports; the server pushes it via ServerNote
// options when needed ("len=N"), otherwise 11 reports (~22 s).
simulated function int ExitAtReport()
{
	local int Pos;

	Pos = InStr(ServerNote, "len=");
	if (Pos >= 0)
		return int(Mid(ServerNote, Pos + 4));
	return 11;
}

simulated function int ScreenshotAtReport()
{
	return ExitAtReport() - 2;
}

defaultproperties
{
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=True
}
