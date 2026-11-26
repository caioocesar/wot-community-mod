// Original work for the WheelOfTimeMod project (Milestone 1A).
// Circle weave (Air + Fire): only the circle leader can direct it; every member pays a share
// and the projectile is boosted by the circle size (see CoopCircle).
class CoopCircleLance extends CoopWeaveLance;

defaultproperties
{
	HudSlot=4
	PowerCost=30.000000
	ElementMask=5
	bCircleWeave=True
	ProjectileClassName="WoTCoop.CoopCircleLanceProjectile"
	bElementFire=True
	RoundsPerMinute=60.000000
	Title="Circle Lance"
	Description="Air and Fire directed by a circle's leader with the strength of every linked channeler."
	InventoryGroup=70
}
