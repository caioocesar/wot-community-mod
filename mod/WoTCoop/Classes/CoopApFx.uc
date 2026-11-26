// Original work for the WheelOfTimeMod project (Milestone 4.5, Track D).
// AssetPipeline flipbook frames for the co-op effects. The frame textures exist only when the build
// imported them (`wotlab vfx` writes CoopVfxAP.uc into the build assets); WoTD3D11Drv then draws each
// frame from its true-colour atlas in the AssetPipeline delivery, other renderers show the imported
// 8-bit frames. Without them every effect keeps its M4 visuals. Wanted() = the new look (M4.6; F3 shows
// the previous build's look, CoopHUD.bClassicVfx). Timing stays in the effects (client-side visuals of server-side events).
class CoopApFx extends Object abstract;

var bool bChecked, bHave;

static function bool Wanted()
{
	return !class'CoopHUD'.default.bClassicVfx;
}

// Frame F of a set's animation, e.g. Frame("APFire", "puff", 3) = WoTCoop.APFire.APFire_puff03.
static function Texture Frame(string Group, string Anim, int F)
{
	local string N;

	N = "WoTCoop." $ Group $ "." $ Group $ "_" $ Anim;
	if (F < 10)
		N = N $ "0";
	return Texture(DynamicLoadObject(N $ F, class'Texture'));
}

// Were the AssetPipeline frames imported into this build? (checked once per session)
static function bool Available()
{
	if (!default.bChecked)
	{
		default.bChecked = true;
		default.bHave = Frame("APFire", "core", 0) != None && Frame("APSaidin", "strands", 0) != None
			&& Frame("APSaidar", "strands", 0) != None;
		Log("WOTMOD-COOP: AssetPipeline VFX frames " $ Eval(default.bHave, "available", "not in this build (classic effects)"));
	}
	return default.bHave;
}

// M4.6: the M4.5 look (F3 "previous") used these frames as well, so they are used whenever present; the
// M4.6 additions (woven strands, globe orb) check Wanted() - the new look - themselves.
static function bool Use()
{
	return Available();
}

static function string Eval(bool b, string T, string F)
{
	if (b)
		return T;
	return F;
}
