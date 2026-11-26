// Original work for the WheelOfTimeMod project (Milestone 3.3, Track D - feasibility prototype).
// The game's own arena server screen (WOT.menuStartArenaServer: map, players, server name ...)
// with the game type set to the cooperative survival game. Starting is done by the original
// menu code (menuStartGame.GameClass); StartCoop() is a test hook that calls the original
// menuLong.StartMap with the co-op URL.
class CoopMenuStartServer extends menuStartArenaServer;

function StartCoop(string Map)
{
	Log("WOTMOD-COOP: menu start " $ Map $ " game=" $ GameClass);
	StartMap(Map $ "?Game=" $ string(GameClass), true);
}

defaultproperties
{
	GameClass=Class'WoTCoop.CoopGame'
}
