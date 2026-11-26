// Original work for the WheelOfTimeMod project (Milestone 2, Track B3).
// "Air Shield" (gameplay proposal): hardened Air around the caster for Duration seconds. Ranged
// attacks (projectiles, attackers farther than MeleeRange) lose most of their damage, blows in
// melee a little. Applied in CoopGame.ReduceDamage through ChannelerInfo.ShieldUntil.
class CoopWeaveShield extends CoopWeave;

var() float Duration;

function Effect(ChannelerInfo C)
{
	C.RaiseShield(Duration * C.ElementFactor(ElementMask));
	class'CoopFxEvent'.static.Send(self, 3, C.Source, Owner.Location);
	// M3.3: the visual is CoopAirShieldFx (spawned on every client from ShieldUntil); the old
	// cyan sprayer read as "blue magic" and is no longer used.
}

defaultproperties
{
	HudSlot=1
	Duration=6.000000
	PowerCost=20.000000
	ElementMask=1
	Cooldown=10.000000
	WeaveDamageType=Axxxx
	bElementAir=True
	bDefensive=True
	Title="Air Shield"
	Description="Air: a hardened barrier around the channeler that turns aside most ranged attacks."
	InventoryGroup=73
}
