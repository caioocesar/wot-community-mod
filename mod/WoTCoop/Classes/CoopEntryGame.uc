// Original work for the WheelOfTimeMod project (Milestone 3.3, Track D - feasibility prototype).
// The front end (entry level) game with the co-op main menu. Selected without touching the
// game's files by the working copy's URL settings, e.g. [URL] LocalMap=WheelOfTime.wot with
// ?Game=WoTCoop.CoopEntryGame on the command line (see docs/research/COOP_FRONTEND_FEASIBILITY.md).
class CoopEntryGame extends giEntry;

defaultproperties
{
	HUDType=Class'WoTCoop.CoopMenuHUD'
}
