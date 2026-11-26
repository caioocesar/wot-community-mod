// Original work for the WheelOfTimeMod project (Milestone 3.1).
// Unlit review panel; never a substitute for a lightmapped floor capture.
// The Review slots are our own flat-grey placeholders; their HD overrides carry the images.
class M31Board extends Actor;

#exec TEXTURE IMPORT NAME=Slot0 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON
#exec TEXTURE IMPORT NAME=Slot1 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON
#exec TEXTURE IMPORT NAME=Slot2 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON
#exec TEXTURE IMPORT NAME=Slot3 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON
#exec TEXTURE IMPORT NAME=Slot4 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON
#exec TEXTURE IMPORT NAME=Slot5 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON
#exec TEXTURE IMPORT NAME=Slot6 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON
#exec TEXTURE IMPORT NAME=Slot7 FILE=Textures\wotmod_m31_slot.bmp GROUP=Review MIPS=ON

defaultproperties
{
	DrawType=DT_Sprite
	bUnlit=True
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
}
