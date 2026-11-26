// Original work for the WheelOfTimeMod project (Milestone 4.6, Track A).
// Drives the front end with the mouse on the invisible desktop: the cursor is placed on the rows the
// console measured (CoopConsole.SimMoveTo) and the buttons/wheel go through the console's own KeyEvent,
// the path a real mouse takes; keyboard keys are mixed in to check that the two never fight. Visits the
// original main menu, its options screens and the co-op screens; screenshots with the hit boxes drawn.
// Mode=winmouse instead only opens the main menu and logs the Windows cursor the viewport reports
// (driven from outside by window messages, experiments/M4.6/mouse_m46.py).
class M46MouseTest extends CoopEntryGame config;

var config string Mode;
var PlayerPawn Viewer;
var float Clock, NextAt;
var int Step, Sub, Fails, Checks;
var string Visit[8];
var int NumVisit, VisitIdx;

function CoopConsole K()
{
	return CoopConsole(Viewer.Player.Console);
}

function Menu Current()
{
	return Viewer.myHUD.MainMenu;
}

function string MenuName()
{
	if (Current() == None)
		return "none";
	return string(Current().Class);
}

function string RowText(int i)
{
	local Menu M;

	M = Current();
	if (CoopMenu(M) != None)
		return CoopMenu(M).Labels[i];
	return M.MenuList[i + 1];
}

function int FindRow(string Part)
{
	local int i;

	for (i = 0; i < K().NumRows; i++)
		if (InStr(Caps(RowText(i)), Caps(Part)) >= 0)
			return i;
	return -1;
}

// cursor to a row: Fx across the row (0..1), centre height
function bool PointAt(int i, optional float Fx)
{
	local CoopConsole C;

	C = K();
	if (i < 0 || i >= C.NumRows)
	{
		Check(false, "row " $ i $ " exists in " $ MenuName());
		return false;
	}
	if (Fx <= 0)
		Fx = 0.5;
	C.SimMoveTo(C.RX[i] + C.RW[i] * Fx, C.RY[i] + C.RH[i] * 0.5);
	return true;
}

// EInputKey codes (Engine): mouse buttons and wheel, arrows, Escape
const KEY_LMB = 1;
const KEY_RMB = 2;
const KEY_ESC = 27;
const KEY_DOWN = 40;
const KEY_WHEELUP = 236;
const KEY_WHEELDOWN = 237;

// cursor on a row's value side (Fv across the value part), or its label when the row has no value
function PointValue(int i, float Fv)
{
	local CoopConsole C;

	C = K();
	if (i < 0 || i >= C.NumRows || C.RV[i] <= 0)
	{
		Check(false, "row " $ i $ " has a value in " $ MenuName());
		return;
	}
	C.SimMoveTo(C.RV[i] + (C.RX[i] + C.RW[i] - C.RV[i]) * Fv, C.RY[i] + C.RH[i] * 0.5);
}

function Press(byte Key)
{
	K().SimKey(Key, 1);		// IST_Press
	K().SimKey(Key, 3);		// IST_Release
}

function Check(bool bOk, string What)
{
	Checks++;
	if (!bOk)
		Fails++;
	Log("WOTMOD-M46MOUSE: " $ Eval(bOk, "PASS ", "FAIL ") $ What);
}

static function string Eval(bool b, string T, string F)
{
	if (b)
		return T;
	return F;
}

function Shot(string Tag)
{
	Log("WOTMOD-M46MOUSE: shot " $ Tag $ " menu=" $ MenuName());
	Viewer.ConsoleCommand("shot");
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	Clock += DeltaTime;
	if (Viewer == None)
	{
		foreach AllActors(class'PlayerPawn', Viewer)
			break;
		return;
	}
	if (Clock < NextAt)
		return;
	NextAt = Clock + 0.6;
	if (Caps(Mode) == "WINMOUSE")
		WinMouse();
	else if (Caps(Mode) == "KBD")
		Keyboard();
	else
		Script();
}

// Windows cursor watch: log what the viewport reports twice a second.
function WinMouse()
{
	if (Step == 0 && Clock > 3.0)
	{
		Step++;
		Viewer.ShowMenu();
		K().bMouseDebug = true;
		return;
	}
	if (Step == 0)
		return;
	Log("WOTMOD-M46MOUSE: win available=" $ string(Viewer.Player.bWindowsMouseAvailable) $ " shown=" $ string(Viewer.Player.bShowWindowsMouse)
		$ " wx=" $ int(Viewer.Player.WindowsMouseX) $ " wy=" $ int(Viewer.Player.WindowsMouseY) $ " cursor=" $ int(K().MX) $ "," $ int(K().MY)
		$ " hover=" $ K().Hover $ " sel=" $ Current().Selection $ " menu=" $ MenuName() $ " clicks=" $ K().Clicks $ " last=" $ K().LastAction);
	if (Clock > 40)
		Viewer.ConsoleCommand("exit");
}

// Keyboard only (CoopConsole.bMenuMouse=False in the user ini): the original Controls and Hardware
// screens through the menu's own keys, for comparison with the mouse runs.
function Keyboard()
{
	switch (Step)
	{
	case 0:
		if (Clock < 3.0)
			return;
		Viewer.ShowMenu();
		break;
	case 1:
		Current().Selection = 4;
		Current().MenuProcessInput(13, 1);		// Enter
		break;
	case 2:
		Log("WOTMOD-M46MOUSE: keyboard opened " $ MenuName());
		Shot("kbd-controls");
		break;
	case 3:
		Current().MenuProcessInput(27, 1);		// Escape
		break;
	case 4:
		Current().Selection = 5;
		Current().MenuProcessInput(13, 1);
		break;
	case 5:
		Log("WOTMOD-M46MOUSE: keyboard opened " $ MenuName());
		Shot("kbd-hardware");
		break;
	case 6:
		Viewer.ConsoleCommand("exit");
		break;
	}
	Step++;
}

function Script()
{
	local int r, Before;
	local CoopMenu CM;

	switch (Step)
	{
	case 0:
		if (Clock < 3.0)
			return;
		BuildVisits();
		Viewer.ShowMenu();
		K().bMouseDebug = true;
		break;
	case 1:
		Check(CoopMenuMain(Current()) != None, "main menu is the co-op main menu");
		Check(K().NumRows == Current().MenuLength, "main menu rows measured: " $ K().NumRows $ " of " $ Current().MenuLength);
		Shot("main");
		break;
	case 2:		// hover selects
		PointAt(0);
		break;
	case 3:
		Check(Current().Selection == 1, "hover row 1 selects it (sel=" $ Current().Selection $ ")");
		Press(KEY_DOWN);		// keyboard while the mouse rests
		break;
	case 4:
		Check(Current().Selection == 2, "keyboard Down moves the selection with the mouse resting (sel=" $ Current().Selection $ ")");
		r = FindRow("Cooperative");
		Check(r == 1, "Cooperative Survival is the second entry (row " $ r $ ")");
		PointAt(Current().MenuLength - 1);
		break;
	case 5:
		Check(Current().Selection == Current().MenuLength, "mouse moves the selection again (sel=" $ Current().Selection $ ")");
		K().SimMoveTo(K().CW * 0.05, K().CH * 0.05);
		Press(KEY_LMB);
		break;
	case 6:
		Check(CoopMenuMain(Current()) != None, "a click outside the entries does nothing (" $ MenuName() $ ")");
		Shot("main-hover-last");
		PointAt(FindRow("Cooperative"));
		break;
	case 7:
		Press(KEY_LMB);
		break;
	case 8:
		Check(CoopMenuCoop(Current()) != None, "click opens Cooperative Survival (" $ MenuName() $ ")");
		Shot("coop");
		CM = CoopMenu(Current());
		Before = CoopMenuCoop(CM).Src();
		Sub = Before;
		PointAt(FindRow("channeler"), 0.85);
		break;
	case 9:
		Press(KEY_LMB);
		break;
	case 10:
		Check(CoopMenuCoop(Current()) != None && CoopMenuCoop(Current()).Src() != Sub, "click on the channeler's value switches saidin/saidar");
		Shot("coop-source");
		Press(KEY_LMB);	// and back
		break;
	case 11:
		Check(CoopMenuCoop(Current()).Src() == Sub, "second click switches back");
		PointAt(FindRow("Join"));
		break;
	case 12:
		Press(KEY_LMB);
		break;
	case 13:
		Check(CoopMenuJoin(Current()) != None, "click opens Join a game (" $ MenuName() $ ")");
		PointAt(FindRow("address"));
		break;
	case 14:
		Press(KEY_LMB);
		break;
	case 15:
		Check(K().IsInState('MenuTyping') && CoopMenuJoin(Current()).bTyping, "click on the address field starts typing");
		Shot("join-typing");
		PointAt(FindRow("Back"));
		break;
	case 16:
		Press(KEY_LMB);	// a click elsewhere commits the field, then acts
		break;
	case 17:
		Check(K().IsInState('Menuing') && CoopMenuCoop(Current()) != None, "click on Back while typing commits and goes back (" $ MenuName() $ ")");
		PointAt(FindRow("Host"));
		break;
	case 18:
		Press(KEY_LMB);
		break;
	case 19:
		Check(CoopMenuHost(Current()) != None, "click opens Host a game (" $ MenuName() $ ")");
		Sub = CoopMenuHost(Current()).Hub().HostWaves;
		PointAt(FindRow("Waves"), 0.85);
		break;
	case 20:
		Press(KEY_LMB);
		break;
	case 21:
		Check(CoopMenuHost(Current()).Hub().HostWaves == Sub + 1, "click on the value's right side raises it (waves " $ Sub $ " -> " $ CoopMenuHost(Current()).Hub().HostWaves $ ")");
		PointAt(FindRow("Waves"), 0.5);
		break;
	case 22:
		Press(KEY_LMB);
		break;
	case 23:
		Check(CoopMenuHost(Current()).Hub().HostWaves == Sub, "click on the value's left side lowers it (waves " $ CoopMenuHost(Current()).Hub().HostWaves $ ")");
		Press(KEY_WHEELUP);
		break;
	case 24:
		Check(CoopMenuHost(Current()).Hub().HostWaves == Sub + 1, "wheel up over the value raises it");
		Press(KEY_WHEELDOWN);
		Shot("host");
		break;
	case 25:
		Check(CoopMenuHost(Current()).Hub().HostWaves == Sub, "wheel down lowers it again");
		Press(KEY_RMB);
		break;
	case 26:
		Check(CoopMenuCoop(Current()) != None, "right click goes back (" $ MenuName() $ ")");
		PointAt(FindRow("Controls"));		// M4.6.1: the co-op Controls screen (camera key and settings)
		Press(KEY_LMB);
		Step = 59;
		break;
	case 60:
		Check(CoopMenuControls(Current()) != None, "click opens the co-op Controls (" $ MenuName() $ ")");
		Shot("controls");
		Sub = int(class'CoopMenuControls'.default.CamDistance);
		PointValue(FindRow("distance"), 0.85);
		Press(KEY_LMB);
		break;
	case 61:
		Check(int(class'CoopMenuControls'.default.CamDistance) == Sub + 20, "click on the distance raises it (" $ class'CoopMenuControls'.default.CamDistance $ ")");
		PointValue(FindRow("distance"), 0.1);
		Press(KEY_LMB);
		break;
	case 62:
		Check(int(class'CoopMenuControls'.default.CamDistance) == Sub, "click on its left side lowers it again");
		PointAt(FindRow("First / third"));
		Press(KEY_LMB);
		Press(KEY_LMB);		// a quick second click must not become the new key
		break;
	case 63:
		Check(CoopMenu(Current()).bCapturingKey, "a key entry waits for a key; the second click was not taken");
		Shot("controls-capture");
		Current().MenuProcessInput(66, 1);		// B
		break;
	case 64:
		Check(Viewer.ConsoleCommand("KEYBINDING B") ~= "ToggleCamera" && Viewer.ConsoleCommand("KEYBINDING V") == "",
			"B now switches the camera, V is free (" $ Viewer.ConsoleCommand("KEYBINDING B") $ "/" $ Viewer.ConsoleCommand("KEYBINDING V") $ ")");
		PointAt(FindRow("First / third"));
		Press(KEY_LMB);
		break;
	case 65:
		Current().MenuProcessInput(86, 1);		// V again (the default)
		break;
	case 66:
		Check(Viewer.ConsoleCommand("KEYBINDING V") ~= "ToggleCamera" && Viewer.ConsoleCommand("KEYBINDING B") == "",
			"V switches the camera again, B is free");
		Check(Viewer.ConsoleCommand("KEYBINDING N") ~= "circle decline", "declining a link is on N");
		Press(KEY_RMB);
		break;
	case 67:
		Check(CoopMenuCoop(Current()) != None, "right click from Controls: Cooperative Survival (" $ MenuName() $ ")");
		Press(KEY_RMB);
		Step = 26;
		break;
	case 27:
		Check(CoopMenuMain(Current()) != None, "right click again: main menu (" $ MenuName() $ ")");
		VisitIdx = 0;
		break;
	case 28:	// the original option screens of the main menu: open by click, capture, a value by click, back by right click
		if (VisitIdx >= 2)
		{
			Step = 34;
			return;
		}
		PointAt(FindRow(Visit[VisitIdx]));
		break;
	case 29:
		Press(KEY_LMB);
		break;
	case 30:
		Check(menuWOT(Current()) != None && CoopMenuMain(Current()) == None, "click opens " $ Visit[VisitIdx] $ " (" $ MenuName() $ " rows=" $ K().NumRows $ ")");
		Shot("orig-" $ Visit[VisitIdx]);
		break;
	case 31:	// hover the last row, then the first: selection follows
		PointAt(K().NumRows - 1, 0.1);
		break;
	case 32:
		Check(Current().Selection == K().NumRows, Visit[VisitIdx] $ ": hover selects its last row (sel=" $ Current().Selection $ ")");
		PointAt(0, 0.1);
		break;
	case 33:
		Check(Current().Selection == 1, Visit[VisitIdx] $ ": hover selects its first row");
		Shot("orig-" $ Visit[VisitIdx] $ "-hover");
		if (Visit[VisitIdx] == "Controls")
		{
			Step = 40;		// option toggles on the original screen
			return;
		}
		Press(KEY_RMB);
		VisitIdx++;
		Step = 28;
		return;
	case 40:
		Sub = int(Viewer.bInvertMouse);
		PointValue(1, 0.7);		// option screens keep values, not labels, in MenuList: row 2 = Invert Mouse
		break;
	case 41:
		Press(KEY_LMB);
		break;
	case 42:
		Check(int(Viewer.bInvertMouse) != Sub, "Controls: a click on Invert Mouse's value toggles it (" $ Sub $ " -> " $ int(Viewer.bInvertMouse) $ ")");
		Shot("orig-Controls-invert");
		Press(KEY_LMB);
		break;
	case 43:
		Check(int(Viewer.bInvertMouse) == Sub, "Controls: a second click restores it");
		PointValue(0, 0.5);		// row 1 = Customize Controls
		break;
	case 44:
		Press(KEY_LMB);
		break;
	case 45:
		Check(menuKeyboard(Current()) != None, "Controls: a click on Customize Controls opens the key bindings (" $ MenuName() $ " rows=" $ K().NumRows $ ")");
		Shot("orig-keyboard");
		PointAt(Min(3, K().NumRows - 1), 0.3);
		break;
	case 46:
		Check(Current().Selection == Min(4, K().NumRows), "key bindings: hover selects (sel=" $ Current().Selection $ ")");
		Shot("orig-keyboard-hover");
		Press(KEY_RMB);
		break;
	case 47:
		Check(menuOptions(Current()) != None, "right click from the key bindings: Controls (" $ MenuName() $ ")");
		Press(KEY_RMB);
		VisitIdx++;
		Step = 28;
		return;
	case 34:
		Check(CoopMenuMain(Current()) != None, "right click from the option screens: main menu (" $ MenuName() $ ")");
		// fullscreen: the cursor drawn by the console, moved by the mouse axes; the camera must not turn
		K().SimFullscreen();
		Sub = Viewer.ViewRotation.Yaw;
		break;
	case 35:
		K().SimAxis(0, 0);
		PointAt(0);			// start on row 1 ...
		K().bSimCursor = false;
		K().SimAxis(0, -39.0 * 3 / K().CursorSpeed / FMax(0.6, K().CH / 1080.0));	// ... then three rows down by mouse motion
		break;
	case 36:
		Check(Current().Selection == 4, "fullscreen cursor: mouse motion moves the drawn cursor and the selection (sel=" $ Current().Selection $ " y=" $ int(K().MY) $ ")");
		Check(Viewer.ViewRotation.Yaw == Sub, "mouse motion in a menu does not turn the camera");
		Shot("fullscreen-cursor");
		Press(KEY_ESC);
		NextAt = Clock + 0.12;		// the next step right after the console noticed the closed menu
		break;
	case 37:
		Check(!K().bPointer || Current() == None, "Escape closes the menu: pointer off");
		Sub = K().Swallowed;
		Press(KEY_LMB);		// the button that closed a menu must not cast a weave
		Check(K().Swallowed == Sub + 1, "a click right after the menu closed is swallowed (" $ K().Swallowed $ ")");
		Log("WOTMOD-M46MOUSE: done checks=" $ Checks $ " fails=" $ Fails $ " clicks=" $ K().Clicks $ " activations=" $ K().Activations);
		break;
	case 38:
		Viewer.ConsoleCommand("exit");
		break;
	}
	Step++;
}

function BuildVisits()
{
	NumVisit = 0;
	Visit[NumVisit++] = "Controls";
	Visit[NumVisit++] = "Hardware";
}

defaultproperties
{
	Mode="script"
}
