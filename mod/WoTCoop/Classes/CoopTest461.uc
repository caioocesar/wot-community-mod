// Original work for the WheelOfTimeMod project (Milestone 4.6.1).
// In-game test scripts of M4.6.1 (CoopTest=m461...), run by the local channeler's ChannelerInfo once per session
// second like the earlier plans. Screenshots are logged with a tag ("m461 shot <tag>") so the scripts in
// experiments/M4.6.1/ can pair them; every pose is fixed, so the same pixels are the same surfaces.
class CoopTest461 extends Object;

static function Pose(PlayerPawn P, vector Loc, int Yaw, int Pitch)
{
	local rotator R;

	P.SetLocation(Loc);
	R.Yaw = Yaw;
	R.Pitch = Pitch;
	P.SetRotation(R);
	P.ViewRotation = R;
	P.Velocity = vect(0,0,0);
}

static function Shot(ChannelerInfo C, PlayerPawn P, string Tag)
{
	Log("WOTMOD-COOP: m461 shot " $ Tag $ " globes=" $ P.ConsoleCommand("WOTGLOBES") $ " behind=" $ P.bBehindView);
	C.TestShot(P);
}

// The Light Orb on three backgrounds - the dark carved passage (a dark wall), the courtyard (moderate moonlight) and
// the start area's pale stone - in first and third person, each as the opaque M4.6.1 globe and, on the same orb a
// second later, as the M4.6 sprite globe (WOTGLOBES 0); its formation and its dismissal. Ends with globes on.
static function Orb(ChannelerInfo C, PlayerPawn P, int S)
{
	if (S == 1)
	{
		Pose(P, vect(-8420, 5700, -1100), 49152, 64000);
		P.ConsoleCommand("WOTGLOBES 1");
		if (class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
	}
	if (S == 2)
		P.ConsoleCommand("embrace");
	if (S == 3)
		OrbCast(C, P, "orb-form", 0.2, 0.5);		// forming: the threads close on it
	if (S >= 5 && S <= 16)
		OrbBlock(C, P, S - 5, "dark");
	if (S == 17)
		Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
	if (S >= 17 && S <= 28)
		OrbBlock(C, P, S - 17, "court");
	if (S == 29)
	{
		Pose(P, vect(-9000, 3800, -1050), 49152, 63500);
		OrbCast(C, P, "orb-end", 0.3, 0.7);		// recast = dismissed: contracts and fades (the cooldown has passed)
	}
	if (S == 31)
		OrbCast(C, P, "orb-form2", 0.0, 0.0);
	if (S >= 33 && S <= 44)
		OrbBlock(C, P, S - 33, "pale");
	if (S == 45)
		P.ConsoleCommand("WOTGLOBES 1");
}

static function OrbCast(ChannelerInfo C, PlayerPawn P, string Tag, float A, float B)
{
	P.ConsoleCommand("weave light");
	if (A > 0)
		C.ShotAt[0] = C.Level.TimeSeconds + A;
	if (B > 0)
		C.ShotAt[1] = C.Level.TimeSeconds + B;
	Log("WOTMOD-COOP: m461 cast " $ Tag $ " shots " $ A $ " " $ B);
}

static function OrbBlock(ChannelerInfo C, PlayerPawn P, int K, string Bg)
{
	if (K == 3)
		Shot(C, P, Bg $ "-fp-solid");
	if (K == 4)
		P.ConsoleCommand("WOTGLOBES 0");
	if (K == 6)
		Shot(C, P, Bg $ "-fp-sprite");
	if (K == 7)
	{
		P.ConsoleCommand("WOTGLOBES 1");
		P.ConsoleCommand("behindview 1");
	}
	if (K == 8)
		Shot(C, P, Bg $ "-tp-solid");
	if (K == 9)
		P.ConsoleCommand("WOTGLOBES 0");
	if (K == 11)
	{
		Shot(C, P, Bg $ "-tp-sprite");
		P.ConsoleCommand("WOTGLOBES 1");
		P.ConsoleCommand("behindview 0");
	}
}

// Every weave in real play (courtyard, the first wave coming): first person, then the same weaves in third person
// (behind view), three screenshots at the gesture's phases (converge, interlace, release) or at the sustained weave.
// Test only: the Power is refilled before each cast (a listen session: this client is the server), so every weave
// can be shown in one session; nothing else of the rules changes.
static function Weaves(ChannelerInfo C, PlayerPawn P, int S)
{
	if (S == 1)
	{
		Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
		if (class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
	}
	if (S == 2)
		Cast(C, P, "embrace", "embrace", 0.2, 0.45, 0, false);
	if (S == 4)
		Cast(C, P, "weave lance", "lance", 0.14, 0.27, 0.42, true);
	if (S == 7)
		Cast(C, P, "weave shield", "shield", 0.2, 0.42, 0.62, false);
	if (S == 10)
		Cast(C, P, "weave shockwave", "shockwave", 0.18, 0.33, 0.5, false);
	if (S == 13)
		Cast(C, P, "weave bind", "bind", 0.18, 0.36, 0.8, true);
	if (S == 16)
		Cast(C, P, "weave fire", "fire", 0.18, 0.36, 1.2, true);
	if (S == 21)
		Cast(C, P, "weave ward", "ward", 0.22, 0.5, 1.0, false);
	if (S == 25)
	{
		P.ConsoleCommand("behindview 1");
		Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
	}
	if (S == 26)
		Cast(C, P, "weave lance", "tp-lance", 0.14, 0.27, 0.42, true);
	if (S == 29)
		Cast(C, P, "weave shockwave", "tp-shockwave", 0.18, 0.33, 0.5, false);
	if (S == 32)
		Cast(C, P, "weave bind", "tp-bind", 0.18, 0.36, 0.8, true);
	if (S == 35)
		Cast(C, P, "weave fire", "tp-fire", 0.18, 0.36, 1.2, true);
	if (S == 38)
		Cast(C, P, "weave shield", "tp-shield", 0.2, 0.42, 0.62, false);
	if (S == 41)
		P.ConsoleCommand("behindview 0");
	if (S == 31 || S == 22)
		Around(P, 140);
}

// Diagnostics: what is drawn around the player (class, draw type, style, textures) - identifiers only.
static function Around(PlayerPawn P, float R)
{
	local Actor A;

	foreach P.RadiusActors(class'Actor', A, R)
		if (A.DrawType != DT_None && !A.bHidden)
			Log("WOTMOD-COOP: m461 around " $ A.Class $ " draw=" $ A.DrawType $ " style=" $ A.Style $ " tex=" $ A.Texture $ " skin=" $ A.Skin
				$ " mesh=" $ A.Mesh $ " scale=" $ A.DrawScale $ " unlit=" $ A.bUnlit $ " owner=" $ A.Owner $ " dz=" $ int(A.Location.Z - P.Location.Z));
}

static function Cast(ChannelerInfo C, PlayerPawn P, string Cmd, string Tag, float A, float B, float D, bool bAim)
{
	if (bAim)
		C.AimAtNearest(P, 2600);
	if (C.Role == ROLE_Authority)
		C.Power = C.Capacity;
	P.ConsoleCommand(Cmd);
	if (A > 0)
		C.ShotAt[0] = C.Level.TimeSeconds + A;
	if (B > 0)
		C.ShotAt[1] = C.Level.TimeSeconds + B;
	if (D > 0)
		C.ShotAt[2] = C.Level.TimeSeconds + D;
	Log("WOTMOD-COOP: m461 cast " $ Tag $ " shots " $ A $ " " $ B $ " " $ D $ " look=" $ C.OrbLook() $ " behind=" $ P.bBehindView);
}

// Diagnostic: the Myrddraal's blood particle systems at a fixed spot ahead; the remastered look and, 0.3 s later, the
// original look (F7) at two moments.
static function Myrd(ChannelerInfo C, PlayerPawn P, int S)
{
	local class<Actor> K;
	local vector X, Y, Z, At;

	if (S == 1)
		Pose(P, vect(-8400, 6300, -1150), 16384, 62000);
	GetAxes(P.ViewRotation, X, Y, Z);
	At = P.Location + Normal(X * vect(1,1,0)) * 160;
	if (S == 3)
	{
		K = class<Actor>(DynamicLoadObject("ParticleSystems.MyrdSprayerA", class'Class'));
		if (K != None)
			P.Spawn(K,,, At + Y * 40);
		K = class<Actor>(DynamicLoadObject("ParticleSystems.MyrdSprayerB", class'Class'));
		if (K != None)
			P.Spawn(K,,, At - Y * 40);
		Log("WOTMOD-COOP: m461 myrd spawned " $ K);
	}
	// every second a shot; features off one by one (AO at 6, spell lights at 9, moon at 12), on again at 15
	if (S >= 4 && S <= 18)
		Shot(C, P, "myrd-" $ S);
	if (S == 6)
		P.ConsoleCommand("WOTLOOK AO 0");
	if (S == 9)
		P.ConsoleCommand("WOTLOOK SPELL 0");
	if (S == 12)
		P.ConsoleCommand("WOTLOOK MOON 0");
	if (S == 15)
	{
		P.ConsoleCommand("WOTLOOK AO 1");
		P.ConsoleCommand("WOTLOOK SPELL 1");
		P.ConsoleCommand("WOTLOOK MOON 0.2");
	}
}

// Third-person camera (key V = ToggleCamera): open courtyard, the narrow carved passage, facing a wall (the camera
// must pull in, never into the stone), left shoulder, the longest distance, a weave cast in third person (aim marker),
// back to first person. Every shot logs the camera's distance and its offset from the eyes.
static function Camera(ChannelerInfo C, PlayerPawn P, int S)
{
	local CoopHUD H;

	H = CoopHUD(P.myHUD);
	if (S == 1)
	{
		Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
		if (class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
		Log("WOTMOD-COOP: m461 camera class=" $ P.Class $ " hud=" $ P.myHUD.Class);
	}
	if (S == 2)
		P.ConsoleCommand("ToggleCamera");
	if (S == 3)
		CamShot(C, P, H, "court");
	if (S == 4)
		P.ConsoleCommand("embrace");
	if (S == 5)
		Cast(C, P, "weave lance", "cam-lance", 0.15, 0.35, 0, false);
	if (S == 7)
		Pose(P, vect(-8420, 5700, -1100), 49152, 64000);
	if (S == 8)
		CamShot(C, P, H, "passage");
	if (S == 9 || S == 11)
		BackToWall(P, vect(-8400, 6300, -1150), 16384 + (S - 9) * 16384, 50);
	if (S == 10)
		CamShot(C, P, H, "wall-behind");
	if (S == 12)
		CamShot(C, P, H, "wall-behind2");
	if (S == 13)
	{
		Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
		class'CoopMenuControls'.default.CamShoulder = -1;
	}
	if (S == 14)
		CamShot(C, P, H, "left-shoulder");
	if (S == 15)
	{
		class'CoopMenuControls'.default.CamShoulder = 1;
		class'CoopMenuControls'.default.CamDistance = 230;
	}
	if (S == 16)
		CamShot(C, P, H, "far");
	if (S == 17)
	{
		class'CoopMenuControls'.default.CamDistance = 140;
		Pose(P, vect(-8400, 6300, -1150), 16384, 61000);
	}
	if (S == 18)
		CamShot(C, P, H, "look-down");
	if (S == 19)
		Pose(P, vect(-8400, 6300, -1150), 16384, 4000);
	if (S == 20)
		CamShot(C, P, H, "look-up");
	if (S == 21)
		P.ConsoleCommand("ToggleCamera");
	if (S == 22)
		CamShot(C, P, H, "back-fp");
}

// stands Gap units in front of the first wall behind From (looking away from it, along Yaw): the camera must pull in
static function BackToWall(PlayerPawn P, vector From, int Yaw, float Gap)
{
	local rotator R;
	local vector X, HitL, HitN;

	R.Yaw = Yaw;
	X = vector(R);
	if (P.Trace(HitL, HitN, From - X * 3000, From, false) != None)
		From = HitL + X * Gap;
	Pose(P, From, Yaw, 64500);
	Log("WOTMOD-COOP: m461 camera wall at " $ HitL $ " standing " $ From);
}

static function CamShot(ChannelerInfo C, PlayerPawn P, CoopHUD H, string Tag)
{
	local vector Eye;

	Eye = P.Location + vect(0,0,1) * P.EyeHeight;
	if (H != None)
		Log("WOTMOD-COOP: m461 camera " $ Tag $ " behind=" $ P.bBehindView $ " dist=" $ int(H.CamDistNow) $ " want=" $ int(class'CoopMenuControls'.default.CamDistance)
			$ " side=" $ class'CoopMenuControls'.default.CamShoulder $ " offset=" $ int(VSize(H.CamLoc - Eye)) $ " camz-eyez=" $ int(H.CamLoc.Z - Eye.Z));
	Shot(C, P, "cam-" $ Tag);
}
