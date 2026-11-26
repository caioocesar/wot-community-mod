// ALTERED SOURCE VERSION (zlib licence, clause 2): modified for The Wheel of Time by the Wheel of Time
// Community Mod (WOT configuration, see native/wotd3d11drv/README.md). Original: dpJudas/UT99VulkanDrv a29e9ac.
// WOT (M3.2): Scene.vert/Scene.frag carry the camera-space tangent frame and the optional
// normal-mapped material branch (flag 128, WoTMaterials.h); without that flag the original
// shading is computed exactly as before.
// WOT (M3.3): 128 material slots (flag bits 8-14), BC5 normal maps (z rebuilt), moonlight
// visibility in Normal.w, vertex-lit mesh materials (flag 32768), debug views 4/5.
// WOT (M4.2): per-pixel spell lights (WSpell*, b1) with omnidirectional shadow maps (t8, s7) and the
// SpellShadow.vert depth pass; debug view 7.

#include "Precomp.h"
#include "FileResource.h"

// I probably should find a less brain dead way of doing this. :)

std::string FileResource::readAllText(const std::string& filename)
{
	if (filename == "shaders/Scene.vert")
	{
		return R"(
			struct Input
			{
				uint Flags : AttrFlags;
				float3 Position : AttrPos;
				float2 TexCoord : AttrTexCoordOne;
				float2 TexCoord2 : AttrTexCoordTwo;
				float2 TexCoord3 : AttrTexCoordThree;
				float2 TexCoord4 : AttrTexCoordFour;
				float4 Color : AttrColor;
				float4 TangentU : AttrTangentU;
				float4 TangentV : AttrTangentV;
				float4 Normal : AttrNormal;
				float4 LightDir : AttrLightDir;
			};

			struct Output
			{
				float4 pos : SV_Position;
				uint flags : PixelFlags;
				float2 texCoord : PixelTexCoordOne;
				float2 texCoord2 : PixelTexCoordTwo;
				float2 texCoord3 : PixelTexCoordThree;
				float2 texCoord4 : PixelTexCoordFour;
				float4 color : PixelColor;
				uint hitIndex : PixelHitIndex;
				float3 tangentU : PixelTangentU;
				float3 tangentV : PixelTangentV;
				float4 normal : PixelNormal;
				float3 lightDir : PixelLightDir;
				float3 viewPos : PixelViewPos;
				float nearClipDistance : SV_ClipDistance0;
			};

			cbuffer Uniforms
			{
				float4x4 ObjectToProjection;
				float4 NearClip;
				uint HitIndex;
				uint Padding1, Padding2, Padding3;
			}

			Output main(Input input)
			{
				Output output;
				output.pos = mul(ObjectToProjection, float4(input.Position, 1.0));
				output.nearClipDistance = dot(NearClip, float4(input.Position, 1.0));
				output.flags = input.Flags;
				output.texCoord = input.TexCoord;
				output.texCoord2 = input.TexCoord2;
				output.texCoord3 = input.TexCoord3;
				output.texCoord4 = input.TexCoord4;
				output.color = input.Color;
				output.hitIndex = HitIndex;
				output.tangentU = input.TangentU.xyz;
				output.tangentV = input.TangentV.xyz;
				output.normal = input.Normal;
				output.lightDir = input.LightDir.xyz;
				output.viewPos = input.Position;
				return output;
			}
		)";
	}
	else if (filename == "shaders/MoonShadow.vert")
	{
		// WOT (M3.3): depth-only orthographic pass along the moon direction (WoTMoonShadow.cpp)
		return R"(
			struct Input
			{
				float3 Position : AttrPos;
			};

			cbuffer MoonShadowUniforms
			{
				float4 MU;
				float4 MV;
				float4 MD;
				float4 MPad;
			}

			float4 main(Input input) : SV_Position
			{
				float u = dot(input.Position, MU.xyz) + MU.w;
				float v = dot(input.Position, MV.xyz) + MV.w;
				float d = dot(input.Position, MD.xyz) + MD.w;
				return float4(u * 2.0 - 1.0, 1.0 - v * 2.0, d, 1.0);
			}
		)";
	}
	else if (filename == "shaders/SpellShadow.vert")
	{
		// WOT (M4.2): one 90-degree face of a spell light's omnidirectional shadow map (WoTSpellShadow.cpp)
		return R"(
			struct Input
			{
				float3 Position : AttrPos;
			};

			cbuffer SpellShadowUniforms
			{
				float4 SLight;   // xyz light position (world), w field-of-view scale
				float4 SRight;   // xyz face right, w depth A
				float4 SUp;      // xyz face up, w depth B
				float4 SFwd;     // xyz face forward
			}

			float4 main(Input input) : SV_Position
			{
				float3 d = input.Position - SLight.xyz;
				float z = dot(d, SFwd.xyz);
				return float4(dot(d, SRight.xyz) * SLight.w, dot(d, SUp.xyz) * SLight.w, z * SRight.w + SUp.w, z);
			}
		)";
	}
	else if (filename == "shaders/AO.frag")
	{
		// WOT (M4.3): horizon-based ambient occlusion (GTAO slice integration), WoTAmbientOcclusion.cpp
		return R"(
			Texture2D<float4> texBase : register(t0);    // rgb baked lighting (0 = unlit), a linear view depth

			cbuffer AOConstants : register(b0)
			{
				float4 Proj;      // x RProjZ, y Aspect*RProjZ, z focal px, w radius
				float4 Viewport;  // offset xy, size zw (pixels)
				float4 Params;    // x intensity, y slices, z steps, w max distance
				float4 Params2;   // xy blur direction, z falloff fraction, w debug view
			}

			static const float PI = 3.14159265;
			static const float HALF_PI = 1.57079633;

			float depthAt(float2 px)
			{
				float4 b = texBase.Load(int3(int2(px), 0));
				return dot(b.rgb, float3(1.0, 1.0, 1.0)) > 0.0 ? b.a : 1.0e6;
			}

			float3 viewPos(float2 px, float z)
			{
				float2 uv = (px - Viewport.xy) / Viewport.zw;
				return float3((uv.x * 2.0 - 1.0) * Proj.x * z, (uv.y * 2.0 - 1.0) * Proj.y * z, z);
			}

			float ign(float2 p)
			{
				return frac(52.9829189 * frac(dot(p, float2(0.06711056, 0.00583715))));
			}

			float fastAcos(float x)
			{
				x = clamp(x, -1.0, 1.0);
				float r = (-0.156583 * abs(x) + HALF_PI) * sqrt(1.0 - abs(x));
				return x >= 0.0 ? r : PI - r;
			}

			float main(float4 pos : SV_Position) : SV_Target
			{
				float2 px = floor(pos.xy) + 0.5;
				float4 b = texBase.Load(int3(int2(pos.xy), 0));
				if (dot(b.rgb, float3(1.0, 1.0, 1.0)) <= 0.0 || b.a > Params.w)
					return 1.0;
				float z = b.a;
				float3 P = viewPos(px, z);
				// normal from the depth: per axis, the neighbour on the same surface (smaller step)
				float zl = depthAt(px + float2(-1, 0)), zr = depthAt(px + float2(1, 0));
				float zu = depthAt(px + float2(0, -1)), zd = depthAt(px + float2(0, 1));
				float3 dx = abs(zr - z) < abs(z - zl) ? viewPos(px + float2(1, 0), zr) - P : P - viewPos(px + float2(-1, 0), zl);
				float3 dy = abs(zd - z) < abs(z - zu) ? viewPos(px + float2(0, 1), zd) - P : P - viewPos(px + float2(0, -1), zu);
				float3 N = normalize(cross(dx, dy));
				if (dot(N, -P) < 0.0)
					N = -N;
				float3 V = normalize(-P);
				float R = Proj.w;
				float rPx = R * Proj.z / z;
				if (rPx < 1.5)
					return 1.0;
				rPx = min(rPx, 180.0);
				int S = (int)Params.y, K = (int)Params.z;
				float noiseA = ign(px);
				float noiseB = ign(px.yx + 17.0);
				float falloffRange = Params2.z * R;
				float falloffFrom = R * (1.0 - Params2.z);
				float vis = 0.0;
				[loop] for (int s = 0; s < S; s++)
				{
					float phi = (s + noiseA) / S * PI;
					float2 d = float2(cos(phi), sin(phi));
					float3 dir3 = float3(d, 0.0);
					float3 ortho = dir3 - dot(dir3, V) * V;
					float3 axis = normalize(cross(ortho, V));
					float3 pN = N - axis * dot(N, axis);
					float pl = length(pN) + 1e-4;
					float sgn = dot(ortho, pN) >= 0.0 ? 1.0 : -1.0;
					float n = sgn * fastAcos(saturate(dot(pN, V) / pl));
					float low0 = cos(n + HALF_PI), low1 = cos(n - HALF_PI);
					float hc0 = low0, hc1 = low1;
					[loop] for (int k = 0; k < K; k++)
					{
						float t = (k + noiseB) / K;
						t = t * t;                                  // denser near the pixel
						float2 o = d * max(t * rPx, 1.0 + k);
						float2 q0 = px + o, q1 = px - o;
						float z0 = depthAt(q0), z1 = depthAt(q1);
						float3 d0 = viewPos(q0, z0) - P, d1 = viewPos(q1, z1) - P;
						float l0 = length(d0), l1 = length(d1);
						float w0 = saturate((falloffFrom + falloffRange - l0) / falloffRange);
						float w1 = saturate((falloffFrom + falloffRange - l1) / falloffRange);
						hc0 = max(hc0, lerp(low0, dot(d0, V) / max(l0, 1e-3), w0));
						hc1 = max(hc1, lerp(low1, dot(d1, V) / max(l1, 1e-3), w1));
					}
					float h0 = -fastAcos(hc1);
					float h1 = fastAcos(hc0);
					h0 = n + max(h0 - n, -HALF_PI);
					h1 = n + min(h1 - n, HALF_PI);
					float sn = sin(n), cn = cos(n);
					float a0 = (cn + 2.0 * h0 * sn - cos(2.0 * h0 - n)) * 0.25;
					float a1 = (cn + 2.0 * h1 * sn - cos(2.0 * h1 - n)) * 0.25;
					vis += pl * (a0 + a1);
				}
				return saturate(vis / S);
			}
		)";
	}
	else if (filename == "shaders/AOBlur.frag")
	{
		// WOT (M4.3): depth-aware separable blur of the occlusion (9 taps)
		return R"(
			Texture2D<float4> texBase : register(t0);
			Texture2D<float> texOcc : register(t1);

			cbuffer AOConstants : register(b0)
			{
				float4 Proj;
				float4 Viewport;
				float4 Params;
				float4 Params2;   // xy blur direction
			}

			float main(float4 pos : SV_Position) : SV_Target
			{
				int2 p = int2(pos.xy);
				float4 b = texBase.Load(int3(p, 0));
				float c = texOcc.Load(int3(p, 0));
				if (dot(b.rgb, float3(1.0, 1.0, 1.0)) <= 0.0)
					return c;
				float z = b.a;
				int2 dir = int2(Params2.xy);
				float sum = c, wsum = 1.0;
				[unroll] for (int i = 1; i <= 4; i++)
				{
					float g = exp(-(i * i) / 8.0);
					[unroll] for (int sgn = -1; sgn <= 1; sgn += 2)
					{
						int2 q = p + dir * i * sgn;
						float4 bq = texBase.Load(int3(q, 0));
						if (dot(bq.rgb, float3(1.0, 1.0, 1.0)) <= 0.0)
							continue;
						float w = g * exp(-abs(bq.a - z) / (0.02 * z + 2.0));
						sum += texOcc.Load(int3(q, 0)) * w;
						wsum += w;
					}
				}
				return sum / wsum;
			}
		)";
	}
	else if (filename == "shaders/AOApply.frag")
	{
		// WOT (M4.3): colour -= (1 - ao) * intensity * baked lighting (reverse-subtract blend);
		// AO_VIEW: debug/comparison views (1 occlusion, 2 linear depth)
		return R"(
			Texture2D<float4> texBase : register(t0);
			Texture2D<float> texOcc : register(t1);

			cbuffer AOConstants : register(b0)
			{
				float4 Proj;
				float4 Viewport;
				float4 Params;    // x intensity
				float4 Params2;   // w debug view
			}

			float4 main(float4 pos : SV_Position) : SV_Target
			{
				int2 p = int2(pos.xy);
				float4 b = texBase.Load(int3(p, 0));
				float ao = texOcc.Load(int3(p, 0));
				#if defined(AO_VIEW)
				if (Params2.w > 1.5)
					return float4(saturate(b.a / 3000.0).xxx, 1.0);
				return float4(ao.xxx, 1.0);
				#else
				float occ = (1.0 - pow(ao, 1.8)) * Params.x;    // contrast: creases read, open walls stay
				return float4(b.rgb * occ, 0.0);
				#endif
			}
		)";
	}
	else if (filename == "shaders/Scene.frag")
	{
		return R"(
			struct Input
			{
				float4 pos : SV_Position;
				uint flags : PixelFlags;
				float2 texCoord : PixelTexCoordOne;
				float2 texCoord2 : PixelTexCoordTwo;
				float2 texCoord3 : PixelTexCoordThree;
				float2 texCoord4 : PixelTexCoordFour;
				float4 color : PixelColor;
				uint hitIndex : PixelHitIndex;
				float3 tangentU : PixelTangentU;
				float3 tangentV : PixelTangentV;
				float4 normal : PixelNormal;
				float3 lightDir : PixelLightDir;
				float3 viewPos : PixelViewPos;
			};

			struct Output
			{
				float4 outColor : SV_Target0;
				uint outHitIndex : SV_Target1;
				float4 outAO : SV_Target2;   // WOT (M4.3): baked lighting + view depth (opaque pipelines only)
			};

			SamplerState samplerTex : register(s0);
			SamplerState samplerTexLightmap : register(s1);
			SamplerState samplerTexMacro : register(s2);
			SamplerState samplerTexDetail : register(s3);
			SamplerState samplerTexNormal : register(s4);

			Texture2D tex : register(t0);
			Texture2D texLightmap : register(t1);
			Texture2D texMacro : register(t2);
			Texture2D texDetail : register(t3);
			Texture2D texNormal : register(t4);
			Texture2D texRough : register(t5);
			Texture2D texMoonShadow : register(t6);                  // WOT (M3.3) along the moon
			Texture2D texSkyShadow : register(t7);                   // WOT (M3.3) from the zenith
			SamplerComparisonState samplerMoon : register(s6);
			Texture2DArray texSpellShadow : register(t8);            // WOT (M4.2) spell light cube faces
			Texture2D texCharShadow : register(t9);                  // WOT (M4.3) characters along the moon
			#if defined(SCENE_DEPTH_MS)
			Texture2DMS<float4> texSceneDepth : register(t10);       // WOT (M4.7) the same under MSAA (sample 0)
			#define SCENE_DEPTH_AT(p) texSceneDepth.Load(int2(p), 0)
			#else
			Texture2D texSceneDepth : register(t10);                 // WOT (M4.6) view depth of the opaque scene (soft particles)
			#define SCENE_DEPTH_AT(p) texSceneDepth.Load(int3(p, 0))
			#endif
			SamplerComparisonState samplerSpell : register(s7);

			// WOT (M3.2): see WoTMaterialConstants in WoTMaterials.h
			cbuffer WoTMaterialUniforms : register(b1)
			{
				float4 WMode;        // x neutral diagnostic, y neutral ambient, z neutral intensity, w debug view
				float4 WNeutralDir;  // camera space, towards the light
				float4 WFill;        // rgb fill colour
				float4 WFillDir;     // camera space
				float4 WCamToWorld[3];
				float4 WCamOrigin;   // camera position (world)
				float4 WMoonU[2], WMoonV[2], WMoonD[2];   // shadow map mappings: 0 moon, 1 zenith
				float4 WMoonParams[2];  // x ready, y 1/resolution, z depth bias, w normal offset
				float4 WMoonSky;        // x open-sky share
				float4 WFog;            // M4.1: rgb colour, w density (0 = off)
				float4 WFogParams;      // M4.1: x start distance, y maximum opacity
				float4 WSpellInfo;      // M4.2: x light count, y debug view (spell light only)
				float4 WSpellPos[16];   // camera space, w radius
				float4 WSpellColor[16]; // linear colour * intensity, w source radius
				float4 WSpellParams[16];// x specular, y shadow slot + 1
				float4 WSpellShadow[2]; // world position of each shadow map, w far plane
				float4 WSpellShadowParams; // x 1/resolution, y near plane, z field-of-view scale
				float4 WCharU, WCharV, WCharD;  // M4.3 character moon-shadow map mapping
				float4 WCharParams;        // x ready, y 1/resolution, z depth bias, w normal offset
				float4 WGroundFog;         // M4.3: x base Z, y density, z falloff, w max opacity
				float4 WFogScatter;        // M4.3: x spell-light in-scattering
				float4 WParams0[128];  // x normal strength, y relief, z relief ambient, w green sign
				float4 WParams1[128];  // x specular, y has roughness, z two-channel (BC5) normal map
			}

			float3 toWorld(float3 v)
			{
				return float3(dot(WCamToWorld[0].xyz, v), dot(WCamToWorld[1].xyz, v), dot(WCamToWorld[2].xyz, v));
			}

			// WOT (M3.3): visibility of a camera-space point in shadow map m (3x3 comparison filter);
			// 1 without a map.
			float shadowMap(int m, float3 viewPos, float3 nCam)
			{
				if (WMoonParams[m].x < 0.5)
					return 1.0;
				float3 W = toWorld(viewPos) + WCamOrigin.xyz + toWorld(nCam) * WMoonParams[m].w;
				float2 uv = float2(dot(W, WMoonU[m].xyz) + WMoonU[m].w, dot(W, WMoonV[m].xyz) + WMoonV[m].w);
				float d = dot(W, WMoonD[m].xyz) + WMoonD[m].w - WMoonParams[m].z;
				float s = 0.0;
				[unroll] for (int y = -1; y <= 1; y++)
					[unroll] for (int x = -1; x <= 1; x++)
					{
						float2 o = uv + float2(x, y) * WMoonParams[m].y;
						s += m == 0 ? texMoonShadow.SampleCmpLevelZero(samplerMoon, o, d) : texSkyShadow.SampleCmpLevelZero(samplerMoon, o, d);
					}
				s /= 9.0;
				// M4.3: characters and props (last frame's meshes) along the moon, camera-centred map
				if (m == 0 && WCharParams.x > 0.5)
				{
					float3 Wc = toWorld(viewPos) + WCamOrigin.xyz + toWorld(nCam) * WCharParams.w;
					float2 uvc = float2(dot(Wc, WCharU.xyz) + WCharU.w, dot(Wc, WCharV.xyz) + WCharV.w);
					float dc = dot(Wc, WCharD.xyz) + WCharD.w - WCharParams.z;
					float c = 0.0;
					[unroll] for (int cy = -1; cy <= 1; cy++)
						[unroll] for (int cx = -1; cx <= 1; cx++)
							c += texCharShadow.SampleCmpLevelZero(samplerMoon, uvc + float2(cx, cy) * WCharParams.y, dc);
					s *= c / 9.0;
				}
				return s;
			}

			// WOT (M3.3): moonlight on a surface: the directional moon (shadowed along the moon)
			// plus a faint diffuse open-sky share (only where the zenith map sees the sky).
			float3 moonLight(float3 viewPos, float3 Ns, float3 Ng, out float3 skyPart)
			{
				float nl = saturate(dot(Ns, WFillDir.xyz));
				float direct = (nl > 0.0 && dot(Ng, WFillDir.xyz) > -0.05) ? nl * shadowMap(0, viewPos, Ng) : 0.0;
				float sky = 0.0;
				if (WMoonSky.x > 0.0)
				{
					float up = toWorld(Ns).z;
					sky = WMoonSky.x * (0.5 + 0.5 * up) * shadowMap(1, viewPos, Ng);
				}
				skyPart = WFill.rgb * sky;   // M4.3: the open-sky share is ambient light (ambient occlusion may darken it)
				return WFill.rgb * (direct + sky);
			}

)"
		R"(			// WOT (M4.2): face bases of the spell shadow maps (must match WoTSpellShadow.cpp)
			static const float3 SpellFaceR[6] = { float3(0,1,0), float3(0,-1,0), float3(-1,0,0), float3(1,0,0), float3(1,0,0), float3(1,0,0) };
			static const float3 SpellFaceU[6] = { float3(0,0,1), float3(0,0,1), float3(0,0,1), float3(0,0,1), float3(0,1,0), float3(0,-1,0) };
			static const float3 SpellFaceF[6] = { float3(1,0,0), float3(-1,0,0), float3(0,1,0), float3(0,-1,0), float3(0,0,1), float3(0,0,-1) };

			// Visibility of world point W (world normal Nw) from shadowed spell light 'slot' (4-tap PCF).
			float spellShadow(int slot, float3 W, float3 Nw)
			{
				float3 d = W - WSpellShadow[slot].xyz;
				float3 a = abs(d);
				int face = (a.x >= a.y && a.x >= a.z) ? (d.x >= 0.0 ? 0 : 1) : (a.y >= a.z ? (d.y >= 0.0 ? 2 : 3) : (d.z >= 0.0 ? 4 : 5));
				float z0 = max(dot(d, SpellFaceF[face]), WSpellShadowParams.y);
				float texelW = 2.0 * z0 * WSpellShadowParams.x;      // world size of one texel at this distance
				float3 d2 = d + Nw * (1.5 * texelW + 0.75);         // normal offset against acne
				float z = max(dot(d2, SpellFaceF[face]), WSpellShadowParams.y);
				float2 uv = float2(dot(d2, SpellFaceR[face]), dot(d2, SpellFaceU[face])) * (WSpellShadowParams.z / z);
				uv = float2(uv.x * 0.5 + 0.5, 0.5 - uv.y * 0.5);
				float far = WSpellShadow[slot].w, n = WSpellShadowParams.y;
				float ref = far / (far - n) - n * far / (far - n) / z;
				float slice = slot * 6 + face;
				float o = WSpellShadowParams.x * 0.8;
				float s = texSpellShadow.SampleCmpLevelZero(samplerSpell, float3(uv + float2(-o, -o), slice), ref)
					+ texSpellShadow.SampleCmpLevelZero(samplerSpell, float3(uv + float2(o, -o), slice), ref)
					+ texSpellShadow.SampleCmpLevelZero(samplerSpell, float3(uv + float2(-o, o), slice), ref)
					+ texSpellShadow.SampleCmpLevelZero(samplerSpell, float3(uv + float2(o, o), slice), ref);
				return s * 0.25;
			}

			// WOT (M4.2): sum of the spell lights at a camera-space point (diffuse, in lightmap units);
			// spec receives the specular part (light colour, not albedo).
			float3 spellLight(float3 viewPos, float3 Ns, float3 Ng, float specScale, inout float3 spec)
			{
				float3 sum = float3(0.0, 0.0, 0.0);
				int n = (int)WSpellInfo.x;
				float3 V = normalize(-viewPos);
				[loop] for (int i = 0; i < n; i++)
				{
					float3 L = WSpellPos[i].xyz - viewPos;
					float R = WSpellPos[i].w;
					float d2 = dot(L, L);
					if (d2 >= R * R)
						continue;
					float d = sqrt(d2);
					float3 l = L / max(d, 0.001);
					if (dot(Ng, l) < -0.05)
						continue;                                   // the light is behind this surface
					float nl = saturate(dot(Ns, l) * 0.88 + 0.12);   // slight wrap: grazing light still reads
					float s0 = WSpellColor[i].w;
					float q = d2 / (R * R);
					float win = saturate(1.0 - q * q);
					float att = win * win * s0 * s0 / (d2 + s0 * s0);   // 1 at the light, inverse square, windowed to 0 at R
					int slot = (int)WSpellParams[i].y;
					if (slot > 0)
						att *= spellShadow(slot - 1, toWorld(viewPos) + WCamOrigin.xyz, toWorld(Ng));
					float3 c = WSpellColor[i].rgb * att;
					sum += c * nl;
					float k = WSpellParams[i].x * specScale;
					if (k > 0.0)
					{
						float3 H = normalize(l + V);
						spec += c * k * pow(saturate(dot(Ns, H)), 28.0) * saturate(dot(Ng, l) * 4.0);
					}
				}
				// soft shoulder: a light next to a wall brightens it strongly but never burns it to white
				return sum / (1.0 + 0.4 * sum);
			}

)"
		R"(			float4 darkClamp(float4 c)
			{
				// Make all textures a little darker as some of the textures (i.e coronas) never become completely black as they should have
				float cutoff = 3.1/255.0;
				return float4(clamp((c.rgb - cutoff) / (1.0 - cutoff), 0.0, 1.0), c.a);
			}

			float4 textureTex(float2 uv) { return tex.Sample(samplerTex, uv); }
			float4 textureMacro(float2 uv) { return texMacro.Sample(samplerTexMacro, uv); }
			float4 textureLightmap(float2 uv) { return texLightmap.Sample(samplerTexLightmap, uv); }
			float4 textureDetail(float2 uv) { return texDetail.Sample(samplerTexDetail, uv); }

)"
		R"(			Output main(Input input)
			{
				Output output;

				float actorXBlending = (input.flags & 32) != 0 ? 1.5 : 1.0;
				float oneXBlending = (input.flags & 64) != 0 ? 1.0 : 2.0;

				float4 texel = darkClamp(textureTex(input.texCoord));
				output.outColor = texel * input.color;
				output.outColor.rgb *= actorXBlending;

				if ((input.flags & 2) != 0) // Macro texture
				{
					output.outColor *= darkClamp(textureMacro(input.texCoord3));
				}

				float3 aoBase = float3(0.0, 0.0, 0.0);   // WOT (M4.3) what the ambient occlusion may darken
				bool normalMapped = (input.flags & 128) != 0;
				bool vertexLit = (input.flags & 32768) != 0;     // M3.3 mesh material (prototype)
				bool hasNormal = (input.flags & 65536) != 0;     // M3.3 mesh vertex normal valid
				float3 Ng = normalize(input.normal.xyz);
				bool moonOn = dot(WFill.rgb, float3(1.0, 1.0, 1.0)) > 0.0;
				float3 Ns = Ng;
				uint slot = (input.flags >> 8) & 127;
				if (normalMapped)
				{
					float4 p0 = WParams0[slot];
					float3 n = texNormal.Sample(samplerTexNormal, input.texCoord).xyz * 2.0 - 1.0;
					if (WParams1[slot].z > 0.0)
						n.z = sqrt(saturate(1.0 - dot(n.xy, n.xy)));   // BC5: x/y stored, z rebuilt
					n.y *= p0.w;            // OpenGL maps: +G points to -V (up in the image)
					n.xy *= p0.x;
					float3 T = normalize(input.tangentU);
					float3 B = normalize(input.tangentV);
					Ns = normalize(n.x * T + n.y * B + max(n.z, 0.0) * Ng);
				}

				if ((input.flags & 1) != 0) // Lightmap
				{
					float3 albedo = output.outColor.rgb;
					float3 lm = textureLightmap(input.texCoord2).rgb * oneXBlending;
					float3 L = Ng;
					float reliefFactor = 1.0;
					if (WMode.x > 0.0)
					{
						// Neutral-light diagnostic: one directional light + ambient replace the lightmap.
						lm = (WMode.y + (1.0 - WMode.y) * saturate(dot(Ns, WNeutralDir.xyz))) * WMode.z;
						L = WNeutralDir.xyz;
					}
					else if (normalMapped)
					{
						// Lightmap-preserving relief: the baked intensity is redistributed over the normal
						// map along the estimated dominant light direction; exactly 1 for Ns == Ng.
						float4 p0 = WParams0[slot];
						float dl = length(input.lightDir);
						if (dl > 1e-4)
						{
							L = input.lightDir / dl;
							float a = p0.z;
							float rm = a + (1.0 - a) * saturate(dot(Ns, L));
							float rg = a + (1.0 - a) * saturate(dot(Ng, L));
							float r = clamp(rm / max(rg, 0.05), 0.2, 3.0);
							reliefFactor = max(lerp(1.0, r, saturate(dl) * p0.y), 0.0);
							lm *= reliefFactor;
						}
					}
					output.outColor.rgb = albedo * lm;
					aoBase = output.outColor.rgb;
					if (normalMapped && WParams1[slot].x > 0.0)
					{
						float rough = WParams1[slot].y > 0.0 ? texRough.Sample(samplerTexNormal, input.texCoord).r : 0.85;
						float3 V = normalize(-input.viewPos);
						float3 H = normalize(L + V);
						float specPow = lerp(48.0, 6.0, rough);
						float spec = WParams1[slot].x * (1.0 - rough) * (1.0 - rough) * pow(saturate(dot(Ns, H)), specPow);
						output.outColor.rgb += spec * dot(lm, float3(0.299, 0.587, 0.114));
					}
					if (moonOn)
					{
						float3 skyPart;
						output.outColor.rgb += albedo * moonLight(input.viewPos, Ns, Ng, skyPart);
						aoBase += albedo * skyPart;
					}
					if (WSpellInfo.x > 0.0)
					{
						float3 spec = float3(0.0, 0.0, 0.0);
						float3 sl = spellLight(input.viewPos, Ns, Ng, normalMapped ? max(WParams1[slot].x * 2.0, 0.6) : 0.35, spec);
						output.outColor.rgb += albedo * sl + spec;
						if (WSpellInfo.y > 0.0)
							output.outColor.rgb = sl * 0.5;
					}
					if (normalMapped && WMode.w >= 0.5 && WMode.w < 3.5)
					{
						if (WMode.w < 1.5) output.outColor.rgb = toWorld(Ns) * 0.5 + 0.5;          // 1: world shading normal
						else if (WMode.w < 2.5) output.outColor.rgb = reliefFactor * 0.5;           // 2: relief factor (0.5 = none)
						else output.outColor.rgb = toWorld(L) * 0.5 + 0.5;                          // 3: light direction
					}
					float3 skyDbg;
					if (WMode.w >= 3.5 && WMode.w < 4.5) output.outColor.rgb = moonLight(input.viewPos, Ng, Ng, skyDbg) / max(WFill.b, 1e-4) * 0.5; // 4: moonlight (direct + sky), scaled
					if (WMode.w >= 4.5 && WMode.w < 5.5) output.outColor.rgb = toWorld(Ng) * 0.5 + 0.5;               // 5: geometric normal
				}
				else if (hasNormal)
				{
					// M3.3: lit mesh polygon (vertex light already in input.color, moonlight added on the CPU)
					float3 L = Ng;
					float reliefFactor = 1.0;
					if (vertexLit && normalMapped)
					{
						float4 p0 = WParams0[slot];
						float dl = length(input.lightDir);
						if (WMode.x > 0.0)
						{
							float3 albedoN = darkClamp(textureTex(input.texCoord)).rgb;
							output.outColor.rgb = albedoN * (WMode.y + (1.0 - WMode.y) * saturate(dot(Ns, WNeutralDir.xyz))) * WMode.z;
						}
						else if (dl > 1e-4)
						{
							L = input.lightDir / dl;
							float a = p0.z;
							float rm = a + (1.0 - a) * saturate(dot(Ns, L));
							float rg = a + (1.0 - a) * saturate(dot(Ng, L));
							reliefFactor = max(lerp(1.0, clamp(rm / max(rg, 0.05), 0.2, 3.0), saturate(dl) * p0.y), 0.0);
							output.outColor.rgb *= reliefFactor;
						}
						if (WMode.w >= 0.5 && WMode.w < 1.5) output.outColor.rgb = toWorld(Ns) * 0.5 + 0.5;
						if (WMode.w >= 1.5 && WMode.w < 2.5) output.outColor.rgb = reliefFactor * 0.5;
					}
					aoBase = output.outColor.rgb;
					// M3.3 B2: the same moonlight (and shadow map) as on BSP, added to the vertex light
					if (moonOn && (input.flags & 131072) == 0)
					{
						float3 skyPart;
						output.outColor.rgb += texel.rgb * moonLight(input.viewPos, Ns, Ng, skyPart);
						aoBase += texel.rgb * skyPart;
					}
					if (WSpellInfo.x > 0.0)
					{
						float3 spec = float3(0.0, 0.0, 0.0);
						float3 sl = spellLight(input.viewPos, Ns, Ng, 0.5, spec);
						output.outColor.rgb += texel.rgb * sl * actorXBlending + spec;
						if (WSpellInfo.y > 0.0)
							output.outColor.rgb = sl * 0.5;
					}
					float3 skyDbg;
					if (WMode.w >= 3.5 && WMode.w < 4.5) output.outColor.rgb = moonLight(input.viewPos, Ng, Ng, skyDbg) / max(WFill.b, 1e-4) * 0.5;
					if (WMode.w >= 4.5 && WMode.w < 5.5) output.outColor.rgb = toWorld(Ng) * 0.5 + 0.5;
				}

)"
		R"(				#if defined(BLEND_MOD)
				// WOT (M4.6.1): a modulator is never lit. Moonlight and spell light added to a modulated polygon pushed
				// it towards white: dark modulators (the Myrddraal's blood, smoke) brightened the scene instead of
				// darkening it - white blobs, cyan over the red damage flash. Same result as the original look.
				output.outColor = texel * input.color;
				output.outColor.rgb *= actorXBlending;
				aoBase = float3(0.0, 0.0, 0.0);
				#endif
				if ((input.flags & 4) != 0) // Detail texture
				{
					float fadedistance = 380.0f;
					float a = clamp(2.0f - (1.0f / input.pos.w) / fadedistance, 0.0f, 1.0f);
					float4 detailColor = (textureDetail(input.texCoord4) - 0.5) * 0.5 + 1.0;
					output.outColor.rgb = lerp(output.outColor.rgb, output.outColor.rgb * detailColor.rgb, a);
				}
				else if ((input.flags & 8) != 0) // Fog map
				{
					float4 fogcolor = textureDetail(input.texCoord4);
					output.outColor.rgb = fogcolor.rgb + output.outColor.rgb * (1.0 - fogcolor.a);
				}
				else if ((input.flags & 16) != 0) // Fog color
				{
					float4 fogcolor = float4(input.texCoord2, input.texCoord3);
					output.outColor.rgb = fogcolor.rgb + output.outColor.rgb * (1.0 - fogcolor.a);
				}

				#if defined(ALPHATEST)
				if (output.outColor.a < 0.5) discard;
				#endif

				// WOT (M4.1): distance fog of the co-op atmosphere, by blend mode of the pipeline
				// WOT (M4.3): plus a ground layer (exponential in height) and the spell lights' glow in the mist
				float fogF = 0.0;
				if (WFog.w > 0.0)
				{
					float viewLen = length(input.viewPos);
					float fogDist = max(viewLen - WFogParams.x, 0.0);
					fogF = (1.0 - exp(-fogDist * WFog.w)) * WFogParams.y;
					if (WGroundFog.y > 0.0)
					{
						float zc = WCamOrigin.z, zp = toWorld(input.viewPos).z + WCamOrigin.z;
						float H = WGroundFog.z;
						float ec = exp(-(zc - WGroundFog.x) / H);
						float dz = zp - zc;
						float lineInt = abs(dz) > 1.0 ? (ec - exp(-(zp - WGroundFog.x) / H)) * H / dz : ec;
						float od = WGroundFog.y * max(viewLen - 40.0, 0.0) * max(lineInt, 0.0);
						float gF = (1.0 - exp(-od)) * WGroundFog.w;
						fogF = 1.0 - (1.0 - fogF) * (1.0 - gF);
					}
					#if defined(BLEND_ADD)
					output.outColor.rgb *= 1.0 - fogF;
					#elif defined(BLEND_MOD)
					output.outColor.rgb = lerp(output.outColor.rgb, float3(0.5, 0.5, 0.5), fogF);
					#else
					output.outColor.rgb = lerp(output.outColor.rgb, WFog.rgb, fogF);
					// spell lights glow in the mist: single scattering of each light along the view ray
					if (WFogScatter.x > 0.0 && WSpellInfo.x > 0.0)
					{
						float3 Dv = input.viewPos / max(viewLen, 1e-3);
						float medium = WFog.w * WFogParams.y + WGroundFog.y * WGroundFog.w * 0.5;
						int n = (int)WSpellInfo.x;
						[loop] for (int i = 0; i < n; i++)
						{
							float3 Lc = WSpellPos[i].xyz;
							float t0 = dot(Lc, Dv);
							float s0 = WSpellColor[i].w;
							float h = max(length(Lc - Dv * t0), s0 * 0.6);
							float R = WSpellPos[i].w;
							if (h >= R)
								continue;
							float integ = (atan((viewLen - t0) / h) - atan(-t0 / h)) / h;
							float win = saturate(1.0 - h / R);
							// a light at the viewer's shoulder (the own Light Orb) would veil the whole view: fade it out
							float nearK = saturate(length(Lc) / 500.0);
							output.outColor.rgb += WSpellColor[i].rgb * (s0 * s0 * integ * medium * WFogScatter.x * win * win * nearK * nearK);
						}
					}
					#endif
				}

				// WOT (M4.6): soft particles - a world sprite fades where it meets solid geometry (no hard edge
				// across walls and floors); 0 depth = no depth bound, never a fade
				#if defined(BLEND_ADD) || defined(BLEND_MOD)
				if ((input.flags & 262144) != 0 && WFogScatter.y > 0.0)
				{
					float sceneZ = SCENE_DEPTH_AT(input.pos.xy).a;
					if (sceneZ > 0.0)
					{
						float dist = input.texCoord2.x > 0.0 ? input.texCoord2.x : WFogScatter.y;   // the sprite's own size
						float soft = saturate((sceneZ - input.viewPos.z) / dist);
						#if defined(BLEND_ADD)
						output.outColor *= soft;
						#else
						output.outColor.rgb = lerp(float3(0.5, 0.5, 0.5), output.outColor.rgb, soft);
						#endif
					}
				}
				#endif

				output.outColor = clamp(output.outColor, 0.0, 1.0);

				// WOT (M4.3): blended pipelines do not write this target (blend state); unlit = no receiver
				output.outAO = float4(min(aoBase, output.outColor.rgb) * (1.0 - fogF), input.viewPos.z);

				output.outHitIndex = input.hitIndex;
				return output;
			}
		)";
	}
	else if (filename == "shaders/PPStep.vert")
	{
		return R"(
			struct Input
			{
				float2 pos : AttrPos;
			};

			struct Output
			{
				float4 pos : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			Output main(Input input)
			{
				Output output;
				output.pos = float4(input.pos, 0.0, 1.0);
				output.texCoord = input.pos * 0.5 + 0.5;
				return output;
			}
		)";
	}
	else if (filename == "shaders/Present.frag")
	{
		return R"(
			struct Input
			{
				float4 fragCoord : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			struct Output
			{
				float4 outColor : SV_Target;
			};

			cbuffer PresentPushConstants
			{
				float Contrast;
				float Saturation;
				float Brightness;
				float HdrScale;
				float4 GammaCorrection;
			}

			SamplerState samplerTex
			{
				Filter = MIN_MAG_MIP_LINEAR;
				AddressU = Clamp;
				AddressV = Clamp;
			};

			SamplerState samplerDither
			{
				Filter = MIN_MAG_MIP_POINT;
				AddressU = Wrap;
				AddressV = Wrap;
			};

			Texture2D tex;
			Texture2D texDither;

			float3 dither(float3 c, float4 FragCoord)
			{
				float2 texSize;
				texDither.GetDimensions(texSize.x, texSize.y);
				float threshold = texDither.Sample(samplerDither, FragCoord.xy / texSize).r;
				return floor(c.rgb * 255.0 + threshold) / 255.0;
			}

			float3 linearHdr(float3 c)
			{
				return pow(c, float3(2.2, 2.2, 2.2)) * HdrScale;
			}

			#if defined(GAMMA_MODE_D3D9)

			float3 gammaCorrect(float3 c)
			{
				return pow(c, GammaCorrection.xyz);
			}

			#elif defined(GAMMA_MODE_XOPENGL)

			// Returns maximum of first 3 components
			float max3( float3 v)
			{
				return max(max(v.x, v.y), v.z);
			}
			float max3( float4 v)
			{
				return max(max(v.x, v.y), v.z);
			}

			// Returns square of argument
			float square_f( float f)
			{
				return f*f;
			}

			float3 gammaCorrect(float3 c)
			{
				c = clamp(c, 0.0, 1.0); // XOpenGLDrv doesn't use a half-float scene buffer

				if (GammaCorrection.w > 1.0)
				{
					// Obtains a multiplier required to offset value according to the following
					// formula: ((1 - (2 * value - 1)^2) * 0.25)
					// It has the shape of a parabola with roots in 0,1 and maximum at f(x=0.5)=0.25
					float CCValue = max(max3(c), 0.001);
					float CC = (1.0 - square_f(2.0 * CCValue - 1.0)) * 0.25  * (GammaCorrection.w - 1.0);
					c = clamp( c * ((CCValue+CC) / CCValue), 0.0, 1.0);
				}
				else if (GammaCorrection.w < 1.0)
				{
					// Downscale brightness
					c *= GammaCorrection.w;
				}

				return pow(c, GammaCorrection.xyz);
			}

			#endif

			#if defined(COLOR_CORRECT_MODE0)
			float3 colorCorrect(float3 c)
			{
				float v = c.r + c.g + c.b;
				float3 valgray = float3(v, v, v) * (1 - Saturation) / 3 + c * Saturation;
				float3 val = valgray * Contrast - (Contrast - 1.0) * 0.5;
				val += Brightness * 0.5;
				return max(val, float3(0.0, 0.0, 0.0));
			}
			#elif defined(COLOR_CORRECT_MODE1)
			float3 colorCorrect(float3 c)
			{
				float v = dot(c, float3(0.3, 0.56, 0.14));
				float3 valgray = lerp(float3(v, v, v), c, Saturation);
				float3 val = valgray * Contrast - (Contrast - 1.0) * 0.5;
				val += Brightness * 0.5;
				return max(val, float3(0.0, 0.0, 0.0));
			}
			#elif defined(COLOR_CORRECT_MODE2)
			float3 colorCorrect(float3 c)
			{
				float v = pow(dot(pow(c, float3(2.2, 2.2, 2.2)), float3(0.2126, 0.7152, 0.0722)), 1.0/2.2);
				float3 valgray = lerp(float3(v, v, v), c, Saturation);
				float3 val = valgray * Contrast - (Contrast - 1.0) * 0.5;
				val += Brightness * 0.5;
				return max(val, float3(0.0, 0.0, 0.0));
			}
			#else
			float3 colorCorrect(float3 c) { return c; }
			#endif

			Output main(Input input)
			{
				Output output;
				// WOT (M4.6.1): never below black. The AO pass subtracts darkening from baked light; over a dark blended
				// sprite drawn after the opaque scene (the Myrddraal's black smoke) that went negative, and the gamma of a
				// negative value is NaN - flat white, cyan and green blocks on the screen
				float3 color = gammaCorrect(colorCorrect(max(tex.Sample(samplerTex, input.texCoord).rgb, 0.0)));
			#if defined(HDR_MODE)
				output.outColor = float4(linearHdr(color), 1.0f);
			#else
				output.outColor = float4(dither(color, input.fragCoord), 1.0f);
			#endif
				return output;
			}
		)";
	}
	else if (filename == "shaders/HitResolve.frag")
	{
		return R"(
			struct Input
			{
				float4 fragCoord : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			struct Output
			{
				uint outHitIndex : SV_Target;
			};

			Texture2DMS<uint> tex;

			Output main(Input input)
			{
				Output output;
				output.outHitIndex = tex.Load(int2(input.fragCoord.xy), 0);
				return output;
			}
		)";
	}
	else if (filename == "shaders/BloomExtract.frag")
	{
		return R"(
			struct Input
			{
				float4 fragCoord : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			struct Output
			{
				float4 outColor : SV_Target;
			};

			SamplerState samplerTex
			{
				Filter = MIN_MAG_MIP_LINEAR;
				AddressU = Clamp;
				AddressV = Clamp;
			};

			Texture2D tex;

			Output main(Input input)
			{
				Output output;
				output.outColor = float4(max(tex.Sample(samplerTex, input.texCoord).rgb - 1.0, 0.0), 0.0);
				return output;
			}
		)";
	}
	else if (filename == "shaders/BloomCombine.frag")
	{
		return R"(
			struct Input
			{
				float4 fragCoord : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			struct Output
			{
				float4 outColor : SV_Target;
			};

			SamplerState samplerTex
			{
				Filter = MIN_MAG_MIP_LINEAR;
				AddressU = Clamp;
				AddressV = Clamp;
			};

			Texture2D tex;

			Output main(Input input)
			{
				Output output;
				output.outColor = tex.Sample(samplerTex, input.texCoord);
				return output;
			}
		)";
	}
	else if (filename == "shaders/Blur.frag")
	{
		return R"(
			struct Input
			{
				float4 fragCoord : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			struct Output
			{
				float4 outColor : SV_Target;
			};

			cbuffer BloomPushConstants
			{
				float SampleWeights0;
				float SampleWeights1;
				float SampleWeights2;
				float SampleWeights3;
				float SampleWeights4;
				float SampleWeights5;
				float SampleWeights6;
				float SampleWeights7;
			}

			SamplerState samplerTex
			{
				Filter = MIN_MAG_MIP_LINEAR;
				AddressU = Clamp;
				AddressV = Clamp;
			};

			Texture2D tex;

			Output main(Input input)
			{
				Output output;
			#if defined(BLUR_HORIZONTAL)
				output.outColor =
					tex.Sample(samplerTex, input.texCoord, int2( 0, 0)) * SampleWeights0 +
					tex.Sample(samplerTex, input.texCoord, int2( 1, 0)) * SampleWeights1 +
					tex.Sample(samplerTex, input.texCoord, int2(-1, 0)) * SampleWeights2 +
					tex.Sample(samplerTex, input.texCoord, int2( 2, 0)) * SampleWeights3 +
					tex.Sample(samplerTex, input.texCoord, int2(-2, 0)) * SampleWeights4 +
					tex.Sample(samplerTex, input.texCoord, int2( 3, 0)) * SampleWeights5 +
					tex.Sample(samplerTex, input.texCoord, int2(-3, 0)) * SampleWeights6;
			#else
				output.outColor =
					tex.Sample(samplerTex, input.texCoord, int2(0, 0)) * SampleWeights0 +
					tex.Sample(samplerTex, input.texCoord, int2(0, 1)) * SampleWeights1 +
					tex.Sample(samplerTex, input.texCoord, int2(0,-1)) * SampleWeights2 +
					tex.Sample(samplerTex, input.texCoord, int2(0, 2)) * SampleWeights3 +
					tex.Sample(samplerTex, input.texCoord, int2(0,-2)) * SampleWeights4 +
					tex.Sample(samplerTex, input.texCoord, int2(0, 3)) * SampleWeights5 +
					tex.Sample(samplerTex, input.texCoord, int2(0,-3)) * SampleWeights6;
			#endif
				return output;
			}
		)";
	}

	else if (filename == "shaders/Distort.vert" || filename == "shaders/Distort.frag")
	{
		// WOT (M4.7): screen-space distortion (WoTDistort.cpp) - a camera-facing quad at the effect's depth samples the scene
		// copy with an offset: 1 pressure (radial push in a soft shell), 2 heat (rising shimmer), 3 ring (thin ring)
		std::string common = R"(
			Texture2D SceneCopy : register(t0);
			SamplerState samplerLinear : register(s0);

			cbuffer StrandFrame : register(b0)
			{
				float4x4 ObjectToProjection;
				float4 CamOrigin;   // xyz world, w time (s)
				float4 CamX;
				float4 CamY;
				float4 CamZ;
				float4 Opt;
				float4 Opt2;        // y, z: viewport size in pixels
			};

			cbuffer DistortInstance : register(b1)
			{
				float4 C;       // centre (world), w radius
				float4 Par;     // x strength (pixels at 1080p), y kind, z phase (s)
			};

			struct VOut
			{
				float4 pos : SV_Position;
				float2 q : DistortQ;        // position on the quad, -1..1
			};
		)";
		if (filename == "shaders/Distort.vert")
			return common + R"(
			VOut main(uint vid : SV_VertexID)
			{
				VOut o;
				uint c = vid % 6;
				float2 q = float2((c == 1 || c == 2 || c == 4) ? 1.0 : -1.0, (c == 2 || c == 4 || c == 5) ? 1.0 : -1.0);
				float3 v = C.xyz - CamOrigin.xyz;
				float3 ctr = float3(dot(v, CamX.xyz), dot(v, CamY.xyz), dot(v, CamZ.xyz));
				float z = max(ctr.z, 2.0);
				float3 cam = float3((ctr.xy + q * C.w) * (z / max(ctr.z, 2.0)), z);
				o.pos = mul(ObjectToProjection, float4(cam, 1.0));
				o.q = q;
				return o;
			}
			)";
		return common + R"(
			float hash2(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
			float noise2(float2 p)
			{
				float2 i = floor(p), f = frac(p);
				f = f * f * (3.0 - 2.0 * f);
				return lerp(lerp(hash2(i), hash2(i + float2(1, 0)), f.x), lerp(hash2(i + float2(0, 1)), hash2(i + float2(1, 1)), f.x), f.y);
			}

			float4 main(VOut input) : SV_Target0
			{
				float r = length(input.q);
				if (r >= 1.0)
					discard;
				float2 vp = max(Opt2.yz, float2(1.0, 1.0));
				float2 uv = input.pos.xy / vp;
				float px = Par.x * vp.y / 1080.0;
				float t = CamOrigin.w + Par.z;
				float2 off = float2(0.0, 0.0);
				float2 dir = r > 1e-3 ? input.q / r : float2(0.0, 0.0);   // quad +y is screen down, like uv: outward on screen
				if (Par.y < 1.5)
				{
					// pressure: air pushed outward in a soft shell, a slight beat
					float shell = smoothstep(0.05, 0.45, r) * (1.0 - smoothstep(0.55, 1.0, r));
					off = -dir * px * shell * (0.75 + 0.25 * sin(t * 18.0 - r * 9.0));
				}
				else if (Par.y < 2.5)
				{
					// heat: shimmer rising through the area, strongest in the middle
					float2 p = input.q * 3.0 + float2(0.0, t * 1.6);
					float2 n = float2(noise2(p) - 0.5, noise2(p + 17.3) - 0.5);
					off = n * 2.0 * px * (1.0 - r * r);
				}
				else
				{
					// ring: a thin pressure ring near the edge of the area (the area itself grows)
					float ring = exp(-pow((r - 0.82) / 0.09, 2.0));
					off = -dir * px * ring;
				}
				float3 col = SceneCopy.Sample(samplerLinear, uv + off / vp).rgb;
				float a = 1.0 - smoothstep(0.75, 1.0, r);
				return float4(col, a);
			}
			)";
	}

	else if (filename == "shaders/GlowComposite.frag")
	{
		// WOT (M4.7): local glow of the One Power - two blur radii of the glow target, added to the scene colour
		return R"(
			struct Input
			{
				float4 fragCoord : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			cbuffer GlowConstants : register(b0)
			{
				float4 Weights;     // x near (half resolution), y wide (quarter), z overall
			};

			SamplerState samplerLinear : register(s0);
			Texture2D glowNear : register(t0);
			Texture2D glowWide : register(t1);

			float4 main(Input input) : SV_Target
			{
				// the post-process quad's v runs bottom-up; the near level was drawn with the scene's own projection (top-down),
				// the wide level comes through the bloom pass's downscale, which already flips it
				float2 uv = float2(input.texCoord.x, 1.0 - input.texCoord.y);
				float3 c = glowNear.Sample(samplerLinear, uv).rgb * Weights.x + glowWide.Sample(samplerLinear, input.texCoord).rgb * Weights.y;
				return float4(c * Weights.z, 0.0);
			}
		)";
	}

	else if (filename == "shaders/Globe.vert" || filename == "shaders/Globe.frag")
	{
		// WOT (M4.6.1): luminous globes (WoTGlobes.cpp) - the Light Orb as a sphere impostor: an opaque, shaded luminous
		// body (premultiplied alpha) and a soft additive halo, both depth-aware. The quad faces the camera at constant
		// depth, so on screen it is an exact square around the globe's centre: the silhouette is always round (a
		// true-perspective sphere near the edge of a wide view projects as an egg, which reads as wrong in play).
		std::string common = R"(
			Texture2D SceneDepth : register(t1);

			cbuffer StrandFrame : register(b0)
			{
				float4x4 ObjectToProjection;
				float4 CamOrigin;   // xyz world, w time (s)
				float4 CamX;        // camera axes in the world (x right, y down, z forward); w focal length in pixels
				float4 CamY;        // w soft fade on (scene depth available)
				float4 CamZ;
				float4 Opt;
				float4 Opt2;
			};

			cbuffer GlobeInstance : register(b1)
			{
				float4 C;       // centre (world), w radius
				float4 Body;    // rgb body colour (linear), w opacity of the body
				float4 Halo;    // rgb halo colour, w halo strength
				float4 Par;     // x intensity, y halo extent (radii), z seed, w flags
			};

			struct VOut
			{
				float4 pos : SV_Position;
				float3 uvz : GlobeUV;       // xy: position on the disc in radii (x right, y down), z: centre view depth
			};

			float3 CamSpace(float3 w)
			{
				float3 v = w - CamOrigin.xyz;
				return float3(dot(v, CamX.xyz), dot(v, CamY.xyz), dot(v, CamZ.xyz));
			}
		)";
		if (filename == "shaders/Globe.vert")
			return common + R"(
			VOut main(uint vid : SV_VertexID)
			{
				VOut o;
				uint c = vid % 6;
				float2 q = float2((c == 1 || c == 2 || c == 4) ? 1.0 : -1.0, (c == 2 || c == 4 || c == 5) ? 1.0 : -1.0);
				float3 ctr = CamSpace(C.xyz);
				float ext = max(Par.y, 1.1);
				// the quad sits just in front of the sphere (the depth test keeps it whole), scaled to keep its size on screen
				float zf = max(ctr.z - C.w * 1.02, 1.5);
				float k = zf / max(ctr.z, 1.5);
				float3 cam = float3((ctr.xy + q * ext * C.w) * k, zf);
				o.pos = mul(ObjectToProjection, float4(cam, 1.0));
				o.uvz = float3(q * ext, ctr.z);
				return o;
			}
			)";
		return common + R"(
			float4 main(VOut input) : SV_Target0
			{
				float2 uv = input.uvz.xy;
				float r = length(uv);
				float R = C.w;
				float zc = input.uvz.z;
				float sceneZ = CamY.w > 0.5 ? SceneDepth.Load(int3(input.pos.xy, 0)).a : 0.0;
				float time = CamOrigin.w + Par.z;

				// body: a round limb, anti-aliased over about one pixel
				float aa = max(fwidth(r), 1e-4);
				float edge = saturate((1.0 - r) / (1.3 * aa) + 0.5);
				float mu = sqrt(saturate(1.0 - r * r));                  // 1 facing the viewer, 0 at the limb
				float3 n = float3(uv.x, uv.y, -mu);
				// living light, never lightning: a slow soft drift of brightness over the surface
				float swirl = sin(dot(n, float3(4.1, 2.7, 3.3)) + time * 0.8) * sin(dot(n, float3(-2.3, 3.9, 1.7)) - time * 0.55);
				// shading that reads as a sphere, not a flat disc: bright heart, a long soft fall towards the limb
				float lum = 0.5 + 0.32 * sqrt(mu) + 0.28 * pow(mu, 4.0) + 0.04 * swirl;
				float peak = max(max(Body.r, Body.g), Body.b);
				float3 body = lerp(Body.rgb, peak.xxx, 0.8 * pow(mu, 2.5)) * lum;   // white heart, the Source's colour at the rim
				float a = Body.w * edge;
				if (zc <= R)
					a *= 0.35;                                           // the viewer at or inside it: a veil, not a wall
				if (sceneZ > 0.0)
					a *= saturate((sceneZ - (zc - R * mu)) / max(R * 0.2, 0.5));   // the world in front hides it, softly

				// halo: soft light around the limb (restrained), fading where the world is close
				float s = max(r - 1.0, 0.0);
				float ext = max(Par.y, 1.1) - 1.0;
				float halo = (0.55 * exp(-s * 3.4) + 0.14 * exp(-s * 0.9)) * (1.0 - smoothstep(ext * 0.55, ext, s));
				if (sceneZ > 0.0)
					halo *= saturate((sceneZ - (zc - R)) / max(R * 1.5, 1.0));
				float3 col = body * (a * Par.x) + Halo.rgb * (Halo.w * halo * (1.0 - a));
				#if defined(GLOW)
				// M4.7 local glow: the globe's own light, spread by the blur (the halo above stays the near, crisp part)
				float vis = 1.0;
				float sceneZg = CamY.w > 0.5 ? SceneDepth.Load(int3(input.pos.xy * Opt2.x, 0)).a : 0.0;
				if (sceneZg > 0.0 && sceneZg < zc - R)
					vis = 0.0;
				// restrained: the glow must not wash the globe's own shading into a flat white disc (owner, M4.6.1)
				// only the limb feeds the glow: the bloom spreads outward, the heart keeps its shading
				float rim = pow(saturate(1.0 - mu), 1.5);
				return float4(Body.rgb * (Body.w * edge * Par.x * 0.8 * rim * vis), 0.0);
				#endif
				return float4(col, a);
			}
			)";
	}

	else if (filename == "shaders/FlameComposite.frag")
	{
		// WOT (M4.7.1): the half-resolution flames over the scene colour (premultiplied alpha; same orientation as the glow's near level)
		return R"(
			struct Input
			{
				float4 fragCoord : SV_Position;
				float2 texCoord : PixelTexCoord;
			};

			SamplerState samplerLinear : register(s0);
			Texture2D flames : register(t0);

			float4 main(Input input) : SV_Target
			{
				return flames.Sample(samplerLinear, float2(input.texCoord.x, 1.0 - input.texCoord.y));
			}
		)";
	}

	else if (filename == "shaders/Flame.vert" || filename == "shaders/Flame.frag")
	{
		// WOT (M4.7.1): procedural flame volumes (WoTFlames.cpp) - the back faces of a box round the volume, ray-marched per pixel
		std::string common = R"(
			Texture2D SceneDepth : register(t1);

			cbuffer StrandFrame : register(b0)
			{
				float4x4 ObjectToProjection;
				float4 CamOrigin;   // xyz world, w time (s)
				float4 CamX;        // camera axes in the world (x right, y down, z forward); w focal length
				float4 CamY;        // w scene depth available
				float4 CamZ;
				float4 Opt;
				float4 Opt2;
			};

			cbuffer FlameInstance : register(b1)
			{
				float4 O;    // origin, w kind (1 tube, 2 ball)
				float4 A;    // axis, w length
				float4 Sh;   // R0, R1, shell, seed
				float4 Lk;   // heat, smoke, density, flow speed
				float4 Ex;   // age, bend, steps, -
			};

			struct VOut
			{
				float4 pos : SV_Position;
				float3 world : FlameWorld;
			};

			// the volume's frame: X along the axis, Z as close to world up as the axis allows
			void Frame(out float3 X, out float3 Y, out float3 Z)
			{
				X = normalize(A.xyz);
				float3 up = float3(0.0, 0.0, 1.0);
				Z = up - X * dot(up, X);
				if (length(Z) < 1e-3)
					Z = cross(X, float3(1.0, 0.0, 0.0));
				Z = normalize(Z);
				Y = cross(Z, X);
			}

			void Bounds(out float3 lo, out float3 hi)
			{
				if (O.w < 1.5 || O.w > 2.5)
				{
					float rm = max(Sh.x, Sh.y) * 1.45;
					float b = Ex.y * A.w;
					lo = float3(-Sh.x * 1.3, -rm, -rm + min(b, 0.0));
					hi = float3(A.w + Sh.y * 0.8, rm, rm + max(b, 0.0) + Sh.y * 0.4);
				}
				else
				{
					float r = Sh.x * 1.55;
					lo = float3(-r, -r, -r);
					hi = float3(r, r, r * 1.3);
				}
			}
		)";
		if (filename == "shaders/Flame.vert")
			return common + R"(
			static const uint Idx[36] = { 0,2,1, 1,2,3, 4,5,6, 5,7,6, 0,1,4, 1,5,4, 2,6,3, 3,6,7, 0,4,2, 2,4,6, 1,3,5, 3,7,5 };

			VOut main(uint vid : SV_VertexID)
			{
				VOut o;
				float3 X, Y, Z, lo, hi;
				Frame(X, Y, Z);
				Bounds(lo, hi);
				uint c = Idx[vid % 36];
				float3 l = float3((c & 1) ? hi.x : lo.x, (c & 2) ? hi.y : lo.y, (c & 4) ? hi.z : lo.z);
				float3 w = O.xyz + X * l.x + Y * l.y + Z * l.z;
				float3 v = w - CamOrigin.xyz;
				float3 cam = float3(dot(v, CamX.xyz), dot(v, CamY.xyz), dot(v, CamZ.xyz));
				cam.z = max(cam.z, 1.0);      // a corner behind the camera: kept in front (the march does the clipping)
				o.pos = mul(ObjectToProjection, float4(cam, 1.0));
				o.world = w;
				return o;
			}
			)";
		std::string noise = R"(
			float hash3(float3 p)
			{
				p = frac(p * 0.3183099 + 0.1);
				p *= 17.0;
				return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
			}
			float vnoise(float3 x)
			{
				float3 i = floor(x), f = frac(x);
				f = f * f * (3.0 - 2.0 * f);
				return lerp(lerp(lerp(hash3(i), hash3(i + float3(1, 0, 0)), f.x), lerp(hash3(i + float3(0, 1, 0)), hash3(i + float3(1, 1, 0)), f.x), f.y),
					lerp(lerp(hash3(i + float3(0, 0, 1)), hash3(i + float3(1, 0, 1)), f.x), lerp(hash3(i + float3(0, 1, 1)), hash3(i + float3(1, 1, 1)), f.x), f.y), f.z);
			}
			float fbm(float3 p, bool hq)
			{
				float s = vnoise(p) * 0.5 + vnoise(p * 2.03 + 11.7) * 0.28;
				if (hq)
					return (s + vnoise(p * 4.11 + 23.1) * 0.14) / 0.92;
				return s / 0.78;
			}
			// blackbody-like ramp: deep red - orange - yellow - a restrained warm white (never pure white)
			float3 Ramp(float t)
			{
				t = saturate(t);
				float3 c1 = float3(0.30, 0.03, 0.004), c2 = float3(0.95, 0.24, 0.025), c3 = float3(1.0, 0.56, 0.12), c4 = float3(1.0, 0.82, 0.48);
				if (t < 0.3) return lerp(float3(0.0, 0.0, 0.0), c1, t / 0.3);
				if (t < 0.55) return lerp(c1, c2, (t - 0.3) / 0.25);
				if (t < 0.8) return lerp(c2, c3, (t - 0.55) / 0.25);
				return lerp(c3, c4, (t - 0.8) / 0.2);
			}
		)";
		return common + noise + R"(
			// density and temperature at a point in the volume's frame
			float2 Field(float3 p, float t, bool hq)
			{
				float seed = Sh.w;
				if (O.w > 2.5)
				{
					// kind 3 (M4.7.3 Balefire): a thin beam of liquid white fire - a dense round core whose surface ripples, and
					// bright streaks flowing fast along it (noise stretched along the axis); no buoyancy, no smoke, no licks
					float L = A.w;
					float xn = p.x / L;
					if (xn < -0.02 || xn > 1.02)
						return float2(0.0, 0.0);
					float R = lerp(Sh.x, Sh.y, saturate(xn));
					float d = length(p.yz);
					if (d > R * 2.2 + 1.0)
						return float2(0.0, 0.0);
					float3 n = float3(p.x * 0.045 - t * Lk.w * 0.045, p.y / max(R, 0.5) * 0.9, p.z / max(R, 0.5) * 0.9) + seed;
					float f = vnoise(n * float3(1.0, 1.6, 1.6)) * 0.6 + vnoise(n * float3(2.3, 3.1, 3.1) + 7.1) * 0.4;
					// M4.8 (the owner: "a more clearly outlined bar of incandescent fire"): a solid bar with a crisp edge (a narrow
					// smoothstep, not a gaussian), a gentle ripple of its surface, a white-hot heart cooling to a thin glowing rim,
					// and only a faint halo outside it
					float ripple = 1.0 + 0.10 * (f - 0.5) + 0.03 * sin(p.x * 0.35 - t * 40.0) + 0.025 * sin(p.x * 0.07 - t * 9.0);
					float r = d / max(R * ripple, 0.3);
					float body = 1.0 - smoothstep(0.86, 1.0, r);
					float dens = body * (0.9 + 0.25 * f) + 0.10 * exp(-r * r * 0.45) * (1.0 - body);
					dens *= smoothstep(-0.02, 0.01, xn) * (1.0 - smoothstep(0.985, 1.02, xn));
					// the heart white-hot to about half the radius, then a golden mantle and an orange rim a third of it wide
					float temp = Lk.x * (0.88 + 0.24 * f) * saturate(1.18 - r * r * 0.95) * (0.35 + 0.65 * body);
					return float2(dens, temp);
				}
				if (O.w < 1.5)
				{
					float L = A.w;
					float xn = p.x / L;
					float xc = saturate(xn);
					float zc = Ex.y * L * xc * xc;                             // buoyancy: the stream rises along its length
					float R = lerp(Sh.x, Sh.y, pow(xc, 0.75));
					float3 q = float3(p.x, p.y, p.z - zc);
					// cheap reject before any noise: beyond the farthest the noise can push the edge (most of the box)
					if (length(q.yz) > R * 1.75 + 2.0 || xn < -0.06 || xn > 1.1)
						return float2(0.0, 0.0);
					float sc = max(R, 4.0) * 0.5;
					float3 n = q / sc * float3(0.55, 1.0, 0.75);                // features stretched along the flow and upward
					n.x -= t * Lk.w / max(sc * 3.0, 1.0);                      // flowing outward
					n.z -= t * 2.2;                                            // licking upward
					n += seed;
					float3 wv = float3(vnoise(n * 0.5 + 3.1), vnoise(n * 0.5 + 7.7), vnoise(n * 0.5 + 1.3)) - 0.5;
					float f = fbm(n + wv * 1.5, hq);
					float tongue = 1.0 - abs(2.0 * vnoise(n * 1.7 + wv + 9.3) - 1.0);      // ridged: separate licks of flame
					float d = length(q.yz) / max(R, 0.5);
					float up = q.z / max(R, 0.5);
					float edge = d + (f - 0.5) * 1.3 - 0.35 * max(up, 0.0) * tongue + 0.25 * max(-up, 0.0);
					float dens = smoothstep(1.0, 0.6, edge);
					dens *= smoothstep(-0.04, 0.04, xn) * (1.0 - smoothstep(0.72, 1.02, xn + (f - 0.5) * 0.5));
					float temp = Lk.x * (1.0 - 0.55 * xc) * (0.3 + 0.95 * f) * saturate(1.3 - edge * 1.1);
					return float2(dens, temp);
				}
				float R = Sh.x;
				float r = length(p);
				if (r > R * 1.65)
					return float2(0.0, 0.0);
				float sc = R * 0.33;
				float a = t * 0.9 + seed;
				float ca = cos(a), sa = sin(a);
				float3 n = float3(p.x * ca - p.y * sa, p.x * sa + p.y * ca, p.z) / sc;   // churning
				n.z -= t * 1.4;
				n += seed;
				float3 wv = float3(vnoise(n * 0.6 + 5.3), vnoise(n * 0.6 + 2.9), vnoise(n * 0.6 + 8.1)) - 0.5;
				float f = fbm(n + wv * 1.5, hq);
				float tongue = 1.0 - abs(2.0 * vnoise(n * 1.6 + wv + 4.1) - 1.0);
				float rr = r / R;
				float edge = rr + (f - 0.5) * 1.15 - 0.3 * saturate(p.z / R) * tongue;
				float dens = smoothstep(1.0, 0.6, edge);
				if (Sh.z > 0.0)
					dens *= smoothstep(Sh.z - 0.3, Sh.z + 0.05, rr + (f - 0.5) * 0.4);   // an explosion's rolling shell
				float temp = Lk.x * (1.0 - 0.5 * rr) * (0.3 + 0.95 * f) * saturate(1.35 - edge * 1.1);
				return float2(dens, temp);
			}

			float4 main(VOut input) : SV_Target0
			{
				float3 X, Y, Z, lo, hi;
				Frame(X, Y, Z);
				Bounds(lo, hi);
				float3 dirW = input.world - CamOrigin.xyz;
				float tf = length(dirW);
				dirW /= max(tf, 1e-4);
				float3 ro = CamOrigin.xyz - O.xyz;
				float3 rl = float3(dot(ro, X), dot(ro, Y), dot(ro, Z));
				float3 dl = float3(dot(dirW, X), dot(dirW, Y), dot(dirW, Z));
				float3 inv = 1.0 / (abs(dl) > 1e-5 ? dl : 1e-5);
				float3 t0 = (lo - rl) * inv, t1 = (hi - rl) * inv;
				float tEnter = max(max(min(t0.x, t1.x), min(t0.y, t1.y)), min(t0.z, t1.z));
				float tExit = min(min(max(t0.x, t1.x), max(t0.y, t1.y)), max(t0.z, t1.z));
				if (tExit <= max(tEnter, 0.0) || abs(tf - tEnter) < abs(tf - tExit) - 0.5)
					discard;                                   // a front face (the back face of the same ray marches)
				float ts = max(tEnter, 0.5);
				float te = tExit;
				float cz = max(dot(dirW, CamZ.xyz), 1e-3);
				if (CamY.w > 0.5)
				{
					float2 dp = Ex.w > 0.5 ? input.pos.xy * Opt2.x : input.pos.xy;   // half resolution: the full-resolution depth
					float sceneZ = SceneDepth.Load(int3(dp, 0)).a;
					if (sceneZ > 0.0)
						te = min(te, sceneZ / cz);             // walls cut the fire where they stand
				}
				if (O.w > 2.5)
				{
					// the Balefire beam is thin and long: march only the stretch of the ray that passes near its axis (else 16
					// samples over thousands of units step over it and the far beam vanishes)
					float q2 = dl.y * dl.y + dl.z * dl.z;
					float tc = q2 > 1e-6 ? -(rl.y * dl.y + rl.z * dl.z) / q2 : 0.5 * (ts + te);
					float w = (max(Sh.x, Sh.y) * 2.2 + 1.0) / max(sqrt(q2), 1e-3);
					ts = max(ts, tc - w);
					te = min(te, tc + w);
				}
				if (te <= ts)
					discard;
				bool hq = Ex.z > 10.0;
				int steps = (int)Ex.z;
				float dt = (te - ts) / steps;
				float jit = frac(52.9829189 * frac(dot(input.pos.xy + frac(CamOrigin.w * 7.0) * 37.0, float2(0.06711056, 0.00583715))));   // interleaved gradient noise: even, low grain
				float t = Ex.x;
				float3 col = 0.0;
				float tr = 1.0;
				float ext = Lk.z * 0.09;                       // extinction per world unit at full density
				[loop]
				for (int i = 0; i < 16; i++)
				{
					if (i >= steps || tr < 0.02)
						break;
					float tt = ts + (i + jit) * dt;
					float3 pl = rl + dl * tt;
					float2 df = Field(pl, t, hq);
					if (df.x < 0.003)
						continue;
					float near = O.w > 2.5 ? smoothstep(30.0, 110.0, tt * cz) : smoothstep(6.0, 34.0, tt * cz);   // first person: the root at the hands never fills the view
					float sig = df.x * ext * near;
					float a = 1.0 - exp(-sig * dt);
					float T = df.y;
					float3 emit = Ramp(T) * (0.3 + 3.6 * T * T);
					float3 smoke = float3(0.035, 0.03, 0.028) * Lk.y * saturate(1.0 - T * 1.6);
					if (O.w > 2.5)
					{
						// incandescent: an orange-gold rim, a golden mantle, a white-hot heart (M4.8; was white with a cool blue edge)
						float s = saturate(T);
						emit = lerp(lerp(float3(1.0, 0.40, 0.09), float3(1.0, 0.76, 0.36), saturate(s * 2.0)), float3(1.0, 0.97, 0.90), saturate(s * 2.0 - 1.0))
							* (1.0 + 3.4 * s * s);
						smoke = 0.0;
					}
					col += tr * a * (emit + smoke);
					tr *= 1.0 - a * (0.35 + 0.65 * Lk.y) * (1.0 - 0.6 * saturate(T)) - a * Lk.y * 0.25 * saturate(1.0 - T);
					tr = max(tr, 0.0);
				}
				return float4(col, 1.0 - tr);
			}
			)";
	}

	else if (filename == "shaders/Strand.vert" || filename == "shaders/Strand.frag")
	{
		// WOT (M4.6): woven strands (WoTStrands.cpp) - ribbons generated in the vertex shader from strand curves
		std::string common = R"(
			StructuredBuffer<float4> Data : register(t0);
			Texture2D SceneDepth : register(t1);

			cbuffer StrandFrame : register(b0)
			{
				float4x4 ObjectToProjection;
				float4 CamOrigin;   // xyz world, w time (s)
				float4 CamX;        // camera axes in the world (x right, y down, z forward); w focal length in pixels
				float4 CamY;        // w soft fade on
				float4 CamZ;        // w minimum ribbon width in pixels
				float4 Opt;         // M4.6.1: x/y near-camera fade (view depth start/end), z maximum ribbon width in pixels, w white-core mix
				float4 Opt2;        // M4.7: x full-resolution pixels per glow-target pixel
			};

			cbuffer StrandInstance : register(b1)
			{
				float4 O;       // origin, w time into the pattern (s)
				float4 AX;      // the pattern's +X in the world (scaled), w alpha
				float4 AY;      // +Y, w seed
				float4 AZ;      // +Z, w flags
				float4 Tint;    // rgb, w width scale
				uint4 Pat;      // points offset, keys, strands, points per strand
				uint4 Pat2;     // key meta offset, strand meta offset, loop, segments per point
				float4 Mat;     // duration, key rate, core width, glow
				float4 Mat2;    // flow speed, flow frequency, flicker, head glow
				float4 Mat3;    // depth fade (units), intensity, -, -
				float4 Fil0;    // M4.7.1 filaments/1: count, spread (units), twist turns, twist rate
				float4 Fil1;    // wander, wander frequency, wander rate, width ratio
				float4 Fil2;    // opacity ratio, -, -, -
			};

			struct VOut
			{
				float4 pos : SV_Position;
				float4 color : StrandColor;   // rgb (linear, x intensity), a alpha
				float4 uv : StrandUV;         // x along 0..1, y across -1..1, z head, w tail
				float4 misc : StrandMisc;     // x view depth, y phase, z flags, w thin-ribbon fade
				float4 extra : StrandExtra;   // x ribbon width over thread width (the halo around the core)
			};
		)";
		if (filename == "shaders/Strand.vert")
			return common + R"(
			float4 PW(uint k, uint s, uint i) { return Data[Pat.x + (k * Pat.z + s) * Pat.w + i]; }

			void curve(uint k, uint s, float x, out float4 pos, out float3 d)
			{
				uint n = Pat.w;
				uint i = min((uint)x, n - 2);
				float t = x - i;
				float4 p1 = PW(k, s, i), p2 = PW(k, s, i + 1);
				float4 p0 = i > 0 ? PW(k, s, i - 1) : 2.0 * p1 - p2;
				float4 p3 = i + 2 < n ? PW(k, s, i + 2) : 2.0 * p2 - p1;
				float t2 = t * t, t3 = t2 * t;
				float4 a = 2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3, b = -p0 + 3.0 * p1 - 3.0 * p2 + p3;
				pos = 0.5 * (2.0 * p1 + (p2 - p0) * t + a * t2 + b * t3);
				d = (0.5 * ((p2 - p0) + 2.0 * a * t + 3.0 * b * t2)).xyz;
			}

			VOut main(uint vid : SV_VertexID, uint fid : SV_InstanceID)
			{
				VOut o;
				uint segs = (Pat.w - 1) * Pat2.w;
				uint per = segs * 6;
				uint s = vid / per, r = vid % per, seg = r / 6, c = r % 6;
				uint e = (c == 1 || c == 2 || c == 4) ? 1 : 0;
				float side = (c == 2 || c == 4 || c == 5) ? 1.0 : -1.0;
				float u = (seg + e) / (float)segs;

				// time -> two keys
				float dur = Mat.x;
				float t = Pat2.z != 0 ? fmod(max(O.w, 0.0), dur) : clamp(O.w, 0.0, dur);
				uint K = Pat.y;
				float kf = min(t * Mat.y, (float)(K - 1));
				uint k0 = (uint)kf;
				uint k1 = Pat2.z != 0 ? (k0 + 1) % K : min(k0 + 1, K - 1);
				float a = saturate(kf - k0);

				float x = u * (Pat.w - 1);
				float4 pa, pb;
				float3 da, db;
				curve(k0, s, x, pa, da);
				curve(k1, s, x, pb, db);
				float4 p = lerp(pa, pb, a);
				float3 d = lerp(da, db, a);
				float4 km = lerp(Data[Pat2.x + k0 * Pat.z + s], Data[Pat2.x + k1 * Pat.z + s], a);   // opacity, head, tail
				float4 sm = Data[Pat2.y + s];                                                         // colour, phase

				float3 W = O.xyz + AX.xyz * p.x + AY.xyz * p.y + AZ.xyz * p.z;
				float3 T = AX.xyz * d.x + AY.xyz * d.y + AZ.xyz * d.z;
				// M4.7.1 filaments/1 (reference: AssetPipeline strands/organic.py filament_offset): instance fid > 0 is a finer
				// thread round the strand - it parts from it and rejoins along its length and in time (smooth sine noise)
				float filW = 1.0, filA = 1.0;
				bool fil = Fil0.x > 1.5;
				if (fid > 0 && fil)
				{
					float fi = (float)fid;
					float sc = length(AY.xyz);
					float x = u * Fil1.y + fi * 1.7 + sm.w;
					float tt = O.w * Fil1.z;
					float nz = 0.5 + 0.5 * (0.6 * sin(x * 6.2832 + tt * 1.3 + fi * 3.1) + 0.4 * sin(x * 14.45 - tt * 0.7 + fi * 1.7));
					float wnd = Fil1.x;
					float env = pow(sin(3.14159 * saturate(u)), 0.5);
					float radial = Fil0.y * sc * sqrt(fi / (Fil0.x - 1.0)) * ((1.0 - wnd) + wnd * nz) * env;
					float ang = fi * 2.39996 + sm.w + Fil0.z * 6.2832 * u + Fil0.w * 6.2832 * O.w + wnd * 1.2 * sin(x * 9.1 + tt * 1.9);
					float tl = length(T);
					float3 Tn = tl > 1e-5 ? T / tl : normalize(AX.xyz);
					float3 N1 = cross(Tn, normalize(AZ.xyz));
					if (length(N1) < 1e-3)
						N1 = cross(Tn, normalize(AX.xyz));
					N1 = normalize(N1);
					float3 N2 = cross(Tn, N1);
					W += (cos(ang) * N1 + sin(ang) * N2) * radial;
					filW = Fil1.w;
					filA = Fil2.x;
				}
				float3 v = W - CamOrigin.xyz;
				float3 cam = float3(dot(v, CamX.xyz), dot(v, CamY.xyz), dot(v, CamZ.xyz));
				float3 tc = float3(dot(T, CamX.xyz), dot(T, CamY.xyz), dot(T, CamZ.xyz));
				float3 sd = cross(tc, cam);
				float sl = length(sd);
				sd = sl > 1e-5 ? sd / sl : float3(1.0, 0.0, 0.0);
				float halfW = max(p.w, 0.01) * Tint.w * length(AY.xyz) * 0.5 * filW;
				// M4.6.1: the thread thins towards the end of its visible window (a drawn thread, not a bar)
				float win = max(km.y - km.z, 1e-3);
				halfW *= 0.4 + 0.6 * saturate((u - km.z) / (0.3 * win));
				float px = 2.0 * halfW * CamX.w / max(cam.z, 1.0);
				float thin = 1.0;
				float minPx = fil ? min(CamZ.w, 1.6) : CamZ.w;   // M4.7.1: filaments may be finer (silk, not bars)
				if (px < minPx)
				{
					thin = sqrt(px / minPx);         // far strands stay readable: widen, dim gently
					halfW *= minPx / max(px, 1e-4);
				}
				else if (px > Opt.z)
					halfW *= Opt.z / px;             // M4.6.1: never a broad bar across the view (threads near the camera)
				cam += sd * halfW * side;
				o.pos = mul(ObjectToProjection, float4(cam, 1.0));
				o.color = float4(Tint.rgb * sm.rgb * Mat3.y, AX.w * km.x * filA);
				o.uv = float4(u, side, km.y, km.z);
				thin *= smoothstep(Opt.x, Opt.y, cam.z);   // M4.6.1: fades out before it reaches the camera
				o.misc = float4(cam.z, sm.w + AY.w, AZ.w, thin);
				o.extra = float4(max(Tint.w, 1.0), 0.0, 0.0, 0.0);
				return o;
			}
			)";
		return common + R"(
			float hash1(float n) { return frac(sin(n) * 43758.5453); }
			float noise1(float x) { float i = floor(x), f = frac(x); f = f * f * (3.0 - 2.0 * f); return lerp(hash1(i), hash1(i + 1.0), f); }

			float4 main(VOut input) : SV_Target0
			{
				float u = input.uv.x, x = input.uv.y;
				float head = input.uv.z, tail = input.uv.w;
				float t = CamOrigin.w;
				// core at the thread's own width (the ribbon is widened by the width scale for the halo),
				// an inner glow twice as wide, and a broad soft halo across the whole ribbon
				float cw = max(Mat.z / input.extra.x, 0.02);
				float core = exp(-(x * x) / (cw * cw));
				float glow = 0.5 * exp(-(x * x) / (4.8 * cw * cw)) + Mat.w * 0.55 * exp(-(x * x) / 0.22);
				float e = 0.03;
				float vis = smoothstep(tail - e, tail + e, u) * (1.0 - smoothstep(head - e, head + e, u));
				vis *= saturate(u / 0.06 + (tail > 0.001 ? 1.0 : 0.0)) * saturate((1.0 - u) / 0.06 + (head < 0.999 ? 1.0 : 0.0));
				float ph = input.misc.y;
				float flow = 0.6 + 0.4 * (0.5 + 0.5 * sin(6.2832 * (u * Mat2.y - t * Mat2.x) + ph));
				if (Mat2.z > 0.0)
					flow *= 1.0 - Mat2.z + Mat2.z * (0.35 + 1.3 * noise1(u * 29.0 + t * 17.0 + ph * 7.0));
				float lead = head < 0.999 ? Mat2.w * exp(-pow((head - u) / 0.035, 2.0)) * saturate(core * 1.5 + glow) : 0.0;
				float I = ((core + glow) * flow * vis + lead * vis) * input.color.a * input.misc.w;
				// M4.6.1: luminous, not merely coloured - the core runs to white, the glow keeps the thread's colour
				float hot = saturate(core * 1.2 + lead) * Opt.w;
				// M4.7.1 (owner: "no difference between saidin's and saidar's white"): the core brightens in the Source's own
				// colour and only partly whitens - a full run to white erased saidin's warm undertone
				float3 col = lerp(input.color.rgb, max(max(input.color.r, input.color.g), input.color.b).xxx, hot * 0.4) * (1.0 + 0.5 * hot) * I;
				#if defined(GLOW)
				// M4.7 local glow: what the halo blur spreads - the bright core and the leading point only, never through walls
				col = input.color.rgb * ((core * 1.1 + lead) * flow * vis) * input.color.a * input.misc.w;
				if (CamY.w > 0.5)
				{
					float sceneZg = SceneDepth.Load(int3(input.pos.xy * Opt2.x, 0)).a;
					if (sceneZg > 0.0 && sceneZg < input.misc.x - 2.0)
						col = 0.0;
				}
				return float4(col, 0.0);
				#endif
				if (CamY.w > 0.5)
				{
					float sceneZ = SceneDepth.Load(int3(input.pos.xy, 0)).a;
					if (sceneZ > 0.0)
						col *= saturate((sceneZ - input.misc.x) / max(Mat3.x, 1.0));
				}
				return float4(col, 0.0);
			}
			)";
	}

	return {};
}
