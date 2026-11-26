// Original work for the WheelOfTimeMod project (Milestone 4.7.2).
// In-game tests of the chat and its commands (CoopTest=m472...). Solo: the real keyboard path (Enter, typed characters,
// Tab, Up, Escape through the console's own KeyEvent/KeyType) with screenshots; four players: delivery, team, whispers,
// circles, the rate limit, injection attempts. Lines are typed as a player would (CoopConsole.SimKey / SimType / SimChat).
class CoopTest472 extends Object;

static function CoopConsole Con(PlayerPawn P)
{
	if (P == None || P.Player == None)
		return None;
	return CoopConsole(P.Player.Console);
}

// IK_ codes (EInputKey): Enter 13, Escape 27, Tab 9, Up 38, Backspace 8
static function Key(PlayerPawn P, byte K)
{
	local CoopConsole C;

	C = Con(P);
	if (C == None)
		return;
	C.SimKey(K, 1);
	C.SimKey(K, 3);
}

static function Solo(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopConsole K;

	K = Con(P);
	if (K == None)
		return;
	if (S == 1)
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
	if (S == 2)
	{
		K.SimChat("Hello, defenders - the courtyard is ours tonight.");
		K.SimChat("/help");
	}
	if (S == 3)
	{
		// the keyboard path: Enter opens; 1 8 v g q typed must cast, light, turn or use nothing
		Log("WOTMOD-COOP: m472 before typing casts=" $ C.Casts $ " state=" $ C.ChannelState $ " behind=" $ P.bBehindView);
		Key(P, 13);
		K.SimType("1 8 v g q - typed, not cast");
		class'CoopTest471'.static.Later(C, "chat-typing", 0.35, 0, 0);	// the next frames (a shot grabs the frame already drawn)
	}
	if (S == 4)
	{
		Key(P, 13);		// sent
		Log("WOTMOD-COOP: m472 after typing casts=" $ C.Casts $ " state=" $ C.ChannelState $ " behind=" $ P.bBehindView $ " open=" $ CoopHUD(P.myHUD).bChatOpen);
	}
	if (S == 5)
	{
		Key(P, 13);
		K.SimType("/ca");
		Key(P, 9);		// Tab -> /cast
		K.SimType("fi");
		Key(P, 9);		// Tab -> /cast fire... (two fit: a hint)
		class'CoopTest471'.static.Later(C, "chat-complete", 0.35, 0, 0);	// the next frames (a shot grabs the frame already drawn)
	}
	if (S == 6)
	{
		Key(P, 27);		// Escape: closed without sending
		Log("WOTMOD-COOP: m472 escape open=" $ CoopHUD(P.myHUD).bChatOpen $ " sent=" $ K.ChatSent);
		K.SimChat("/cast nothing");
		K.SimChat("/frobnicate");
		K.SimChat("/circle invite");
		K.SimChat("/exit");
		K.SimChat("/cast airlance; quit");
		K.SimChat("/w Nobody hello");
	}
	if (S == 7)
	{
		C.Power = 3;
		K.SimChat("/cast earthshockwave");	// not enough Power: the server refuses, the reason in the chat
		K.SimChat("/embrace");
	}
	if (S == 8)
	{
		Key(P, 13);
		Key(P, 38);		// Up: the last line again
		class'CoopTest471'.static.Later(C, "chat-history", 0.35, 0, 0);	// the next frames (a shot grabs the frame already drawn)
	}
	if (S == 9)
		Key(P, 27);
	if (S == 10)
		class'CoopTest461'.static.Shot(C, P, "chat-closed");
	if (S == 24)
		class'CoopTest461'.static.Shot(C, P, "chat-faded");
}

static function Multi(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopConsole K;
	local int i;

	K = Con(P);
	if (K == None)
		return;
	if (S == 3)
		K.SimChat("hello from " $ C.PlayerName);
	if (S == 5 && C.PlayerName == "P2")
		K.SimChat("/team P2 holds the gate");
	if (S == 5 && C.PlayerName == "P3")
		K.SimChat("/w P1 a word for P1 alone");
	if (S == 5 && C.PlayerName == "P4")
		K.SimChat("/cast airlance");
	if (S == 7 && C.PlayerName == "P2")
		for (i = 0; i < 10; i++)
			K.SimChat("spam " $ i);		// the rate limit drops the rest
	if (S == 7 && C.PlayerName == "P1")
	{
		K.SimChat("/exit");
		K.SimChat("/cast airlance | quit");
		K.SimChat("say hi | exit");
		K.SimChat("/w P9 hello");
	}
	if (S == 9 && (C.PlayerName == "P1" || C.PlayerName == "P2"))
		K.SimChat("/embrace");
	if (S == 11 && C.PlayerName == "P1")
		K.SimChat("/circle invite P2");
	if (S == 13 && C.PlayerName == "P2")
		K.SimChat("/circle accept");
	if (S == 15 && C.PlayerName == "P1")
		K.SimChat("/cc the circle is joined");
	if (S == 17)
		Log("WOTMOD-COOP: m472 lines " $ C.PlayerName $ " chat=" $ CoopHUD(P.myHUD).ChatCount $ " sent=" $ K.ChatSent $ " commands=" $ K.ChatCommands);
}
