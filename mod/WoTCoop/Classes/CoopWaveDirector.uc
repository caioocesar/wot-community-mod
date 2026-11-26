// Original work for the WheelOfTimeMod project (Milestone 4.8).
// Cooperative Survival 2.0: the server-authoritative Wave Director (docs/research/SURVIVAL_2_M48.md). It decides every
// wave's archetype, composition, spawn directions and timing, active-enemy limit, special events and optional objective,
// judges its completion and hands out the rewards; CoopGame keeps the phases, the players and the damage rules.
//
//   archetypes: Standard Assault, Flanking Attack, Elite Assault (Myrddraal leading), Siege (Defend the Seal), Darkness,
//               Survival Timer, Purification (cleanse a taint of Shadar Logoth while holding it), Mashadar Event
//   sequence:   seeded (?Seed=), shaped - an opening assault, a varied middle, an objective, an elite or Mashadar finale
//   budget:     points per wave (base + growth) x party size x difficulty; each enemy class has a cost - the composition,
//               not only the count, grows; never health multipliers
//   spawning:   from one to three sectors round the defenders (flanking: several at once), on nodes with a path to a
//               defender (M4.7 rule), in groups, under an active cap that grows with the party - not all at once
// Data rows (archetype names, weights, timings) are defaultproperties of this class (edit in WoTCoop.ini: [WoTCoop.CoopWaveDirector]).
// Nothing here is a canonical event of the books; new Shadowspawn behaviour is not added (no channelling Trollocs).
class CoopWaveDirector extends Info config(WoTCoop);

const WK_STANDARD = 0;
const WK_FLANKING = 1;
const WK_ELITE = 2;
const WK_SIEGE = 3;
const WK_DARKNESS = 4;
const WK_SURVIVAL = 5;
const WK_PURIFY = 6;
const WK_MASHADAR = 7;
const NWK = 8;

const OBJ_NONE = 0;
const OBJ_SEAL = 1;
const OBJ_PURIFY = 2;
const OBJ_SURVIVE = 3;

var CoopGame G;
var int Seed, Rng;
var byte Plan[32];
var byte Kind;
// the wave being fought
var int Budget, Spent, ActiveCap, Groups, GroupsLeft;
var float NextGroupAt, GroupEvery, WaveStartAt, TimerEnd;
var int SectorYaw[3], NumSectors;
var bool bSpawnDone;
var Pawn Elite;
var CoopSeal Seal;
var CoopTaint Taint;
var byte ObjKind;
var float ObjValue;			// seal health 0..1 / purification 0..1
var bool bObjFailed, bObjDone;
var int SpawnedThisWave;
var bool bLeaderless;			// the Elite has fallen: the rest waver (CoopGame.ReduceDamage)
var int KillsThisWave, BalefireKills, DupKills, Raiders;
var Pawn RecentDown[8];
var int RecentAt;
var float NextCall;
var int MaxNear;

// --- data -------------------------------------------------------------------------------------------------
var config string KindNames[8], KindThreats[8];
var config float KindBudget[8];		// budget multiplier of the archetype
var config int CostWeak, CostMed, CostStrong, CostFade;	// budget points per Shadowspawn
var config int SurvivalSeconds, ActiveBase, ActivePerPlayer;
var config float SealHealthBase, SealHealthPerPlayer, SealDpsTrolloc, SealDpsFade;
var config float PurifyPerChanneler, PurifyCircleBonus;
var config float SealReach, SealUnguardedFactor, LeaderlessDamage;
var config int RaiderEvery;		// Siege: every n-th Trolloc goes for the Seal (1 = all, 0 = none)
var config string RewardItems[8];

// ?Plan=3,6,2,7 - an explicit sequence of archetypes (WK_* numbers) instead of the seeded one (designers, tests)
function UsePlan(string P)
{
	local int W, Comma;
	local string Tok;

	W = 0;
	while (P != "" && W < 32)
	{
		Comma = InStr(P, ",");
		if (Comma < 0)
		{
			Tok = P;
			P = "";
		}
		else
		{
			Tok = Left(P, Comma);
			P = Mid(P, Comma + 1);
		}
		Plan[W++] = Clamp(int(Tok), 0, NWK - 1);
	}
	Log("WOTMOD-COOP: wave director explicit plan=" $ PlanText());
}

function Setup(CoopGame InGame, int InSeed)
{
	local int i, W;

	G = InGame;
	Seed = InSeed;
	if (Seed <= 0)
		Seed = 1 + int(FRand() * 30000);
	Rng = Seed;
	for (W = 1; W <= Min(G.TotalWaves, 32); W++)
	{
		Plan[W - 1] = PlanFor(W);
		for (i = 0; i < 4 && W > 1 && Plan[W - 1] == Plan[W - 2]; i++)
			Plan[W - 1] = PlanFor(W);		// never the same archetype twice in a row
	}
	Log("WOTMOD-COOP: wave director seed=" $ Seed $ " plan=" $ PlanText());
	for (i = 0; i < 8; i++)
		if (KindNames[i] == "")
			Log("WOTMOD-COOP: wave director: archetype " $ i $ " has no name (config)");
}

// deterministic, tiny LCG: the same seed gives the same match
function int Next(int Range)
{
	Rng = (Rng * 1103 + 12345) % 65536;
	if (Range <= 0)
		return 0;
	return (Rng / 64) % Range;		// M4.8: the high bits (the low ones of this LCG repeat in a short cycle: every reward was the same)
}

// shaped sequence: 1 an opening assault; the middle varied; an objective wave before the end; the last an Elite
// Assault (or the Mashadar Event when Mashadar is on)
function byte PlanFor(int W)
{
	local int N, Mid;

	N = G.TotalWaves;
	if (W == 1)
		return WK_STANDARD;
	if (W == N)
	{
		if (G.bMashadar)
			return WK_MASHADAR;
		return WK_ELITE;
	}
	if (N >= 4 && W == N - 1)
	{
		if (Next(2) == 0)
			return WK_SIEGE;
		return WK_PURIFY;
	}
	Mid = Next(5);
	switch (Mid)
	{
		case 0: return WK_FLANKING;
		case 1: return WK_SURVIVAL;
		case 2: return WK_DARKNESS;
		case 3:
			if (W >= 3)
				return WK_SIEGE;
			return WK_FLANKING;
		case 4: return WK_PURIFY;
	}
	return WK_STANDARD;
}

function string PlanText()
{
	local int W;
	local string S;

	for (W = 1; W <= Min(G.TotalWaves, 32); W++)
		S = S $ " " $ W $ ":" $ KindNames[Plan[W - 1]];
	return S;
}

function byte KindOf(int W)
{
	if (W < 1 || W > 32)
		return WK_STANDARD;
	return Plan[W - 1];
}

// --- the warning, during the last seconds of the respite -------------------------------------------------------
function AnnounceNext(int W)
{
	local byte K;

	K = KindOf(W);
	ChooseSectors(K);
	G.Coop.NextKind = K;
	G.Coop.NextKindName = KindNames[K];
	G.Coop.ThreatYaw = SectorYaw[0];
	G.Coop.ThreatSectors = NumSectors;
	G.Coop.ThreatText = KindThreats[K];
	G.Coop.bWarning = true;
	Log("WOTMOD-COOP: wave director warns wave " $ W $ " " $ KindNames[K] $ " sectors=" $ NumSectors $ " yaw=" $ SectorYaw[0]);
}

// the directions they come from: one main sector; flanking two or three at once, spread round the defenders
function ChooseSectors(byte K)
{
	local int i;

	NumSectors = 1;
	if (K == WK_FLANKING)
		NumSectors = 2 + Next(2);
	else if (K == WK_ELITE || K == WK_SIEGE)
		NumSectors = 2;
	SectorYaw[0] = Next(65536);
	for (i = 1; i < NumSectors; i++)
		SectorYaw[i] = (SectorYaw[0] + i * 65536 / NumSectors + Next(6000) - 3000) & 65535;
}

// --- the wave ---------------------------------------------------------------------------------------------
function BeginWave(int W)
{
	local int Players, Alive;

	Kind = KindOf(W);
	if (!G.Coop.bWarning)
		ChooseSectors(Kind);
	G.Coop.bWarning = false;
	G.CountPlayers(Alive, Players);
	Players = Max(Players, 1);
	// points ~ 3 x the M4 wave's head count (average cost ~2.6): a little more than M4, never a health multiplier
	Budget = Max(2 * CostWeak, int((G.WaveBase + G.WaveGrowth * (W - 1)) * 3.0 * KindBudget[Kind] * G.PartyFactor() * G.DifficultyFactor() + 0.5));
	// M4.8 (the all-archetype run: solo waves of 1-4 Shadowspawn, an Elite Assault of the Fade alone): a floor of 2 + wave
	// weak heads' worth, whatever the party - more players add to it; never less than a fight
	// (solo, M4.8 balance runs: three Trollocs in the opening wave already overwhelmed a lone channeler - one head fewer)
	Budget = Max(Budget, (2 + W - int(Players <= 1)) * CostWeak);
	Spent = 0;
	MaxNear = 0;
	SpawnedThisWave = 0;
	ActiveCap = ActiveBase + ActivePerPlayer * Players;
	if (Kind == WK_SURVIVAL)
		ActiveCap = 1 + 2 * Players;		// a steady pressure, not a flood
	Groups = 3 + W / 2;
	if (Kind == WK_SURVIVAL)
		Groups = 99;		// they keep coming until the timer ends
	GroupsLeft = Groups;
	GroupEvery = 9.0;
	if (Kind == WK_FLANKING)
		GroupEvery = 6.0;
	if (Kind == WK_SURVIVAL)
		GroupEvery = 7.0;
	NextGroupAt = Level.TimeSeconds;
	WaveStartAt = Level.TimeSeconds;
	bSpawnDone = false;
	Elite = None;
	bLeaderless = false;
	KillsThisWave = 0;
	BalefireKills = 0;
	Raiders = 0;
	NextCall = 0;
	ObjKind = OBJ_NONE;
	ObjValue = 0;
	bObjDone = false;
	bObjFailed = false;
	TimerEnd = 0;
	G.Coop.WaveKind = Kind;
	G.Coop.WaveKindName = KindNames[Kind];
	G.Coop.ObjState = 0;
	G.Coop.ObjText = "";
	G.Coop.TimerLeft = 0;
	G.Coop.bDark = Kind == WK_DARKNESS;
	G.Coop.EliteState = 0;
	G.Coop.RaidersNear = 0;
	switch (Kind)
	{
		case WK_SIEGE:
			StartSeal(Players);
			break;
		case WK_PURIFY:
			StartPurify();
			break;
		case WK_SURVIVAL:
			ObjKind = OBJ_SURVIVE;
			TimerEnd = Level.TimeSeconds + SurvivalSeconds;
			G.Coop.ObjState = 1;
			G.Coop.ObjText = "Survive until the timer ends";
			break;
		case WK_MASHADAR:
			if (G.Mash == None)
				G.WakeMashadar();
			break;
	}
	Log("WOTMOD-COOP: wave director wave " $ W $ " " $ KindNames[Kind] $ " budget=" $ Budget $ " cap=" $ ActiveCap $ " groups=" $ Groups
		$ " sectors=" $ NumSectors $ " objective=" $ ObjKind);
	SpawnGroup();
}

// Defend the Seal: one of the Dark One's seals on its altar, set down in the middle of the defenders
function StartSeal(int Players)
{
	local vector At;

	At = DefendersCentre();
	Seal = Spawn(class'CoopSeal',,, At);
	if (Seal == None)
	{
		Log("WOTMOD-COOP: wave director: no room for the seal - the siege is fought without it");
		return;
	}
	Seal.Init(SealHealthBase + SealHealthPerPlayer * Players);
	ObjKind = OBJ_SEAL;
	ObjValue = 1.0;
	G.Coop.ObjState = 1;
	G.Coop.ObjText = "Defend the Seal";
	G.Coop.ObjProgress = 100;
	Log("WOTMOD-COOP: objective seal placed health=" $ int(Seal.MaxHealth));
}

// Purification: a taint of Shadar Logoth a little away from the defenders; holding the Source near it cleanses it
function StartPurify()
{
	local NavigationPoint N, Best;
	local vector C;
	local float D, BestScore, Score;

	C = DefendersCentre();
	for (N = Level.NavigationPointList; N != None; N = N.nextNavigationPoint)
	{
		if (N.IsA('MashadarPathNode'))
			continue;
		D = VSize(N.Location - C);
		if (D < 350 || D > 900)
			continue;
		Score = -Abs(D - 550) + FRand() * 80;
		if (Best == None || Score > BestScore)
		{
			Best = N;
			BestScore = Score;
		}
	}
	if (Best == None)
	{
		Log("WOTMOD-COOP: wave director: no place for the taint - the wave is fought without it");
		return;
	}
	Taint = Spawn(class'CoopTaint',,, Best.Location);
	if (Taint == None)
		return;
	ObjKind = OBJ_PURIFY;
	ObjValue = 0;
	G.Coop.ObjState = 1;
	G.Coop.ObjText = "Cleanse the taint: hold the Source beside it";
	G.Coop.ObjProgress = 0;
	G.Coop.ObjLocation = Taint.Location;
	Log("WOTMOD-COOP: objective taint placed " $ int(VSize(Taint.Location - C)) $ " from the defenders");
}

function vector DefendersCentre()
{
	local Pawn P;
	local vector Sum;
	local int n;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health > 0)
		{
			Sum += P.Location;
			n++;
		}
	if (n == 0)
		return Location;
	return Sum / n;
}

// the next enemy of the composition: the archetype's weights, within what is left of the budget
function string NextClass(out int Cost)
{
	local int Left, R, Fades;

	Left = Budget - Spent;
	Fades = CountFades();
	// an Elite Assault always has its leader, even on a budget too small for one (solo, low difficulty)
	if ((Kind == WK_ELITE && Fades < 1 + int(G.Coop.Wave >= 4) + int(G.Coop.PlayersTotal >= 3)) && (Left >= CostFade || Elite == None))
	{
		Cost = CostFade;
		return "WOTPawns.Myrddraal";
	}
	if (Kind == WK_DARKNESS && Fades < 1 && Left >= CostFade && SpawnedThisWave >= 2)
	{
		Cost = CostFade;
		return "WOTPawns.Myrddraal";	// in the dark a Fade hunts among them
	}
	// M4.8 balance (1-4 player runs at normal: every party fell in wave 2-3, almost all to the medium Trollocs' ranged
	// attacks from three sides): fewer archers early - medium 40 % in wave 2, 60 % later; strong from wave 3, 15 % + 5 %/wave
	R = Next(100);
	if (G.Coop.Wave >= 3 && R < 15 + 5 * G.Coop.Wave && Left >= CostStrong)
	{
		Cost = CostStrong;
		return "WOTPawns.TrollocStrong";
	}
	if (G.Coop.Wave >= 2 && R < 40 + 20 * int(G.Coop.Wave >= 3) && Left >= CostMed)
	{
		Cost = CostMed;
		return "WOTPawns.TrollocMed";
	}
	Cost = CostWeak;
	return "WOTPawns.TrollocWeak";
}

function int CountFades()
{
	local int i, n;

	for (i = 0; i < G.NumEnemies; i++)
		if (G.EnemyAt(i) != None && G.EnemyAt(i).IsA('Myrddraal') && G.EnemyAt(i).Health > 0)
			n++;
	return n;
}

// one group from the sectors, as far as the cap and the budget allow
function SpawnGroup()
{
	local int Want, Made, i, Cost, s, Alive;
	local string C;
	local Pawn NPC;

	Alive = G.EnemiesAlive();
	// the rest of the budget over the groups left, in heads at the medium cost (at least one)
	Want = Min(ActiveCap - Alive, Max(1, ((Budget - Spent) + CostMed * GroupsLeft - 1) / (CostMed * Max(1, GroupsLeft))));
	if (Kind == WK_SURVIVAL)
		Want = Min(ActiveCap - Alive, 1 + G.Coop.PlayersTotal / 2);
	for (i = 0; i < Want && (Spent < Budget || Kind == WK_SURVIVAL); i++)
	{
		C = NextClass(Cost);
		s = i % Max(NumSectors, 1);
		NPC = G.SpawnInSector(C, SectorYaw[s]);
		if (NPC == None)
			continue;
		if (!(NPC.IsA('Myrddraal') && Elite == None && Kind == WK_ELITE))
			Spent += Cost;		// the Elite's leader comes on top of the budget: its Trollocs are not traded for it
		Made++;
		SpawnedThisWave++;
		if (NPC.IsA('Myrddraal') && Elite == None && Kind == WK_ELITE)
		{
			Elite = NPC;
			G.Coop.EliteState = 1;
			G.Coop.EliteHealthPct = 100;
			G.Announce("A Myrddraal leads this assault. Kill the Fade and the rest will waver.");
			Log("WOTMOD-COOP: elite " $ NPC.Name $ " leads the wave health=" $ NPC.Health);
		}
		// Siege: some of the Trollocs go for the Seal itself
		if (Kind == WK_SIEGE && Seal != None && RaiderEvery > 0 && !NPC.IsA('Myrddraal') && (SpawnedThisWave % RaiderEvery) == 0)
		{
			G.MarkRaider(NPC);
			Raiders++;
		}
	}
	GroupsLeft--;
	if (GroupsLeft <= 0 || (Spent >= Budget && Kind != WK_SURVIVAL))
		bSpawnDone = true;
	NextGroupAt = Level.TimeSeconds + GroupEvery;
	if (Made > 0)
		Log("WOTMOD-COOP: wave director group " $ (Groups - GroupsLeft) $ " +" $ Made $ " spent=" $ Spent $ "/" $ Budget $ " alive=" $ (Alive + Made));
}

// every second during a wave (CoopGame.Timer): groups, objectives, completion. True when the wave is over.
function bool WaveTick()
{
	local int Alive;

	Alive = G.EnemiesAlive();
	// the next group on its time, or sooner once the field is nearly clear (never within 3 s of the last)
	if (!bSpawnDone && (Level.TimeSeconds >= NextGroupAt || (Alive <= ActiveCap / 3 && Level.TimeSeconds >= NextGroupAt - GroupEvery + 3.0)))
		SpawnGroup();
	if (Elite != None && !Elite.bDeleteMe && Elite.Health > 0)
	{
		G.Coop.EliteLocation = Elite.Location;
		G.Coop.EliteHealthPct = Clamp(int(100.0 * Elite.Health / FMax(Elite.default.Health, 1) + 0.5), 1, 100);
	}
	switch (ObjKind)
	{
		case OBJ_SEAL: TickSeal(); break;
		case OBJ_PURIFY: TickPurify(); break;
		case OBJ_SURVIVE:
			G.Coop.TimerLeft = Max(0, int(TimerEnd - Level.TimeSeconds + 0.99));
			G.Coop.ObjProgress = Clamp(100 - int(100 * (TimerEnd - Level.TimeSeconds) / FMax(SurvivalSeconds, 1)), 0, 100);
			if (Level.TimeSeconds >= TimerEnd)
			{
				bObjDone = true;
				G.Coop.ObjState = 2;
				bSpawnDone = true;
				G.DispelWave("dawn's grey light holds them back - they withdraw into the mist");
				return true;
			}
			return false;
	}
	G.Coop.EnemiesQueued = Max(0, Budget - Spent);
	return bSpawnDone && Alive == 0;
}

function TickSeal()
{
	local int i, Near;
	local float Dps;
	local Pawn E, P;

	if (Seal == None || Seal.bDeleteMe || bObjFailed)
		return;
	if (Level.TimeSeconds >= NextCall)
	{
		NextCall = Level.TimeSeconds + 3.0;
		G.CallToSeal(Seal);
	}
	for (i = 0; i < G.NumEnemies; i++)
	{
		E = G.EnemyAt(i);
		if (E != None && E.Health > 0 && VSize(E.Location - Seal.Location) < SealReach)
		{
			Near++;
			if (E.IsA('Myrddraal'))
				Dps += SealDpsFade;
			else
				Dps += SealDpsTrolloc;
		}
	}
	G.Coop.RaidersNear = Near;
	MaxNear = Max(MaxNear, Near);
	// left alone, it falls faster: a defender within 450 units keeps the Shadowspawn's attention divided
	P = G.NearestPlayer(Seal.Location);
	if (Dps > 0 && (P == None || VSize(P.Location - Seal.Location) > 450))
		Dps *= SealUnguardedFactor;
	if (Dps > 0)
		Seal.Strike(Dps * Seal.WardFactor());
	ObjValue = Seal.Health / FMax(Seal.MaxHealth, 1);
	G.Coop.ObjProgress = Clamp(int(ObjValue * 100 + 0.5), 0, 100);
	if (Seal.Health <= 0)
	{
		bObjFailed = true;
		G.Coop.ObjState = 3;
		G.Announce("The Seal is broken - the Shadow strengthens.");
		Log("WOTMOD-COOP: objective seal failed");
		Seal.Break();
	}
}

function TickPurify()
{
	local ChannelerInfo C;
	local float Rate;
	local int Near;

	if (Taint == None || Taint.bDeleteMe || bObjDone)
		return;
	foreach AllActors(class'ChannelerInfo', C)
		if (C.IsAlive() && C.ChannelState != 0 && C.ChannelState != 3 && VSize(C.Owner.Location - Taint.Location) < 190)
		{
			Near++;
			Rate += PurifyPerChanneler;
			if (C.Circle != None && C.Circle.NumMembers > 1)
				Rate += PurifyCircleBonus;	// a circle's joined flows cleanse faster (never required)
		}
	ObjValue = FMin(1.0, ObjValue + Rate);
	Taint.Cleansing = Near;
	Taint.Progress = ObjValue;
	G.Coop.ObjProgress = int(ObjValue * 100);
	if (ObjValue >= 1.0)
	{
		bObjDone = true;
		G.Coop.ObjState = 2;
		G.Announce("The taint is cleansed.");
		Log("WOTMOD-COOP: objective purification done");
		Taint.Cleanse();
	}
}

// CoopGame.Killed, once per wave enemy down (any cause: weaves, Balefire's unmaking, ter'angreal, Mashadar). A second
// report of the same death is counted and ignored, so no kill is ever counted twice in the wave's accounting.
function EnemyDown(Pawn Killer, Pawn Other, name DamageType)
{
	local int i;

	for (i = 0; i < 8; i++)
		if (RecentDown[i] == Other)
		{
			DupKills++;
			Log("WOTMOD-COOP: wave director: a second death report for " $ Other $ " ignored (" $ DamageType $ ")");
			return;
		}
	RecentDown[RecentAt] = Other;
	RecentAt = (RecentAt + 1) % 8;
	KillsThisWave++;
	if (DamageType == 'Balefire')
		BalefireKills++;
	if (Other == Elite && Elite != None)
	{
		bLeaderless = true;
		G.Coop.EliteState = 2;
		G.Coop.EliteHealthPct = 0;
		G.Announce("The Myrddraal is down - the Shadowspawn waver!");
		Log("WOTMOD-COOP: elite down by " $ Killer $ " type=" $ DamageType $ " - the rest waver (damage x" $ LeaderlessDamage $ ")");
		Elite = None;
	}
}

// the wave is over (CoopGame): judge the objective, reward, clean up
function EndWave(int W)
{
	local bool bReward;

	if (ObjKind == OBJ_SEAL && !bObjFailed)
	{
		bObjDone = true;
		G.Coop.ObjState = 2;
	}
	if (ObjKind == OBJ_PURIFY && !bObjDone)
	{
		bObjFailed = true;
		G.Coop.ObjState = 3;
		G.Announce("The taint was not cleansed in time.");
	}
	bReward = bObjDone || Kind == WK_ELITE || Kind == WK_MASHADAR;
	Log("WOTMOD-COOP: wave director wave " $ W $ " over kind=" $ KindNames[Kind] $ " objective=" $ ObjKind $ " done=" $ bObjDone $ " failed=" $ bObjFailed
		$ " spawned=" $ SpawnedThisWave $ " seconds=" $ int(Level.TimeSeconds - WaveStartAt));
	Log("WOTMOD-COOP: wave director accounting wave " $ W $ " kills=" $ KillsThisWave $ " balefire=" $ BalefireKills $ " duplicates=" $ DupKills
		$ " raiders=" $ Raiders $ " raid-calls=" $ G.RaidCalls $ " nopath-moves=" $ G.NoPathMoves $ " stuck-moves=" $ G.StuckMoves
		$ " wander-moves=" $ G.DisengagedMoves $ " guard-heals=" $ G.GuardHeals $ " seal=" $ G.Coop.ObjProgress $ " at-seal-max=" $ MaxNear);
	if (bReward)
		GiveItemReward();
	G.OfferUpgrades(W, bObjDone);
	if (Seal != None)
		Seal.LifeSpan = 2.5;
	if (Taint != None)
		Taint.LifeSpan = 2.5;
	Seal = None;
	Taint = None;
	G.Coop.bDark = false;
}

// an original ter'angreal set down before one of the defenders (the game's own item and rules: charges, selection,
// inventory) - for an objective held or an elite wave beaten
function GiveItemReward()
{
	local Pawn P, Best;
	local class<Inventory> K;
	local Inventory I;
	local string Name;
	local vector X, Y, Z;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health > 0 && (Best == None || Next(2) == 0))
			Best = P;
	if (Best == None)
		return;
	Name = RewardItems[Next(8)];
	if (Name == "")
		Name = RewardItems[0];
	K = class<Inventory>(DynamicLoadObject(Name, class'Class'));
	if (K == None)
	{
		Log("WOTMOD-COOP: reward " $ Name $ " not found");
		return;
	}
	GetAxes(Best.Rotation, X, Y, Z);
	I = Spawn(K,,, Best.Location + X * 70 + vect(0,0,10));
	if (I == None)
		I = Spawn(K,,, Best.Location + vect(0,0,30));
	if (I == None)
		return;
	G.Coop.RewardText = "A ter'angreal for " $ Best.PlayerReplicationInfo.PlayerName $ ": " $ I.ItemName;
	G.Announce(G.Coop.RewardText);
	Log("WOTMOD-COOP: reward " $ I.Class $ " set down before " $ Best.PlayerReplicationInfo.PlayerName);
}

defaultproperties
{
	KindNames(0)="Standard Assault"
	KindNames(1)="Flanking Attack"
	KindNames(2)="Elite Assault"
	KindNames(3)="Siege"
	KindNames(4)="Darkness"
	KindNames(5)="Survival"
	KindNames(6)="Purification"
	KindNames(7)="Mashadar"
	KindThreats(0)="Shadowspawn advance from one direction."
	KindThreats(1)="They come from several sides at once - watch your back."
	KindThreats(2)="A Myrddraal leads them. Kill the Fade and they waver."
	KindThreats(3)="Defend the Seal: Shadowspawn beside it break it."
	KindThreats(4)="The night closes in. A Fade hunts in the dark."
	KindThreats(5)="They keep coming. Hold out until the timer ends."
	KindThreats(6)="A taint of Shadar Logoth: hold the Source beside it to cleanse it."
	KindThreats(7)="Mashadar wakes. Do not let the mist touch you."
	KindBudget(0)=1.0
	KindBudget(1)=1.1
	KindBudget(2)=1.2
	KindBudget(3)=0.9
	KindBudget(4)=0.85
	KindBudget(5)=0.8
	KindBudget(6)=0.9
	KindBudget(7)=0.9
	CostWeak=2
	CostMed=3
	CostStrong=4
	CostFade=8
	SurvivalSeconds=60
	ActiveBase=2
	ActivePerPlayer=2
	SealHealthBase=260
	SealHealthPerPlayer=60
	SealDpsTrolloc=6
	SealDpsFade=12
	PurifyPerChanneler=0.028
	PurifyCircleBonus=0.012
	SealReach=220
	SealUnguardedFactor=1.5
	LeaderlessDamage=1.35
	RaiderEvery=2
	RewardItems(0)="Angreal.AngrealInvFireball"
	RewardItems(1)="Angreal.AngrealInvDart"
	RewardItems(2)="Angreal.AngrealInvShield"
	RewardItems(3)="Angreal.AngrealInvExpWard"
	RewardItems(4)="Angreal.AngrealInvSoulBarb"
	RewardItems(5)="Angreal.AngrealInvAirShield"
	RewardItems(6)="Angreal.AngrealInvFireShield"
	RewardItems(7)="Angreal.AngrealInvWaterShield"
	RemoteRole=ROLE_None
}
