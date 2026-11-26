// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment A).
// Shows our imported test textures in game: a row with every size, then the 2048, 256 and
// 24-bit-source versions one at a time filling the view, then 2048 and 1024 magnified far
// beyond screen size (mip0 must be sampled unless the renderer caps texture size).
class AGame extends CGame;

var PlayerPawn Viewer;
var ABoard Boards[8];
var int NumBoards;
var string Names[8];

function PostBeginPlay()
{
	Super.PostBeginPlay();
	Names[0] = "WoTModA.Tests.T64";
	Names[1] = "WoTModA.Tests.T256";
	Names[2] = "WoTModA.Tests.T512";
	Names[3] = "WoTModA.Tests.T1024";
	Names[4] = "WoTModA2048.Tests.T2048";
	Names[5] = "WoTModARGB.Tests.T256RGB";
}

function Texture LoadTex(string N)
{
	local Texture T;

	T = Texture(DynamicLoadObject(N, class'Texture'));
	if (T == None)
		Log("WOTMOD-A: could not load " $ N);
	else
		Log("WOTMOD-A: loaded " $ T $ " " $ T.USize $ "x" $ T.VSize);
	return T;
}

function ClearBoards()
{
	local int i;

	for (i = 0; i < NumBoards; i++)
		if (Boards[i] != None)
			Boards[i].Destroy();
	NumBoards = 0;
}

// One sprite of WorldSize units, Dist units ahead and Side units to the right of the eye.
function AddBoard(string TexName, float WorldSize, float Dist, float Side)
{
	local Texture T;
	local rotator Flat;
	local vector Eye, Fwd, Right;

	T = LoadTex(TexName);
	if (T == None)
		return;
	Flat = Viewer.ViewRotation;
	Flat.Pitch = 0;
	Fwd = vector(Flat);
	Flat.Yaw += 16384;
	Right = vector(Flat);
	Eye = Viewer.Location + vect(0,0,1) * Viewer.EyeHeight;
	Boards[NumBoards] = Spawn(class'ABoard',,, Eye + Fwd * Dist + Right * Side);
	Boards[NumBoards].Texture = T;
	Boards[NumBoards].DrawScale = WorldSize / T.USize;
	NumBoards++;
}

function Timer()
{
	local int i;
	local rotator Level0;

	Super.Timer();
	if (Viewer == None)
		foreach AllActors(class'PlayerPawn', Viewer)
			break;
	if (Viewer == None)
		return;
	Level0 = Viewer.ViewRotation;
	Level0.Pitch = 0;
	Viewer.ViewRotation = Level0;
	if (SessionTicks == 3)
		for (i = 0; i < 6; i++)
			AddBoard(Names[i], 60, 260, (i - 2.5) * 66);
	if (SessionTicks == 6)
	{
		ClearBoards();
		AddBoard(Names[4], 150, 100, 0);
	}
	if (SessionTicks == 8)
	{
		ClearBoards();
		AddBoard(Names[1], 150, 100, 0);
	}
	if (SessionTicks == 10)
	{
		ClearBoards();
		AddBoard(Names[5], 150, 100, 0);
	}
	// Extreme magnification: an uncapped renderer must sample mip0 here (mip-probe test).
	if (SessionTicks == 12)
	{
		ClearBoards();
		AddBoard(Names[4], 1200, 100, 0);
	}
	if (SessionTicks == 14)
	{
		ClearBoards();
		AddBoard(Names[3], 1200, 100, 0);
	}
	if (SessionTicks == 4 || SessionTicks == 7 || SessionTicks == 9 || SessionTicks == 11
		|| SessionTicks == 13 || SessionTicks == 15)
	{
		Log("WOTMOD-A: screenshot stage t=" $ SessionTicks $ " boards=" $ NumBoards);
		Viewer.ConsoleCommand("shot");
	}
}
