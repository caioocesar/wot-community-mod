// Original work for the WheelOfTimeMod project (Milestone 2, Track B3).
// "Earth Shockwave" (gameplay proposal): the ground heaves around the caster - area damage with
// fall-off and knockback for every Shadowspawn within Range. Earth; the caster's Earth affinity
// scales the damage (and, as for every weave, the cost).
class CoopWeaveShockwave extends CoopWeave;

var() float Damage, Knockback;

function Effect(ChannelerInfo C)
{
	local Pawn P;
	local vector Dir;
	local float D, Dmg;
	local int Hits;

	SpawnFx("ParticleSystems.CrackDecal", Owner.Location - vect(0,0,1) * Owner.CollisionHeight, rot(16384,0,0));
	// M4: the ground-propagating ring, thrown stones and the source flash (CoopFx)
	class'CoopFxEvent'.static.Send(self, 6, C.Source, Owner.Location - vect(0,0,1) * Owner.CollisionHeight * 0.85, vect(1,0,0) * Range);
	foreach RadiusActors(class'Pawn', P, Range, Owner.Location)
		if (P != Owner && PlayerPawn(P) == None && P.Health > 0)
		{
			Dir = P.Location - Owner.Location;
			D = VSize(Dir);
			Dmg = Damage * C.ElementFactor(ElementMask) * (1.0 - 0.5 * D / Range);
			P.TakeDamage(int(Dmg), Pawn(Owner), P.Location, Normal(Dir) * Knockback + vect(0,0,0.5) * Knockback, WeaveDamageType);
			// M4.7.1: the heave is felt - thrown back and up, a brief stagger (stronger close in; CoopReact prevents stun-lock)
			if (P.Health > 0)
				class'CoopReact'.static.Push(P, Dir, 460 * (1.0 - 0.45 * D / Range), 280, 0.65 * (1.0 - 0.4 * D / Range), C.Source);
			Hits++;
			class'CoopFxEvent'.static.Send(self, 7, C.Source, P.Location);
		}
	Log("WOTMOD-COOP: shockwave by " $ C.PlayerName $ " hit " $ Hits $ " within " $ int(Range));
}

defaultproperties
{
	HudSlot=2
	Damage=40.000000
	Knockback=45000.000000
	PowerCost=24.000000
	ElementMask=8
	Cooldown=4.000000
	Range=450.000000
	WeaveDamageType=xxxEx
	bElementEarth=True
	bOffensive=True
	Title="Earth Shockwave"
	Description="Earth: the ground heaves around the channeler, hurting and throwing back nearby Shadowspawn."
	InventoryGroup=71
}
