// Original work for the WheelOfTimeMod project (Milestone 4, Track A2).
// Join a Cooperative Survival lobby by address (IP or name, optional :port). Connection progress
// and failures come from the engine's own progress messages (PlayerPawn.ProgressMessage) and are
// shown on this screen. Local-network discovery is not offered: the game's LAN browser lists
// arena servers, not co-op lobbies (documented, M4).
class CoopMenuJoin extends CoopMenu;

var bool bTyping, bConnecting;
var string Typed;
var float ConnectT;

function CoopMenuCoop Hub()
{
	return CoopMenuCoop(ParentMenu);
}

function string Address()
{
	if (Hub().LastAddress == "")
		return "127.0.0.1";
	return Hub().LastAddress;
}

function string Value(int i)
{
	if (i == 0)
	{
		if (bTyping)
			return Typed $ "_";
		return Address();
	}
	if (i == 1)
		return "as " $ SourceLabel(Hub().Src());
	return "";
}

function Activate(int i)
{
	local string A, URL;

	if (i == 0)
	{
		bTyping = true;
		Typed = "";
		PlayerOwner.Player.Console.GotoState('MenuTyping');
	}
	else if (i == 1)
	{
		A = Address();
		if (InStr(A, ":") < 0)
			A = A $ ":7777";
		URL = A $ "?Source=" $ Caps(SourceLabel(Hub().Src())) $ "?Class=" $ ClassForSource(Hub().Src());
		Log("WOTMOD-COOP: menu join " $ URL);
		SetStatus("Connecting to " $ A $ " ...");
		bConnecting = true;
		ConnectT = 0;
		PlayerOwner.ClientTravel(URL, TRAVEL_Absolute, false);
	}
	else if (i == 2)
		ExitMenu();
}

function ProcessMenuUpdate(coerce string InputString)
{
	if (bTyping)
		Typed = Left(InputString, 60);
}

function ProcessMenuInput(coerce string InputString)
{
	if (!bTyping)
		return;
	bTyping = false;
	InputString = Left(InputString, 60);
	if (InputString != "")
	{
		Hub().LastAddress = InputString;
		Hub().SaveConfig();
	}
}

function ProcessMenuEscape()
{
	bTyping = false;
}

// The engine reports the connection through progress messages; failures stay on screen.
function MenuTick(float DeltaTime)
{
	local string M;

	Super.MenuTick(DeltaTime);
	if (!bConnecting || PlayerOwner == None)
		return;
	ConnectT += DeltaTime;
	M = PlayerOwner.ProgressMessage[0];
	if (PlayerOwner.ProgressMessage[1] != "")
		M = M $ " " $ PlayerOwner.ProgressMessage[1];
	if (InStr(Caps(M), "FAIL") >= 0 || InStr(Caps(M), "ERROR") >= 0 || InStr(Caps(M), "REJECT") >= 0)
	{
		SetStatus(M, true);
		bConnecting = false;
	}
	else if (M != "")
		SetStatus(M);
	else if (ConnectT > 12)
	{
		SetStatus("No answer from " $ Address() $ ". Is the lobby open and the port reachable?", true);
		bConnecting = false;
	}
}

defaultproperties
{
	Title="JOIN A GAME"
	Subtitle="Type the host's address: a local IP such as 192.168.0.12, optionally with :port."
	Count=3
	Labels(0)="Server address"
	Labels(1)="Connect"
	Labels(2)="Back"
	Helps(0)="Press Enter, type the address, Enter again. 127.0.0.1 joins a lobby on this computer."
	Helps(1)="Join the lobby with the channeler chosen on the previous screen."
	Helps(2)="Back to Cooperative Survival."
}
