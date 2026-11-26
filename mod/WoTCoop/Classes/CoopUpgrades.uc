// Original work for the WheelOfTimeMod project (Milestone 4.8).
// Temporary in-run upgrades of Cooperative Survival 2.0 (docs/research/SURVIVAL_2_M48.md): one table of data rows - what
// each upgrade changes, by how much per stack, how many stacks at most - read by ChannelerInfo (the server applies them,
// clients only show them). Nothing here outlives a match. Caps keep every combination bounded: no free weaves (cost at
// least 70 %), no endless shields or binds (+40 % at most), cooldowns at least 80 %, regeneration and capacity limited.
// Names are descriptive gameplay terms, not canonical abilities.
class CoopUpgrades extends Object;

const NUP = 12;

// effects (Kind)
const UK_CAPACITY = 1;		// + Amount Power capacity
const UK_REGEN = 2;		// regeneration x (1 + Amount)
const UK_COST = 3;		// every weave's cost x (1 - Amount)
const UK_ELEMENT = 4;		// the weaves of Element (ChannelerInfo EL_* bit) x (1 + Amount) strength
const UK_SHIELD = 5;		// Air Shield and Spirit Ward duration x (1 + Amount)
const UK_CIRCLE = 6;		// a circle member gives the leader x (1 + Amount)
const UK_COOLDOWN = 7;		// cooldowns x (1 - Amount)
const UK_BIND = 8;		// Water Bind duration x (1 + Amount)
const UK_LIGHT = 9;		// utility: the Light Orb lasts x (1 + Amount) and a weave's signature fades faster

var string Names[12], Descs[12];
var byte Kinds[12], MaxStacks[12], Elements[12], Categories[12];
var float Amounts[12];
var string CategoryNames[8];

static function int Count()
{
	return NUP;
}

static function string Title(int i)
{
	if (i < 0 || i >= NUP)
		return "";
	return default.Names[i];
}

static function string Desc(int i)
{
	if (i < 0 || i >= NUP)
		return "";
	return default.Descs[i];
}

static function string Category(int i)
{
	if (i < 0 || i >= NUP)
		return "";
	return default.CategoryNames[default.Categories[i]];
}

// The cap of a kind's total over every stack (ChannelerInfo.UpgradeTotal sums the stacks).
static function float Cap(int Kind)
{
	switch (Kind)
	{
		case UK_COST: return 0.30;
		case UK_COOLDOWN: return 0.20;
		case UK_REGEN: return 0.75;
		case UK_CAPACITY: return 40;
		case UK_SHIELD: return 0.40;
		case UK_BIND: return 0.40;
		case UK_ELEMENT: return 0.30;
		case UK_CIRCLE: return 0.30;
		case UK_LIGHT: return 0.50;
	}
	return 0;
}

defaultproperties
{
	CategoryNames(0)="Power Capacity"
	CategoryNames(1)="Recovery"
	CategoryNames(2)="Weaving Efficiency"
	CategoryNames(3)="Defensive Channeling"
	CategoryNames(4)="Elemental Affinity"
	CategoryNames(5)="Circle Synergy"
	CategoryNames(6)="Utility"
	Names(0)="Deeper Well"
	Descs(0)="+15 Power you can hold (up to 2 times)."
	Kinds(0)=1
	Amounts(0)=15
	MaxStacks(0)=2
	Categories(0)=0
	Names(1)="Steady Breath"
	Descs(1)="Your Power returns 25% faster (up to 3 times)."
	Kinds(1)=2
	Amounts(1)=0.25
	MaxStacks(1)=3
	Categories(1)=1
	Names(2)="Economy of Flows"
	Descs(2)="Every weave costs 10% less (up to 3 times; never below 70%)."
	Kinds(2)=3
	Amounts(2)=0.10
	MaxStacks(2)=3
	Categories(2)=2
	Names(3)="Quick Hands"
	Descs(3)="Weaves are ready 10% sooner (up to 2 times)."
	Kinds(3)=7
	Amounts(3)=0.10
	MaxStacks(3)=2
	Categories(3)=2
	Names(4)="Enduring Wards"
	Descs(4)="Air Shield and Spirit Ward last 20% longer (up to 2 times)."
	Kinds(4)=5
	Amounts(4)=0.20
	MaxStacks(4)=2
	Categories(4)=3
	Names(5)="Air Affinity"
	Descs(5)="Weaves of Air strike 15% harder (up to 2 times)."
	Kinds(5)=4
	Amounts(5)=0.15
	MaxStacks(5)=2
	Elements(5)=1
	Categories(5)=4
	Names(6)="Fire Affinity"
	Descs(6)="Weaves of Fire burn 15% hotter (up to 2 times)."
	Kinds(6)=4
	Amounts(6)=0.15
	MaxStacks(6)=2
	Elements(6)=4
	Categories(6)=4
	Names(7)="Earth Affinity"
	Descs(7)="Weaves of Earth heave 15% harder (up to 2 times)."
	Kinds(7)=4
	Amounts(7)=0.15
	MaxStacks(7)=2
	Elements(7)=8
	Categories(7)=4
	Names(8)="Water Affinity"
	Descs(8)="Water Bind holds 20% longer (up to 2 times)."
	Kinds(8)=8
	Amounts(8)=0.20
	MaxStacks(8)=2
	Elements(8)=2
	Categories(8)=4
	Names(9)="Spirit Affinity"
	Descs(9)="Weaves of Spirit heal and sear 15% more (up to 2 times)."
	Kinds(9)=4
	Amounts(9)=0.15
	MaxStacks(9)=2
	Elements(9)=16
	Categories(9)=4
	Names(10)="Bonded Flows"
	Descs(10)="Linked in a circle, you give the leader 15% more (up to 2 times)."
	Kinds(10)=6
	Amounts(10)=0.15
	MaxStacks(10)=2
	Categories(10)=5
	Names(11)="Quiet Channeling"
	Descs(11)="Your weaves are sensed for less time; the Light Orb lasts 25% longer (up to 2 times)."
	Kinds(11)=9
	Amounts(11)=0.25
	MaxStacks(11)=2
	Categories(11)=6
}
