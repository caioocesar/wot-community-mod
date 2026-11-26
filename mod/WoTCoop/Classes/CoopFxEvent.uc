// Original work for the WheelOfTimeMod project (Milestone 4, Track B8).
// The network side of a weave effect: the server spawns one short-lived event (sent once, like
// UE1's other bNetTemporary effects) carrying what happened and where; every client turns it into
// a locally simulated CoopFx burst. No particle is replicated individually, and the event follows
// the server's decision (the weave was really cast / really hit).
class CoopFxEvent extends Effects;

var byte Kind, Source;
var vector EndLoc;
var float FxScale;
var bool bFired;

replication
{
	reliable if (Role == ROLE_Authority)
		Kind, Source, EndLoc, FxScale;
}

// Server: announce an effect at Loc (EndLoc: target point, or for the shockwave its radius in X).
static function Send(Actor Spawner, byte InKind, byte InSource, vector Loc, optional vector InEnd, optional float InScale)
{
	local CoopFxEvent E;

	E = Spawner.Spawn(class'CoopFxEvent', Spawner.Owner,, Loc);
	if (E == None)
		return;
	E.Kind = InKind;
	E.Source = InSource;
	E.EndLoc = InEnd;
	E.FxScale = InScale;
	if (Spawner.Level.NetMode != NM_DedicatedServer)
		E.Play();
}

simulated function Play()
{
	local CoopFx F;

	if (bFired || Level.NetMode == NM_DedicatedServer)
		return;
	bFired = true;
	F = Spawn(class'CoopFx', Owner,, Location);
	if (F != None)
		F.Setup(Kind, Source, EndLoc, FxScale);
}

// Clients: the replicated values arrive with the actor; play on the first tick.
simulated function Tick(float DeltaTime)
{
	if (Role < ROLE_Authority && Kind != 0)
		Play();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_SimulatedProxy
	bNetTemporary=True
	bAlwaysRelevant=True
	LifeSpan=1.0
	bCollideActors=False
	bCollideWorld=False
}
