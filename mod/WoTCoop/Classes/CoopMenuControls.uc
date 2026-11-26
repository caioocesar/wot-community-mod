// Original work for the WheelOfTimeMod project (Milestone 4.6.1).
// Cooperative Survival > Controls: the third-person camera (its key and its settings) and the co-op keys that moved.
// The original game's Controls screen keeps the game's own actions; the co-op actions are bound here the same way
// (the engine's SET Input / KEYNAME / KEYBINDING), so the choice lands in the co-op user ini (WoTCoopUser.ini).
// A key entry: Enter (or a click) and then the new key; Escape cancels. Mouse buttons can be bound too, but the click
// that started the capture never binds itself (CoopConsole waits a moment before it forwards a button).
class CoopMenuControls extends CoopMenu config(User);

// the third-person camera's settings (read by CoopHUD.ShoulderCamera from this class's defaults)
var globalconfig bool bShoulderCamera;	// the co-op shoulder camera in third person (False: the engine's centred behind view)
var globalconfig float CamDistance;		// units behind the shoulder (60 .. 260)
var globalconfig int CamShoulder;		// 1 right, -1 left, 0 centred
var globalconfig float CamSmoothing;	// how fast the camera follows (1/s; higher = tighter, 0 = rigid)
var int CaptureEntry;
var string LastBound;
var string KeyCache[8];
var float KeyCacheAt;

function CoopHUD Hud()
{
	if (PlayerOwner == None)
		return None;
	return CoopHUD(PlayerOwner.myHUD);
}

// the instance's values become the class defaults (what the camera reads) and the co-op user ini
function Store()
{
	default.bShoulderCamera = bShoulderCamera;
	default.CamDistance = CamDistance;
	default.CamShoulder = CamShoulder;
	default.CamSmoothing = CamSmoothing;
	SaveConfig();
	if (Hud() != None)
		Hud().bCamInit = false;
}

function bool IsKeyEntry(int i)
{
	return i == 0 || i == 4 || i == 5;
}

function string CmdOf(int i)
{
	if (i == 0)
		return "ToggleCamera";
	if (i == 4)
		return "circle decline";
	if (i == 5)
		return "circle accept";
	return "";
}

// every key currently bound to Cmd (exact command), " / " separated
function string KeysFor(string Cmd)
{
	local int k;
	local string N, B, Out;

	for (k = 1; k < 255; k++)
	{
		N = PlayerOwner.ConsoleCommand("KEYNAME " $ k);
		if (N == "")
			continue;
		B = PlayerOwner.ConsoleCommand("KEYBINDING " $ N);
		if (B ~= Cmd)
		{
			if (Out != "")
				Out = Out $ " / ";
			Out = Out $ N;
		}
	}
	if (Out == "")
		return "(none)";
	return Out;
}

function string Value(int i)
{
	if (bCapturingKey && CaptureEntry == i)
		return "press a key...";
	if (IsKeyEntry(i))
	{
		if (KeyCacheAt <= 0 || PlayerOwner.Level.TimeSeconds - KeyCacheAt > 1.0 || KeyCache[i] == "")
		{
			KeyCacheAt = PlayerOwner.Level.TimeSeconds;
			KeyCache[0] = KeysFor(CmdOf(0));
			KeyCache[4] = KeysFor(CmdOf(4));
			KeyCache[5] = KeysFor(CmdOf(5));
		}
		return KeyCache[i];
	}
	switch (i)
	{
		case 1:
			return string(int(CamDistance));
		case 2:
			if (CamShoulder > 0)
				return "Right";
			if (CamShoulder < 0)
				return "Left";
			return "Centred";
		case 6:		// M4.7.1
			if (class'CoopHUD'.default.FireInput == 1)
				return "Separate keys";
			return "Tap: Fireball, hold: Stream";
		case 3:
			if (CamSmoothing <= 0)
				return "Off (rigid)";
			if (CamSmoothing <= 5)
				return "Soft";
			if (CamSmoothing <= 9)
				return "Medium";
			return "Tight";
	}
	return "";
}

function bool Change(int i, int Dir)
{
	switch (i)
	{
		case 1:
			CamDistance = FClamp(CamDistance + 20 * Dir, 60, 260);
			break;
		case 2:
			CamShoulder = Clamp(CamShoulder + Dir, -1, 1);
			break;
		case 3:
			if (Dir > 0)
			{
				if (CamSmoothing <= 0)
					CamSmoothing = 5;
				else if (CamSmoothing <= 5)
					CamSmoothing = 9;
				else
					CamSmoothing = 14;
			}
			else
			{
				if (CamSmoothing > 9)
					CamSmoothing = 9;
				else if (CamSmoothing > 5)
					CamSmoothing = 5;
				else
					CamSmoothing = 0;
			}
			break;
		case 6:
			SetFireInput(1 - class'CoopHUD'.default.FireInput);
			return true;
		default:
			return false;
	}
	Store();
	return true;
}

// M4.7.1: the Fire key's mode (CoopHUD.FireInput, kept in the co-op user ini)
function SetFireInput(byte M)
{
	class'CoopHUD'.default.FireInput = M;
	if (Hud() != None)
	{
		Hud().FireInput = M;
		Hud().SaveConfig();
	}
	if (M == 1)
		SetStatus("Fire: the Fire key pours the stream (press again to stop); the Fireball key (9) throws a Fireball.");
	else
		SetStatus("Fire: tap the Fire key for a Fireball, hold it to pour the Fire Stream.");
}

function Activate(int i)
{
	if (IsKeyEntry(i))
	{
		bCapturingKey = true;
		CaptureSince = PlayerOwner.Level.TimeSeconds;
		CaptureEntry = i;
		SetStatus("Press the new key for \"" $ Labels[i] $ "\" - Escape to cancel.");
		return;
	}
	if (i == 6)
	{
		Change(6, 1);
		return;
	}
	if (i == 7)
	{
		CamDistance = 140;
		CamShoulder = 1;
		CamSmoothing = 9;
		bShoulderCamera = true;
		Store();
		SetStatus("Camera settings restored.");
		return;
	}
	if (i == 1 || i == 2 || i == 3)
	{
		Change(i, 1);
		return;
	}
	if (i == 8)
		ExitMenu();
}

// While capturing, the next key press binds (the console sends every key here in the Menuing state).
function MenuProcessInput(byte KeyNum, byte ActionNum)
{
	local string N, Old;

	if (!bCapturingKey)
	{
		Super.MenuProcessInput(KeyNum, ActionNum);
		return;
	}
	if (ActionNum != 1)		// IST_Press
		return;
	bCapturingKey = false;
	if (KeyNum == 27)		// IK_Escape
	{
		SetStatus("Unchanged.");
		return;
	}
	N = PlayerOwner.ConsoleCommand("KEYNAME " $ KeyNum);
	if (N == "")
	{
		SetStatus("That key cannot be bound.", true);
		return;
	}
	Old = PlayerOwner.ConsoleCommand("KEYBINDING " $ N);
	Bind(N, CmdOf(CaptureEntry));
	if (Old != "" && !(Old ~= CmdOf(CaptureEntry)))
		SetStatus(N $ " now: " $ Labels[CaptureEntry] $ " (it was: " $ Old $ ").");
	else
		SetStatus(N $ " now: " $ Labels[CaptureEntry] $ ".");
	KeyCacheAt = 0;
	if (Hud() != None)
		Hud().bKeysScanned = false;		// the HUD's key labels (F1 panel, prompts) follow
}

// one key per co-op action: the previous key of this command is cleared
function Bind(string KeyName, string Cmd)
{
	local int k;
	local string N, B;

	for (k = 1; k < 255; k++)
	{
		N = PlayerOwner.ConsoleCommand("KEYNAME " $ k);
		if (N == "" || N == KeyName)
			continue;
		B = PlayerOwner.ConsoleCommand("KEYBINDING " $ N);
		if (B ~= Cmd)
			PlayerOwner.ConsoleCommand("SET Input " $ N);
	}
	PlayerOwner.ConsoleCommand("SET Input " $ KeyName $ " " $ Cmd);
	LastBound = KeyName $ "=" $ Cmd;
	Log("WOTMOD-COOP: controls bound " $ LastBound);
}

function ProcessMenuEscape()
{
	bCapturingKey = false;
}

defaultproperties
{
	bShoulderCamera=True
	CamDistance=140
	CamShoulder=1
	CamSmoothing=9.0
	Title="CONTROLS"
	Subtitle="Camera and co-op keys"
	Count=9
	Labels(0)="First / third person"
	Labels(1)="Camera distance"
	Labels(2)="Camera shoulder"
	Labels(3)="Camera smoothing"
	Labels(4)="Decline a link"
	Labels(5)="Accept a link"
	Labels(6)="Fire key"
	Labels(7)="Restore camera defaults"
	Labels(8)="Back"
	Helps(0)="The key that switches between your own eyes and the camera behind you. Enter, then the new key."
	Helps(1)="How far behind you the third-person camera sits (it moves in by itself near walls)."
	Helps(2)="Which shoulder the camera looks over - or straight behind you."
	Helps(3)="How softly the camera follows you. Off: rigid."
	Helps(4)="Decline an offer to link (was V before the camera key; now N by default)."
	Helps(5)="Accept an offer to link."
	Helps(6)="Tap the Fire key (6) for a Fireball and hold it for the Fire Stream - or separate keys: 6 the stream, 9 the Fireball."
	Helps(7)="Distance 140, right shoulder, medium smoothing."
	Helps(8)="Return to Cooperative Survival. The other weave keys are listed with F1 in play."
}
