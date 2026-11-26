// Original work for the WheelOfTimeMod project (Milestone 1, experiment B3).
// Same camera, same sizes: the original 256 px floor texture and the 1024 px candidate side by
// side, then each one magnified alone. Screenshots at t=4, 7 and 9.
class B3Game extends CGame;

var PlayerPawn Viewer;
var B3Board Boards[2];

function B3Board AddBoard(Texture T, float WorldSize, float Dist, float Side)
{
	local rotator Flat;
	local vector Eye, Fwd, Right;
	local B3Board B;

	Flat = Viewer.ViewRotation;
	Flat.Pitch = 0;
	Fwd = vector(Flat);
	Flat.Yaw += 16384;
	Right = vector(Flat);
	Eye = Viewer.Location + vect(0,0,1) * Viewer.EyeHeight;
	B = Spawn(class'B3Board',,, Eye + Fwd * Dist + Right * Side);
	B.Texture = T;
	B.DrawScale = WorldSize / T.USize;
	Log("WOTMOD-B3: board " $ T $ " " $ T.USize $ "x" $ T.VSize $ " size=" $ WorldSize);
	return B;
}

function Clear()
{
	if (Boards[0] != None)
		Boards[0].Destroy();
	if (Boards[1] != None)
		Boards[1].Destroy();
	Boards[0] = None;
	Boards[1] = None;
}

function Timer()
{
	local Texture Orig, HD;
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
	Orig = Texture(DynamicLoadObject("MordethT.StonStre4801c1", class'Texture'));
	HD = Texture(DynamicLoadObject("WoTModB3.StonStreHD8", class'Texture'));
	if (SessionTicks == 3)
	{
		Boards[0] = AddBoard(Orig, 90, 130, -48);
		Boards[1] = AddBoard(HD, 90, 130, 48);
	}
	if (SessionTicks == 6)
	{
		Clear();
		Boards[0] = AddBoard(Orig, 400, 100, 0);
	}
	if (SessionTicks == 8)
	{
		Clear();
		Boards[1] = AddBoard(HD, 400, 100, 0);
	}
	// wall clock per tick: lets wotlab.glshots match the OpenGL shim's periodic captures
	Log("WOTMOD-B3: perf t=" $ SessionTicks $ " wall=" $ Level.Minute $ ":" $ Level.Second $ "." $ Level.Millisecond);
	if (SessionTicks == 4 || SessionTicks == 7 || SessionTicks == 9)
	{
		Log("WOTMOD-B3: screenshot stage t=" $ SessionTicks);
		Viewer.ConsoleCommand("shot");
	}
}
