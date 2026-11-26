// Original work for the WheelOfTimeMod project (Milestone 3.3, Track D - feasibility prototype).
// The game's own main menu (WOT.menuMain) with one entry appended: "Cooperative Survival",
// which opens CoopMenuStartServer - the original arena "start server" screen with the game type
// set to CoopGame. Every other entry is handled by the original menu code (Super). Nothing in
// the game's packages changes; the menu is reached through CoopMenuHUD.MainMenuType (front end:
// CoopEntryGame) or CoopHUD (in a co-op session). Prototype: no lobby.
class CoopMenuMain extends menuMain;

var localized string CoopEntryText;
var localized string CoopEntryHelp;
var localized string CoopEntrySub;
var int CoopIndex;
var float Flow;
const COOP_POS = 2;		// M4.5 F1: right after the first entry (single player), before multiplayer

function PostBeginPlay()
{
	Super.PostBeginPlay();
	AddCoopEntry();
}

// M4.5 F1: the entry goes in at COOP_POS; the original entries after it move down by one and every
// selection below it is handed to the original code with its original number (ProcessSelection).
function AddCoopEntry()
{
	local int i;

	if (CoopIndex > 0)
		return;
	CoopIndex = Min(COOP_POS, MenuLength + 1);		// UE1 menus are 1-based (Selection 1..MenuLength)
	for (i = MenuLength; i >= CoopIndex; i--)
	{
		MenuList[i + 1] = MenuList[i];
		HelpMessage[i + 1] = HelpMessage[i];
	}
	MenuList[CoopIndex] = CoopEntryText;
	HelpMessage[CoopIndex] = CoopEntryHelp;
	MenuLength++;
	Log("WOTMOD-COOP: menu " $ Class $ " entries=" $ MenuLength $ " coop-entry=" $ CoopIndex);
}

function bool ProcessSelection()
{
	local Menu ChildMenu;
	local bool R;

	if (CoopIndex > 0 && Selection > CoopIndex)
	{
		Selection--;			// the original entry's own number
		R = Super.ProcessSelection();
		Selection++;
		return R;
	}
	if (CoopIndex > 0 && Selection == CoopIndex)
	{
		ChildMenu = Spawn(class'CoopMenuCoop', Owner);
		HUD(Owner).MainMenu = ChildMenu;
		ChildMenu.ParentMenu = self;
		ChildMenu.PlayerOwner = PlayerOwner;
		Log("WOTMOD-COOP: menu opened " $ ChildMenu.Class);
		return true;
	}
	return Super.ProcessSelection();
}

// M4.5 F2: the co-op entry stands out a little - the Source emblem breathing beside it and a short
// subtitle - in the original menu's own place and gold; nothing else of the menu is redrawn. The original
// menu draws a fixed-pixel font: the first entry's text starts at (ClipX/2 - 186, ClipY/2 - 148), entries
// are 23 px tall and 39 px apart (measured at 1280x720, 1920x1080 and 2560x1440); this entry is 371 px wide.
function DrawMenu(canvas Canvas)
{
	local float X, Y, Px, K;

	Super.DrawMenu(Canvas);
	if (CoopIndex <= 0)
		return;
	Flow += 0.016;
	X = Canvas.ClipX * 0.5 - 186;
	Y = Canvas.ClipY * 0.5 - 148 + 39 * (CoopIndex - 1);
	Px = 25;
	K = 0.55 + 0.25 * Sin(Flow * 2.2);
	if (Selection == CoopIndex)
		K = 0.85 + 0.15 * Sin(Flow * 3.0);
	class'CoopUI'.static.SetColor(Canvas, 1.0, 0.86, 0.58, K * 0.35);
	class'CoopUI'.static.Glow(Canvas, X - Px * 0.95, Y + Px * 0.5, Px * 2.0);
	class'CoopUI'.static.SetColor(Canvas, 1.0, 0.90, 0.70, K);
	class'CoopUI'.static.Icon(Canvas, 5, X - Px * 1.55, Y - Px * 0.08, Px * 1.2);
	class'CoopUI'.static.SetColor(Canvas, 0.86, 0.80, 0.66, 0.55 + 0.3 * K);
	class'CoopUI'.static.Text(Canvas, CoopEntrySub, X + 392, Y + 4, 16, false);
	Canvas.Style = 1;
	Canvas.DrawColor.R = 255;
	Canvas.DrawColor.G = 255;
	Canvas.DrawColor.B = 255;
}

defaultproperties
{
	CoopEntryText="Cooperative Survival"
	CoopEntryHelp="Host a cooperative survival game: up to four channelers against waves of Shadowspawn."
	CoopEntrySub="NEW  -  up to four channelers"
}
