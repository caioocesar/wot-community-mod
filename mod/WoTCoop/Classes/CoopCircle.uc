// Original work for the WheelOfTimeMod project (Milestone 1A, linking prototype).
// A circle of linked channelers. Server-authoritative; replicated for HUDs.
//
// Rules implemented (lore summary in docs/architecture/channeling-and-circles.md):
//   - a link is formed by a woman (she leads at first); men cannot form a link on their own;
//   - two or more channelers; at least one woman;
//   - men may not outnumber women (one man with one woman is allowed);
//   - prototype cap: 13 members (the women-only limit; larger mixed circles come later);
//   - the leader directs all flows: members cannot weave alone while linked;
//   - leaving, death or disconnection of a member removes them; if the leader goes, or the
//     remaining composition is no longer valid, the circle dissolves.
// Shared weave: the cost is split between members in proportion to their remaining power;
// the effect is boosted by the circle size (gameplay adaptation).
// Milestone 2 (gameplay adaptations, not canon): members must stay within LINK_RANGE of the
// leader (3 s grace), a channeler who leaves (or drifts out of range) waits RELINK_SECONDS before linking again, the
// leader can pass the lead to another member, and a circle torn by the leader's death leaves
// its members briefly exhausted (backlash). Linked members glow (CoopGlow).
class CoopCircle extends Info;

const MAX_MEMBERS = 13;
const LINK_RANGE = 1600.0;
const RANGE_GRACE = 3.0;
const BACKLASH_SECONDS = 2.5;
const RELINK_SECONDS = 3.0;

var ChannelerInfo Leader;
var ChannelerInfo Members[13];
var int NumMembers, Women, Men;
var int SharedCasts;
var string LastChange;
var float OutOfRangeSince[13];

replication
{
	reliable if (Role == ROLE_Authority)
		Leader, Members, NumMembers, Women, Men, SharedCasts, LastChange;
}

// "" when a circle of W women and M men is valid.
static function string CompositionError(int W, int M)
{
	if (W + M < 2)
		return "a circle needs at least two channelers";
	if (W == 0)
		return "men cannot link without a woman";
	if (M > W)
		return "men may not outnumber women in a circle";
	if (W + M > MAX_MEMBERS)
		return "the prototype supports up to 13 linked channelers";
	return "";
}

// Can Inviter bring Invitee into (Inviter's existing or new) circle?
static function string InviteError(ChannelerInfo Inviter, ChannelerInfo Invitee)
{
	local int W, M;

	if (Inviter.Source == 0 || Invitee.Source == 0)
		return "only channelers can link";
	if (!Inviter.IsAlive() || !Invitee.IsAlive())
		return "both must be alive";
	// M4.5 C6: offering or leading a link needs the Source held (the invitee embraces before accepting)
	if (Inviter.ChannelState != 1 && Inviter.ChannelState != 2)
		return "embrace the Source before offering a link";
	if (Inviter.Circle == None && !Inviter.IsWoman())
		return "a link must be formed by a woman";
	if (Invitee.Circle != None)
		return Invitee.PlayerName $ " is already linked";
	if (Invitee.RelinkAt > Invitee.Level.TimeSeconds)
		return Invitee.PlayerName $ " needs a moment before linking again";
	if (Inviter.Circle == None && Inviter.RelinkAt > Inviter.Level.TimeSeconds)
		return Inviter.PlayerName $ " needs a moment before linking again";
	if (VSize(Inviter.Owner.Location - Invitee.Owner.Location) > LINK_RANGE)
		return "too far apart to link (" $ int(VSize(Inviter.Owner.Location - Invitee.Owner.Location)) $ " > " $ int(LINK_RANGE) $ ")";
	if (Inviter.Circle == None)
	{
		if (!Inviter.IsWoman())
			return "a link must be formed by a woman";
		W = 1;
	}
	else
	{
		if (Inviter.Circle.Leader != Inviter)
			return "only the circle leader can invite";
		W = Inviter.Circle.Women;
		M = Inviter.Circle.Men;
	}
	if (Invitee.IsWoman())
		W++;
	else
		M++;
	return CompositionError(W, M);
}

function Form(ChannelerInfo First)
{
	Leader = First;
	Add(First);
	Log("WOTMOD-COOP: circle formed by " $ First.PlayerName);
}

function bool AddMember(ChannelerInfo C)
{
	if (NumMembers >= MAX_MEMBERS || C.Circle != None && C.Circle != self)
		return false;
	Add(C);
	LastChange = C.PlayerName $ " joined";
	Log("WOTMOD-COOP: circle " $ Describe() $ " (" $ LastChange $ ")");
	BroadcastMessage(C.PlayerName $ " links with " $ Leader.PlayerName $ "'s circle (" $ NumMembers $ ")");
	return true;
}

function Add(ChannelerInfo C)
{
	Members[NumMembers] = C;
	OutOfRangeSince[NumMembers] = 0;
	NumMembers++;
	C.Circle = self;
	C.ChannelState = 2;	// CS_LINKED
	class'CoopFxEvent'.static.Send(self, 10, C.Source, C.Owner.Location);
	if (C.LinkGlow == None)
	{
		C.LinkGlow = Spawn(class'CoopGlow', C.Owner,, C.Owner.Location);
		if (C.IsWoman())
			C.LinkGlow.Follow(Pawn(C.Owner), 0, 255, 140, 6, 0);	// saidar: neutral white (M3.3 identity)
		else
			C.LinkGlow.Follow(Pawn(C.Owner), 22, 205, 140, 6, 0);	// saidin: warm white (M3.3 identity)
	}
	Recount();
}

function PassLeadership(ChannelerInfo NewLeader)
{
	local ChannelerInfo Old;

	Old = Leader;
	Leader = NewLeader;
	LastChange = Old.PlayerName $ " passed the lead to " $ NewLeader.PlayerName;
	Log("WOTMOD-COOP: circle " $ LastChange $ " (" $ Describe() $ ")");
	BroadcastMessage(LastChange);
}

function float TotalCapacity()
{
	local int i;
	local float Sum;

	for (i = 0; i < NumMembers; i++)
	{
		if (Members[i] != Leader)
			Sum += Members[i].Capacity * (1.0 + Members[i].UpgradeTotal(6));	// M4.8: Bonded Flows
		else
			Sum += Members[i].Capacity;
	}
	return Sum;
}

function Recount()
{
	local int i;

	Women = 0;
	Men = 0;
	for (i = 0; i < NumMembers; i++)
		if (Members[i].IsWoman())
			Women++;
		else
			Men++;
}

function RemoveMember(ChannelerInfo C, string Why)
{
	local int i, j;
	local string Err;

	for (i = 0; i < NumMembers; i++)
		if (Members[i] == C)
		{
			for (j = i; j < NumMembers - 1; j++)
			{
				Members[j] = Members[j + 1];
				OutOfRangeSince[j] = OutOfRangeSince[j + 1];
			}
			NumMembers--;
			Members[NumMembers] = None;
			break;
		}
	Free(C);
	// the pause deters leave/rejoin churn: only for those who left or drifted out of range,
	// not for members freed by someone else's death or disconnection
	if (Why == "left the circle" || Why == "moved out of link range")
		C.RelinkAt = Level.TimeSeconds + RELINK_SECONDS;
	Recount();
	LastChange = C.PlayerName $ " " $ Why;
	Log("WOTMOD-COOP: circle member " $ LastChange);
	if (C == Leader)
	{
		Dissolve("the leader " $ Why, Why == "died");
		return;
	}
	Err = CompositionError(Women, Men);
	if (Err != "")
		Dissolve(Err);
	else
		Log("WOTMOD-COOP: circle " $ Describe());
}

function Free(ChannelerInfo C)
{
	if (C == None || C.bDeleteMe)
		return;
	C.Circle = None;
	if (C.Owner != None)
		class'CoopFxEvent'.static.Send(self, 11, C.Source, C.Owner.Location);
	if (C.ChannelState == 2)
		C.ChannelState = 1;	// M4.5: each member embraced the Source themselves and still holds it
	if (C.LinkGlow != None)
	{
		C.LinkGlow.Destroy();
		C.LinkGlow = None;
	}
}

// bBacklash: the link was torn (the leader died) - every member is briefly exhausted.
function Dissolve(string Why, optional bool bBacklash)
{
	local int i;

	Log("WOTMOD-COOP: circle dissolved: " $ Why $ " (members left: " $ NumMembers $ ")");
	BroadcastMessage("The circle is broken: " $ Why);
	for (i = 0; i < NumMembers; i++)
	{
		Free(Members[i]);
		if (bBacklash && Members[i] != None && Members[i].IsAlive())
			Members[i].Exhaust(BACKLASH_SECONDS, "backlash of the torn link");
		Members[i] = None;
	}
	NumMembers = 0;
	Leader = None;
	Destroy();
}

function float TotalPower()
{
	local int i;
	local float Sum;

	for (i = 0; i < NumMembers; i++)
		Sum += Members[i].Power;
	return Sum;
}

// Each member pays in proportion to the power they still hold.
function bool PayShared(float Cost)
{
	local int i;
	local float Total, Share;
	local string Shares;

	Total = TotalPower();
	if (Total < Cost)
		return false;
	for (i = 0; i < NumMembers; i++)
	{
		Share = Cost * Members[i].Power / Total;
		Members[i].Spend(Share);
		Members[i].Contributed += Share;
		Shares = Shares $ " " $ Members[i].PlayerName $ ":" $ int(Share) $ "->" $ int(Members[i].Power);
	}
	SharedCasts++;
	Log("WOTMOD-COOP: circle shared cost " $ int(Cost) $ " paid by" $ Shares);
	return true;
}

simulated function float Boost()
{
	return 1.0 + 0.5 * (NumMembers - 1);
}

function string Describe()
{
	local int i;
	local string S;

	for (i = 0; i < NumMembers; i++)
		S = S $ " " $ Members[i].PlayerName $ "(" $ Members[i].SourceName() $ ")";
	return "leader=" $ Leader.PlayerName $ " members=" $ NumMembers $ " women=" $ Women $ " men=" $ Men $ ":" $ S;
}

// Members that died or disconnected leave the circle (server).
function Tick(float DeltaTime)
{
	local int i;

	for (i = NumMembers - 1; i >= 0 && !bDeleteMe; i--)
	{
		if (Members[i] == None || Members[i].bDeleteMe || Members[i].Owner == None)
		{
			if (Members[i] != None)
				RemoveMember(Members[i], "disconnected");
			else
				Dissolve("a member vanished");
		}
		else if (!Members[i].IsAlive())
			RemoveMember(Members[i], "died");
		else if (Members[i] != Leader && Leader != None
			&& VSize(Members[i].Owner.Location - Leader.Owner.Location) > LINK_RANGE)
		{
			if (OutOfRangeSince[i] == 0)
				OutOfRangeSince[i] = Level.TimeSeconds;
			else if (Level.TimeSeconds - OutOfRangeSince[i] > RANGE_GRACE)
				RemoveMember(Members[i], "moved out of link range");
		}
		else
			OutOfRangeSince[i] = 0;
	}
}

defaultproperties
{
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=True
}
