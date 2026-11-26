// Original work for the WheelOfTimeMod project (Milestone 4.1, Track B5).
// "Fire Stream" (gameplay proposal, not a canonical weave name): a sustained cone of Fire poured
// from the channeler's hands for Duration seconds. It follows where the channeler looks, burns
// every Shadowspawn in the cone that is in sight (CoopFireStream, server side) and stops at once
// when the channeler falls, releases the Source, is exhausted or linked under another leader.
// Pressing the key again while it pours ends it early (no refund). Paid once, at the start.
class CoopWeaveFire extends CoopWeave;

var() float Duration, DamagePerTick, TickSeconds, ConeCos;
var CoopFireStream Stream;

function Cast()
{
	// a second press ends the stream instead of being refused as "not ready"
	if (Stream != None && !Stream.bDeleteMe)
	{
		Stream.Finish("ended by the channeler");
		Stream = None;
		return;
	}
	Super.Cast();
}

function Effect(ChannelerInfo C)
{
	Stream = Spawn(class'CoopFireStream', Owner,, Owner.Location);
	if (Stream == None)
		return;
	Stream.Start(C, Pawn(Owner), Duration, DamagePerTick * C.ElementFactor(ElementMask), TickSeconds, Range, ConeCos,
		WeaveDamageType);
	class'CoopFxEvent'.static.Send(self, 15, C.Source, Owner.Location + vect(0,0,1) * Pawn(Owner).EyeHeight * 0.6,
		Owner.Location + vector(Pawn(Owner).ViewRotation) * Range);
}

defaultproperties
{
	HudSlot=5
	Duration=2.400000
	DamagePerTick=9.000000
	TickSeconds=0.200000
	ConeCos=0.880000
	PowerCost=28.000000
	ElementMask=4
	Cooldown=7.000000
	Range=760.000000
	WeaveDamageType=xxFxx
	bElementFire=True
	bOffensive=True
	Title="Fire Stream"
	Description="Fire: a sustained cone of flame poured from the hands; it follows the channeler's aim."
	InventoryGroup=74
}
