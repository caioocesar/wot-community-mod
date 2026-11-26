// Original work for the WheelOfTimeMod project (Milestone 0.5, experiment E).
// Projectile for the experimental weave: reuses the fireball projectile behaviour through
// inheritance, with its own damage, element mask, speed and (blue) light.
class TestLanceProjectile extends AngrealFireballProjectile;

simulated function PostBeginPlay()
{
	Super.PostBeginPlay();
	Log("WOTMOD-E: TestLanceProjectile spawned role=" $ Role $ " netmode=" $ Level.NetMode $ " instigator=" $ Instigator);
}

simulated function ProcessTouch(Actor Other, vector HitLocation)
{
	Log("WOTMOD-E: TestLanceProjectile touched " $ Other $ " netmode=" $ Level.NetMode);
	Super.ProcessTouch(Other, HitLocation);
}

simulated function Explode(vector HitLocation, vector HitNormal)
{
	Log("WOTMOD-E: TestLanceProjectile explode netmode=" $ Level.NetMode);
	Super.Explode(HitLocation, HitNormal);
}

defaultproperties
{
	DamageType=Axxxx
	Damage=25.000000
	DamageRadius=120.000000
	speed=1600.000000
	MomentumTransfer=8000
	DrawScale=0.600000
	LightHue=160
	LightSaturation=64
	LightBrightness=255
	LightRadius=10
}
