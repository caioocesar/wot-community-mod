// Original work for the WheelOfTimeMod project (Milestone 4.7).
// In-game test scripts of M4.7 (CoopTest=m47...), run by the local channeler's ChannelerInfo once per session second.
// Screenshots are logged with a tag ("m461 shot <tag>", the same parser as M4.6.1).
class CoopTest47 extends Object;

// The courtyard from three fixed cameras, each as the 1999 look (F7), the M4.6 look (remastered, no dressing) and M4.7
// (remastered + dressing). Same poses, same session: the same pixels are the same surfaces.
static function Env(ChannelerInfo C, PlayerPawn P, int S)
{
	local int K, Cam;

	if (S < 3 || S > 3 + 3 * 7)
		return;
	K = (S - 3) % 7;
	Cam = (S - 3) / 7;
	if (Cam > 2)
		return;
	if (K == 0)
		EnvPose(P, Cam);
	if (K == 0 && Cam == 2 && CoopHUD(P.myHUD) != None && CoopHUD(P.myHUD).Environment != None)
		StatuePose(P, CoopHUD(P.myHUD).Environment.StatuePos);
	if (K == 1)
		Look(P, 0);
	if (K == 2)
		class'CoopTest461'.static.Shot(C, P, "env" $ Cam $ "-m47");
	if (K == 3)
		Look(P, 1);
	if (K == 4)
		class'CoopTest461'.static.Shot(C, P, "env" $ Cam $ "-m46");
	if (K == 5)
		Look(P, 2);
	if (K == 6)
	{
		class'CoopTest461'.static.Shot(C, P, "env" $ Cam $ "-1999");
		Look(P, 0);
	}
}

// M4.9 preparation (CoopTest=m49world): the world as the player sees it from the courtyard's centre - the sky overhead, the
// horizon and mountains in four directions, the floor close - each as the current look and the original (F7) for the audit
static function World(ChannelerInfo C, PlayerPawn P, int S)
{
	local int K, Cam;
	local string N;

	if (S < 3)
		return;
	K = (S - 3) % 5;
	Cam = (S - 3) / 5;
	if (Cam > 12)
	{
		Open(C, P, Cam - 13, K);
		return;
	}
	if (Cam > 6)
	{
		Far(C, P, Cam - 7, K);
		return;
	}
	switch (Cam)
	{
		case 0: N = "sky-north"; break;
		case 1: N = "sky-south"; break;
		case 2: N = "horizon-east"; break;
		case 3: N = "horizon-north"; break;
		case 4: N = "horizon-west"; break;
		case 5: N = "horizon-south"; break;
		case 6: N = "floor"; break;
	}
	if (K == 0)
	{
		switch (Cam)
		{
			case 0: class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 9000); break;
			case 1: class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 49152, 9000); break;
			case 2: class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 0, 2600); break;
			case 3: class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 2600); break;
			case 4: class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 32768, 2600); break;
			case 5: class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 49152, 2600); break;
			case 6: class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 58500); break;
		}
		Look(P, 0);
	}
	if (K == 1)
		class'CoopTest461'.static.Shot(C, P, "world-" $ N $ "-now");
	if (K == 2)
		Look(P, 2);
	if (K == 3)
		class'CoopTest461'.static.Shot(C, P, "world-" $ N $ "-1999");
	if (K == 4)
		Look(P, 0);
}

// the courtyard shows almost no sky: six more views from the path nodes farthest apart in the level (farthest-point
// sampling from the courtyard), each looking up and outwards - where the sky and the mountains are actually seen
static function Far(ChannelerInfo C, PlayerPawn P, int i, int K)
{
	local NavigationPoint N, Pick[6];
	local vector Pts[7];
	local int Cnt, j, m;
	local float D, Best, Near;
	local rotator R;

	if (i > 5)
		return;
	Pts[0] = vect(-8400, 6300, -1150);
	Cnt = 1;
	for (j = 0; j < 6; j++)
	{
		Best = -1;
		for (N = P.Level.NavigationPointList; N != None; N = N.nextNavigationPoint)
		{
			if (N.IsA('MashadarPathNode'))
				continue;
			Near = 999999;
			for (m = 0; m < Cnt; m++)
				Near = FMin(Near, VSize(N.Location - Pts[m]));
			if (Near > Best)
			{
				Best = Near;
				Pick[j] = N;
			}
		}
		if (Pick[j] == None)
			return;
		Pts[Cnt++] = Pick[j].Location;
	}
	if (K == 0)
	{
		R = rotator(Pick[i].Location - vect(-8400, 6300, -1150));
		class'CoopTest461'.static.Pose(P, Pick[i].Location + vect(0,0,40), R.Yaw, 4200);
		Look(P, 0);
		Log("WOTMOD-COOP: m49 far view " $ i $ " at " $ Pick[i].Location $ " (" $ Pick[i].Name $ ")");
	}
	if (K == 1)
		class'CoopTest461'.static.Shot(C, P, "world-far" $ i $ "-now");
	if (K == 2)
		Look(P, 2);
	if (K == 3)
		class'CoopTest461'.static.Shot(C, P, "world-far" $ i $ "-1999");
	if (K == 4)
		Look(P, 0);
}

// the open area where the sky and the mountains are seen (found by Far: near -10300, 4512, looking away from the courtyard):
// four views swept across the open side a little above the horizon, then up into the sky
static function Open(ChannelerInfo C, PlayerPawn P, int i, int K)
{
	local string N;

	if (i > 4)
		return;
	N = "open-" $ i;
	if (i == 4)
		N = "open-up";
	if (K == 0)
	{
		if (i < 4)
			class'CoopTest461'.static.Pose(P, vect(-10300, 4512, -1047), (40650 + (i - 1) * 9000) & 65535, 2600);
		else
			class'CoopTest461'.static.Pose(P, vect(-10300, 4512, -1047), 40650, 9000);
		Look(P, 0);
	}
	if (K == 1)
		class'CoopTest461'.static.Shot(C, P, "world-" $ N $ "-now");
	if (K == 2)
		Look(P, 2);
	if (K == 3)
		class'CoopTest461'.static.Shot(C, P, "world-" $ N $ "-1999");
	if (K == 4)
		Look(P, 0);
}

// 0 M4.7 (remaster + dressing), 1 M4.6 (remaster, dressing off), 2 the original look
static function Look(PlayerPawn P, int Which)
{
	local CoopHUD H;

	H = CoopHUD(P.myHUD);
	if (H == None)
		return;
	if (H.Environment == None)
		H.Environment = class'CoopEnvironment'.static.Ensure(H);
	if ((Which == 2) != (H.LookMode == 1))
		P.ConsoleCommand("ToggleLook");
	if (H.Environment != None && H.Environment.bOff != (Which == 1))
		P.ConsoleCommand("ToggleEnvironment");
	H.LookLabelT = 0;		// no label in the comparison shots
}

// camera 2 looks at Mordeth's statue from the courtyard's centre
static function StatuePose(PlayerPawn P, vector S)
{
	local vector From;
	local rotator R;

	if (VSize(S) < 1)
		return;
	From = vect(-8400, 6300, -1150);
	R = rotator(S - From);
	class'CoopTest461'.static.Pose(P, From, R.Yaw, 64900);
}

static function EnvPose(PlayerPawn P, int Cam)
{
	switch (Cam)
	{
		case 0: class'CoopTest461'.static.Pose(P, vect(-8400, 6050, -1150), 16384, 64900); break;		// into the courtyard
		case 1: class'CoopTest461'.static.Pose(P, vect(-8400, 6700, -1150), 49152, 64900); break;		// back towards the passage
		case 2: class'CoopTest461'.static.Pose(P, vect(-8150, 6350, -1150), 32768, 64700); break;		// across it
	}
}

// Glow and distortion in real play (courtyard, the first wave coming): each weave twice - with the M4.7 local glow and
// distortion, then (the next cast) with both off (WOTSTRANDS GLOW 0 / DISTORT 0) - first person, then third person.
static function Fx(ChannelerInfo C, PlayerPawn P, int S)
{
	local int K, Base;
	local string V, M;

	if (S == 1)
	{
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
		if (class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
	}
	if (S == 2)
		P.ConsoleCommand("embrace");
	if (S < 4 || S >= 4 + 4 * 8)
	{
		if (S == 4 + 4 * 8)
		{
			P.ConsoleCommand("WOTSTRANDS GLOW 1");
			P.ConsoleCommand("WOTSTRANDS DISTORT 1");
			P.ConsoleCommand("behindview 0");
		}
		return;
	}
	Base = (S - 4) / 8;		// 8 s per round: the Fire Stream's cooldown is 7 s
	K = (S - 4) % 8;
	V = "fp";
	if (Base >= 2)
		V = "tp";
	M = "on";
	if (Base % 2 == 1)
		M = "off";
	if (K == 0)
	{
		P.ConsoleCommand("WOTSTRANDS GLOW " $ int(M == "on"));
		P.ConsoleCommand("WOTSTRANDS DISTORT " $ int(M == "on"));
		if (V == "tp")
			P.ConsoleCommand("behindview 1");
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
	}
	if (K == 1)
		class'CoopTest461'.static.Cast(C, P, "weave fire", V $ "-fire-" $ M, 0.5, 1.0, 0, true);
	if (K == 4)
		class'CoopTest461'.static.Cast(C, P, "weave lance", V $ "-lance-" $ M, 0.12, 0.3, 0, true);
	if (K == 6)
		class'CoopTest461'.static.Cast(C, P, "weave shockwave", V $ "-shock-" $ M, 0.15, 0.35, 0, false);
}

// A fixed rig for the M4.7 renderer features: a held lattice (looping strand), a luminous globe and a heat patch 140
// units ahead of the camera in the dark passage; shots with everything on, glow off, distortion off, both off.
static function Glow(ChannelerInfo C, PlayerPawn P, int S)
{
	local vector X, Y, Z, At;
	local CoopStrandFx F;
	local CoopGlobe G;
	local CoopDistort D;
	local rotator R;

	if (S == 1)
		class'CoopTest461'.static.Pose(P, vect(-8420, 5700, -1100), 49152, 0);
	if (S == 2)
	{
		GetAxes(P.ViewRotation, X, Y, Z);
		At = P.Location + vect(0,0,1) * P.EyeHeight + X * 150;
		R = P.ViewRotation;
		F = class'CoopStrandFx'.static.Make(P, 8, At - Y * 45, R, 0.6, class'CoopStrandFx'.static.ThreadTint(2, 1, 1.25, 0.45), 1.0, 0);
		G = class'CoopGlobe'.static.Make(P, At + Y * 10 + Z * 18);
		if (G != None)
		{
			G.GlobeRadius = 6.5;
			G.GlobeColor = vect(0.92, 0.96, 1.0);
			G.GlobeHaloColor = vect(0.88, 0.93, 1.0);
			G.GlobeOpacity = 0.96;
			G.GlobeHalo = 0.55;
			G.GlobeHaloSize = 3.2;
			G.GlobeIntensity = 0.95;
		}
		D = class'CoopDistort'.static.Make(P, At + Y * 55 - Z * 10, 2, 45, 45, 6.0, 0);
		Log("WOTMOD-COOP: m47 glow rig strand=" $ (F != None) $ " globe=" $ (G != None) $ " distort=" $ (D != None));
	}
	if (S == 4)
		class'CoopTest461'.static.Shot(C, P, "rig-on");
	if (S == 5)
		P.ConsoleCommand("WOTSTRANDS GLOW 0");
	if (S == 6)
		class'CoopTest461'.static.Shot(C, P, "rig-noglow");
	if (S == 7)
	{
		P.ConsoleCommand("WOTSTRANDS GLOW 1");
		P.ConsoleCommand("WOTSTRANDS DISTORT 0");
	}
	if (S == 8)
		class'CoopTest461'.static.Shot(C, P, "rig-nodistort");
	if (S == 9)
		P.ConsoleCommand("WOTSTRANDS GLOW 0");
	if (S == 10)
		class'CoopTest461'.static.Shot(C, P, "rig-off");
	if (S == 11)
	{
		P.ConsoleCommand("WOTSTRANDS GLOW 1");
		P.ConsoleCommand("WOTSTRANDS DISTORT 1");
	}
}
