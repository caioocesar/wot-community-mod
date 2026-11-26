// Original work for the WheelOfTimeMod project (Milestone 4, Track D4).
// Mashadar in the original game: Mission_04 wakes a Mashadar tentacle (MashadarGuide tagged
// MashadarAtStart) through its own trigger chain a few seconds after the start. This game type is
// the mission's own (giMission) plus observation: every 0.5 s it logs each guide's state, activity,
// segments and distance to the player, the number of tentacle segments in the level and the
// player's health; every blow on the player is logged with its instigator and damage type; the view
// is turned to the waking guide and screenshots are taken. Fallback: if the chain has not woken it
// by t=4 s, the guide's tag is triggered as the level's dispatcher would.
class M4MashMission extends giMission;

var PlayerPawn P;
var float Clock, NextLog;
var int Shots;
var bool bTriggered, bFaced;
var Actor Watched;

event Tick(float DeltaTime)
{
	local Actor A;

	Super.Tick(DeltaTime);
	Clock += DeltaTime;
	if (P == None)
	{
		foreach AllActors(class'PlayerPawn', P)
			break;
		return;
	}
	if (Watched == None)
		foreach AllActors(class'Actor', A, 'MashadarAtStart')
			Watched = A;
	if (!bFaced && Clock > 1.5 && Watched != None)
	{
		bFaced = true;
		P.ClientSetRotation(rotator(Watched.Location - P.Location));
		P.SetRotation(rotator(Watched.Location - P.Location));
		Log("WOTMOD-MASH: watching " $ Watched $ " at " $ Watched.Location $ " dist=" $ int(VSize(Watched.Location - P.Location)));
	}
	if (!bTriggered && Clock > 4.0)
	{
		bTriggered = true;
		if (MashadarGuide(Watched) != None && !MashadarGuide(Watched).bActive)
		{
			Log("WOTMOD-MASH: not active after 4 s - triggering tag MashadarAtStart");
			foreach AllActors(class'Actor', A, 'MashadarAtStart')
				A.Trigger(P, P);
		}
	}
	if (Clock >= NextLog)
	{
		NextLog = Clock + 0.5;
		LogState();
	}
	if (Clock > 3.0 + Shots * 1.5 && Shots < 10)
	{
		Shots++;
		if (Watched != None && P.Health > 0)
			P.ClientSetRotation(rotator(ClosestPart() - P.Location));
		P.ConsoleCommand("shot");
	}
	if (Clock > 20.0)
		P.ConsoleCommand("exit");
}

function vector ClosestPart()
{
	local MashadarTrailer T;
	local vector Best;
	local float D, BestD;

	Best = Watched.Location;
	BestD = VSize(Best - P.Location);
	foreach AllActors(class'MashadarTrailer', T)
	{
		D = VSize(T.Location - P.Location);
		if (D < BestD)
		{
			Best = T.Location;
			BestD = D;
		}
	}
	return Best;
}

function LogState()
{
	local MashadarGuide G;
	local MashadarTrailer T;
	local int n, Segs, Tips;
	local float Near, D;

	Near = 999999;
	foreach AllActors(class'MashadarTrailer', T)
	{
		n++;
		if (MashadarTip(T) != None)
			Tips++;
		else if (MashadarSegment(T) != None)
			Segs++;
		D = VSize(T.Location - P.Location);
		if (D < Near)
			Near = D;
	}
	foreach AllActors(class'MashadarGuide', G)
		if (G.bActive || G == Watched)
			Log("WOTMOD-MASH: t=" $ int(Clock * 10) / 10.0 $ " guide=" $ G.Name $ " state=" $ G.GetStateName() $ " active=" $ G.bActive
				$ " retracting=" $ G.bRetracting $ " segments=" $ G.NumSegments $ " dist=" $ int(VSize(G.Location - P.Location)));
	Log("WOTMOD-MASH: t=" $ int(Clock * 10) / 10.0 $ " trailers=" $ n $ " segments=" $ Segs $ " tips=" $ Tips
		$ " nearest=" $ int(Near) $ " player-hp=" $ P.Health);
}

function int ReduceDamage(int Damage, name DamageType, pawn injured, pawn instigatedBy)
{
	local int Dealt;

	Dealt = Super.ReduceDamage(Damage, DamageType, injured, instigatedBy);
	if (PlayerPawn(injured) != None)
		Log("WOTMOD-MASH: blow on player by " $ instigatedBy $ " type=" $ DamageType $ " dmg=" $ Dealt $ " hp=" $ injured.Health);
	return Dealt;
}
