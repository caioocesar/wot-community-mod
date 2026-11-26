// Original work for the WheelOfTimeMod project (Milestone 4.1, Track B5).
// A Spirit Ward on the ground. Server: every half second defenders inside recover HealPerPulse
// health and Shadowspawn inside are seared (real damage events); CoopGame.ReduceDamage lowers
// every blow on a defender standing inside (WardAt). Ends after its time, when replaced, or when
// its channeler leaves the game. Clients: the replicated actor (source, radius, remaining time)
// draws woven glyphs turning slowly on the ground ring, Spirit motes rising along the edge and the
// source's threads arching over it like a dome; a pale light marks the protected place.
// M4.6 (new look, WoTD3D11Drv): the ward is a woven sigil on the ground - two rings and interlaced circles of real
// threads (CoopStrandFx), traced outward when it is cast, then turning slowly; it flares when it sears one of
// the Shadowspawn and widens as it fades. The rising Spirit motes stay; the arcing dome of sprites is gone.
class CoopWard extends Effects;

const NG = 28;
const NR = 12;
const ND = 10;
const SRC_SAIDIN = 1;

var ChannelerInfo Chan;
var byte Source;
var float Radius;
var byte LeftTenths, MaxTenths;
var bool bEnded;
// server
var float EndTime, NextPulse;
var() float HealPerPulse, SearPerPulse, DamageScale;
var int Pulses, Healed, Seared;
// client
var CoopFxMote G[28], R[12], D[10];
var float RAge[12], T, Fade;
var bool bVisuals;
var Texture Glyphs[4], Arcs[8];
var CoopLight Lit;			// M4.2: a soft silver light gathered over the ring (per pixel with WoTD3D11Drv)
var bool bNew;
var CoopStrandFx Trace, Hold;
var float Flare;

replication
{
	reliable if (Role == ROLE_Authority)
		Source, Radius, LeftTenths, MaxTenths, bEnded;
}

function Start(ChannelerInfo C, float Seconds, float InRadius)
{
	Chan = C;
	Source = C.Source;
	Radius = InRadius;
	EndTime = Level.TimeSeconds + Seconds;
	NextPulse = Level.TimeSeconds + 0.5;
	MaxTenths = class'ChannelerInfo'.static.Tenths(Seconds);
	LeftTenths = MaxTenths;
	Log("WOTMOD-COOP: spirit ward by " $ C.PlayerName $ " radius=" $ int(Radius) $ " for " $ Seconds $ "s at " $ Location);
}

function Finish(string Why)
{
	if (bEnded)
		return;
	bEnded = true;
	LeftTenths = 0;
	LifeSpan = 1.0;
	class'CoopFxEvent'.static.Send(self, 18, Source, Location, vect(1,0,0) * Radius);
	Log("WOTMOD-COOP: spirit ward ends (" $ Why $ ") pulses=" $ Pulses $ " healed=" $ Healed $ " seared=" $ Seared);
}

function bool Covers(vector Loc)
{
	local vector V;

	V = Loc - Location;
	if (Abs(V.Z) > 160)
		return false;
	V.Z = 0;
	return VSize(V) <= Radius;
}

// The active ward covering Loc (none: None). Used by CoopGame.ReduceDamage and the HUD numbers.
static function CoopWard WardAt(Actor Ctx, vector Loc)
{
	local CoopWard W;

	foreach Ctx.AllActors(class'CoopWard', W)
		if (!W.bEnded && W.Covers(Loc))
			return W;
	return None;
}

function Pulse()
{
	local Pawn P;
	local int Room;

	Pulses++;
	foreach RadiusActors(class'Pawn', P, Radius + 60, Location)
	{
		if (P.Health <= 0 || !Covers(P.Location))
			continue;
		if (PlayerPawn(P) != None)
		{
			Room = P.default.Health - P.Health;
			if (Room > 0)
			{
				P.Health += Min(Room, int(HealPerPulse));
				Healed += Min(Room, int(HealPerPulse));
			}
		}
		else if (Chan != None && Chan.Owner != None)
		{
			P.TakeDamage(int(SearPerPulse), Pawn(Chan.Owner), P.Location, vect(0,0,0), 'xxxxS');
			Seared++;
		}
	}
}

simulated function Tick(float DeltaTime)
{
	if (Role == ROLE_Authority && !bEnded)
	{
		if (Chan == None || Chan.bDeleteMe)
			Finish("its channeler is gone");
		else if (Level.TimeSeconds >= EndTime)
			Finish("expired");
		else
		{
			LeftTenths = class'ChannelerInfo'.static.Tenths(EndTime - Level.TimeSeconds);
			if (Level.TimeSeconds >= NextPulse)
			{
				NextPulse += 0.5;
				Pulse();
			}
		}
	}
	if (Level.NetMode != NM_DedicatedServer)
		UpdateVisuals(DeltaTime);
}

simulated function UpdateVisuals(float DeltaTime)
{
	local int i;
	local float A, K, Rad, Life, P, Spin;
	local vector V;

	if (Radius <= 0)
		return;
	if (!bVisuals)
	{
		bVisuals = true;
		for (i = 0; i < NG; i++)
		{
			G[i] = Spawn(class'CoopFxMote', self,, Location);
			G[i].Texture = Glyphs[i % 4];
		}
		for (i = 0; i < NR; i++)
		{
			R[i] = Spawn(class'CoopFxMote', self,, Location);
			R[i].Texture = Texture'WoTCoop.Fx.SpiritMote';
			RAge[i] = FRand() * 1.6;
		}
		bNew = class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self);
		if (bNew)		// 12 = SP_WARD_FORM
			Trace = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 10, Source, 12), Location, SigilRot(), SigilScale(), SigilTint(), 1.2, 1.0, 1.0, 0.0, 0.2);
		for (i = 0; i < ND && !bNew; i++)
		{
			D[i] = Spawn(class'CoopFxMote', self,, Location);
			if (Source == SRC_SAIDIN)
				D[i].Texture = Arcs[Rand(8)];
			else
				D[i].Texture = Texture'WoTCoop.Fx.SaidarMote';
		}
	}
	T += DeltaTime;
	if (bEnded)
		Fade = FMax(0, Fade - DeltaTime / 0.5);
	else
		Fade = FMin(1, Fade + DeltaTime / 0.4);
	// the last two seconds: the weave thins and flickers before it unravels
	K = Fade;
	if (!bEnded && LeftTenths < 20)
		K *= 0.55 + 0.45 * Abs(Sin(T * 9.0));
	Rad = Radius * (0.85 + 0.15 * Fade);
	// saidin's threads twist restlessly, saidar's turn in one calm direction
	if (Source == SRC_SAIDIN)
		Spin = T * 0.55 + 0.12 * Sin(T * 5.3);
	else
		Spin = T * 0.32;
	for (i = 0; i < NG; i++)
	{
		// small woven knots close to the ground, close together: the ring reads as a woven line
		A = Spin + i * 0.2244;
		V = vect(1,0,0) * Cos(A) * Rad + vect(0,1,0) * Sin(A) * Rad + vect(0,0,6);
		G[i].SetLocation(Location + V);
		G[i].DrawScale = 0.30;
		G[i].ScaleGlow = K * (0.85 + 0.25 * Sin(T * 2.0 + i));
		if (bNew)
			G[i].ScaleGlow *= 0.3;		// the woven rings carry the line now
	}
	for (i = 0; i < NR; i++)
	{
		Life = 1.6;
		RAge[i] += DeltaTime;
		if (RAge[i] >= Life)
			RAge[i] -= Life;
		P = RAge[i] / Life;
		A = i * 0.5236 - Spin * 0.5;
		V = vect(1,0,0) * Cos(A) * Rad + vect(0,1,0) * Sin(A) * Rad + vect(0,0,1) * (14 + 150 * P);
		R[i].SetLocation(Location + V);
		R[i].DrawScale = 0.35 * (1.0 - 0.5 * P);
		R[i].ScaleGlow = K * FMin(P / 0.15, 1.0) * (1.0 - P) * 1.3;
	}
	if (bNew)
		TickSigil(DeltaTime, K);
	// a dome of the source's threads arching over the ring
	for (i = 0; i < ND && !bNew; i++)
	{
		A = -Spin * 1.3 + i * 0.6283;
		P = 0.5 + 0.5 * Sin(T * 0.9 + i * 1.7);	// height along the arch
		V = vect(1,0,0) * Cos(A) * Rad * Sqrt(1.0 - P * P) + vect(0,1,0) * Sin(A) * Rad * Sqrt(1.0 - P * P)
			+ vect(0,0,1) * (20 + 200 * P);
		D[i].SetLocation(Location + V);
		D[i].DrawScale = 0.22;
		D[i].ScaleGlow = K * 0.9;
		if (Source == SRC_SAIDIN && FRand() < DeltaTime * 12)
			D[i].Texture = Arcs[Rand(8)];
	}
	if (Lit == None && !bEnded)
		Lit = class'CoopLight'.static.Make(self, Location + vect(0,0,70), 0.84, 0.86, 1.0, 0.0, Radius + 160, Radius * 0.7, 0.25, false);
	if (Lit != None)
	{
		Lit.PeakIntensity = 1.15 * K;
		Lit.LitIntensity = Lit.PeakIntensity;
		if (Fade <= 0 && bEnded)
		{
			Lit.Destroy();
			Lit = None;
		}
	}
}

// M4.6: the woven sigil (pattern radius 180 cm = 94.5 units), flat on the ground
simulated function rotator SigilRot()
{
	local rotator R;

	R.Yaw = Rotation.Yaw;
	return R;
}

// M4.7.1: the held arcs pass close to a camera inside the ring (third person, low): dimmer then, so they never read as
// broad lines across the view
simulated function float ViewerInside()
{
	local PlayerPawn P;

	foreach AllActors(class'PlayerPawn', P)
		if (Viewport(P.Player) != None)
			break;
	if (P != None && VSize((P.Location - Location) * vect(1,1,0)) < Radius * 1.1)
		return 0.5;
	return 1.0;
}

simulated function float SigilScale()
{
	return Radius * (0.85 + 0.15 * Fade + 0.12 * (1.0 - Fade) * float(bEnded)) / 94.5;
}

simulated function vector SigilTint()
{
	return class'CoopStrandFx'.static.ThreadTint(Source, 5, 1.25, 0.5);
}

// a Shadowspawn seared inside the ring (CoopFx FX_WARD_HIT)
simulated function Sear()
{
	Flare = 1.0;
}

simulated function TickSigil(float DeltaTime, float K)
{
	Flare = FMax(0, Flare - DeltaTime / 0.45);
	if (Trace != None && !Trace.bDeleteMe)
		Trace.SetFrame(Location + vect(0,0,2), SigilRot(), SigilScale());
	if (Hold == None && T >= 0.85 && !bEnded)		// 13 = SP_WARD_HOLD
		Hold = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 10, Source, 13), Location + vect(0,0,2), SigilRot(), SigilScale(), SigilTint(), 0.0, 0, 1.0, 0.0, 0.5);
	if (Hold != None && !Hold.bDeleteMe)
	{
		Hold.SetFrame(Location + vect(0,0,2), SigilRot(), SigilScale());
		Hold.PeakAlpha = (0.85 + 0.9 * Flare) * K * FMin(1.0, (T - 0.85) / 0.25) * ViewerInside();
	}
}

simulated function Destroyed()
{
	local int i;

	if (Trace != None)
		Trace.FadeAway(0.1);
	if (Hold != None)
		Hold.FadeAway(0.3);
	for (i = 0; i < NG; i++)
		if (G[i] != None)
			G[i].Destroy();
	for (i = 0; i < NR; i++)
		if (R[i] != None)
			R[i].Destroy();
	for (i = 0; i < ND; i++)
		if (D[i] != None)
			D[i].Destroy();
	if (Lit != None)
		Lit.Destroy();
	Super.Destroyed();
}

defaultproperties
{
	HealPerPulse=3.000000
	SearPerPulse=5.000000
	DamageScale=0.600000
	DrawType=DT_None
	RemoteRole=ROLE_SimulatedProxy
	bNetTemporary=False
	bAlwaysRelevant=True
	bCollideActors=False
	bCollideWorld=False
	LightType=LT_None
	AmbientSound=Sound'Angreal.LightGlobe.LoopLG'
	SoundRadius=24
	SoundVolume=110
	Glyphs(0)=Texture'WoTCoop.Fx.Glyph0'
	Glyphs(1)=Texture'WoTCoop.Fx.Glyph1'
	Glyphs(2)=Texture'WoTCoop.Fx.Glyph2'
	Glyphs(3)=Texture'WoTCoop.Fx.Glyph3'
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
}
