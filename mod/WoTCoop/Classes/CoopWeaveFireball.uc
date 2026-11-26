// Original work for the WheelOfTimeMod project (Milestone 4.7.1).
// "Fireball" (gameplay proposal, not a canonical weave name): the Fire ability's second mode - a ball of fire thrown
// at where the channeler aims (aim assist: the nearest Shadowspawn in sight, as the Lance), bursting on impact. Server-
// authoritative like every weave: validated and paid by ChannelerInfo.TryCast, the projectile (CoopFireballProjectile)
// flies, hits and bursts on the server; clients see its replicated flight and play the visuals locally.
// Input (CoopHUD): a tap of the Fire key throws it, holding the key pours the Fire Stream (CoopWeaveFire, unchanged
// numbers); or the separate Fireball key. Balanced on its own: cheaper and quicker than the stream, less damage in total.
class CoopWeaveFireball extends CoopWeave;

function Effect(ChannelerInfo C)
{
	local Pawn P;
	local vector Hand, X, Y, Z;
	local rotator Aim;
	local CoopFireballProjectile B;

	P = Pawn(Owner);
	if (P == None)
		return;
	Aim = P.ViewRotation;
	GetAxes(Aim, X, Y, Z);
	Hand = P.Location + vect(0,0,1) * P.EyeHeight * 0.75 + X * 30 + Y * 6;
	if (C.LastTarget != None)
		Aim = rotator(C.LastTarget.Location - Hand);
	B = Spawn(class'CoopFireballProjectile', Owner,, Hand, Aim);
	if (B == None)
	{
		Log("WOTMOD-COOP: fireball by " $ C.PlayerName $ " could not be spawned (blocked at the hand)");
		return;
	}
	B.Instigator = P;
	B.BlastDamage = B.default.BlastDamage * C.ElementFactor(ElementMask);
	B.Damage = B.default.Damage * C.ElementFactor(ElementMask);
	Log("WOTMOD-COOP: fireball by " $ C.PlayerName $ " target=" $ (C.LastTarget != None));
}

defaultproperties
{
	HudSlot=8
	PowerCost=16.000000
	ElementMask=4
	Cooldown=2.200000
	Range=3000.000000
	WeaveDamageType=xxFxx
	bElementFire=True
	bOffensive=True
	Title="Fireball"
	Description="Fire: a ball of flame thrown where the channeler aims; it bursts on impact."
	InventoryGroup=77
}
