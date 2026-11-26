// Original work for the WheelOfTimeMod project (Milestone 2, Track B3).
// Base class of the non-projectile weaves. Same rules as the Lance (CoopWeaveLance): validated and
// paid by ChannelerInfo.TryCast on the server (source, life, exhaustion, link), but with an own
// cooldown and a server-side Effect(). Requirements that do not cost power (cooldown, a target in
// sight) are checked before paying, so a refused cast never spends power.
// Names and numbers are gameplay proposals, not canonical weaves (docs/architecture).
class CoopWeave extends AngrealInventory abstract;

var() float PowerCost;
var() int ElementMask;		// ChannelerInfo EL_* bits
var() float Cooldown;		// seconds
var() float Range;		// units (0 = not ranged)
var() name WeaveDamageType;	// WoT element code: A W F E S positions, x = unused
var float NextReady;
var() int HudSlot;		// M4: HUD ability slot (ChannelerInfo.SlotOf order)

function ChannelerInfo FindChanneler()
{
	local ChannelerInfo C;

	foreach AllActors(class'ChannelerInfo', C)
		if (C.Owner == Owner)
			return C;
	return None;
}

// Checks that cost nothing; Why explains a refusal.
function bool CanWeave(ChannelerInfo C, out string Why)
{
	return true;
}

function Effect(ChannelerInfo C);

function Cast()
{
	local ChannelerInfo C;
	local string Why;

	C = FindChanneler();
	if (C == None)
		Why = "no channeler state";
	else if (Level.TimeSeconds < NextReady)
		Why = "the weave is not ready yet";
	else if (CanWeave(C, Why) && C.TryCast(PowerCost, ElementMask, false, Why))
	{
		NextReady = Level.TimeSeconds + Cooldown * C.CooldownFactor();	// M4.8: Quick Hands
		CurCharges = MaxCharges;	// the One Power, not charges, limits casting
		Effect(C);
		C.NoteCast(HudSlot);
		return;
	}
	if (C != None)
	{
		Log("WOTMOD-COOP: " $ Title $ " by " $ C.PlayerName $ " refused: " $ Why);
		C.NoteRefusal(HudSlot, Why);
	}
	if (PlayerPawn(Owner) != None)
		PlayerPawn(Owner).ClientMessage(Title $ ": " $ Why);
	Failed();
}

function UnCast()
{
}

// Cosmetic effect by class name (WoT's own particle classes; nothing is copied).
function Actor SpawnFx(string ClassName, vector Loc, optional rotator Rot)
{
	local class<Actor> FxClass;

	FxClass = class<Actor>(DynamicLoadObject(ClassName, class'Class'));
	if (FxClass == None)
		return None;
	return Spawn(FxClass, Owner,, Loc, Rot);
}

defaultproperties
{
	bCommon=True
	bCombat=True
	MinInitialCharges=99
	MaxInitialCharges=99
	MaxCharges=99
	Priority=5.000000
	StatusIcon=Texture'Angreal.Icons.I_Fireball'
	StatusIconFrame=Texture'Angreal.Icons.M_Fireball'
	PickupViewMesh=Mesh'Angreal.AngrealFireballPickup'
	Mesh=Mesh'Angreal.AngrealFireballPickup'
}
