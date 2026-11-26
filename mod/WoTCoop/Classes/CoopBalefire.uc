// Original work for the WheelOfTimeMod project (Milestone 4.7.3).
// Balefire (Fogo Devastador) - command-only (/cast balefire, /cast fogodevastador; /stop), never on the weave bar, never
// unlocked: always there for anyone who can channel and has the Power. A thin, continuous beam of white liquid fire that
// follows the channeler's aim. Server: started by ChannelerInfo.ServerBalefire after the usual cast rules (Source - taken
// automatically -, life, exhaustion, circle leadership) and an initial cost; drains Power every tick (more than any
// regeneration can give back: it always ends); traces the beam against the world (walls stop it) and the Shadowspawn it
// touches are unmade (CoopUnmade: a white flash, gone - no corpse; counted as kills by CoopGame); ends on /stop, exhaustion,
// death, release, a link under another leader, the end of the match. Mashadar is not unmade (it is the city's mist, not a
// creature: the beam passes through it - a documented gameplay decision). Clients: the beam drawn from the replicated
// caster, aim and length (WoTD3D11Drv flame volume kind 3, procedural liquid white fire), threads at the hands while it forms,
// a white light where it strikes. Nothing per-vertex or per-particle is replicated. Docs: docs/research/BALEFIRE_M473.md.
class CoopBalefire extends Effects;

const SRC_SAIDIN = 1;

var Pawn Caster;
var ChannelerInfo Chan;
var byte Source;
var int AimPitch, AimYaw;		// replicated aim
var float BeamLen;			// replicated: how far the beam reaches (world collision)
var bool bEnded;
var byte UnmakeSerial;			// replicated: changes on every target unmade (a pulse along the beam)
// server
var float DrainPerSecond, Reach, StartAt, BossBurnPerSecond;
var int Unmade;
var string EndWhy;
var float NextNote;
// client
var bool bVisuals;
var CoopFlame Beam, Core;
var CoopStrandFx Form;
var CoopLight Lit, HandLit;
var CoopDistort Heat;
var float T, Fade, Pulse;
var byte SeenUnmake;
var float NextSeen;

replication
{
	reliable if (Role == ROLE_Authority)
		Caster, Source, AimPitch, AimYaw, BeamLen, bEnded, UnmakeSerial;
}

function Start(ChannelerInfo C, Pawn P)
{
	Chan = C;
	Caster = P;
	Source = C.Source;
	StartAt = Level.TimeSeconds;
	UpdateAim();
	Log("WOTMOD-COOP: balefire by " $ C.PlayerName $ " starts drain=" $ DrainPerSecond $ "/s power=" $ int(C.Power));
}

function Finish(string Why)
{
	if (bEnded)
		return;
	bEnded = true;
	EndWhy = Why;
	AmbientSound = None;
	LifeSpan = 0.8;
	if (Chan != None)
	{
		Chan.Balefire = None;
		Log("WOTMOD-COOP: balefire by " $ Chan.PlayerName $ " ends (" $ Why $ ") seconds=" $ int(Level.TimeSeconds - StartAt) $ " unmade=" $ Unmade);
	}
}

function UpdateAim()
{
	AimPitch = Caster.ViewRotation.Pitch & 65535;
	AimYaw = Caster.ViewRotation.Yaw & 65535;
}

function vector HandOf()
{
	local vector X, Y, Z;

	GetAxes(Caster.ViewRotation, X, Y, Z);
	return Caster.Location + vect(0,0,1) * Caster.EyeHeight * 0.75 + X * 28 + Y * 6;
}

// server, every tick: the rules, the drain, the beam
function ServerTick(float DeltaTime)
{
	local vector Start, End, HitLoc, HitNorm, Dir;
	local Actor A;
	local int i, Burn;
	local float Cost;

	if (Caster == None || Caster.bDeleteMe || Caster.Health <= 0)
	{
		Finish("the channeler fell");
		return;
	}
	if (Chan == None || Chan.bDeleteMe)
	{
		Finish("no channeler state");
		return;
	}
	if (Chan.ChannelState == 0)
	{
		Finish("the Source was released");
		return;
	}
	if (Chan.ChannelState == 3)
	{
		Finish("exhausted");
		return;
	}
	if (Chan.Circle != None && Chan.Circle.Leader != Chan)
	{
		Finish("linked under another leader");
		return;
	}
	if (CoopGame(Level.Game) != None && CoopGame(Level.Game).Coop != None && (CoopGame(Level.Game).Coop.Phase == 3 || CoopGame(Level.Game).Coop.Phase == 4))
	{
		Finish("the defence is over");
		return;
	}
	// the drain: never below what the best regeneration gives back, so it always ends
	Cost = FMax(DrainPerSecond * Chan.CostFactor(), Chan.RegenPerSecond * 1.6) * DeltaTime;
	if (Chan.Power < Cost)
	{
		Chan.Spend(Chan.Power);
		Finish("the Power ran out");
		return;
	}
	Chan.Spend(Cost);
	Chan.LastCastAt = Level.TimeSeconds;		// a sustained flare of the signature (sensed by a Fade, as any weave)
	UpdateAim();
	Dir = vector(Caster.ViewRotation);
	Start = HandOf();
	End = Start + Dir * Reach;
	// up to four Shadowspawn in a line, then the first wall; nothing is touched before the beam has grown out (0.4 s)
	if (Level.TimeSeconds - StartAt < 0.4)
		A = Trace(HitLoc, HitNorm, End, Start, false);
	for (i = 0; i < 4 && Level.TimeSeconds - StartAt >= 0.4; i++)
	{
		A = Trace(HitLoc, HitNorm, End, Start, true);
		if (Pawn(A) != None && PlayerPawn(A) == None && Pawn(A).Health > 0 && Boss(Pawn(A)))
		{
			// a boss holds the beam: burnt (hit reaction, attribution) and unmade only when the burn finishes it
			Burn = Max(1, int(BossBurnPerSecond * DeltaTime + FRand()));
			if (Pawn(A).Health > Burn * 4 + 6)		// a margin: the last of it is unmade, never a corpse
				A.TakeDamage(Burn, Caster, HitLoc, vect(0,0,0), 'Balefire');
			else
			{
				class'CoopUnmade'.static.Unmake(Pawn(A), Caster, Source);
				Unmade++;
				UnmakeSerial++;
			}
			break;
		}
		if (Pawn(A) != None && PlayerPawn(A) == None && Pawn(A).Health > 0 && !Immune(Pawn(A)))
		{
			class'CoopUnmade'.static.Unmake(Pawn(A), Caster, Source);
			Unmade++;
			UnmakeSerial++;
			Start = HitLoc + Dir * (Pawn(A).CollisionRadius * 2 + 4);
			continue;
		}
		if (Pawn(A) != None)
		{
			Start = HitLoc + Dir * (A.CollisionRadius * 2 + 4);		// a player or an immune body: the beam goes on
			continue;
		}
		break;
	}
	if (A != None)
		BeamLen = VSize(HitLoc - HandOf());
	else
		BeamLen = Reach;
	if (Level.TimeSeconds >= NextNote && CoopGame(Level.Game) != None && CoopGame(Level.Game).TestPlan != "")
	{
		NextNote = Level.TimeSeconds + 1.0;
		Log("WOTMOD-COOP: balefire beam len=" $ int(BeamLen) $ " hit=" $ A $ " pitch=" $ (Caster.ViewRotation.Pitch & 65535));
	}
	SetLocation(HandOf());
}

// bosses are not unmade at a touch: the Wave Director's Elite (the Myrddraal leading an Elite Assault) and any creature
// built with 600 health or more; documented in BALEFIRE_M473.md
function bool Boss(Pawn P)
{
	local CoopGame G;

	G = CoopGame(Level.Game);
	if (G != None && G.Director != None && G.Director.Elite == P)
		return true;
	return P.default.Health >= 600;
}

// Mashadar (the dead city's mist made flesh) and its guide are not creatures to unmake; documented in BALEFIRE_M473.md
static function bool Immune(Pawn P)
{
	return P.IsA('MashadarGuide') || P.IsA('MashadarTrailer') || InStr(string(P.Class.Name), "Mashadar") >= 0;
}

simulated function Tick(float DeltaTime)
{
	if (Role == ROLE_Authority && !bEnded)
		ServerTick(DeltaTime);
	if (Level.NetMode != NM_DedicatedServer)
		UpdateVisuals(DeltaTime);
}

// ---------------------------------------------------------------------------------------------
// Client visuals

simulated function bool LocalFirstPerson()
{
	local PlayerPawn P;

	P = PlayerPawn(Caster);
	return P != None && Viewport(P.Player) != None && !P.bBehindView && P.ViewTarget == None;
}

simulated function GetBeam(out vector Hand, out vector Dir)
{
	local rotator R;
	local vector X, Y, Z;

	if (Caster == None)
	{
		// the caster is not relevant to this client (out of sight): the beam's own replicated origin and aim
		R.Pitch = AimPitch;
		R.Yaw = AimYaw;
		Hand = Location;
		Dir = vector(R);
		return;
	}
	if (PlayerPawn(Caster) != None && Viewport(PlayerPawn(Caster).Player) != None)
		R = Caster.ViewRotation;
	else
	{
		R.Pitch = AimPitch;
		R.Yaw = AimYaw;
	}
	GetAxes(R, X, Y, Z);
	Dir = X;
	if (LocalFirstPerson())
		Hand = Caster.Location + vect(0,0,1) * Caster.EyeHeight + X * 34 + Y * 8 - Z * 13;
	else
		Hand = Caster.Location + vect(0,0,1) * Caster.EyeHeight * 0.75 + X * 28 + Y * 6;
}

simulated function UpdateVisuals(float DeltaTime)
{
	local vector Hand, Dir, Tint;
	local float L, K, Flick;
	local int Pat;

	if (Caster != None && Caster.bDeleteMe)
		return;
	T += DeltaTime;
	GetBeam(Hand, Dir);
	if (bEnded)
		Fade = FMax(0, Fade - DeltaTime / 0.35);
	else
		Fade = FMin(1, Fade + DeltaTime / 0.2);
	if (!bVisuals)
	{
		bVisuals = true;
		// the weave forming: threads drawn into one line ahead of the hands (organic spiral, the Source's own motion)
		Pat = class'CoopStrandFx'.static.OrganicOr(self, 1, Source, 17 + int(Source != SRC_SAIDIN));
		Tint = class'CoopStrandFx'.static.SourceTint(Source, 1.5);
		Form = class'CoopStrandFx'.static.Make(self, Pat, Hand, rotator(Dir), 0.9, Tint, 0.8, 0.6, 1.0, 0.0, 0.2);
		HandLit = class'CoopLight'.static.Make(self, Hand, 0.95, 0.97, 1.0, 1.6, 260, 40, 0.3, false);
	}
	if (UnmakeSerial != SeenUnmake)
	{
		SeenUnmake = UnmakeSerial;
		Pulse = 1.0;				// a target unmade: the beam flares along its length
	}
	Pulse = FMax(0, Pulse - DeltaTime / 0.25);
	if (Level.NetMode == NM_Client && Level.TimeSeconds >= NextSeen && !bEnded)
	{
		NextSeen = Level.TimeSeconds + 1.0;	// replication evidence (tests): what this client received
		if (Caster != None && Caster.PlayerReplicationInfo != None)
			Log("WOTMOD-COOP: balefire seen caster=" $ Caster.PlayerReplicationInfo.PlayerName $ " len=" $ int(BeamLen) $ " serial=" $ UnmakeSerial);
		else
			Log("WOTMOD-COOP: balefire seen caster=(not relevant) len=" $ int(BeamLen) $ " serial=" $ UnmakeSerial);
	}
	// the beam grows out of the hand in a fifth of a second after the threads have closed (0.25 s)
	K = FClamp((T - 0.22) / 0.2, 0, 1);
	L = FMax(4, BeamLen * K);
	Flick = 0.95 + 0.05 * Sin(T * 37.0);
	if (Beam == None && class'CoopFlame'.static.Drawn(self) && T > 0.2)
	{
		Beam = class'CoopFlame'.static.Make(self, 3, Hand, Dir, 10, 4.2, 3.4, 1.0, 1.2, 0, 0.1, 0.3);
		Core = class'CoopFlame'.static.Make(self, 3, Hand, Dir, 10, 1.6, 1.3, 1.4, 1.6, 0, 0.1, 0.25);
		Heat = class'CoopDistort'.static.Make(self, Hand + Dir * 200, 2, 22, 22, 3.0, 0);
	}
	if (Beam != None && !Beam.bDeleteMe)
	{
		Beam.SetLocation(Hand);
		Beam.FlameDir = Dir;
		Beam.FlameLength = L;
		// thin at the hand and wider with distance: about the same width on screen along its whole length
		Beam.FlameR0 = (2.2 + 1.2 * Pulse) * (0.6 + 0.4 * Fade);		// M4.8: a bar, about half as thick again (the owner)
		Beam.FlameR1 = FClamp(L * 0.006, 4.5, 19.0) * (1.0 + 0.5 * Pulse) * (0.6 + 0.4 * Fade);
		Beam.FlameHeat = Flick * (1.0 + 0.4 * Pulse);
		Beam.FlameSpeed = 900;
		Beam.PeakDensity = 0.9 * Fade;
		if (bEnded)
			Beam.FadeAway(0.35);
	}
	if (Core != None && !Core.bDeleteMe)
	{
		Core.SetLocation(Hand);
		Core.FlameDir = Dir;
		Core.FlameLength = L;
		Core.FlameR0 = 1.3;
		Core.FlameR1 = FClamp(L * 0.0024, 1.8, 7.5);
		Core.FlameHeat = 1.4 * Flick;
		Core.FlameSpeed = 1400;
		Core.PeakDensity = 1.6 * Fade;
		if (bEnded)
			Core.FadeAway(0.25);
	}
	if (Heat != None && !Heat.bDeleteMe)
	{
		Heat.SetLocation(Hand + Dir * FMin(L, 260));
		if (bEnded)
			Heat.Destroy();
	}
	if (Form != None && !Form.bDeleteMe)
	{
		Form.SetFrame(Hand, rotator(Dir), 0.9);
		if (bEnded)
			Form.FadeAway(0.2);
	}
	if (HandLit != None)
	{
		HandLit.SetLocation(Hand);
		HandLit.PeakIntensity = 1.6 * Fade;
	}
	// where it strikes: a cold white light against the wall
	if (Lit == None && !bEnded && T > 0.35)
		Lit = class'CoopLight'.static.Make(self, Hand + Dir * L, 0.92, 0.95, 1.0, 2.2, 420, 50, 0.5, false);
	if (Lit != None)
	{
		Lit.SetLocation(Hand + Dir * (L - 12));
		Lit.PeakIntensity = (2.2 + 2.5 * Pulse) * Fade;
		if (bEnded && Fade <= 0)
		{
			Lit.Destroy();
			Lit = None;
		}
	}
}

simulated function Destroyed()
{
	if (Beam != None)
		Beam.FadeAway(0.2);
	if (Core != None)
		Core.FadeAway(0.15);
	if (Form != None)
		Form.FadeAway(0.15);
	if (Heat != None)
		Heat.Destroy();
	if (Lit != None)
		Lit.Destroy();
	if (HandLit != None)
		HandLit.Destroy();
	if (Role == ROLE_Authority && !bEnded)
		Finish("removed");
	Super.Destroyed();
}

defaultproperties
{
	DrainPerSecond=18.0
	BossBurnPerSecond=120.0
	Reach=3200.0
	DrawType=DT_None
	RemoteRole=ROLE_SimulatedProxy
	bNetTemporary=False
	bAlwaysRelevant=True
	bCollideActors=False
	bCollideWorld=False
	LightType=LT_None
	AmbientSound=Sound'Angreal.AngrealInventoryFireball.LoopFB'
	SoundRadius=40
	SoundVolume=160
	SoundPitch=96
}
