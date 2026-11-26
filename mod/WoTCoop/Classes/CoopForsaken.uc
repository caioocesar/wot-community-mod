// Original work for the WheelOfTimeMod project (Milestone 4.6.1).
// The co-op player as the game's own Forsaken - unchanged in everything (mesh, skins, voice, rules, inventory) except
// the third-person camera: with the behind view on (key V, CoopHUD.ToggleCamera) the view comes from the co-op
// HUD's shoulder camera (smooth, collision-aware, configurable) instead of the engine's fixed centred one. The
// engine still treats it as its behind view (the pawn is drawn, no first-person hands), and the weaves keep aiming
// from the eyes along the view - the camera is presentation only and is never replicated.
// CoopGame.Login spawns this class for the original one.
class CoopForsaken extends Forsaken;

// M4.8: the Fire key (6) held down - set by the input system ("6=Button bWeaveFire"), read by CoopHUD.PollFireKey every
// frame for the tap (Fireball) / hold (Fire Stream) / release. This engine did not run "onrelease" for the mod's commands.
var input byte bWeaveFire;
var input byte bTerAngrealKey;		// M4.8: the ter'angreal key (G) held down, the same way (CoopHUD.PollTerKey)

event PlayerCalcView(out actor ViewActor, out vector CameraLocation, out rotator CameraRotation)
{
	if (bBehindView && ViewTarget == None && CoopHUD(myHUD) != None && CoopHUD(myHUD).ShoulderCamera(self, CameraLocation, CameraRotation))
	{
		ViewActor = self;
		return;
	}
	Super.PlayerCalcView(ViewActor, CameraLocation, CameraRotation);
}
