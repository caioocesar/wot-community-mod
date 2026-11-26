// Original work for the WheelOfTimeMod project (Milestone 2, Track B3; visuals Milestone 4).
// Server-side state of a Water Bind on one pawn: scales its movement speeds down and restores
// them when the bind ends or the pawn dies. Replicated (victim, caster's source, remaining time)
// so every client draws the bind: three ribbons of Water coiling around the target and the
// caster's source threads knotting them (saidin warm-white crackle, saidar neutral-white glide).
// The ribbons slacken in the last second; the release splashes (CoopFx FX_BIND_END).
// M4.6 (new look, WoTD3D11Drv): the binding itself is woven threads of Water coiling around the target
// (CoopStrandFx: wound tight in 0.6 s, then flowing round it), loosening and sinking in the last second; the
// water motes stay as the element's body, the saidin arc knots are gone.
class CoopBindEffect extends Effects;

const NR = 24;
const NS = 6;
const SRC_SAIDIN = 1;

var Pawn Victim;
var float EndTime, SavedGround, SavedAir, SavedWater;
var string Caster;
var byte CasterSource;
var byte LeftTenths;			// replicated remaining time
// client visuals
var CoopFxMote Rib[24], Knot[6];
var float T, ClientLeft;
var bool bVisuals;
var Texture Arcs[8];
var CoopLight Lit;		// M4.2: restrained sea-green light on the bound target
var bool bNew;
var CoopStrandFx Coil, Flow;

replication
{
	reliable if (Role == ROLE_Authority)
		Victim, CasterSource, LeftTenths;
}

function Bind(Pawn P, float Seconds, float Factor, string By)
{
	Victim = P;
	Caster = By;
	SavedGround = P.GroundSpeed;
	SavedAir = P.AirSpeed;
	SavedWater = P.WaterSpeed;
	P.GroundSpeed *= Factor;
	P.AirSpeed *= Factor;
	P.WaterSpeed *= Factor;
	P.Velocity = vect(0,0,0);
	P.Acceleration = vect(0,0,0);
	EndTime = Level.TimeSeconds + Seconds;
	LeftTenths = class'ChannelerInfo'.static.Tenths(Seconds);
	Log("WOTMOD-COOP: bind by " $ By $ " on " $ P $ " speed " $ int(SavedGround) $ "->" $ int(P.GroundSpeed)
		$ " for " $ Seconds $ "s");
}

function Refresh(float Seconds)
{
	EndTime = FMax(EndTime, Level.TimeSeconds + Seconds);
}

function Release(string Why)
{
	if (Victim != None && !Victim.bDeleteMe)
	{
		Victim.GroundSpeed = SavedGround;
		Victim.AirSpeed = SavedAir;
		Victim.WaterSpeed = SavedWater;
		class'CoopFxEvent'.static.Send(self, 9, CasterSource, Victim.Location);
	}
	Log("WOTMOD-COOP: bind on " $ Victim $ " ends (" $ Why $ ")");
	Destroy();
}

simulated function Tick(float DeltaTime)
{
	if (Role == ROLE_Authority)
	{
		if (Victim == None || Victim.bDeleteMe || Victim.Health <= 0)
		{
			Release("target gone");
			return;
		}
		else if (Level.TimeSeconds >= EndTime)
		{
			Release("expired");
			return;
		}
		SetLocation(Victim.Location);
		// the bound pawn cannot build up speed (AI keeps re-accelerating)
		Victim.Velocity = Victim.Velocity * 0.5;
		LeftTenths = class'ChannelerInfo'.static.Tenths(EndTime - Level.TimeSeconds);
	}
	if (Level.NetMode != NM_DedicatedServer)
		UpdateVisuals(DeltaTime);
}

simulated function UpdateVisuals(float DeltaTime)
{
	local int i, k, j;
	local vector Base, P;
	local float R, H, A, Z, Slack, Env;

	if (Victim == None || Victim.bDeleteMe)
		return;
	if (!bVisuals)
	{
		bVisuals = true;
		for (i = 0; i < NR; i++)
		{
			Rib[i] = Spawn(class'CoopFxMote', self,, Victim.Location);
			Rib[i].Texture = Texture'WoTCoop.Fx.WaterMote';
		}
		bNew = class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self);
		if (bNew)		// 10 = SP_BIND_FORM
			Coil = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 8, CasterSource, 10), Victim.Location, Victim.Rotation, CoilScale(0), CoilTint(), 1.1, 0.65, 1.0, 0.0, 0.15);
		for (i = 0; i < NS && !bNew; i++)
		{
			Knot[i] = Spawn(class'CoopFxMote', self,, Victim.Location);
			if (CasterSource == SRC_SAIDIN)
				Knot[i].Texture = Arcs[Rand(8)];
			else
				Knot[i].Texture = Texture'WoTCoop.Fx.SaidarMote';
		}
	}
	T += DeltaTime;
	ClientLeft = LeftTenths / 10.0;
	if (Lit == None)
		Lit = class'CoopLight'.static.Mirror(self, Victim, vect(0,0,10), 0.62, 0.95, 0.88, 260, 60, 0.6);
	if (Lit != None)
	{
		Lit.PeakIntensity = 0.85 * FMin(1.0, T / 0.3) * (1.0 - 0.5 * FClamp(1.0 - ClientLeft, 0, 1)) * (0.9 + 0.1 * Sin(T * 4.0));
		Lit.LitIntensity = Lit.PeakIntensity;
		if (class'CoopLight'.static.PerPixel(self))
			LightType = LT_None;
		else
			LightType = LT_Steady;
	}
	Slack = FClamp(1.0 - ClientLeft, 0, 1);		// the last second: the coils loosen and sink
	Env = FMin(1.0, T / 0.3);
	Base = Victim.Location;
	R = FMax(Victim.CollisionRadius, 14) * (1.25 + 0.5 * Slack);
	H = FMax(Victim.CollisionHeight, 30);
	for (k = 0; k < 3; k++)
		for (j = 0; j < 8; j++)
		{
			i = k * 8 + j;
			A = T * (2.4 - k * 0.5) + k * 2.094 + j * 0.42;
			Z = H * (-0.8 + 1.3 * (j / 7.0)) * (1.0 - 0.3 * Slack) - Slack * H * 0.4 + 6 * Sin(T * 3 + j);
			P = vect(1,0,0) * Cos(A) * R + vect(0,1,0) * Sin(A) * R + vect(0,0,1) * Z;
			Rib[i].SetLocation(Base + P);
			Rib[i].DrawScale = 0.42 - 0.02 * j;
			Rib[i].ScaleGlow = Env * (1.0 - 0.6 * Slack) * (0.55 + 0.35 * Sin(T * 5.0 + j * 0.8));
			if (bNew)
				Rib[i].ScaleGlow *= 0.65;
		}
	if (bNew)
	{
		TickCoil(Base, H, Slack, Env);
		return;
	}
	for (i = 0; i < NS; i++)
	{
		A = T * 3.1 + i * 1.047;
		if (CasterSource == SRC_SAIDIN)
		{
			A += 0.3 * Sin(T * 21 + i * 4);
			if (FRand() < DeltaTime * 14)
				Knot[i].Texture = Arcs[Rand(8)];
		}
		P = vect(1,0,0) * Cos(A) * R * 0.95 + vect(0,1,0) * Sin(A) * R * 0.95 + vect(0,0,1) * H * (0.25 * Sin(A * 2.0));
		Knot[i].SetLocation(Base + P);
		Knot[i].DrawScale = 0.24;
		Knot[i].ScaleGlow = Env * (1.0 - 0.5 * Slack) * 1.1;
	}
}

// M4.6 helpers: the coil hugs the body (pattern radius 30 cm = 15.7 units)
simulated function float CoilScale(float Slack)
{
	return FMax(Victim.CollisionRadius, 14) * 1.25 / 15.7 * (1.0 + 0.4 * Slack);
}

simulated function vector CoilTint()
{
	return class'CoopStrandFx'.static.ThreadTint(CasterSource, 4, 1.3, 0.6);
}

simulated function TickCoil(vector Base, float H, float Slack, float Env)
{
	local vector At;

	At = Base - vect(0,0,1) * (H * 0.1 + Slack * H * 0.35);
	if (Coil != None && !Coil.bDeleteMe)
		Coil.SetFrame(At, Victim.Rotation, CoilScale(Slack));
	if (Flow == None && T >= 0.55)		// 11 = SP_BIND_HOLD
		Flow = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 8, CasterSource, 11), At, Victim.Rotation, CoilScale(Slack), CoilTint(), 0.0, 0, 1.0, 0.0, 0.3);
	if (Flow != None && !Flow.bDeleteMe)
	{
		Flow.SetFrame(At, Victim.Rotation, CoilScale(Slack));
		Flow.PeakAlpha = 0.95 * Env * (1.0 - 0.7 * Slack) * FMin(1.0, (T - 0.55) / 0.2);
	}
}

simulated function Destroyed()
{
	local int i;

	if (Coil != None)
		Coil.FadeAway(0.1);
	if (Flow != None)
		Flow.FadeAway(0.3);
	for (i = 0; i < NR; i++)
		if (Rib[i] != None)
			Rib[i].Destroy();
	for (i = 0; i < NS; i++)
		if (Knot[i] != None)
			Knot[i].Destroy();
	if (Lit != None)
		Lit.Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_SimulatedProxy
	bNetTemporary=False
	bAlwaysRelevant=True
	LightType=LT_Steady
	LightEffect=LE_None
	LightBrightness=110
	LightHue=128
	LightSaturation=170
	LightRadius=6
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
}
