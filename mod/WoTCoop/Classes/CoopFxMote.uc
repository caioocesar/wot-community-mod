// Original work for the WheelOfTimeMod project (Milestone 3.3, Track C).
// One additive sprite of a One Power effect. Purely cosmetic and client-local (never
// replicated): its owner effect (CoopAura, CoopAirShieldFx) moves it every frame.
class CoopFxMote extends Effects;

defaultproperties
{
	DrawType=DT_Sprite
	Style=STY_Translucent
	bUnlit=True
	RemoteRole=ROLE_None
	Physics=PHYS_None
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	bNetTemporary=True
	DrawScale=0.3
	ScaleGlow=0.0
	LifeSpan=0.0
}
