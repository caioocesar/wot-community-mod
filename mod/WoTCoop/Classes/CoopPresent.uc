// Original work for the WheelOfTimeMod project (Milestone 4.6.1).
// Presentation context of a weave: one authoritative gameplay event (the cast counter, a replicated effect event, a
// replicated weave actor) is shown differently to the caster in first person and to everybody else - same outcome,
// same timing, different composition (docs/research/FIRST_PERSON_VFX.md).
//
// Owner review of M4.6: the effects "look strange, especially in first person". The causes (measured on the M4.6
// captures): formations 22 units ahead of the eye with ribbons wider than the screen near the camera; the Air
// Shield's lattice drawn round the body, i.e. round the camera; the Bind's thread starting under the camera and
// slashing across the view; helices seen end-on reading as springs; patterns locked to the view.
// The first-person rules here: a weave forms at a focus below the crosshair (Focus), from two hands just below the
// edges of the view, follows the view with a short lag (it has weight, it is not a HUD element), and anything that
// travels from the caster starts at that focus, never at the camera. Third person: the focus is in front of the
// chest, the hands at the sides of the body (the character's own casting pose).
class CoopPresent extends Object;

// first-person focus, relative to the eye along the view axes (units): ahead, right, up
const FP_AHEAD = 44.0;
const FP_UP = -7.0;

// The local player watching through their own eyes (first person).
static function bool LocalFirstPerson(Pawn P)
{
	local PlayerPawn PP;

	PP = PlayerPawn(P);
	return PP != None && Viewport(PP.Player) != None && !PP.bBehindView && PP.ViewTarget == None;
}

// The local first-person player if an event at At is theirs (it started at their own body), else None.
static function PlayerPawn LocalCasterAt(Actor Ctx, vector At)
{
	local PlayerPawn P;

	foreach Ctx.AllActors(class'PlayerPawn', P)
		if (Viewport(P.Player) != None)
			break;
	if (P == None || !LocalFirstPerson(P))
		return None;
	if (VSize(At - P.Location) > P.CollisionRadius + P.CollisionHeight + 60)
		return None;
	return P;
}

static function rotator ViewOf(Pawn P)
{
	if (PlayerPawn(P) != None && Viewport(PlayerPawn(P).Player) != None)
		return PlayerPawn(P).ViewRotation;
	return P.ViewRotation;
}

static function vector Eye(Pawn P)
{
	return P.Location + vect(0,0,1) * P.EyeHeight;
}

// Where a weave forms in first person: below the crosshair, close enough to read, clear of the aim. Side shifts it
// towards the right hand (a weave that pours from one hand: the Fire Stream).
static function vector FocusFP(Pawn P, rotator R, optional float Side, optional float Down)
{
	local vector X, Y, Z;

	GetAxes(R, X, Y, Z);
	return Eye(P) + X * FP_AHEAD + Y * Side + Z * (FP_UP - Down);
}

// Where a weave forms seen from outside: ahead of the right shoulder, at chest height - in front of the body, but not
// hidden by it for a camera behind and to the right of the caster (third person).
static function vector FocusTP(Pawn P, rotator R)
{
	local vector X, Y, Z;

	R.Pitch = 0;
	R.Roll = 0;
	GetAxes(R, X, Y, Z);
	return P.Location + vect(0,0,1) * P.EyeHeight * 0.45 + X * (P.CollisionRadius + 12) + Y * 14;
}

// The view rotation eased towards Want: a formation follows the view with a short lag instead of being pinned to the
// screen (Rate: 1/s; ~14 = it catches up in about a tenth of a second).
static function rotator Ease(rotator Cur, rotator Want, float DeltaTime, float Rate)
{
	local float K;

	K = FMin(1.0, DeltaTime * Rate);
	Cur.Yaw += int(float(((Want.Yaw - Cur.Yaw + 32768) & 65535) - 32768) * K);
	Cur.Pitch += int(float(((Want.Pitch - Cur.Pitch + 32768) & 65535) - 32768) * K);
	Cur.Roll = 0;
	return Cur;
}
