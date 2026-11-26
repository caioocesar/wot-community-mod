// Original work for the WheelOfTimeMod project (Milestone 4, Track A).
// Drives the co-op front end without a keyboard (invisible desktop) through the menus' own code:
// main menu -> "Cooperative Survival" -> choose saidin -> Host a game -> difficulty/waves ->
// "Create the lobby" (listen server, lobby phase). With Mode=join it opens Join a game instead,
// types an address (the menu's typing handlers) and connects. Screenshots at every screen; the
// lobby itself is driven by the co-op game's "lobbysolo" test plan (ChannelerInfo.LobbySoloScript).
class M4MenuTest extends CoopEntryGame config;

var config string Mode;			// "host" (default) or "join"
var config string JoinAddress;
var config string HostExtra;		// test options appended to the host URL
var PlayerPawn Viewer;
var float Clock;
var int Step;

function Menu Current()
{
	return Viewer.myHUD.MainMenu;
}

event Tick(float DeltaTime)
{
	local CoopMenuMain Main;
	local CoopMenu M;

	Super.Tick(DeltaTime);
	Clock += DeltaTime;
	if (Viewer == None)
	{
		foreach AllActors(class'PlayerPawn', Viewer)
			break;
		return;
	}
	if (Step == 0 && Clock > 3.0)
	{
		Step++;
		Viewer.ShowMenu();
		Log("WOTMOD-M4MENU: ShowMenu menu=" $ Current().Class);
	}
	else if (Step == 1 && Clock > 4.5)
	{
		Step++;
		Viewer.ConsoleCommand("shot");
	}
	else if (Step == 2 && Clock > 5.0)
	{
		Step++;
		Main = CoopMenuMain(Current());
		if (Main != None)
		{
			Main.Selection = Main.CoopIndex;
			Main.ProcessSelection();
		}
		Log("WOTMOD-M4MENU: coop screen=" $ Current().Class);
	}
	else if (Step == 3 && Clock > 6.0)
	{
		Step++;
		Viewer.ConsoleCommand("shot");
		M = CoopMenu(Current());
		M.Selection = 3;
		M.ProcessRight();		// the other half of the Power
		Log("WOTMOD-M4MENU: source now " $ M.Value(2));
	}
	else if (Step == 4 && Clock > 7.0)
	{
		Step++;
		Viewer.ConsoleCommand("shot");
	}
	else if (Step == 5 && Clock > 7.5)
	{
		Step++;
		M = CoopMenu(Current());
		if (Caps(Mode) == "JOIN")
			M.Activate(1);
		else
			M.Activate(0);
		Log("WOTMOD-M4MENU: opened " $ Current().Class);
	}
	else if (Step == 6 && Clock > 8.5)
	{
		Step++;
		Viewer.ConsoleCommand("shot");
		M = CoopMenu(Current());
		if (CoopMenuHost(M) != None)
		{
			M.Selection = 3;
			M.ProcessLeft();
			M.ProcessLeft();
			Log("WOTMOD-M4MENU: host settings players=" $ M.Value(1) $ " difficulty=" $ M.Value(2) $ " waves=" $ M.Value(3));
		}
		else if (CoopMenuJoin(M) != None)
		{
			// what the console's MenuTyping state does while the player types and presses Enter
			M.Selection = 1;
			M.ProcessSelection();
			M.ProcessMenuUpdate(Left(JoinAddress, 5));
			Viewer.ConsoleCommand("shot");
			M.ProcessMenuInput(JoinAddress);
			Viewer.Player.Console.GotoState('Menuing');
			Log("WOTMOD-M4MENU: join address=" $ M.Value(0));
		}
	}
	else if (Step == 7 && Clock > 9.5)
	{
		Step++;
		Viewer.ConsoleCommand("shot");
		M = CoopMenu(Current());
		if (CoopMenuHost(M) != None)
		{
			CoopMenuHost(M).TestExtra = HostExtra;
			M.Activate(6);
		}
		else
			M.Activate(1);
		Log("WOTMOD-M4MENU: confirmed on " $ M.Class);
	}
	else if (Step == 8 && Clock > 11.0)
	{
		Step++;
		Viewer.ConsoleCommand("shot");
		Log("WOTMOD-M4MENU: status after 1.5 s: " $ CoopMenu(Current()).Status);
	}
	else if (Step == 9 && Clock > 22.0)
	{
		Step++;
		Viewer.ConsoleCommand("shot");
		Log("WOTMOD-M4MENU: status after 12.5 s: " $ CoopMenu(Current()).Status);
	}
	else if (Step == 10 && Clock > 24.0)
	{
		Step++;
		Viewer.ConsoleCommand("exit");
	}
}

defaultproperties
{
	Mode="host"
	JoinAddress="127.0.0.1:7790"
	HostExtra="?CoopTest=lobbysolo?TestPlayers=1?FirstWave=4?ExitAfter=75"
}
