// Original work for the WheelOfTimeMod project (Milestone 2, Track B3).
// "Water Bind" (gameplay proposal): flows of Water hold the nearest visible Shadowspawn - it is
// slowed to a crawl for Duration seconds (crowd control, no damage). Needs a target in sight
// within Range; a cast without one is refused before any power is spent.
class CoopWeaveBind extends CoopWeave;

var() float Duration, SpeedFactor;
var Pawn Target;

function bool CanWeave(ChannelerInfo C, out string Why)
{
	Target = CoopGame(Level.Game).FindTarget(Pawn(Owner), Range);
	if (Target == None)
		Why = "no Shadowspawn in sight";
	return Target != None;
}

function Effect(ChannelerInfo C)
{
	local CoopBindEffect B;

	foreach AllActors(class'CoopBindEffect', B)
		if (B.Owner == Target)
		{
			B.Refresh(Duration);	// binding again extends, it does not stack
			Log("WOTMOD-COOP: bind by " $ C.PlayerName $ " refreshed on " $ Target);
			return;
		}
	B = Spawn(class'CoopBindEffect', Target,, Target.Location);
	B.Bind(Target, Duration * C.ElementFactor(ElementMask) * (1.0 + C.UpgradeTotal(8)), SpeedFactor, C.PlayerName);	// M4.8: Water Affinity
	B.CasterSource = C.Source;
	class'CoopFxEvent'.static.Send(self, 8, C.Source, Owner.Location + vect(0,0,1) * Pawn(Owner).EyeHeight * 0.6, Target.Location);
}

defaultproperties
{
	HudSlot=3
	Duration=4.000000
	SpeedFactor=0.150000
	PowerCost=18.000000
	ElementMask=2
	Cooldown=5.000000
	Range=1600.000000
	WeaveDamageType=xWxxx
	bElementWater=True
	bOffensive=True
	Title="Water Bind"
	Description="Water: flows of the Power hold a Shadowspawn, slowing it to a crawl for a few seconds."
	InventoryGroup=72
}
