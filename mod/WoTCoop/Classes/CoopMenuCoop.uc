// Original work for the WheelOfTimeMod project (Milestone 4, Track A1/A2/A4).
// "Cooperative Survival" screen of the main menu: host or join a game, choose the half of the One
// Power your channeler touches (saidin / saidar) and your name. The choices are remembered
// (User.ini of the co-op profile) and sent with the host/join URL; the server applies them.
class CoopMenuCoop extends CoopMenu config(User);

var config byte PreferredSource;	// 1 saidin, 2 saidar (0 = not chosen yet -> saidar)
var config string LastAddress;
var config int HostDifficulty, HostWaves, HostPlayers, HostMashadar;
var bool bTypingName;
var string TypedName;

function PostBeginPlay()
{
	Super.PostBeginPlay();
	if (PreferredSource == 0)
		PreferredSource = 2;
}

function byte Src()
{
	if (PreferredSource == 1)
		return 1;
	return 2;
}

function string PlayerName()
{
	if (PlayerOwner != None && PlayerOwner.PlayerReplicationInfo != None)
		return PlayerOwner.PlayerReplicationInfo.PlayerName;
	return "Player";
}

function string Value(int i)
{
	if (i == 2)
		return SourceLabel(Src());
	if (i == 3)
	{
		if (bTypingName)
			return TypedName $ "_";
		return PlayerName();
	}
	return "";
}

function bool Change(int i, int Dir)
{
	if (i == 2)
	{
		PreferredSource = 3 - Src();
		SaveConfig();
		return true;
	}
	return false;
}

function Activate(int i)
{
	switch (i)
	{
		case 0:
			OpenChild(class'CoopMenuHost');
			break;
		case 1:
			OpenChild(class'CoopMenuJoin');
			break;
		case 2:
			Change(2, 1);
			break;
		case 3:
			bTypingName = true;
			TypedName = "";
			PlayerOwner.Player.Console.GotoState('MenuTyping');
			break;
		case 4:
			OpenChild(class'CoopMenuControls');	// M4.6.1
			break;
		case 5:
			ExitMenu();
			break;
	}
}

function ProcessMenuUpdate(coerce string InputString)
{
	if (bTypingName)
		TypedName = Left(InputString, 20);
}

function ProcessMenuInput(coerce string InputString)
{
	if (!bTypingName)
		return;
	bTypingName = false;
	InputString = Left(InputString, 20);
	if (InputString != "")
	{
		PlayerOwner.ConsoleCommand("SetName " $ InputString);
		PlayerOwner.UpdateURL("Name", InputString, true);
		SetStatus("Your name is now " $ InputString $ ".");
	}
}

function ProcessMenuEscape()
{
	bTypingName = false;
}

// The two halves of the One Power: emblem, name, a line each; the chosen one is lit.
function float DrawHeader(Canvas C, float Y)
{
	local float CX, IS, X1, X2, K1, K2;

	CX = C.ClipX * 0.5;
	IS = 104 * S;
	X1 = CX - 250 * S;
	X2 = CX + 250 * S;
	if (Src() == 1)
	{
		K1 = 1.0;
		K2 = 0.35;
	}
	else
	{
		K1 = 0.35;
		K2 = 1.0;
	}
	class'CoopUI'.static.SourceColor(C, 1, K1 * 0.5);
	class'CoopUI'.static.Glow(C, X1, Y + IS * 0.5, IS * 2.0 * K1);
	class'CoopUI'.static.SourceColor(C, 1, K1);
	class'CoopUI'.static.Icon(C, 14, X1 - IS * 0.5, Y, IS);
	class'CoopUI'.static.Text(C, "SAIDIN", X1, Y + IS + 6 * S, 34 * S, true, 1, 0, 2);
	class'CoopUI'.static.SetColor(C, 0.82, 0.80, 0.76, K1);
	class'CoopUI'.static.Text(C, "The male half. Warm white, turbulent;", X1, Y + IS + 48 * S, 22 * S, false, 1);
	class'CoopUI'.static.Text(C, "seized and mastered.", X1, Y + IS + 74 * S, 22 * S, false, 1);
	class'CoopUI'.static.SourceColor(C, 2, K2 * 0.5);
	class'CoopUI'.static.Glow(C, X2, Y + IS * 0.5, IS * 2.0 * K2);
	class'CoopUI'.static.SourceColor(C, 2, K2);
	class'CoopUI'.static.Icon(C, 15, X2 - IS * 0.5, Y, IS);
	class'CoopUI'.static.Text(C, "SAIDAR", X2, Y + IS + 6 * S, 34 * S, true, 1, 0, 2);
	class'CoopUI'.static.SetColor(C, 0.82, 0.80, 0.76, K2);
	class'CoopUI'.static.Text(C, "The female half. Neutral white, flowing;", X2, Y + IS + 48 * S, 22 * S, false, 1);
	class'CoopUI'.static.Text(C, "embraced in surrender.", X2, Y + IS + 74 * S, 22 * S, false, 1);
	return Y + IS + 130 * S;
}

defaultproperties
{
	Title="COOPERATIVE SURVIVAL"
	Subtitle="Up to four channelers hold the ruins of Aridhol against the Shadowspawn."
	Count=6
	Labels(0)="Host a game"
	Labels(1)="Join a game"
	Labels(2)="Your channeler"
	Labels(3)="Your name"
	Labels(4)="Controls"
	Labels(5)="Back"
	Helps(0)="Open a lobby on this computer; friends on your local network join it."
	Helps(1)="Connect to a lobby by its address (local network or direct IP)."
	Helps(2)="Men touch saidin, women saidar. The half you choose sets your rules and your light."
	Helps(3)="Press Enter, type a name, Enter again."
	Helps(4)="Third-person camera (key V) and its settings; co-op keys."
	Helps(5)="Return to the main menu."
	HostDifficulty=1
	HostWaves=5
	HostPlayers=4
	HostMashadar=1
}
