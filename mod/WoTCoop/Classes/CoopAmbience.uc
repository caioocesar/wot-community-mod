// Original work for the WheelOfTimeMod project (Milestone 4.3, environmental particles).
// Night ambience around the local player, simulated on this client only (never replicated): low wisps
// of moonlit mist drifting over the streets and faint flecks of ash in the air. The CoopHUD sets the
// mood every frame (0 calm .. 1 the last wave, Mashadar adds creeping wisps); sprites are recycled
// around the viewer, fade in and out (never pop) and stay low, away from the centre of the view.
// Hidden in the original look (F7) and with the night mist off (F9).
class CoopAmbience extends Effects;

#exec TEXTURE IMPORT NAME=MistWisp0 FILE=Textures\wotcoop_fx_mistwisp0.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=MistWisp1 FILE=Textures\wotcoop_fx_mistwisp1.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=MistWisp2 FILE=Textures\wotcoop_fx_mistwisp2.bmp GROUP=Fx MIPS=ON
#exec TEXTURE IMPORT NAME=AshMote FILE=Textures\wotcoop_fx_ashmote.bmp GROUP=Fx MIPS=ON

const NW = 22;
const NA = 18;

var CoopFxMote W[22], A[18];
var vector WVel[22], AVel[18];
var float WAge[22], WLife[22], WSize[22], AAge[18], ALife[18];
var float Mood, Mash, Visible, T, FloorZ;
var bool bInit;
var Texture Wisps[3];

// Called by the HUD every frame: Mood 0..1 (wave progression), InMash 0..1 (Mashadar awake),
// bShow (look remastered and mist on).
simulated function SetMood(float InMood, float InMash, bool bShow)
{
	Mood = InMood;
	Mash = InMash;
	if (bShow)
		Visible = FMin(1.0, Visible + 0.02);
	else
		Visible = FMax(0.0, Visible - 0.05);
}

simulated function vector Around(Pawn P, float MinR, float MaxR)
{
	local float Ang, R;
	local vector V;

	Ang = FRand() * 6.2832;
	R = MinR + (MaxR - MinR) * FRand();
	V.X = Cos(Ang) * R;
	V.Y = Sin(Ang) * R;
	return P.Location + V;
}

simulated function RespawnWisp(int i, Pawn P, bool bAnywhere)
{
	local vector L, HitLoc, HitNorm;

	L = Around(P, 160, 1300);
	// sit on the ground below that point (mist pools low)
	if (Trace(HitLoc, HitNorm, L - vect(0,0,600), L + vect(0,0,60), false) != None)
		L = HitLoc;
	else
		L.Z = FloorZ;
	L.Z += 14 + 40 * FRand();
	W[i].SetLocation(L);
	WVel[i] = vect(1,0,0) * (FRand() * 2 - 1) * 14 + vect(0,1,0) * (FRand() * 2 - 1) * 14;
	WLife[i] = 9 + 8 * FRand();
	WAge[i] = 0;
	if (bAnywhere)
		WAge[i] = FRand() * WLife[i];
	WSize[i] = 2.2 + 1.8 * FRand();
	W[i].Texture = Wisps[Rand(3)];
}

simulated function RespawnAsh(int i, Pawn P, bool bAnywhere)
{
	local vector L;

	L = Around(P, 60, 700);
	L.Z = P.Location.Z - 30 + 160 * FRand();
	A[i].SetLocation(L);
	AVel[i] = vect(1,0,0) * (FRand() * 2 - 1) * 10 + vect(0,1,0) * (FRand() * 2 - 1) * 10 + vect(0,0,1) * (-6 + 12 * FRand());
	ALife[i] = 5 + 5 * FRand();
	AAge[i] = 0;
	if (bAnywhere)
		AAge[i] = FRand() * ALife[i];
}

simulated function Tick(float DeltaTime)
{
	local PlayerPawn P;
	local int i, Wants, WantA;
	local float Env, Ph, K, D;
	local vector Drift;

	if (Level.NetMode == NM_DedicatedServer)
		return;
	P = PlayerPawn(Owner);
	if (P == None || P.bDeleteMe)
	{
		Destroy();
		return;
	}
	T += DeltaTime;
	if (!bInit)
	{
		bInit = true;
		FloorZ = P.Location.Z - P.CollisionHeight;
		for (i = 0; i < NW; i++)
		{
			W[i] = Spawn(class'CoopFxMote', self,, P.Location);
			RespawnWisp(i, P, true);
		}
		for (i = 0; i < NA; i++)
		{
			A[i] = Spawn(class'CoopFxMote', self,, P.Location);
			A[i].Texture = Texture'WoTCoop.Fx.AshMote';
			RespawnAsh(i, P, true);
		}
		Log("WOTMOD-COOP: fx ambience " $ NW $ " mist wisps, " $ NA $ " ash motes");
	}
	FloorZ += (P.Location.Z - P.CollisionHeight - FloorZ) * FMin(1.0, DeltaTime * 0.5);
	// how many are lit: a few while preparing, more wave by wave, all with Mashadar
	Wants = 8 + int(10 * Mood + 4 * Mash);
	WantA = 6 + int(12 * Mood);
	Drift = vect(1,0,0) * 6 * Sin(T * 0.05) + vect(0,1,0) * 6 * Cos(T * 0.04);
	for (i = 0; i < NW; i++)
	{
		if (W[i] == None)
			continue;
		WAge[i] += DeltaTime;
		D = VSize(W[i].Location - P.Location);
		if (WAge[i] >= WLife[i] || D > 1500)
			RespawnWisp(i, P, false);
		W[i].SetLocation(W[i].Location + (WVel[i] + Drift) * DeltaTime);
		Ph = WAge[i] / WLife[i];
		Env = FMin(Ph / 0.25, 1.0) * FMin((1.0 - Ph) / 0.25, 1.0);
		// never right in the player's face: fade out within 140 units
		K = FClamp((D - 140) / 200, 0, 1);
		W[i].DrawScale = WSize[i] * (1.0 + 0.25 * Ph) * (1.0 + 0.5 * Mash);
		if (i < Wants)
			W[i].ScaleGlow = Visible * Env * K * (0.10 + 0.06 * Mood + 0.08 * Mash);
		else
			W[i].ScaleGlow = 0;
	}
	for (i = 0; i < NA; i++)
	{
		if (A[i] == None)
			continue;
		AAge[i] += DeltaTime;
		D = VSize(A[i].Location - P.Location);
		if (AAge[i] >= ALife[i] || D > 800)
			RespawnAsh(i, P, false);
		AVel[i].Z += Sin(T * 0.7 + i) * 2.0 * DeltaTime;
		A[i].SetLocation(A[i].Location + AVel[i] * DeltaTime);
		Ph = AAge[i] / ALife[i];
		Env = FMin(Ph / 0.2, 1.0) * FMin((1.0 - Ph) / 0.2, 1.0);
		K = FClamp((D - 50) / 120, 0, 1);
		A[i].DrawScale = 0.35;
		if (i < WantA)
			A[i].ScaleGlow = Visible * Env * K * 0.55;
		else
			A[i].ScaleGlow = 0;
	}
}

simulated function Destroyed()
{
	local int i;

	for (i = 0; i < NW; i++)
		if (W[i] != None)
			W[i].Destroy();
	for (i = 0; i < NA; i++)
		if (A[i] != None)
			A[i].Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	Physics=PHYS_None
	bCollideActors=False
	bCollideWorld=False
	Wisps(0)=Texture'WoTCoop.Fx.MistWisp0'
	Wisps(1)=Texture'WoTCoop.Fx.MistWisp1'
	Wisps(2)=Texture'WoTCoop.Fx.MistWisp2'
}
