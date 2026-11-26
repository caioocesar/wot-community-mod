// Original work for the WheelOfTimeMod project (Milestone 1, experiment B3).
// Imports the locally generated 1024 px candidate of one Shadar Logoth floor twice: as a 24-bit
// BMP (the engine quantizes it at import) and pre-quantized offline to an 8-bit BMP. The BMP is derived from game content: it lives only
// in the working copy (E:), never in Git. Shown as an unlit sprite next to the original.
class B3Board extends Actor;

#exec TEXTURE IMPORT NAME=StonStreHD FILE=Textures\StonStreHD.bmp GROUP=HD MIPS=ON
#exec TEXTURE IMPORT NAME=StonStreHD8 FILE=Textures\StonStreHD8.bmp GROUP=HD MIPS=ON

defaultproperties
{
	DrawType=DT_Sprite
	Texture=Texture'StonStreHD'
	bUnlit=True
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
}
