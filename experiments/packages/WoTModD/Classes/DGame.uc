// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment D).
// Server-authoritative wave director: spawns AI enemies at navigation points around the
// players, points them at a player, applies test damage server-side, logs census and perf.
// URL options: ?Waves=N ?WaveSize=N ?WaveInterval=seconds ?Enemy=Package.Class
class DGame extends CGame;

var int Waves, WaveSize, WaveInterval, WavesSpawned, NextWaveAt;
var string EnemyClassName;
var class<Pawn> EnemyClass;
var int SpawnedTotal, KilledTotal, RejectedRequests, DamageTestAt;
var float FrameClock;
var int Frames;

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	Waves = GetIntOption(Options, "Waves", 3);
	WaveSize = GetIntOption(Options, "WaveSize", 3);
	WaveInterval = GetIntOption(Options, "WaveInterval", 12);
	EnemyClassName = ParseOption(Options, "Enemy");
	if (EnemyClassName == "")
		EnemyClassName = "WOTPawns.TrollocWeak";
	EnemyClass = class<Pawn>(DynamicLoadObject(EnemyClassName, class'Class'));
	NextWaveAt = 8;
	Log("WOTMOD-D: InitGame waves=" $ Waves $ " size=" $ WaveSize $ " interval=" $ WaveInterval
		$ " enemy=" $ EnemyClass);
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	Frames++;
	FrameClock += DeltaTime;
}

function Timer()
{
	local CProbe Probe;

	Super.Timer();
	foreach AllActors(class'CProbe', Probe)
		if (Probe.LastRequest != "")
		{
			RejectedRequests++;
			Log("WOTMOD-D: rejected client request '" $ Probe.LastRequest
				$ "' (only the server schedules waves; rejected=" $ RejectedRequests $ ")");
			Probe.LastRequest = "";
		}
	if (WavesSpawned < Waves && SessionTicks >= NextWaveAt)
	{
		WavesSpawned++;
		SpawnWave();
		NextWaveAt = SessionTicks + WaveInterval;
		if (WavesSpawned == 2)
			DamageTestAt = SessionTicks + 6;
	}
	if (SessionTicks == DamageTestAt)
		DamageTest();
	if (SessionTicks % 5 == 0)
	{
		Census();
		if (FrameClock > 0)
			Log("WOTMOD-D: perf server-fps=" $ int(Frames / FrameClock) $ " t=" $ SessionTicks);
		Frames = 0;
		FrameClock = 0;
	}
}

function PlayerPawn PickTarget()
{
	local Pawn P;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) != None && P.Health > 0)
			return PlayerPawn(P);
	return None;
}

function SpawnWave()
{
	local NavigationPoint N;
	local PlayerPawn Target;
	local Pawn NPC;
	local float D;
	local int Made, Failed;

	Target = PickTarget();
	if (Target == None || EnemyClass == None)
	{
		Log("WOTMOD-D: wave " $ WavesSpawned $ " skipped (target=" $ Target $ " class=" $ EnemyClass $ ")");
		return;
	}
	for (N = Level.NavigationPointList; N != None && Made < WaveSize; N = N.nextNavigationPoint)
	{
		D = VSize(N.Location - Target.Location);
		if (D < 600 || D > 2500 || FRand() < 0.3)
			continue;
		NPC = Spawn(EnemyClass,,, N.Location);
		if (NPC == None)
		{
			Failed++;
			continue;
		}
		Made++;
		SpawnedTotal++;
		if (Grunt(NPC) != None)
			Grunt(NPC).SeeEnemyPlayer(Target);
		Log("WOTMOD-D: wave " $ WavesSpawned $ " spawned " $ NPC $ " at " $ N $ " dist=" $ int(D)
			$ " target=" $ Target.PlayerReplicationInfo.PlayerName);
	}
	Log("WOTMOD-D: wave " $ WavesSpawned $ " done made=" $ Made $ " failed=" $ Failed $ " total=" $ SpawnedTotal);
	BroadcastMessage("WOTMOD-D: wave " $ WavesSpawned $ " incoming (" $ Made $ ")");
}

// Server-side damage through the normal TakeDamage path, attributed to a player.
function DamageTest()
{
	local Pawn P, NextP;
	local PlayerPawn Instigator;
	local int Hit;

	Instigator = PickTarget();
	for (P = Level.PawnList; P != None; P = NextP)
	{
		NextP = P.NextPawn;
		if (PlayerPawn(P) == None && P.Health > 0 && ClassIsChildOf(P.Class, EnemyClass) && Hit < 2)
		{
			Hit++;
			Log("WOTMOD-D: damage test on " $ P $ " hp before=" $ P.Health);
			P.TakeDamage(1000, Instigator, P.Location, vect(0,0,0), 'WOTMODTest');
			Log("WOTMOD-D: damage test on " $ P $ " hp after=" $ P.Health $ " state=" $ P.GetStateName());
		}
	}
}

function Killed(pawn Killer, pawn Other, name DamageType)
{
	Super.Killed(Killer, Other, DamageType);
	if (PlayerPawn(Other) == None)
	{
		KilledTotal++;
		Log("WOTMOD-D: killed " $ Other $ " by " $ Killer $ " type=" $ DamageType $ " kills=" $ KilledTotal);
	}
	else
		Log("WOTMOD-D: player died " $ Other.PlayerReplicationInfo.PlayerName $ " killer=" $ Killer);
}

function Census()
{
	local Pawn P;
	local int Alive, WithEnemy;
	local string States;

	for (P = Level.PawnList; P != None; P = P.NextPawn)
		if (PlayerPawn(P) == None && P.Health > 0 && ClassIsChildOf(P.Class, EnemyClass))
		{
			Alive++;
			if (P.Enemy != None)
				WithEnemy++;
			States = States $ " " $ P.GetStateName();
		}
	Log("WOTMOD-D: census t=" $ SessionTicks $ " alive=" $ Alive $ " with-enemy=" $ WithEnemy
		$ " spawned=" $ SpawnedTotal $ " killed=" $ KilledTotal $ " states:" $ States);
}
