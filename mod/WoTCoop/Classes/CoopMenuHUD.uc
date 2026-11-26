// Original work for the WheelOfTimeMod project (Milestone 3.3, Track D - feasibility prototype).
// The front end's menu HUD (WOT.MenuHUD). Measured: MenuHUD.CreateMenu spawns WOT.menuMain by a
// fixed class (MainMenuType is not used), so the menu it creates is replaced by CoopMenuMain,
// keeping its owner, player and parent.
class CoopMenuHUD extends MenuHUD;

simulated function CreateMenu()
{
	local Menu OldMenu, CoopMain;

	Super.CreateMenu();
	OldMenu = MainMenu;
	if (OldMenu == None || CoopMenuMain(OldMenu) != None || OldMenu.Class != class'menuMain')
		return;
	CoopMain = Spawn(class'CoopMenuMain', OldMenu.Owner);
	CoopMain.PlayerOwner = OldMenu.PlayerOwner;
	CoopMain.ParentMenu = OldMenu.ParentMenu;
	MainMenu = CoopMain;
	Log("WOTMOD-COOP: menu replaced " $ OldMenu.Class $ " by " $ CoopMain.Class);
	OldMenu.Destroy();
}

defaultproperties
{
	MainMenuType=Class'WoTCoop.CoopMenuMain'
}
