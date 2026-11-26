// Original work for the WheelOfTimeMod project (Milestone 2, Track A2: HD textures).
// Mip-probe sequence on our own test textures (WoTModA/WoTModA2048, each mip painted its own
// colour: mip0 red, mip1 green, mip2 blue, mip3 yellow...): the 256, 512, 1024 and 2048 textures
// are each magnified far beyond screen size (a renderer must sample mip0 there unless it caps the
// texture size), then the labelled checker is shown slightly magnified (orientation, palette,
// filtering) and finally all six boards at normal distance (mip selection).
class HDGame extends AGame;

function Magnify(int i)
{
	ClearBoards();
	AddBoard(Names[i], 1200, 100, 0);
	Log("WOTMOD-HD: magnified " $ Names[i]);
}

function Timer()
{
	local int i;
	local rotator Level0;

	Super(CGame).Timer();
	if (Viewer == None)
		foreach AllActors(class'PlayerPawn', Viewer)
			break;
	if (Viewer == None)
		return;
	Level0 = Viewer.ViewRotation;
	Level0.Pitch = 0;
	Viewer.ViewRotation = Level0;
	if (SessionTicks == 3)
		Magnify(1);
	if (SessionTicks == 5)
		Magnify(2);
	if (SessionTicks == 7)
		Magnify(3);
	if (SessionTicks == 9)
		Magnify(4);
	if (SessionTicks == 11)
	{
		ClearBoards();
		AddBoard(Names[5], 300, 100, 0);
		Log("WOTMOD-HD: labelled checker " $ Names[5]);
	}
	if (SessionTicks == 13)
	{
		ClearBoards();
		for (i = 0; i < 6; i++)
			AddBoard(Names[i], 60, 260, (i - 2.5) * 66);
		Log("WOTMOD-HD: row of six");
	}
	if (SessionTicks == 4 || SessionTicks == 6 || SessionTicks == 8 || SessionTicks == 10
		|| SessionTicks == 12 || SessionTicks == 14)
	{
		Log("WOTMOD-HD: screenshot t=" $ SessionTicks $ " boards=" $ NumBoards);
		Viewer.ConsoleCommand("shot");
	}
}
