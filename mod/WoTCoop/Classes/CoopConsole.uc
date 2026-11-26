// Original work for the WheelOfTimeMod project (Milestone 4.6, Track A).
// Mouse for every menu of the game - the original ones (WOT.menuWOT: main, single player, multiplayer,
// options, configuration, keyboard, player, start-server ...) and the co-op screens (CoopMenu) - without
// replacing them. The game's menus are keyboard menus (Engine.Menu: Up/Down/Left/Right/Enter/Escape
// through the console's Menuing state); this console turns the mouse into those same keys:
//   * hovering an entry selects it (only when the mouse actually moves: the keyboard keeps working and
//     the two never fight over the selection);
//   * left click = Enter on the entry under the cursor; on an entry with a value (options, toggles,
//     sliders, the co-op settings) a click on the value side changes it (Right; Left on its left part);
//   * right click = Escape (back); the wheel moves the selection, or changes the value under the cursor.
// Nothing happens outside an entry. The pointer: the Windows cursor where the viewport offers it
// (windowed / borderless: free, exact at any DPI because the engine reports it in the viewport's own
// pixels), otherwise a cursor drawn here and moved by the mouse axes (fullscreen). During play the mouse
// stays captured for aiming; a click that closes a menu never reaches the weaves (short guard).
// Hit boxes come from the menu's own layout: CoopMenu publishes its rows (MouseRows); the original
// menus are measured from their layout variables (menuWOT.MenuListPosX/Y, MenuListSpacingY) and the
// text width of each entry in the menu's own font, each frame, at any resolution.
class CoopConsole extends uiConsole config(User);

const MAXR = 32;

var config bool bMenuMouse;			// master switch (default on)
var config bool bUseWindowsCursor;	// windowed: the Windows cursor (default on)
var config float CursorSpeed;		// fullscreen virtual cursor speed (pixels per mouse unit at 1080p)
var config bool bMouseDebug;			// draws the hit boxes (calibration, tests)

var float MX, MY;					// cursor, canvas pixels
var float LastMoveX, LastMoveY;
var bool bMoved;					// moved since the last hover selection
var bool bWinCursor;				// the Windows cursor is shown now
var bool bSimCursor;				// tests place the cursor themselves (SimMoveTo)
var bool bPointer;					// a menu is up: pointer mode
var float CW, CH;					// canvas size of the last frame
var float GuardUntil;				// real seconds: clicks after a menu closed are swallowed until then
var float Now;						// real time (console ticks also while paused)
var float KeyMenuSince;				// M4.6.1: when the original key-binding screen started waiting for a key
// M4.7.2 chat: Enter opens it in play (CoopChat state); the typed line, the history of sent lines
var string ChatHist[16];
var int ChatHistN, ChatHistPos;
var float ChatClosedAt;
var int ChatSent, ChatCommands;		// evidence for the tests

// rows of the current menu (1-based selection = index + 1)
var Menu RowMenu;
var int NumRows, RowFirst;			// RowFirst: selection number of row 0
var float RX[32], RY[32], RW[32], RH[32], RV[32];	// RV: x where the value part starts (0 = none)
var byte RowOff[32];
var int Hover;						// 1-based selection number under the cursor, 0 none

// evidence for the tests
var int Clicks, Activations, Swallowed;
var string LastAction;
var Menu LoggedMenu;

// --- pointer state -------------------------------------------------------------------------------------
function bool MenuUp()
{
	return Viewport != None && Viewport.Actor != None && Viewport.Actor.myHUD != None && Viewport.Actor.myHUD.MainMenu != None
		&& (IsInState('Menuing') || IsInState('MenuTyping'));
}

event Tick(float Delta)
{
	local bool bWas;

	Super.Tick(Delta);
	Now += Delta;
	if (!bMenuMouse || Viewport == None)
		return;
	bWas = bPointer;
	bPointer = MenuUp();
	if (bPointer != bWas)
	{
		if (!bPointer)
			GuardUntil = Now + 0.35;	// the click that closed the menu must not fire a weave
		else
			bMoved = false;
		SetWindowsCursor(bPointer);
		Log("WOTMOD-COOP: mouse pointer " $ Eval(bPointer, "on (menu)", "off (play)") $ " windows-mouse-available=" $ string(Viewport.bWindowsMouseAvailable));
	}
	else if (bPointer && !bSimCursor && Viewport.bWindowsMouseAvailable != bWinCursor && bUseWindowsCursor)
		SetWindowsCursor(true);		// windowed <-> fullscreen while a menu is up
}

function SetWindowsCursor(bool bOn)
{
	if (bSimCursor)
		bOn = false;
	bWinCursor = bOn && bUseWindowsCursor && Viewport.bWindowsMouseAvailable;
	Viewport.bShowWindowsMouse = bWinCursor;
	if (bWinCursor)
	{
		MX = Viewport.WindowsMouseX;
		MY = Viewport.WindowsMouseY;
	}
	else if (bOn && CW > 0)
	{
		MX = CW * 0.5;
		MY = CH * 0.62;
	}
}

static function string Eval(bool b, string T, string F)
{
	if (b)
		return T;
	return F;
}

function CoopHUD ChatHud()
{
	if (Viewport == None || Viewport.Actor == None)
		return None;
	return CoopHUD(Viewport.Actor.myHUD);
}

// M4.7.2: Enter in play opens the chat (a co-op game, no menu, no console typing)
function bool OpenChat()
{
	local CoopHUD H;

	H = ChatHud();
	if (H == None || H.MainMenu != None || H.Mine == None)
		return false;
	GotoState('CoopChat');
	return true;
}

// Swallow the first clicks after a menu closed (no weave on the button that closed it).
event bool KeyEvent(EInputKey Key, EInputAction Action, FLOAT Delta)
{
	if (Key == IK_Enter && Action == IST_Press && !MenuUp() && Now - ChatClosedAt > 0.2 && OpenChat())
		return true;
	if (bMenuMouse && Now < GuardUntil && (Key == IK_LeftMouse || Key == IK_RightMouse) && Action == IST_Press)
	{
		Swallowed++;
		Log("WOTMOD-COOP: mouse click after a menu closed ignored");
		return true;
	}
	return Super.KeyEvent(Key, Action, Delta);
}

// --- the menu states ---------------------------------------------------------------------------------
state Menuing
{
	event bool KeyEvent(EInputKey Key, EInputAction Action, FLOAT Delta)
	{
		if (bMenuMouse && MouseInput(Key, Action, Delta))
			return true;
		return Super.KeyEvent(Key, Action, Delta);
	}
}

// M4.6.1: the original key-binding screen waits for a key in this state - a second click right after the click that
// chose the action would bind the left mouse button to it (the M4.6 working copy had LeftMouse=StrafeLeft and A unbound)
state KeyMenuing
{
	event BeginState()
	{
		KeyMenuSince = Now;
		Super.BeginState();
	}

	event bool KeyEvent(EInputKey Key, EInputAction Action, FLOAT Delta)
	{
		if (bMenuMouse && Action == IST_Press && (Key == IK_LeftMouse || Key == IK_RightMouse) && Now - KeyMenuSince < 0.4)
		{
			Swallowed++;
			Log("WOTMOD-COOP: mouse click right after choosing a key binding ignored");
			return true;
		}
		return Super.KeyEvent(Key, Action, Delta);
	}
}

state MenuTyping
{
	// a click elsewhere commits the text first (as Enter would), then acts normally
	event bool KeyEvent(EInputKey Key, EInputAction Action, FLOAT Delta)
	{
		if (bMenuMouse && Action == IST_Axis && (Key == IK_MouseX || Key == IK_MouseY))
		{
			MoveBy(Key, Delta);
			return true;
		}
		if (bMenuMouse && Key == IK_LeftMouse && Action == IST_Press)
		{
			UpdateHover();
			if (Hover > 0)
			{
				Super.KeyEvent(IK_Enter, IST_Press, 0);
				if (IsInState('Menuing'))
					return MouseInput(Key, Action, Delta);
			}
			return true;
		}
		return Super.KeyEvent(Key, Action, Delta);
	}
}

// M4.7.2: the chat is open. Every key press goes to the chat - nothing reaches the game's bindings (1 does not cast the Lance,
// V does not turn the camera, Q does not release the Source); key releases still pass, so a movement key held when the chat
// opened is let go normally; mouse movement still aims. Enter sends (a line starting with / is a command, never console
// text), Escape closes without sending, Up/Down walk the history, Tab completes, the wheel scrolls the log.
state CoopChat
{
	event BeginState()
	{
		local CoopHUD H;

		H = ChatHud();
		if (H != None)
		{
			H.bChatOpen = true;
			H.ChatInput = "";
			H.ChatHint = "";
			H.ChatOpenAt = Now;
		}
		ChatHistPos = ChatHistN;
		Log("WOTMOD-COOP: chat open");
	}

	event EndState()
	{
		local CoopHUD H;

		H = ChatHud();
		if (H != None)
		{
			H.bChatOpen = false;
			H.ChatScroll = 0;
		}
		ChatClosedAt = Now;
		GuardUntil = Now + 0.25;		// the key that closed it fires nothing
	}

	event bool KeyType(EInputKey Key)
	{
		ChatTypeChar(Key);
		return true;
	}

	event bool KeyEvent(EInputKey Key, EInputAction Action, FLOAT Delta)
	{
		local CoopHUD H;

		H = ChatHud();
		if (H == None || H.MainMenu != None)
		{
			GotoState('');
			return false;
		}
		if (Action == IST_Axis && (Key == IK_MouseX || Key == IK_MouseY))
			return false;			// aiming stays
		if (Action == IST_Release)
			return false;			// held keys are let go
		if (Action != IST_Press)
			return true;
		switch (Key)
		{
			case IK_Escape:
				GotoState('');
				return true;
			case IK_Enter:
				SubmitChat(H, H.ChatInput);
				GotoState('');
				return true;
			case IK_Backspace:
				if (Len(H.ChatInput) > 0)
					H.ChatInput = Left(H.ChatInput, Len(H.ChatInput) - 1);
				return true;
			case IK_Up:
				if (ChatHistPos > 0 && ChatHistN > 0)
				{
					ChatHistPos--;
					H.ChatInput = ChatHist[ChatHistPos % 16];
				}
				return true;
			case IK_Down:
				if (ChatHistPos < ChatHistN - 1)
				{
					ChatHistPos++;
					H.ChatInput = ChatHist[ChatHistPos % 16];
				}
				else
				{
					ChatHistPos = ChatHistN;
					H.ChatInput = "";
				}
				return true;
			case IK_Tab:
				H.ChatInput = class'CoopChat'.static.Complete(H.ChatInput, H.ChatNames(), H.ChatHint);
				H.ChatHintAt = H.Level.TimeSeconds;
				return true;
			case IK_MouseWheelUp:
			case IK_PageUp:
				H.ScrollChat(1);
				return true;
			case IK_MouseWheelDown:
			case IK_PageDown:
				H.ScrollChat(-1);
				return true;
		}
		return true;		// every other key belongs to the chat (typed through KeyType)
	}
}

// one typed character into the open chat (KeyType; the tests' SimType)
function ChatTypeChar(int Code)
{
	local CoopHUD H;

	H = ChatHud();
	if (H == None || !IsInState('CoopChat'))
		return;
	if (Code >= 32 && Code < 256 && Code != 127 && Len(H.ChatInput) < 150)
		H.ChatInput = H.ChatInput $ Chr(Code);
}

// The submitted line: a /command through the registry (CoopChat), anything else to everyone. Shared by the tests (SimChat).
function SubmitChat(CoopHUD H, string Line)
{
	local string Fb;

	while (Left(Line, 1) == " ")
		Line = Mid(Line, 1);
	if (Line == "")
		return;
	ChatHist[ChatHistN % 16] = Line;
	ChatHistN++;
	if (Left(Line, 1) == "/")
	{
		ChatCommands++;
		Log("WOTMOD-COOP: chat command " $ Left(Line, 60));
		Fb = class'CoopChat'.static.Run(H, Line);
		if (Fb != "")
			H.AddChat("", Fb, 4);
		return;
	}
	ChatSent++;
	H.Mine.ServerChat(Line, 0, "");
}

// Tests: characters typed into the open chat, one KeyType each (the keyboard's own path).
function SimType(string Chars)
{
	local int i;

	for (i = 0; i < Len(Chars); i++)
		ChatTypeChar(Asc(Mid(Chars, i, 1)));
}

// Tests: a line typed and sent as the player would (same path as Enter).
function SimChat(string Line)
{
	local CoopHUD H;

	H = ChatHud();
	if (H != None && H.Mine != None)
		SubmitChat(H, Line);
}

// Mouse in a menu. True when the event was used.
function bool MouseInput(EInputKey Key, EInputAction Action, FLOAT Delta)
{
	local Menu M;
	local int Row;

	if (Action == IST_Axis && (Key == IK_MouseX || Key == IK_MouseY))
	{
		MoveBy(Key, Delta);
		return true;		// never turns the camera while a menu is up
	}
	if (Action == IST_Axis)
		return Key == IK_MouseW || Key == IK_MouseZ;
	if (Action == IST_Release && (Key == IK_LeftMouse || Key == IK_RightMouse || Key == IK_MiddleMouse))
		return true;
	if (Action != IST_Press)
		return false;
	M = Viewport.Actor.myHUD.MainMenu;
	// M4.6.1: a co-op key capture (CoopMenuControls) takes a mouse button as the new key - but never the click that
	// started the capture (a double click must not bind the left button by accident)
	if (CoopMenu(M) != None && CoopMenu(M).bCapturingKey && (Key == IK_LeftMouse || Key == IK_RightMouse || Key == IK_MiddleMouse))
	{
		if (M.Level.TimeSeconds - CoopMenu(M).CaptureSince > 0.4)
			M.MenuProcessInput(Key, 1);
		return true;
	}
	switch (Key)
	{
	case IK_LeftMouse:
		Clicks++;
		UpdateHover();
		if (Hover <= 0 || M != RowMenu)
		{
			LastAction = "click outside";
			return true;
		}
		Row = Hover - RowFirst;
		M.Selection = Hover;
		if (RowOff[Row] != 0)
		{
			LastAction = "click on a disabled entry " $ Hover;
			return true;
		}
		if (CoopMenu(M) != None)
			CoopMenu(M).MouseClick(Hover - 1, MX >= RV[Row] && RV[Row] > 0, MX < RV[Row] + (RX[Row] + RW[Row] - RV[Row]) * 0.3);
		else if (RV[Row] > 0 && MX >= RV[Row])
			ValueClick(M, MX < RV[Row] + (RX[Row] + RW[Row] - RV[Row]) * 0.3);
		else
			PressKey(IK_Enter);
		Activations++;
		LastAction = "click " $ Hover $ " in " $ M.Class;
		Log("WOTMOD-COOP: mouse " $ LastAction $ " at " $ int(MX) $ "," $ int(MY));
		return true;
	case IK_RightMouse:
		Clicks++;
		PressKey(IK_Escape);
		LastAction = "back";
		Log("WOTMOD-COOP: mouse back (right click)");
		return true;
	case IK_MouseWheelUp:
	case IK_MouseWheelDown:
		UpdateHover();
		if (Hover > 0 && M == RowMenu && RV[Hover - RowFirst] > 0 && MX >= RX[Hover - RowFirst])
		{
			M.Selection = Hover;
			if (Key == IK_MouseWheelUp)
				PressKey(IK_Right);
			else
				PressKey(IK_Left);
		}
		else if (Key == IK_MouseWheelUp)
			PressKey(IK_Up);
		else
			PressKey(IK_Down);
		bMoved = false;
		return true;
	case IK_MiddleMouse:
		return true;
	}
	return false;
}

// A click on an option's value: one step (Left on the value's left part, else Right) - or, for an entry
// whose value cannot step (an action such as "Customize Controls"), what Enter does.
function ValueClick(Menu M, bool bLeft)
{
	local bool bDone;

	if (bLeft)
		bDone = M.ProcessLeft();
	else
		bDone = M.ProcessRight();
	if (bDone)
		M.PlayModifySound();
	else
		PressKey(IK_Enter);
}

// The same path as a key press from the keyboard.
function PressKey(EInputKey Key)
{
	Viewport.Actor.myHUD.MainMenu.MenuProcessInput(Key, 1);		// 1 = IST_Press
	Scrollback = 0;
}

function MoveBy(EInputKey Key, float Delta)
{
	local float K;

	if (bWinCursor)
		return;		// the Windows cursor is read every frame
	K = CursorSpeed * FMax(0.6, CH / 1080.0);
	if (Key == IK_MouseX)
		MX = FClamp(MX + Delta * K, 0, CW - 1);
	else
		MY = FClamp(MY - Delta * K, 0, CH - 1);
	bMoved = true;
}

// Test hook (WoTModM46): place the cursor as a mouse would (canvas pixels).
function SimMoveTo(float X, float Y)
{
	MX = X;
	MY = Y;
	bMoved = true;
	bSimCursor = true;
	bWinCursor = false;
	Viewport.bShowWindowsMouse = false;
}

// Test hook: a key or mouse button through the console's own KeyEvent (byte codes of EInputKey /
// EInputAction, as WinDrv sends them).
function SimKey(byte Key, byte Action)
{
	local EInputKey K;
	local EInputAction A;

	switch (Key)
	{
		case 1: K = IK_LeftMouse; break;
		case 2: K = IK_RightMouse; break;
		case 8: K = IK_Backspace; break;
		case 9: K = IK_Tab; break;
		case 13: K = IK_Enter; break;
		case 27: K = IK_Escape; break;
		case 37: K = IK_Left; break;
		case 38: K = IK_Up; break;
		case 39: K = IK_Right; break;
		case 40: K = IK_Down; break;
		case 236: K = IK_MouseWheelUp; break;
		case 237: K = IK_MouseWheelDown; break;
		default: return;
	}
	A = IST_Release;
	if (Action == 1)
		A = IST_Press;
	KeyEvent(K, A, 0);
}

// Test hook: mouse movement as WinDrv reports it (axis events), for the drawn cursor of fullscreen.
function SimAxis(float DX, float DY)
{
	bSimCursor = false;
	if (DX != 0)
		KeyEvent(IK_MouseX, IST_Axis, DX);
	if (DY != 0)
		KeyEvent(IK_MouseY, IST_Axis, DY);
}

// Test hook: the drawn cursor even where the Windows cursor is available (as in fullscreen).
function SimFullscreen()
{
	bUseWindowsCursor = false;
	SetWindowsCursor(true);
}

// --- rows --------------------------------------------------------------------------------------------
// CoopMenu: uniform rows, published while it draws.
function SetRows(Menu M, int N, float X, float Y, float W, float H, float Gap, float ValueX)
{
	local int i;

	RowMenu = M;
	RowFirst = 1;
	NumRows = Min(N, MAXR);
	for (i = 0; i < NumRows; i++)
	{
		RX[i] = X;
		RY[i] = Y + i * (H + Gap);
		RW[i] = W;
		RH[i] = H;
		RV[i] = ValueX;
		RowOff[i] = 0;
	}
}

function SetRow(int i, float ValueX, bool bOff)
{
	if (i < 0 || i >= NumRows)
		return;
	if (ValueX >= 0)
		RV[i] = ValueX;
	RowOff[i] = byte(bOff);
}

// The original menus: rows from the layout the menu computed while drawing this frame - menuWOT keeps
// every entry's screen position (MenuListPosX/Y[n], n = the entry's selection number); the width is
// the entry's text in the menu's own font. Option screens keep their VALUES in MenuList (the labels come
// from elsewhere in the menu's code) and draw the labels in the left column
// (LeftMenuListOffsetX) and the values in the right one (RightMenuListOffsetX = MenuListPosX[n]); their
// rows span both, the value side starting at the value column.
function MeasureOriginal(Canvas C, menuWOT M)
{
	local int i, n;
	local float XL, YL, Pad, ValW;
	local bool bValues;

	RowMenu = M;
	RowFirst = 1;
	NumRows = Min(M.MenuLength, MAXR - 1);
	if (NumRows <= 0)
		return;
	M.SetMenuListFont(C);
	bValues = HasValues(M);
	Pad = 6;
	C.StrLen("[2560x1440]  ", ValW, YL);
	ValW = FMax(ValW, 120);
	for (i = 0; i < NumRows; i++)
	{
		n = i + 1;
		C.StrLen(M.MenuList[n], XL, YL);
		RY[i] = M.MenuListPosY[n] - Pad * 0.5;
		RH[i] = FMax(YL, 10) + Pad;
		if (bValues)
		{
			RX[i] = M.LeftMenuListOffsetX - Pad;
			RV[i] = M.MenuListPosX[n] - Pad;
			RW[i] = M.MenuListPosX[n] + ValW - RX[i];
		}
		else
		{
			RX[i] = M.MenuListPosX[n] - Pad;
			RV[i] = 0;
			RW[i] = XL + Pad * 2;
		}
		RowOff[i] = byte(!bValues && M.MenuList[n] == "");	// option screens: MenuList holds the values (sliders: none)
	}
}

// Option screens: their entries sit in the label column and their values in the value column.
function bool HasValues(Menu M)
{
	local menuWOT W;

	W = menuWOT(M);
	return W != None && W.MenuLength > 0 && W.RightMenuListOffsetX > W.LeftMenuListOffsetX
		&& W.MenuListPosX[1] == W.RightMenuListOffsetX;
}

function UpdateHover()
{
	local int i;

	if (bWinCursor && Viewport != None)
	{
		if (Viewport.WindowsMouseX != MX || Viewport.WindowsMouseY != MY)
			bMoved = true;
		MX = Viewport.WindowsMouseX;
		MY = Viewport.WindowsMouseY;
	}
	Hover = 0;
	if (RowMenu == None || Viewport.Actor.myHUD.MainMenu != RowMenu)
		return;
	for (i = 0; i < NumRows; i++)
		if (MX >= RX[i] && MX <= RX[i] + RW[i] && MY >= RY[i] && MY <= RY[i] + RH[i])
			Hover = i + RowFirst;
}

// --- drawing -----------------------------------------------------------------------------------------
event PostRender(Canvas C)
{
	local Menu M;

	Super.PostRender(C);
	if (!bMenuMouse || !bPointer)
		return;
	CW = C.ClipX;
	CH = C.ClipY;
	M = Viewport.Actor.myHUD.MainMenu;
	if (M == None)
		return;
	if (CoopMenu(M) == None)
	{
		if (menuWOT(M) != None)
			MeasureOriginal(C, menuWOT(M));
		else
			NumRows = 0;
	}
	if (M != LoggedMenu)
	{
		LoggedMenu = M;
		LogLayout(M);
	}
	UpdateHover();
	if (bMoved && Hover > 0 && RowOff[Hover - RowFirst] == 0 && M == RowMenu)
		M.Selection = Hover;
	bMoved = false;
	if (bMouseDebug)
		DrawRows(C);
	if (!bWinCursor)
		DrawPointer(C);
}

function LogLayout(Menu M)
{
	local menuWOT W;
	local int i;
	local string L;

	W = menuWOT(M);
	Log("WOTMOD-COOP: mouse menu " $ string(M.Class) $ " rows=" $ NumRows $ " canvas=" $ int(CW) $ "x" $ int(CH));
	if (W == None)
		return;
	Log("WOTMOD-COOP: mouse layout spacing=" $ W.MenuListSpacingY $ " offsetX=" $ W.MenuListOffsetX $ " column=" $ int(W.CurrentListColumn)
		$ " values=" $ string(HasValues(M)) $ " length=" $ W.MenuLength);
	Log("WOTMOD-COOP: mouse layout left=" $ W.LeftMenuListOffsetX $ " centre=" $ W.CenterMenuListOffsetX $ " right=" $ W.RightMenuListOffsetX
		$ " offsetY=" $ W.MenuListOffsetY $ " centreY=" $ W.MenuListCenterOffsetY $ " title=" $ W.MenuTitleOffsetY $ " largefont=" $ string(W.bLargeFont));
	for (i = 0; i <= Min(W.MenuLength + 1, MAXR - 1); i++)
		L = L $ " [" $ i $ "]" $ W.MenuListPosX[i] $ "," $ W.MenuListPosY[i];
	Log("WOTMOD-COOP: mouse layout pos" $ L);
	L = "";
	for (i = 0; i < NumRows; i++)
		L = L $ " [" $ (i + RowFirst) $ "]" $ int(RX[i]) $ "," $ int(RY[i]) $ "," $ int(RW[i]) $ "x" $ int(RH[i]);
	Log("WOTMOD-COOP: mouse rows" $ L);
	L = "";
	for (i = 0; i <= Min(M.MenuLength, 23); i++)
		L = L $ " [" $ i $ "]" $ M.MenuList[i];
	Log("WOTMOD-COOP: mouse entries" $ L);
}

function DrawRows(Canvas C)
{
	local int i;

	C.Style = 3;
	for (i = 0; i < NumRows; i++)
	{
		if (i + RowFirst == Hover)
			class'CoopUI'.static.SetColor(C, 0.3, 1.0, 0.3, 0.35);
		else
			class'CoopUI'.static.SetColor(C, 1.0, 0.3, 0.3, 0.25);
		class'CoopUI'.static.Fill(C, RX[i], RY[i], RW[i], RH[i]);
		if (RV[i] > 0)
		{
			class'CoopUI'.static.SetColor(C, 0.3, 0.5, 1.0, 0.5);
			class'CoopUI'.static.Fill(C, RV[i], RY[i], 2, RH[i]);
		}
	}
	C.Style = 1;
}

function DrawPointer(Canvas C)
{
	local float S;

	S = FMax(0.75, C.ClipY / 1080.0);
	C.Style = 2;
	C.DrawColor.R = 255;
	C.DrawColor.G = 255;
	C.DrawColor.B = 255;
	C.SetPos(MX, MY);
	C.DrawTile(Texture'WoTCoop.UI.Cursor', 32 * S, 32 * S, 0, 0, 32, 32);
	C.Style = 1;
}

defaultproperties
{
	bMenuMouse=True
	bUseWindowsCursor=True
	CursorSpeed=1.0
}
