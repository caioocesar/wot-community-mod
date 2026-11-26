// Original work for the WheelOfTimeMod project (Milestone 4.7).
// The courtyard of Aridhol (Arena_05) as one composition - an additive dressing, the level itself is never changed.
// The game's own decorations (WoTDecorations: rocks, split rock, a statue of Mordeth, skull torches) are placed by
// traces from the courtyard's centre: rubble gathers at the foot of the walls, three torches left by the defenders
// throw warm pools of light against the cold moonlight, and Mordeth's statue stands where the eye lands first, picked
// out by a faint cold light. Everything here is cosmetic and client-local: no collision, never replicated, the same
// placement on every client (no randomness: a fixed hash of the ray index). The original look (F7) and the A/B switch
// (ToggleEnvironment) hide it. docs/research/ENVIRONMENT_REMASTER_M47.md.
class CoopEnvironment extends Info;

const NRAYS = 40;
const MAXP = 96;

var Actor Props[96];
var CoopLight Lights[8];
var vector LightBase[8];
var float LightPeak[8];
var int NP, NL;
var bool bBuilt, bHiddenNow, bOff;
var float T;
var vector Anchor;
var vector StatuePos;			// tests aim a camera at it
var CoopFxMote Flames[6];		// torch flames: the AssetPipeline Fireball v005 frames (the game's lamp flame is too small)
var float FlameT[6];
var int NF;
var Texture FireCore[8];

static function CoopEnvironment Ensure(Actor Ctx)
{
	local CoopEnvironment E;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer)
		return None;
	foreach Ctx.AllActors(class'CoopEnvironment', E)
		return E;
	E = Ctx.Spawn(class'CoopEnvironment');
	if (E != None)
		E.Build();
	return E;
}

// fixed pseudo-random 0..1 of an integer (same on every client)
static function float H(int i)
{
	local float X;

	X = Abs(Sin(float(i) * 12.9898 + 78.233) * 43758.5453);
	return X - int(X);
}

function bool IsArena05()
{
	return InStr(Caps(string(Level)), "ARENA_05") >= 0 || InStr(Caps(Level.GetURLMap()), "ARENA_05") >= 0;
}

function Actor Place(string ClassName, vector At, int Yaw, float Scale)
{
	local class<Actor> K;
	local Actor A;
	local rotator R;
	local vector HitL, HitN;

	if (NP >= MAXP)
		return None;
	K = class<Actor>(DynamicLoadObject(ClassName, class'Class'));
	if (K == None)
		return None;
	// stand on the floor: the decoration's origin is its centre (CollisionHeight above the ground)
	if (Trace(HitL, HitN, At - vect(0,0,300), At + vect(0,0,40), false) != None)
		At = HitL + vect(0,0,1) * K.default.CollisionHeight * Scale;
	R.Yaw = Yaw;
	A = class'CoopProp'.static.Wear(self, K, At, R, Scale);	// the decorations are bStatic: a stand-in wears their mesh
	if (A == None)
		return None;
	Props[NP++] = A;
	return A;
}

// the game's own lamp flame (a particle system) at a torch's head
function Flame(vector At)
{
	local class<Actor> K;
	local Actor A;

	local int i;

	if (FireCore[0] == None)
		for (i = 0; i < 8; i++)
			FireCore[i] = class'CoopApFx'.static.Frame("APFire", "core", i);
	if (FireCore[7] == None || NF >= 6)
		return;
	Flames[NF] = Spawn(class'CoopFxMote', self,, At + vect(0,0,6));
	if (Flames[NF] == None)
		return;
	Flames[NF].DrawScale = 0.22;
	Flames[NF].ScaleGlow = 0.9;
	FlameT[NF] = H(NF * 41) * 2.0;
	NF++;
	K = None;
	A = None;
}

function AddLight(vector At, float R, float G, float B, float Peak, float Radius, bool bFlicker)
{
	local CoopLight L;

	if (NL >= 8)
		return;
	L = class'CoopLight'.static.Make(self, At, R, G, B, Peak, Radius, 30, 0.2, false);
	if (L == None)
		return;
	if (bFlicker)
		L.Flicker(0.12, 6.0);
	Lights[NL] = L;
	LightBase[NL] = At;
	LightPeak[NL] = Peak;
	NL++;
}

function Build()
{
	local int i, k, n, Yaw;
	local vector Dir, HitL, HitN, Wall[40], Norm[40], At, Up;
	local float Dist[40], Far, S;
	local int Hits[40], NH, FarI;
	local rotator R;

	bBuilt = true;
	if (!IsArena05())
		return;
	Anchor = vect(-8400, 6300, -1120);
	// the courtyard's walls: horizontal rays from its centre, a little above the floor
	for (i = 0; i < NRAYS; i++)
	{
		R.Yaw = i * 65536 / NRAYS;
		Dir = vector(R);
		if (Trace(HitL, HitN, Anchor + Dir * 2000, Anchor, false) != None && Abs(HitN.Z) < 0.35 && VSize(HitL - Anchor) > 180)
		{
			Wall[NH] = HitL;
			Norm[NH] = HitN;
			Dist[NH] = VSize(HitL - Anchor);
			Hits[NH] = i;
			NH++;
		}
	}
	Log("WOTMOD-COOP: environment courtyard walls=" $ NH $ " of " $ NRAYS);
	if (NH < 6)
		return;
	// Mordeth's statue: where the courtyard reaches furthest (the eye's natural end), lit coldly from the front
	Far = 0;
	FarI = 0;
	for (k = 0; k < NH; k++)
		if (Dist[k] > Far)
		{
			Far = Dist[k];
			FarI = k;
		}
	At = Wall[FarI] + Norm[FarI] * 70;
	R = rotator(Norm[FarI]);
	if (Place("WoTDecorations.MordethStatue", At, R.Yaw, 1.0) != None)
	{
		StatuePos = Props[NP - 1].Location;
		AddLight(At + Norm[FarI] * 120 + vect(0,0,140), 0.62, 0.70, 0.92, 0.8, 480, false);
	}
	// three torches left by the defenders, a third of the way round from the statue and opposite it
	for (i = 1; i <= 3; i++)
	{
		k = (FarI + i * NH / 4) % NH;
		At = Wall[k] + Norm[k] * 40;
		if (Place("WoTDecorations.SkullTorchWith", At, rotator(Norm[k]).Yaw, 1.0) != None)
		{
			Up = Props[NP - 1].Location + vect(0,0,1) * (class<Actor>(DynamicLoadObject("WoTDecorations.SkullTorchWith", class'Class')).default.CollisionHeight * 0.9);
			Flame(Up);
			AddLight(Up + vect(0,0,16), 1.0, 0.58, 0.28, 1.3, 520, true);
		}
	}
	// rubble at the foot of the walls: a cluster at every wall point, 2-4 stones, fallen blocks now and then
	for (k = 0; k < NH && NP < MAXP - 4; k++)
	{
		n = 2 + int(H(Hits[k]) * 2.99);
		for (i = 0; i < n; i++)
		{
			Up = Norm[k] Cross vect(0,0,1);
			At = Wall[k] + Norm[k] * (18 + 26 * H(Hits[k] * 7 + i)) + Up * (H(Hits[k] * 13 + i) - 0.5) * 60;
			S = 0.7 + 0.9 * H(Hits[k] * 31 + i);
			Yaw = int(H(Hits[k] * 17 + i) * 65535);
			if (H(Hits[k] * 5 + i) > 0.82)
				Place("WoTDecorations.SplitRock", At, Yaw, S * 0.8);
			else
				Place("WoTDecorations.Rock0" $ string(1 + int(H(Hits[k] * 3 + i) * 4.99)), At, Yaw, S);
		}
	}
	Log("WOTMOD-COOP: environment courtyard props=" $ NP $ " lights=" $ NL);
}

// the original look (F7) and the A/B switch hide the dressing; the lights follow
function Tick(float DeltaTime)
{
	local bool bHide;
	local int i;
	local PlayerPawn P;

	T += DeltaTime;
	bHide = bOff;
	foreach AllActors(class'PlayerPawn', P)
		if (Viewport(P.Player) != None)
		{
			if (CoopHUD(P.myHUD) != None && CoopHUD(P.myHUD).LookMode == 1)
				bHide = true;
			break;
		}
	if (bHide != bHiddenNow)
	{
		bHiddenNow = bHide;
		for (i = 0; i < NP; i++)
			if (Props[i] != None)
				Props[i].bHidden = bHide;
	}
	for (i = 0; i < NF; i++)
		if (Flames[i] != None)
		{
			FlameT[i] += DeltaTime;
			Flames[i].Texture = FireCore[int(FlameT[i] * 12.0) % 8];
			Flames[i].DrawScale = 0.22 * (1.0 + 0.06 * Sin(FlameT[i] * 9.0));
			Flames[i].bHidden = bHide;
		}
	for (i = 0; i < NL; i++)
		if (Lights[i] != None)
		{
			Lights[i].PeakIntensity = LightPeak[i] * float(!bHide);
			Lights[i].LitIntensity = Lights[i].PeakIntensity;
		}
}

simulated function Destroyed()
{
	local int i;

	for (i = 0; i < NP; i++)
		if (Props[i] != None)
			Props[i].Destroy();
	for (i = 0; i < NL; i++)
		if (Lights[i] != None)
			Lights[i].Destroy();
	for (i = 0; i < NF; i++)
		if (Flames[i] != None)
			Flames[i].Destroy();
	Super.Destroyed();
}

defaultproperties
{
	RemoteRole=ROLE_None
	bHidden=True
}
