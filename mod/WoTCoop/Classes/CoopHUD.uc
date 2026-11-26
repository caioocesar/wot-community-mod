// Original work for the WheelOfTimeMod project (Milestone 1A; graphical HUD Milestone 4).
// The game's MainHUD plus the Cooperative Survival interface and the player commands.
//
// Milestone 4 (owner feedback "nao deu pra perceber ... faltam indicativos visuais e de ui"):
//   * a graphical HUD (CoopUI art, scalable CoopFont text): power bar with the source emblem,
//     channeling state, ability slots with icons, key, cost and cooldown, shield timer, health,
//     wave banner and Shadowspawn count, party frames with circle membership/leader, invitation
//     prompt, fallen/rise feedback, victory/defeat, a controls overlay (F1);
//   * first-person One Power feedback: holding the Source tints the screen edges with the
//     source's white (saidin warm, saidar neutral), threads run along the edges and motes rise at
//     the hands; activation flares and fades, release dissipates; the Air Shield adds pale air
//     currents at the edges and flashes when it turns a blow aside. The centre stays clear.
// Commands (exec, bound by the co-op profile; the engine routes console commands to the HUD):
//   ToggleSource | embrace | release, weave lance|shield|shockwave|bind, circle invite <name> |
//   accept | decline | leave | release | cast | pass <name>, LinkLook, Rise | respawn, CoopHelp,
//   ToggleLook, MoonPreset.
class CoopHUD extends MainHUD;

var CoopState Coop;
var ChannelerInfo Mine;
var float GradeNight, GradeDawn, GradeDefeat, LastGradeTime;

// --- Milestone 4 ---
var globalconfig float HUDScale;		// user interface scale (User.ini, 0.7 .. 1.6; 0 = 1.0)
var float S, Now, Dt, LastNow, Flow;
var byte SeenCast, SeenHit, SeenAbsorb;
var bool bSeenInit;
var float CastFlash, HitFlash, AbsorbFlash, ActivateFlash, ReleaseFlash, SourceFade, ShieldFade;
var bool bWasHolding;
var byte LastSource;
var byte LastPhase;
var int LastWave;
var float AnnounceT;
var string AnnounceTitle, AnnounceSub;
var float LookLabelT;
var string LookLabel;
var bool bShowHelp, bHelpShownOnce;
var float HelpAutoT;
var bool bKeysScanned;
var string KeySource, KeyWeave[8], KeyAccept, KeyDecline, KeyRise, KeyHelp, KeyLook, KeyLink, KeyAtmo;
var int LookMode;				// 0 remaster (renderer defaults), 1 original look
var float ResultsAt;			// open the results screen at this time
var bool bLobbyShown;
var int MoonIndex;
var float MoonPresets[5];

// --- Milestone 4.1 ---
var byte SeenFail;
var float FailFlash;			// a refused cast: the slot flashes red, the reason shows above the bar
var int FailSlotShown;
var string FailText;
var float ExhaustFade, WardFade, MashFade;
var float MashDist;
var class<Actor> MashClass;
var bool bMashClassLoaded;
var float NextMashScan;
// atmosphere progression through the renderer (WoTD3D11Drv "WOTLOOK FOG/MOON"; other renderers
// ignore it and keep the M2 darkening only)
var bool bAtmoChecked, bRendererAtmo, bAtmoOff, bMoonManual;
var float FogD, FogMax, FogR, FogG, FogB, MoonNow;		// current (eased) values
var float SentFogD, SentFogMax, SentMoon, NextAtmoSend;

// --- Milestone 4.2 ---
var byte SeenOrbEnd;
var bool bSeenOrbInit, bSpellLightsOff;

// --- Milestone 4.3 ---
var int AOMode;				// 0 off, 1 low, 2 high (F6 cycles; renderer default high)
var bool bShadowsOff;			// F11: character and spell-light shadows off (comparison)
var float GroundZ, GroundD, GroundH, GroundMax, SentGroundD, SentGroundZ;
var bool bGroundInit;
var string KeyAO, KeyShadows, KeySpell;
var CoopAmbience Ambience;		// night mist wisps and ash around this player (client-local)
var CoopEnvironment Environment;	// M4.7: the courtyard's dressing (client-local)
var bool bEnvChecked, bPreloaded;

// --- Milestone 4.5 ---
var byte SeenState, SeenInterrupt, SeenTerUse;
var bool bSeen45;
var float EmbraceT;			// "embracing" transition after the Source is taken (visual only)
var float InterruptT;
var string InterruptText;
var int TerSel;				// selected original item (index into Mine.TerName)
var Inventory LastGameSel;		// M4.7: the game's own selection (E, X, [ ], wheel) - the panel follows it
var float TerFlash, SenseFade;
var string TerFlashText;
var string KeyTerUse, KeyTerNext, KeyVfx;
var globalconfig bool bClassicVfx;	// M4.5 D: F3 A/B - since M4.6: the previous build's (M4.5) effects instead of the new ones
var globalconfig bool bClassicStrands;
var globalconfig bool bOrganicStrandsV1;	// M4.8: the M4.7.1 organic threads instead of the silk ones (F4 A/B)
var bool bFireKeyDown, bTerKeyDown;			// M4.8: the Fire key's last state (PollFireKey)
// M4.7.1: the Fire key - 0 tap throws a Fireball, hold pours the Fire Stream (released: it stops); 1 separate keys (the
// Fire key toggles the stream as before, the Fireball key throws). FireHoldSeconds: how long a press is a hold.
var globalconfig byte FireInput;
var globalconfig float FireHoldSeconds;
var bool bFireHeld, bFireStreamSent;
var byte SeenOfferSerial;		// M4.8: the upgrade choice opens once per offer
// M4.7.2 chat: the log (a ring of the last 48 lines), the line being typed (CoopConsole state CoopChat), scrolling, fading
var string ChatWho[48], ChatMsg[48];
var byte ChatKind[48];
var float ChatAt[48];
var int ChatHead, ChatCount, ChatScroll;
var bool bChatOpen;
var string ChatInput, ChatHint;
var float ChatHintAt, ChatOpenAt;
var globalconfig float ChatOpacity;	// the panel's darkness when the chat is open (0.2..1)
var float DarkGrade, PhaseSince;
var float FirePressAt;
var string KeyFireball;	// M4.7.1: F4 A/B - the M4.7 gesture threads instead of the organic ones (v4)
// M4.6.1 third-person camera (key V: ToggleCamera); its settings live in CoopMenuControls (Cooperative Survival >
// Controls, saved in the co-op user ini) and are read from that class's defaults
var float CamDistNow, CamTime, CamPivotZ;
var bool bCamInit, bCamFaded;
var vector CamLoc;					// last placement (the third-person aim marker)
var rotator CamRot;
var string KeyCamera;
var bool bTerUsing;

// first-person hand motes (screen space, reference pixels)
const NH = 48;
var float HX[48], HY[48], HVX[48], HVY[48], HAge[48], HLife[48], HSize[48], HSeed[48];
var int HTex[48];
var float SpawnAcc;
var Texture Arcs[8];
var Texture SThreads[4];	// M4.6: saidin hand threads without the crackle (new look)

// icon cells of the CoopUI Icons atlas
const IC_LANCE = 0;
const IC_SHIELD = 1;
const IC_SHOCKWAVE = 2;
const IC_BIND = 3;
const IC_CIRCLE = 4;
const IC_SOURCE = 5;
const IC_ENEMY = 6;
const IC_CROWN = 7;
const IC_LINK = 8;
const IC_HOST = 9;
const IC_FALLEN = 10;
const IC_READY = 11;
const IC_HEART = 12;
const IC_HOURGLASS = 13;
const IC_SAIDIN = 14;
const IC_SAIDAR = 15;
const IC_FIRE = 16;		// M4.1
const IC_WARD = 17;
const IC_MASHADAR = 18;
const IC_EXHAUST = 19;
const IC_ORB = 20;		// M4.2

simulated function FindActors()
{
	local ChannelerInfo C;

	if (Coop == None)
		foreach AllActors(class'CoopState', Coop)
			break;
	if (Mine == None || Mine.bDeleteMe)
	{
		Mine = None;
		foreach AllActors(class'ChannelerInfo', C)
			if (C.Owner == Owner)
				Mine = C;
	}
}

// WoT's own hand of angreal and portrait are replaced by the co-op HUD.
simulated function DrawHands(Canvas C)
{
}

simulated function DrawHealth(Canvas C)
{
}

// ---------------------------------------------------------------------------------------------
// M4.7.2: chat

// the game's own messages (broadcasts: circles, links, joins) also land in the chat as system lines
simulated function Message(PlayerReplicationInfo PRI, coerce string Msg, name MsgType)
{
	local byte K;

	K = 4;
	if (InStr(Caps(Msg), "CIRCLE") >= 0 || InStr(Caps(Msg), "LINK") >= 0)
		K = 6;
	if (Msg != "" && MsgType != 'Say' && MsgType != 'TeamSay')
		AddChat("", Msg, K);
	Super.Message(PRI, Msg, MsgType);
}

simulated function AddChat(string Who, string Msg, byte Kind)
{
	local int i;

	if (Msg == "")
		return;
	if (ChatCount > 0)
	{
		i = (ChatHead + 47) % 48;		// the same system line twice in a row: once
		if (ChatMsg[i] == Msg && ChatWho[i] == Who && Level.TimeSeconds - ChatAt[i] < 2.0)
		{
			ChatAt[i] = Level.TimeSeconds;
			return;
		}
	}
	ChatWho[ChatHead] = Who;
	ChatMsg[ChatHead] = Left(Msg, 200);
	ChatKind[ChatHead] = Kind;
	ChatAt[ChatHead] = Level.TimeSeconds;
	ChatHead = (ChatHead + 1) % 48;
	ChatCount = Min(ChatCount + 1, 48);
	if (!bChatOpen)
		ChatScroll = 0;
	Log("WOTMOD-COOP: chat line kind=" $ Kind $ " who=" $ Who $ " : " $ Left(Msg, 80));
}

simulated function ClearChat()
{
	ChatCount = 0;
	ChatScroll = 0;
}

simulated function SetChatOpacity(float F)
{
	if (F <= 0)
		F = 0.55;
	ChatOpacity = FClamp(F, 0.2, 1.0);
	default.ChatOpacity = ChatOpacity;
	SaveConfig();
}

simulated function ScrollChat(int Dir)
{
	ChatScroll = Clamp(ChatScroll + Dir, 0, Max(0, ChatCount - 8));
}

simulated function string WhoText()
{
	local ChannelerInfo C;
	local string S;

	foreach AllActors(class'ChannelerInfo', C)
	{
		if (S != "")
			S = S $ ", ";
		S = S $ C.PlayerName $ " (" $ C.SourceName() $ ")";
	}
	return "Defenders: " $ S;
}

simulated function string ChatNames()
{
	local ChannelerInfo C;
	local string S;

	foreach AllActors(class'ChannelerInfo', C)
		if (C != Mine)
			S = S $ C.PlayerName $ " ";
	return S;
}

simulated function ChatColor(Canvas C, byte Kind, float A)
{
	switch (Kind)
	{
		case 1: class'CoopUI'.static.SetColor(C, 0.62, 0.86, 0.72, A); break;	// team
		case 2: class'CoopUI'.static.SourceColor(C, Mine.Source, A); break;		// circle
		case 3: class'CoopUI'.static.SetColor(C, 0.86, 0.70, 0.95, A); break;	// whisper
		case 4: class'CoopUI'.static.SetColor(C, 0.78, 0.76, 0.70, A); break;	// system, feedback
		case 5: class'CoopUI'.static.SetColor(C, 0.98, 0.78, 0.55, A); break;	// waves
		case 6: class'CoopUI'.static.SetColor(C, 0.80, 0.88, 1.0, A); break;		// circle events
		default: class'CoopUI'.static.SetColor(C, 0.94, 0.92, 0.88, A);
	}
}

simulated function string ChatLabel(byte Kind)
{
	switch (Kind)
	{
		case 1: return "[team] ";
		case 2: return "[circle] ";
		case 3: return "[whisper] ";
	}
	return "";
}

// split a line into rows that fit Width at text size Px (at spaces; a word longer than a row is cut); at most 6 rows
simulated function int WrapChat(Canvas C, string L, float Width, float Px, out string Rows[6])
{
	local int n, Sp, Best;
	local string Head;

	while (L != "" && n < 6)
	{
		if (class'CoopUI'.static.TextWidth(L, Px, false) <= Width || n == 5)
		{
			Rows[n++] = L;
			break;
		}
		Best = -1;
		Sp = 0;
		Head = "";
		while (true)
		{
			Sp = InStr(Mid(L, Best + 1), " ");
			if (Sp < 0)
				break;
			Sp += Best + 1;
			if (class'CoopUI'.static.TextWidth(Left(L, Sp), Px, false) > Width)
				break;
			Best = Sp;
		}
		if (Best <= 0)
			Best = Max(8, int(Len(L) * Width / FMax(class'CoopUI'.static.TextWidth(L, Px, false), 1)));
		Rows[n++] = Left(L, Best);
		L = Mid(L, Best);
		while (Left(L, 1) == " ")
			L = Mid(L, 1);
	}
	return n;
}

// bottom-left, above the health block: the last lines (fading after 10 s when closed), the typed line with a caret and
// the completion hint when open; the panel darkens when open (ChatOpacity), nothing covers the HUD's bars
simulated function DrawChat(Canvas C)
{
	local float X, Y, W, LH, Px, A, Age, Top, PanelA;
	local int i, j, k, Shown, Row, Parts;
	local string L, Rows[6];

	if (ChatCount == 0 && !bChatOpen)
		return;
	Px = 19 * S;
	LH = 24 * S;
	X = 14 * S;
	W = FMin(600 * S, C.ClipX * 0.5 - 300 * S - X - 10 * S);	// never over the ability bar (centred, ~600 px wide at 1080p)
	Y = C.ClipY - 182 * S;			// the line just above the health block
	Shown = 8;
	if (bChatOpen)
	{
		PanelA = ChatOpacity;
		Top = Y - LH * Shown - 6 * S;
		class'CoopUI'.static.Shade(C, X - 6 * S, Top, W + 12 * S, LH * (Shown + 1) + 18 * S, PanelA);
		class'CoopUI'.static.SetColor(C, 0.75, 0.70, 0.60, 0.5);
		class'CoopUI'.static.Fill(C, X - 6 * S, Top, W + 12 * S, 1.5 * S);
		// the line being typed
		class'CoopUI'.static.Shade(C, X - 2 * S, Y + 4 * S, W + 4 * S, LH + 2 * S, 0.45);
		class'CoopUI'.static.SetColor(C, 0.98, 0.95, 0.88);
		L = "> " $ ChatInput;
		if (int(Level.TimeSeconds * 2.5) % 2 == 0)
			L = L $ "_";
		class'CoopUI'.static.Text(C, L, X + 4 * S, Y + 6 * S, Px, false);
		if (ChatHint != "" && Level.TimeSeconds - ChatHintAt < 6.0)
		{
			class'CoopUI'.static.SetColor(C, 0.72, 0.72, 0.68, 0.9);
			class'CoopUI'.static.Text(C, ChatHint, X + 4 * S, Y + 8 * S + LH, Px * 0.85, false);
		}
	}
	// newest at the bottom; a long line takes several rows (wrapped at spaces to the panel's width)
	Row = 0;
	for (i = 0; i + ChatScroll < ChatCount && Row < Shown; i++)
	{
		k = (ChatHead - 1 - i - ChatScroll + 96) % 48;
		Age = Level.TimeSeconds - ChatAt[k];
		A = 1.0;
		if (!bChatOpen)
		{
			if (Age > 12.0)
				continue;
			A = FClamp((12.0 - Age) / 2.0, 0, 1) * 0.92;		// inactive: lines fade
		}
		L = ChatLabel(ChatKind[k]);
		if (ChatWho[k] != "")
			L = L $ ChatWho[k] $ ": ";
		L = L $ ChatMsg[k];
		Parts = WrapChat(C, L, W - 8 * S, Px, Rows);
		for (j = Min(Parts, Shown - Row) - 1; j >= 0; j--)
		{
			Row++;
			if (!bChatOpen)
				class'CoopUI'.static.Shade(C, X - 4 * S, Y - LH * Row - 1 * S, W, LH, 0.22 * A);
			ChatColor(C, ChatKind[k], A);
			class'CoopUI'.static.Text(C, Rows[j], X + 2 * S, Y - LH * Row, Px, false);
		}
	}
	if (bChatOpen && ChatScroll > 0)
	{
		class'CoopUI'.static.SetColor(C, 0.8, 0.8, 0.75, 0.8);
		class'CoopUI'.static.Text(C, "(older - wheel down for newer)", X + W - 250 * S, Y - LH * (Shown + 1) + 6 * S, Px * 0.8, false);
	}
}

simulated function PostRender(Canvas C)
{
	FindActors();
	ApplyAtmosphere();
	Now = Level.TimeSeconds;
	Dt = FClamp(Now - LastNow, 0, 0.1);
	LastNow = Now;
	Flow += Dt;
	S = FMax(0.55, C.ClipY / 1080.0) * UIScale();
	if (!bKeysScanned)
		ScanKeys();
	React();
	PollFireKey();
	PollTerKey();
	FireHoldTick();
	if (!bPreloaded)
	{
		bPreloaded = true;
		class'CoopGame'.static.Preload();	// M4.7: clients load the Shadowspawn's sounds before the fight too
	}
	if (!bEnvChecked && Level.NetMode != NM_DedicatedServer && Level.TimeSeconds > 1.0)
	{
		bEnvChecked = true;		// M4.7: built once per level, after the world has settled
		if (class'CoopStrandFx'.static.Drawn(self))
			Environment = class'CoopEnvironment'.static.Ensure(self);
	}
	if (bCamFaded && (PlayerPawn(Owner) == None || !PlayerPawn(Owner).bBehindView || PlayerPawn(Owner).Health <= 0 || PlayerPawn(Owner).ViewTarget != None))
		CameraFade(PlayerPawn(Owner), false);	// M4.6.1: the see-through self never outlives the close camera
	DrawFirstPerson(C);
	Super.PostRender(C);
	if (MainMenu == None)
	{
		DrawAimMarker(C);	// M4.6.1
		DrawCoop(C);
	}
}

simulated function float UIScale()
{
	if (HUDScale <= 0)
		return 1.0;
	return FClamp(HUDScale, 0.7, 1.6);
}

// Stylised night: the original lighting is baked, so the grade is a view tint that deepens wave
// after wave (darker, colder), turns warm at dawn after a victory and red-black on defeat.
// Transitions are slow (about 8 s) so a phase change reads as time passing, not as a flash.
simulated function ApplyAtmosphere()
{
	local PlayerPawn P;
	local float D, K, N;

	P = PlayerPawn(Owner);
	if (P == None || Coop == None)
		return;
	D = FClamp(Level.TimeSeconds - LastGradeTime, 0, 0.25);
	LastGradeTime = Level.TimeSeconds;
	K = FMin(1.0, D * 0.25);
	GradeNight += (Coop.Night / 255.0 - GradeNight) * K;
	if (Coop.Mood == 1)
		GradeDawn += (1.0 - GradeDawn) * K;
	else
		GradeDawn -= GradeDawn * K;
	if (Coop.Mood == 2)
		GradeDefeat += (1.0 - GradeDefeat) * K;
	else
		GradeDefeat -= GradeDefeat * K;
	N = GradeNight * (1.0 - GradeDawn);
	if (Coop.bDark)
		DarkGrade += (1.0 - DarkGrade) * K;			// M4.8: a Darkness wave - the night closes in
	else
		DarkGrade -= DarkGrade * K;
	N = FMin(1.0, N + 0.35 * DarkGrade);
	// Only the darkening is used (M2 B4: WoT's view flash breaks tints into odd colours).
	// M4.1: with the renderer's fog and moon carrying the night, the view darkening is much
	// gentler - at -0.62 the last waves buried the moonlight and every effect in black.
	if (bRendererAtmo && LookMode == 0)	// F9 removes only the mist, never changes the grade
		P.ConstantGlowScale = -0.18 * N + 0.04 * GradeDawn - 0.3 * GradeDefeat;
	else
		P.ConstantGlowScale = -0.62 * N + 0.04 * GradeDawn - 0.4 * GradeDefeat;
	P.ConstantGlowFog = vect(0,0,0);
	UpdateAtmosphere(P, D);
	UpdateAmbience(P);
}

// M4.3: environmental particles follow the same progression as the mist.
simulated function UpdateAmbience(PlayerPawn P)
{
	local float K;

	if (Level.NetMode == NM_DedicatedServer || Coop == None)
		return;
	if (Ambience == None)
		Ambience = Spawn(class'CoopAmbience', P,, P.Location);
	if (Ambience == None)
		return;
	K = 0;
	if (Coop.Phase == 1 || Coop.Phase == 2)
		K = FClamp(float(Coop.Wave) / FMax(1, Coop.TotalWaves), 0, 1);
	else if (Coop.Phase == 4)
		K = 1.0;
	Ambience.SetMood(K, MashFade, LookMode == 0 && !bAtmoOff && Coop.Phase != 3);
}

// M4.1 C4: the night thickens wave by wave - distance fog (neutral dark grey, no global tint),
// a slowly weakening moon, a heavier mist while Mashadar is awake, the mist lifting at dawn.
// Eased over several seconds; sent to the renderer only when a value really changed.
simulated function UpdateAtmosphere(PlayerPawn P, float D)
{
	local float K, TD, TM, TR, TG, TB, TMoon, E, TGD, TGH, TGM, Floor;
	local string Reply;

	if (!bAtmoChecked)
	{
		bAtmoChecked = true;
		Reply = P.ConsoleCommand("WOTLOOK");
		bRendererAtmo = InStr(Reply, "moon=") >= 0;
		MoonNow = 0.20;
		SentMoon = -1;
		SentFogD = -1;
		Log("WOTMOD-COOP: renderer atmosphere " $ bRendererAtmo $ " (" $ Reply $ ")");
	}
	if (!bRendererAtmo || Coop == None)
		return;
	// moonlit mist: a little lighter than the dark streets so distance reads as depth, not as black
	TR = 0.115;
	TG = 0.122;
	TB = 0.132;
	TMoon = 0.20;
	// M4.3: a low mist over the ground (height layer): faint while preparing, rising wave by wave,
	// heavy and creeping with Mashadar, lifting at dawn
	TGD = 0.0012;
	TGH = 60;
	TGM = 0.30;
	if (Coop.Phase == 1 || Coop.Phase == 2)
	{
		K = FClamp(float(Coop.Wave - 1) / FMax(1, Coop.TotalWaves - 1), 0, 1);
		TD = 0.00045 + 0.00075 * K;
		TM = 0.45 + 0.30 * K;
		TMoon = 0.20 - 0.05 * K;
		TGD = 0.0018 + 0.0022 * K;
		TGH = 75 + 35 * K;
		TGM = 0.42 + 0.22 * K;
		if (MashFade > 0.05 || (Coop.bMashadar && Coop.Phase == 1 && Coop.Wave >= Coop.TotalWaves))
		{
			TD = 0.00140;
			TM = 0.78;
			TR = 0.105;
			TG = 0.118;
			TB = 0.112;
			TGD = 0.0065;
			TGH = 150;
			TGM = 0.80;
		}
	}
	else if (Coop.Phase == 3)
	{
		TD = 0.00030;
		TM = 0.40;
		TR = 0.20;
		TG = 0.19;
		TB = 0.185;
		TMoon = 0.24;
		TGD = 0.0008;
		TGH = 45;
		TGM = 0.22;
	}
	else if (Coop.Phase == 4)
	{
		TD = 0.00180;
		TM = 0.88;
		TR = 0.07;
		TG = 0.072;
		TB = 0.075;
		TGD = 0.0050;
		TGH = 120;
		TGM = 0.75;
	}
	else
	{
		TD = 0.00035;
		TM = 0.40;
	}
	if (bAtmoOff || LookMode == 1)
	{
		// mist off: say so once and stop driving the fog (no easing that would keep overriding it)
		if (SentFogD != 0)
		{
			SentFogD = 0;
			FogD = 0;
			FogMax = 0;
			P.ConsoleCommand("WOTLOOK FOG 0");
			P.ConsoleCommand("WOTLOOK GROUNDFOG 0 0");
			SentGroundD = 0;
			GroundD = 0;
		}
		return;
	}
	// the mist's floor follows the ground the player stands on, slowly (stairs do not jerk it)
	Floor = P.Location.Z - P.CollisionHeight;
	if (!bGroundInit)
	{
		bGroundInit = true;
		GroundZ = Floor;
		GroundH = TGH;
	}
	GroundZ += (Floor - GroundZ) * FMin(1.0, D * 0.3);
	E = FMin(1.0, D * 0.35);
	FogD += (TD - FogD) * E;
	FogMax += (TM - FogMax) * E;
	FogR += (TR - FogR) * E;
	FogG += (TG - FogG) * E;
	FogB += (TB - FogB) * E;
	MoonNow += (TMoon - MoonNow) * E;
	GroundD += (TGD - GroundD) * E;
	GroundH += (TGH - GroundH) * E;
	GroundMax += (TGM - GroundMax) * E;
	if (Now < NextAtmoSend)
		return;
	NextAtmoSend = Now + 0.2;
	if (Abs(GroundD - SentGroundD) > 0.00002 || Abs(GroundZ - SentGroundZ) > 6)
	{
		SentGroundD = GroundD;
		SentGroundZ = GroundZ;
		P.ConsoleCommand("WOTLOOK GROUNDFOG " $ GroundD $ " " $ int(GroundZ) $ " " $ int(GroundH) $ " " $ GroundMax $ " 0.15");
	}
	if (Abs(FogD - SentFogD) > 0.000004 || Abs(FogMax - SentFogMax) > 0.004)
	{
		SentFogD = FogD;
		SentFogMax = FogMax;
		if (FogD < 0.00001)
			P.ConsoleCommand("WOTLOOK FOG 0");
		else
			P.ConsoleCommand("WOTLOOK FOG " $ FogD $ " 180 " $ FogMax $ " " $ FogR $ " " $ FogG $ " " $ FogB);
	}
	if (!bMoonManual && LookMode == 0 && Abs(MoonNow - SentMoon) > 0.003)
	{
		SentMoon = MoonNow;
		P.ConsoleCommand("WOTLOOK MOON " $ MoonNow);
	}
}

// ---------------------------------------------------------------------------------------------
// Reactions to replicated state changes (feedback is local; the state is the server's)

simulated function React()
{
	local bool bHolding;

	if (Mine != None)
	{
		if (!bSeenInit)
		{
			bSeenInit = true;
			SeenCast = Mine.CastSerial;
			SeenHit = Mine.HitSerial;
			SeenAbsorb = Mine.AbsorbSerial;
			SeenFail = Mine.FailSerial;
		}
		if (Mine.FailSerial != SeenFail)
		{
			SeenFail = Mine.FailSerial;
			FailFlash = 1.0;
			FailSlotShown = Mine.FailSlot;
			FailText = RefusalText(Mine.FailReason);		// (M4.7.2: the weave's own message carries it into the chat)
		}
		// M4.5 C7: embracing (visual transition), interruptions, ter'angreal use feedback
		if (!bSeen45)
		{
			bSeen45 = true;
			SeenState = Mine.ChannelState;
			SeenInterrupt = Mine.InterruptSerial;
			SeenTerUse = Mine.TerUseSerial;
		}
		if (SeenState != Mine.ChannelState)
		{
			if ((SeenState == 0 || SeenState == 3) && (Mine.ChannelState == 1 || Mine.ChannelState == 2))
				EmbraceT = 0.6;
			SeenState = Mine.ChannelState;
		}
		if (Mine.InterruptSerial != SeenInterrupt)
		{
			SeenInterrupt = Mine.InterruptSerial;
			InterruptT = 2.5;
			InterruptText = Mine.InterruptWhy;
		}
		if (Mine.TerUseSerial != SeenTerUse)
		{
			SeenTerUse = Mine.TerUseSerial;
			TerFlash = 1.0;
			TerFlashText = Mine.TerUseText;
		}
		EmbraceT = FMax(0, EmbraceT - Dt);
		InterruptT = FMax(0, InterruptT - Dt);
		TerFlash = FMax(0, TerFlash - Dt * 0.8);
		if (Mine.SensedBy > 0)
			SenseFade = FMin(1.0, SenseFade + Dt / 0.4);
		else
			SenseFade = FMax(0.0, SenseFade - Dt / 1.2);
		if (TerSel >= Mine.TerCount)
			TerSel = 0;
		SyncTerSelection();
		if (!bSeenOrbInit)
		{
			bSeenOrbInit = true;
			SeenOrbEnd = Mine.OrbEndSerial;
		}
		if (Mine.OrbEndSerial != SeenOrbEnd)
		{
			SeenOrbEnd = Mine.OrbEndSerial;
			switch (Mine.OrbEndReason)
			{
				case 1: LookLabel = "The Light Orb fades"; break;
				case 2: LookLabel = "Light Orb dismissed"; break;
				case 3: LookLabel = "The Light Orb unravels as you fall"; break;
				default: LookLabel = "The Light Orb unravels"; break;
			}
			LookLabelT = 2.5;
		}
		if (Mine.CastSerial != SeenCast)
		{
			SeenCast = Mine.CastSerial;
			CastFlash = 1.0;
			CastBurst();
		}
		if (Mine.HitSerial != SeenHit)
		{
			SeenHit = Mine.HitSerial;
			HitFlash = 1.0;
		}
		if (Mine.AbsorbSerial != SeenAbsorb)
		{
			SeenAbsorb = Mine.AbsorbSerial;
			AbsorbFlash = 1.0;
		}
		bHolding = IsHolding();
		if (bHolding && !bWasHolding)
			ActivateFlash = 1.0;
		if (!bHolding && bWasHolding)
			ReleaseFlash = 1.0;
		bWasHolding = bHolding;
		if (Mine.Source != 0)
			LastSource = Mine.Source;
	}
	CastFlash = FMax(0, CastFlash - Dt / 0.35);
	FailFlash = FMax(0, FailFlash - Dt / 1.6);
	HitFlash = FMax(0, HitFlash - Dt / 0.3);
	AbsorbFlash = FMax(0, AbsorbFlash - Dt / 0.45);
	ActivateFlash = FMax(0, ActivateFlash - Dt / 0.8);
	ReleaseFlash = FMax(0, ReleaseFlash - Dt / 0.7);
	if (Coop != None)
	{
		if (Coop.Phase == 5 && !bLobbyShown && Mine != None)
		{
			bLobbyShown = true;
			OpenCoopMenu(class'CoopMenuLobby');
		}
		if (Coop.Phase != 5)
			bLobbyShown = false;
		if ((Coop.Phase == 3 || Coop.Phase == 4) && LastPhase != Coop.Phase)
			ResultsAt = Now + 3.0;
		if (ResultsAt > 0 && Now >= ResultsAt)
		{
			ResultsAt = 0;
			if (Coop.Phase == 3 || Coop.Phase == 4)
				OpenCoopMenu(class'CoopMenuResults');
		}
		if (Mine != None && Mine.OfferSerial != SeenOfferSerial)
		{
			SeenOfferSerial = Mine.OfferSerial;
			if (Mine.HasOffer() && Coop.Phase == 2 && PlayerPawn(Owner) != None && PlayerPawn(Owner).Health > 0 && MainMenu == None
				&& (Coop.TestPlan == "" || InStr(Coop.TestPlan, "-auto") >= 0))
				OpenCoopMenu(class'CoopMenuUpgrade');
		}
		if (Coop.Phase != LastPhase || Coop.Wave != LastWave)
		{
			PhaseSince = Now;
			if (Coop.Phase == 1 && Coop.Wave != LastWave && Coop.bDirector && Coop.WaveKindName != "")
				Announce("WAVE " $ Coop.Wave $ ": " $ Caps(Coop.WaveKindName), Coop.ThreatText);
			else if (Coop.Phase == 1 && Coop.Wave != LastWave)
				Announce("WAVE " $ Coop.Wave, "The Shadowspawn come out of the mist.");
			else if (Coop.Phase == 2 && LastPhase == 1)
				Announce("WAVE REPELLED", "A respite. Wounds close, the fallen rise again.");
			LastPhase = Coop.Phase;
			LastWave = Coop.Wave;
		}
	}
	AnnounceT = FMax(0, AnnounceT - Dt);
	HelpAutoT = FMax(0, HelpAutoT - Dt);
	if (Coop != None && Coop.Phase != 0)
		HelpAutoT = 0;
	if (!bHelpShownOnce && Coop != None && Coop.Phase == 0 && Coop.Wave == 0 && Mine != None && (Coop.TestPlan == "" || InStr(Coop.TestPlan, "-auto") >= 0))
	{
		bHelpShownOnce = true;
		HelpAutoT = 9.0;
	}
	LookLabelT = FMax(0, LookLabelT - Dt);
}

// Short, player-facing wording of a server refusal reason.
simulated function string RefusalText(string Why)
{
	if (InStr(Why, "not enough power") >= 0)
		return "NOT ENOUGH POWER  " $ Mid(Why, InStr(Why, "("));
	if (Why == "the weave is not ready yet")
		return "NOT READY YET";
	if (Why == "exhausted")
		return "EXHAUSTED - THE SOURCE IS OUT OF REACH";
	if (Why == "no Shadowspawn in sight")
		return "NO SHADOWSPAWN IN SIGHT";
	if (InStr(Why, "linked") >= 0)
		return "LINKED - THE LEADER DIRECTS YOUR FLOWS";
	if (InStr(Why, "circle leader") >= 0)
		return "ONLY A CIRCLE'S LEADER CAN WEAVE THIS";
	if (InStr(Why, "circle lacks") >= 0)
		return "THE CIRCLE LACKS THE POWER";
	if (Why == "dead")
		return "";
	return Caps(Why);
}

simulated function Announce(string T, string Sub)
{
	AddChat("", T $ " - " $ Sub, 5);		// M4.7.2: waves and match events in the chat log too
	AnnounceTitle = T;
	AnnounceSub = Sub;
	AnnounceT = 3.0;
}

simulated function bool IsHolding()
{
	return Mine != None && Mine.Source != 0 && Mine.bAlive && (Mine.ChannelState == 1 || Mine.ChannelState == 2);
}

simulated function bool InFirstPerson()
{
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	return P != None && !P.bBehindView && P.ViewTarget == None;
}

// ---------------------------------------------------------------------------------------------
// First-person One Power feedback (screen edges and hands; never the centre of the view)

simulated function DrawFirstPerson(Canvas C)
{
	local bool bHolding, bFP, bSaidin;
	local float K, KT, Hs, Fl, Breath, ShieldK;
	local byte Src;

	bHolding = IsHolding();
	bFP = InFirstPerson() && PlayerPawn(Owner).Health > 0;
	if (bHolding)
		SourceFade = FMin(1.0, SourceFade + Dt / 0.25);
	else
		SourceFade = FMax(0.0, SourceFade - Dt / 0.6);
	if (Mine != None && Mine.ShieldTenths > 0 && bFP)
		ShieldFade = FMin(1.0, ShieldFade + Dt / 0.3);
	else
		ShieldFade = FMax(0.0, ShieldFade - Dt / 0.5);
	Src = LastSource;
	bSaidin = Src == 1;
	UpdateHandMotes(bHolding && bFP, bSaidin);
	if (!bFP)
		return;
	if (SourceFade > 0 || ActivateFlash > 0 || ReleaseFlash > 0)
	{
		if (bSaidin)
			Fl = 0.86 + 0.08 * Sin(Now * 23.0) + 0.06 * Sin(Now * 7.3 + 1.0);	// energetic, unstable
		else
			Fl = 1.0;
		Breath = 0.85 + 0.15 * Sin(Now * 1.7);
		K = SourceFade * (0.07 * Breath * Fl) + ActivateFlash * 0.38 + ReleaseFlash * 0.10 + CastFlash * 0.08;
		if (Mine != None && Mine.ChannelState == 2)
			K += SourceFade * 0.04;
		C.Style = 3;
		class'CoopUI'.static.SourceColor(C, Src, K);
		C.SetPos(0, 0);
		C.DrawTile(Texture'WoTCoop.UI.Vignette', C.ClipX, C.ClipY, 0, 0, 256, 256);
		// threads running along the edges
		Hs = 96 * S;
		KT = SourceFade * 0.42 * Fl + ActivateFlash * 0.55;
		if (bSaidin)
			EdgeThreads(C, Hs, Flow * 260.0, Src, KT);
		else
			EdgeThreads(C, Hs, Flow * 70.0, Src, KT);
	}
	if (ShieldFade > 0 || AbsorbFlash > 0)
	{
		// Air (element) is pale and nearly colourless; it circles faster than the source threads
		ShieldK = ShieldFade * 0.26 + AbsorbFlash * 0.7;
		C.Style = 3;
		class'CoopUI'.static.SetColor(C, 0.86, 0.89, 0.92, ShieldFade * 0.03 + AbsorbFlash * 0.30);
		C.SetPos(0, 0);
		C.DrawTile(Texture'WoTCoop.UI.Vignette', C.ClipX, C.ClipY, 0, 0, 256, 256);
		EdgeThreadsAir(C, 90 * S, Flow * 520.0, ShieldK);
	}
	DrawFirstPersonStates(C, Src);
	// M4.7.1 (owner: "low-resolution particles circling the character"): the M4 screen-space hand motes (64 px sprites) only in
	// the previous looks - with the organic threads the Source is shown by the threads in the world
	if (class'CoopStrandFx'.static.Organic(Owner, 0, LastSource) < 0)
		DrawHandMotes(C, bSaidin);
	if (HitFlash > 0)
		DrawHitMarker(C);
}

// M4.1: exhaustion (the Source slips away: the view dims and dull, broken threads sag at the
// edges), standing in a Spirit Ward (a calm silver rim at the bottom), Mashadar close (a dark
// pulse at the edges). All restrained and away from the centre.
simulated function DrawFirstPersonStates(Canvas C, byte Src)
{
	local float K;

	if (Mine != None && Mine.ChannelState == 3)
		ExhaustFade = FMin(1.0, ExhaustFade + Dt / 0.2);
	else
		ExhaustFade = FMax(0.0, ExhaustFade - Dt / 0.6);
	if (Mine != None && Mine.WardTenths > 0)
		WardFade = FMin(1.0, WardFade + Dt / 0.4);
	else
		WardFade = FMax(0.0, WardFade - Dt / 0.6);
	if (ExhaustFade > 0)
	{
		K = ExhaustFade * (0.75 + 0.25 * Sin(Now * 3.2));
		class'CoopUI'.static.Shade(C, 0, 0, C.ClipX, C.ClipY, 1.0 - 0.25 * K);	// Shade keeps this much light
		C.Style = 3;
		class'CoopUI'.static.SetColor(C, 0.40, 0.38, 0.37, 0.35 * K);
		C.SetPos(0, 0);
		C.DrawTile(Texture'WoTCoop.UI.Vignette', C.ClipX, C.ClipY, 0, 0, 256, 256);
		class'CoopUI'.static.SetColor(C, 0.55, 0.53, 0.52, 0.5 * K);
		C.SetPos(0, C.ClipY - 80 * S);
		C.DrawTile(Texture'WoTCoop.UI.EdgeThreads', C.ClipX, 80 * S, Flow * 12.0, 64, C.ClipX / (80 * S) * 64.0, -64);
	}
	if (WardFade > 0)
	{
		C.Style = 3;
		class'CoopUI'.static.SetColor(C, 0.80, 0.78, 0.86, WardFade * (0.30 + 0.06 * Sin(Now * 1.3)));
		C.SetPos(0, C.ClipY - 110 * S);
		C.DrawTile(Texture'WoTCoop.UI.EdgeThreads', C.ClipX, 110 * S, Flow * 30.0 + 40, 64, C.ClipX / (110 * S) * 64.0, -64);
	}
	if (MashFade > 0)
	{
		K = MashFade * (0.6 + 0.4 * Sin(Now * 2.4));
		class'CoopUI'.static.Shade(C, 0, 0, C.ClipX, C.ClipY, 1.0 - 0.2 * K);
		C.Style = 3;
		class'CoopUI'.static.SetColor(C, 0.30, 0.34, 0.30, 0.45 * K);
		C.SetPos(0, 0);
		C.DrawTile(Texture'WoTCoop.UI.Vignette', C.ClipX, C.ClipY, 0, 0, 256, 256);
	}
}

simulated function EdgeThreads(Canvas C, float Hs, float Scroll, byte Src, float K)
{
	class'CoopUI'.static.SourceColor(C, Src, K);
	C.Style = 3;
	// top and bottom (row 0 of the texture is the screen edge; the bottom strip is flipped)
	C.SetPos(0, 0);
	C.DrawTile(Texture'WoTCoop.UI.EdgeThreads', C.ClipX, Hs * 0.7, Scroll, 0, C.ClipX / Hs * 64.0, 64);
	C.SetPos(0, C.ClipY - Hs);
	C.DrawTile(Texture'WoTCoop.UI.EdgeThreads', C.ClipX, Hs, -Scroll * 0.8 + 131, 64, C.ClipX / Hs * 64.0, -64);
	// left and right
	C.SetPos(0, 0);
	C.DrawTile(Texture'WoTCoop.UI.EdgeThreadsV', Hs, C.ClipY, 0, Scroll * 0.9, 64, C.ClipY / Hs * 64.0);
	C.SetPos(C.ClipX - Hs, 0);
	C.DrawTile(Texture'WoTCoop.UI.EdgeThreadsV', Hs, C.ClipY, 64, -Scroll + 77, -64, C.ClipY / Hs * 64.0);
}

simulated function EdgeThreadsAir(Canvas C, float Hs, float Scroll, float K)
{
	class'CoopUI'.static.SetColor(C, 0.86, 0.89, 0.92, K);
	C.Style = 3;
	C.SetPos(0, 0);
	C.DrawTile(Texture'WoTCoop.UI.EdgeThreadsV', Hs, C.ClipY, 0, -Scroll, 64, C.ClipY / Hs * 64.0);
	C.SetPos(C.ClipX - Hs, 0);
	C.DrawTile(Texture'WoTCoop.UI.EdgeThreadsV', Hs, C.ClipY, 64, Scroll + 200, -64, C.ClipY / Hs * 64.0);
	C.SetPos(0, C.ClipY - Hs);
	C.DrawTile(Texture'WoTCoop.UI.EdgeThreads', C.ClipX, Hs, Scroll * 1.3 + 50, 64, C.ClipX / Hs * 64.0, -64);
}

// Motes rise from below the screen at the two hands; saidin: short crackling arcs, turbulent;
// saidar: smooth glowing motes gliding up in calm curves with soft trails.
simulated function UpdateHandMotes(bool bEmit, bool bSaidin)
{
	local int i, n;
	local float Rate;

	if (bSaidin)
		Rate = 70;
	else
		Rate = 34;
	if (bEmit)
		SpawnAcc += Dt * Rate * (0.6 + 0.4 * SourceFade + ActivateFlash * 2.0);
	n = int(SpawnAcc);
	SpawnAcc -= n;
	for (i = 0; i < NH && n > 0; i++)
		if (HLife[i] <= 0)
		{
			SpawnMote(i, bSaidin, false);
			n--;
		}
	for (i = 0; i < NH; i++)
	{
		if (HLife[i] <= 0)
			continue;
		HAge[i] += Dt;
		if (HAge[i] >= HLife[i])
		{
			HLife[i] = 0;
			continue;
		}
		if (bSaidin && HSeed[i] >= 0)
		{
			HVX[i] += 900.0 * Sin(Now * 17.0 + HSeed[i] * 9.0) * Dt;
			HVY[i] += 500.0 * Cos(Now * 13.0 + HSeed[i] * 5.0) * Dt;
			if (FRand() < Dt * 16.0)
				HTex[i] = Rand(8);
		}
		else if (HSeed[i] >= 0)
			HVX[i] += 140.0 * Sin(Now * 1.9 + HSeed[i] * 6.0) * Dt;
		HX[i] += HVX[i] * Dt;
		HY[i] += HVY[i] * Dt;
	}
}

// One mote at a hand (or, bBurst, flying from the hands towards the centre for a cast).
simulated function SpawnMote(int i, bool bSaidin, bool bBurst)
{
	local float Side;

	if (FRand() < 0.5)
		Side = -1;
	else
		Side = 1;
	HX[i] = 960 + Side * (560 + 160 * FRand());
	HY[i] = 1080 + 30 - 60 * FRand();
	HAge[i] = 0;
	HSeed[i] = FRand() * 10.0;
	HTex[i] = Rand(8);
	if (bBurst)
	{
		HLife[i] = 0.32 + 0.1 * FRand();
		HVX[i] = (960 - HX[i]) / 0.42 * (0.8 + 0.3 * FRand());
		HVY[i] = (600 - HY[i]) / 0.42 * (0.8 + 0.3 * FRand());
		HSize[i] = 70 + 30 * FRand();
		HSeed[i] = -1;		// no wobble: a straight flight
	}
	else if (bSaidin)
	{
		HLife[i] = 0.28 + 0.32 * FRand();
		HVX[i] = -Side * (40 + 120 * FRand());
		HVY[i] = -(260 + 300 * FRand());
		HSize[i] = 60 + 50 * FRand();
	}
	else
	{
		HLife[i] = 0.9 + 0.6 * FRand();
		HVX[i] = -Side * (30 + 60 * FRand());
		HVY[i] = -(150 + 120 * FRand());
		HSize[i] = 26 + 16 * FRand();
	}
}

simulated function CastBurst()
{
	local int i, n;

	n = 14;
	for (i = 0; i < NH && n > 0; i++)
		if (HLife[i] <= 0)
		{
			SpawnMote(i, LastSource == 1, true);
			n--;
		}
}

simulated function DrawHandMotes(Canvas C, bool bSaidin)
{
	local int i, k;
	local float P, Env, X, Y, Sz, Kx;
	local Texture T;

	Kx = C.ClipX / 1920.0;
	for (i = 0; i < NH; i++)
	{
		if (HLife[i] <= 0)
			continue;
		P = HAge[i] / HLife[i];
		Env = FMin(P / 0.15, 1.0) * (1.0 - P);
		if (bSaidin)
		{
			T = Arcs[HTex[i]];
			if (!bClassicVfx)
				T = SThreads[HTex[i] % 4];
			Env *= 1.25;
		}
		else
		{
			T = Texture'WoTCoop.Fx.SaidarMote';
			Env *= 0.95;
		}
		class'CoopUI'.static.SourceColor(C, LastSource, Env);
		C.Style = 3;
		Sz = HSize[i] * S;
		X = HX[i] * Kx;
		Y = (HY[i] - 1080) * S + C.ClipY;
		C.SetPos(X - Sz * 0.5, Y - Sz * 0.5);
		C.DrawTile(T, Sz, Sz, 0, 0, 64, 64);
		if (!bSaidin)
			for (k = 1; k <= 3; k++)
			{
				// soft trail of the smooth saidar motes
				class'CoopUI'.static.SourceColor(C, LastSource, Env * (0.32 - k * 0.09));
				C.SetPos(X - HVX[i] * 0.03 * k * Kx - Sz * 0.45, Y - HVY[i] * 0.03 * k * S - Sz * 0.45);
				C.DrawTile(T, Sz * 0.9, Sz * 0.9, 0, 0, 64, 64);
			}
	}
}

simulated function DrawHitMarker(Canvas C)
{
	local float CX, CY, R, Sz;
	local int i;

	CX = C.ClipX * 0.5;
	CY = C.ClipY * 0.5;
	R = (14 + 8 * (1 - HitFlash)) * S;
	Sz = 14 * S;
	class'CoopUI'.static.SourceColor(C, LastSource, HitFlash);
	for (i = 0; i < 4; i++)
		class'CoopUI'.static.Glow(C, CX + R * (2 * (i % 2) - 1), CY + R * (2 * (i / 2) - 1), Sz);
}

// ---------------------------------------------------------------------------------------------
// The HUD

simulated function DrawCoop(Canvas C)
{
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	if (P == None)
		return;
	C.bNoSmooth = false;
	UpdateMashadar();
	if (Coop != None)
		DrawWaveBanner(C);
	DrawParty(C);
	if (Coop != None && (Coop.Phase == 3 || Coop.Phase == 4))
		DrawEnd(C);
	else if (P.Health > 0)
	{
		DrawHealthBar(C);
		if (Mine != None && Mine.Source != 0)
			DrawPowerAndAbilities(C);
		if (Coop != None && Coop.bDirector)
			DrawUpgrades(C, C.ClipX * 0.5, C.ClipY - 236 * S);	// M4.8: the upgrades taken, above the abilities
		if (Mine != None)
			DrawTerAngreal(C);	// M4.5 B4
		DrawInvite(C);
		DrawMashadarWarning(C);
	}
	else
		DrawFallen(C);
	DrawAnnouncement(C);
	DrawChat(C);		// M4.7.2
	if (LookLabelT > 0)
		DrawLookLabel(C);
	if (bShowHelp || HelpAutoT > 0)
		DrawHelp(C);
	C.Style = 1;
	C.DrawColor.R = 255;
	C.DrawColor.G = 255;
	C.DrawColor.B = 255;
}

// M4.1 D1: Mashadar close to the player - a warning with the distance (the tentacle's own
// actors; on network clients only if the engine replicates them to this client).
simulated function UpdateMashadar()
{
	local Actor A;
	local float D, Best;

	if (!bMashClassLoaded)
	{
		bMashClassLoaded = true;
		MashClass = class<Actor>(DynamicLoadObject("WOTPawns.MashadarTrailer", class'Class'));
	}
	if (Now >= NextMashScan)
	{
		NextMashScan = Now + 0.25;
		Best = 99999;
		if (MashClass != None && Owner != None)
			foreach AllActors(MashClass, A)
			{
				D = VSize(A.Location - Owner.Location);
				if (D < Best)
					Best = D;
			}
		MashDist = Best;
	}
	if (MashDist < 1100 && PlayerPawn(Owner) != None && PlayerPawn(Owner).Health > 0)
		MashFade = FMin(1.0, MashFade + Dt / 0.5);
	else
		MashFade = FMax(0.0, MashFade - Dt / 1.0);
}

simulated function DrawMashadarWarning(Canvas C)
{
	local float CX, Y, K;

	if (MashFade <= 0.01)
		return;
	K = MashFade * (0.75 + 0.25 * Sin(Now * 4.0));
	CX = C.ClipX * 0.5;
	Y = 128 * S;
	class'CoopUI'.static.SetColor(C, 0.72, 0.85, 0.72, K);
	class'CoopUI'.static.Icon(C, IC_MASHADAR, CX - 250 * S, Y - 6 * S, 40 * S);
	class'CoopUI'.static.SetColor(C, 0.92, 0.90, 0.86, K);
	class'CoopUI'.static.Text(C, "MASHADAR IS NEAR  -  " $ int(MashDist / 52.5) $ " m  -  KEEP AWAY", CX + 20 * S, Y, 26 * S, true, 1, 0, 1);
}

simulated function DrawWaveBanner(Canvas C)
{
	local float W, H, X, Y, CX, Px;
	local string T, Sub;

	W = 560 * S;
	H = 104 * S;
	CX = C.ClipX * 0.5;
	X = CX - W * 0.5;
	Y = 10 * S;
	class'CoopUI'.static.Panel(C, X, Y, W, H, S, 0.7);
	if (Coop.Phase == 1)
	{
		T = "WAVE " $ Coop.Wave $ " OF " $ Coop.TotalWaves;
		if (Coop.bDirector && Coop.WaveKindName != "")
			T = T $ "  -  " $ Caps(Coop.WaveKindName);
		Sub = Coop.EnemiesLeft $ " Shadowspawn remain";
		if (Coop.bDirector && Coop.WaveKind == 5)
			Sub = "Survive " $ Coop.TimerLeft $ "s  -  " $ Coop.EnemiesLeft $ " Shadowspawn";
	}
	else if (Coop.Phase == 0)
	{
		T = "PREPARE";
		Sub = "First wave in " $ Coop.SecondsLeft $ "s";
	}
	else if (Coop.Phase == 2)
	{
		T = "RESPITE";
		Sub = "Wave " $ (Coop.Wave + 1) $ " in " $ Coop.SecondsLeft $ "s";
		if (Coop.bDirector)
		{
			T = "PREPARE";
			if (Coop.bWarning)
			{
				T = "INCOMING: " $ Caps(Coop.NextKindName);
				Sub = Coop.ThreatText $ "  (" $ Coop.SecondsLeft $ "s)";
			}
			else if (Mine != None && Mine.HasOffer())
				Sub = "Choose an upgrade [U]  -  wave " $ (Coop.Wave + 1) $ " in " $ Coop.SecondsLeft $ "s";
		}
	}
	else if (Coop.Phase == 5)
	{
		T = "LOBBY";
		Sub = Coop.ReadyCount $ " of " $ Coop.PlayersTotal $ " ready   -   [F2] lobby";
	}
	else if (Coop.Phase == 3)
	{
		T = "VICTORY";
		Sub = "All " $ Coop.TotalWaves $ " waves repelled";
	}
	else
	{
		T = "DEFEAT";
		Sub = "Wave " $ Coop.Wave $ " of " $ Coop.TotalWaves;
	}
	Px = 34 * S;
	class'CoopUI'.static.SetColor(C, 0.93, 0.90, 0.84);
	class'CoopUI'.static.Text(C, T, CX, Y + 16 * S, Px, true, 1, 0, 1.5);
	class'CoopUI'.static.Divider(C, CX, Y + 58 * S, 360 * S, S, 0.8);
	if (Coop.Phase == 1)
		class'CoopUI'.static.SetColor(C, 0.95, 0.70, 0.62);
	else
		class'CoopUI'.static.SetColor(C, 0.82, 0.82, 0.80);
	if (Coop.Phase == 1)
		class'CoopUI'.static.Icon(C, IC_ENEMY, CX - class'CoopUI'.static.TextWidth(Sub, 26 * S, false) * 0.5 - 34 * S, Y + 64 * S, 30 * S);
	else if (Coop.Phase == 0 || Coop.Phase == 2)
		class'CoopUI'.static.Icon(C, IC_HOURGLASS, CX - class'CoopUI'.static.TextWidth(Sub, 26 * S, false) * 0.5 - 34 * S, Y + 64 * S, 30 * S);
	class'CoopUI'.static.SetColor(C, 0.86, 0.84, 0.80);
	class'CoopUI'.static.Text(C, Sub, CX, Y + 64 * S, 26 * S, false, 1);
	if (Coop.bDirector)
	{
		DrawThreat(C, X, Y, W, H);
		DrawObjective(C, CX, Y + H + 6 * S);
	}
}

// M4.8: where the wave comes from - one small marker per direction on the banner's lower rim, placed by the direction
// relative to where the player looks (centre = ahead, edges = to the sides, hidden behind = shown at the edge, pulsing)
simulated function DrawThreat(Canvas C, float X, float Y, float W, float H)
{
	local int i, Rel, Yaw;
	local float F, K, Px;
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	if (P == None || !(Coop.bWarning || (Coop.Phase == 1 && Now - PhaseSince < 8.0)))
		return;
	for (i = 0; i < Max(Coop.ThreatSectors, 1); i++)
	{
		Yaw = (Coop.ThreatYaw + i * 65536 / Max(Coop.ThreatSectors, 1)) & 65535;
		Rel = (Yaw - (P.ViewRotation.Yaw & 65535)) & 65535;
		if (Rel > 32768)
			Rel -= 65536;
		F = FClamp(float(Rel) / 16384.0, -1.0, 1.0);		// -1 left .. +1 right (90 degrees)
		K = 0.75 + 0.25 * Sin(Now * 6.0);
		if (Abs(Rel) > 16384)
			K = 0.5 + 0.5 * Sin(Now * 10.0);			// behind you
		Px = X + W * 0.5 + F * (W * 0.5 - 20 * S);
		class'CoopUI'.static.SetColor(C, 1.0, 0.42, 0.3, K);
		class'CoopUI'.static.Glow(C, Px, Y + H - 4 * S, 34 * S);
		class'CoopUI'.static.Icon(C, IC_ENEMY, Px - 11 * S, Y + H - 15 * S, 22 * S);
	}
}

// M4.8: the objective under the banner - its name, a bar (the seal's health, the cleansing, the survival time), the state
simulated function DrawObjective(Canvas C, float CX, float Y)
{
	local float W, F;
	local string T;

	W = 420 * S;
	// M4.8 Elite Assault: the leading Myrddraal's strength, then the word that the rest waver
	if (Coop.Phase == 1 && Coop.EliteState != 0)
	{
		class'CoopUI'.static.Shade(C, CX - W * 0.5 - 6 * S, Y - 2 * S, W + 12 * S, 44 * S, 0.45);
		if (Coop.EliteState == 1)
		{
			class'CoopUI'.static.SetColor(C, 1.0, 0.55, 0.45);
			class'CoopUI'.static.Text(C, "THE MYRDDRAAL LEADS THEM  -  KILL THE FADE", CX, Y, 20 * S, false, 1);
			class'CoopUI'.static.Shade(C, CX - W * 0.5, Y + 26 * S, W, 9 * S, 0.5);
			class'CoopUI'.static.SetColor(C, 0.85, 0.22, 0.18);
			class'CoopUI'.static.Fill(C, CX - W * 0.5, Y + 26 * S, W * Coop.EliteHealthPct / 100.0, 9 * S);
		}
		else
		{
			class'CoopUI'.static.SetColor(C, 1.0, 0.85, 0.55);
			class'CoopUI'.static.Text(C, "THE FADE IS DOWN  -  THE SHADOWSPAWN WAVER", CX, Y + 8 * S, 20 * S, false, 1);
		}
		Y += 50 * S;
	}
	if (Coop.ObjState == 0 && Coop.RewardText == "")
		return;
	if (Coop.ObjState != 0)
	{
		T = Coop.ObjText;
		if (Coop.ObjState == 2)
			T = T $ "  -  DONE";
		else if (Coop.ObjState == 3)
			T = T $ "  -  FAILED";
		else if (Coop.WaveKind == 3 && Coop.RaidersNear > 0)
			T = T $ "  -  " $ Coop.RaidersNear $ " AT THE SEAL";
		class'CoopUI'.static.Shade(C, CX - W * 0.5 - 6 * S, Y - 2 * S, W + 12 * S, 44 * S, 0.45);
		class'CoopUI'.static.SetColor(C, 0.9, 0.88, 0.82);
		class'CoopUI'.static.Text(C, T, CX, Y, 20 * S, false, 1);
		F = Coop.ObjProgress / 100.0;
		class'CoopUI'.static.Shade(C, CX - W * 0.5, Y + 26 * S, W, 9 * S, 0.5);
		if (Coop.ObjState == 3)
			class'CoopUI'.static.SetColor(C, 0.8, 0.25, 0.2);
		else if (Coop.WaveKind == 3)
			class'CoopUI'.static.SetColor(C, 0.75, 0.85, 1.0);	// the seal's strength
		else
			class'CoopUI'.static.SourceColor(C, Mine.Source, 0.95);
		class'CoopUI'.static.Fill(C, CX - W * 0.5, Y + 26 * S, W * F, 9 * S);
		Y += 50 * S;
	}
	if (Coop.RewardText != "" && Coop.Phase == 2)
	{
		class'CoopUI'.static.SetColor(C, 1.0, 0.85, 0.55);
		class'CoopUI'.static.Text(C, Coop.RewardText, CX, Y, 20 * S, false, 1);
	}
}

// M4.8: the upgrades this channeler took (a compact list above the abilities)
simulated function DrawUpgrades(Canvas C, float X, float Y)
{
	local int i, n;
	local string L;

	if (Mine == None || Mine.UpgradesTaken == 0)
		return;
	for (i = 0; i < 12; i++)
		if (Mine.UpStacks[i] > 0)
		{
			if (L != "")
				L = L $ "   ";
			L = L $ class'CoopUpgrades'.static.Title(i);
			if (Mine.UpStacks[i] > 1)
				L = L $ " x" $ Mine.UpStacks[i];
			n++;
		}
	class'CoopUI'.static.SetColor(C, 0.82, 0.80, 0.74, 0.85);
	class'CoopUI'.static.Text(C, L, X, Y, 17 * S, false, 1);
}

exec function CoopUpgrade()
{
	FindActors();
	if (Mine != None && Mine.HasOffer() && Coop != None && Coop.Phase == 2)
		OpenCoopMenu(class'CoopMenuUpgrade');
}

// Up to four players: emblem, name, host/leader/link marks, health and power.
simulated function DrawParty(Canvas C)
{
	local ChannelerInfo L[8];
	local ChannelerInfo Ch;
	local int n, i;
	local float X, Y, W, H;

	foreach AllActors(class'ChannelerInfo', Ch)
		if (n < 8 && !Ch.bDeleteMe)
		{
			if (Ch == Mine && n > 0)
			{
				L[n] = L[0];
				L[0] = Ch;
			}
			else
				L[n] = Ch;
			n++;
		}
	if (n == 0)
		return;
	W = 320 * S;
	H = 62 * S;
	X = 18 * S;
	Y = C.ClipY * 0.19;
	class'CoopUI'.static.Panel(C, X - 6 * S, Y - 10 * S, W + 12 * S, n * (H + 6 * S) + 14 * S, S, 0.45);
	for (i = 0; i < n && i < 4; i++)
	{
		DrawMember(C, L[i], X, Y, W, H);
		Y += H + 6 * S;
	}
}

simulated function DrawMember(Canvas C, ChannelerInfo Ch, float X, float Y, float W, float H)
{
	local float IX, NX, BW, K, F, MX;
	local string N;
	local bool bDown;

	bDown = !Ch.bAlive;
	if (bDown)
		K = 0.45;
	else
		K = 1.0;
	IX = X + 6 * S;
	if (Ch.Source == 1)
	{
		class'CoopUI'.static.SourceColor(C, 1, K);
		class'CoopUI'.static.Icon(C, IC_SAIDIN, IX, Y + 4 * S, 46 * S);
	}
	else if (Ch.Source == 2)
	{
		class'CoopUI'.static.SourceColor(C, 2, K);
		class'CoopUI'.static.Icon(C, IC_SAIDAR, IX, Y + 4 * S, 46 * S);
	}
	NX = IX + 54 * S;
	N = Ch.PlayerName;
	if (Ch == Mine)
		class'CoopUI'.static.SetColor(C, 1.0, 0.97, 0.90, K);
	else
		class'CoopUI'.static.SetColor(C, 0.86, 0.85, 0.82, K);
	N = class'CoopUI'.static.FitText(N, 24 * S, false, 170 * S);
	MX = NX + class'CoopUI'.static.Text(C, N, NX, Y + 2 * S, 24 * S, false) + 8 * S;
	if (Ch.Circle != None)
	{
		class'CoopUI'.static.SourceColor(C, Ch.Source, 0.9 * K);
		class'CoopUI'.static.Icon(C, IC_LINK, MX, Y + 4 * S, 22 * S);
		MX += 24 * S;
		if (Ch.Circle.Leader == Ch)
		{
			class'CoopUI'.static.SetColor(C, 0.95, 0.88, 0.70, K);
			class'CoopUI'.static.Icon(C, IC_CROWN, MX, Y + 3 * S, 22 * S);
			MX += 24 * S;
		}
	}
	if (Ch.bHost)
	{
		class'CoopUI'.static.SetColor(C, 0.95, 0.88, 0.70, K);
		class'CoopUI'.static.Icon(C, IC_HOST, MX, Y + 3 * S, 22 * S);
		MX += 24 * S;
	}
	if (Coop != None && Coop.Phase == 5 && Ch.bReady)
	{
		class'CoopUI'.static.SetColor(C, 0.70, 0.92, 0.70, K);
		class'CoopUI'.static.Icon(C, IC_READY, MX, Y + 3 * S, 22 * S);
		MX += 24 * S;
	}
	BW = W - (NX - X) - 10 * S;
	if (bDown)
	{
		class'CoopUI'.static.SetColor(C, 0.85, 0.45, 0.40);
		class'CoopUI'.static.Icon(C, IC_FALLEN, NX, Y + 30 * S, 26 * S);
		class'CoopUI'.static.Text(C, "Fallen", NX + 30 * S, Y + 31 * S, 20 * S, false);
		return;
	}
	F = float(Ch.HealthNow) / FMax(1, Ch.HealthMax);
	class'CoopUI'.static.Bar(C, NX - 6 * S, Y + 30 * S, BW, 16 * S, F, 0.78, 0.14, 0.12, false, 0);
	F = Ch.Power / FMax(1, Ch.Capacity);
	if (Ch.Source == 1)
		class'CoopUI'.static.Bar(C, NX - 6 * S, Y + 44 * S, BW, 14 * S, F, 1.0, 0.89, 0.776, true, Flow * 0.4);
	else
		class'CoopUI'.static.Bar(C, NX - 6 * S, Y + 44 * S, BW, 14 * S, F, 0.92, 0.9, 0.9, true, Flow * 0.25);
}

simulated function DrawHealthBar(Canvas C)
{
	local PlayerPawn P;
	local float X, Y, W, H, F;

	P = PlayerPawn(Owner);
	W = 330 * S;
	H = 30 * S;
	X = 70 * S;
	Y = C.ClipY - 66 * S;
	class'CoopUI'.static.Panel(C, 10 * S, Y - 22 * S, W + 120 * S, 74 * S, S, 0.0, true);
	class'CoopUI'.static.SetColor(C, 0.86, 0.26, 0.22);
	class'CoopUI'.static.Icon(C, IC_HEART, 24 * S, Y - 6 * S, 42 * S);
	F = float(P.Health) / FMax(1, P.default.Health);
	class'CoopUI'.static.Bar(C, X, Y, W, H, F, 0.80, 0.13, 0.11, false, 0);
	class'CoopUI'.static.SetColor(C, 0.95, 0.90, 0.86);
	class'CoopUI'.static.Text(C, string(Max(P.Health, 0)), X + W + 10 * S, Y - 1 * S, 28 * S, true);
	if (Mine != None && Mine.ShieldTenths > 0)
	{
		F = float(Mine.ShieldTenths) / FMax(1, Mine.ShieldMaxTenths);
		class'CoopUI'.static.SetColor(C, 0.86, 0.89, 0.92, 0.9 + 0.1 * AbsorbFlash);
		class'CoopUI'.static.Icon(C, IC_SHIELD, 26 * S, Y - 52 * S, 36 * S);
		class'CoopUI'.static.Bar(C, X, Y - 44 * S, W * 0.7, 22 * S, F, 0.80 + 0.2 * AbsorbFlash, 0.84 + 0.16 * AbsorbFlash, 0.90, true, -Flow * 1.2);
		class'CoopUI'.static.SetColor(C, 0.90, 0.92, 0.95);
		class'CoopUI'.static.Text(C, "AIR SHIELD  " $ class'CoopUI'.static.Seconds1(Mine.ShieldTenths / 10.0) $ "s",
			X + W * 0.7 + 10 * S, Y - 45 * S, 20 * S, true, 0, 0, 1);
		Y -= 40 * S;
	}
	if (Mine != None && Mine.WardTenths > 0)
	{
		F = float(Mine.WardTenths) / FMax(1, Mine.WardMaxTenths);
		class'CoopUI'.static.SetColor(C, 0.86, 0.84, 0.92, 0.95);
		class'CoopUI'.static.Icon(C, IC_WARD, 26 * S, Y - 52 * S, 36 * S);
		class'CoopUI'.static.Bar(C, X, Y - 44 * S, W * 0.7, 22 * S, F, 0.84, 0.82, 0.92, true, Flow * 0.5);
		class'CoopUI'.static.SetColor(C, 0.92, 0.90, 0.96);
		class'CoopUI'.static.Text(C, "SPIRIT WARD  " $ class'CoopUI'.static.Seconds1(Mine.WardTenths / 10.0) $ "s",
			X + W * 0.7 + 10 * S, Y - 45 * S, 20 * S, true, 0, 0, 1);
	}
}

// Power bar, channeling state and the ability slots (bottom centre).
simulated function DrawPowerAndAbilities(Canvas C)
{
	local float SW, Gap, Total, X0, Y0, BY, F, CX;
	local int i;
	local string St;

	SW = 74 * S;
	Gap = 10 * S;
	Total = 9 * SW + 8 * Gap;
	CX = C.ClipX * 0.5;
	X0 = CX - Total * 0.5;
	Y0 = C.ClipY - SW - 34 * S;
	BY = Y0 - 46 * S;
	class'CoopUI'.static.Panel(C, X0 - 30 * S, BY - 54 * S, Total + 60 * S, C.ClipY - (BY - 54 * S) + 20 * S, S, 0.55);
	// emblem + power bar
	if (Mine.Source == 1)
	{
		class'CoopUI'.static.SourceColor(C, 1, 0.9 + 0.3 * ActivateFlash);
		class'CoopUI'.static.Icon(C, IC_SAIDIN, X0 - 6 * S, BY - 14 * S, 58 * S);
	}
	else
	{
		class'CoopUI'.static.SourceColor(C, 2, 0.9 + 0.3 * ActivateFlash);
		class'CoopUI'.static.Icon(C, IC_SAIDAR, X0 - 6 * S, BY - 14 * S, 58 * S);
	}
	F = Mine.Power / FMax(1, Mine.Capacity);
	if (Mine.Source == 1)
		class'CoopUI'.static.Bar(C, X0 + 56 * S, BY, Total - 150 * S, 32 * S, F, 1.0, 0.89, 0.776, true, Flow * 0.6);
	else
		class'CoopUI'.static.Bar(C, X0 + 56 * S, BY, Total - 150 * S, 32 * S, F, 0.95, 0.93, 0.935, true, Flow * 0.3);
	class'CoopUI'.static.SetColor(C, 0.98, 0.96, 0.92);
	class'CoopUI'.static.Text(C, int(Mine.Power) $ " / " $ int(Mine.Capacity), X0 + Total + 4 * S, BY + 2 * S, 26 * S, true, 2);
	// state line
	St = StateLine();
	DrawSensed(C, X0 + 56 * S, BY - 38 * S);	// M4.5 C7
	if (Mine.ChannelState == 3)
		class'CoopUI'.static.SetColor(C, 0.92, 0.55, 0.45);
	else if (IsHolding())
		class'CoopUI'.static.SourceColor(C, Mine.Source, 1.0);
	else
		class'CoopUI'.static.SetColor(C, 0.72, 0.71, 0.69);
	class'CoopUI'.static.Text(C, St, CX + 28 * S, BY - 40 * S, 22 * S, true, 1, 0, 1);
	// slots
	for (i = 0; i < 9; i++)
		DrawSlot(C, i, X0 + i * (SW + Gap), Y0, SW);
	// a refused cast says why, right above the bar (M4.1)
	if (FailFlash > 0 && FailText != "")
	{
		class'CoopUI'.static.SetColor(C, 1.0, 0.52, 0.44, FMin(1.0, FailFlash * 1.6));
		class'CoopUI'.static.Text(C, FailText, CX, BY - 82 * S, 26 * S, true, 1, 0, 1);
	}
	if (Mine.ChannelState == 3)
	{
		class'CoopUI'.static.SetColor(C, 0.82, 0.62, 0.56, 0.8 + 0.2 * Sin(Now * 3.2));
		class'CoopUI'.static.Icon(C, IC_EXHAUST, X0 - 6 * S, BY - 64 * S, 40 * S);
	}
}

// M4.1: is this player's Fire Stream pouring right now (slot highlight)?
simulated function bool MyFireActive()
{
	local CoopFireStream F;

	foreach AllActors(class'CoopFireStream', F)
		if (F.Caster == Owner && !F.bEnded)
			return true;
	return false;
}

simulated function string StateLine()
{
	local string N;

	N = Caps(Mine.SourceName());
	if (Mine.ChannelState == 3)
		return N $ "  -  EXHAUSTED  " $ class'CoopUI'.static.Seconds1(Mine.ExhaustTenths / 10.0) $ "s";
	if (Mine.ChannelState == 2 && Mine.Circle != None)
	{
		if (Mine.Circle.Leader == Mine)
			return "YOU LEAD A CIRCLE OF " $ Mine.Circle.NumMembers $ "  -  x" $ class'CoopUI'.static.Seconds1(Mine.Circle.Boost());
		if (Mine.Circle.Leader != None)
			return "LINKED  -  " $ Caps(Mine.Circle.Leader.PlayerName) $ " DIRECTS THE FLOWS";
		return "LINKED";
	}
	if (InterruptT > 0)
		return InterruptText;
	if (EmbraceT > 0 && (Mine.ChannelState == 1 || Mine.ChannelState == 2))
		return N $ "  -  EMBRACING THE SOURCE";
	if (Mine.ChannelState == 1)
		return N $ "  -  HOLDING THE SOURCE";
	return "THE SOURCE IS RELEASED  -  [" $ KeySource $ "] EMBRACE";
}

// M4.5 C7: a faint cue while an enemy that can sense the One Power senses this player (the server's
// detection result - never shown when nothing is sensing). Above the power bar, left of the state.
simulated function DrawSensed(Canvas C, float X, float Y)
{
	if (SenseFade <= 0.01 || Mine == None)
		return;
	class'CoopUI'.static.SetColor(C, 0.80, 0.68, 0.86, SenseFade * (0.75 + 0.25 * Sin(Now * 2.6)));
	class'CoopUI'.static.Text(C, "SENSED", X, Y, 20 * S, true, 0);
}

// M4.5 B4: the original ter'angreal carried - separate from the nine weave slots, bottom right.
// Selected item (icon, name, charges, key), the others as small marks; the resonance bonus if any.
simulated function DrawTerAngreal(Canvas C)
{
	local float W, H, X, Y, IS, TX;
	local int i;
	local Inventory Inv;
	local string Bonus, Charges;

	if (Mine.TerCount == 0 && TerFlash <= 0)
		return;
	IS = 64;		// the game's status icon is drawn at its own 64 px whatever the scale (measured)
	W = 290 * S + IS;
	H = FMax(112 * S, IS + 44 * S);
	X = C.ClipX - W - 24 * S;
	Y = C.ClipY - H - 24 * S;
	class'CoopUI'.static.Panel(C, X, Y, W, H, S, 0.55);
	class'CoopUI'.static.SetColor(C, 0.80, 0.77, 0.70);
	class'CoopUI'.static.Text(C, "TER'ANGREAL", X + 16 * S, Y + 10 * S, 18 * S, true);
	if (Mine.TerCount > 1)
		class'CoopUI'.static.Text(C, string(TerSel + 1) $ " / " $ Mine.TerCount, X + 150 * S, Y + 10 * S, 18 * S, true);	// M4.7
	if (Mine.TerCount == 0)
	{
		class'CoopUI'.static.SetColor(C, 0.92, 0.84, 0.70, TerFlash);
		class'CoopUI'.static.Text(C, TerFlashText, X + 16 * S, Y + 44 * S, 22 * S, true);
		return;
	}
	TX = X + 14 * S + IS + 12 * S;
	Inv = FindTer(Mine.TerName[TerSel]);
	if (AngrealInventory(Inv) != None)
	{
		// the game's own status icon of the item (its rarity frame and artwork)
		C.Style = 2;
		C.DrawColor.R = 255; C.DrawColor.G = 255; C.DrawColor.B = 255;
		AngrealInventory(Inv).DrawStatusIconAt(C, X + 14 * S, Y + 32 * S);
		C.Style = 1;
	}
	if (Mine.TerMaxCharges[TerSel] >= 999)
		Charges = "UNLIMITED";
	else
		Charges = Mine.TerCharges[TerSel] $ " / " $ Mine.TerMaxCharges[TerSel];
	class'CoopUI'.static.SetColor(C, 0.98, 0.95, 0.88, 0.9 + 0.1 * TerFlash);
	class'CoopUI'.static.Text(C, Caps(Mine.TerTitle[TerSel]), TX, Y + 34 * S, 22 * S, true);
	class'CoopUI'.static.SetColor(C, 0.86, 0.85, 0.82);
	class'CoopUI'.static.Text(C, Charges $ "    [" $ KeyTerUse $ "] USE  [" $ KeyTerNext $ "] NEXT", TX, Y + 62 * S, 17 * S, false);
	Bonus = TerBonusText(Mine.TerName[TerSel]);
	if (Bonus != "")
	{
		class'CoopUI'.static.SourceColor(C, Mine.Source, 0.85);
		class'CoopUI'.static.Text(C, Bonus, TX, Y + 84 * S, 15 * S, false);
	}
	for (i = 0; i < Mine.TerCount; i++)
	{
		if (i == TerSel)
			class'CoopUI'.static.SetColor(C, 1.0, 0.93, 0.80);
		else
			class'CoopUI'.static.SetColor(C, 0.55, 0.54, 0.52);
		class'CoopUI'.static.Text(C, "|", X + W - (Mine.TerCount - i) * 12 * S - 10 * S, Y + 10 * S, 18 * S, true);
	}
	if (TerFlash > 0 && TerFlashText != "")
	{
		class'CoopUI'.static.SetColor(C, 0.95, 0.86, 0.66, TerFlash);
		class'CoopUI'.static.Text(C, TerFlashText, X + W * 0.5, Y - 28 * S, 22 * S, true, 1);
	}
}

// The weave resonance of an item (the same table as ChannelerInfo.TerItemFactor), for the panel.
simulated function string TerBonusText(string ItemClass)
{
	local int El;
	local float F;

	F = class'ChannelerInfo'.static.TerItemFactor(StringToName(ItemClass), El);
	if (El < 0)
		return "";
	return ElementName(El) $ " WEAVES COST " $ int((1.0 - F) * 100 + 0.5) $ "% LESS";
}

simulated function name StringToName(string N)
{
	switch (N)
	{
		case "AngrealInvFireball": return 'AngrealInvFireball';
		case "AngrealInvDart": return 'AngrealInvDart';
		case "AngrealInvShield": return 'AngrealInvShield';
		case "AngrealInvExpWard": return 'AngrealInvExpWard';
		case "AngrealInvSoulBarb": return 'AngrealInvSoulBarb';
		case "AngrealInvAirShield": return 'AngrealInvAirShield';
		case "AngrealInvWaterShield": return 'AngrealInvWaterShield';
		case "AngrealInvFireShield": return 'AngrealInvFireShield';
		case "AngrealInvEarthShield": return 'AngrealInvEarthShield';
		case "AngrealInvSpiritShield": return 'AngrealInvSpiritShield';
	}
	return 'None';
}

static function string ElementName(int El)
{
	switch (El)
	{
		case 0: return "AIR";
		case 1: return "WATER";
		case 2: return "FIRE";
		case 3: return "EARTH";
		case 4: return "SPIRIT";
	}
	return "";
}

// The carried item (inventory is replicated to its owner; used for the icon only).
// M4.7 (open since M4.5): the original selection keys change the game's own selected item; the co-op panel now follows
// it, so whichever keys the player uses, the panel shows what G will use
simulated function SyncTerSelection()
{
	local WOTPlayer P;
	local int i;

	P = WOTPlayer(Owner);
	if (P == None || Mine == None || P.SelectedItem == LastGameSel)
		return;
	LastGameSel = P.SelectedItem;
	if (LastGameSel == None)
		return;
	for (i = 0; i < Mine.TerCount; i++)
		if (Mine.TerName[i] == string(LastGameSel.Class.Name) && i != TerSel)
		{
			TerSel = i;
			TerFlash = 1.0;
			TerFlashText = Caps(Mine.TerTitle[TerSel]);
			return;
		}
}

simulated function Inventory FindTer(string ClassName)
{
	local Inventory Inv;

	if (Owner == None)
		return None;
	for (Inv = Pawn(Owner).Inventory; Inv != None; Inv = Inv.Inventory)
		if (string(Inv.Class.Name) == ClassName)
			return Inv;
	return None;
}

// Slot 0: the Source (embrace/release); 1..5: weaves (HUD slot i-1).
simulated function DrawSlot(Canvas C, int i, float X, float Y, float SW)
{
	local int W, Ic;
	local float Cost, K, F, IS;
	local bool bUsable, bCooling;
	local string Key, Label;

	if (i == 0)
	{
		Ic = IC_SOURCE;
		Key = KeySource;
		Label = "Source";
		bUsable = Mine.ChannelState != 3;
	}
	else
	{
		W = i - 1;
		Key = KeyWeave[W];
		Cost = WeaveCost(W);
		bCooling = Mine.Cool[W] > 0;
		bUsable = Mine.ChannelState != 3 && Mine.Power >= Cost && !bCooling;
		if (W == 4)
			bUsable = bUsable && Mine.Circle != None && Mine.Circle.Leader == Mine;
		else if (Mine.Circle != None && Mine.Circle.Leader != Mine)
			bUsable = false;
		switch (W)
		{
			case 0: Ic = IC_LANCE; Label = "Lance"; break;
			case 1: Ic = IC_SHIELD; Label = "Shield"; break;
			case 2: Ic = IC_SHOCKWAVE; Label = "Shockwave"; break;
			case 3: Ic = IC_BIND; Label = "Bind"; break;
			case 4: Ic = IC_CIRCLE; Label = "Circle"; break;
			case 5: Ic = IC_FIRE; Label = "Fire"; break;
			case 6: Ic = IC_WARD; Label = "Ward"; break;
			case 7: Ic = IC_ORB; Label = "Light"; break;
		}
		// M4.2: the Light Orb slot dismisses a shining orb (always usable then, no cost)
		if (W == 7 && Mine.OrbHalves > 0)
			bUsable = true;
	}
	class'CoopUI'.static.Shade(C, X + 6 * S, Y + 6 * S, SW - 12 * S, SW - 12 * S, 0.30);
	// active highlights: the Source slot while holding, the shield slot while the shield stands,
	// the slot just cast
	K = 0;
	if (i == 0 && IsHolding())
		K = 0.45 + 0.35 * ActivateFlash;
	if (i == 2 && Mine.ShieldTenths > 0)
		K = 0.5;
	if (i > 0 && Mine.LastCastSlot == i - 1)
		K = FMax(K, CastFlash * 0.9);
	if (i == 6 && MyFireActive())
		K = 0.55 + 0.3 * Sin(Now * 18.0);
	if (i == 7 && Mine.WardTenths > 0)
		K = FMax(K, 0.4);
	if (i == 8 && Mine.OrbHalves > 0)
		K = FMax(K, 0.42 + 0.12 * Sin(Now * 2.4));
	if (K > 0)
	{
		class'CoopUI'.static.SourceColor(C, Mine.Source, K);
		class'CoopUI'.static.Glow(C, X + SW * 0.5, Y + SW * 0.5, SW * 1.5);
	}
	// refused: a red pulse on the slot that was pressed
	if (i > 0 && FailFlash > 0 && FailSlotShown == i - 1)
	{
		class'CoopUI'.static.SetColor(C, 1.0, 0.25, 0.18, FailFlash * (0.6 + 0.4 * Sin(Now * 30.0)));
		class'CoopUI'.static.Glow(C, X + SW * 0.5, Y + SW * 0.5, SW * 1.6);
	}
	IS = SW * 0.66;
	if (bUsable)
		class'CoopUI'.static.SourceColor(C, Mine.Source, 1.0);
	else if (bCooling)
		class'CoopUI'.static.SetColor(C, 0.55, 0.55, 0.55);
	else
		class'CoopUI'.static.SetColor(C, 0.42, 0.38, 0.36);
	class'CoopUI'.static.Icon(C, Ic, X + (SW - IS) * 0.5, Y + (SW - IS) * 0.42, IS);
	if (bCooling)
	{
		F = float(Mine.Cool[W]) / FMax(1, Mine.CoolMax[W]);
		class'CoopUI'.static.Shade(C, X + 6 * S, Y + 6 * S, SW - 12 * S, (SW - 12 * S) * F, 0.35);
		class'CoopUI'.static.SetColor(C, 1, 1, 1);
		class'CoopUI'.static.Text(C, class'CoopUI'.static.Seconds1(Mine.Cool[W] / 10.0), X + SW * 0.5, Y + SW * 0.28, 30 * S, true, 1);
	}
	C.Style = 3;
	class'CoopUI'.static.SetColor(C, 1, 1, 1, 0.85);
	C.SetPos(X, Y);
	C.DrawTile(Texture'WoTCoop.UI.Slot', SW, SW, 0, 0, 128, 128);
	// M4.7.1: the Fire slot also carries the Fireball (tap): a small ball in its corner, lit when it can be thrown,
	// filling while it cools down
	if (i == 6)
		DrawFireballPip(C, X + SW - 20 * S, Y + 2 * S, 18 * S);
	// M4.2: remaining time of the Light Orb, a thin bar of the source's white along the slot's top
	if (i == 8 && Mine.OrbHalves > 0)
	{
		F = float(Mine.OrbHalves) / FMax(1, Mine.OrbMaxHalves);
		class'CoopUI'.static.Shade(C, X + 6 * S, Y - 9 * S, SW - 12 * S, 6 * S, 0.2);
		class'CoopUI'.static.SourceColor(C, Mine.Source, 0.95);
		class'CoopUI'.static.Fill(C, X + 6 * S, Y - 9 * S, (SW - 12 * S) * F, 6 * S);
	}
	// key (bottom left) and cost (top right)
	class'CoopUI'.static.Shade(C, X - 4 * S, Y + SW - 22 * S, 26 * S, 24 * S, 0.2);
	class'CoopUI'.static.SetColor(C, 0.98, 0.95, 0.88);
	class'CoopUI'.static.Text(C, Key, X + 9 * S, Y + SW - 22 * S, 19 * S, true, 1);
	if (i > 0)
	{
		if (Mine.Power >= Cost)
			class'CoopUI'.static.SetColor(C, 0.80, 0.80, 0.80);
		else
			class'CoopUI'.static.SetColor(C, 0.95, 0.45, 0.38);
		class'CoopUI'.static.Text(C, string(int(Cost + 0.5)), X + SW - 9 * S, Y + 5 * S, 18 * S, false, 2);
	}
	class'CoopUI'.static.SetColor(C, 0.78, 0.77, 0.74);
	class'CoopUI'.static.Text(C, Label, X + SW * 0.5, Y + SW + 2 * S, 18 * S, false, 1);
}

simulated function DrawFireballPip(Canvas C, float X, float Y, float D)
{
	local float F;
	local bool bReady;

	bReady = Mine.Cool[8] == 0 && Mine.ChannelState != 3 && Mine.Power >= WeaveCost(8) && (Mine.Circle == None || Mine.Circle.Leader == Mine);
	class'CoopUI'.static.Shade(C, X - 2 * S, Y - 2 * S, D + 4 * S, D + 4 * S, 0.35);
	if (bReady)
		class'CoopUI'.static.SetColor(C, 1.0, 0.62, 0.22, 0.95);
	else
		class'CoopUI'.static.SetColor(C, 0.45, 0.4, 0.36, 0.8);
	class'CoopUI'.static.Glow(C, X + D * 0.5, Y + D * 0.5, D * 1.1);
	if (Mine.Cool[8] > 0)
	{
		F = float(Mine.Cool[8]) / FMax(1, Mine.CoolMax[8]);
		class'CoopUI'.static.Shade(C, X, Y, D, D * F, 0.5);
	}
}

simulated function float WeaveCost(int W)
{
	switch (W)
	{
		case 0: return class'CoopWeaveLance'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveLance'.default.ElementMask);
		case 1: return class'CoopWeaveShield'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveShield'.default.ElementMask);
		case 2: return class'CoopWeaveShockwave'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveShockwave'.default.ElementMask);
		case 3: return class'CoopWeaveBind'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveBind'.default.ElementMask);
		case 4: return class'CoopCircleLance'.default.PowerCost / Mine.ElementFactor(class'CoopCircleLance'.default.ElementMask);
		case 5: return class'CoopWeaveFire'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveFire'.default.ElementMask);
		case 6: return class'CoopWeaveWard'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveWard'.default.ElementMask);
		case 7: return class'CoopWeaveOrb'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveOrb'.default.ElementMask);
		case 8: return class'CoopWeaveFireball'.default.PowerCost / Mine.ElementFactor(class'CoopWeaveFireball'.default.ElementMask);
	}
	return 0;
}

simulated function DrawInvite(Canvas C)
{
	local float W, H, X, Y, CX;
	local string T;

	if (Mine == None || Mine.PendingInviteFrom == None)
		return;
	W = 620 * S;
	H = 96 * S;
	CX = C.ClipX * 0.5;
	X = CX - W * 0.5;
	Y = C.ClipY * 0.58;
	class'CoopUI'.static.Panel(C, X, Y, W, H, S, 0.9);
	class'CoopUI'.static.SourceColor(C, Mine.PendingInviteFrom.Source, 0.9 + 0.1 * Sin(Now * 4.0));
	class'CoopUI'.static.Icon(C, IC_LINK, X + 22 * S, Y + 20 * S, 56 * S);
	T = Caps(Mine.PendingInviteFrom.PlayerName) $ " OFFERS TO LINK";
	class'CoopUI'.static.SetColor(C, 0.97, 0.94, 0.88);
	class'CoopUI'.static.Text(C, T, CX + 30 * S, Y + 16 * S, 26 * S, true, 1, 0, 1);
	class'CoopUI'.static.SetColor(C, 0.86, 0.85, 0.82);
	if (Mine.ChannelState == 1)
		class'CoopUI'.static.Text(C, "[" $ KeyAccept $ "] Accept      [" $ KeyDecline $ "] Decline", CX + 30 * S, Y + 52 * S, 24 * S, false, 1);
	else	// M4.5 C6: only a channeler holding the Source can be linked
		class'CoopUI'.static.Text(C, "[" $ KeySource $ "] Embrace the Source, then [" $ KeyAccept $ "] Accept      [" $ KeyDecline $ "] Decline",
			CX + 30 * S, Y + 52 * S, 22 * S, false, 1);
}

simulated function DrawFallen(Canvas C)
{
	local float CX, CY;
	local string Sub;

	class'CoopUI'.static.Shade(C, 0, 0, C.ClipX, C.ClipY, 0.55);
	CX = C.ClipX * 0.5;
	CY = C.ClipY * 0.36;
	class'CoopUI'.static.SetColor(C, 0.88, 0.40, 0.34);
	class'CoopUI'.static.Icon(C, IC_FALLEN, CX - 40 * S, CY - 90 * S, 80 * S);
	class'CoopUI'.static.SetColor(C, 0.95, 0.88, 0.84);
	class'CoopUI'.static.Text(C, "YOU HAVE FALLEN", CX, CY, 60 * S, true, 1, 0, 2);
	if (Mine != None && Mine.DeathCause != "")
	{
		class'CoopUI'.static.SetColor(C, 0.86, 0.80, 0.76);
		class'CoopUI'.static.Text(C, Mine.DeathCause, CX, CY + 76 * S, 30 * S, false, 1);
	}
	if (Coop != None && Coop.Phase == 1)
		Sub = "You rise again when the wave is repelled.  " $ Coop.EnemiesLeft $ " Shadowspawn remain.";
	else if (Coop != None && (Coop.Phase == 0 || Coop.Phase == 2))
		Sub = "Rising...  [" $ KeyRise $ "] to rise now";
	else
		Sub = "";
	class'CoopUI'.static.SetColor(C, 0.82, 0.82, 0.80);
	class'CoopUI'.static.Text(C, Sub, CX, CY + 124 * S, 26 * S, false, 1);
}

// Victory / defeat: the outcome over a darkened view (the results table follows, M4 A3/D3).
simulated function DrawEnd(Canvas C)
{
	local float CX, CY;

	class'CoopUI'.static.Shade(C, 0, 0, C.ClipX, C.ClipY, 0.6);
	CX = C.ClipX * 0.5;
	CY = C.ClipY * 0.30;
	if (Coop.Phase == 3)
	{
		class'CoopUI'.static.SetColor(C, 1.0, 0.94, 0.82);
		class'CoopUI'.static.Text(C, "VICTORY", CX, CY, 84 * S, true, 1, 0, 4);
		class'CoopUI'.static.SetColor(C, 0.88, 0.86, 0.82);
		class'CoopUI'.static.Text(C, "Dawn breaks over Aridhol. All " $ Coop.TotalWaves $ " waves repelled.", CX, CY + 110 * S, 30 * S, false, 1);
	}
	else
	{
		class'CoopUI'.static.SetColor(C, 0.90, 0.42, 0.36);
		class'CoopUI'.static.Text(C, "DEFEAT", CX, CY, 84 * S, true, 1, 0, 4);
		class'CoopUI'.static.SetColor(C, 0.86, 0.80, 0.78);
		class'CoopUI'.static.Text(C, "Mashadar's city has claimed the defenders - wave " $ Coop.Wave $ " of " $ Coop.TotalWaves $ ".", CX, CY + 110 * S, 30 * S, false, 1);
	}
	class'CoopUI'.static.Divider(C, CX, CY + 100 * S, 560 * S, S, 0.9);
}

simulated function DrawAnnouncement(Canvas C)
{
	local float K, CX, Y;

	if (AnnounceT <= 0 || AnnounceTitle == "")
		return;
	K = FMin(1.0, FMin((3.0 - AnnounceT) / 0.3, AnnounceT / 0.8));
	CX = C.ClipX * 0.5;
	Y = C.ClipY * 0.24;
	class'CoopUI'.static.SetColor(C, 0.97, 0.93, 0.86, K);
	class'CoopUI'.static.Text(C, AnnounceTitle, CX, Y, 72 * S, true, 1, 0, 3);
	class'CoopUI'.static.Divider(C, CX, Y + 92 * S, 520 * S, S, K);
	class'CoopUI'.static.SetColor(C, 0.86, 0.84, 0.80, K);
	class'CoopUI'.static.Text(C, AnnounceSub, CX, Y + 104 * S, 30 * S, false, 1);
}

simulated function DrawLookLabel(Canvas C)
{
	local float K;

	K = FMin(1.0, LookLabelT / 0.6);
	class'CoopUI'.static.SetColor(C, 0.95, 0.93, 0.88, K);
	class'CoopUI'.static.Text(C, LookLabel, C.ClipX - 24 * S, 150 * S, 26 * S, false, 2, 1);
}

simulated function DrawHelp(Canvas C)
{
	local float W, H, X, Y, LX, RX, R;

	W = 900 * S;
	H = 864 * S;
	X = (C.ClipX - W) * 0.5;
	Y = (C.ClipY - H) * 0.42;
	class'CoopUI'.static.Panel(C, X, Y, W, H, S, 0.9);
	class'CoopUI'.static.SetColor(C, 0.96, 0.92, 0.85);
	class'CoopUI'.static.Text(C, "CONTROLS", X + W * 0.5, Y + 26 * S, 40 * S, true, 1, 0, 2);
	class'CoopUI'.static.Divider(C, X + W * 0.5, Y + 76 * S, 480 * S, S, 0.8);
	LX = X + 60 * S;
	RX = X + 250 * S;
	Y += 96 * S;
	R = 34 * S;
	HelpRow(C, LX, RX, Y, KeySource, "Embrace or release the Source");
	HelpRow(C, LX, RX, Y + R, KeyWeave[0] $ " / Left mouse", "Lance of Air - strikes the nearest Shadowspawn in sight");
	HelpRow(C, LX, RX, Y + 2 * R, KeyWeave[1], "Air Shield - turns aside most ranged blows");
	HelpRow(C, LX, RX, Y + 3 * R, KeyWeave[2], "Earth Shockwave - heaves the ground around you");
	HelpRow(C, LX, RX, Y + 4 * R, KeyWeave[3], "Water Bind - holds a Shadowspawn in place");
	HelpRow(C, LX, RX, Y + 5 * R, KeyWeave[4], "Circle Lance - only the circle's leader");
	if (FireInput == 1)
		HelpRow(C, LX, RX, Y + 6 * R, KeyWeave[5] $ " / " $ KeyFireball, "Fire Stream (again to stop) / Fireball");
	else
		HelpRow(C, LX, RX, Y + 6 * R, KeyWeave[5], "Fire - tap: Fireball; hold: Fire Stream (release to stop)");
	HelpRow(C, LX, RX, Y + 7 * R, KeyWeave[6], "Spirit Ward - protects and heals everyone inside");
	HelpRow(C, LX, RX, Y + 8 * R, KeyWeave[7], "Light Orb - a light that follows you; again to dismiss");
	if (Coop != None && Coop.bDirector)
		HelpRow(C, LX, RX, Y + 9 * R, "U", "Upgrade choice between waves (opens by itself)");
	HelpRow(C, LX, RX, Y + 9 * R, KeyLink, "Offer to link with the channeler you look at");
	HelpRow(C, LX, RX, Y + 10 * R, KeyAccept $ " / " $ KeyDecline, "Accept / decline an offer to link");
	HelpRow(C, LX, RX, Y + 11 * R, KeyTerUse $ " / " $ KeyTerNext, "Use the selected ter'angreal - next ter'angreal");
	HelpRow(C, LX, RX, Y + 12 * R, KeyRise, "Rise again (between waves)");
	HelpRow(C, LX, RX, Y + 13 * R, KeyLook $ " / " $ KeyAtmo, "Look: remastered / original  -  night mist on / off");
	HelpRow(C, LX, RX, Y + 14 * R, KeyAO $ " / " $ KeyShadows $ " / " $ KeySpell, "Compare: ambient occlusion - shadows - spell lights");
	HelpRow(C, LX, RX, Y + 15 * R, KeyVfx, "Compare: new effects / classic effects");
	HelpRow(C, LX, RX, Y + 16 * R, KeyCamera, "First person / third person (camera options: Cooperative Survival > Controls)");
	HelpRow(C, LX, RX, Y + 17 * R, KeyHelp, "Show or hide this panel");
	class'CoopUI'.static.SetColor(C, 0.72, 0.71, 0.68);
	class'CoopUI'.static.Text(C, "Men touch saidin, women saidar. A woman forms a circle; men may not outnumber women.",
		X + W * 0.5, Y + 18 * R + 6 * S, 20 * S, false, 1);
	class'CoopUI'.static.Text(C, "Weaving embraces the Source. Holding it lets you link - and lets a Fade sense you.",
		X + W * 0.5, Y + 19 * R + 6 * S, 20 * S, false, 1);
}

simulated function HelpRow(Canvas C, float LX, float RX, float Y, string K, string T)
{
	class'CoopUI'.static.SetColor(C, 1.0, 0.93, 0.80);
	class'CoopUI'.static.Text(C, K, LX, Y, 22 * S, true);
	class'CoopUI'.static.SetColor(C, 0.86, 0.85, 0.82);
	class'CoopUI'.static.Text(C, T, RX, Y, 24 * S, false);
}

// ---------------------------------------------------------------------------------------------
// Key labels from the player's actual bindings (KEYNAME / KEYBINDING), defaults otherwise

simulated function ScanKeys()
{
	local PlayerPawn P;
	local int i;
	local string K, B;

	bKeysScanned = true;
	KeySource = "Q";
	KeyWeave[0] = "1";
	KeyWeave[1] = "2";
	KeyWeave[2] = "3";
	KeyWeave[3] = "4";
	KeyWeave[4] = "5";
	KeyWeave[5] = "6";
	KeyWeave[6] = "7";
	KeyWeave[7] = "8";
	KeyAtmo = "F9";
	KeySpell = "F10";
	KeyAO = "F6";
	KeyShadows = "F11";
	KeyAccept = "F";
	KeyDecline = "V";
	KeyRise = "R";
	KeyHelp = "F1";
	KeyLook = "F7";
	KeyLink = "C";
	KeyTerUse = "G";
	KeyTerNext = "H";
	KeyVfx = "F3";
	KeyCamera = "V";
	P = PlayerPawn(Owner);
	if (P == None)
		return;
	for (i = 1; i < 255; i++)
	{
		K = P.ConsoleCommand("KEYNAME " $ i);
		if (K == "" || InStr(K, "Mouse") >= 0 || InStr(K, "Joy") >= 0)
			continue;
		B = Caps(P.ConsoleCommand("KEYBINDING " $ K));
		if (B == "")
			continue;
		if (InStr(B, "TOGGLESOURCE") >= 0)
			KeySource = K;
		else if (InStr(B, "WEAVE LANCE") >= 0)
			KeyWeave[0] = K;
		else if (InStr(B, "WEAVE SHIELD") >= 0)
			KeyWeave[1] = K;
		else if (InStr(B, "WEAVE SHOCKWAVE") >= 0)
			KeyWeave[2] = K;
		else if (InStr(B, "WEAVE BIND") >= 0)
			KeyWeave[3] = K;
		else if (InStr(B, "CIRCLE CAST") >= 0)
			KeyWeave[4] = K;
		else if (InStr(B, "WEAVE FIREBALL") >= 0)
			KeyFireball = K;
		else if (InStr(B, "WEAVE FIRE") >= 0)
			KeyWeave[5] = K;
		else if (InStr(B, "WEAVE WARD") >= 0)
			KeyWeave[6] = K;
		else if (InStr(B, "WEAVE LIGHT") >= 0 || InStr(B, "WEAVE ORB") >= 0)
			KeyWeave[7] = K;
		else if (InStr(B, "TOGGLEATMOSPHERE") >= 0)
			KeyAtmo = K;
		else if (InStr(B, "TOGGLESPELLLIGHTS") >= 0)
			KeySpell = K;
		else if (InStr(B, "TOGGLEAO") >= 0)
			KeyAO = K;
		else if (InStr(B, "TOGGLESHADOWS") >= 0)
			KeyShadows = K;
		else if (InStr(B, "CIRCLE ACCEPT") >= 0)
			KeyAccept = K;
		else if (InStr(B, "CIRCLE DECLINE") >= 0)
			KeyDecline = K;
		else if (InStr(B, "RISE") >= 0)
			KeyRise = K;
		else if (InStr(B, "COOPHELP") >= 0)
			KeyHelp = K;
		else if (InStr(B, "TOGGLELOOK") >= 0)
			KeyLook = K;
		else if (InStr(B, "LINKLOOK") >= 0)
			KeyLink = K;
		else if (InStr(B, "TERANGREAL USE") >= 0)
			KeyTerUse = K;
		else if (InStr(B, "TERANGREAL NEXT") >= 0)
			KeyTerNext = K;
		else if (InStr(B, "TOGGLEVFX") >= 0)
			KeyVfx = K;
		else if (InStr(B, "TOGGLECAMERA") >= 0)
			KeyCamera = K;
	}
	Log("WOTMOD-COOP: hud keys source=" $ KeySource $ " weaves=" $ KeyWeave[0] $ KeyWeave[1] $ KeyWeave[2] $ KeyWeave[3]
		$ KeyWeave[4] $ KeyWeave[5] $ KeyWeave[6] $ KeyWeave[7] $ " accept=" $ KeyAccept $ " decline=" $ KeyDecline $ " rise=" $ KeyRise $ " help=" $ KeyHelp);
}

// ---------------------------------------------------------------------------------------------
// Commands

exec function ToggleSource()
{
	FindActors();
	if (Mine == None)
		return;
	Mine.ServerEmbrace(!(Mine.ChannelState == 1 || Mine.ChannelState == 2));
}

// M4.5 B: the original items. "TerAngreal use" (held: released with "TerAngreal stop"), "next", "prev";
// the server uses the item through the game's own path (ChannelerInfo.ServerUseTerAngreal).
exec function TerAngreal(string Cmd)
{
	FindActors();
	if (Mine == None)
		return;
	if (Caps(Cmd) == "NEXT" || Caps(Cmd) == "PREV")
	{
		if (Mine.TerCount > 0)
		{
			if (Caps(Cmd) == "NEXT")
				TerSel = (TerSel + 1) % Mine.TerCount;
			else
				TerSel = (TerSel + Mine.TerCount - 1) % Mine.TerCount;
			TerFlash = 0.6;
			TerFlashText = Caps(Mine.TerTitle[TerSel]);
		}
		return;
	}
	if (Caps(Cmd) == "STOP")
	{
		if (bTerUsing)
			Mine.ServerStopTerAngreal();
		bTerUsing = false;
		return;
	}
	if (Mine.TerCount == 0)
	{
		TerFlash = 1.0;
		TerFlashText = "NO TER'ANGREAL CARRIED";
		return;
	}
	bTerUsing = true;
	Mine.ServerUseTerAngreal(Mine.TerName[TerSel]);
}

// M4.6.1: first / third person (key V). The view only: the weaves still aim from the eyes along the view, and nothing
// about the camera is replicated. Not while dead or watching someone else (the game's own views then).
exec function ToggleCamera()
{
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	if (P == None || P.ViewTarget != None || P.Health <= 0)
		return;
	P.bBehindView = !P.bBehindView;
	bCamInit = false;
	CameraFade(P, false);
	if (P.bBehindView)
		LookLabel = "Third person - " $ KeyCamera $ " for first person";
	else
		LookLabel = "First person";
	LookLabelT = 2.0;
	Log("WOTMOD-COOP: camera behind=" $ P.bBehindView $ " shoulder=" $ class'CoopMenuControls'.default.bShoulderCamera $ " distance="
		$ class'CoopMenuControls'.default.CamDistance $ " side=" $ class'CoopMenuControls'.default.CamShoulder);
}

// M4.6.1: the third-person shoulder camera, asked by CoopAesSedai/CoopForsaken.PlayerCalcView every frame. Behind the
// shoulder at CamDistance, looking along the view; it eases after the player (CamSmoothing) and never through
// walls: a box trace from the head to the shoulder, then to the camera, pulls it in (at once) when something is in
// the way and lets it out again smoothly. False = use the engine's own behind view.
simulated function bool ShoulderCamera(PlayerPawn P, out vector Loc, out rotator Rot)
{
	local vector X, Y, Z, Pivot, Shoulder, Want, HitL, HitN, Ext;
	local float D, Dist, Side, K, Smooth;

	if (!class'CoopMenuControls'.default.bShoulderCamera || P == None)
		return false;
	Smooth = class'CoopMenuControls'.default.CamSmoothing;
	D = FClamp(Level.TimeSeconds - CamTime, 0.0, 0.1);
	CamTime = Level.TimeSeconds;
	Rot = P.ViewRotation;
	GetAxes(Rot, X, Y, Z);
	Pivot = P.Location + vect(0,0,1) * P.EyeHeight;
	// steps and crouching: the height eases (no jolt), the horizontal position follows exactly (aim stays true)
	if (!bCamInit || Smooth <= 0)
		CamPivotZ = Pivot.Z;
	else
		CamPivotZ += (Pivot.Z - CamPivotZ) * FMin(1.0, D * Smooth * 2.0);
	Pivot.Z = CamPivotZ;
	Side = 0;
	if (class'CoopMenuControls'.default.CamShoulder > 0)
		Side = 1;
	else if (class'CoopMenuControls'.default.CamShoulder < 0)
		Side = -1;
	Ext = vect(8,8,8);
	Shoulder = Pivot + Y * (24 * Side) + vect(0,0,6);
	if (P.Trace(HitL, HitN, Shoulder, Pivot, false, Ext) != None)
		Shoulder = HitL;
	Dist = FClamp(class'CoopMenuControls'.default.CamDistance, 60, 260);
	Want = Shoulder - X * Dist;
	if (P.Trace(HitL, HitN, Want, Shoulder, false, Ext) != None)
		Dist = FMax(VSize(HitL - Shoulder) - 2, 10);
	if (!bCamInit || Smooth <= 0 || Dist < CamDistNow)
		CamDistNow = Dist;		// in at once: never inside a wall
	else
	{
		K = FMin(1.0, D * Smooth);
		CamDistNow += (Dist - CamDistNow) * K;
	}
	bCamInit = true;
	Loc = Shoulder - X * CamDistNow;
	CamLoc = Loc;
	CamRot = Rot;
	CameraFade(P, CamDistNow < 45);
	return true;
}

// pulled in close by a wall, the camera would look through the back of the head: the player is drawn see-through
// (locally, for this view only) until there is room again or the view changes
simulated function CameraFade(PlayerPawn P, bool bFade)
{
	if (bFade == bCamFaded || P == None)
		return;
	bCamFaded = bFade;
	if (bFade)
		P.Style = STY_Translucent;
	else
		P.Style = P.default.Style;
}

// M4.6.1: in third person, where the weaves really go - the eyes' aim (as the server traces it) projected into the
// camera's view; drawn only when it is visibly off the centre (close walls, the shoulder offset), never through walls
simulated function DrawAimMarker(Canvas C)
{
	local PlayerPawn P;
	local vector Eye, HitL, HitN, V, X, Y, Z;
	local float F, SX, SY, R;

	P = PlayerPawn(Owner);
	if (P == None || !P.bBehindView || P.ViewTarget != None || P.Health <= 0 || !bCamInit || !class'CoopMenuControls'.default.bShoulderCamera)
		return;
	Eye = P.Location + vect(0,0,1) * P.EyeHeight;
	GetAxes(P.ViewRotation, X, Y, Z);
	if (P.Trace(HitL, HitN, Eye + X * 6000, Eye, true) == None)
		HitL = Eye + X * 6000;
	GetAxes(CamRot, X, Y, Z);
	V = HitL - CamLoc;
	if ((V Dot X) < 10)
		return;
	F = (C.ClipX * 0.5) / Tan(P.FOVAngle * 0.5 * 3.14159 / 180.0);
	SX = C.ClipX * 0.5 + (V Dot Y) / (V Dot X) * F;
	SY = C.ClipY * 0.5 - (V Dot Z) / (V Dot X) * F;
	if (Abs(SX - C.ClipX * 0.5) + Abs(SY - C.ClipY * 0.5) < 6 * S)
		return;
	R = 9 * S;
	C.Style = 3;
	class'CoopUI'.static.SetColor(C, 1.0, 0.95, 0.85, 0.8);
	class'CoopUI'.static.Fill(C, SX - R, SY - 1 * S, R * 0.6, 2 * S);
	class'CoopUI'.static.Fill(C, SX + R * 0.4, SY - 1 * S, R * 0.6, 2 * S);
	class'CoopUI'.static.Fill(C, SX - 1 * S, SY - R, 2 * S, R * 0.6);
	class'CoopUI'.static.Fill(C, SX - 1 * S, SY + R * 0.4, 2 * S, R * 0.6);
	C.Style = 1;
}

// M4.7: the courtyard's dressing on / off (A/B with the M4.6 look of the same place)
exec function ToggleEnvironment()
{
	if (Environment == None)
		Environment = class'CoopEnvironment'.static.Ensure(self);
	if (Environment == None)
		return;
	Environment.bOff = !Environment.bOff;
	if (Environment.bOff)
		LookLabel = "Courtyard dressing: OFF (M4.6)";
	else
		LookLabel = "Courtyard dressing: ON (M4.7)";
	LookLabelT = 2.5;
	Log("WOTMOD-COOP: environment off=" $ Environment.bOff $ " props=" $ Environment.NP $ " lights=" $ Environment.NL);
}

// M4.5 D8: classic (M4.4) or AssetPipeline effects; new effects use the choice (comparison, kept in the user ini)
exec function ToggleVfx()
{
	bClassicVfx = !bClassicVfx;
	default.bClassicVfx = bClassicVfx;
	SaveConfig();
	if (bClassicVfx)
		LookLabel = "Effects: PREVIOUS (M4.5)";
	else if (class'CoopApFx'.static.Available())
		LookLabel = "Effects: NEW (M4.6)";
	else
		LookLabel = "Effects: AssetPipeline frames are not in this build - classic shown";
	LookLabelT = 3.0;
	Log("WOTMOD-COOP: hud effects classic=" $ bClassicVfx);
}

// M4.7.1: F4 - the organic threads (strand generation v4) or the M4.7 gestures, for an A/B in play (kept in the user ini)
// M4.8: three looks in turn - SILK (M4.8: slower, denser, in depth) -> ORGANIC (M4.7.1) -> the M4.7 gestures -> SILK
exec function ToggleStrands()
{
	if (bClassicStrands)
	{
		bClassicStrands = false;
		bOrganicStrandsV1 = false;
	}
	else if (!bOrganicStrandsV1)
		bOrganicStrandsV1 = true;
	else
		bClassicStrands = true;
	default.bClassicStrands = bClassicStrands;
	default.bOrganicStrandsV1 = bOrganicStrandsV1;
	SaveConfig();
	if (bClassicStrands)
		LookLabel = "Threads of the One Power: PREVIOUS (M4.7 gestures)";
	else if (bOrganicStrandsV1)
		LookLabel = "Threads of the One Power: ORGANIC (M4.7.1)";
	else
		LookLabel = "Threads of the One Power: SILK (M4.8)";
	LookLabelT = 3.0;
	Log("WOTMOD-COOP: hud strands classic=" $ bClassicStrands $ " organic-v1=" $ bOrganicStrandsV1);
}

exec function Embrace()
{
	FindActors();
	if (Mine != None)
		Mine.ServerEmbrace(true);
}

exec function Respawn()
{
	FindActors();
	if (Mine != None)
		Mine.ServerRequestRespawn();
}

exec function Rise()
{
	Respawn();
}

exec function Release()
{
	FindActors();
	if (Mine != None)
		Mine.ServerEmbrace(false);
}

// Opens one of the co-op screens over the game (input goes to the menu until it is closed).
simulated function OpenCoopMenu(class<Menu> MenuClass)
{
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	if (P == None || P.Player == None || P.Player.Console == None)
		return;
	if (MainMenu != None && MainMenu.Class == MenuClass)
		return;
	if (MainMenu != None)
		MainMenu.Destroy();
	MainMenu = Spawn(MenuClass, self);
	MainMenu.PlayerOwner = P;
	P.bShowMenu = true;
	P.Player.Console.GotoState('Menuing');
	Log("WOTMOD-COOP: hud opens " $ MenuClass);
}

// F2: the lobby (lobby phase) or the results (after the match).
exec function CoopLobby()
{
	FindActors();
	if (Coop == None)
		return;
	if (Coop.Phase == 5)
		OpenCoopMenu(class'CoopMenuLobby');
	else if (Coop.Phase == 3 || Coop.Phase == 4)
		OpenCoopMenu(class'CoopMenuResults');
}

exec function CoopHelp()
{
	bShowHelp = !bShowHelp;
	HelpAutoT = 0;
}

// The look comparison (C1): the renderer switches its own improvements (moonlight, material
// overrides, normal maps) at run time; this client only.
exec function ToggleLook()
{
	LookMode = 1 - LookMode;
	if (LookMode == 1)
	{
		PlayerPawn(Owner).ConsoleCommand("WOTLOOK ORIGINAL");
		LookLabel = "Lighting: ORIGINAL (1999)";
	}
	else
	{
		PlayerPawn(Owner).ConsoleCommand("WOTLOOK REMASTER");
		LookLabel = "Lighting: REMASTERED";
	}
	LookLabelT = 3.0;
}

exec function MoonPreset()
{
	MoonIndex = (MoonIndex + 1) % 5;
	bMoonManual = true;	// the player's choice wins over the wave progression
	PlayerPawn(Owner).ConsoleCommand("WOTLOOK MOON " $ MoonPresets[MoonIndex]);
	LookLabel = "Moonlight intensity " $ MoonPresets[MoonIndex];
	LookLabelT = 3.0;
}

exec function Weave(string Which)
{
	FindActors();
	if (Mine == None)
		return;
	if (Caps(Which) == "LANCE")
		Mine.ServerWeave('CoopWeaveLance');
	else if (Caps(Which) == "SHOCKWAVE")
		Mine.ServerWeave('CoopWeaveShockwave');
	else if (Caps(Which) == "BIND")
		Mine.ServerWeave('CoopWeaveBind');
	else if (Caps(Which) == "SHIELD")
		Mine.ServerWeave('CoopWeaveShield');
	else if (Caps(Which) == "FIRE")
		FirePressed();
	else if (Caps(Which) == "FIREUP")
		FireReleased();
	else if (Caps(Which) == "FIREBALL")
		Mine.ServerWeave('CoopWeaveFireball');
	else if (Caps(Which) == "STREAM")
		Mine.ServerWeave('CoopWeaveFire');
	else if (Caps(Which) == "WARD")
		Mine.ServerWeave('CoopWeaveWard');
	else if (Caps(Which) == "LIGHT" || Caps(Which) == "ORB")
		Mine.ServerWeave('CoopWeaveOrb');
}

// M4.7.1: tap / hold on the Fire key. The press only starts the clock: a release before FireHoldSeconds throws a
// Fireball, a hold past it starts the Fire Stream (FireHoldTick, every frame) and its release stops the stream. Nothing
// is sent at the press itself, so a hold never throws an unwanted Fireball first. A press while a stream pours ends it.
simulated function FirePressed()
{
	if (FireInput == 1)
	{
		Mine.ServerWeave('CoopWeaveFire');	// separate keys: the Fire key toggles the stream, as in M4.1-M4.7
		return;
	}
	if (MyFireActive())
	{
		Mine.ServerFireRelease();
		bFireHeld = false;
		return;
	}
	bFireHeld = true;
	bFireStreamSent = false;
	FirePressAt = Level.TimeSeconds;
}

simulated function FireReleased()
{
	if (FireInput == 1 || !bFireHeld)
		return;
	bFireHeld = false;
	if (!bFireStreamSent)
		Mine.ServerWeave('CoopWeaveFireball');
	else
		Mine.ServerFireRelease();
}

// M4.8: the Fire key as an input button (CoopAesSedai/CoopForsaken.bWeaveFire, "6=Button bWeaveFire"): its press and
// release edges drive FirePressed / FireReleased - the owner's key 6 ran nothing through "weave fire | onrelease ..."
simulated function PollFireKey()
{
	local string V;
	local bool bDown;

	if (PlayerPawn(Owner) == None || Viewport(PlayerPawn(Owner).Player) == None)
		return;
	V = PlayerPawn(Owner).GetPropertyText("bWeaveFire");
	if (V == "")
		return;
	bDown = V != "0";
	if (bDown != bFireKeyDown)
	{
		bFireKeyDown = bDown;
		FindActors();
		if (Mine == None)
			return;
		if (bDown)
		{
			Log("WOTMOD-COOP: fire key down (mode " $ FireInput $ ")");
			FirePressed();
		}
		else
		{
			Log("WOTMOD-COOP: fire key up (held " $ int((Level.TimeSeconds - FirePressAt) * 1000) $ " ms)");
			FireReleased();
		}
	}
}

// M4.8: the ter'angreal key the same way ("G=Button bTerAngrealKey"): pressed = use, released = stop (held items, darts)
simulated function PollTerKey()
{
	local string V;
	local bool bDown;

	if (PlayerPawn(Owner) == None || Viewport(PlayerPawn(Owner).Player) == None)
		return;
	V = PlayerPawn(Owner).GetPropertyText("bTerAngrealKey");
	if (V == "")
		return;
	bDown = V != "0";
	if (bDown == bTerKeyDown)
		return;
	bTerKeyDown = bDown;
	if (bDown)
	{
		Log("WOTMOD-COOP: ter'angreal key down");
		TerAngreal("use");
	}
	else
	{
		Log("WOTMOD-COOP: ter'angreal key up");
		TerAngreal("stop");
	}
}

simulated function FireHoldTick()
{
	if (!bFireHeld || bFireStreamSent || Mine == None)
		return;
	if (Level.TimeSeconds - FirePressAt >= FClamp(FireHoldSeconds, 0.1, 0.6))
	{
		bFireStreamSent = true;
		Mine.ServerWeave('CoopWeaveFire');
	}
}

// M4.3: ambient occlusion off / low / high (comparison, this client only).
exec function ToggleAO()
{
	local string R;

	AOMode = (AOMode + 2) % 3;	// high (default) -> low -> off -> high
	R = PlayerPawn(Owner).ConsoleCommand("WOTLOOK AO " $ AOMode);
	if (InStr(R, "REMASTER") < 0 && InStr(R, "ORIGINAL") < 0)
		LookLabel = "Ambient occlusion needs the WoTD3D11Drv renderer";
	else if (AOMode == 0)
		LookLabel = "Ambient occlusion: OFF";
	else if (AOMode == 1)
		LookLabel = "Ambient occlusion: LOW";
	else
		LookLabel = "Ambient occlusion: HIGH";
	LookLabelT = 3.0;
}

// M4.3: dynamic shadows (characters under the moon, spell lights) on / off (comparison).
exec function ToggleShadows()
{
	local string R;

	bShadowsOff = !bShadowsOff;
	if (bShadowsOff)
		R = PlayerPawn(Owner).ConsoleCommand("WOTLOOK SHADOWS 0");
	else
		R = PlayerPawn(Owner).ConsoleCommand("WOTLOOK SHADOWS 1");
	if (InStr(R, "REMASTER") < 0 && InStr(R, "ORIGINAL") < 0)
		LookLabel = "Dynamic shadows need the WoTD3D11Drv renderer";
	else if (bShadowsOff)
		LookLabel = "Dynamic shadows: OFF";
	else
		LookLabel = "Dynamic shadows: ON (characters, spell lights)";
	LookLabelT = 3.0;
}

// M4.2: spell lights per pixel (WoTD3D11Drv) or the engine's own dynamic lights as in 1999 (comparison;
// this client only). The weaves light the world either way; only the lighting method changes.
exec function ToggleSpellLights()
{
	local string R;

	bSpellLightsOff = !bSpellLightsOff;
	if (bSpellLightsOff)
		R = PlayerPawn(Owner).ConsoleCommand("WOTLOOK SPELL 0");
	else
		R = PlayerPawn(Owner).ConsoleCommand("WOTLOOK SPELL 1");
	if (InStr(R, "REMASTER") < 0 && InStr(R, "ORIGINAL") < 0)
		LookLabel = "Spell lights need the WoTD3D11Drv renderer";
	else if (bSpellLightsOff)
		LookLabel = "Spell lights: engine lights (1999 method)";
	else
		LookLabel = "Spell lights: per pixel, with shadows (remaster)";
	LookLabelT = 3.0;
}

// M4.1 C4: the wave-by-wave night mist on/off (comparison; this client only).
exec function ToggleAtmosphere()
{
	bAtmoOff = !bAtmoOff;
	SentFogD = -1;
	NextAtmoSend = 0;
	if (bAtmoOff)
		LookLabel = "Night mist: OFF";
	else
		LookLabel = "Night mist: ON (thickens wave by wave)";
	LookLabelT = 3.0;
}

// Offer a link to the channeler nearest to the centre of the view (within link range).
exec function LinkLook()
{
	local Pawn P, Best;
	local float Dot, BestDot;
	local vector V;

	FindActors();
	if (Mine == None || PlayerPawn(Owner) == None)
		return;
	BestDot = 0.9;
	foreach AllActors(class'Pawn', P)
		if (P != Owner && P.PlayerReplicationInfo != None && P.Health > 0)
		{
			V = P.Location - Owner.Location;
			if (VSize(V) > 1600)
				continue;
			Dot = Normal(V) dot vector(PlayerPawn(Owner).ViewRotation);
			if (Dot > BestDot)
			{
				Best = P;
				BestDot = Dot;
			}
		}
	if (Best != None)
		Mine.ServerInvite(Best.PlayerReplicationInfo.PlayerName);
	else
		PlayerPawn(Owner).ClientMessage("Look at a channeler nearby to offer a link.");
}

exec function Circle(string Args)
{
	local string Cmd, Rest;
	local int Sp;

	FindActors();
	if (Mine == None)
		return;
	Sp = InStr(Args, " ");
	if (Sp >= 0)
	{
		Cmd = Left(Args, Sp);
		Rest = Mid(Args, Sp + 1);
	}
	else
		Cmd = Args;
	Log("WOTMOD-COOP: command 'circle " $ Args $ "' from " $ Mine.PlayerName);
	if (Caps(Cmd) == "INVITE")
		Mine.ServerInvite(Rest);
	else if (Caps(Cmd) == "ACCEPT")
		Mine.ServerRespond(true);
	else if (Caps(Cmd) == "DECLINE")
		Mine.ServerRespond(false);
	else if (Caps(Cmd) == "LEAVE")
		Mine.ServerLeaveCircle();
	else if (Caps(Cmd) == "RELEASE")
		Mine.ServerDissolveCircle();
	else if (Caps(Cmd) == "CAST")
		Mine.ServerWeave('CoopCircleLance');
	else if (Caps(Cmd) == "PASS")
		Mine.ServerPassLeadership(Rest);
}

// Client-side sums of the replicated member state (the circle replicates its member list).
simulated function float CirclePower(CoopCircle Ci)
{
	local int i;
	local float Sum;

	for (i = 0; i < Ci.NumMembers; i++)
		if (Ci.Members[i] != None)
			Sum += Ci.Members[i].Power;
	return Sum;
}

simulated function float CircleCapacity(CoopCircle Ci)
{
	local int i;
	local float Sum;

	for (i = 0; i < Ci.NumMembers; i++)
		if (Ci.Members[i] != None)
			Sum += Ci.Members[i].Capacity;
	return Sum;
}

defaultproperties
{
	AOMode=2
	FireHoldSeconds=0.22
	ChatOpacity=0.55
	MoonPresets(0)=0.065
	MoonPresets(1)=0.10
	MoonPresets(2)=0.15
	MoonPresets(3)=0.20
	MoonPresets(4)=0.30
	MoonIndex=3
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
	SThreads(0)=Texture'WoTCoop.Fx.SaidinThread0'
	SThreads(1)=Texture'WoTCoop.Fx.SaidinThread1'
	SThreads(2)=Texture'WoTCoop.Fx.SaidinThread2'
	SThreads(3)=Texture'WoTCoop.Fx.SaidinThread3'
}
