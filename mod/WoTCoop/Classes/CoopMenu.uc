// Original work for the WheelOfTimeMod project (Milestone 4, Track A).
// Base of the Cooperative Survival screens. Navigation and input are the game's own menu system
// (WOT.menuLong <- Engine.Menu: Up/Down select, Left/Right change a value, Enter, Escape, typing
// through the console's MenuTyping state); the drawing is ours (CoopUI art and fonts), so the
// screens match the co-op HUD and scale from 1280x720 to 2560x1440. M4.6: the mouse comes from
// CoopConsole (hover selects, click activates or changes a value, right click goes back); the rows
// are published to it while the screen draws, so the hit boxes are exactly the drawn entries.
// Subclasses fill Labels[]/Helps[] and implement Value(), Change() and Activate().
class CoopMenu extends menuLong abstract config(User);

var string Title, Subtitle;
var string Labels[16], Helps[16];
var int Count;
var float S, EntryX, EntryY, EntryW, EntryH, EntryGap;
var string Status;
var float StatusT;
var bool bStatusError;
var float Age;
var bool bCapturingKey;		// M4.6.1 (CoopMenuControls): the next key press binds; CoopConsole forwards mouse buttons
var float CaptureSince;

// --- subclass interface ------------------------------------------------------------------------
function string Value(int i)
{
	return "";
}

function bool Change(int i, int Dir)
{
	return false;
}

function Activate(int i)
{
}

function bool Enabled(int i)
{
	return true;
}

// Extra drawing above the entry list (player cards, emblems, results ...). Returns the y where
// the entry list starts.
function float DrawHeader(Canvas C, float Y)
{
	return Y;
}

// --- Engine.Menu glue ---------------------------------------------------------------------------
function PostBeginPlay()
{
	Super.PostBeginPlay();
	MenuLength = Count;
	Selection = FirstEnabled();
}

function int FirstEnabled()
{
	local int i;

	for (i = 0; i < Count; i++)
		if (Enabled(i))
			return i + 1;
	return 1;
}

function bool ProcessLeft()
{
	if (Selection >= 1 && Selection <= Count && Enabled(Selection - 1) && Change(Selection - 1, -1))
	{
		PlayModifySound();
		return true;
	}
	return false;
}

function bool ProcessRight()
{
	if (Selection >= 1 && Selection <= Count && Enabled(Selection - 1) && Change(Selection - 1, 1))
	{
		PlayModifySound();
		return true;
	}
	return false;
}

function bool ProcessSelection()
{
	if (Selection < 1 || Selection > Count || !Enabled(Selection - 1))
		return false;
	PlaySelectSound();
	Activate(Selection - 1);
	return true;
}

function MenuProcessInput(byte KeyNum, byte ActionNum)
{
	Super.MenuProcessInput(KeyNum, ActionNum);
	// skip disabled entries when moving with the keyboard
	if (Selection >= 1 && Selection <= Count && !Enabled(Selection - 1))
		SkipDisabled(KeyNum);
}

// M4.6: a click from CoopConsole on entry i. On an entry with a value, a click on the value changes it
// (its left part: back one step, as Left), elsewhere it acts like Enter. Text fields, actions and
// toggles keep their keyboard behaviour (Activate).
function MouseClick(int i, bool bOnValue, bool bLeftPart)
{
	local int Dir;

	if (i < 0 || i >= Count || !Enabled(i))
		return;
	Selection = i + 1;
	Dir = 1;
	if (bOnValue && bLeftPart)
		Dir = -1;
	if (bOnValue && Change(i, Dir))
	{
		PlayModifySound();
		return;
	}
	ProcessSelection();
}

function CoopConsole MouseConsole()
{
	if (PlayerOwner == None || PlayerOwner.Player == None)
		return None;
	return CoopConsole(PlayerOwner.Player.Console);
}

function bool MouseOwnsSelection()
{
	local CoopConsole K;

	K = MouseConsole();
	return K != None && K.Hover > 0;
}

function SkipDisabled(byte KeyNum)
{
	local int n, Dir;

	Dir = 1;
	if (KeyNum == 38)		// IK_Up
		Dir = -1;
	for (n = 0; n < Count && !Enabled(Selection - 1); n++)
	{
		Selection += Dir;
		if (Selection < 1)
			Selection = Count;
		if (Selection > Count)
			Selection = 1;
	}
}

function SetStatus(string T, optional bool bError)
{
	Status = T;
	bStatusError = bError;
	StatusT = 6.0;
}

function MenuTick(float DeltaTime)
{
	Super.MenuTick(DeltaTime);
	Age += DeltaTime;
	if (Age < 0.6 && Selection != FirstEnabled() && !MouseOwnsSelection())
		Selection = FirstEnabled();
	StatusT = FMax(0, StatusT - DeltaTime);
}

function Menu OpenChild(class<Menu> MenuClass)
{
	local Menu M;

	M = Spawn(MenuClass, Owner);
	HUD(Owner).MainMenu = M;
	M.ParentMenu = self;
	M.PlayerOwner = PlayerOwner;
	return M;
}

// --- drawing --------------------------------------------------------------------------------------
function DrawMenu(Canvas C)
{
	local float W, X, Y, CX, PanelH;
	local int i;

	S = FMax(0.6, C.ClipY / 1080.0);
	C.bNoSmooth = false;
	class'CoopUI'.static.Shade(C, 0, 0, C.ClipX, C.ClipY, 0.45);
	W = FMin(980 * S, C.ClipX - 40 * S);
	X = (C.ClipX - W) * 0.5;
	CX = C.ClipX * 0.5;
	Y = 60 * S;
	// title
	class'CoopUI'.static.SetColor(C, 0.96, 0.92, 0.84);
	class'CoopUI'.static.Text(C, Title, CX, Y, 56 * S, true, 1, 0, 3);
	class'CoopUI'.static.Divider(C, CX, Y + 76 * S, 640 * S, S, 0.9);
	if (Subtitle != "")
	{
		class'CoopUI'.static.SetColor(C, 0.80, 0.79, 0.76);
		class'CoopUI'.static.Text(C, Subtitle, CX, Y + 92 * S, 26 * S, false, 1);
	}
	Y = DrawHeader(C, Y + 140 * S);
	// entries
	EntryH = 54 * S;
	EntryGap = 8 * S;
	EntryW = FMin(760 * S, W);
	EntryX = CX - EntryW * 0.5;
	EntryY = Y;
	PanelH = Count * (EntryH + EntryGap) + 30 * S;
	class'CoopUI'.static.Panel(C, EntryX - 30 * S, EntryY - 18 * S, EntryW + 60 * S, PanelH, S, 0.7);
	PublishRows(C);
	for (i = 0; i < Count; i++)
		DrawEntry(C, i, EntryX, EntryY + i * (EntryH + EntryGap), EntryW, EntryH);
	Y = EntryY + PanelH;
	// help of the selected entry, status line
	if (Selection >= 1 && Selection <= Count && Helps[Selection - 1] != "")
	{
		class'CoopUI'.static.SetColor(C, 0.78, 0.77, 0.74);
		class'CoopUI'.static.Text(C, Helps[Selection - 1], CX, Y + 8 * S, 24 * S, false, 1);
	}
	if (StatusT > 0 && Status != "")
	{
		if (bStatusError)
			class'CoopUI'.static.SetColor(C, 0.95, 0.50, 0.42, FMin(1, StatusT));
		else
			class'CoopUI'.static.SetColor(C, 0.92, 0.90, 0.84, FMin(1, StatusT));
		class'CoopUI'.static.Text(C, Status, CX, Y + 46 * S, 26 * S, false, 1, 1);
	}
	class'CoopUI'.static.SetColor(C, 0.62, 0.61, 0.58);
	if (MouseConsole() != None)
		class'CoopUI'.static.Text(C, "Mouse: point and click     Right click: back     Keys: Up/Down  Left/Right  Enter  Esc",
			CX, C.ClipY - 46 * S, 20 * S, false, 1);
	else
		class'CoopUI'.static.Text(C, "Up/Down: choose     Left/Right: change     Enter: confirm     Esc: back",
			CX, C.ClipY - 46 * S, 20 * S, false, 1);
	C.Style = 1;
}

function DrawEntry(Canvas C, int i, float X, float Y, float W, float H)
{
	local bool bSel, bOn;
	local string V;
	local float K;

	bSel = Selection == i + 1;
	bOn = Enabled(i);
	if (bSel)
	{
		class'CoopUI'.static.SetColor(C, 1.0, 0.95, 0.86, 0.10 + 0.04 * Sin(Age * 3.0));
		class'CoopUI'.static.Fill(C, X, Y, W, H);
		class'CoopUI'.static.SetColor(C, 1.0, 0.95, 0.86, 0.7);
		class'CoopUI'.static.Fill(C, X, Y + H - 2 * S, W, 2 * S);
		class'CoopUI'.static.Fill(C, X, Y, 3 * S, H);
	}
	if (!bOn)
		K = 0.4;
	else if (bSel)
		K = 1.0;
	else
		K = 0.78;
	V = Value(i);
	class'CoopUI'.static.SetColor(C, 0.97, 0.93, 0.86, K);
	if (V == "")
		class'CoopUI'.static.Text(C, Labels[i], X + W * 0.5, Y + H * 0.18, 30 * S, true, 1, 0, 1);
	else
	{
		class'CoopUI'.static.Text(C, Labels[i], X + 24 * S, Y + H * 0.18, 28 * S, true, 0, 0, 1);
		class'CoopUI'.static.SetColor(C, 1.0, 0.98, 0.94, K);
		if (bSel && bOn)
			V = "<  " $ V $ "  >";
		class'CoopUI'.static.Text(C, V, X + W - 24 * S, Y + H * 0.16, 30 * S, false, 2);
	}
}

// M4.6: the rows as drawn, for the mouse (CoopConsole hit-tests them; the value part starts at the
// right half of an entry that shows a value).
function PublishRows(Canvas C)
{
	local CoopConsole K;
	local int i;

	K = MouseConsole();
	if (K == None)
		return;
	K.SetRows(self, Count, EntryX, EntryY, EntryW, EntryH, EntryGap, 0);
	for (i = 0; i < Count; i++)
	{
		if (Value(i) != "")
			K.SetRow(i, EntryX + EntryW * 0.45, !Enabled(i));
		else
			K.SetRow(i, -1, !Enabled(i));
	}
}

// --- shared helpers ---------------------------------------------------------------------------------
static function string SourceLabel(byte Source)
{
	if (Source == 1)
		return "Saidin";
	return "Saidar";
}

static function string ClassForSource(byte Source)
{
	if (Source == 1)
		return "WOTPawns.Forsaken";		// the game's male channeler model
	return "WOTPawns.AesSedai";
}

static function string DifficultyLabel(int D)
{
	switch (D)
	{
		case 0: return "Easy";
		case 2: return "Hard";
	}
	return "Normal";
}

defaultproperties
{
}
