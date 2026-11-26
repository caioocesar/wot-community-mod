// Original work for the WheelOfTimeMod project (Milestone 3).
// Identical source/HD camera sequence: actual Arena_05 floors, then a magnified mip panel.
// No gameplay enemies, casts, random camera selection or edits to original packages.
class MaterialGame extends CGame;

var PlayerPawn Viewer;
var vector Origin;
var rotator Facing;
var MaterialBoard Boards[16];
var int SecFrames;
var float SecTime;
var bool bExplicitView;
var vector ExplicitOrigin;
var int ExplicitYaw;

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	bExplicitView = ParseOption(Options, "ViewX") != "";
	ExplicitOrigin.X = float(ParseOption(Options, "ViewX"));
	ExplicitOrigin.Y = float(ParseOption(Options, "ViewY"));
	ExplicitOrigin.Z = float(ParseOption(Options, "ViewZ"));
	ExplicitYaw = GetIntOption(Options, "ViewYaw", 0);
}

function InitView()
{
	local NavigationPoint N;
	local vector Lower;
	local float Best, D;
	Log("WOTMOD-M3: initial from=" $ Viewer.Location $ " rot=" $ Viewer.ViewRotation);
	for (N = Level.NavigationPointList; N != None; N = N.nextNavigationPoint)
		if (PlayerStart(N) != None)
		{
			Origin = N.Location;
			Facing = N.Rotation;
			break;
		}
	// The first spawn is on a slab-paved balcony; inspect the adjacent lower street.
	Best = 1500;
	Lower = Origin;
	for (N = Level.NavigationPointList; N != None; N = N.nextNavigationPoint)
		if (N.Location.Z < Origin.Z - 100)
		{
			D = VSize(N.Location - Origin);
			if (D < Best)
			{
				Lower = N.Location;
				Best = D;
			}
		}
	Origin = Lower;
	if (bExplicitView)
	{
		Origin = ExplicitOrigin;
		Facing.Pitch = 0;
		Facing.Yaw = ExplicitYaw;
		Facing.Roll = 0;
	}
	Viewer.SetPhysics(PHYS_Flying);
	Viewer.bCollideWorld = False;
	Viewer.Health = 999;
}

function Pose(int Index)
{
	local rotator R;
	local vector P;
	P = Origin;
	R = Facing;
	if (Index == 0)
		R.Pitch = 0;
	else if (Index == 1)
	{
		P.Z += 160;
		R.Pitch = -16384;
	}
	else if (Index == 2)
	{
		P += vector(Facing) * 180;
		P.Z += 40;
		R.Pitch = -9000;
	}
	else
	{
		P.Z += 220;
		R.Pitch = 0;
	}
	Viewer.SetLocation(P);
	Viewer.SetRotation(R);
	Viewer.ViewRotation = R;
	Viewer.Velocity = vect(0,0,0);
	Viewer.Acceleration = vect(0,0,0);
	Log("WOTMOD-M3: pose=" $ Index $ " from=" $ P $ " rot=" $ R);
}

function Timer()
{
	Super.Timer();
	if (Viewer == None)
		foreach AllActors(class'PlayerPawn', Viewer)
			break;
	if (Viewer == None)
		return;
	if (SessionTicks == 1)
		InitView();
	if (SessionTicks == 2)
		Pose(0);
	if (SessionTicks == 5)
		Pose(1);
	if (SessionTicks == 8)
		Pose(2);
	if (SessionTicks == 11)
	{
		Pose(3);
		Panels(4, 45, 200);
	}
	if (SessionTicks == 14)
		Panels(2, 90, 200);
	if (SessionTicks == 17)
		Panels(1, 1200, 100);
	if (SessionTicks == 4 || SessionTicks == 7 || SessionTicks == 10 || SessionTicks == 13
		|| SessionTicks == 16 || SessionTicks == 19)
	{
		Log("WOTMOD-M3: shot=" $ SessionTicks);
		Viewer.ConsoleCommand("shot");
	}
}

function Panels(int Count, float Size, float Distance)
{
	local Texture T;
	local int i, x, y;
	local rotator R;
	local vector Right, Eye, P;
	for (i = 0; i < 16; i++)
		if (Boards[i] != None)
			Boards[i].Destroy();
	R = Facing;
	R.Pitch = 0;
	R.Yaw += 16384;
	Right = vector(R);
	Eye = Viewer.Location + vect(0,0,1) * Viewer.EyeHeight;
	T = Texture(DynamicLoadObject("MordethT.SurfaceFloor.StonStre4801c1", class'Texture'));
	for (y = 0; y < Count; y++)
		for (x = 0; x < Count; x++)
		{
			i = y * Count + x;
			P = Eye + vector(Facing) * Distance + Right * (x - (Count-1)*0.5) * Size;
			P.Z += ((Count-1)*0.5 - y) * Size;
			Boards[i] = Spawn(class'MaterialBoard',,, P);
			Boards[i].Texture = T;
			Boards[i].DrawScale = Size / T.USize;
		}
	Log("WOTMOD-M3: panels=" $ Count $ " texture=" $ T $ " size=" $ Size $ " distance=" $ Distance);
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	SecFrames++;
	SecTime += DeltaTime;
	if (SecTime >= 1)
	{
		Log("WOTMOD-M3: perf tick=" $ SessionTicks $ " frames=" $ SecFrames $ " ms=" $ (1000*SecTime/SecFrames));
		SecTime = 0;
		SecFrames = 0;
	}
}
