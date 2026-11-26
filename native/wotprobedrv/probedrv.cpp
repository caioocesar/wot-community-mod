// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// WoTProbeDrv: a minimal render device for The Wheel of Time (1999), written without any
// engine header. It exists to prove that a new, open-source render device can be loaded by the
// game and to measure the engine interface at run time before porting a real renderer.
//
// How it works (all facts measured from the game's DLL export tables, see
// docs/audits/HD_TEXTURE_SUPPORT.md):
//   - the class is registered like any native class: a static UClass built with Core's exported
//     native-constructor UClass(...) and exported as `autoclassUProbeRenderDevice`, plus the
//     `GPackage` export;
//   - objects are built with Engine's exported URenderDevice::URenderDevice(), then the primary
//     vtable pointer is replaced by a copy of Engine's URenderDevice vtable (59 slots) whose
//     device slots (Init ... PrecacheTexture) point to the functions below;
//   - nothing is drawn. Every call is counted; textures passed in are checked against the
//     layout of FTextureInfo in Unreal 226's public headers (USize at 48, VSize at 52,
//     NumMips at 64, Mips at 80) and the result is written to the game log.
// Member functions are emulated with __fastcall (ecx = this, edx unused), which matches
// MSVC's x86 __thiscall for the caller.

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>
#include <stdlib.h>
#include <stdarg.h>

typedef unsigned char BYTE8;
struct FPlane { float X, Y, Z, W; };
struct FVector { float X, Y, Z; };
struct FGuid { DWORD A, B, C, D; };

// ---------------------------------------------------------------------------------------------
// Engine entry points (resolved by name at load time)

typedef void (__fastcall *PFN_UClassCtor)(void *This, void *Edx, int NativeCtor, DWORD Size, DWORD ClassFlags,
                                         void *Super, void *Within, FGuid Guid, const wchar_t *Name,
                                         const wchar_t *Package, const wchar_t *Config, DWORD Flags,
                                         void (*Ctor)(void *), void *StaticCtor);
typedef void (__fastcall *PFN_Ctor)(void *This, void *Edx);
typedef void (__cdecl *PFN_Logf)(void *Device, const wchar_t *Fmt, ...);

static void **GLogPtr;
static PFN_Logf Logf;
static PFN_Ctor RenderDeviceCtor;
static void **RenderDeviceVtbl;  // Engine's ??_7URenderDevice@@6BUObject@@@

static const int NUM_SLOTS = 59;
static void *OurVtbl[NUM_SLOTS + 1];  // [0] = RTTI locator copy, then the slots

extern "C" __declspec(dllexport) wchar_t GPackage[] = L"WoTProbeDrv";
static __declspec(align(16)) BYTE8 ClassStorage[4096];
extern "C" __declspec(dllexport) void *autoclassUProbeRenderDevice = ClassStorage;

// Own log file next to the DLL, flushed per line (the game log is buffered and lost on a crash).
static wchar_t LogPath[MAX_PATH];
static void FileLog(const wchar_t *line)
{
    FILE *f;
    if (LogPath[0] && _wfopen_s(&f, LogPath, L"a") == 0 && f) {
        fwprintf(f, L"%ls\n", line);
        fclose(f);
    }
}

static void Log(const wchar_t *fmt, ...)
{
    wchar_t buf[1024];
    va_list ap;
    va_start(ap, fmt);
    _vsnwprintf_s(buf, _countof(buf), _TRUNCATE, fmt, ap);
    va_end(ap);
    if (Logf && GLogPtr && *GLogPtr)
        Logf(*GLogPtr, L"%s", buf);
    FileLog(buf);
}

// ---------------------------------------------------------------------------------------------
// Call statistics and texture-layout check

static long Calls[NUM_SLOTS];
static long Frames, TexSeen, TexLayoutOk, TexLayoutBad, MaxTexU, MaxTexV;
static long TexBySize[16];

static void CheckTexture(const BYTE8 *Info)
{
    if (!Info)
        return;
    long U = *(const long *)(Info + 48), V = *(const long *)(Info + 52), Mips = *(const long *)(Info + 64);
    const BYTE8 *Mip0 = *(BYTE8 *const *)(Info + 80);
    TexSeen++;
    bool pow2 = U > 0 && V > 0 && (U & (U - 1)) == 0 && (V & (V - 1)) == 0 && U <= 4096 && V <= 4096;
    bool ok = pow2 && Mips >= 1 && Mips <= 12 && Mip0 && *(const long *)(Mip0 + 4) == U;
    if (ok) {
        TexLayoutOk++;
        if (U * V > MaxTexU * MaxTexV) {
            MaxTexU = U;
            MaxTexV = V;
        }
        int lg = 0;
        while ((1L << (lg + 1)) <= U && lg < 15)
            lg++;
        TexBySize[lg]++;
    } else {
        if (TexLayoutBad < 5)
            Log(L"WOTPROBE: unexpected FTextureInfo U=%ld V=%ld NumMips=%ld", U, V, Mips);
        TexLayoutBad++;
    }
}

static void Summary(const wchar_t *Why)
{
    wchar_t sizes[256] = L"";
    for (int i = 0; i < 16; i++)
        if (TexBySize[i]) {
            wchar_t one[32];
            swprintf_s(one, L" %d:%ld", 1 << i, TexBySize[i]);
            wcscat_s(sizes, one);
        }
    Log(L"WOTPROBE: %s frames=%ld lock=%ld unlock=%ld surfaces=%ld gouraud=%ld tiles=%ld lines=%ld points=%ld "
        L"clearz=%ld precache=%ld",
        Why, Frames, Calls[33], Calls[34], Calls[35], Calls[36], Calls[37], Calls[40], Calls[41], Calls[42],
        Calls[50]);
    Log(L"WOTPROBE: textures checked=%ld layout-ok=%ld layout-bad=%ld largest=%ldx%ld by-width:%s", TexSeen,
        TexLayoutOk, TexLayoutBad, MaxTexU, MaxTexV, sizes);
}

// ---------------------------------------------------------------------------------------------
// Device functions (slot numbers from the measured vtable)

// UViewport::ResizeViewport(DWORD BlitFlags, INT X, INT Y, INT ColorBytes) is vtable slot 32 (call
// [vtbl+80h] in D3DDrv); D3DDrv passes 0x10 (Direct3D), OpenGlDrv 0x180; 0x1 = fullscreen.
typedef int (__fastcall *PFN_Resize)(void *Viewport, void *, DWORD Blit, int X, int Y, int ColorBytes);

static int ResizeViewport(void *Viewport, int X, int Y, int ColorBytes, int Fullscreen)
{
    PFN_Resize resize = (PFN_Resize)(*(void ***)Viewport)[32];
    return resize(Viewport, 0, (Fullscreen ? 0x1 : 0) | 0x180, X, Y, ColorBytes);  // as OpenGlDrv: no DirectDraw surface
}

static int __fastcall SetRes(BYTE8 *This, void *, int X, int Y, int ColorBytes, int Fullscreen)
{
    Calls[30]++;
    int ok = ResizeViewport(*(void **)(This + 0x34), X, Y, ColorBytes, Fullscreen);
    Log(L"WOTPROBE: SetRes %dx%d colorbytes=%d fullscreen=%d -> %d", X, Y, ColorBytes, Fullscreen, ok);
    return ok;
}

static int __fastcall Init(BYTE8 *This, void *, void *Viewport, int NewX, int NewY, int ColorBytes, int Fullscreen)
{
    Calls[29]++;
    *(void **)(This + 0x34) = Viewport;  // URenderDevice::Viewport (D3DDrv's Init writes +0x34)
    Log(L"WOTPROBE: Init viewport=%p %dx%d colorbytes=%d fullscreen=%d", Viewport, NewX, NewY, ColorBytes,
        Fullscreen);
    return SetRes(This, 0, NewX, NewY, ColorBytes, Fullscreen);
}
static void __fastcall Exit_(BYTE8 *, void *)
{
    Calls[31]++;
    Summary(L"Exit");
}
static void __fastcall Flush(BYTE8 *, void *) { Calls[32]++; }
static void __fastcall Lock(BYTE8 *, void *, FPlane, FPlane, FPlane, DWORD, BYTE8 *, int *)
{
    if (Calls[33]++ == 0)
        Log(L"WOTPROBE: first Lock");
}
static void __fastcall Unlock(BYTE8 *, void *, int)
{
    Calls[34]++;
    if (++Frames % 300 == 0)
        Summary(L"periodic");
}
static void __fastcall DrawComplexSurface(BYTE8 *, void *, void *, BYTE8 *Surface, void *)
{
    Calls[35]++;
    if (Surface)
        CheckTexture(*(BYTE8 **)(Surface + 12));  // FSurfaceInfo::Texture
}
static void __fastcall DrawGouraudPolygon(BYTE8 *, void *, void *, BYTE8 *Info, void **, int, DWORD, void *)
{
    Calls[36]++;
    CheckTexture(Info);
}
static void __fastcall DrawTile(BYTE8 *, void *, void *, BYTE8 *Info, float, float, float, float, float, float,
                                float, float, void *, float, FPlane, FPlane, DWORD)
{
    Calls[37]++;
    CheckTexture(Info);
}
static void __fastcall Draw2DLine(BYTE8 *, void *, void *, FPlane, DWORD, FVector, FVector) { Calls[40]++; }
static void __fastcall Draw2DPoint(BYTE8 *, void *, void *, FPlane, DWORD, float, float, float, float, float)
{
    Calls[41]++;
}
static void __fastcall ClearZ(BYTE8 *, void *, void *) { Calls[42]++; }
static void __fastcall PushHit(BYTE8 *, void *, const BYTE8 *, int) { Calls[43]++; }
static void __fastcall PopHit(BYTE8 *, void *, int, int) { Calls[44]++; }
static void __fastcall GetStats(BYTE8 *, void *, wchar_t *Result)
{
    Calls[45]++;
    if (Result)
        Result[0] = 0;
}
static void __fastcall ReadPixels(BYTE8 *, void *, void *) { Calls[46]++; }
static void __fastcall EndFlash(BYTE8 *, void *) { Calls[47]++; }
static void __fastcall PrecacheTexture(BYTE8 *, void *, BYTE8 *Info, DWORD)
{
    Calls[50]++;
    CheckTexture(Info);
}

// ---------------------------------------------------------------------------------------------
// Bring-up diagnostics: log where the first exceptions happen (module + offset), then let the
// normal handling continue.

static long ExceptionsLogged;
static LONG CALLBACK OnException(EXCEPTION_POINTERS *e)
{
    if (ExceptionsLogged < 14 && e->ExceptionRecord->ExceptionCode != 0x406D1388 /* thread name */) {
        HMODULE mod = 0;
        wchar_t name[MAX_PATH] = L"?";
        void *addr = e->ExceptionRecord->ExceptionAddress;
        if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                               (LPCWSTR)addr, &mod))
            GetModuleFileNameW(mod, name, MAX_PATH);
        wchar_t line[512];
        swprintf_s(line, L"WOTPROBE: exception 0x%08lX at %ls+0x%lX (read/write %p) eax=%08lX ecx=%08lX",
                   e->ExceptionRecord->ExceptionCode, wcsrchr(name, L'\\') ? wcsrchr(name, L'\\') + 1 : name,
                   (unsigned long)((BYTE8 *)addr - (BYTE8 *)mod),
                   e->ExceptionRecord->NumberParameters > 1 ? (void *)e->ExceptionRecord->ExceptionInformation[1] : 0,
                   e->ContextRecord->Eax, e->ContextRecord->Ecx);
        FileLog(line);
        // MSVC C++ exception: parameter 1 points to the thrown object. The engine throws its
        // error text (a TCHAR pointer) from appError/guard, so try to show it.
        if (e->ExceptionRecord->ExceptionCode == 0xE06D7363 && e->ExceptionRecord->NumberParameters >= 2) {
            const wchar_t *const *obj = (const wchar_t *const *)e->ExceptionRecord->ExceptionInformation[1];
            if (obj && !IsBadReadPtr(obj, 4) && *obj && !IsBadStringPtrW(*obj, 512)) {
                swprintf_s(line, L"WOTPROBE:   thrown text: %.400ls", *obj);
                FileLog(line);
            }
        }
        // The engine's error text and guard history (Core's GErrorHist).
        static const wchar_t *hist = (const wchar_t *)GetProcAddress(GetModuleHandleA("Core.dll"), "?GErrorHist@@3PAGA");
        if (hist && hist[0] && ExceptionsLogged >= 1) {
            swprintf_s(line, L"WOTPROBE:   GErrorHist: %.500ls", hist);
            FileLog(line);
        }
        if (ExceptionsLogged == 0) {  // candidate return addresses on the stack
            DWORD *sp = (DWORD *)e->ContextRecord->Esp;
            int shown = 0;
            for (int i = 0; i < 400 && shown < 14; i++) {
                HMODULE m2 = 0;
                wchar_t n2[MAX_PATH];
                if (IsBadReadPtr(sp + i, 4))
                    break;
                if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                                       (LPCWSTR)(size_t)sp[i], &m2) && m2) {
                    GetModuleFileNameW(m2, n2, MAX_PATH);
                    const wchar_t *b = wcsrchr(n2, L'\\') ? wcsrchr(n2, L'\\') + 1 : n2;
                    if (_wcsicmp(b, L"kernelbase.dll") && _wcsicmp(b, L"ntdll.dll") && _wcsicmp(b, L"kernel32.dll")) {
                        swprintf_s(line, L"WOTPROBE:   stack[%d] %ls+0x%lX", i, b, (unsigned long)(sp[i] - (DWORD)(size_t)m2));
                        FileLog(line);
                        shown++;
                    }
                }
            }
        }
        ExceptionsLogged++;
    }
    return EXCEPTION_CONTINUE_SEARCH;
}

// ---------------------------------------------------------------------------------------------
// Class registration

// FExec interface (secondary vtable at +40): URenderDevice leaves Exec pure, and the viewport
// forwards console commands to it (e.g. on WM_SETFOCUS). One slot.
static void *OurExecVtbl[2];
static int __fastcall Exec(BYTE8 *ExecThis, void *, const wchar_t *Cmd, void *Ar)
{
    if (Calls[0]++ < 3)
        Log(L"WOTPROBE: Exec \"%ls\" (not handled)", Cmd ? Cmd : L"");
    return 0;
}

static void InternalConstructor(void *X)
{
    FileLog(L"WOTPROBE: InternalConstructor");
    RenderDeviceCtor(X, 0);   // base subobjects and vtables
    *(void **)X = &OurVtbl[1];                    // primary vtable: ours
    *(void **)((BYTE8 *)X + 40) = &OurExecVtbl[1];  // FExec vtable: ours
    FileLog(L"WOTPROBE: constructed");
}
static void __fastcall StaticConstructor(void *, void *) {}

static bool Register()
{
    HMODULE core = GetModuleHandleA("Core.dll"), engine = GetModuleHandleA("Engine.dll");
    if (!core || !engine)
        return false;
    PFN_UClassCtor ctor = (PFN_UClassCtor)GetProcAddress(
        core, "??0UClass@@QAE@W4ENativeConstructor@@KKPAV0@1VFGuid@@PBG33KP6AXPAX@ZP8UObject@@AEXXZ@Z");
    void *objectClass = GetProcAddress(core, "?PrivateStaticClass@UObject@@0VUClass@@A");
    void *deviceClass = GetProcAddress(engine, "?PrivateStaticClass@URenderDevice@@0VUClass@@A");
    GLogPtr = (void **)GetProcAddress(core, "?GLog@@3PAVFOutputDevice@@A");
    Logf = (PFN_Logf)GetProcAddress(core, "?Logf@FOutputDevice@@QAAXPBGZZ");
    RenderDeviceCtor = (PFN_Ctor)GetProcAddress(engine, "??0URenderDevice@@QAE@XZ");
    RenderDeviceVtbl = (void **)GetProcAddress(engine, "??_7URenderDevice@@6BUObject@@@");
    if (!ctor || !objectClass || !deviceClass || !RenderDeviceCtor || !RenderDeviceVtbl)
        return false;

    OurVtbl[0] = RenderDeviceVtbl[-1];
    for (int i = 0; i < NUM_SLOTS; i++)
        OurVtbl[i + 1] = RenderDeviceVtbl[i];
    void **v = &OurVtbl[1];
    v[29] = (void *)Init;
    v[30] = (void *)SetRes;
    v[31] = (void *)Exit_;
    v[32] = (void *)Flush;
    v[33] = (void *)Lock;
    v[34] = (void *)Unlock;
    v[35] = (void *)DrawComplexSurface;
    v[36] = (void *)DrawGouraudPolygon;
    v[37] = (void *)DrawTile;
    v[40] = (void *)Draw2DLine;
    v[41] = (void *)Draw2DPoint;
    v[42] = (void *)ClearZ;
    v[43] = (void *)PushHit;
    v[44] = (void *)PopHit;
    v[45] = (void *)GetStats;
    v[46] = (void *)ReadPixels;
    v[47] = (void *)EndFlash;
    v[50] = (void *)PrecacheTexture;

    void **execVtbl = (void **)GetProcAddress(engine, "??_7URenderDevice@@6BFExec@@@");
    if (!execVtbl)
        return false;
    OurExecVtbl[0] = execVtbl[-1];
    OurExecVtbl[1] = (void *)Exec;

    FGuid guid = {0, 0, 0, 0};
    // Same class/object flags as the game's own D3DDrv registration (4, 0x4084004).
    ctor(ClassStorage, 0, 0 /*EC_NativeConstructor*/, 184 + 64, 4, deviceClass, objectClass, guid,
         L"ProbeRenderDevice", GPackage, L"System", 0x4084004, InternalConstructor, (void *)StaticConstructor);
    return true;
}

BOOL WINAPI DllMain(HINSTANCE inst, DWORD reason, LPVOID)
{
    if (reason == DLL_PROCESS_ATTACH) {
        DisableThreadLibraryCalls(inst);
        GetModuleFileNameW(inst, LogPath, MAX_PATH);
        wcscpy_s(wcsrchr(LogPath, L'\\') + 1, 32, L"WoTProbeDrv.log");
        FileLog(L"WOTPROBE: DllMain attach");
        if (!Register()) {
            FileLog(L"WOTPROBE: registration failed (exports not found)");
            return FALSE;
        }
        FileLog(L"WOTPROBE: class registered");
        AddVectoredExceptionHandler(1, OnException);
    }
    return TRUE;
}
