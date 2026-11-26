// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment E).
// Experimental Air weave built purely by subclassing: a ProjectileLauncher that fires
// TestLanceProjectile. No original class is modified; existing art is only referenced.
class WeaveTestLance extends ProjectileLauncher;

function Cast()
{
	Log("WOTMOD-E: WeaveTestLance.Cast by " $ Owner $ " charges=" $ CurCharges $ " netmode=" $ Level.NetMode);
	Super.Cast();
}

function UseCharge()
{
	Super.UseCharge();
	Log("WOTMOD-E: WeaveTestLance.UseCharge -> charges=" $ CurCharges);
}

function Failed()
{
	Log("WOTMOD-E: WeaveTestLance.Failed (charges=" $ CurCharges $ ")");
	Super.Failed();
}

defaultproperties
{
	ProjectileClassName="WoTModE.TestLanceProjectile"
	bElementAir=True
	bCommon=True
	bOffensive=True
	bCombat=True
	RoundsPerMinute=60.000000
	MinInitialCharges=5
	MaxInitialCharges=5
	MaxCharges=10
	Priority=5.000000
	Title="Test Lance (WoTMod experiment)"
	Description="Experimental Air weave from the WoTModE test package."
	InventoryGroup=68
	StatusIcon=Texture'Angreal.Icons.I_Fireball'
	StatusIconFrame=Texture'Angreal.Icons.M_Fireball'
	PickupViewMesh=Mesh'Angreal.AngrealFireballPickup'
	Mesh=Mesh'Angreal.AngrealFireballPickup'
}
