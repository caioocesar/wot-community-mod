// Original work for the WheelOfTimeMod project (Milestone 4.2).
// "Light Orb" (gameplay proposal, not a canonical weave name; woven of Fire and Air): a floating orb
// of the channeler's source that follows them and lights the dark around them. One orb per
// channeler: weaving it while one shines dismisses it (no cost). The orb's rules (duration, death,
// departure) live in CoopLightOrb on the server; its light and threads are simulated per client.
class CoopWeaveOrb extends CoopWeave;

var() float Duration;

function CoopLightOrb MyOrb(ChannelerInfo C)
{
	local CoopLightOrb O;

	foreach AllActors(class'CoopLightOrb', O)
		if (O.Chan == C && !O.bEnded)
			return O;
	return None;
}

// Recast = dismiss: no power, no cooldown change, not a refusal.
function Cast()
{
	local ChannelerInfo C;
	local CoopLightOrb O;

	C = FindChanneler();
	if (C != None)
	{
		O = MyOrb(C);
		if (O != None)
		{
			O.Finish(2, "dismissed");
			CurCharges = MaxCharges;
			return;
		}
	}
	Super.Cast();
}

function Effect(ChannelerInfo C)
{
	local CoopLightOrb O;

	O = Spawn(class'CoopLightOrb', Owner,, Owner.Location + vect(0,0,1) * Pawn(Owner).BaseEyeHeight);
	if (O != None)
		O.Start(C, Pawn(Owner), Duration);
}

defaultproperties
{
	HudSlot=7
	Duration=30.000000
	PowerCost=22.000000
	ElementMask=5
	Cooldown=20.000000
	WeaveDamageType=xxxxx
	bElementFire=True
	bElementAir=True
	Title="Light Orb"
	Description="Fire and Air: a floating orb of the Source that follows you and lights the dark. Weave again to dismiss it."
	InventoryGroup=76
}
