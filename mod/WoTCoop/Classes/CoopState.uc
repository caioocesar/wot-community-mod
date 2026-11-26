// Original work for the WheelOfTimeMod project (Milestone 1A, cooperative survival).
// Server-authoritative match state, replicated to every client (wave HUD, test automation).
class CoopState extends Info;

const PH_WARMUP = 0;
const PH_WAVE = 1;
const PH_INTERMISSION = 2;
const PH_VICTORY = 3;
const PH_DEFEAT = 4;
const PH_LOBBY = 5;

var byte Phase;
var int Wave, TotalWaves, EnemiesLeft, PlayersAlive, PlayersTotal, Kills;
var int SecondsLeft;		// of the current warm-up/intermission
var int SessionTick;		// server seconds since start (drives client test scripts)
var string LastEvent;
var string TestPlan;		// "" in normal play; scenario name for automated tests
var int ClientExitTick;		// tests: clients quit at this tick (0 = never)
var int ScriptTick;		// tests: seconds since every expected player joined (-1 = waiting)
// Atmosphere (Milestone 2, B4): how deep into the night the defence is (0 dusk .. 255 darkest)
// and the mood of the end (0 night, 1 dawn after a victory, 2 defeat). Clients grade their view.
var byte Night, Mood;
// Milestone 4: lobby and match settings
var byte Difficulty, MaxPlayersAllowed;
var string HostName, MapTitle;
var int ReadyCount;
var bool bEndChoice;		// the host may choose retry / lobby (results)
var bool bMashadar;		// Mashadar wakes in the last wave
// Milestone 4.8: Cooperative Survival 2.0 (CoopWaveDirector)
var bool bDirector;		// the director plans the waves (false: the M4 waves)
var byte WaveKind, NextKind;	// archetype of the wave being fought / of the next one (CoopWaveDirector WK_*)
var string WaveKindName, NextKindName, ThreatText;
var bool bWarning;		// the respite's last seconds: the next wave is announced
var int ThreatYaw;		// where the next / current wave comes from (yaw from the defenders)
var byte ThreatSectors;		// how many directions at once
var byte ObjState;		// 0 none, 1 active, 2 done, 3 failed
var string ObjText, RewardText;
var byte ObjProgress;		// 0..100: the seal's health, the purification, the survival timer
var vector ObjLocation;
var int TimerLeft, EnemiesQueued;
var bool bDark;			// a Darkness wave
var byte EliteState;		// M4.8 Elite Assault: 0 none, 1 the Myrddraal leads (alive), 2 it has fallen - the rest waver
var byte EliteHealthPct;
var vector EliteLocation;	// for the HUD's marker (once a second)
var byte RaidersNear;		// Siege: Shadowspawn beside the Seal now

replication
{
	reliable if (Role == ROLE_Authority)
		Phase, Wave, TotalWaves, EnemiesLeft, PlayersAlive, PlayersTotal, Kills, SecondsLeft,
		SessionTick, LastEvent, TestPlan, ClientExitTick, ScriptTick, Night, Mood, Difficulty, MaxPlayersAllowed,
		HostName, MapTitle, ReadyCount, bEndChoice, bMashadar,
		bDirector, WaveKind, NextKind, WaveKindName, NextKindName, ThreatText, bWarning, ThreatYaw, ThreatSectors, ObjState, ObjText,
		RewardText, ObjProgress, ObjLocation, TimerLeft, EnemiesQueued, bDark,
		EliteState, EliteHealthPct, EliteLocation, RaidersNear;
}

simulated function string PhaseName()
{
	switch (Phase)
	{
		case PH_WARMUP:
			return "Prepare";
		case PH_WAVE:
			return "Wave";
		case PH_INTERMISSION:
			return "Respite";
		case PH_VICTORY:
			return "Victory";
		case PH_DEFEAT:
			return "Defeat";
		case PH_LOBBY:
			return "Lobby";
	}
	return "?";
}

defaultproperties
{
	ScriptTick=-1
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=True
}
