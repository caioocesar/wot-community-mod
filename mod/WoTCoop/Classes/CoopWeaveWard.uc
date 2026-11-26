// Original work for the WheelOfTimeMod project (Milestone 4.1, Track B5).
// "Spirit Ward" (gameplay proposal, not a canonical weave name): a ring of woven Spirit laid on
// the ground at the channeler's feet for Duration seconds. Unlike the Air Shield (personal, turns
// aside mostly ranged blows) the ward protects a place and everyone in it: defenders inside take
// less damage of every kind and slowly recover, Shadowspawn inside are seared. One ward per
// channeler; weaving a new one unravels the old. The rules live in CoopWard (server).
class CoopWeaveWard extends CoopWeave;

var() float Duration, WardRadius;

function Effect(ChannelerInfo C)
{
	local CoopWard W;
	local vector HitLoc, HitNorm, Feet;

	foreach AllActors(class'CoopWard', W)
		if (W.Chan == C && !W.bEnded)
			W.Finish("replaced");
	Feet = Owner.Location - vect(0,0,1) * Pawn(Owner).CollisionHeight;
	if (Trace(HitLoc, HitNorm, Owner.Location - vect(0,0,400), Owner.Location, false) != None)
		Feet = HitLoc;
	W = Spawn(class'CoopWard', Owner,, Feet + vect(0,0,4));
	if (W != None)
		W.Start(C, Duration * C.ElementFactor(ElementMask) * (1.0 + C.UpgradeTotal(5)), WardRadius);	// M4.8: Enduring Wards
	class'CoopFxEvent'.static.Send(self, 17, C.Source, Feet + vect(0,0,4), vect(1,0,0) * WardRadius);
}

defaultproperties
{
	HudSlot=6
	Duration=9.000000
	WardRadius=300.000000
	PowerCost=30.000000
	ElementMask=16
	Cooldown=16.000000
	WeaveDamageType=xxxxS
	bElementSpirit=True
	bDefensive=True
	Title="Spirit Ward"
	Description="Spirit: a woven ring on the ground; defenders inside are shielded and recover, Shadowspawn are seared."
	InventoryGroup=75
}
