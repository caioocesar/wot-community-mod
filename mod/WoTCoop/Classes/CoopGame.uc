// Original work for the WheelOfTimeMod project (Milestone 1A, cooperative survival).
// Up to four players hold Arena_05 against server-spawned waves of Shadowspawn.
//
// URL options:
//   ?Waves=N (5)  ?WaveBase=N (3)  ?WaveGrowth=N (2)  ?FirstWave=s (10)  ?Respite=s (8)
//   ?Source=saidin|saidar|none (per player, on the client URL)  ?Strength=0.5..2 (per player)
//   ?CoopTest=waves|defeat|circle|combat|weaves|respawn|circlecombat|range|atmo|vfx (automated scenarios)
//   ?ExitAfter=s (tests)  ?SpawnMin=u (600) ?SpawnMax=u (3000): wave spawn distance from the nearest player
// Milestone 2: weaves aim at the nearest Shadowspawn in sight (FindTarget/AimAt), every hit on a
// wave enemy and every blow on a player is logged from ReduceDamage (real engine damage events),
// Air Shield is applied there, and the night deepens wave by wave until dawn (CoopState.Night).
// Phases: Prepare -> Wave n -> Respite -> ... -> Victory, or Defeat when every player is down
// during a wave. Players who fall during a wave rejoin at the next respite.
class CoopGame extends giMPArena;

var CoopState Coop;
var int TotalWaves, WaveBase, WaveGrowth, FirstWaveDelay, RespiteSecs, ExitAfter;
var int SessionTicks, PhaseTicksLeft, WaveStartTick;
var string TestPlan;
var Pawn Enemies[64];
var int NumEnemies, SpawnedTotal, KillsTotal;
var string FallenNames;
var int ScriptStart, ScriptPlayers;	// tests: the scenario clock starts once ScriptPlayers have joined		// ";P1;P3;" players down in the current wave
var int SpawnMin, SpawnMax;
var vector EnemySeen[64];		// M4.7: where each Shadowspawn was when it last moved (stuck check)
var float EnemySeenAt[64];
var float EnemyNearAt[64];		// M4.8: when each Shadowspawn was last within reach of a defender (engagement check)
var int DisengagedMoves;
var int UnreachableSpawns, StuckMoves;
var int HitsOnEnemies, HitsOnPlayers, DamageToEnemies, DamageToPlayers, ShieldAbsorbedTotal;
// Milestone 4: lobby, difficulty (0 easy, 1 normal, 2 hard) and party-size scaling
var int Difficulty;
var bool bLobbyMode;
// Mashadar (M4 D4): the game's own tentacle (WOTPawns.MashadarGuide), woken against the defenders
var bool bMashadar;
var int MashadarWave;
var Actor Mash;
var float MashSince;
var vector MashSpots[4];
var bool bMashTestPlaced;
// M4.5 C4: magical detection (per-enemy cooldown so a Fade is not re-alerted every check)
var float NextSense;
var Pawn SensedPawn[16];
var float SensedAt[16];
var int SenseEvents;
var Pawn TestFade, TestTrolloc;		// M4.5 tests: one enemy that senses the Power, one that cannot
// Milestone 4.8: Cooperative Survival 2.0
var CoopWaveDirector Director;
var int DirectorSeed, PrepSecs;
var bool bWantDirector;
var string InitOptions;
var int TestPools;
var byte EnemyRaid[64];			// M4.8 Siege: 1 = this Shadowspawn goes for the Seal rather than the defenders
var float EnemyNoPathSince[64];		// M4.8 B1: since when it hunts a defender it can neither see nor reach
var int NoPathMoves, RaidCalls, GuardHeals;
var bool bTestGuard;			// tests only (?TestGuard=1): a scripted defender is not allowed to die (balance runs leave it off)

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	TotalWaves = GetIntOption(Options, "Waves", 5);
	WaveBase = GetIntOption(Options, "WaveBase", 3);
	WaveGrowth = GetIntOption(Options, "WaveGrowth", 2);
	FirstWaveDelay = GetIntOption(Options, "FirstWave", 10);
	RespiteSecs = GetIntOption(Options, "Respite", 8);
	ExitAfter = GetIntOption(Options, "ExitAfter", 0);
	TestPlan = ParseOption(Options, "CoopTest");
	ScriptPlayers = GetIntOption(Options, "TestPlayers", 4);
	ScriptStart = -1;
	Preload();
	SpawnMin = GetIntOption(Options, "SpawnMin", 600);
	SpawnMax = GetIntOption(Options, "SpawnMax", 3000);
	Difficulty = Clamp(GetIntOption(Options, "Difficulty", 1), 0, 2);
	bLobbyMode = ParseOption(Options, "Lobby") != "" && ParseOption(Options, "Lobby") != "0";
	bMashadar = ParseOption(Options, "Mashadar") != "" && ParseOption(Options, "Mashadar") != "0";
	MashadarWave = GetIntOption(Options, "MashadarWave", TotalWaves);
	// M4.8: the director in normal play; automated tests keep the M4 waves unless they ask for it (?Director=1)
	bWantDirector = GetIntOption(Options, "Director", int(TestPlan == "")) != 0;
	DirectorSeed = GetIntOption(Options, "Seed", 0);
	PrepSecs = GetIntOption(Options, "Prep", 16);
	bTestGuard = TestPlan != "" && GetIntOption(Options, "TestGuard", 0) != 0;
	InitOptions = Options;
	Log("WOTMOD-COOP: options " $ Options);
	MaxPlayers = Min(MaxPlayers, 4);
	FragLimit = 0;
	TimeLimit = 0;
	bChangeLevels = false;
	Log("WOTMOD-COOP: InitGame waves=" $ TotalWaves $ " base=" $ WaveBase $ " growth=" $ WaveGrowth
		$ " maxplayers=" $ MaxPlayers $ " difficulty=" $ Difficulty $ " lobby=" $ bLobbyMode $ " test=" $ TestPlan
		$ " netmode=" $ Level.NetMode);
}

function PostBeginPlay()
{
	Super.PostBeginPlay();
	Coop = Spawn(class'CoopState');
	PreloadEnemies();
	Coop.TotalWaves = TotalWaves;
	Coop.TestPlan = TestPlan;
	if (ExitAfter > 0)
		Coop.ClientExitTick = ExitAfter - 3;
	Coop.Difficulty = Difficulty;
	Coop.MaxPlayersAllowed = MaxPlayers;
	Coop.MapTitle = "Ruins of Aridhol";
	Coop.bMashadar = bMashadar;
	if (bWantDirector)
	{
		Director = Spawn(class'CoopWaveDirector');
		Director.Setup(self, DirectorSeed);
		if (ParseOption(InitOptions, "Plan") != "")
			Director.UsePlan(ParseOption(InitOptions, "Plan"));
		Coop.bDirector = true;
	}
	if (bLobbyMode)
		SetPhase(5, 0, "The defenders gather. Ready up - the host starts the defence.");
	else
		SetPhase(0, FirstWaveDelay, "Hold the ruins of Aridhol until dawn.");
	SetTimer(1.0, true);
}

// ---------------------------------------------------------------------------------------------
// Players

event playerpawn Login(string Portal, string Options, out string Error, class<playerpawn> SpawnClass)
{
	local PlayerPawn P;
	local ChannelerInfo C;
	local string Src;
	local byte Source;

	// M4.6.1: the co-op subclasses of the two channeler classes (their only change: the shoulder camera)
	if (SpawnClass == class'AesSedai')
		SpawnClass = class'CoopAesSedai';
	else if (SpawnClass == class'Forsaken')
		SpawnClass = class'CoopForsaken';
	P = Super.Login(Portal, Options, Error, SpawnClass);
	if (P == None)
		return None;
	UniqueName(P);
	Src = Caps(ParseOption(Options, "Source"));
	if (Src == "SAIDIN")
		Source = 1;
	else if (Src == "SAIDAR")
		Source = 2;
	else if (Src == "" && P.IsA('AesSedai'))
		Source = 2;		// Aes Sedai are women who channel saidar
	C = Spawn(class'ChannelerInfo', P);
	C.Setup(P, Source, float(GetIntOption(Options, "StrengthPct", 100)) / 100.0);
	return P;
}

function UniqueName(PlayerPawn P)
{
	local string Base, N;
	local int k;

	Base = P.PlayerReplicationInfo.PlayerName;
	if (Base == "")
		Base = "Channeler";
	N = Base;
	for (k = 2; FindChannelerByName(N) != None && k < 20; k++)
		N = Left(Base, 17) $ "_" $ k;
	if (N != Base)
	{
		Log("WOTMOD-COOP: name " $ Base $ " is taken, renamed to " $ N);
		P.PlayerReplicationInfo.PlayerName = N;
	}
}

// The host: on a listen server the local player, otherwise the first player (and the next one
// when the host leaves). Only the host changes the match settings and starts the defence.
function AssignHost(optional Pawn Leaving)
{
	local ChannelerInfo C, Best;

	foreach AllActors(class'ChannelerInfo', C)
	{
		C.bHost = false;
		if (C.Owner == Leaving || C.bDeleteMe || PlayerPawn(C.Owner) == None)
			continue;
		if (Best == None || (Viewport(PlayerPawn(C.Owner).Player) != None && Viewport(PlayerPawn(Best.Owner).Player) == None))
			Best = C;
	}
	if (Best != None)
	{
		Best.bHost = true;
		if (Coop.HostName != Best.PlayerName)
			Log("WOTMOD-COOP: host is " $ Best.PlayerName);
		Coop.HostName = Best.PlayerName;
	}
	else
		Coop.HostName = "";
}

function bool InLobby()
{
	return Coop != None && Coop.Phase == 5;
}

function LobbyOption(name Opt, int Dir)
{
	if (!InLobby())
		return;
	if (Opt == 'Difficulty')
	{
		Difficulty = Clamp(Difficulty + Dir, 0, 2);
		Coop.Difficulty = Difficulty;
	}
	else if (Opt == 'Mashadar')
	{
		bMashadar = !bMashadar;
		Coop.bMashadar = bMashadar;
	}
	else if (Opt == 'Waves')
	{
		TotalWaves = Clamp(TotalWaves + Dir, 1, 10);
		Coop.TotalWaves = TotalWaves;
	}
	Log("WOTMOD-COOP: lobby option " $ Opt $ " difficulty=" $ Difficulty $ " waves=" $ TotalWaves);
}

function LobbyStart(ChannelerInfo Host)
{
	local int Alive, Total;

	if (!InLobby())
		return;
	CountPlayers(Alive, Total);
	Coop.ReadyCount = CountReady();
	if (Total == 0 || Coop.ReadyCount < Total)
	{
		Log("WOTMOD-COOP: lobby start refused: " $ Coop.ReadyCount $ "/" $ Total $ " ready");
		if (PlayerPawn(Host.Owner) != None)
			PlayerPawn(Host.Owner).ClientMessage("Not everyone is ready (" $ Coop.ReadyCount $ "/" $ Total $ ").");
		return;
	}
	Log("WOTMOD-COOP: lobby start by " $ Host.PlayerName $ " players=" $ Total $ " difficulty=" $ Difficulty $ " waves=" $ TotalWaves);
	SetPhase(0, FirstWaveDelay, "Hold the ruins of Aridhol until dawn.");
}

function int CountReady()
{
	local ChannelerInfo C;
	local int n;

	foreach AllActors(class'ChannelerInfo', C)
		if (C.bReady && !C.bDeleteMe && PlayerPawn(C.Owner) != None)
			n++;
	return n;
}

// After victory or defeat the host chooses: 1 fight again, 2 back to the lobby.
function AfterMatch(byte Choice)
{
	local ChannelerInfo C;

	if (Coop.Phase != 3 && Coop.Phase != 4)
		return;
	Log("WOTMOD-COOP: after match choice=" $ Choice);
	ResetMatch();
	if (Choice == 2)
	{
		foreach AllActors(class'ChannelerInfo', C)
			C.bReady = false;
		Coop.ReadyCount = 0;
		SetPhase(5, 0, "Back in the lobby. Ready up - the host starts the defence.");
	}
	else
		SetPhase(0, FirstWaveDelay, "Once more: hold the ruins of Aridhol until dawn.");
}

function ResetMatch()
{
	local int i;
	local Pawn P;
	local ChannelerInfo C;
	local CoopBindEffect B;

	foreach AllActors(class'CoopBindEffect', B)
		B.Destroy();
	for (i = 0; i < NumEnemies; i++)
		if (Enemies[i] != None && !Enemies[i].bDeleteMe)
			Enemies[i].Destroy();
	NumEnemies = 0;
	foreach AllActors(class'ChannelerInfo', C)
		C.ResetForMatch();
	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health <= 0)
			PlayerPawn(P).ServerReStartPlayer();
	Coop.Wave = 0;
	Coop.EnemiesLeft = 0;
	Coop.bEndChoice = false;
	KillsTotal = 0;
	Coop.Kills = 0;
	FallenNames = "";
	HitsOnEnemies = 0;
	HitsOnPlayers = 0;
	DamageToEnemies = 0;
	DamageToPlayers = 0;
	ShieldAbsorbedTotal = 0;
}

// Party-size and difficulty scaling of the waves (a solo channeler meets fewer Shadowspawn).
function float PartyFactor()
{
	local int Alive, Total;

	CountPlayers(Alive, Total);
	switch (Total)
	{
		case 0:
		case 1: return 0.45;
		case 2: return 0.65;
		case 3: return 0.85;
	}
	return 1.0;
}

function float DifficultyFactor()
{
	if (Difficulty == 0)
		return 0.7;
	if (Difficulty == 2)
		return 1.3;
	return 1.0;
}

function float DamageFactor()
{
	local float F;
	local int Alive, Total;

	F = 1.0;
	if (Difficulty == 0)
		F = 0.6;
	else if (Difficulty == 2)
		F = 1.35;
	// M4.1 A3: nobody can raise a lone channeler, so small parties take somewhat lighter blows
	CountPlayers(Alive, Total);
	if (Total <= 1)
		F *= 0.8;
	else if (Total == 2)
		F *= 0.9;
	return F;
}

// M4.1 A3: the respite also tends the living (fallen ones rise at full health anyway).
function HealDefenders()
{
	local Pawn P;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health > 0 && P.Health < P.default.Health)
		{
			Log("WOTMOD-COOP: respite heals " $ P.PlayerReplicationInfo.PlayerName $ " " $ P.Health $ " -> " $ P.default.Health);
			P.Health = P.default.Health;
		}
}

event PostLogin(PlayerPawn NewPlayer)
{
	Super.PostLogin(NewPlayer);
	GiveWeaves(NewPlayer);
	AssignHost();
	Log("WOTMOD-COOP: PostLogin " $ NewPlayer.PlayerReplicationInfo.PlayerName $ " class=" $ NewPlayer.Class
		$ " players=" $ NumPlayers);
	Announce(NewPlayer.PlayerReplicationInfo.PlayerName $ " joins the defence.");
}

function Logout(pawn Exiting)
{
	local ChannelerInfo C;

	C = FindChanneler(Exiting);
	if (C != None)
	{
		if (C.Circle != None)
			C.Circle.RemoveMember(C, "disconnected");
		if (C.Balefire != None)
			C.Balefire.Finish("disconnected");		// M4.7.3
		C.Destroy();
	}
	if (Coop != None)
		AssignHost(Exiting);
	if (PlayerPawn(Exiting) != None)
	{
		Log("WOTMOD-COOP: Logout " $ Exiting.PlayerReplicationInfo.PlayerName);
		// M4.1 A4: everyone learns who left and who hosts now (lobby line, HUD message)
		if (Coop != None && Coop.HostName != "")
			Announce(Exiting.PlayerReplicationInfo.PlayerName $ " has left the defence. " $ Coop.HostName $ " is the host.");
		else
			Announce(Exiting.PlayerReplicationInfo.PlayerName $ " has left the defence.");
	}
	Super.Logout(Exiting);
}

function ChannelerInfo FindChanneler(Pawn P)
{
	local ChannelerInfo C;

	foreach AllActors(class'ChannelerInfo', C)
		if (C.Owner == P)
			return C;
	return None;
}

function ChannelerInfo FindChannelerByName(string N)
{
	local ChannelerInfo C;

	foreach AllActors(class'ChannelerInfo', C)
		if (Caps(C.PlayerName) == Caps(N) && !C.bDeleteMe)
			return C;
	return None;
}

// Cooperative: players do not hurt each other. Every hit on a wave enemy and every blow on a
// player is logged here: these are the engine's real damage events (Pawn.TakeDamage).
function int ReduceDamage(int Damage, name DamageType, pawn injured, pawn instigatedBy)
{
	local int Dealt, Absorbed, WardCut;
	local ChannelerInfo C;
	local CoopWard Ward;

	if (PlayerPawn(injured) != None && PlayerPawn(instigatedBy) != None && injured != instigatedBy)
		return 0;
	Dealt = Super.ReduceDamage(Damage, DamageType, injured, instigatedBy);
	if (PlayerPawn(injured) != None && PlayerPawn(instigatedBy) == None && instigatedBy != None && Dealt > 0)
		Dealt = Max(1, int(Dealt * DamageFactor() + 0.5));
	if (PlayerPawn(injured) != None && Dealt > 0 && instigatedBy != None && instigatedBy != injured)
	{
		C = FindChanneler(injured);
		if (C != None && C.ShieldActive())
		{
			// Air Shield: ranged attacks lose 75%, melee blows 25% (gameplay numbers)
			if (VSize(instigatedBy.Location - injured.Location) > 250)
				Absorbed = Dealt * 0.75;
			else
				Absorbed = Dealt * 0.25;
			Dealt -= Absorbed;
			C.ShieldAbsorbed += Absorbed;
			ShieldAbsorbedTotal += Absorbed;
			if (Absorbed > 0)
			{
				class'CoopFxEvent'.static.Send(C, 4, C.Source, injured.Location);
				C.AbsorbSerial++;
				C.StatAbsorbed += Absorbed;
			}
		}
		// M4.1 Spirit Ward: every kind of blow on a defender inside the ward is lessened
		Ward = class'CoopWard'.static.WardAt(self, injured.Location);
		if (Ward != None && Dealt > 0)
		{
			WardCut = Dealt - int(Dealt * Ward.DamageScale + 0.5);
			Dealt -= WardCut;
			Absorbed += WardCut;
			ShieldAbsorbedTotal += WardCut;
			if (C != None && WardCut > 0)
			{
				class'CoopFxEvent'.static.Send(C, 19, Ward.Source, injured.Location);
				C.AbsorbSerial++;
				C.StatAbsorbed += WardCut;
			}
		}
		if (C != None)
			C.StatTaken += Dealt;
		HitsOnPlayers++;
		DamageToPlayers += Dealt;
		Log("WOTMOD-COOP: blow on " $ injured.PlayerReplicationInfo.PlayerName $ " by " $ instigatedBy $ " type=" $ DamageType
			$ " dmg=" $ Dealt $ " shield-absorbed=" $ Absorbed $ " hp=" $ injured.Health
			$ " dist=" $ int(VSize(instigatedBy.Location - injured.Location)));
	}
	else if (PlayerPawn(injured) != None && Dealt > 0 && instigatedBy == None)
		Log("WOTMOD-COOP: blow on " $ injured.PlayerReplicationInfo.PlayerName $ " without pawn instigator type=" $ DamageType
			$ " dmg=" $ Dealt $ " hp=" $ injured.Health);
	else if (IsWaveEnemy(injured) && Dealt > 0)
	{
		// M4.8 Elite Assault: with their Myrddraal fallen the Shadowspawn waver - every blow on them lands harder
		if (Director != None && Director.bLeaderless && PlayerPawn(instigatedBy) != None)
			Dealt = int(Dealt * Director.LeaderlessDamage + 0.5);
		HitsOnEnemies++;
		DamageToEnemies += Dealt;
		C = FindChanneler(instigatedBy);
		if (C != None)
		{
			C.HitSerial++;
			C.StatDamage += Dealt;
		}
		if (PlayerPawn(instigatedBy) != None)
			Log("WOTMOD-COOP: hit " $ injured $ " by " $ instigatedBy.PlayerReplicationInfo.PlayerName $ " type=" $ DamageType
				$ " dmg=" $ Dealt $ " hp=" $ injured.Health $ " dist=" $ int(VSize(instigatedBy.Location - injured.Location)));
		else
			Log("WOTMOD-COOP: hit " $ injured $ " by " $ instigatedBy $ " type=" $ DamageType $ " dmg=" $ Dealt);
	}
	return Dealt;
}

// Fallen players wait for the respite.
function bool RestartPlayer(pawn aPlayer)
{
	if (PlayerPawn(aPlayer) != None && Coop != None)
		Log("WOTMOD-COOP: RestartPlayer " $ aPlayer.PlayerReplicationInfo.PlayerName $ " phase=" $ Coop.PhaseName()
			$ " fallen=" $ FallenNames);
	if (Coop != None && Coop.Phase == 1 && PlayerPawn(aPlayer) != None
		&& InStr(FallenNames, ";" $ aPlayer.PlayerReplicationInfo.PlayerName $ ";") >= 0)
	{
		Log("WOTMOD-COOP: respawn refused for " $ aPlayer.PlayerReplicationInfo.PlayerName $ " until the respite");
		return false;
	}
	if (!Super.RestartPlayer(aPlayer))
		return false;
	// M4.2 fix: a fall drops the inventory - a risen player gets the weaves back (since M2 a revived
	// player had none: "has no weave" in the logs)
	if (PlayerPawn(aPlayer) != None)
		GiveWeaves(PlayerPawn(aPlayer));
	return true;
}

// Every co-op weave, once (a player who already carries one keeps it with its cooldown).
function GiveWeaves(PlayerPawn P)
{
	GiveWeave(P, "WoTCoop.CoopWeaveLance");
	GiveWeave(P, "WoTCoop.CoopCircleLance");
	GiveWeave(P, "WoTCoop.CoopWeaveShockwave");
	GiveWeave(P, "WoTCoop.CoopWeaveBind");
	GiveWeave(P, "WoTCoop.CoopWeaveShield");
	GiveWeave(P, "WoTCoop.CoopWeaveFire");	// M4.1
	GiveWeave(P, "WoTCoop.CoopWeaveFireball");	// M4.7.1
	GiveWeave(P, "WoTCoop.CoopWeaveWard");
	GiveWeave(P, "WoTCoop.CoopWeaveOrb");	// M4.2
}

function GiveWeave(PlayerPawn P, string ClassName)
{
	local class<Inventory> C;
	local Inventory Inv;

	C = class<Inventory>(DynamicLoadObject(ClassName, class'Class'));
	if (C == None || P == None)
		return;
	for (Inv = P.Inventory; Inv != None; Inv = Inv.Inventory)
		if (Inv.Class == C)	// exact class: CoopCircleLance is a CoopWeaveLance
			return;
	GivePawnAngreal(P, ClassName, 99);
}

function Killed(pawn Killer, pawn Other, name DamageType)
{
	local ChannelerInfo C;

	Super.Killed(Killer, Other, DamageType);
	if (PlayerPawn(Other) != None)
	{
		C = FindChanneler(Other);
		if (C != None)
		{
			C.DiedAt = Level.TimeSeconds;
			C.StatDeaths++;
			C.DeathCause = DescribeDeath(Killer, Other, DamageType);
		}
		if (Coop.Phase == 1)
			FallenNames = FallenNames $ ";" $ Other.PlayerReplicationInfo.PlayerName $ ";";
		Log("WOTMOD-COOP: player down " $ Other.PlayerReplicationInfo.PlayerName $ " by " $ Killer $ " type=" $ DamageType);
		Announce(Other.PlayerReplicationInfo.PlayerName $ " has fallen.");
	}
	else if (IsWaveEnemy(Other))
	{
		KillsTotal++;
		if (FindChanneler(Killer) != None)
			FindChanneler(Killer).StatKills++;
		Log("WOTMOD-COOP: enemy down " $ Other $ " by " $ Killer $ " type=" $ DamageType $ " kills=" $ KillsTotal);
		if (Director != None)
			Director.EnemyDown(Killer, Other, DamageType);
	}
}

// ---------------------------------------------------------------------------------------------
// Mashadar (M4 D4). Arena_05 is built on Mission_04's level but places no tentacle; the guide is
// spawned where Mission_04 keeps one (MashSpots), configured like Mission_04's (team 3, trigger
// 768, search 1024) and triggered by the nearest defender. Its own code chases, grows segments,
// hurts on contact and retracts when hurt. It sinks back when the wave ends.
function WakeMashadar()
{
	local class<Actor> GC, NC;
	local Actor N, Best;
	local Pawn Target, P;
	local int i;
	local float D, BestD;
	local vector Spot, HL, HN;

	GC = class<Actor>(DynamicLoadObject("WOTPawns.MashadarGuide", class'Class'));
	if (GC == None)
	{
		Log("WOTMOD-COOP: mashadar class not found");
		return;
	}
	// on the tentacle's own path network (MashadarPathNode), 500-1600 units from a defender
	NC = class<Actor>(DynamicLoadObject("WOTPawns.MashadarPathNode", class'Class'));
	if (NC != None)
		foreach AllActors(NC, N)
		{
			Target = NearestPlayer(N.Location);
			if (Target == None)
				continue;
			D = VSize(Target.Location - N.Location);
			if (D >= 300 && (Best == None || D < BestD))
			{
				Best = N;
				BestD = D;
			}
		}
	if (Best != None)
		Mash = Spawn(GC,,, Best.Location + vect(0,0,40), rot(0,32112,0));
	// otherwise in sight of the nearest defender, 450-650 units away (it wakes on sight)
	Target = None;
	for (P = Level.PawnList; P != None && Target == None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health > 0)
			Target = P;
	for (i = 0; i < 32 && Mash == None && Target != None; i++)
	{
		Spot = Target.Location + vect(1,0,0) * Cos(i * 0.785) * (650 - 50 * (i / 8)) + vect(0,1,0) * Sin(i * 0.785) * (650 - 50 * (i / 8));
		if (Trace(HL, HN, Spot, Target.Location, false) == None)
			Mash = Spawn(GC,,, Spot, rot(0,32112,0));
	}
	for (i = 0; i < 4 && Mash == None; i++)
		if (MashSpots[i] != vect(0,0,0))
			Mash = Spawn(GC,,, MashSpots[i], rot(0,32112,0));
	if (Mash == None)
	{
		Log("WOTMOD-COOP: mashadar could not be placed");
		return;
	}
	Mash.SetPropertyText("Team", "3");
	Mash.SetPropertyText("TriggerRadius", "768");
	Mash.SetPropertyText("SearchRadius", "1024");
	Mash.SetPropertyText("RestTimeAfterDeath", "20");
	Mash.GotoState('Waiting');
	Target = NearestPlayer(Mash.Location);
	Mash.Trigger(Target, Target);
	MashSince = Level.TimeSeconds;
	Announce("Mashadar stirs in the streets of Aridhol. Do not let it touch you!");
	Log("WOTMOD-COOP: mashadar woken at " $ Mash.Location $ " against " $ Target $ " dist=" $ int(VSize(Target.Location - Mash.Location))
		$ " state=" $ Mash.GetStateName());
}

function SinkMashadar()
{
	local class<Actor> TC;
	local Actor A;
	local int n;

	if (Mash == None)
		return;
	Mash.Destroy();
	Mash = None;
	TC = class<Actor>(DynamicLoadObject("WOTPawns.MashadarTrailer", class'Class'));
	if (TC != None)
		foreach AllActors(TC, A)
		{
			A.Destroy();
			n++;
		}
	Log("WOTMOD-COOP: mashadar sinks back (" $ n $ " segments removed)");
}

function LogMashadar()
{
	local class<Actor> TC;
	local Actor A;
	local Pawn P;
	local int n;
	local float Near, D;

	TC = class<Actor>(DynamicLoadObject("WOTPawns.MashadarTrailer", class'Class'));
	Near = 999999;
	P = NearestPlayer(Mash.Location);
	if (TC != None)
		foreach AllActors(TC, A)
		{
			n++;
			if (P != None)
			{
				D = VSize(A.Location - P.Location);
				if (D < Near)
					Near = D;
			}
		}
	Log("WOTMOD-COOP: mashadar t=" $ int(Level.TimeSeconds - MashSince) $ " state=" $ Mash.GetStateName()
		$ " active=" $ Mash.GetPropertyText("bActive") $ " retracting=" $ Mash.GetPropertyText("bRetracting")
		$ " segments=" $ Mash.GetPropertyText("NumSegments") $ " trailers=" $ n $ " nearest-player=" $ int(Near)
		$ " head-dist=" $ int(VSize(P.Location - Mash.Location)) $ " player-hp=" $ P.Health);
}

// M4 (performance): the first spawn of an enemy class loaded its package mid-wave (a 170-250 ms
// frame); the classes are loaded with the level instead.
function PreloadEnemies()
{
	local int i;
	local string N[5];

	N[0] = "WOTPawns.TrollocWeak";
	N[1] = "WOTPawns.TrollocMed";
	N[2] = "WOTPawns.TrollocStrong";
	N[3] = "WOTPawns.Myrddraal";
	N[4] = "WOTPawns.MashadarGuide";
	for (i = 0; i < 5; i++)
		DynamicLoadObject(N[i], class'Class');
}

// M4: why a player fell, shown on their HUD ("Slain by a Trolloc").
function string DescribeDeath(Pawn Killer, Pawn Victim, name DamageType)
{
	local string N;

	if (Mash != None && Killer == None)
		return "Consumed by Mashadar";
	if (Killer != None && InStr(Caps(string(Killer.Class.Name)), "MASHADAR") >= 0)
		return "Consumed by Mashadar";
	if (DamageType != '' && InStr(Caps(string(DamageType)), "MASHADAR") >= 0)
		return "Consumed by Mashadar";
	if (Killer == None || Killer == Victim)
	{
		if (DamageType == 'Fell')
			return "Fell to their death";
		return "Fell";
	}
	N = string(Killer.Class.Name);
	if (InStr(N, "Trolloc") == 0)
		return "Slain by a Trolloc";
	if (N == "Myrddraal")
		return "Slain by a Myrddraal";
	if (PlayerPawn(Killer) != None)
		return "Slain by " $ Killer.PlayerReplicationInfo.PlayerName;
	return "Slain by " $ N;
}

// ---------------------------------------------------------------------------------------------
// Waves

function SetPhase(byte NewPhase, int Seconds, string Msg)
{
	// the night deepens with every wave; victory brings the dawn (stylised, B4)
	if (NewPhase == 0)
		Coop.Night = 70;
	else if (NewPhase == 1)
		Coop.Night = 110 + 145 * (Coop.Wave - 1) / Max(1, TotalWaves - 1);
	else if (NewPhase == 5)
		Coop.Night = 40;
	Coop.Mood = 0;
	if (NewPhase == 3)
		Coop.Mood = 1;
	else if (NewPhase == 4)
		Coop.Mood = 2;
	Coop.bEndChoice = NewPhase == 3 || NewPhase == 4;
	if (NewPhase != 1)
		SinkMashadar();
	Coop.Phase = NewPhase;
	PhaseTicksLeft = Seconds;
	Coop.SecondsLeft = Seconds;
	Announce(Msg);
	Log("WOTMOD-COOP: phase " $ Coop.PhaseName() $ " wave=" $ Coop.Wave $ " t=" $ SessionTicks $ " night=" $ Coop.Night
		$ " mood=" $ Coop.Mood $ " : " $ Msg);
}

function Announce(string S)
{
	if (Coop != None)
		Coop.LastEvent = S;
	BroadcastMessage(S);
}

// M4.8: one wave enemy (the director cannot address the whole array across objects: UE1 limits a context to 255 bytes)
function Pawn EnemyAt(int i)
{
	if (i < 0 || i >= NumEnemies)
		return None;
	return Enemies[i];
}

function bool IsWaveEnemy(Pawn P)
{
	local int i;

	for (i = 0; i < NumEnemies; i++)
		if (Enemies[i] == P)
			return true;
	return false;
}

function int EnemiesAlive()
{
	local int i, n;

	for (i = 0; i < NumEnemies; i++)
		if (Enemies[i] != None && !Enemies[i].bDeleteMe && Enemies[i].Health > 0)
			n++;
	return n;
}

function CountPlayers(out int Alive, out int Total)
{
	local Pawn P;

	Alive = 0;
	Total = 0;
	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.PlayerReplicationInfo != None && !P.IsA('Spectator'))
		{
			Total++;
			if (P.Health > 0)
				Alive++;
		}
}

function string EnemyClassForWave(int W, int Index)
{
	if (W >= TotalWaves && Index == 0)
		return "WOTPawns.Myrddraal";	// a Fade leads the last wave
	if (W <= 1 || (Difficulty == 0 && W == 2))
		return "WOTPawns.TrollocWeak";
	if (Difficulty == 0 && Index % 2 == 0)
		return "WOTPawns.TrollocMed";
	if (W == 2)
		return "WOTPawns.TrollocMed";
	if (Index % 2 == 0)
		return "WOTPawns.TrollocStrong";
	return "WOTPawns.TrollocMed";
}

// M4.8: one Shadowspawn on a node in the sector round the defenders that the director chose (within 55 degrees of SectorYaw,
// SpawnMin..SpawnMax from the nearest defender, with a path to it - the M4.7 rule); any valid node when the sector has none.
function Pawn SpawnInSector(string ClassName, int SectorYaw)
{
	local NavigationPoint N;
	local NavigationPoint Cand[24];
	local int NC, i, j, Slot, Pass;
	local vector C, D;
	local float Dist;
	local int Yaw, Diff;
	local Pawn Target, NPC;
	local class<Pawn> K;

	K = class<Pawn>(DynamicLoadObject(ClassName, class'Class'));
	if (K == None)
		return None;
	C = Director.DefendersCentre();
	for (Pass = 0; Pass < 2 && NC == 0; Pass++)
		for (N = Level.NavigationPointList; N != None && NC < 24; N = N.nextNavigationPoint)
		{
			if (N.IsA('MashadarPathNode'))
				continue;
			Target = NearestPlayer(N.Location);
			if (Target == None)
				return None;
			Dist = VSize(N.Location - Target.Location);
			if (Dist < SpawnMin || Dist > SpawnMax)
				continue;
			D = N.Location - C;
			Yaw = rotator(D).Yaw & 65535;
			Diff = Abs(Yaw - SectorYaw);
			if (Diff > 32768)
				Diff = 65536 - Diff;
			if (Pass == 0 && Diff > 10000)
				continue;
			if (FRand() < 0.35)
				continue;
			Cand[NC++] = N;
		}
	for (i = 0; i < NC; i++)
	{
		N = Cand[Rand(NC)];
		NPC = Spawn(K,,, N.Location);
		if (NPC == None)
			continue;
		Target = NearestPlayer(N.Location);
		if (NPC.FindPathToward(Target) == None && !NPC.LineOfSightTo(Target))
		{
			UnreachableSpawns++;
			NPC.Destroy();
			continue;
		}
		Slot = -1;
		for (j = 0; j < NumEnemies; j++)
			if (Enemies[j] == None || Enemies[j].bDeleteMe || Enemies[j].Health <= 0)
			{
				Slot = j;
				break;
			}
		if (Slot < 0)
		{
			if (NumEnemies >= 64)
			{
				NPC.Destroy();
				return None;
			}
			Slot = NumEnemies++;
		}
		Enemies[Slot] = NPC;
		EnemyRaid[Slot] = 0;
		EnemyNoPathSince[Slot] = 0;
		EnemySeen[Slot] = NPC.Location;
		EnemySeenAt[Slot] = Level.TimeSeconds;
		EnemyNearAt[Slot] = Level.TimeSeconds;
		SpawnedTotal++;
		if (Grunt(NPC) != None && PlayerPawn(Target) != None)
			Grunt(NPC).SeeEnemyPlayer(PlayerPawn(Target));
		return NPC;
	}
	return None;
}

// M4.8: a timed wave ends - the Shadowspawn still out there withdraw into the mist (removed with a puff of it)
function DispelWave(string Why)
{
	local int i;

	for (i = 0; i < NumEnemies; i++)
		if (Enemies[i] != None && !Enemies[i].bDeleteMe && Enemies[i].Health > 0)
		{
			class'CoopFxEvent'.static.Send(Enemies[i], 18, 2, Enemies[i].Location, vect(1,0,0) * 60);
			Enemies[i].Destroy();
			Enemies[i] = None;
		}
	Announce("The Shadowspawn withdraw - " $ Why $ ".");
}

// M4.8: every channeler is offered three upgrades after a wave (seeded per player and wave)
function OfferUpgrades(int W, bool bObjective)
{
	local ChannelerInfo C;
	local int i;

	foreach AllActors(class'ChannelerInfo', C)
	{
		C.MakeOffer(DirectorSeed + Director.Seed + W * 131 + i * 977, bObjective);
		i++;
	}
}

// M4.8: once every living defender has chosen, the preparation is cut to the warning
function NoteUpgradeChosen()
{
	local ChannelerInfo C;

	if (Coop.Phase != 2)
		return;
	foreach AllActors(class'ChannelerInfo', C)
		if (C.IsAlive() && C.HasOffer())
			return;
	if (PhaseTicksLeft > 6)
	{
		PhaseTicksLeft = 6;
		Coop.SecondsLeft = PhaseTicksLeft;
		Log("WOTMOD-COOP: every defender chose an upgrade - the next wave comes sooner");
	}
}

function Pawn NearestPlayer(vector Loc)
{
	local Pawn P, Best;
	local float D, BestD;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health > 0)
		{
			D = VSize(P.Location - Loc);
			if (Best == None || D < BestD)
			{
				Best = P;
				BestD = D;
			}
		}
	return Best;
}

// M4.7 (the M4.6 report: two frames over 40 ms at 1440p when the first Shadowspawn appeared): the stall was the game
// loading the Shadowspawn's sound packages from disk mid-fight (the log shows TrollocA / AesSedaiA loaded right after
// the spike). They are loaded at the start of the level instead; clients do the same (CoopHUD.Preload).
static function Preload()
{
	local int i;
	local string P[6];

	P[0] = "TrollocA.Tro_Look1";
	P[1] = "MyrddraalA.Myr_Look1";
	P[2] = "AesSedaiA.Aes_Jump1";
	P[3] = "WOTPawns.TrollocWeak";
	P[4] = "WOTPawns.Myrddraal";
	P[5] = "WOTPawns.TrollocStrong";
	for (i = 0; i < 6; i++)
	{
		if (i < 3)
			DynamicLoadObject(P[i], class'Sound', true);
		else
			DynamicLoadObject(P[i], class'Class', true);
	}
}

function StartWave()
{
	local NavigationPoint N;
	local Pawn Target, NPC;
	local class<Pawn> EnemyClass;
	local int Want, Made, Tries;
	local float D;

	Coop.Wave++;
	WaveStartTick = SessionTicks;
	FallenNames = "";
	NumEnemies = 0;
	if (Director != None)
	{
		// M4.8: the director composes and paces the wave
		Director.BeginWave(Coop.Wave);
		Coop.EnemiesLeft = EnemiesAlive();
		SetPhase(1, 0, "Wave " $ Coop.Wave $ " of " $ TotalWaves $ " - " $ Coop.WaveKindName $ ". " $ Director.KindThreats[Director.Kind]);
		if (Coop.bDark)
			Coop.Night = 255;
		return;
	}
	Want = Clamp(int((WaveBase + WaveGrowth * (Coop.Wave - 1)) * PartyFactor() * DifficultyFactor() + 0.5), 1, 64);
	for (Tries = 0; Tries < 3 && Made < Want; Tries++)
		for (N = Level.NavigationPointList; N != None && Made < Want; N = N.nextNavigationPoint)
		{
			Target = NearestPlayer(N.Location);
			if (Target == None)
				break;
			D = VSize(N.Location - Target.Location);
			if (D < SpawnMin || D > SpawnMax || FRand() < 0.4)
				continue;
			if (N.IsA('MashadarPathNode'))
				continue;		// M4.7: the tentacle's own network, not the Shadowspawn's
			EnemyClass = class<Pawn>(DynamicLoadObject(EnemyClassForWave(Coop.Wave, Made), class'Class'));
			NPC = Spawn(EnemyClass,,, N.Location);
			if (NPC == None)
				continue;
			// M4.7 (the M4.6 report: a Myrddraal spawned off the path network sensed the players but never reached them):
			// a Shadowspawn must have a path to its target, or see it - otherwise another point is tried (the last round
			// accepts any point, so a wave is never empty)
			if (Tries < 2 && NPC.FindPathToward(Target) == None && !NPC.LineOfSightTo(Target))
			{
				UnreachableSpawns++;
				NPC.Destroy();
				continue;
			}
			EnemySeen[NumEnemies] = NPC.Location;
			EnemyRaid[NumEnemies] = 0;
			EnemyNoPathSince[NumEnemies] = 0;
			EnemySeenAt[NumEnemies] = Level.TimeSeconds;
			EnemyNearAt[NumEnemies] = Level.TimeSeconds;
			Enemies[NumEnemies++] = NPC;
			Made++;
			SpawnedTotal++;
			if (Grunt(NPC) != None)
				Grunt(NPC).SeeEnemyPlayer(PlayerPawn(Target));
		}
	Coop.EnemiesLeft = Made;
	if (UnreachableSpawns > 0)
		Log("WOTMOD-COOP: wave " $ Coop.Wave $ " skipped " $ UnreachableSpawns $ " spawn point(s) without a path to a defender (navigation)");
	UnreachableSpawns = 0;
	if (bMashadar && Coop.Wave >= Min(MashadarWave, TotalWaves) && Mash == None)
		WakeMashadar();
	SetPhase(1, 0, "Wave " $ Coop.Wave $ " of " $ TotalWaves $ ": " $ Made $ " Shadowspawn come out of the mist.");
	Log("WOTMOD-COOP: wave " $ Coop.Wave $ " spawned " $ Made $ "/" $ Want $ " total=" $ SpawnedTotal);
}

// Idle Shadowspawn look for the nearest living player. M4.7: one that has an enemy but has not moved for 20 s and cannot
// see it is stuck off the path network (navigation, not detection): it is moved to a reachable point out of the
// players' sight, nearer to them, and hunts again.
function Retarget()
{
	local int i;
	local Pawn Target;

	for (i = 0; i < NumEnemies; i++)
		if (Grunt(Enemies[i]) != None && Enemies[i].Health > 0)
		{
			// (a Siege raider on its way to the Seal is left to go there - CallToSeal)
			if ((Enemies[i].Enemy == None || Enemies[i].Enemy.Health <= 0) && (EnemyRaid[i] == 0 || Director == None || Director.Seal == None))
			{
				Target = NearestPlayer(Enemies[i].Location);
				if (PlayerPawn(Target) != None)
					Grunt(Enemies[i]).SeeEnemyPlayer(PlayerPawn(Target));
			}
			// M4.8 B1 (the M4.6 report: a Myrddraal sensed a channeler from a ledge off the path network and never reached them):
			// one hunting a defender it can neither see nor find a path to, farther than a lunge, gets 6 s to find its own way;
			// then it is moved like a stuck one - to a reachable point out of the defenders' sight, never onto a player
			Target = Enemies[i].Enemy;
			if (Target != None && Target.Health > 0 && VSize(Target.Location - Enemies[i].Location) > 400
				&& !Enemies[i].LineOfSightTo(Target) && Enemies[i].FindPathToward(Target) == None)
			{
				if (EnemyNoPathSince[i] <= 0)
					EnemyNoPathSince[i] = Level.TimeSeconds;
				else if (Level.TimeSeconds - EnemyNoPathSince[i] > 6)
				{
					NoPathMoves++;
					Log("WOTMOD-COOP: " $ Enemies[i].Class.Name $ " has no path to " $ Target.PlayerReplicationInfo.PlayerName $ " for 6 s (navigation) - repositioned");
					Unstick(i);
					continue;
				}
			}
			else
				EnemyNoPathSince[i] = 0;
			// M4.8 (a wave that never ended: two Trollocs wandering far from the defenders for minutes): a Shadowspawn that has not
			// come within 900 units of any defender for 30 s, out of their sight, is moved like a stuck one - nearer, out of sight
			Target = NearestPlayer(Enemies[i].Location);
			if (EnemyNearAt[i] <= 0 || (Target != None && VSize(Target.Location - Enemies[i].Location) < 900))
				EnemyNearAt[i] = Level.TimeSeconds;
			else if (Level.TimeSeconds - EnemyNearAt[i] > 30 && Target != None && !Target.LineOfSightTo(Enemies[i]))
			{
				EnemyNearAt[i] = Level.TimeSeconds;
				DisengagedMoves++;
				Log("WOTMOD-COOP: " $ Enemies[i].Class.Name $ " kept away from the defenders for 30 s (wandering) - brought nearer");
				Unstick(i);
				continue;
			}
			if (VSize(Enemies[i].Location - EnemySeen[i]) > 60)
			{
				EnemySeen[i] = Enemies[i].Location;
				EnemySeenAt[i] = Level.TimeSeconds;
			}
			else if (Level.TimeSeconds - EnemySeenAt[i] > 20 && Enemies[i].Enemy != None && !Enemies[i].LineOfSightTo(Enemies[i].Enemy))
				Unstick(i);
		}
}

function Unstick(int i)
{
	local NavigationPoint N, Best;
	local Pawn E, Target;
	local float D, BestD, LastD;
	local vector Old;
	local int Try;

	E = Enemies[i];
	EnemySeenAt[i] = Level.TimeSeconds;
	EnemyNoPathSince[i] = 0;
	Target = NearestPlayer(E.Location);
	if (Target == None)
		return;
	// the nearest node out of the defender's sight; M4.8: and one from which the defender can be reached - up to four
	// candidates, nearest first, the enemy put back where it was if none will do
	for (Try = 0; Try < 4; Try++)
	{
		Best = None;
		for (N = Level.NavigationPointList; N != None; N = N.nextNavigationPoint)
		{
			if (N.IsA('MashadarPathNode'))
				continue;
			D = VSize(N.Location - Target.Location);
			if (D < SpawnMin * 0.6 || D > SpawnMax || D <= LastD || (Best != None && D >= BestD) || Target.LineOfSightTo(N))
				continue;
			Best = N;
			BestD = D;
		}
		if (Best == None)
			return;
		LastD = BestD;
		Old = E.Location;
		if (!E.SetLocation(Best.Location))
			continue;
		if (E.FindPathToward(Target) == None && !E.LineOfSightTo(Target))
		{
			E.SetLocation(Old);
			continue;
		}
		EnemySeen[i] = E.Location;
		StuckMoves++;
		Log("WOTMOD-COOP: " $ E.Class.Name $ " moved to a reachable point " $ int(BestD) $ " units from " $ Target.PlayerReplicationInfo.PlayerName
			$ " (candidate " $ (Try + 1) $ ")");
		if (Grunt(E) != None && PlayerPawn(Target) != None)
			Grunt(E).SeeEnemyPlayer(PlayerPawn(Target));
		return;
	}
}

// M4.8 Siege: the Seal calls its raiders (CoopWaveDirector, every 3 s). One not already beside it and not locked in a fight
// with a defender at arm's length is drawn there the way the original AI follows a noise (HearNoise: it goes to look);
// on the way it fights whoever it sees, as usual. Beside the Seal it wears it down (CoopWaveDirector.TickSeal).
function CallToSeal(Actor Seal)
{
	local int i;
	local Pawn E;
	local name Before;

	for (i = 0; i < NumEnemies; i++)
	{
		E = Enemies[i];
		if (EnemyRaid[i] == 0 || E == None || E.bDeleteMe || E.Health <= 0 || VSize(E.Location - Seal.Location) < 200)
			continue;
		if (E.Enemy != None && E.Enemy.Health > 0 && VSize(E.Enemy.Location - E.Location) < 260)
			continue;
		Before = E.GetStateName();
		E.HearNoise(1.0, Seal);
		RaidCalls++;
		if (RaidCalls % 8 == 1)
			Log("WOTMOD-COOP: seal calls " $ E.Name $ " dist=" $ int(VSize(E.Location - Seal.Location)) $ " ai " $ Before $ " -> " $ E.GetStateName());
	}
}

function MarkRaider(Pawn NPC)
{
	local int i;

	for (i = 0; i < NumEnemies; i++)
		if (Enemies[i] == NPC)
			EnemyRaid[i] = 1;
}

// tests only (?TestGuard=1): an archetype run must reach its last wave - a scripted defender near death is healed and the
// heal counted (how hard the wave pressed); balance runs leave this off
function GuardTestPlayers()
{
	local Pawn P;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health > 0 && P.Health < 45)
		{
			GuardHeals++;
			Log("WOTMOD-COOP: test guard heals " $ P.PlayerReplicationInfo.PlayerName $ " at " $ P.Health $ " (heal " $ GuardHeals $ ", wave " $ Coop.Wave $ ")");
			P.Health = P.default.Health;
		}
}

function bool RespawnAllowed()
{
	return Coop != None && (Coop.Phase == 0 || Coop.Phase == 2 || Coop.Phase == 5);
}

// Outside waves a fallen player stands up again after 3 s on their own.
function AutoRespawn()
{
	local Pawn P;
	local ChannelerInfo C;

	if (!RespawnAllowed())
		return;
	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health <= 0 && P.IsInState('Dying'))
		{
			C = FindChanneler(P);
			if (C == None || Level.TimeSeconds - C.DiedAt >= 3.0)
			{
				Log("WOTMOD-COOP: automatic respawn of " $ P.PlayerReplicationInfo.PlayerName $ " (phase " $ Coop.PhaseName() $ ")");
				PlayerPawn(P).ServerReStartPlayer();
			}
		}
}

function ReviveFallen()
{
	local Pawn P;

	FallenNames = "";
	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health <= 0 && P.IsInState('Dying'))
		{
			Log("WOTMOD-COOP: reviving " $ P.PlayerReplicationInfo.PlayerName);
			PlayerPawn(P).ServerReStartPlayer();
		}
}

// ---------------------------------------------------------------------------------------------
// Milestone 4.5 C4/C5: magical detection (server, twice a second). Physical perception is the original
// AI's own sight and hearing, untouched. Only enemies able to sense the One Power react to a
// channeler's signature (ChannelerInfo.MagicSignature), and they react the way the original AI reacts
// to a noise: HearNoise turns them to investigate its source; seeing the player then starts the fight
// as usual. Nothing is erased when the signature fades - an enemy already fighting keeps fighting.
// Capabilities and their lore status: docs/research/SOURCE_AND_DETECTION.md.

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	if (bTestGuard && Coop != None && Coop.Phase == 1)
		GuardTestPlayers();
	if (Level.TimeSeconds >= NextSense)
	{
		NextSense = Level.TimeSeconds + 0.5;
		UpdateMagicalDetection();
	}
}

// Reach (world units at full signature) of an enemy's sense of the One Power; 0 = none.
function float SenseRange(Pawn E)
{
	if (E.IsA('Myrddraal'))
		return 2600;	// gameplay adaptation: a Fade senses either half of the Power being wielded nearby
	return 0;		// Trollocs, Mashadar: no sense of the Power (sight and hearing only)
}

function bool SenseReady(Pawn E)
{
	local int i, Free;

	Free = -1;
	for (i = 0; i < 16; i++)
	{
		if (SensedPawn[i] == E)
		{
			if (Level.TimeSeconds - SensedAt[i] < 4.0)
				return false;
			SensedAt[i] = Level.TimeSeconds;
			return true;
		}
		if (Free < 0 && (SensedPawn[i] == None || SensedPawn[i].bDeleteMe || SensedPawn[i].Health <= 0))
			Free = i;
	}
	if (Free < 0)
		Free = SenseEvents % 16;
	SensedPawn[Free] = E;
	SensedAt[Free] = Level.TimeSeconds;
	return true;
}

function UpdateMagicalDetection()
{
	local ChannelerInfo C, Chans[8];
	local CoopFireStream F;
	local Pawn E, P;
	local float Sigs[8], R, D;
	local int Count[8], n, i;
	local name Before;

	foreach AllActors(class'ChannelerInfo', C)
		if (n < 8)
		{
			C.StreamSig = 0;
			Chans[n] = C;
			n++;
		}
	if (n == 0)
		return;
	foreach AllActors(class'CoopFireStream', F)
		if (!F.bEnded && F.Chan != None)
			F.Chan.StreamSig = 0.25;	// a held weave keeps pouring the Power
	for (i = 0; i < n; i++)
	{
		Sigs[i] = Chans[i].MagicSignature();
		Chans[i].SigLevel = Clamp(int(Sigs[i] * 255.0), 0, 255);
	}
	foreach AllActors(class'Pawn', E)
	{
		if (PlayerPawn(E) != None || E.Health <= 0 || E.bDeleteMe)
			continue;
		R = SenseRange(E);
		if (R <= 0)
			continue;
		for (i = 0; i < n; i++)
		{
			P = Pawn(Chans[i].Owner);
			if (P == None || P.Health <= 0 || Sigs[i] < 0.05)
				continue;
			D = VSize(P.Location - E.Location);
			if (D > R * Sigs[i])
				continue;
			Count[i]++;
			if (E.Enemy == P || !SenseReady(E))
				continue;
			SenseEvents++;
			Before = E.GetStateName();
			E.HearNoise(FClamp(Sigs[i], 0.2, 1.0), P);
			Log("WOTMOD-COOP: magical detection: " $ E.Name $ " senses " $ Chans[i].PlayerName $ " (" $ Chans[i].SourceName()
				$ ", state " $ Chans[i].ChannelState $ ") signature=" $ int(Sigs[i] * 100) $ "% dist=" $ int(D) $ " ai " $ Before
				$ " -> " $ E.GetStateName() $ " enemy=" $ E.Enemy);
		}
	}
	for (i = 0; i < n; i++)
		Chans[i].SensedBy = Count[i];
}

function Timer()
{
	local int Alive, Total;

	Super.Timer();
	SessionTicks++;
	Coop.SessionTick = SessionTicks;
	CountPlayers(Alive, Total);
	Coop.PlayersAlive = Alive;
	Coop.PlayersTotal = Total;
	Coop.Kills = KillsTotal;
	Coop.ReadyCount = CountReady();
	AutoRespawn();
	if ((Coop.Phase == 0 || Coop.Phase == 2) && (TestPlan == "" || ScriptStart >= 0 || Total >= ScriptPlayers))
	{
		PhaseTicksLeft--;
		Coop.SecondsLeft = Max(PhaseTicksLeft, 0);
		if (Director != None && PhaseTicksLeft == 5 && !Coop.bWarning)
			Director.AnnounceNext(Coop.Wave + 1);		// M4.8: the warning - kind, direction, objective
		if (PhaseTicksLeft <= 0 && Total > 0)
			StartWave();
	}
	else if (Coop.Phase == 1)
	{
		Coop.EnemiesLeft = EnemiesAlive();
		Retarget();
		if (Total > 0 && Alive == 0)
			SetPhase(4, 0, "Defeat: Mashadar's city has claimed the defenders.");
		else if ((Director == None && Coop.EnemiesLeft == 0 && SessionTicks > WaveStartTick)
			|| (Director != None && SessionTicks > WaveStartTick && Director.WaveTick()))
		{
			if (Director != None)
				Director.EndWave(Coop.Wave);
			if (Coop.Wave >= TotalWaves)
				SetPhase(3, 0, "Victory: dawn breaks over Aridhol.");
			else
			{
				if (Director != None)
					SetPhase(2, PrepSecs, "Wave " $ Coop.Wave $ " repelled. Prepare: choose an upgrade, form circles, take position.");
				else
					SetPhase(2, RespiteSecs, "Wave " $ Coop.Wave $ " repelled. Respite.");
				ReviveFallen();
				HealDefenders();
			}
		}
		if (Director != None && Coop.Phase == 1)
			Coop.EnemiesLeft = EnemiesAlive() + Coop.EnemiesQueued / 3;
	}
	if (Mash != None && (TestPlan != "" || SessionTicks % 5 == 0))
		LogMashadar();
	if (SessionTicks % 5 == 0)
		Log("WOTMOD-COOP: status t=" $ SessionTicks $ " phase=" $ Coop.PhaseName() $ " wave=" $ Coop.Wave
			$ " enemies=" $ Coop.EnemiesLeft $ " players=" $ Alive $ "/" $ Total $ " kills=" $ KillsTotal);
	if (TestPlan != "" && SessionTicks % 10 == 0)
		Log("WOTMOD-COOP: damage summary hits-on-enemies=" $ HitsOnEnemies $ " dmg=" $ DamageToEnemies
			$ " blows-on-players=" $ HitsOnPlayers $ " dmg=" $ DamageToPlayers $ " shield-absorbed=" $ ShieldAbsorbedTotal
			$ " kills=" $ KillsTotal);
	if (TestPlan != "")
	{
		if (ScriptStart < 0 && Total >= ScriptPlayers)
		{
			ScriptStart = SessionTicks;
			Log("WOTMOD-COOP: test scenario '" $ TestPlan $ "' starts at t=" $ SessionTicks);
		}
		if (ScriptStart >= 0)
			Coop.ScriptTick = SessionTicks - ScriptStart;
		ServerScript();
	}
	if (ExitAfter > 0 && SessionTicks >= ExitAfter)
	{
		Log("WOTMOD-COOP: server exiting after " $ SessionTicks $ "s");
		ExitSession();
	}
}

// ---------------------------------------------------------------------------------------------
// Casting helper and automated test scenarios (server side)

// Nearest living wave enemy within Range that the caster can actually see (M1A aimed at the
// nearest one through walls, so most lances hit geometry).
function Pawn FindTarget(Pawn Caster, float Range)
{
	local int i;
	local Pawn Best;
	local float D, BestD;

	for (i = 0; i < NumEnemies; i++)
		if (Enemies[i] != None && !Enemies[i].bDeleteMe && Enemies[i].Health > 0)
		{
			D = VSize(Enemies[i].Location - Caster.Location);
			if (D <= Range && (Best == None || D < BestD) && Caster.LineOfSightTo(Enemies[i]))
			{
				Best = Enemies[i];
				BestD = D;
			}
		}
	return Best;
}

// Turn the caster so a projectile leaving the eyes flies at the target's centre.
function AimAt(Pawn Caster, Pawn Target)
{
	local rotator Aim;

	Aim = rotator(Target.Location - (Caster.Location + vect(0,0,1) * Caster.EyeHeight));
	Caster.ViewRotation = Aim;
	Caster.SetRotation(Aim);
	Log("WOTMOD-COOP: aim " $ Caster.PlayerReplicationInfo.PlayerName $ " at " $ Target $ " dist="
		$ int(VSize(Target.Location - Caster.Location)) $ " pitch=" $ Aim.Pitch);
}

// Tests: place player N next to player Target (as if they had walked over).
// M4.5 tests (CoopTest=m45, solo; m45mp, four players): the original ter'angreal pickups (P1 is put on
// real spawn-pool pickups, so the game's own touch/pickup runs) and magical detection (a Myrddraal and
// a Trolloc at the same distance; their AI state is logged every second).
function M45Server()
{
	local int T;

	T = Coop.ScriptTick;
	if (T == 1 && TestPlan == "m45mp")
	{
		BringPlayerTo("P2", "P1", vect(90,0,0));
		BringPlayerTo("P3", "P1", vect(0,90,0));
	}
	if ((T == 2 || T == 4) && TestPlan == "m45")
		PutOnPickup("P1");
	if ((T == 2 || T == 4) && TestPlan == "m45mp")
		PutOnPickup("P4");
	if (T == 9 && TestPlan == "m45")
	{
		TestFade = SpawnTestEnemy("WOTPawns.Myrddraal", "P1", 1300, 1800, 0);
		TestTrolloc = SpawnTestEnemy("WOTPawns.TrollocMed", "P1", 1300, 1800, 1);
	}
	if (T >= 9 && TestPlan == "m45")
	{
		LogTestEnemy(TestFade, "P1");
		LogTestEnemy(TestTrolloc, "P1");
	}
}

function PutOnPickup(string N)
{
	local Pawn P;
	local AngrealSpawnPool Pool, Best;
	local float D, BestD;
	local int Count;

	P = FindPlayerPawn(N);
	if (P == None)
		return;
	foreach AllActors(class'AngrealSpawnPool', Pool)
	{
		Count++;
		if (Pool.PickupItem == None || Pool.PickupItem.bDeleteMe || Pool.PickupItem.Owner != None)
			continue;
		D = VSize(Pool.PickupItem.Location - P.Location);
		if (Best == None || D < BestD)
		{
			Best = Pool;
			BestD = D;
		}
	}
	if (Best == None)
	{
		Log("WOTMOD-COOP: test pickup: none of " $ Count $ " spawn pools holds an item");
		return;
	}
	Log("WOTMOD-COOP: test pickup: " $ Count $ " spawn pools; " $ N $ " is put on " $ Best.PickupItem.Class $ " (" $ int(BestD) $ " away)");
	P.SetLocation(Best.PickupItem.Location + vect(0,0,10));
}

function Pawn SpawnTestEnemy(string ClassName, string Near, float MinD, float MaxD, int Pick)
{
	local class<Pawn> C;
	local Pawn P, E;
	local NavigationPoint N;
	local float D;
	local int k;

	C = class<Pawn>(DynamicLoadObject(ClassName, class'Class'));
	P = FindPlayerPawn(Near);
	if (C == None || P == None)
		return None;
	for (N = Level.NavigationPointList; N != None; N = N.NextNavigationPoint)
	{
		D = VSize(N.Location - P.Location);
		if (D < MinD || D > MaxD || Abs(N.Location.Z - P.Location.Z) > 300)
			continue;
		if (k++ < Pick * 3)
			continue;
		E = Spawn(C,,, N.Location);
		if (E != None)
		{
			Log("WOTMOD-COOP: test spawns " $ E.Name $ " at " $ int(D) $ " from " $ Near $ " sight=" $ E.LineOfSightTo(P));
			return E;
		}
	}
	Log("WOTMOD-COOP: test could not spawn " $ ClassName);
	return None;
}

function LogTestEnemy(Pawn E, string Near)
{
	local Pawn P;

	P = FindPlayerPawn(Near);
	if (E == None || E.bDeleteMe || P == None)
		return;
	Log("WOTMOD-COOP: test ai " $ E.Name $ " t=" $ Coop.ScriptTick $ " state=" $ E.GetStateName() $ " enemy=" $ E.Enemy
		$ " dist=" $ int(VSize(E.Location - P.Location)) $ " sight=" $ E.LineOfSightTo(P) $ " hp=" $ E.Health);
}

function BringPlayerTo(string N, string Target, vector Offset)
{
	local Pawn P, T;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.PlayerReplicationInfo.PlayerName == Target)
			T = P;
	if (T == None)
		return;
	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.PlayerReplicationInfo.PlayerName == N)
		{
			// M3.3: try the requested offset, then 16 positions around the target (walls nearby)
			if (P.SetLocation(T.Location + Offset) || P.SetLocation(T.Location - Offset) || PlaceAround(P, T))
				Log("WOTMOD-COOP: test brings " $ N $ " next to " $ Target);
			else
				Log("WOTMOD-COOP: test could not place " $ N $ " next to " $ Target);
		}
}

// Tests: put player N Dist units in front of Target (Side: units to the right), on the ground.
function PlaceInFront(string N, string Target, float Dist, float Side)
{
	local Pawn P, T;
	local vector F, R, Spot;
	local int i;

	T = FindPlayerPawn(Target);
	P = FindPlayerPawn(N);
	if (P == None || T == None)
		return;
	F = vector(T.Rotation);
	F.Z = 0;
	F = Normal(F);
	R = F cross vect(0,0,-1);
	for (i = 0; i < 6; i++)
	{
		Spot = T.Location + F * (Dist - i * 50) + R * Side;
		if (P.SetLocation(Spot))
		{
			P.SetRotation(rotator(-F));
			Log("WOTMOD-COOP: test places " $ N $ " " $ int(Dist - i * 50) $ " in front of " $ Target);
			return;
		}
	}
	Log("WOTMOD-COOP: test could not place " $ N $ " in front of " $ Target);
}

// Tests: turn player N's view towards player Target (the client follows ClientSetRotation).
function FaceGroup(string N, string Target)
{
	local Pawn P, T;
	local rotator R;

	P = FindPlayerPawn(N);
	T = FindPlayerPawn(Target);
	if (PlayerPawn(P) == None || T == None)
		return;
	R = rotator(T.Location - P.Location);
	R.Pitch = -800;
	PlayerPawn(P).ClientSetRotation(R);
	P.SetRotation(R);
}

// Tests: put player N about Dist units from Spot (first free position of 16), facing it.
function PlaceNear(string N, vector Spot, float Dist)
{
	local Pawn P;
	local vector Off;
	local int i;

	P = FindPlayerPawn(N);
	if (P == None)
		return;
	for (i = 0; i < 16; i++)
	{
		Off.X = Cos(i * 0.3927) * Dist;
		Off.Y = Sin(i * 0.3927) * Dist;
		Off.Z = 0;
		if (P.SetLocation(Spot + Off))
		{
			if (PlayerPawn(P) != None)
				PlayerPawn(P).ClientSetRotation(rotator(-Off));
			P.SetRotation(rotator(-Off));
			Log("WOTMOD-COOP: test places " $ N $ " " $ int(Dist) $ " from " $ Spot);
			return;
		}
	}
	Log("WOTMOD-COOP: test could not place " $ N $ " near " $ Spot);
}

function Pawn FindPlayerPawn(string N)
{
	local Pawn P;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.PlayerReplicationInfo != None && P.PlayerReplicationInfo.PlayerName == N)
			return P;
	return None;
}

function bool PlaceAround(Pawn P, Pawn T)
{
	local int i;
	local vector Off;
	local float R;

	for (i = 0; i < 16; i++)
	{
		R = 90.0 + 70.0 * (i / 8);
		Off.X = Cos(i * 0.7854) * R;
		Off.Y = Sin(i * 0.7854) * R;
		Off.Z = 0;
		if (P.SetLocation(T.Location + Off))
			return true;
	}
	return false;
}

// Tests: teleport a player more than Dist units away from where they stand (link range test).
function MovePlayer(string N, float Dist)
{
	local Pawn P;
	local NavigationPoint Nav;
	local vector From;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.PlayerReplicationInfo.PlayerName == N)
		{
			From = P.Location;
			for (Nav = Level.NavigationPointList; Nav != None; Nav = Nav.nextNavigationPoint)
				if (VSize(Nav.Location - From) > Dist && P.SetLocation(Nav.Location + vect(0,0,40)))
				{
					Log("WOTMOD-COOP: test moves " $ N $ " " $ int(VSize(P.Location - From)) $ " units away");
					return;
				}
		}
}

function KillPlayer(string N, string Why)
{
	local Pawn P;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.PlayerReplicationInfo.PlayerName == N && P.Health > 0)
		{
			Log("WOTMOD-COOP: test kills " $ N $ " (" $ Why $ ")");
			P.TakeDamage(1000, None, P.Location, vect(0,0,0), 'WOTMODTest');
		}
}

// Speeds tests up: finish off the current wave as if the players had won it.
// M4.7.3 test: keep a channeler's Power full, so that only its disconnect (the server learns at the connection timeout
// when the close does not arrive) can end its Balefire
function KeepPower(string N)
{
	local Pawn P;
	local ChannelerInfo C;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.PlayerReplicationInfo.PlayerName == N)
		{
			C = FindChanneler(P);
			if (C != None && C.Balefire != None)
				C.Power = C.Capacity;
		}
}

function ClearWave()
{
	local int i;
	local Pawn Killer;

	Killer = NearestPlayer(Location);
	for (i = 0; i < NumEnemies; i++)
		if (Enemies[i] != None && Enemies[i].Health > 0)
			Enemies[i].TakeDamage(5000, Killer, Enemies[i].Location, vect(0,0,0), 'WOTMODTest');
}

function ServerScript()
{
	// M4.7.3: a channeler dies while channelling Balefire (the beam must end on the server)
	if (TestPlan == "m473mp" && Coop.ScriptTick == 9)
		KillPlayer("P2", "test: killed while channelling Balefire");
	if (TestPlan == "m473mp" && Coop.ScriptTick >= 10)
		KeepPower("P4");
	// M4.8: the two stand together (a link reaches 1600 units); P1's Power is kept so that only the link can end its beam
	if (TestPlan == "m473reg" && Coop.ScriptTick == 1)
		BringPlayerTo("P2", "P1", vect(90,0,0));
	if (TestPlan == "m473reg" && Coop.ScriptTick >= 9)
		KeepPower("P1");
	if (TestPlan == "vfx2")
	{
		// P2..P4 stand in a row in front of P1, who watches them in first person
		if (Coop.ScriptTick == 1)
		{
			PlaceInFront("P2", "P1", 420, -130);
			PlaceInFront("P3", "P1", 420, 0);
			PlaceInFront("P4", "P1", 420, 130);
		}
		if (Coop.ScriptTick == 2)
			FaceGroup("P1", "P3");
	}
	else if (InStr(TestPlan, "circle") == 0 || InStr(TestPlan, "range") == 0 || InStr(TestPlan, "vfx") == 0)
	{
		// the players walk over to P1 before linking (link range is 1600 units)
		if (Coop.ScriptTick == 1)
		{
			BringPlayerTo("P2", "P1", vect(90,0,0));
			BringPlayerTo("P3", "P1", vect(0,90,0));
			BringPlayerTo("P4", "P1", vect(-90,0,0));
		}
	}
	if (TestPlan == "combat" || TestPlan == "weaves" || TestPlan == "circlecombat" || InStr(TestPlan, "perf") == 0)
	{
		// real fights: nothing is forced; a safety net ends a wave after 40 s
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 40)
			ClearWave();
	}
	else if (TestPlan == "respawn")
	{
		// a fall before the waves may respawn; a fall during a wave must wait for the respite
		if (Coop.ScriptTick == 2)
			KillPlayer("P2", "fallen before the first wave");
		if (Coop.Phase == 1 && Coop.Wave == 1 && SessionTicks == WaveStartTick + 2)
			KillPlayer("P2", "fallen during a wave must wait for the respite");
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 14)
			ClearWave();
	}
	else if (InStr(TestPlan, "range") == 0)
	{
		if (Coop.ScriptTick == 8)
			MovePlayer("P2", 2200);
	}
	else if (TestPlan == "lobby")
	{
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 4)
			ClearWave();
	}
	else if (TestPlan == "mash")
	{
		if (Mash != None && !bMashTestPlaced)
		{
			bMashTestPlaced = true;
			PlaceNear("P1", Mash.Location, 420);
		}
	}
	else if (TestPlan == "lobbysolo")
	{
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 3)
			ClearWave();
	}
	else if (TestPlan == "vfx2")
	{
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 24)
			ClearWave();
	}
	else if (TestPlan == "ui")
	{
		if (Coop.ScriptTick == 21)
			KillPlayer("P1", "fallen screen test");
	}
	else if (TestPlan == "m41")
	{
		// a real fight; a safety net ends a wave after 35 s; before the waves the Source slips away
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 35)
			ClearWave();
		if (Coop.ScriptTick == 11 && FindChannelerByName("P1") != None)
			FindChannelerByName("P1").Exhaust(4, "exhaustion screen test");
	}
	else if (TestPlan == "orb")
	{
		// M4.2: P2..P4 stand in front of P1; P3 falls with its orb lit; the orbs are counted
		if (Coop.ScriptTick == 1)
		{
			PlaceInFront("P2", "P1", 420, -150);
			PlaceInFront("P3", "P1", 420, 0);
			PlaceInFront("P4", "P1", 420, 150);
		}
		if (Coop.ScriptTick == 2)
			FaceGroup("P1", "P3");
		if (Coop.ScriptTick == 14)
			KillPlayer("P3", "falls with a Light Orb lit");
		LogOrbs();
	}
	else if (TestPlan == "m43")
	{
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 8)
			ClearWave();
	}
	else if (InStr(TestPlan, "m45") == 0)
		M45Server();
	else if (InStr(TestPlan, "m42") == 0)
	{
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 30)
			ClearWave();
	}
	else if (TestPlan == "atmo")
	{
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 4)
			ClearWave();
	}
	else if (TestPlan == "waves")
	{
		// let the players fight each wave for 9 s, then finish it
		if (Coop.Phase == 1 && SessionTicks == WaveStartTick + 9)
			ClearWave();
		if (Coop.Phase == 1 && Coop.Wave == 2 && SessionTicks == WaveStartTick + 2)
			KillPlayer("P2", "fallen during a wave must wait for the respite");
	}
	else if (TestPlan == "defeat")
	{
		if (Coop.Phase == 1 && SessionTicks >= WaveStartTick + 3)
		{
			KillPlayer("P1", "defeat test");
			KillPlayer("P2", "defeat test");
			KillPlayer("P3", "defeat test");
			KillPlayer("P4", "defeat test");
		}
	}
	else if (InStr(TestPlan, "circle") == 0)
	{
		if (Coop.ScriptTick == 16)
			KillPlayer("P3", "member death");
		if (Coop.ScriptTick == 28)
			KillPlayer("P1", "leader death");
	}
}

// M4.2 test: the Light Orbs alive per channeler (never more than one each).
function LogOrbs()
{
	local CoopLightOrb O, O2;
	local int N, Most, K;
	local string Line;

	foreach AllActors(class'CoopLightOrb', O)
		if (!O.bEnded)
		{
			N++;
			K = 0;
			foreach AllActors(class'CoopLightOrb', O2)
				if (!O2.bEnded && O2.Chan == O.Chan)
					K++;
			Most = Max(Most, K);
			if (O.Chan != None)
				Line = Line $ " " $ O.Chan.PlayerName $ "(" $ O.LeftHalves / 2 $ "s)";
		}
	Log("WOTMOD-COOP: orbs active=" $ N $ " max-per-player=" $ Most $ " :" $ Line);
}

// A dedicated server (UCC) honours "exit" from any actor; WoT.exe needs the local console.
function ExitSession()
{
	local PlayerPawn P;

	foreach AllActors(class'PlayerPawn', P)
		if (P.Player != None && InStr(string(P.Player), "Viewport") >= 0)
		{
			P.ConsoleCommand("exit");
			return;
		}
	ConsoleCommand("exit");
}

defaultproperties
{
	HUDType=Class'WoTCoop.CoopHUD'
	MaxPlayers=4
	FragLimit=0
	bChangeLevels=False
	MashSpots(0)=(X=-7889.400000,Y=4273.800000,Z=-1002.000000)
	GameName="Cooperative Survival (WoT Community Mod)"
}
