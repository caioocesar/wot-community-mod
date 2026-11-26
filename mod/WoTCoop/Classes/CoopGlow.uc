// Original work for the WheelOfTimeMod project (Milestone 2, Track B2/B3).
// Visual feedback without new art: a dynamic light that follows a pawn (its Owner) on every
// client - linked channelers glow (M3.3 identity: saidin warm white, saidar neutral white), an
// Air Shield glows pale and nearly colourless. Spawned and destroyed by the server; LifeSpan 0 = until destroyed.
class CoopGlow extends Effects;

var Pawn Followed;

replication
{
	reliable if (Role == ROLE_Authority)
		Followed;
}

function Follow(Pawn P, byte Hue, byte Saturation, byte Brightness, byte Radius, float Seconds)
{
	Followed = P;
	LightHue = Hue;
	LightSaturation = Saturation;
	LightBrightness = Brightness;
	LightRadius = Radius;
	LifeSpan = Seconds;
}

simulated function Tick(float DeltaTime)
{
	if (Followed != None && !Followed.bDeleteMe)
		SetLocation(Followed.Location + vect(0,0,24));
	else if (Role == ROLE_Authority)
		Destroy();
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=True
	LightType=LT_Steady
	LightEffect=LE_None
	LightBrightness=160
	LightHue=40
	LightSaturation=200
	LightRadius=7
}
