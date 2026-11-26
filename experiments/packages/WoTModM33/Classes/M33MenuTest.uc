// Original work for the WheelOfTimeMod project (Milestone 3.3, Track D).
// Drives the front-end menu prototype without a keyboard (invisible desktop): opens the main menu
// (PlayerPawn exec ShowMenu), screenshots it, selects the appended "Cooperative Survival" entry
// through the menu's own ProcessSelection, screenshots the server screen, then starts the co-op
// game through the original menuLong.StartMap. Logs only classes and counts, never menu texts.
class M33MenuTest extends CoopEntryGame config;

var config string StartURL;		// map + options handed to StartMap (default below)
var PlayerPawn Viewer;
var float Clock;
var int Phase;

event Tick(float DeltaTime)
{
	local CoopMenuMain Main;
	local CoopMenuStartServer Start;

	Super.Tick(DeltaTime);
	Clock += DeltaTime;
	if (Viewer == None)
	{
		foreach AllActors(class'PlayerPawn', Viewer)
			break;
		return;
	}
	if (Phase == 0 && Clock > 3.0)
	{
		Phase = 1;
		Viewer.ShowMenu();
		Log("WOTMOD-M33MENU: ShowMenu hud=" $ Viewer.myHUD.Class $ " menu=" $ Viewer.myHUD.MainMenu);
	}
	else if (Phase == 1 && Clock > 4.5)
	{
		Phase = 2;
		Viewer.ConsoleCommand("shot");
	}
	else if (Phase == 2 && Clock > 5.0)
	{
		Phase = 3;
		Main = CoopMenuMain(Viewer.myHUD.MainMenu);
		Log("WOTMOD-M33MENU: main menu is " $ Viewer.myHUD.MainMenu.Class $ " coop-entry=" $ Main.CoopIndex);
		if (Main != None)
		{
			Main.Selection = Main.CoopIndex;
			Main.ProcessSelection();
		}
		Log("WOTMOD-M33MENU: after selection menu=" $ Viewer.myHUD.MainMenu.Class);
	}
	else if (Phase == 3 && Clock > 6.5)
	{
		Phase = 4;
		Viewer.ConsoleCommand("shot");
	}
	else if (Phase == 4 && Clock > 7.0)
	{
		Phase = 5;
		Start = CoopMenuStartServer(Viewer.myHUD.MainMenu);
		Log("WOTMOD-M33MENU: server screen game=" $ Start.GameClass);
		if (Start != None)
			Start.StartCoop(StartURL);
	}
}

defaultproperties
{
	StartURL="Arena_05?ExitAfter=25?Waves=1?FirstWave=300"
}
