// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment E).
// Test harness game type: gives every player the experimental weave, places a target
// Trolloc in front of the first player, aims and casts until the charges are exhausted.
// Works standalone, listen and dedicated. URL: ?CastAt=N (first cast tick, default 6)
class EGame extends CGame;

var PlayerPawn Caster;
var Pawn Dummy;
var WeaveTestLance Weave;
var int CastAt, Kills;
var float ShotAt;		// standalone/listen: screenshot shortly after the first cast
var bool bShotDone;

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	CastAt = GetIntOption(Options, "CastAt", 6);
}

event PostLogin(PlayerPawn NewPlayer)
{
	local Inventory Inv;

	Super.PostLogin(NewPlayer);
	GivePawnAngreal(NewPlayer, "WoTModE.WeaveTestLance", 5);
	for (Inv = NewPlayer.Inventory; Inv != None; Inv = Inv.Inventory)
		if (WeaveTestLance(Inv) != None)
		{
			Log("WOTMOD-E: gave " $ Inv $ " to " $ NewPlayer.PlayerReplicationInfo.PlayerName
				$ " charges=" $ WeaveTestLance(Inv).CurCharges $ " max=" $ WeaveTestLance(Inv).MaxCharges);
			if (Caster == None)
			{
				Caster = NewPlayer;
				Weave = WeaveTestLance(Inv);
			}
		}
}

function Timer()
{
	local rotator Aim;

	Super.Timer();
	if (Caster == None || Weave == None)
		return;
	if (SessionTicks == CastAt - 2)
		SpawnTarget();
	if (Dummy != None && SessionTicks >= CastAt - 1 && SessionTicks <= CastAt + 8)
	{
		Aim = rotator(Dummy.Location - Caster.Location);
		Caster.ViewRotation = Aim;
		Caster.SetRotation(Aim);
	}
	// A ProjectileLauncher fires once per Cast; cast once per second until charges run out.
	if (SessionTicks >= CastAt && SessionTicks <= CastAt + 6)
	{
		Weave.Cast();
		Weave.UnCast();
	}
	if (SessionTicks >= CastAt - 1 && SessionTicks <= CastAt + 10)
		Log("WOTMOD-E: t=" $ SessionTicks $ " charges=" $ Weave.CurCharges $ " target-hp="
			$ TargetHealth() $ " caster-hp=" $ Caster.Health);
	if (SessionTicks == CastAt && Level.NetMode != NM_DedicatedServer)
		ShotAt = Level.TimeSeconds + 0.15;
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	if (!bShotDone && ShotAt > 0 && Level.TimeSeconds >= ShotAt)
	{
		bShotDone = true;
		Log("WOTMOD-E: screenshot with projectile in flight");
		Caster.ConsoleCommand("shot");
	}
}

// Target at the nearest navigation point 300-1200 units away that the caster can see.
function SpawnTarget()
{
	local NavigationPoint N;
	local float D;

	for (N = Level.NavigationPointList; N != None && Dummy == None; N = N.nextNavigationPoint)
	{
		D = VSize(N.Location - Caster.Location);
		if (D >= 700 && D <= 1400 && Caster.LineOfSightTo(N))
			Dummy = Spawn(class'TrollocWeak',,, N.Location);
	}
	if (Dummy != None)
		Log("WOTMOD-E: target " $ Dummy $ " hp=" $ Dummy.Health $ " dist=" $ int(VSize(Dummy.Location - Caster.Location)));
	else
		Log("WOTMOD-E: no visible spot for a target");
}

function string TargetHealth()
{
	if (Dummy == None || Dummy.bDeleteMe)
		return "gone";
	return string(Dummy.Health);
}

function Killed(pawn Killer, pawn Other, name DamageType)
{
	Super.Killed(Killer, Other, DamageType);
	Kills++;
	Log("WOTMOD-E: killed " $ Other $ " by " $ Killer $ " damagetype=" $ DamageType $ " kills=" $ Kills);
}
