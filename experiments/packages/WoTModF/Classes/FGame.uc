// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment F).
// Renderer benchmark scene: the E weave duel (target, casts, impacts) plus per-second frame
// statistics and screenshots of the scene/HUD, the projectile in flight and the impact.
class FGame extends EGame;

var int SecFrames, SecOver33, SecOver50, TotalFrames;
var float SecTime, SecMaxDelta, TotalTime;
var bool bFixedView;		// URL ?FixedView=1: same camera every run (first PlayerStart in the list)

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	bFixedView = GetIntOption(Options, "FixedView", 0) > 0;
}

function PlaceAtFixedView()
{
	local NavigationPoint N;

	for (N = Level.NavigationPointList; N != None; N = N.nextNavigationPoint)
		if (PlayerStart(N) != None)
		{
			Caster.SetLocation(N.Location);
			Caster.SetRotation(N.Rotation);
			Caster.ViewRotation = N.Rotation;
			Log("WOTMOD-F: fixed view at " $ N);
			return;
		}
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	SecFrames++;
	SecTime += DeltaTime;
	TotalFrames++;
	TotalTime += DeltaTime;
	if (DeltaTime > SecMaxDelta)
		SecMaxDelta = DeltaTime;
	if (DeltaTime > 0.0333)
		SecOver33++;
	if (DeltaTime > 0.05)
		SecOver50++;
	if (SecTime >= 1.0)
	{
		Log("WOTMOD-F: perf t=" $ SessionTicks $ " wall=" $ WallClock() $ " frames=" $ SecFrames $ " avgms=" $ int(1000 * SecTime / SecFrames)
			$ " maxms=" $ int(1000 * SecMaxDelta) $ " over33=" $ SecOver33 $ " over50=" $ SecOver50);
		SecFrames = 0;
		SecTime = 0;
		SecMaxDelta = 0;
		SecOver33 = 0;
		SecOver50 = 0;
	}
}

// Real (wall-clock) time from LevelInfo, to detect game clock drift on modern CPUs.
function string WallClock()
{
	return Level.Minute $ ":" $ Level.Second $ "." $ Level.Millisecond;
}

function Timer()
{
	Super.Timer();
	if (Caster == None)
		return;
	if (SessionTicks == 1 && bFixedView)
		PlaceAtFixedView();
	if (SessionTicks == 2)
		Log("WOTMOD-F: clock TimeDilation=" $ Level.TimeDilation $ " GameSpeed=" $ GameSpeed);
	if (SessionTicks == 3 || SessionTicks == CastAt + 3)
	{
		Log("WOTMOD-F: screenshot stage t=" $ SessionTicks);
		Caster.ConsoleCommand("shot");
	}
	if (ExitAfter > 0 && SessionTicks == ExitAfter - 1)
		Log("WOTMOD-F: total frames=" $ TotalFrames $ " seconds=" $ int(TotalTime) $ " avgfps=" $ int(TotalFrames / TotalTime));
}
