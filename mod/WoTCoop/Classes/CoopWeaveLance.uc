// Original work for the WheelOfTimeMod project (Milestone 1A).
// "Lance of Air": a single-channeler weave paid with the caster's own power (not charges).
// Casting is validated server-side by ChannelerInfo.TryCast (source, life, exhaustion, link).
class CoopWeaveLance extends ProjectileLauncher;

var() float PowerCost;
var() int ElementMask;		// ChannelerInfo EL_* bits
var() bool bCircleWeave;
var() int HudSlot;		// M4: HUD ability slot (ChannelerInfo.SlotOf order)

function ChannelerInfo FindChanneler()
{
	local ChannelerInfo C;

	foreach AllActors(class'ChannelerInfo', C)
		if (C.Owner == Owner)
			return C;
	return None;
}

function Cast()
{
	local ChannelerInfo C;
	local string Why;

	C = FindChanneler();
	if (C == None)
		Why = "no channeler state";
	else if (Level.TimeSeconds < NextCastTime)
		Why = "the weave is not ready yet";	// checked before paying: no power lost
	else if (C.TryCast(PowerCost, ElementMask, bCircleWeave, Why))
	{
		Super.Cast();
		C.NoteCast(HudSlot);
		LaunchFx(C);
		CurCharges = MaxCharges;	// the One Power, not charges, limits casting
		return;
	}
	if (C != None && Why == "the weave is not ready yet")
		Log("WOTMOD-COOP: " $ Title $ " by " $ C.PlayerName $ " not ready (no power spent)");
	if (C != None)
		C.NoteRefusal(HudSlot, Why);
	if (PlayerPawn(Owner) != None)
		PlayerPawn(Owner).ClientMessage(Title $ ": " $ Why);
	Failed();
}

// M4: the visible gathering and launch of the weave (one replicated event, see CoopFxEvent).
function LaunchFx(ChannelerInfo C)
{
	local Pawn P;
	local vector Hand, Aim;

	P = Pawn(Owner);
	if (P == None)
		return;
	Hand = P.Location + vect(0,0,1) * P.EyeHeight * 0.6 + vector(P.ViewRotation) * 34;
	if (C.LastTarget != None)
		Aim = C.LastTarget.Location;
	else
		Aim = Hand + vector(P.ViewRotation) * 1200;
	if (bCircleWeave)
		class'CoopFxEvent'.static.Send(self, 14, C.Source, Hand, Aim, 1.6);
	else
		class'CoopFxEvent'.static.Send(self, 1, C.Source, Hand, Aim, 1.0);
}

defaultproperties
{
	PowerCost=12.000000
	ElementMask=1
	ProjectileClassName="WoTCoop.CoopLanceProjectile"
	bElementAir=True
	bCommon=True
	bOffensive=True
	bCombat=True
	RoundsPerMinute=90.000000
	MinInitialCharges=99
	MaxInitialCharges=99
	MaxCharges=99
	Priority=5.000000
	Title="Lance of Air"
	Description="Woven by one channeler from Air; paid with their own strength in the Power."
	InventoryGroup=69
	StatusIcon=Texture'Angreal.Icons.I_Fireball'
	StatusIconFrame=Texture'Angreal.Icons.M_Fireball'
	PickupViewMesh=Mesh'Angreal.AngrealFireballPickup'
	Mesh=Mesh'Angreal.AngrealFireballPickup'
}
