// Original work for the WheelOfTimeMod project (Milestone 4, Track A).
// Drawing helpers of the Cooperative Survival interface. All art is original and procedural
// (tools/wotlab/coopui.py): dark modulated panels, restrained metallic line work, woven bar fills,
// line-art icons tinted at draw time. Blend rules (any renderer):
//   STY_Translucent (3): dst = src + dst*(1-src) - glows, text, line art (black = invisible)
//   STY_Modulated   (4): dst = dst*src*2          - darkening panels (128 grey = no change)
// Sizes are in "reference pixels" of a 1920x1080 layout times the HUD scale S.
class CoopUI extends Object abstract;

#exec TEXTURE IMPORT NAME=ShadeRamp FILE=Textures\wotcoop_ui_shaderamp.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=White FILE=Textures\wotcoop_ui_white.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=Panel FILE=Textures\wotcoop_ui_panel.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=Frame FILE=Textures\wotcoop_ui_frame.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=Divider FILE=Textures\wotcoop_ui_divider.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=BarFrame FILE=Textures\wotcoop_ui_barframe.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=BarFill FILE=Textures\wotcoop_ui_barfill.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=BarGloss FILE=Textures\wotcoop_ui_bargloss.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=Slot FILE=Textures\wotcoop_ui_slot.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=SoftGlow FILE=Textures\wotcoop_ui_softglow.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=Vignette FILE=Textures\wotcoop_ui_vignette.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=EdgeThreads FILE=Textures\wotcoop_ui_edgethreads.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=EdgeThreadsV FILE=Textures\wotcoop_ui_edgethreadsv.bmp GROUP=UI MIPS=OFF
#exec TEXTURE IMPORT NAME=Cursor FILE=Textures\wotcoop_ui_cursor.bmp GROUP=UI MIPS=OFF FLAGS=2
#exec TEXTURE IMPORT NAME=Icons FILE=Textures\wotcoop_ui_icons.bmp GROUP=UI MIPS=ON

// icon indices in the Icons atlas (4x4 cells of 128 px)
const IC_LANCE = 0;
const IC_SHIELD = 1;
const IC_SHOCKWAVE = 2;
const IC_BIND = 3;
const IC_CIRCLE = 4;
const IC_SOURCE = 5;
const IC_ENEMY = 6;
const IC_CROWN = 7;
const IC_LINK = 8;
const IC_HOST = 9;
const IC_FALLEN = 10;
const IC_READY = 11;
const IC_HEART = 12;
const IC_HOURGLASS = 13;
const IC_SAIDIN = 14;
const IC_SAIDAR = 15;

const STY_TRANSLUCENT = 3;
const STY_MODULATED = 4;

static function SetColor(Canvas C, float R, float G, float B, optional float K)
{
	if (K == 0)
		K = 1.0;
	C.DrawColor.R = Clamp(int(R * K * 255.0), 0, 255);
	C.DrawColor.G = Clamp(int(G * K * 255.0), 0, 255);
	C.DrawColor.B = Clamp(int(B * K * 255.0), 0, 255);
}

// Source accents (docs/research/ONE_POWER_VISUAL_IDENTITY.md): saidin warm white ~4750 K
// (sRGB 255,227,198), saidar neutral white ~6300 K (255,247,249). Never yellow, never blue.
static function SourceColor(Canvas C, byte Source, float K)
{
	if (Source == 1)
		SetColor(C, 1.0, 0.89, 0.776, K);
	else if (Source == 2)
		SetColor(C, 1.0, 0.969, 0.976, K);
	else
		SetColor(C, 0.78, 0.78, 0.78, K);
}

// Darken a rectangle to Keep (0 = black .. 1 = unchanged).
static function Shade(Canvas C, float X, float Y, float W, float H, float Keep)
{
	C.Style = STY_MODULATED;
	C.SetPos(X, Y);
	C.DrawTile(Texture'WoTCoop.UI.ShadeRamp', W, H, FClamp(Keep, 0, 1) * 254.0 + 0.5, 1, 0.01, 1);
}

static function Fill(Canvas C, float X, float Y, float W, float H)
{
	C.Style = STY_TRANSLUCENT;
	C.SetPos(X, Y);
	C.DrawTile(Texture'WoTCoop.UI.White', W, H, 2, 2, 4, 4);
}

// 9-slice draw of a square texture of TexSize with corners of Corner texels (screen corner SC).
static function Nine(Canvas C, Texture T, float X, float Y, float W, float H, float TexSize, float Corner, float SC)
{
	local float M;

	SC = FMin(SC, FMin(W, H) * 0.5);
	M = TexSize - 2 * Corner;
	C.SetPos(X, Y);
	C.DrawTile(T, SC, SC, 0, 0, Corner, Corner);
	C.SetPos(X + SC, Y);
	C.DrawTile(T, W - 2 * SC, SC, Corner, 0, M, Corner);
	C.SetPos(X + W - SC, Y);
	C.DrawTile(T, SC, SC, TexSize - Corner, 0, Corner, Corner);
	C.SetPos(X, Y + SC);
	C.DrawTile(T, SC, H - 2 * SC, 0, Corner, Corner, M);
	C.SetPos(X + SC, Y + SC);
	C.DrawTile(T, W - 2 * SC, H - 2 * SC, Corner, Corner, M, M);
	C.SetPos(X + W - SC, Y + SC);
	C.DrawTile(T, SC, H - 2 * SC, TexSize - Corner, Corner, Corner, M);
	C.SetPos(X, Y + H - SC);
	C.DrawTile(T, SC, SC, 0, TexSize - Corner, Corner, Corner);
	C.SetPos(X + SC, Y + H - SC);
	C.DrawTile(T, W - 2 * SC, SC, Corner, TexSize - Corner, M, Corner);
	C.SetPos(X + W - SC, Y + H - SC);
	C.DrawTile(T, SC, SC, TexSize - Corner, TexSize - Corner, Corner, Corner);
}

// Dark panel with the metallic frame; Alpha scales the frame (0..1).
static function Panel(Canvas C, float X, float Y, float W, float H, float S, optional float FrameK, optional bool bNoFrame)
{
	C.Style = STY_MODULATED;
	Nine(C, Texture'WoTCoop.UI.Panel', X, Y, W, H, 256, 56, 56 * S);
	if (bNoFrame)
		return;
	if (FrameK == 0)
		FrameK = 0.85;
	C.Style = STY_TRANSLUCENT;
	SetColor(C, 1, 1, 1, FrameK);
	Nine(C, Texture'WoTCoop.UI.Frame', X, Y, W, H, 256, 64, 40 * S);
}

static function Divider(Canvas C, float CX, float Y, float W, float S, float K)
{
	C.Style = STY_TRANSLUCENT;
	SetColor(C, 1, 1, 1, K);
	C.SetPos(CX - W * 0.5, Y - 16 * S * (W / (512 * S)));
	C.DrawTile(Texture'WoTCoop.UI.Divider', W, 32 * W / 512, 0, 0, 512, 32);
}

static function Icon(Canvas C, int Index, float X, float Y, float Size)
{
	C.Style = STY_TRANSLUCENT;
	C.SetPos(X, Y);
	C.DrawTile(Texture'WoTCoop.UI.Icons', Size, Size, (Index % 4) * 128, (Index / 4) * 128, 128, 128);
}

static function Glow(Canvas C, float CX, float CY, float Size)
{
	C.Style = STY_TRANSLUCENT;
	C.SetPos(CX - Size * 0.5, CY - Size * 0.5);
	C.DrawTile(Texture'WoTCoop.UI.SoftGlow', Size, Size, 0, 0, 128, 128);
}

// A framed bar: Frac of the woven/gloss fill in the current DrawColor (set by the caller as
// FillR/G/B), the frame in metal. bWoven: the flowing woven fill (power), else the smooth one.
static function Bar(Canvas C, float X, float Y, float W, float H, float Frac, float R, float G, float B,
	bool bWoven, float Flow, optional float GhostFrac)
{
	local float IX, IW, IH, IY, U;
	local Texture T;

	Frac = FClamp(Frac, 0, 1);
	IX = X + H * 0.42;
	IW = W - H * 0.84;
	IH = H * 0.5;
	IY = Y + (H - IH) * 0.5;
	Shade(C, IX, IY, IW, IH, 0.35);
	if (bWoven)
		T = Texture'WoTCoop.UI.BarFill';
	else
		T = Texture'WoTCoop.UI.BarGloss';
	U = Flow * 256.0;
	if (GhostFrac > Frac)
	{
		C.Style = STY_TRANSLUCENT;
		SetColor(C, R, G, B, 0.35);
		C.SetPos(IX + IW * Frac, IY);
		C.DrawTile(T, IW * (GhostFrac - Frac), IH, U + IW * Frac / IH * 32.0, 0, IW * (GhostFrac - Frac) / IH * 32.0, 32);
	}
	if (Frac > 0)
	{
		C.Style = STY_TRANSLUCENT;
		SetColor(C, R, G, B, 1.0);
		C.SetPos(IX, IY);
		C.DrawTile(T, IW * Frac, IH, U, 0, IW * Frac / IH * 32.0, 32);
	}
	// frame: 3-slice (caps of H x H from the 512x64 texture)
	C.Style = STY_TRANSLUCENT;
	SetColor(C, 1, 1, 1, 0.9);
	C.SetPos(X, Y);
	C.DrawTile(Texture'WoTCoop.UI.BarFrame', H, H, 0, 0, 64, 64);
	C.SetPos(X + H, Y);
	C.DrawTile(Texture'WoTCoop.UI.BarFrame', W - 2 * H, H, 64, 0, 384, 64);
	C.SetPos(X + W - H, Y);
	C.DrawTile(Texture'WoTCoop.UI.BarFrame', H, H, 448, 0, 64, 64);
}

// Font for a target pixel height: the smallest atlas >= 90% of it (downscaling stays <= 1.4x).
static function class<CoopFont> PickFont(bool bTitle, float Px, out float Scale)
{
	local class<CoopFont> F;

	if (bTitle)
	{
		if (Px <= 28 * 1.1)
			F = class'CoopFontTitle28';
		else if (Px <= 44 * 1.1)
			F = class'CoopFontTitle44';
		else
			F = class'CoopFontTitle72';
	}
	else
	{
		if (Px <= 22 * 1.1)
			F = class'CoopFontBody22';
		else if (Px <= 32 * 1.1)
			F = class'CoopFontBody32';
		else
			F = class'CoopFontBody46';
	}
	Scale = Px / F.default.PixelSize;
	return F;
}

// Text at (X, Y) = line top; Align 0 left, 1 centre, 2 right. Returns the drawn width.
// A soft dark backing (modulated) is laid under the glyphs when Shadow > 0 for legibility on
// bright stone. DrawColor must be set by the caller.
static function float Text(Canvas C, string S, float X, float Y, float Px, bool bTitle, optional int Align,
	optional float Shadow, optional float Track)
{
	local class<CoopFont> F;
	local float Scale, W;
	local Color Keep;

	F = PickFont(bTitle, Px, Scale);
	W = F.static.TextWidth(S, Scale, Track);
	if (Align == 1)
		X -= W * 0.5;
	else if (Align == 2)
		X -= W;
	if (Shadow > 0)
	{
		Keep = C.DrawColor;
		C.Style = STY_MODULATED;
		Nine(C, Texture'WoTCoop.UI.Panel', X - Px * 0.6, Y - Px * 0.15, W + Px * 1.2, Px * 1.35, 256, 56, Px * 0.6);
		C.DrawColor = Keep;
	}
	C.Style = STY_TRANSLUCENT;
	F.static.Draw(C, S, X, Y, Scale, Track);
	return W;
}

static function float TextWidth(string S, float Px, bool bTitle, optional float Track)
{
	local class<CoopFont> F;
	local float Scale;

	F = PickFont(bTitle, Px, Scale);
	return F.static.TextWidth(S, Scale, Track);
}

static function string FitText(string S, float Px, bool bTitle, float MaxW)
{
	local class<CoopFont> F;
	local float Scale;

	F = PickFont(bTitle, Px, Scale);
	return F.static.Fit(S, Scale, MaxW);
}

static function string Seconds1(float T)
{
	local int D;

	D = int(T * 10.0 + 0.5);
	return string(D / 10) $ "." $ string(D - (D / 10) * 10);
}
