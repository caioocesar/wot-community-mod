// Original work for the WheelOfTimeMod project (Milestone 1A; visuals Milestone 4).
// Circle Lance projectile: damage scaled by the caster's circle (server side); the Lance of Air's
// look at a larger scale (several channelers' flows behind it).
class CoopCircleLanceProjectile extends CoopLanceProjectile;

simulated function PostBeginPlay()
{
	local ChannelerInfo C;

	Super.PostBeginPlay();
	if (Role != ROLE_Authority || Instigator == None)
		return;
	foreach AllActors(class'ChannelerInfo', C)
		if (C.Owner == Instigator && C.Circle != None)
		{
			Damage = default.Damage * C.Circle.Boost();
			Log("WOTMOD-COOP: circle lance damage=" $ int(Damage) $ " (members=" $ C.Circle.NumMembers $ ")");
		}
}

defaultproperties
{
	Thick=1.7
	DamageType=AxFxx
	Damage=30.000000
	DamageRadius=160.000000
	speed=1500.000000
	MaxSpeed=1500.000000
	MomentumTransfer=12000
	LightBrightness=255
	LightRadius=14
}
