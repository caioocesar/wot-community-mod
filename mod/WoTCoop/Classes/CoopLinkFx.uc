// Original work for the WheelOfTimeMod project (Milestone 4, Track B7).
// Client-local visuals of channeling circles (driven by replicated circle state in ChannelerInfo):
//   MODE_STREAM - a member's power flowing to the circle's leader: motes of the member's source
//                 travel along a gentle arc from the member to the leader (brighter when the
//                 leader casts with the circle's strength);
//   MODE_SIGIL  - the leader: a slow ring of the leader's source above the head (who directs);
//   MODE_INVITE - an offer to link: a faint, dashed thread pulsing from the inviter to the invitee.
// No circle formation is implied; the effects only connect whoever is linked.
// M4.6 (new look, WoTD3D11Drv): the stream is a braid of real woven threads arching from the member to the leader
// (CoopStrandFx), its pulses flowing towards the leader and brightening when the leader casts with the circle's
// strength; saidin's arc sprites become soft motes.
class CoopLinkFx extends Effects;

const MODE_STREAM = 0;
const MODE_SIGIL = 1;
const MODE_INVITE = 2;
const NM = 14;
const SRC_SAIDIN = 1;

var byte Mode, Source;
var Actor From, To;
var CoopFxMote M[14];
var float T, FlashT, Fade;
var bool bFadingOut;
var Texture Arcs[8];
var bool bNew;
var CoopStrandFx Braid;

simulated function Init(byte InMode, Actor InFrom, Actor InTo, byte InSource)
{
	local int i;

	Mode = InMode;
	From = InFrom;
	To = InTo;
	Source = InSource;
	bNew = class'CoopApFx'.static.Wanted() && class'CoopStrandFx'.static.Drawn(self);
	for (i = 0; i < NM; i++)
	{
		M[i] = Spawn(class'CoopFxMote', self,, InFrom.Location);
		if (Mode == MODE_INVITE)
			M[i].Texture = Texture'WoTCoop.Fx.AirMote';
		else if (Source == SRC_SAIDIN && bNew)
			M[i].Texture = Texture'WoTCoop.Fx.SaidinMote';
		else if (Source == SRC_SAIDIN)
			M[i].Texture = Arcs[Rand(8)];
		else
			M[i].Texture = Texture'WoTCoop.Fx.SaidarMote';
	}
}

simulated function Flash()
{
	FlashT = 0.5;
}

simulated function FadeOut()
{
	bFadingOut = true;
}

simulated function Tick(float DeltaTime)
{
	local int i;
	local vector A, B, P, Up;
	local float S, Arc, G, Ang, R;

	if (From == None || From.bDeleteMe || (Mode != MODE_SIGIL && (To == None || To.bDeleteMe)))
	{
		Destroy();
		return;
	}
	T += DeltaTime;
	FlashT = FMax(0, FlashT - DeltaTime);
	if (bFadingOut)
		Fade -= DeltaTime / 0.5;
	else
		Fade = FMin(1.0, Fade + DeltaTime / 0.4);
	if (Fade <= 0)
	{
		Destroy();
		return;
	}
	SetLocation(From.Location);
	if (Mode == MODE_SIGIL)
	{
		R = 26;
		for (i = 0; i < NM; i++)
		{
			Ang = T * 0.9 + i * 6.2832 / NM;
			P = From.Location + vect(0,0,1) * (From.CollisionHeight + 22 + 3 * Sin(T * 1.3 + i))
				+ vect(1,0,0) * Cos(Ang) * R + vect(0,1,0) * Sin(Ang) * R;
			M[i].SetLocation(P);
			M[i].DrawScale = 0.13;
			M[i].ScaleGlow = Fade * (0.85 + 0.15 * Sin(T * 2.0 + i) + FlashT);
			if (Source == SRC_SAIDIN && !bNew && FRand() < DeltaTime * 10)
				M[i].Texture = Arcs[Rand(8)];
		}
		return;
	}
	A = From.Location + vect(0,0,1) * From.CollisionHeight * 0.3;
	B = To.Location + vect(0,0,1) * To.CollisionHeight * 0.3;
	Arc = FMin(VSize(B - A) * 0.12, 90);
	if (bNew && Mode == MODE_STREAM)
	{
		if (Braid == None)		// 16 = SP_LINK_ARC
			Braid = class'CoopStrandFx'.static.Make(self, class'CoopStrandFx'.static.OrganicOr(self, 12, Source, 16), A, rot(0,0,0), 1.4,
				class'CoopStrandFx'.static.ThreadTint(Source, 0, 1.3), 0.0, 0, 1.0, 0.0, 0.4);
		if (Braid != None && !Braid.bDeleteMe)
		{
			Braid.SetBetween(A, B, 100, 1.4);
			Braid.PeakAlpha = Fade * (0.75 + 1.1 * FlashT);
			Braid.Rate = 1.0 + 1.5 * FlashT;
		}
	}
	Up = vect(0,0,1);
	for (i = 0; i < NM; i++)
	{
		if (Mode == MODE_INVITE)
		{
			// evenly spaced dashes; a pulse travels from the inviter to the invitee
			S = (i + 0.5) / NM;
			G = 0.25 + 0.55 * FMax(0, Sin((S - T * 0.8) * 6.2832));
			M[i].DrawScale = 0.22;
		}
		else
		{
			S = T * 0.55 + i / float(NM);
			S = S - int(S);
			G = Sin(S * 3.1416) * (0.9 + 1.2 * FlashT);
			M[i].DrawScale = 0.2 + 0.1 * FlashT;
			if (bNew)
				G *= 0.45;		// the woven braid carries the stream; the motes only travel along it
			if (Source == SRC_SAIDIN && !bNew && FRand() < DeltaTime * 12)
				M[i].Texture = Arcs[Rand(8)];
		}
		P = A + (B - A) * S + Up * Sin(S * 3.1416) * Arc;
		if (Source == SRC_SAIDIN && Mode == MODE_STREAM && !bNew)
			P += VRand() * 6;
		M[i].SetLocation(P);
		M[i].ScaleGlow = Fade * G;
	}
}

simulated function Destroyed()
{
	local int i;

	if (Braid != None)
		Braid.FadeAway(0.3);
	for (i = 0; i < NM; i++)
		if (M[i] != None)
			M[i].Destroy();
	Super.Destroyed();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	Physics=PHYS_None
	bCollideActors=False
	bCollideWorld=False
	Arcs(0)=Texture'WoTCoop.Fx.SaidinArc0'
	Arcs(1)=Texture'WoTCoop.Fx.SaidinArc1'
	Arcs(2)=Texture'WoTCoop.Fx.SaidinArc2'
	Arcs(3)=Texture'WoTCoop.Fx.SaidinArc3'
	Arcs(4)=Texture'WoTCoop.Fx.SaidinArc4'
	Arcs(5)=Texture'WoTCoop.Fx.SaidinArc5'
	Arcs(6)=Texture'WoTCoop.Fx.SaidinArc6'
	Arcs(7)=Texture'WoTCoop.Fx.SaidinArc7'
}
