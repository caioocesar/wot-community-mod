// Original work for the WheelOfTimeMod project (Milestone 4.8).
// The choice of an in-run upgrade between waves (CoopUpgrades): the three offers of this channeler, each with what it
// does and how many times it is already taken, and "decide later". Mouse (hover, click) and keyboard (Up/Down, Enter,
// 1/2/3) as every co-op screen; the game keeps running behind it (nothing pauses in Cooperative Survival). It closes
// itself when the wave starts; an offer not taken stays open until the next wave begins (then it lapses).
class CoopMenuUpgrade extends CoopMenu;

var ChannelerInfo Mine;
var CoopState Coop;
var byte SeenSerial;

function FindState()
{
	local ChannelerInfo C;

	// M4.8 fix: PostBeginPlay (CoopMenu.FirstEnabled -> Enabled -> Row) runs before the HUD sets PlayerOwner, and an
	// iterator on None is fatal in this engine (the game closed the moment the screen opened after a wave)
	if (PlayerOwner == None)
		return;
	if (Coop == None)
		foreach PlayerOwner.AllActors(class'CoopState', Coop)
			break;
	if (Mine == None)
		foreach PlayerOwner.AllActors(class'ChannelerInfo', C)
			if (C.Owner == PlayerOwner)
				Mine = C;
}

function int Row(int i)
{
	FindState();
	if (Mine == None || i < 0 || i > 2)
		return -1;
	return Mine.Offer[i] - 1;
}

function string Value(int i)
{
	local int R;

	R = Row(i);
	if (i <= 2 && R >= 0)
		return class'CoopUpgrades'.static.Category(R) $ "  (" $ Mine.UpStacks[R] $ "/" $ class'CoopUpgrades'.default.MaxStacks[R] $ ")";
	return "";
}

function bool Enabled(int i)
{
	if (i <= 2)
		return Row(i) >= 0;
	return true;
}

function Activate(int i)
{
	FindState();
	if (i <= 2 && Row(i) >= 0 && Mine != None)
	{
		Mine.ServerChooseUpgrade(i);
		SetStatus(class'CoopUpgrades'.static.Title(Row(i)) $ " taken.");
		ExitMenu();
		return;
	}
	ExitMenu();
}

function MenuProcessInput(byte KeyNum, byte ActionNum)
{
	if (ActionNum == 1 && KeyNum >= 49 && KeyNum <= 51)		// IK_1 .. IK_3: the offer by its number
	{
		Selection = KeyNum - 48;
		ProcessSelection();
		return;
	}
	Super.MenuProcessInput(KeyNum, ActionNum);
}

function MenuTick(float DeltaTime)
{
	local int i;

	Super.MenuTick(DeltaTime);
	FindState();
	for (i = 0; i < 3; i++)
	{
		Labels[i] = (i + 1) $ "  " $ class'CoopUpgrades'.static.Title(Row(i));
		Helps[i] = class'CoopUpgrades'.static.Desc(Row(i));
	}
	if (Coop != None && Coop.Phase != 2)
		ExitMenu();		// the wave begins: back to the fight
	if (Mine != None && !Mine.HasOffer())
		ExitMenu();
}

function float DrawHeader(Canvas C, float Y)
{
	FindState();
	if (Coop != None && Coop.bWarning)
	{
		class'CoopUI'.static.SetColor(C, 1.0, 0.7, 0.5);
		class'CoopUI'.static.Text(C, "Next: " $ Coop.NextKindName $ " - " $ Coop.ThreatText, C.ClipX * 0.5, Y, 22 * S, true, 1);
		Y += 34 * S;
	}
	return Y;
}

defaultproperties
{
	Title="STRENGTHEN YOUR WEAVING"
	Subtitle="Choose one - it lasts until the end of this defence"
	Count=4
	Labels(3)="Decide later"
	Helps(3)="Keep the choice open until the next wave begins (U opens it again)."
}
