// Original work for the WheelOfTimeMod project (Milestone 3.3).
// A frozen, AI-free stand-in for a character: the look (mesh, skins, scale, lighting
// properties, idle sequence) is copied from a real pawn of the game, the animation is held at
// one frame. Lit by the level like any actor (bUnlit False), so it shows the renderer's
// character lighting. No collision, no physics.
class M33Model extends Actor;

function CopyLook(Pawn P, float Frame)
{
	local int i;

	Mesh = P.Mesh;
	Skin = P.Skin;
	Texture = P.Texture;
	for (i = 0; i < 8; i++)
		MultiSkins[i] = P.MultiSkins[i];
	DrawScale = P.DrawScale;
	Fatness = P.Fatness;
	AmbientGlow = P.AmbientGlow;
	ScaleGlow = P.ScaleGlow;
	bMeshEnviroMap = P.bMeshEnviroMap;
	SetCollisionSize(P.CollisionRadius, P.CollisionHeight);
	AnimSequence = P.AnimSequence;
	AnimFrame = FClamp(Frame, 0.0, 0.99);
	AnimRate = 0.0;
	PrePivot = P.PrePivot;
}

defaultproperties
{
	DrawType=DT_Mesh
	bUnlit=False
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	Physics=PHYS_None
	RemoteRole=ROLE_None
	bStatic=False
	bMovable=True
}
