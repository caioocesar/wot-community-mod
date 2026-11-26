// Original work for the WheelOfTimeMod project (Milestone 4, Track A2).
// Host a Cooperative Survival game: map, players (1-4), difficulty, waves; local-network hosting
// on the game's port. "Create the lobby" starts a listen server with the co-op game in its lobby
// phase (players gather, choose, ready up; the host starts). No Internet matchmaking, no NAT
// traversal: friends join by address (CoopMenuJoin).
class CoopMenuHost extends CoopMenu;

var string MapURLs[4], MapTitles[4];
var int NumMaps, MapIndex;
var string TestExtra;		// automated tests only (M4MenuTest)

function CoopMenuCoop Hub()
{
	return CoopMenuCoop(ParentMenu);
}

function string Value(int i)
{
	switch (i)
	{
		case 0: return MapTitles[MapIndex];
		case 1: return string(Hub().HostPlayers);
		case 2: return DifficultyLabel(Hub().HostDifficulty);
		case 3: return string(Hub().HostWaves);
		case 4:
			if (Hub().HostMashadar != 0)
				return "In the last wave";
			return "Off";
		case 5: return "Local network, port 7777";
	}
	return "";
}

function bool Enabled(int i)
{
	return i != 5;
}

function bool Change(int i, int Dir)
{
	local CoopMenuCoop H;

	H = Hub();
	switch (i)
	{
		case 0:
			MapIndex = (MapIndex + NumMaps + Dir) % NumMaps;
			return NumMaps > 1;
		case 1:
			H.HostPlayers = Clamp(H.HostPlayers + Dir, 1, 4);
			break;
		case 2:
			H.HostDifficulty = Clamp(H.HostDifficulty + Dir, 0, 2);
			break;
		case 3:
			H.HostWaves = Clamp(H.HostWaves + Dir, 1, 10);
			break;
		case 4:
			H.HostMashadar = 1 - Min(H.HostMashadar, 1);
			break;
		default:
			return false;
	}
	H.SaveConfig();
	return true;
}

function Activate(int i)
{
	local string URL;
	local CoopMenuCoop H;

	if (i == 6)
	{
		H = Hub();
		URL = MapURLs[MapIndex] $ "?Game=WoTCoop.CoopGame?Listen?Lobby=1?MaxPlayers=" $ H.HostPlayers
			$ "?Difficulty=" $ H.HostDifficulty $ "?Waves=" $ H.HostWaves $ "?Mashadar=" $ Min(H.HostMashadar, 1)
			$ "?Source=" $ Caps(SourceLabel(H.Src())) $ "?Class=" $ ClassForSource(H.Src()) $ TestExtra;
		Log("WOTMOD-COOP: menu host " $ URL);
		SetStatus("Creating the lobby...");
		StartMap(URL, true);
	}
	else if (i == 7)
		ExitMenu();
	else
		Change(i, 1);
}

defaultproperties
{
	Title="HOST A GAME"
	Subtitle="Your computer hosts the lobby; friends on the local network join by its address."
	Count=8
	Labels(0)="Map"
	Labels(1)="Players"
	Labels(2)="Difficulty"
	Labels(3)="Waves"
	Labels(4)="Mashadar"
	Labels(5)="Hosting"
	Labels(6)="Create the lobby"
	Labels(7)="Back"
	Helps(0)="The ruins of Aridhol (Shadar Logoth) - the map the co-op mode is built and tested on."
	Helps(1)="Room for this many channelers; the waves scale with how many actually play."
	Helps(2)="Easy: fewer, gentler Shadowspawn.  Hard: more, and they hit harder."
	Helps(3)="Repel this many waves to see the dawn."
	Helps(4)="The living mist of Aridhol hunts the defenders in the last wave. Do not let it touch you."
	Helps(5)="Local network only (no Internet matchmaking). Port 7777 must be reachable by your friends."
	Helps(6)="Start the server and open the lobby. You start the defence when everyone is ready."
	Helps(7)="Back to Cooperative Survival."
	NumMaps=1
	MapURLs(0)="Arena_05"
	MapTitles(0)="Ruins of Aridhol"
}
