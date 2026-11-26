// Original work for the WheelOfTimeMod project (Milestone 4, Track A1/D3).
// End of a match: the outcome and every channeler's record (replicated ChannelerInfo stats);
// the host chooses to fight again with the same settings or to return to the lobby.
class CoopMenuResults extends CoopMenuLobby;

function string Value(int i)
{
	return "";
}

function bool Enabled(int i)
{
	FindState();
	if (i <= 1)
		return IsHost();
	return true;
}

function bool Change(int i, int Dir)
{
	return false;
}

function Activate(int i)
{
	FindState();
	if (i == 0 && Mine != None)
		Mine.ServerAfterMatch(1);
	else if (i == 1 && Mine != None)
		Mine.ServerAfterMatch(2);
	else if (i == 2)
		ExitMenu();
	else if (i == 3)
		PlayerOwner.ConsoleCommand("disconnect");
}

static function string WavesText(int N)
{
	if (N == 1)
		return "1 wave";
	return N $ " waves";
}

function MenuTick(float DeltaTime)
{
	Super(CoopMenu).MenuTick(DeltaTime);
	FindState();
	if (Coop != None && Coop.Phase != 3 && Coop.Phase != 4)
		ExitMenu();
}

function float DrawHeader(Canvas C, float Y)
{
	local ChannelerInfo L[4], Ch;
	local int n, i;
	local float W, X, CX, RowH, Col[6];

	FindState();
	CX = C.ClipX * 0.5;
	if (Coop != None)
	{
		if (Coop.Phase == 3)
		{
			class'CoopUI'.static.SetColor(C, 1.0, 0.94, 0.82);
			class'CoopUI'.static.Text(C, "VICTORY - dawn over Aridhol, " $ WavesText(Coop.TotalWaves) $ " repelled", CX, Y - 30 * S, 30 * S, true, 1);
		}
		else
		{
			class'CoopUI'.static.SetColor(C, 0.92, 0.50, 0.42);
			class'CoopUI'.static.Text(C, "DEFEAT - wave " $ Coop.Wave $ " of " $ Coop.TotalWaves, CX, Y - 30 * S, 30 * S, true, 1);
		}
	}
	foreach AllActors(class'ChannelerInfo', Ch)
		if (n < 4 && !Ch.bDeleteMe)
			L[n++] = Ch;
	W = FMin(1180 * S, C.ClipX - 40 * S);
	X = CX - W * 0.5;
	RowH = 44 * S;
	Y += 20 * S;
	class'CoopUI'.static.Panel(C, X, Y, W, (n + 1) * RowH + 30 * S, S, 0.7);
	Col[0] = X + 30 * S;
	Col[1] = X + W * 0.40;
	Col[2] = X + W * 0.52;
	Col[3] = X + W * 0.67;
	Col[4] = X + W * 0.80;
	Col[5] = X + W * 0.91;
	class'CoopUI'.static.SetColor(C, 0.80, 0.78, 0.74);
	class'CoopUI'.static.Text(C, "CHANNELER", Col[0], Y + 16 * S, 20 * S, true);
	class'CoopUI'.static.Text(C, "KILLS", Col[1], Y + 16 * S, 20 * S, true, 1);
	class'CoopUI'.static.Text(C, "DAMAGE", Col[2], Y + 16 * S, 20 * S, true, 1);
	class'CoopUI'.static.Text(C, "TURNED ASIDE", Col[3], Y + 16 * S, 20 * S, true, 1);
	class'CoopUI'.static.Text(C, "FALLS", Col[4], Y + 16 * S, 20 * S, true, 1);
	class'CoopUI'.static.Text(C, "WEAVES", Col[5], Y + 16 * S, 20 * S, true, 1);
	for (i = 0; i < n; i++)
	{
		Ch = L[i];
		class'CoopUI'.static.SourceColor(C, Ch.Source, 1.0);
		if (Ch.Source == 1)
			class'CoopUI'.static.Icon(C, 14, Col[0], Y + (i + 1) * RowH + 12 * S, 32 * S);
		else
			class'CoopUI'.static.Icon(C, 15, Col[0], Y + (i + 1) * RowH + 12 * S, 32 * S);
		if (Ch == Mine)
			class'CoopUI'.static.SetColor(C, 1.0, 0.97, 0.90);
		else
			class'CoopUI'.static.SetColor(C, 0.88, 0.86, 0.82);
		class'CoopUI'.static.Text(C, class'CoopUI'.static.FitText(Ch.PlayerName, 26 * S, false, W * 0.3), Col[0] + 42 * S, Y + (i + 1) * RowH + 14 * S, 26 * S, false);
		class'CoopUI'.static.Text(C, string(Ch.StatKills), Col[1], Y + (i + 1) * RowH + 14 * S, 26 * S, false, 1);
		class'CoopUI'.static.Text(C, string(Ch.StatDamage), Col[2], Y + (i + 1) * RowH + 14 * S, 26 * S, false, 1);
		class'CoopUI'.static.Text(C, string(Ch.StatAbsorbed), Col[3], Y + (i + 1) * RowH + 14 * S, 26 * S, false, 1);
		class'CoopUI'.static.Text(C, string(Ch.StatDeaths), Col[4], Y + (i + 1) * RowH + 14 * S, 26 * S, false, 1);
		class'CoopUI'.static.Text(C, string(Ch.Casts), Col[5], Y + (i + 1) * RowH + 14 * S, 26 * S, false, 1);
	}
	if (!IsHost())
	{
		class'CoopUI'.static.SetColor(C, 0.74, 0.73, 0.70);
		class'CoopUI'.static.Text(C, "The host decides what comes next.", CX, Y + (n + 1) * RowH + 40 * S, 24 * S, false, 1);
	}
	return Y + (n + 1) * RowH + 90 * S;
}

defaultproperties
{
	Title="THE NIGHT IS OVER"
	Subtitle=""
	Count=4
	Labels(0)="Fight again"
	Labels(1)="Return to the lobby"
	Labels(2)="Close"
	Labels(3)="Leave the game"
	Helps(0)="Same players, same settings: the night starts again."
	Helps(1)="Back to the lobby to change sources, difficulty or waves."
	Helps(2)="Close this screen; F2 brings it back."
	Helps(3)="Disconnect and return to the main menu."
}
