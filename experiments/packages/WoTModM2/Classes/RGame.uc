// Original work for the WheelOfTimeMod project (Milestone 2, Track A: renderer correctness).
// Renderer comparison scene for Arena_05: the F weave duel (fixed first view, target, casts,
// impact) followed by a fixed tour of viewpoints chosen deterministically from the map's own
// actors (designer Camera actors, the particle sprayer, Mashadar path nodes, a corona lamp, a
// statue, the sky) so every renderer is photographed from the same cameras. Each viewpoint is
// set on an even tick and photographed on the next tick.
// URL: ?FixedView=1 ?TourAt=N (first tour tick, default 14)
class RGame extends FGame;

var Actor Views[16];
var string ViewNames[16];
var vector ViewFrom[16];
var int NumViews, TourAt;

event InitGame(string Options, out string Error)
{
	Super.InitGame(Options, Error);
	TourAt = GetIntOption(Options, "TourAt", 14);
}

// A camera position 250-900 units from Target with a clear line, preferring path nodes.
function bool FindVantage(Actor Target, out vector From)
{
	local NavigationPoint N;
	local float D, Best;
	local vector Eye, HitLoc, HitNorm;

	Best = 1000000;
	for (N = Level.NavigationPointList; N != None; N = N.nextNavigationPoint)
	{
		Eye = N.Location + vect(0,0,40);
		D = VSize(Target.Location - Eye);
		if (D >= 250 && D <= 900 && Abs(D - 450) < Best
			&& Trace(HitLoc, HitNorm, Target.Location, Eye, false) == None)
		{
			Best = Abs(D - 450);
			From = Eye;
		}
	}
	return Best < 1000000;
}

function AddView(Actor A, string Label, bool bFromActor)
{
	local vector From;

	if (A == None || NumViews >= 16)
		return;
	if (bFromActor)
		From = A.Location;
	else if (!FindVantage(A, From))
	{
		Log("WOTMOD-R: no vantage for " $ Label $ " " $ A);
		return;
	}
	Views[NumViews] = A;
	ViewNames[NumViews] = Label;
	ViewFrom[NumViews] = From;
	NumViews++;
}

function BuildTour()
{
	local Actor A;
	local int Cams, Mash, Lamps;
	local bool bSprayer, bStatue;

	foreach AllActors(class'Actor', A)
	{
		if (A.IsA('Camera') && Cams < 4)
		{
			AddView(A, "camera" $ Cams, true);
			Cams++;
		}
		else if (A.IsA('ParticleSprayer') && !bSprayer)
		{
			AddView(A, "sprayer", false);
			bSprayer = true;
		}
		else if (A.IsA('MashadarPathNode') && Mash < 2)
		{
			AddView(A, "mashadar" $ Mash, false);
			Mash++;
		}
		else if (A.IsA('BoxyLamp') && Lamps < 1)
		{
			AddView(A, "lamp", false);
			Lamps++;
		}
		else if (A.IsA('MordethStatue') && !bStatue)
		{
			AddView(A, "statue", false);
			bStatue = true;
		}
	}
	Log("WOTMOD-R: tour of " $ NumViews $ " views");
}

function ShowView(int i)
{
	local rotator R;

	Caster.SetPhysics(PHYS_Flying);
	Caster.Velocity = vect(0,0,0);
	Caster.Acceleration = vect(0,0,0);
	Caster.SetLocation(ViewFrom[i]);
	if (ViewFrom[i] == Views[i].Location)
		R = Views[i].Rotation;	// designer camera: its own direction
	else
		R = rotator(Views[i].Location - ViewFrom[i]);
	Caster.SetRotation(R);
	Caster.ViewRotation = R;
	Caster.Health = Max(Caster.Health, 100);
	Log("WOTMOD-R: view " $ i $ " " $ ViewNames[i] $ " target=" $ Views[i] $ " from=" $ ViewFrom[i] $ " rot=" $ R);
}

function Timer()
{
	local int k;
	local rotator Sky;

	Super.Timer();
	if (Caster == None)
		return;
	if (SessionTicks == TourAt - 1)
		BuildTour();
	k = (SessionTicks - TourAt) / 2;
	if (SessionTicks >= TourAt && k < NumViews)
	{
		if ((SessionTicks - TourAt) % 2 == 0)
			ShowView(k);
		else
		{
			Log("WOTMOD-R: screenshot view " $ k $ " " $ ViewNames[k]);
			Caster.ConsoleCommand("shot");
		}
	}
	// Last view: straight up at the sky from the first view position.
	if (SessionTicks == TourAt + 2 * NumViews)
	{
		Sky = Caster.ViewRotation;
		Sky.Pitch = 14000;
		Caster.ViewRotation = Sky;
		Log("WOTMOD-R: view sky");
	}
	if (SessionTicks == TourAt + 2 * NumViews + 1)
	{
		Log("WOTMOD-R: screenshot view sky");
		Caster.ConsoleCommand("shot");
	}
}
