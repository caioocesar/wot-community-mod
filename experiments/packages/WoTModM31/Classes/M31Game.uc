// Original work for the WheelOfTimeMod project (Milestone 3.1).
// Config-driven capture sequence: each step places the camera (world pose) and optionally
// shows unlit review panels in front of it, then takes one screenshot. The capture tool
// writes the [WoTModM31.M31Game] section of the working copy's WoT.ini and restores it.
// No gameplay, no random cameras, no edits to original packages.
class M31Game extends CGame config;

var config int NumSteps;
var config float Settle;			// seconds between a step and its screenshot
var config vector StepLoc[64];
var config rotator StepRot[64];
var config int StepSlot[64];		// first panel texture index (PanelTex); -1 = no panels
var config int StepCount[64];		// NxN tiling per block
var config int StepRow[64];			// blocks side by side (slots StepSlot .. StepSlot+Row-1)
var config float StepSize[64];		// world size of one tile
var config float StepDist[64];		// panel distance in front of the eye
var config string PanelTex[8];

var PlayerPawn Viewer;
var M31Board Boards[64];
var float Clock, NextAt;
var int Step;
var bool bShotPending, bDone;
var int SecFrames;
var float SecTime;
var float FixedEye;					// eye height captured once; the pawn later lowers BaseEyeHeight

function ClearBoards()
{
	local int i;
	for (i = 0; i < 64; i++)
		if (Boards[i] != None)
		{
			Boards[i].Destroy();
			Boards[i] = None;
		}
}

function Texture SlotTexture(int Index)
{
	local Texture T;
	if (Index < 0 || Index > 7 || PanelTex[Index] == "")
		return None;
	T = Texture(DynamicLoadObject(PanelTex[Index], class'Texture'));
	if (T == None)
		Log("WOTMOD-M31: could not load " $ PanelTex[Index]);
	return T;
}

function ShowPanels(int i)
{
	local Texture T;
	local int b, x, y, n, k;
	local rotator R;
	local vector Right, Fwd, Eye, P;
	local float Block, Offset;

	R = StepRot[i];
	Fwd = vector(R);
	R.Pitch = 0;
	R.Yaw += 16384;
	Right = vector(R);
	Eye = Viewer.Location + vect(0,0,1) * Viewer.EyeHeight;
	Block = StepCount[i] * StepSize[i] * 1.08;
	for (b = 0; b < Max(StepRow[i], 1); b++)
	{
		T = SlotTexture(StepSlot[i] + b);
		if (T == None)
			continue;
		Offset = (b - (Max(StepRow[i], 1) - 1) * 0.5) * Block;
		for (y = 0; y < StepCount[i]; y++)
			for (x = 0; x < StepCount[i]; x++)
			{
				if (n >= 64)
					break;
				P = Eye + Fwd * StepDist[i] + Right * (Offset + (x - (StepCount[i]-1)*0.5) * StepSize[i]);
				P.Z += ((StepCount[i]-1)*0.5 - y) * StepSize[i];
				Boards[n] = Spawn(class'M31Board',,, P);
				Boards[n].Texture = T;
				Boards[n].DrawScale = StepSize[i] / T.USize;
				n++;
			}
		Log("WOTMOD-M31: panel step=" $ i $ " block=" $ b $ " texture=" $ T $ " count=" $ StepCount[i] $ " size=" $ StepSize[i] $ " distance=" $ StepDist[i]);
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

function DoStep(int i)
{
	ClearBoards();
	HoldPose(i);
	if (StepSlot[i] >= 0 && StepCount[i] > 0)
		ShowPanels(i);
	Log("WOTMOD-M31: step=" $ i $ " from=" $ Viewer.Location $ " rot=" $ Viewer.ViewRotation $ " eye=" $ Viewer.EyeHeight);
}

event Tick(float DeltaTime)
{
	Super.Tick(DeltaTime);
	SecFrames++;
	SecTime += DeltaTime;
	if (SecTime >= 1)
	{
		Log("WOTMOD-M31: perf step=" $ Step $ " frames=" $ SecFrames $ " ms=" $ (1000*SecTime/SecFrames));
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
		Viewer.Health = 999;
		FixedEye = Viewer.BaseEyeHeight;
		NextAt = Clock + 2.0;
		Log("WOTMOD-M31: steps=" $ NumSteps $ " settle=" $ Settle);
		return;
	}
	// Hold the exact step pose every frame: player physics would otherwise drift the camera.
	if (Step < NumSteps && (bShotPending || Step > 0))
		HoldPose(Min(Step, NumSteps - 1));
	if (Clock < NextAt)
		return;
	if (bShotPending)
	{
		Log("WOTMOD-M31: shot step=" $ Step $ " at=" $ Viewer.Location $ " rot=" $ Viewer.ViewRotation);
		Viewer.ConsoleCommand("shot");
		bShotPending = False;
		Step++;
		NextAt = Clock + 0.25;
		return;
	}
	if (Step >= NumSteps)
	{
		bDone = True;
		Log("WOTMOD-M31: sequence complete steps=" $ Step);
		ExitSession();
		return;
	}
	// Keep the viewer still between steps (flying physics can drift).
	DoStep(Step);
	bShotPending = True;
	NextAt = Clock + FMax(Settle, 0.3);
	if (Step == 0)
		NextAt += 1.5;
}

defaultproperties
{
	Settle=0.8
}
