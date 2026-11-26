// Original work for the WheelOfTimeMod project (Milestone 4.7.3).
// In-game tests of Balefire (CoopTest=m473...): started from the chat as a player would (the Source released first - the
// automatic embrace), the beam swept over the Shadowspawn (aim at the nearest each second), /stop, then third person until
// the Power runs out; four players: replication, two at once, death and disconnect while channelling.
class CoopTest473 extends Object;

static function Solo(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopConsole K;

	K = class'CoopTest472'.static.Con(P);
	if (K == None)
		return;
	if (S == 1)
	{
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
		if (class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
		P.ConsoleCommand("WOTFLAMES 2");
	}
	if (S >= 6 && C.Balefire == None && S < 7)
		Log("WOTMOD-COOP: m473 state before state=" $ C.ChannelState $ " power=" $ int(C.Power));
	if (S == 7)
	{
		C.AimAtNearest(P, 3000);
		K.SimChat("/cast balefire");		// the Source is released: Balefire takes it
		C.Burst("bf-fp-start", 12, 0.08, 0.0);
	}
	if (S >= 8 && S <= 11)
		C.AimAtNearest(P, 3000);		// sweep over the Shadowspawn
	if (S == 9)
		C.Burst("bf-fp-sustain", 10, 0.1, 0.0);
	if (S == 12)
	{
		K.SimChat("/stop");
		C.Burst("bf-fp-stop", 8, 0.08, 0.0);
	}
	if (S == 13)
		Log("WOTMOD-COOP: m473 after stop state=" $ C.ChannelState $ " power=" $ int(C.Power) $ " balefire=" $ (C.Balefire != None));
	if (S == 15)
	{
		P.ConsoleCommand("behindview 1");
		if (C.Role == ROLE_Authority)
			C.Power = C.Capacity;
		C.AimAtNearest(P, 3000);
		K.SimChat("/cast fogodevastador");
		C.Burst("bf-tp-start", 12, 0.08, 0.0);
	}
	if (S >= 16 && S <= 26)
		C.AimAtNearest(P, 3000);
	if (S == 18)
		C.Burst("bf-tp-sustain", 10, 0.1, 0.0);
	if (S == 19 && C.Role == ROLE_Authority)
		C.Power = C.Capacity;			// held a little longer for the side view
	if (S == 20)
		Side(P);
	if (S == 21)
		C.Burst("bf-side", 12, 0.1, 0.0);
	if (S == 24 && P.ViewTarget != None)
	{
		P.ViewTarget.Destroy();
		P.ViewTarget = None;
	}
	if (S == 27)
	{
		Log("WOTMOD-COOP: m473 end state=" $ C.ChannelState $ " power=" $ int(C.Power) $ " balefire=" $ (C.Balefire != None));
		P.ConsoleCommand("behindview 0");
	}
}

// the boss rule (CoopTest=m473boss, ?Director=1?Plan=2: an Elite Assault): the beam held on the leading Myrddraal - burnt,
// not unmade at a touch; the Power kept full (test) so that only the burn decides
static function Boss(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopGame G;
	local Pawn E;
	local CoopConsole K;

	G = CoopGame(P.Level.Game);
	K = class'CoopTest472'.static.Con(P);
	if (G == None || G.Director == None || K == None)
		return;
	E = G.Director.Elite;
	if (S == 1)
		P.ConsoleCommand("WOTFLAMES 2");
	if (E == None || E.bDeleteMe)
	{
		if (S % 4 == 0)
			Log("WOTMOD-COOP: m473 boss none yet (or gone) balefire=" $ (C.Balefire != None));
		return;
	}
	G.AimAt(P, E);
	C.Power = C.Capacity;
	if (C.Balefire == None && S < 30)
		K.SimChat("/cast balefire");
	Log("WOTMOD-COOP: m473 boss " $ E $ " health=" $ E.Health $ " dist=" $ int(VSize(E.Location - P.Location)) $ " balefire=" $ (C.Balefire != None));
}

// a fixed camera beside the channeler, looking across the beam: its whole length on screen
static function Side(PlayerPawn P)
{
	local vector X, Y, Z, At;
	local CoopFlame Cam;

	GetAxes(P.ViewRotation, X, Y, Z);
	At = P.Location + vect(0,0,1) * P.EyeHeight * 0.75 + X * 420;
	Cam = P.Spawn(class'CoopFlame', P,, P.Location + vect(0,0,1) * P.EyeHeight + Y * 360 + X * 140 + vect(0,0,40));
	if (Cam == None)
		return;
	Cam.SetRotation(rotator(At - Cam.Location));
	P.bBehindView = false;
	P.ViewTarget = Cam;
	Log("WOTMOD-COOP: m473 side camera at " $ Cam.Location);
}

// M4.8 regressions (CoopTest=m473reg, dedicated + 2 clients): /release while channelling ends the beam; so does accepting a
// link into another channeler's circle (the leader weaves for the circle, not the member)
static function Reg(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopConsole K;

	K = class'CoopTest472'.static.Con(P);
	if (K == None)
		return;
	if (S >= 3 && S <= 16)
		C.AimAtNearest(P, 3000);
	if (S == 3 && C.PlayerName == "P1")
		K.SimChat("/cast balefire");
	if (S == 6 && C.PlayerName == "P1")
		K.SimChat("/release");			// expected: "the Source was released"
	// (a link is formed by a woman: P2, saidar, leads; P1 joins her circle while weaving Balefire)
	if (S == 9 && C.PlayerName == "P1")
		K.SimChat("/cast fogodevastador");
	if (S == 10 && C.PlayerName == "P2")
		K.SimChat("/embrace");
	if (S == 11 && C.PlayerName == "P2")
		K.SimChat("/circle invite P1");
	if (S == 12 && C.PlayerName == "P1")
		K.SimChat("/circle accept");		// expected: "linked under another leader"
	if (S == 15)
		Log("WOTMOD-COOP: m473reg client " $ C.PlayerName $ " state=" $ C.ChannelState $ " circle=" $ (C.Circle != None) $ " power=" $ int(C.Power));
}

// M4.8 (CoopTest=m473mash, solo, ?Director=1?Plan=7?Mashadar=1): a Mashadar Event - the beam held through the mist's
// tentacle (immune: nothing unmade, nothing counted), then swept over the Shadowspawn (unmade, counted once, the wave ends)
static function Mash(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopGame G;
	local CoopConsole K;

	G = CoopGame(P.Level.Game);
	K = class'CoopTest472'.static.Con(P);
	if (G == None || K == None || G.Coop.Phase != 1)
		return;
	C.Power = C.Capacity;			// the Power kept full: only the rules decide what the beam does
	if (G.Mash != None && !G.Mash.bDeleteMe && C.TestNote != "sweep")
	{
		P.ViewRotation = rotator(G.Mash.Location - (P.Location + vect(0,0,1) * P.EyeHeight));
		if (C.Balefire == None)
		{
			K.SimChat("/cast balefire");
			C.TestNoteAt = P.Level.TimeSeconds;
			Log("WOTMOD-COOP: m473mash beam on mashadar (" $ G.Mash.Class.Name $ ") dist=" $ int(VSize(G.Mash.Location - P.Location)));
		}
		else if (P.Level.TimeSeconds - C.TestNoteAt > 4)
		{
			Log("WOTMOD-COOP: m473mash after 4 s on mashadar: alive=" $ !G.Mash.bDeleteMe $ " kills=" $ G.KillsTotal);
			C.TestNote = "sweep";
		}
		return;
	}
	if (C.Balefire == None)
		K.SimChat("/cast balefire");
	C.AimAtNearest(P, 3000);
	if (S % 3 == 0)
		Log("WOTMOD-COOP: m473mash sweep kills=" $ G.KillsTotal $ " alive=" $ G.EnemiesAlive() $ " queued=" $ G.Coop.EnemiesQueued);
}

static function Multi(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopConsole K;

	K = class'CoopTest472'.static.Con(P);
	if (K == None)
		return;
	if (S == 3 && (C.PlayerName == "P1" || C.PlayerName == "P3"))
		K.SimChat("/cast balefire");		// two at once
	if (S >= 4 && S <= 12)
		C.AimAtNearest(P, 3000);
	if (S == 6 && C.PlayerName == "P2")
		K.SimChat("/cast fogodevastador");	// P2 dies while channelling (server, S 9)
	if (S == 8 && C.PlayerName == "P1")
		K.SimChat("/stop balefire");
	if (S == 10 && C.PlayerName == "P4")
		K.SimChat("/cast balefire");		// P4 disconnects while channelling (S 12)
	if (S == 11 && C.PlayerName == "P4")
		P.ConsoleCommand("disconnect");		// the server learns at once on a clean close, or at its connection timeout
	if (S == 14)
		Log("WOTMOD-COOP: m473 client " $ C.PlayerName $ " power=" $ int(C.Power) $ " state=" $ C.ChannelState);
}
