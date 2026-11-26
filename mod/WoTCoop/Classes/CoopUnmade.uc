// Original work for the WheelOfTimeMod project (Milestone 4.7.3).
// A Shadowspawn unmade by Balefire. Server-authoritative and immediate for the rules: its health goes to zero, the kill is
// recorded the usual way (CoopGame.Killed: counts, attribution, waves, objectives), it stops fighting (no collision, no
// physics, no AI) - and it is not left as a corpse. M4.8 (the owner: the target must glow strongly before it vanishes, a
// visible flash): for 0.42 s the whole body kindles into a white-hot silhouette (every skin replaced by an original white-hot
// texture, unlit, additive, brighter and brighter), then it swells into a short flash and is gone (0.2 s); the engine
// replicates these display properties to every client. Every client also sees a light that rises with the kindling and
// peaks with the flash, and a column of white fire at the spot (one CoopFxEvent). No death animation, no blood. One CoopUnmade per body: a second hit is ignored.
// The book's consequence (the target's thread burned back through the Pattern) is deliberately not simulated.
class CoopUnmade extends Info;

#exec TEXTURE IMPORT NAME=Incandescent FILE=Textures\wotcoop_fx_incandescent.bmp GROUP=Fx MIPS=ON

const KINDLE = 0.42;
const FLASH = 0.2;

var Pawn Victim;
var float Age;

static function bool Unmake(Pawn P, Pawn By, byte Source)
{
	local CoopUnmade U;
	local int i;

	if (P == None || P.bDeleteMe || P.Health <= 0 || PlayerPawn(P) != None)
		return false;
	foreach P.ChildActors(class'CoopUnmade', U)
		return false;				// already being unmade
	U = P.Spawn(class'CoopUnmade', P);
	if (U == None)
		return false;
	U.Victim = P;
	P.Health = 0;
	if (P.Level.Game != None)
		P.Level.Game.Killed(By, P, 'Balefire');		// the usual accounting: kills, attribution, the wave's counter
	P.SetCollision(false, false, false);
	P.Velocity = vect(0,0,0);
	P.Acceleration = vect(0,0,0);
	P.SetPhysics(PHYS_None);
	P.GotoState('');
	P.AmbientSound = None;
	P.bUnlit = true;
	P.Style = STY_Translucent;
	P.ScaleGlow = 1.2;
	P.AmbientGlow = 255;
	P.Skin = Texture'WoTCoop.Fx.Incandescent';
	for (i = 0; i < 8; i++)
		P.MultiSkins[i] = Texture'WoTCoop.Fx.Incandescent';
	class'CoopFxEvent'.static.Send(U, 26, Source, P.Location, vect(1,0,0) * P.CollisionHeight, 1.0);	// FX_UNMADE
	return true;
}

function Tick(float DeltaTime)
{
	local float K;

	Age += DeltaTime;
	if (Victim == None || Victim.bDeleteMe)
	{
		Destroy();
		return;
	}
	if (Age < KINDLE)
	{
		// kindling: brighter and brighter, a slight swell
		K = Age / KINDLE;
		Victim.ScaleGlow = 1.2 + 6.8 * K * K;
		Victim.Fatness = Clamp(128 + int(14 * K), 0, 255);
	}
	else
	{
		// the flash: it swells into the light and is gone
		K = FMin(1.0, (Age - KINDLE) / FLASH);
		Victim.ScaleGlow = 8.0 * (1.0 - K);
		Victim.Fatness = Clamp(142 + int(70 * K), 0, 255);
	}
	if (Age >= KINDLE + FLASH)
	{
		Victim.Destroy();
		Destroy();
	}
}

defaultproperties
{
	RemoteRole=ROLE_None
}
