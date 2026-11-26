// Original work for the WheelOfTimeMod project (Milestone 4.7).
// A cosmetic stand-in for one of the game's own decorations (WoTDecorations: rocks, statues, torches are bStatic and
// cannot be spawned during play): it wears the decoration's mesh and skins, lit by the level like any actor, with
// no collision and no replication (CoopEnvironment places them on every client the same way).
class CoopProp extends Effects;

static function CoopProp Wear(Actor Ctx, class<Actor> K, vector At, rotator R, float Scale)
{
	local CoopProp P;
	local int i;

	if (K == None || K.default.Mesh == None)
		return None;
	P = Ctx.Spawn(class'CoopProp', Ctx,, At, R);
	if (P == None)
		return None;
	P.Mesh = K.default.Mesh;
	P.Skin = K.default.Skin;
	P.Texture = K.default.Texture;
	for (i = 0; i < 8; i++)
		P.MultiSkins[i] = K.default.MultiSkins[i];
	P.DrawScale = K.default.DrawScale * Scale;
	P.PrePivot = K.default.PrePivot * Scale;
	P.bMeshEnviroMap = K.default.bMeshEnviroMap;
	P.ScaleGlow = K.default.ScaleGlow;
	P.AmbientGlow = K.default.AmbientGlow;
	return P;
}

defaultproperties
{
	DrawType=DT_Mesh
	Style=STY_Normal
	RemoteRole=ROLE_None
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	bUnlit=False
	Physics=PHYS_None
	LifeSpan=0.0
}
