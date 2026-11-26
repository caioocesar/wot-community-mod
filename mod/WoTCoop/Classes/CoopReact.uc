// Original work for the WheelOfTimeMod project (Milestone 4.7.1).
// Hit reactions of the Shadowspawn to the weaves (server-authoritative; docs/research/COMBAT_FEEDBACK_M471.md). The
// game's own AI still plays its pain animations from the damage events; this adds what the owner missed - the blow is
// felt: a push in the direction of the weave (scaled by the body's mass, so a Myrddraal is moved less than a Trolloc),
// and on strong blows a short stagger (the pawn's ground speed cut for a fraction of a second, its own animation and
// AI untouched). No stun-lock: after a stagger the Shadowspawn recovers and is immune to staggering for RecoverSeconds;
// pushes inside that window are reduced. Clients see dust and a pressure ring through one CoopFxEvent (FX_KNOCK).
// One CoopReact per pawn (owner = the pawn), created on its first reaction; it restores the speed and lives with it.
class CoopReact extends Info;

const RECOVER_SECONDS = 1.3;

var Pawn Victim;
var float StaggerUntil, ImmuneUntil, SavedGroundSpeed, SavedAirSpeed;
var bool bStaggered;
var int Pushes, Staggers, Resisted;

// Push a Shadowspawn (never a player, never the dead). Dir: direction of the blow; Speed/Lift: velocity added at
// mass 100 (units/s); Stagger: seconds of slowed movement (0 = none). Returns true when it staggered.
static function bool Push(Pawn Victim, vector Dir, float Speed, float Lift, float Stagger, optional byte Source)
{
	local CoopReact R;
	local float K;
	local bool bStag;

	if (Victim == None || Victim.bDeleteMe || Victim.Health <= 0 || PlayerPawn(Victim) != None || Victim.Role < ROLE_Authority)
		return false;
	foreach Victim.ChildActors(class'CoopReact', R)
		break;
	if (R == None)
	{
		R = Victim.Spawn(class'CoopReact', Victim);
		if (R == None)
			return false;
		R.Victim = Victim;
	}
	K = FClamp(100.0 / FMax(Victim.Mass, 1.0), 0.35, 1.4);	// heavier bodies are moved less
	if (Victim.Level.TimeSeconds < R.ImmuneUntil)
	{
		K *= 0.35;					// recovering: the blow still lands, but barely moves it
		R.Resisted++;
		Stagger = 0;
	}
	Dir = Normal(Dir * vect(1,1,0));
	if (VSize(Dir) < 0.1)
		Dir = vect(1,0,0);
	Victim.AddVelocity(Dir * Speed * K + vect(0,0,1) * Lift * K);
	R.Pushes++;
	if (Stagger > 0)
	{
		bStag = true;
		if (!R.bStaggered)
		{
			R.SavedGroundSpeed = Victim.GroundSpeed;
			R.SavedAirSpeed = Victim.AirSpeed;
			Victim.GroundSpeed = R.SavedGroundSpeed * 0.25;
			Victim.AirSpeed = R.SavedAirSpeed * 0.25;
			R.bStaggered = true;
		}
		R.StaggerUntil = Victim.Level.TimeSeconds + Stagger;
		R.ImmuneUntil = R.StaggerUntil + RECOVER_SECONDS;
		R.Staggers++;
	}
	class'CoopFxEvent'.static.Send(R, 24, Source, Victim.Location, Dir, FClamp(Speed / 300.0, 0.6, 1.6));
	return bStag;
}

function Tick(float DeltaTime)
{
	if (Victim == None || Victim.bDeleteMe)
	{
		Destroy();
		return;
	}
	if (bStaggered && (Level.TimeSeconds >= StaggerUntil || Victim.Health <= 0))
		Recover();
}

function Recover()
{
	if (!bStaggered)
		return;
	bStaggered = false;
	if (Victim != None && !Victim.bDeleteMe)
	{
		Victim.GroundSpeed = SavedGroundSpeed;
		Victim.AirSpeed = SavedAirSpeed;
	}
}

function Destroyed()
{
	Recover();
	Super.Destroyed();
}

defaultproperties
{
	RemoteRole=ROLE_None
}
