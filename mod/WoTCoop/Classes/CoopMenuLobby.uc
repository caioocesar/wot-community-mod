// Original work for the WheelOfTimeMod project (Milestone 4, Track A3/A4).
// The four-player lobby, shown in the level while the co-op game is in its lobby phase. Everything
// shown is replicated server state (CoopState, ChannelerInfo); every change is a request the
// server validates (ChannelerInfo.Server*): a player changes only their own source and readiness,
// the host changes difficulty/waves and starts the defence once everyone is ready.
class CoopMenuLobby extends CoopMenu;

var CoopState Coop;
var ChannelerInfo Mine;

function FindState()
{
	local ChannelerInfo C;

	if (Coop == None)
		foreach AllActors(class'CoopState', Coop)
			break;
	if (Mine == None || Mine.bDeleteMe)
		foreach AllActors(class'ChannelerInfo', C)
			if (C.Owner == PlayerOwner)
				Mine = C;
}

function bool IsHost()
{
	return Mine != None && Mine.bHost;
}

function int Players()
{
	local ChannelerInfo C;
	local int n;

	foreach AllActors(class'ChannelerInfo', C)
		if (!C.bDeleteMe)
			n++;
	return n;
}

function bool AllReady()
{
	return Coop != None && Coop.ReadyCount >= Players() && Players() > 0;
}

function string Value(int i)
{
	FindState();
	if (Mine == None || Coop == None)
		return "";
	switch (i)
	{
		case 0: return SourceLabel(Mine.Source);
		case 1:
			if (Mine.bReady)
				return "Ready";
			return "Not ready";
		case 2: return DifficultyLabel(Coop.Difficulty);
		case 3: return string(Coop.TotalWaves);
		case 4:
			if (Coop.bMashadar)
				return "In the last wave";
			return "Off";
		case 5: return Coop.ReadyCount $ " / " $ Players() $ " ready";
	}
	return "";
}

function bool Enabled(int i)
{
	FindState();
	if (i >= 2 && i <= 4)
		return IsHost();
	if (i == 5)
		return IsHost() && AllReady();
	return true;
}

function bool Change(int i, int Dir)
{
	FindState();
	if (Mine == None)
		return false;
	switch (i)
	{
		case 0: Mine.ServerSetSource(3 - Mine.Source); return true;
		case 1: Mine.ServerSetReady(!Mine.bReady); return true;
		case 2: Mine.ServerLobbyOption('Difficulty', Dir); return true;
		case 3: Mine.ServerLobbyOption('Waves', Dir); return true;
		case 4: Mine.ServerLobbyOption('Mashadar', Dir); return true;
	}
	return false;
}

function Activate(int i)
{
	FindState();
	if (i <= 4)
		Change(i, 1);
	else if (i == 5 && Mine != None)
		Mine.ServerLobbyStart();
	else if (i == 6)
		ExitMenu();
	else if (i == 7)
		PlayerOwner.ConsoleCommand("disconnect");
}

function MenuTick(float DeltaTime)
{
	Super.MenuTick(DeltaTime);
	FindState();
	if (Coop != None && Coop.Phase != 5)
		ExitMenu();
}

// Four player cards: emblem, name, host mark, readiness; then the match settings.
function float DrawHeader(Canvas C, float Y)
{
	local ChannelerInfo L[4], Ch;
	local int n, i;
	local float CW, CardH, X0, X, CX;
	local string T;

	FindState();
	foreach AllActors(class'ChannelerInfo', Ch)
		if (n < 4 && !Ch.bDeleteMe)
			L[n++] = Ch;
	CW = 240 * S;
	CardH = 214 * S;
	CX = C.ClipX * 0.5;
	X0 = CX - (4 * CW + 3 * 16 * S) * 0.5;
	for (i = 0; i < 4; i++)
	{
		X = X0 + i * (CW + 16 * S);
		class'CoopUI'.static.Panel(C, X, Y, CW, CardH, S, 0.75);
		if (i >= n)
		{
			class'CoopUI'.static.SetColor(C, 0.55, 0.54, 0.52);
			class'CoopUI'.static.Text(C, "Open slot", X + CW * 0.5, Y + CardH * 0.38, 24 * S, false, 1);
			continue;
		}
		Ch = L[i];
		class'CoopUI'.static.SourceColor(C, Ch.Source, 0.45);
		class'CoopUI'.static.Glow(C, X + CW * 0.5, Y + 60 * S, 120 * S);
		class'CoopUI'.static.SourceColor(C, Ch.Source, 1.0);
		if (Ch.Source == 1)
			class'CoopUI'.static.Icon(C, 14, X + CW * 0.5 - 34 * S, Y + 26 * S, 68 * S);
		else
			class'CoopUI'.static.Icon(C, 15, X + CW * 0.5 - 34 * S, Y + 26 * S, 68 * S);
		if (Ch == Mine)
			class'CoopUI'.static.SetColor(C, 1.0, 0.97, 0.90);
		else
			class'CoopUI'.static.SetColor(C, 0.88, 0.86, 0.82);
		T = class'CoopUI'.static.FitText(Ch.PlayerName, 26 * S, false, CW - 24 * S);
		class'CoopUI'.static.Text(C, T, X + CW * 0.5, Y + 100 * S, 26 * S, false, 1);
		class'CoopUI'.static.SetColor(C, 0.74, 0.73, 0.70);
		class'CoopUI'.static.Text(C, Caps(SourceLabel(Ch.Source)), X + CW * 0.5, Y + 134 * S, 20 * S, true, 1, 0, 1);
		if (Ch.bReady)
		{
			class'CoopUI'.static.SetColor(C, 0.70, 0.92, 0.70);
			class'CoopUI'.static.Icon(C, 11, X + 22 * S, Y + CardH - 48 * S, 28 * S);
			class'CoopUI'.static.Text(C, "Ready", X + 54 * S, Y + CardH - 46 * S, 22 * S, false);
		}
		else
		{
			class'CoopUI'.static.SetColor(C, 0.70, 0.66, 0.62);
			class'CoopUI'.static.Text(C, "Not ready", X + 24 * S, Y + CardH - 46 * S, 22 * S, false);
		}
		if (Ch.bHost)
		{
			class'CoopUI'.static.SetColor(C, 0.95, 0.88, 0.70);
			class'CoopUI'.static.Icon(C, 9, X + CW - 52 * S, Y + CardH - 52 * S, 30 * S);
		}
	}
	if (Coop != None)
	{
		class'CoopUI'.static.SetColor(C, 0.84, 0.83, 0.80);
		T = Coop.MapTitle $ "   -   " $ DifficultyLabel(Coop.Difficulty) $ "   -   " $ Coop.TotalWaves $ " waves   -   host: " $ Coop.HostName;
		class'CoopUI'.static.Text(C, T, CX, Y + CardH + 14 * S, 24 * S, false, 1);
		// M4.1 A4: why the defence cannot start yet, and the last arrival/departure
		T = StartStatus();
		if (AllReady())
			class'CoopUI'.static.SetColor(C, 0.72, 0.92, 0.72);
		else
			class'CoopUI'.static.SetColor(C, 0.98, 0.78, 0.55);
		class'CoopUI'.static.Text(C, T, CX, Y + CardH + 46 * S, 24 * S, true, 1, 0, 1);
		if (Coop.LastEvent != "")
		{
			class'CoopUI'.static.SetColor(C, 0.70, 0.69, 0.66);
			class'CoopUI'.static.Text(C, Coop.LastEvent, CX, Y + CardH + 78 * S, 20 * S, false, 1);
		}
	}
	return Y + CardH + 112 * S;
}

function string StartStatus()
{
	local ChannelerInfo Ch;
	local int n;
	local string W;

	foreach AllActors(class'ChannelerInfo', Ch)
		if (!Ch.bDeleteMe)
		{
			n++;
			if (!Ch.bReady)
			{
				if (W != "")
					W = W $ ", ";
				W = W $ Ch.PlayerName;
			}
		}
	if (n == 0)
		return "Waiting for the defenders...";
	if (W != "")
		return "Cannot start yet - not ready: " $ W;
	if (IsHost())
		return "Everyone is ready - start the defence when you wish";
	return "Everyone is ready - waiting for " $ Coop.HostName $ " (host) to start";
}

defaultproperties
{
	Title="THE DEFENDERS GATHER"
	Subtitle="Choose your half of the Power and ready up. The host starts the defence."
	Count=8
	Labels(0)="Your channeler"
	Labels(1)="Ready"
	Labels(2)="Difficulty"
	Labels(3)="Waves"
	Labels(4)="Mashadar"
	Labels(5)="Start the defence"
	Labels(6)="Walk the ruins"
	Labels(7)="Leave the game"
	Helps(0)="Saidin (men) or saidar (women): your rules, your weaves' light."
	Helps(1)="Tell the others you are ready to fight."
	Helps(2)="The host chooses: fewer, gentler Shadowspawn - or more, and they hit harder."
	Helps(3)="The host chooses how many waves stand between you and the dawn."
	Helps(4)="The host chooses whether the living mist hunts the defenders in the last wave."
	Helps(5)="The host starts once everyone is ready."
	Helps(6)="Close this screen and look around; F2 brings it back."
	Helps(7)="Disconnect and return to the main menu."
}
