"""Offline compile of WoTD3D11Drv's embedded HLSL (native/wotd3d11drv/FileResource.cpp) with the
system d3dcompiler_47.dll (Windows; skipped elsewhere). The renderer compiles them at run time, so a
syntax error would otherwise only show up in the game's log (M4.2/M4.3: spell lights, shadows, AO)."""
import ctypes
import re
import sys
import unittest
from pathlib import Path

SRC = Path(__file__).resolve().parents[1] / 'native' / 'wotd3d11drv' / 'FileResource.cpp'


def shader_source(name: str) -> str:
    text = SRC.read_text(encoding='utf-8')
    m = re.search(r'filename == "' + re.escape(name) + r'"\)\s*\{.*?return (R"\(.*?\)");', text, re.S)
    if not m:
        raise KeyError(name)
    return ''.join(re.findall(r'R"\((.*?)\)"', m.group(1), re.S))


def _compiler():
    if sys.platform != 'win32':
        return None
    try:
        return ctypes.WinDLL('d3dcompiler_47.dll')
    except OSError:
        return None


class _Macro(ctypes.Structure):
    _fields_ = [('Name', ctypes.c_char_p), ('Definition', ctypes.c_char_p)]


def compile_hlsl(dll, code: str, target: str, defines=()) -> tuple[bool, str]:
    fn = dll.D3DCompile
    fn.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_char_p, ctypes.POINTER(_Macro), ctypes.c_void_p,
                   ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint, ctypes.c_uint,
                   ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_void_p)]
    data = code.encode()
    macros = (_Macro * (len(defines) + 1))(*[_Macro(d.encode(), b'1') for d in defines], _Macro(None, None))
    out, err = ctypes.c_void_p(), ctypes.c_void_p()
    hr = fn(data, len(data), b'shader', macros, None, b'main', target.encode(), 1 << 11, 0, ctypes.byref(out), ctypes.byref(err))
    msg = ''
    if err.value:
        vt = ctypes.cast(err, ctypes.POINTER(ctypes.POINTER(ctypes.c_void_p))).contents
        ptr = ctypes.WINFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p)(vt[3])(err)
        size = ctypes.WINFUNCTYPE(ctypes.c_size_t, ctypes.c_void_p)(vt[4])(err)
        msg = ctypes.string_at(ptr, size).decode('latin-1')
    return hr == 0, msg


class EmbeddedShaderTests(unittest.TestCase):
    CASES = [
        ('shaders/Scene.vert', 'vs_5_0', ()),
        ('shaders/Scene.frag', 'ps_5_0', ()),
        ('shaders/Scene.frag', 'ps_5_0', ('ALPHATEST',)),
        ('shaders/Scene.frag', 'ps_5_0', ('BLEND_ADD',)),
        ('shaders/Scene.frag', 'ps_5_0', ('ALPHATEST', 'BLEND_MOD')),
        ('shaders/Scene.frag', 'ps_5_0', ('BLEND_ADD', 'SCENE_DEPTH_MS')),
        ('shaders/Scene.frag', 'ps_5_0', ('ALPHATEST', 'BLEND_MOD', 'SCENE_DEPTH_MS')),
        ('shaders/MoonShadow.vert', 'vs_5_0', ()),
        ('shaders/SpellShadow.vert', 'vs_5_0', ()),
        ('shaders/AO.frag', 'ps_5_0', ()),
        ('shaders/AOBlur.frag', 'ps_5_0', ()),
        ('shaders/AOApply.frag', 'ps_5_0', ()),
        ('shaders/AOApply.frag', 'ps_5_0', ('AO_VIEW',)),
    ]

    def test_strand_shaders_compile(self):
        # M4.6: one block holds the shared declarations, then the vertex and the pixel shader
        dll = _compiler()
        if dll is None:
            self.skipTest('d3dcompiler_47.dll not available')
        text = SRC.read_text(encoding='utf-8')
        block = text[text.index('filename == "shaders/Strand.vert" ||'):]
        common, vert, frag = re.findall(r'R"\((.*?)\)"', block, re.S)[:3]
        for code, target in ((common + vert, 'vs_5_0'), (common + frag, 'ps_5_0')):
            ok, msg = compile_hlsl(dll, code, target)
            self.assertTrue(ok, msg)

    def test_globe_shaders_compile(self):
        # M4.6.1: the Light Orb's sphere impostor - same layout as the strands (shared block, then VS and PS)
        dll = _compiler()
        if dll is None:
            self.skipTest('d3dcompiler_47.dll not available')
        text = SRC.read_text(encoding='utf-8')
        block = text[text.index('filename == "shaders/Globe.vert" ||'):]
        common, vert, frag = re.findall(r'R"\((.*?)\)"', block, re.S)[:3]
        for code, target, defs in ((common + vert, 'vs_5_0', ()), (common + frag, 'ps_5_0', ()), (common + frag, 'ps_5_0', ('GLOW',))):
            ok, msg = compile_hlsl(dll, code, target, defs)
            self.assertTrue(ok, msg)

    def test_glow_shaders_compile(self):
        # M4.7: the strand glow variant and the composite
        dll = _compiler()
        if dll is None:
            self.skipTest('d3dcompiler_47.dll not available')
        text = SRC.read_text(encoding='utf-8')
        block = text[text.index('filename == "shaders/Strand.vert" ||'):]
        common, vert, frag = re.findall(r'R"\((.*?)\)"', block, re.S)[:3]
        ok, msg = compile_hlsl(dll, common + frag, 'ps_5_0', ('GLOW',))
        self.assertTrue(ok, msg)
        ok, msg = compile_hlsl(dll, shader_source('shaders/GlowComposite.frag'), 'ps_5_0')
        self.assertTrue(ok, msg)
        block = text[text.index('filename == "shaders/Distort.vert" ||'):]
        common, vert, frag = re.findall(r'R"\((.*?)\)"', block, re.S)[:3]
        for code, target in ((common + vert, 'vs_5_0'), (common + frag, 'ps_5_0')):
            ok, msg = compile_hlsl(dll, code, target)
            self.assertTrue(ok, msg)

    def test_flame_shaders_compile(self):
        # M4.7.1: procedural flame volumes - shared block, the VS, the noise block, then the PS
        dll = _compiler()
        if dll is None:
            self.skipTest('d3dcompiler_47.dll not available')
        text = SRC.read_text(encoding='utf-8')
        block = text[text.index('filename == "shaders/Flame.vert" ||'):]
        common, vert, noise, frag = re.findall(r'R"\((.*?)\)"', block, re.S)[:4]
        for code, target in ((common + vert, 'vs_5_0'), (common + noise + frag, 'ps_5_0')):
            ok, msg = compile_hlsl(dll, code, target)
            self.assertTrue(ok, msg)

    def test_strand_frame_constants_match(self):
        # the strand and globe shaders share the frame constant buffer filled by WoTStrands.cpp (FrameCB)
        text = SRC.read_text(encoding='utf-8')
        cpp = re.search(r'struct FrameCB\s*\{(.*?)\};', (SRC.parent / 'WoTStrands.cpp').read_text(encoding='utf-8'), re.S).group(1)
        n_cpp = len(re.findall(r'vec4\s+\w+', cpp)) + 4     # + the float[16] projection
        for name in ('Strand', 'Globe', 'Distort', 'Flame'):
            block = text[text.index(f'filename == "shaders/{name}.vert" ||'):]
            cb = re.search(r'cbuffer StrandFrame[^{]*\{(.*?)\}', block, re.S).group(1)
            n = len(re.findall(r'float4\s+\w+', cb)) + 4 * len(re.findall(r'float4x4', cb))
            self.assertEqual(n, n_cpp, name)

    def test_sources_fit_msvc_string_literals(self):
        # MSVC refuses a single string literal over ~16 KB (C2026): long shaders are split
        text = SRC.read_text(encoding='utf-8')
        self.assertLess(max(len(p) for p in re.findall(r'R"\((.*?)\)"', text, re.S)), 16000)

    def test_scene_constants_match_the_cpp_layout(self):
        # every vec4 of WoTMaterialConstants (C++) has its float4 in Scene.frag's cbuffer, same order
        header = (SRC.parent / 'WoTMaterials.h').read_text(encoding='utf-8')
        cpp = re.search(r'struct WoTMaterialConstants\s*\{(.*?)\};', header, re.S).group(1)
        cpp_names = re.findall(r'vec4\s+(\w+)', cpp)
        hlsl = re.search(r'cbuffer WoTMaterialUniforms[^{]*\{(.*?)\}', shader_source('shaders/Scene.frag'), re.S).group(1)
        hlsl_names = re.findall(r'float4\s+(\w+)', hlsl)
        self.assertEqual([n.lower() for n in cpp_names], [n[1:].lower() for n in hlsl_names])

    @unittest.skipIf(_compiler() is None, 'd3dcompiler_47.dll not available')
    def test_every_shader_compiles(self):
        dll = _compiler()
        for name, target, defines in self.CASES:
            ok, msg = compile_hlsl(dll, shader_source(name), target, defines)
            self.assertTrue(ok, f'{name} {defines}: {msg[:600]}')


if __name__ == '__main__':
    unittest.main()
