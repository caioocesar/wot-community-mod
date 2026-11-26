// Original work for the WheelOfTimeMod project (Milestone 4.6.1).
// A luminous globe in the world - the Light Orb's body, drawn by WoTD3D11Drv as a shaded sphere (WoTGlobes.cpp reads
// the Globe* fields below through the engine's reflection every frame; the engine itself draws nothing: DrawType
// none). Owner review of M4.6: the sprite orb was "too transparent" - an additive sprite lets the wall behind it show
// through. The renderer draws this one with an opaque body (premultiplied alpha, round anti-aliased limb, white-hot
// heart, the Source's colour towards the rim) and a soft additive halo, both depth-aware.
//
// Client-local and cosmetic like every co-op visual (never replicated, never on a dedicated server). The owner sets
// the fields every tick. Without WoTD3D11Drv nothing draws it: CoopStrandFx.GlobesDrawn() tells the owner to keep
// its sprites then.
class CoopGlobe extends Effects;

// --- read by the renderer -----------------------------------------------------------------------------
var float GlobeRadius;			// world units
var vector GlobeColor;			// linear RGB of the body (the heart runs to white in the shader)
var float GlobeOpacity;			// 0..1: how much of the scene behind the body is covered
var vector GlobeHaloColor;
var float GlobeHalo;			// halo strength (additive)
var float GlobeHaloSize;		// halo extent in radii (>= 1.1)
var float GlobeIntensity;		// brightness of the body
var float GlobeSeed;			// phase of the slow drift of brightness over the surface
var int GlobeFlags;

static function CoopGlobe Make(Actor Ctx, vector Loc)
{
	local CoopGlobe G;

	if (Ctx == None || Ctx.Level.NetMode == NM_DedicatedServer || !class'CoopStrandFx'.static.GlobesDrawn(Ctx))
		return None;
	G = Ctx.Spawn(class'CoopGlobe', Ctx,, Loc);
	if (G != None)
		G.GlobeSeed = FRand() * 100.0;
	return G;
}

defaultproperties
{
	DrawType=DT_None
	RemoteRole=ROLE_None
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	GlobeRadius=6.0
	GlobeColor=(X=1.0,Y=1.0,Z=1.0)
	GlobeOpacity=0.0
	GlobeHaloColor=(X=1.0,Y=1.0,Z=1.0)
	GlobeHalo=0.0
	GlobeHaloSize=3.0
	GlobeIntensity=1.0
	LifeSpan=0.0
}
