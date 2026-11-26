// Original work for the WheelOfTimeMod project (Milestone 4.8).
// In-game test scripts of M4.8 (CoopTest=m48...): the Wave Director's waves with the director on (?Director=1). Every
// channeler fights as a player would (the M4 weaves script) and takes the first offered upgrade; screenshots of each
// archetype, its warning and its objective ("m461 shot <tag>").
class CoopTest48 extends Object;

// Called every second by the local channeler (solo or each client). Shots: the warning, the first seconds of the wave, its
// middle, the preparation after it; the objective's place when there is one.
static function Waves(ChannelerInfo C, PlayerPawn P, int S, int T)
{
	local CoopState Coop;
	local string K;

	Coop = C.ClientState;
	if (Coop == None)
		return;
	if (S == 2)
		P.ConsoleCommand("embrace");
	K = Coop.WaveKindName;
	// the upgrade screen as a player opens it (U), captured once per respite, then the first offer taken
	// (opened one second, captured the next: never in the same tick)
	if (Coop.Phase == 2 && C.HasOffer() && (C.PlayerName == "Host" || C.PlayerName == "P1") && InStr(Coop.TestPlan, "-auto") < 0)
	{
		if (C.TestNote == ("wave" $ Coop.Wave) || C.TestNote == ("mid" $ Coop.Wave))
		{
			C.TestNote = "upopen" $ Coop.Wave;
			Log("WOTMOD-COOP: m48 opens the upgrade screen");
			P.ConsoleCommand("CoopUpgrade");
			return;
		}
		if (C.TestNote == ("upopen" $ Coop.Wave))
		{
			C.TestNote = "up" $ Coop.Wave;
			class'CoopTest461'.static.Shot(C, P, "m48-upgrade-" $ Coop.Wave);
			return;
		}
	}
	if (Coop.Phase == 2 && C.HasOffer() && T % 3 == 0)
	{			// (the screen closes itself once the offer is taken)
		Log("WOTMOD-COOP: m48 " $ C.PlayerName $ " takes the first upgrade offered");
		C.ServerChooseUpgrade(0);
	}
	// the solo host fights as the scripted P1 does (the weaves script only knows P1..P4)
	if (C.PlayerName == "Host" && Coop.Phase == 1 && P.Health > 0)
		Fight(C, P, T);
	if (C.PlayerName != "P1" && C.PlayerName != "Host")
		return;
	if (Coop.Phase == 2 && Coop.bWarning && C.TestNote != ("warn" $ Coop.Wave))
	{
		C.TestNote = "warn" $ Coop.Wave;
		class'CoopTest461'.static.Shot(C, P, "m48-warn-" $ (Coop.Wave + 1));
	}
	if (Coop.Phase == 1 && C.TestNote != ("wave" $ Coop.Wave) && P.Health > 0)
	{
		C.TestNote = "wave" $ Coop.Wave;
		C.TestNoteAt = C.Level.TimeSeconds;
		class'CoopTest461'.static.Shot(C, P, "m48-wave" $ Coop.Wave $ "-start");
		Log("WOTMOD-COOP: m48 wave " $ Coop.Wave $ " kind=" $ K $ " objective=" $ Coop.ObjText $ " state=" $ Coop.ObjState);
	}
	if (Coop.Phase == 1 && C.TestNote == ("wave" $ Coop.Wave) && C.Level.TimeSeconds - C.TestNoteAt > 9 && P.Health > 0)
	{
		C.TestNote = "mid" $ Coop.Wave;
		if (Coop.ObjState != 0 && VSize(Coop.ObjLocation) > 1)
			P.ViewRotation = rotator(Coop.ObjLocation - P.Location);
		class'CoopTest461'.static.Shot(C, P, "m48-wave" $ Coop.Wave $ "-mid");
	}
	if (Coop.Phase == 1 && Coop.ObjState != 0 && T % 10 == 0)
		Log("WOTMOD-COOP: m48 objective " $ Coop.ObjText $ " state=" $ Coop.ObjState $ " progress=" $ Coop.ObjProgress $ " timer=" $ Coop.TimerLeft);
	// the cleansing needs someone beside the taint: walk there (as a player would) during a Purification wave
	if (Coop.Phase == 1 && Coop.WaveKind == 6 && VSize(Coop.ObjLocation) > 1 && VSize(P.Location - Coop.ObjLocation) > 150
		&& C.Role == ROLE_Authority)
		P.SetLocation(Coop.ObjLocation + Normal(P.Location - Coop.ObjLocation) * 120 + vect(0,0,20));
	if (Coop.Phase == 3 || Coop.Phase == 4)
	{
		if (C.TestNote != "end")
		{
			C.TestNote = "end";
			class'CoopTest461'.static.Shot(C, P, "m48-end");
			Log("WOTMOD-COOP: m48 end phase=" $ Coop.PhaseName() $ " waves=" $ Coop.Wave $ " kills=" $ Coop.Kills $ " upgrades=" $ C.UpgradesTaken);
		}
	}
}

// M4.8 (CoopTest=m48key): the Fire key as the input system drives it - bWeaveFire set and cleared as a held key would:
// held 2 s (the Fire Stream must start, then stop on release), then a short tap (a Fireball)
static function Key(ChannelerInfo C, PlayerPawn P, int S)
{
	if (S == 2)
		P.ConsoleCommand("embrace");
	if (S == 4)
	{
		C.AimAtNearest(P, 3000);
		P.SetPropertyText("bWeaveFire", "1");
	}
	if (S == 6)
		P.SetPropertyText("bWeaveFire", "0");
	if (S == 9)
	{
		C.AimAtNearest(P, 3000);
		P.SetPropertyText("bWeaveFire", "1");
		C.TestNoteAt = P.Level.TimeSeconds;
		C.TestNote = "tap";
	}
	if (S == 12)
		P.SetPropertyText("bTerAngrealKey", "1");		// G held 2 s: the selected ter'angreal used, then stopped
	if (S == 14)
		P.SetPropertyText("bTerAngrealKey", "0");
	if (S == 16)
		Log("WOTMOD-COOP: m48key done state=" $ C.ChannelState);
}

static function KeyTick(ChannelerInfo C, PlayerPawn P)
{
	if (C.TestNote == "tap" && P.Level.TimeSeconds - C.TestNoteAt > 0.1)
	{
		C.TestNote = "";
		P.SetPropertyText("bWeaveFire", "0");		// released after a tenth of a second: a tap
	}
}

// a channeler fighting as a player would: Shockwave when Shadowspawn are close, a Fireball now and then, the Lance otherwise
static function Fight(ChannelerInfo C, PlayerPawn P, int T)
{
	if (!C.AimAtNearest(P, 2600))
		return;
	if (C.EnemyNear(P, 380) && T % 2 == 1)
		P.ConsoleCommand("weave shockwave");
	else if (T % 6 == 3)
		P.ConsoleCommand("weave fireball");
	else if (T % 9 == 5)
		P.ConsoleCommand("weave bind");
	else
		P.ConsoleCommand("weave lance");
}

