/* Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
 *
 * wotgl32: a pass-through opengl32.dll for the 1999 OpenGlDrv render device.
 *
 * Why: the game's OpenGlDrv copies GL_EXTENSIONS into a fixed-size buffer and crashes on
 * modern drivers whose extension string is tens of kilobytes long. This proxy forwards every
 * opengl32 export to the system library unchanged, except:
 *   - glGetString(GL_EXTENSIONS) returns only the extensions the old renderer knows about
 *     (and that the driver really supports);
 *   - wglSwapBuffers optionally waits to cap the frame rate (the engine runs too fast above
 *     ~200 fps), configured by FPSLimit in wotgl32.ini next to the DLL (0 = off);
 *   - glReadPixels (the game's "shot" command) passes through, and additionally arms a capture
 *     of the next complete back buffer (before the swap) to ShotGLnnnn.bmp next to the DLL,
 *     because the 1999 renderer's own screenshots come out garbled on modern drivers;
 *   - CaptureEveryMs in wotgl32.ini (default 0 = off) also captures a frame periodically, for
 *     automated visual tests (the 1999 OpenGlDrv's ReadPixels does not read the framebuffer);
 *   - Offscreen=1 (with OffscreenWidth/OffscreenHeight) renders into a framebuffer object that
 *     is blitted to the window at each swap. On an invisible desktop the window owns no pixels,
 *     so without this the driver discards everything; tests then capture from the FBO.
 * It writes counters to wotgl32.log next to the DLL on unload (evidence for tests).
 * It is a 32-bit DLL placed only in a working copy's System folder; it never touches the
 * system-wide OpenGL setup.
 */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "stubs.h" /* generated: WOTGL_COUNT, wotgl_names[] */

#define GL_EXTENSIONS 0x1F03

void *wotgl_procs[WOTGL_COUNT];

static HMODULE real_gl;
static char dll_dir[MAX_PATH];
static char trimmed_ext[1024];
static int fps_limit;
static LARGE_INTEGER freq, last_swap;
static long n_getstring_ext, n_swaps, n_waits;
static int timer_raised;
static char kept_list[1024];

/* Extensions referenced by the 1999 OpenGlDrv; anything else is hidden from it. */
static const char *known_ext[] = {
    "GL_ARB_multitexture", "GL_EXT_bgra", "GL_EXT_clip_volume_hint",
    "GL_EXT_compiled_vertex_array", "GL_EXT_paletted_texture", "GL_S3_s3tc",
    "GL_WIN_swap_hint", "WGL_EXT_swap_control", NULL};

typedef const unsigned char *(WINAPI *PFN_glGetString)(unsigned int);
typedef BOOL(WINAPI *PFN_wglSwapBuffers)(HDC);
typedef void(WINAPI *PFN_glReadPixels)(int, int, int, int, unsigned int, unsigned int, void *);
typedef void(WINAPI *PFN_glReadBuffer)(unsigned int);
typedef void(WINAPI *PFN_glPixelStorei)(unsigned int, int);
typedef void(WINAPI *PFN_glGetIntegerv)(unsigned int, int *);

#define GL_BACK 0x0405
#define GL_VIEWPORT 0x0BA2
#define GL_READ_BUFFER 0x0C02
#define GL_PACK_ALIGNMENT 0x0D05
#define GL_BGR_EXT 0x80E0
#define GL_UNSIGNED_BYTE 0x1401

#define GL_FRAMEBUFFER 0x8D40
#define GL_READ_FRAMEBUFFER 0x8CA8
#define GL_DRAW_FRAMEBUFFER 0x8CA9
#define GL_RENDERBUFFER 0x8D41
#define GL_RGBA8 0x8058
#define GL_DEPTH24_STENCIL8 0x88F0
#define GL_COLOR_ATTACHMENT0 0x8CE0
#define GL_DEPTH_STENCIL_ATTACHMENT 0x821A
#define GL_FRAMEBUFFER_COMPLETE 0x8CD5
#define GL_COLOR_BUFFER_BIT 0x4000
#define GL_NEAREST 0x2600

typedef PROC(WINAPI *PFN_wglGetProcAddress)(LPCSTR);
typedef BOOL(WINAPI *PFN_wglMakeCurrent)(HDC, HGLRC);
typedef void(WINAPI *PFN_glGenObjects)(int, unsigned int *);
typedef void(WINAPI *PFN_glBindObject)(unsigned int, unsigned int);
typedef void(WINAPI *PFN_glRenderbufferStorage)(unsigned int, unsigned int, int, int);
typedef void(WINAPI *PFN_glFramebufferRenderbuffer)(unsigned int, unsigned int, unsigned int, unsigned int);
typedef unsigned int(WINAPI *PFN_glCheckFramebufferStatus)(unsigned int);
typedef void(WINAPI *PFN_glBlitFramebuffer)(int, int, int, int, int, int, int, int, unsigned int, unsigned int);

static int offscreen, off_w, off_h;
static unsigned int fbo, fbo_status;
static PFN_glBindObject p_glBindFramebuffer;
static PFN_glBlitFramebuffer p_glBlitFramebuffer;

typedef void(WINAPI *PFN_glTexImage2D)(unsigned int, int, int, int, int, int, unsigned int, unsigned int, const void *);
static long tex_uploads[16]; /* level-0 uploads by log2(width), evidence for texture-size tests */
static int tex_max_w, tex_max_h;

static volatile long capture_armed;
static long n_captures, n_capture_attempts;
static int last_w, last_h, last_wnd;
static int capture_every_ms;
static LARGE_INTEGER last_capture;

static int has_token(const char *list, const char *tok)
{
    size_t n = strlen(tok);
    const char *p = list;
    while ((p = strstr(p, tok)) != NULL) {
        if ((p == list || p[-1] == ' ') && (p[n] == ' ' || p[n] == '\0'))
            return 1;
        p += n;
    }
    return 0;
}

const unsigned char *WINAPI wotgl_glGetString(unsigned int name)
{
    const unsigned char *s = ((PFN_glGetString)wotgl_procs[WOTGL_IDX_glGetString])(name);
    if (name != GL_EXTENSIONS || s == NULL)
        return s;
    InterlockedIncrement(&n_getstring_ext);
    if (trimmed_ext[0] == '\0') {
        int i;
        for (i = 0; known_ext[i]; i++) {
            if (has_token((const char *)s, known_ext[i])) {
                strcat_s(trimmed_ext, sizeof trimmed_ext, known_ext[i]);
                strcat_s(trimmed_ext, sizeof trimmed_ext, " ");
            }
        }
        strcpy_s(kept_list, sizeof kept_list, trimmed_ext);
    }
    return (const unsigned char *)trimmed_ext;
}

void WINAPI wotgl_glReadPixels(int x, int y, int w, int h, unsigned int fmt, unsigned int type, void *data)
{
    ((PFN_glReadPixels)wotgl_procs[WOTGL_IDX_glReadPixels])(x, y, w, h, fmt, type, data);
    InterlockedExchange(&capture_armed, 1);
}

void WINAPI wotgl_glTexImage2D(unsigned int target, int level, int internal, int w, int h, int border,
                               unsigned int fmt, unsigned int type, const void *data)
{
    ((PFN_glTexImage2D)wotgl_procs[WOTGL_IDX_glTexImage2D])(target, level, internal, w, h, border, fmt, type, data);
    if (level == 0 && w > 0) {
        int lg = 0;
        while ((1 << (lg + 1)) <= w && lg < 15)
            lg++;
        InterlockedIncrement(&tex_uploads[lg]);
        if (w * h > tex_max_w * tex_max_h) {
            tex_max_w = w;
            tex_max_h = h;
        }
    }
}

/* Save the finished back buffer as a bottom-up 24-bit BMP (same row order as OpenGL). */
static void capture_back_buffer(HDC dc)
{
    RECT rc;
    HWND wnd = WindowFromDC(dc);
    int w, h, stride, old_read = GL_BACK, old_align = 4;
    unsigned char *pix;
    char path[MAX_PATH];
    FILE *f;
    int vp[4] = {0, 0, 0, 0};
    n_capture_attempts++;
    /* The engine sets the viewport to the whole frame; the window's client rect is not reliable
     * (degenerate when the window lives on an invisible desktop). */
    ((PFN_glGetIntegerv)GetProcAddress(real_gl, "glGetIntegerv"))(GL_VIEWPORT, vp);
    w = vp[2];
    h = vp[3];
    if ((w <= 0 || h <= 0) && wnd && GetClientRect(wnd, &rc)) {
        w = rc.right - rc.left;
        h = rc.bottom - rc.top;
    }
    last_w = w;
    last_h = h;
    last_wnd = wnd != NULL;
    if (w <= 0 || h <= 0)
        return;
    stride = (w * 3 + 3) & ~3;
    pix = (unsigned char *)malloc((size_t)stride * h);
    if (!pix)
        return;
    ((PFN_glGetIntegerv)GetProcAddress(real_gl, "glGetIntegerv"))(GL_READ_BUFFER, &old_read);
    ((PFN_glGetIntegerv)GetProcAddress(real_gl, "glGetIntegerv"))(GL_PACK_ALIGNMENT, &old_align);
    ((PFN_glReadBuffer)GetProcAddress(real_gl, "glReadBuffer"))(fbo ? GL_COLOR_ATTACHMENT0 : GL_BACK);
    ((PFN_glPixelStorei)GetProcAddress(real_gl, "glPixelStorei"))(GL_PACK_ALIGNMENT, 4);
    ((PFN_glReadPixels)wotgl_procs[WOTGL_IDX_glReadPixels])(0, 0, w, h, GL_BGR_EXT, GL_UNSIGNED_BYTE, pix);
    ((PFN_glPixelStorei)GetProcAddress(real_gl, "glPixelStorei"))(GL_PACK_ALIGNMENT, old_align);
    ((PFN_glReadBuffer)GetProcAddress(real_gl, "glReadBuffer"))((unsigned int)old_read);
    n_captures++;
    {
        /* local wall-clock time in the name, to match the game's own timestamped log lines */
        SYSTEMTIME st;
        GetLocalTime(&st);
        sprintf_s(path, sizeof path, "%s\\ShotGL%04ld-%02d%02d%02d%03d.bmp", dll_dir, n_captures, st.wHour,
                  st.wMinute, st.wSecond, st.wMilliseconds);
    }
    if (fopen_s(&f, path, "wb") == 0 && f) {
        BITMAPFILEHEADER fh = {0};
        BITMAPINFOHEADER ih = {0};
        fh.bfType = 0x4D42;
        fh.bfOffBits = sizeof fh + sizeof ih;
        fh.bfSize = fh.bfOffBits + (DWORD)stride * h;
        ih.biSize = sizeof ih;
        ih.biWidth = w;
        ih.biHeight = h;
        ih.biPlanes = 1;
        ih.biBitCount = 24;
        fwrite(&fh, sizeof fh, 1, f);
        fwrite(&ih, sizeof ih, 1, f);
        fwrite(pix, (size_t)stride, (size_t)h, f);
        fclose(f);
    }
    free(pix);
}

static void create_offscreen_fbo(void)
{
    PFN_wglGetProcAddress gpa = (PFN_wglGetProcAddress)GetProcAddress(real_gl, "wglGetProcAddress");
    PFN_glGenObjects gen_fb = (PFN_glGenObjects)gpa("glGenFramebuffers");
    PFN_glGenObjects gen_rb = (PFN_glGenObjects)gpa("glGenRenderbuffers");
    PFN_glBindObject bind_rb = (PFN_glBindObject)gpa("glBindRenderbuffer");
    PFN_glRenderbufferStorage storage = (PFN_glRenderbufferStorage)gpa("glRenderbufferStorage");
    PFN_glFramebufferRenderbuffer attach = (PFN_glFramebufferRenderbuffer)gpa("glFramebufferRenderbuffer");
    PFN_glCheckFramebufferStatus status = (PFN_glCheckFramebufferStatus)gpa("glCheckFramebufferStatus");
    unsigned int rb[2];
    p_glBindFramebuffer = (PFN_glBindObject)gpa("glBindFramebuffer");
    p_glBlitFramebuffer = (PFN_glBlitFramebuffer)gpa("glBlitFramebuffer");
    if (!gen_fb || !gen_rb || !bind_rb || !storage || !attach || !status || !p_glBindFramebuffer || !p_glBlitFramebuffer)
        return;
    gen_fb(1, &fbo);
    gen_rb(2, rb);
    p_glBindFramebuffer(GL_FRAMEBUFFER, fbo);
    bind_rb(GL_RENDERBUFFER, rb[0]);
    storage(GL_RENDERBUFFER, GL_RGBA8, off_w, off_h);
    attach(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, rb[0]);
    bind_rb(GL_RENDERBUFFER, rb[1]);
    storage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8, off_w, off_h);
    attach(GL_FRAMEBUFFER, GL_DEPTH_STENCIL_ATTACHMENT, GL_RENDERBUFFER, rb[1]);
    fbo_status = status(GL_FRAMEBUFFER);
    if (fbo_status != GL_FRAMEBUFFER_COMPLETE) {
        p_glBindFramebuffer(GL_FRAMEBUFFER, 0);
        fbo = 0;
    }
}

BOOL WINAPI wotgl_wglMakeCurrent(HDC dc, HGLRC rc)
{
    BOOL ok = ((PFN_wglMakeCurrent)wotgl_procs[WOTGL_IDX_wglMakeCurrent])(dc, rc);
    if (ok && rc && offscreen) {
        if (!fbo)
            create_offscreen_fbo();
        else
            p_glBindFramebuffer(GL_FRAMEBUFFER, fbo);
    }
    return ok;
}

BOOL WINAPI wotgl_wglSwapBuffers(HDC dc)
{
    BOOL ok;
    if (capture_every_ms > 0) {
        LARGE_INTEGER now;
        QueryPerformanceCounter(&now);
        if (!last_capture.QuadPart)
            last_capture = now;
        else if ((now.QuadPart - last_capture.QuadPart) * 1000 / freq.QuadPart >= capture_every_ms) {
            last_capture = now;
            InterlockedExchange(&capture_armed, 1);
        }
    }
    if (InterlockedExchange(&capture_armed, 0))
        capture_back_buffer(dc);
    if (fbo) { /* show the offscreen frame in the window too (when it is visible) */
        p_glBindFramebuffer(GL_READ_FRAMEBUFFER, fbo);
        p_glBindFramebuffer(GL_DRAW_FRAMEBUFFER, 0);
        p_glBlitFramebuffer(0, 0, off_w, off_h, 0, 0, off_w, off_h, GL_COLOR_BUFFER_BIT, GL_NEAREST);
        ok = ((PFN_wglSwapBuffers)wotgl_procs[WOTGL_IDX_wglSwapBuffers])(dc);
        p_glBindFramebuffer(GL_FRAMEBUFFER, fbo);
    } else
        ok = ((PFN_wglSwapBuffers)wotgl_procs[WOTGL_IDX_wglSwapBuffers])(dc);
    InterlockedIncrement(&n_swaps);
    if (fps_limit > 0) {
        LARGE_INTEGER now;
        if (!timer_raised) {
            timer_raised = 1;
            timeBeginPeriod(1); /* 1 ms Sleep granularity; released at process exit */
        }
        LONGLONG frame = freq.QuadPart / fps_limit, target;
        QueryPerformanceCounter(&now);
        target = last_swap.QuadPart + frame;
        if (last_swap.QuadPart && now.QuadPart < target) {
            n_waits++;
            /* coarse sleep, then spin for the last ~1.5 ms */
            while (now.QuadPart < target) {
                LONGLONG left_us = (target - now.QuadPart) * 1000000 / freq.QuadPart;
                if (left_us > 1500)
                    Sleep((DWORD)((left_us - 1000) / 1000));
                QueryPerformanceCounter(&now);
            }
            last_swap.QuadPart = target; /* keep a steady cadence */
        } else {
            last_swap = now;
        }
    }
    return ok;
}

static void write_log(void)
{
    char path[MAX_PATH];
    FILE *f;
    sprintf_s(path, sizeof path, "%s\\wotgl32.log", dll_dir);
    if (fopen_s(&f, path, "w") == 0 && f) {
        fprintf(f, "wotgl32 FPSLimit=%d swaps=%ld limiter_waits=%ld glGetString(GL_EXTENSIONS)=%ld captures=%ld/%ld\n",
                fps_limit, n_swaps, n_waits, n_getstring_ext, n_captures, n_capture_attempts);
        fprintf(f, "last capture size %dx%d (window %d)\n", last_w, last_h, last_wnd);
        fprintf(f, "offscreen=%d fbo=%u status=0x%X size=%dx%d\n", offscreen, fbo, fbo_status, off_w, off_h);
        {
            int i;
            fprintf(f, "largest level-0 texture uploaded: %dx%d; level-0 uploads by width:", tex_max_w, tex_max_h);
            for (i = 0; i < 16; i++)
                if (tex_uploads[i])
                    fprintf(f, " %d:%ld", 1 << i, tex_uploads[i]);
            fprintf(f, "\n");
        }
        fprintf(f, "extensions exposed: %s\n", kept_list);
        fclose(f);
    }
}

BOOL WINAPI DllMain(HINSTANCE inst, DWORD reason, LPVOID reserved)
{
    (void)reserved;
    if (reason == DLL_PROCESS_ATTACH) {
        char sys[MAX_PATH], path[MAX_PATH], ini[MAX_PATH], *slash;
        int i;
        DisableThreadLibraryCalls(inst);
        GetModuleFileNameA(inst, dll_dir, sizeof dll_dir);
        slash = strrchr(dll_dir, '\\');
        if (slash)
            *slash = '\0';
        /* 32-bit process: System32 is redirected to SysWOW64 by WOW64. */
        GetSystemDirectoryA(sys, sizeof sys);
        sprintf_s(path, sizeof path, "%s\\opengl32.dll", sys);
        real_gl = LoadLibraryA(path);
        if (!real_gl)
            return FALSE;
        for (i = 0; i < WOTGL_COUNT; i++)
            wotgl_procs[i] = (void *)GetProcAddress(real_gl, wotgl_names[i]);
        sprintf_s(ini, sizeof ini, "%s\\wotgl32.ini", dll_dir);
        fps_limit = GetPrivateProfileIntA("wotgl32", "FPSLimit", 120, ini);
        capture_every_ms = GetPrivateProfileIntA("wotgl32", "CaptureEveryMs", 0, ini);
        offscreen = GetPrivateProfileIntA("wotgl32", "Offscreen", 0, ini);
        off_w = GetPrivateProfileIntA("wotgl32", "OffscreenWidth", 1024, ini);
        off_h = GetPrivateProfileIntA("wotgl32", "OffscreenHeight", 768, ini);
        QueryPerformanceFrequency(&freq);
    } else if (reason == DLL_PROCESS_DETACH) {
        write_log();
    }
    return TRUE;
}
