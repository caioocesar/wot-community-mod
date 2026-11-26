// Original work for the WheelOfTimeMod project (Milestone 3.3).
// Config-driven capture rig with characters: like M31Game (fixed world camera poses, one
// screenshot per step) plus frozen character models placed in the scene and optional One Power
// effects attached to them. A model copies the look of a real pawn class (mesh, skins, scale,
// idle sequence) from a pawn that is spawned and destroyed at once, so no AI runs and every
// run shows the same pose: identical cameras AND identical game state. The capture tool writes
// [WoTModM33.M33Game] in the working copy's WoT.ini and restores it. Compiles after WoTCoop
// (EditPackages order) because it attaches WoTCoop's effects.
class M33Game extends CGame config;

var config int NumSteps;
var config float Settle;
var config vector StepLoc[64];
var config rotator StepRot[64];
var config int NumModels;
var config string ModelClass[16];		// e.g. WoTPawns.Trolloc
var config vector ModelLoc[16];
var config int ModelYaw[16];
var config float ModelFrame[16];		// frozen animation frame (0..1)
var config string ModelFx[16];		// "", aura-saidin, aura-saidar, shield-saidin, shield-saidar, both-saidin, both-saidar;
					// M4.5: "orb" anywhere adds the Light Orb's spell light 70 units above the model (shadowed)

var PlayerPawn Viewer;
var M33Model Models[16];
var float Clock, NextAt;
var int Step;
var bool bShotPending, bDone, bModels;
var int SecFrames;
var float SecTime;
var float FixedEye;

function SpawnModels()
{
	local int i;
	local class<Pawn> PC;
	local Pawn P;
	local M33Model M;
	local rotator R;
	local byte Src;
	local CoopAura Aura;
	local CoopAirShieldFx Shield;
	local vector HitLoc, HitNorm;

	for (i = 0; i < Min(NumModels, 16); i++)
	{
		PC = class<Pawn>(DynamicLoadObject(ModelClass[i], class'Class'));
		if (PC == None)
		{
			Log("WOTMOD-M33: model " $ i $ " class not found: " $ ModelClass[i]);
			continue;
		}
		R.Yaw = ModelYaw[i];
		P = Spawn(PC,,, ModelLoc[i], R);
		if (P == None)
		{
			Log("WOTMOD-M33: model " $ i $ " could not spawn " $ PC $ " at " $ ModelLoc[i]);
			continue;
		}
		M = Spawn(class'M33Model',,, ModelLoc[i], R);
		M.CopyLook(P, ModelFrame[i]);
		P.Destroy();
		// stand on the floor below the configured point
		if (Trace(HitLoc, HitNorm, ModelLoc[i] - vect(0,0,800), ModelLoc[i], false) != None)
			M.SetLocation(HitLoc + vect(0,0,1) * M.CollisionHeight);
		Models[i] = M;
		Log("WOTMOD-M33: model " $ i $ " " $ PC $ " mesh=" $ M.Mesh $ " anim=" $ M.AnimSequence $ " frame=" $ M.AnimFrame
			$ " radius=" $ M.CollisionRadius $ " height=" $ M.CollisionHeight $ " fx=" $ ModelFx[i]);
		if (InStr(ModelFx[i], "orb") >= 0)
			class'WoTCoop.CoopLight'.static.Make(M, M.Location + vect(0,0,70), 0.97, 0.98, 1.0, 1.5, 1000, 130, 0.6, true);
		Src = 0;
		if (InStr(ModelFx[i], "saidin") >= 0)
			Src = 1;
		if (InStr(ModelFx[i], "saidar") >= 0)
			Src = 2;
		if (Src == 0)
			continue;
		if (InStr(ModelFx[i], "aura") >= 0 || InStr(ModelFx[i], "both") >= 0)
		{
			Aura = Spawn(class'WoTCoop.CoopAura', M,, M.Location);
			Aura.Init(M, Src, 1.0, false);
		}
		if (InStr(ModelFx[i], "shield") >= 0 || InStr(ModelFx[i], "both") >= 0)
		{
			Shield = Spawn(class'WoTCoop.CoopAirShieldFx', M,, M.Location);
			Shield.Init(M, Src, false);
		}
	}
}

function HoldPose(int i)
{
	Viewer.SetPhysics(PHYS_None);
	Viewer.SetLocation(StepLoc[i]);
	Viewer.SetRotation(StepRot[i]);
	Viewer.ViewRotation = StepRot[i];
	Viewer.Velocity = vect(0,0,0);
	Viewer.Acceleration = vect(0,0,0);
	Viewer.BaseEyeHeight = FixedEye;
	Viewer.EyeHeight = FixedEye;
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	SecFrames++;
	SecTime += DeltaTime;
	if (SecTime >= 1)
	{
		Log("WOTMOD-M33: perf step=" $ Step $ " frames=" $ SecFrames $ " ms=" $ (1000*SecTime/SecFrames));
		SecTime = 0;
		SecFrames = 0;
	}
	if (bDone)
		return;
	Clock += DeltaTime;
	if (Viewer == None)
	{
		foreach AllActors(class'PlayerPawn', Viewer)
			break;
		if (Viewer == None)
			return;
		Viewer.SetPhysics(PHYS_None);
		Viewer.bCollideWorld = False;
		Viewer.SetCollision(False, False, False);
		Viewer.Health = 999;
		Viewer.ReducedDamageType = 'All';	// invulnerable: a dead viewer changes the camera and shows the scoreboard
		FixedEye = Viewer.BaseEyeHeight;
		NextAt = Clock + 2.0;
		Log("WOTMOD-M33: steps=" $ NumSteps $ " settle=" $ Settle $ " models=" $ NumModels);
		return;
	}
	if (!bModels)
	{
		bModels = true;
		SpawnModels();
	}
	if (Step < NumSteps && (bShotPending || Step > 0))
		HoldPose(Min(Step, NumSteps - 1));
	if (Viewer.Health < 500)
		Viewer.Health = 999;	// the rig viewer must never die (a dead viewer changes the camera)
	if (Clock < NextAt)
		return;
	if (bShotPending)
	{
		Log("WOTMOD-M33: shot step=" $ Step $ " at=" $ Viewer.Location $ " rot=" $ Viewer.ViewRotation $ " hp=" $ Viewer.Health);
		Viewer.ConsoleCommand("shot");
		bShotPending = False;
		Step++;
		NextAt = Clock + 0.25;
		return;
	}
	if (Step >= NumSteps)
	{
		bDone = True;
		Log("WOTMOD-M33: sequence complete steps=" $ Step);
		ExitSession();
		return;
	}
	HoldPose(Step);
	Log("WOTMOD-M33: step=" $ Step $ " from=" $ Viewer.Location $ " rot=" $ Viewer.ViewRotation);
	bShotPending = True;
	NextAt = Clock + FMax(Settle, 0.1);
	if (Step == 0)
		NextAt += 1.5;
}

defaultproperties
{
	Settle=0.8
}
