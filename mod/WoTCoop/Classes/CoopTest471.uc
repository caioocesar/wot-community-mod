// Original work for the WheelOfTimeMod project (Milestone 4.7.1).
// In-game test scripts of M4.7.1 (CoopTest=m471...), run by the local channeler's ChannelerInfo once per session second.
// Screenshots are logged with a tag ("m461 shot <tag>" / "m461 cast <tag> shots a b c", the M4.6.1 parser).
class CoopTest471 extends Object;

// Log a cast-like line for up to three delayed screenshots of something already happening (a release, a toggle).
static function Later(ChannelerInfo C, string Tag, float A, float B, float D)
{
	if (A > 0)
		C.ShotAt[0] = C.Level.TimeSeconds + A;
	if (B > 0)
		C.ShotAt[1] = C.Level.TimeSeconds + B;
	if (D > 0)
		C.ShotAt[2] = C.Level.TimeSeconds + D;
	Log("WOTMOD-COOP: m461 cast " $ Tag $ " shots " $ A $ " " $ B $ " " $ D $ " look=" $ C.OrbLook());
}

// Diagnostic (M4.7.1 review: large magenta stars when Shadowspawn strike the player): the classes of the effects near the
// player that are not the co-op mod's own, counted, once per call.
static function NearFx(PlayerPawn P, string Tag)
{
	local Actor A;
	local string L;
	local int N;

	foreach P.RadiusActors(class'Actor', A, 600)
		if ((A.IsA('Effects') || A.IsA('ParticleSystem') || A.Style == STY_Translucent) && InStr(string(A.Class), "WoTCoop.") != 0 && N < 24)
		{
			L = L $ " " $ A.Class $ "(" $ int(VSize(A.Location - P.Location)) $ ")";
			N++;
		}
	Log("WOTMOD-COOP: m471 nearfx " $ Tag $ ":" $ L);
}

// Real combat in the courtyard (the first wave coming), first person then third person, 24 s per view: the Fire Stream
// (ignition, sustained, released), a Fireball (formation, flight, burst), the Lance and the Shockwave (knockback), the
// Shield, the Bind, the Ward; then the Lance with the M4.7 gesture threads (F4) and the stream without the flame volumes
// (WOTFLAMES 0) as A/B.
static function Fx(ChannelerInfo C, PlayerPawn P, int S)
{
	local int K, Base;
	local string V;

	if (S == 1)
	{
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
		if (class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
		if (class'CoopHUD'.default.bClassicStrands)
			P.ConsoleCommand("ToggleStrands");
		P.ConsoleCommand("WOTFLAMES 2");
		P.ConsoleCommand("WOTSTRANDS FILAMENTS 1");
	}
	if (S == 2)
	{
		P.ConsoleCommand("embrace");
		Later(C, "embrace", 0.3, 0.6, 0);
	}
	if (S < 4 || S >= 4 + 2 * 24)
	{
		if (S == 4 + 2 * 24)
			P.ConsoleCommand("behindview 0");
		return;
	}
	Base = (S - 4) / 24;
	K = (S - 4) % 24;
	NearFx(P, "s" $ S);
	V = "fp";
	if (Base >= 1)
		V = "tp";
	if (K == 0)
	{
		if (V == "tp")
			P.ConsoleCommand("behindview 1");
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
	}
	if (K == 1)
		class'CoopTest461'.static.Cast(C, P, "weave stream", V $ "-stream", 0.14, 0.6, 1.5, true);
	if (K == 3)
	{
		C.ServerFireRelease();
		Later(C, V $ "-stream-end", 0.12, 0.35, 0);
	}
	if (K == 5)
		class'CoopTest461'.static.Cast(C, P, "weave fireball", V $ "-fireball", 0.06, 0.3, 0.7, true);
	if (K == 7)
		class'CoopTest461'.static.Cast(C, P, "weave lance", V $ "-lance", 0.1, 0.32, 0.6, true);
	if (K == 9)
		class'CoopTest461'.static.Cast(C, P, "weave shockwave", V $ "-shock", 0.12, 0.4, 0.8, false);
	if (K == 10)
		class'CoopTest461'.static.Cast(C, P, "weave shield", V $ "-shield", 0.3, 1.2, 0, false);
	if (K == 16)
		class'CoopTest461'.static.Cast(C, P, "weave bind", V $ "-bind", 0.3, 1.1, 0, true);
	if (K == 20)
		class'CoopTest461'.static.Cast(C, P, "weave ward", V $ "-ward", 0.35, 1.6, 0, false);
	if (K == 18)
	{
		P.ConsoleCommand("ToggleStrands");		// the M4.7 gestures, for the A/B
		class'CoopTest461'.static.Cast(C, P, "weave lance", V $ "-lance-classic", 0.1, 0.32, 0, true);
	}
	if (K == 19)
		P.ConsoleCommand("ToggleStrands");
	if (K == 12)
	{
		P.ConsoleCommand("WOTFLAMES 0");		// the stream with flipbook flames only, for the A/B (7 s cooldown)
		class'CoopTest461'.static.Cast(C, P, "weave stream", V $ "-stream-noflames", 0.6, 1.5, 0, true);
	}
	if (K == 15)
		P.ConsoleCommand("WOTFLAMES 2");
}

// A fixed rig in the dark passage. Stage 1: saidin (left) and saidar (right) side by side, the same patterns - the Source
// taken frozen mid-formation above, the Bind's held coil flowing below: colour and motion compared in one frame; a motion
// sequence (three frames a fifth of a second apart); the filaments off. Stage 2: a stream and a ball of fire - flame
// volumes high, low, off.
static function Rig(ChannelerInfo C, PlayerPawn P, int S)
{
	local vector X, Y, Z, At;
	local CoopStrandFx F;
	local CoopFlame L;
	local rotator R;
	local int i;
	local byte Src;

	GetAxes(P.ViewRotation, X, Y, Z);
	At = P.Location + vect(0,0,1) * P.EyeHeight + X * 160;
	R = P.ViewRotation;
	if (S == 1)
	{
		class'CoopTest461'.static.Pose(P, vect(-8420, 5700, -1100), 49152, 0);
		P.ConsoleCommand("WOTFLAMES 2");
		P.ConsoleCommand("WOTSTRANDS FILAMENTS 1");
	}
	if (S == 2)
	{
		for (i = 0; i < 2; i++)
		{
			Src = 1 + i;		// 1 saidin (left), 2 saidar (right)
			F = class'CoopStrandFx'.static.Make(P, class'CoopStrandFx'.static.OrganicOr(P, 0, Src, 3), At + Y * (i * 90 - 45) + Z * 24, R, 0.8,
				class'CoopStrandFx'.static.SourceTint(Src, 1.3), 1.0, 0);
			if (F != None)
			{
				F.Rate = 0.0001;		// frozen mid-formation
				F.StrandTime = 0.5;
			}
			class'CoopStrandFx'.static.Make(P, class'CoopStrandFx'.static.OrganicOr(P, 8, Src, 11), At + Y * (i * 90 - 45) - Z * 34, R, 0.55,
				class'CoopStrandFx'.static.SourceTint(Src, 1.3), 1.0, 0);
		}
		Log("WOTMOD-COOP: m471 rig strands=" $ P.ConsoleCommand("WOTSTRANDS") $ " flames=" $ P.ConsoleCommand("WOTFLAMES"));
	}
	if (S == 4)
		class'CoopTest461'.static.Shot(C, P, "rig-sources");
	if (S == 5)
		Later(C, "rig-motion", 0.05, 0.25, 0.45);
	if (S == 6)
		P.ConsoleCommand("WOTSTRANDS FILAMENTS 0");
	if (S == 7)
		class'CoopTest461'.static.Shot(C, P, "rig-nofil");
	if (S == 8)
	{
		P.ConsoleCommand("WOTSTRANDS FILAMENTS 1");
		foreach P.AllActors(class'CoopStrandFx', F)
			F.Destroy();
		L = class'CoopFlame'.static.Make(P, 1, At - Y * 40 - Z * 30, X * 0.3 + Y * 0.95, 150, 5, 40, 1.0, 1.15, 0);
		L = class'CoopFlame'.static.Make(P, 2, At + Y * 70 + Z * 30, vect(0,0,1), 0, 16, 16, 1.15, 1.6, 0);
	}
	if (S == 10)
		class'CoopTest461'.static.Shot(C, P, "rig-flames2");
	if (S == 11)
		P.ConsoleCommand("WOTFLAMES 1");
	if (S == 12)
		class'CoopTest461'.static.Shot(C, P, "rig-flames1");
	if (S == 13)
		P.ConsoleCommand("WOTFLAMES 0");
	if (S == 14)
		class'CoopTest461'.static.Shot(C, P, "rig-flames0");
	if (S == 15)
		P.ConsoleCommand("WOTFLAMES 2");
}

// Motion evidence (owner: "I see no evidence of the animation, nor of the discontinuity between stages"): every weave cast once
// with a burst of screenshots through its whole life (formation, release, flight/pour, impact, dissipation), first person then
// third person, in the courtyard with the first wave coming. The script makes strips and animated images of each burst.
static function Seq(ChannelerInfo C, PlayerPawn P, int S)
{
	local int K, Base;
	local string V;

	if (S == 1)
	{
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
		if (class'CoopHUD'.default.bClassicVfx)
			P.ConsoleCommand("ToggleVfx");
		if (class'CoopHUD'.default.bClassicStrands)
			P.ConsoleCommand("ToggleStrands");
		P.ConsoleCommand("WOTFLAMES 2");
	}
	if (S == 2)
	{
		P.ConsoleCommand("embrace");
		C.Burst("seq-fp-embrace", 10, 0.09, 0.0);
	}
	if (S < 4 || S >= 4 + 2 * 40)
	{
		if (S == 4 + 2 * 40)
			P.ConsoleCommand("behindview 0");
		return;
	}
	Base = (S - 4) / 40;
	K = (S - 4) % 40;
	V = "fp";
	if (Base >= 1)
		V = "tp";
	if (K == 0)
	{
		if (V == "tp")
			P.ConsoleCommand("behindview 1");
		class'CoopTest461'.static.Pose(P, vect(-8400, 6300, -1150), 16384, 64500);
	}
	if (K == 1)
		SeqCast(C, P, "weave lance", "seq-" $ V $ "-lance", 12, 0.07);
	if (K == 4)
		SeqCast(C, P, "weave fireball", "seq-" $ V $ "-fireball", 14, 0.08);
	if (K == 8)
		SeqCast(C, P, "weave stream", "seq-" $ V $ "-stream", 16, 0.14);
	if (K == 10)
		C.ServerFireRelease();		// mid-burst: the stream released (cools and collapses)
	if (K == 14)
		SeqCast(C, P, "weave shockwave", "seq-" $ V $ "-shock", 12, 0.07);
	if (K == 19)
		SeqCast(C, P, "weave shield", "seq-" $ V $ "-shield", 12, 0.09);
	if (K == 25)
		SeqCast(C, P, "weave bind", "seq-" $ V $ "-bind", 12, 0.1);
	if (K == 31)
		SeqCast(C, P, "weave ward", "seq-" $ V $ "-ward", 12, 0.1);
}

static function SeqCast(ChannelerInfo C, PlayerPawn P, string Cmd, string Tag, int N, float Every)
{
	C.AimAtNearest(P, 2600);
	if (C.Role == ROLE_Authority)
		C.Power = C.Capacity;
	P.ConsoleCommand(Cmd);
	C.Burst(Tag, N, Every, 0.0);
	Log("WOTMOD-COOP: m471 seq " $ Tag $ " frames " $ N $ " every " $ Every);
}

