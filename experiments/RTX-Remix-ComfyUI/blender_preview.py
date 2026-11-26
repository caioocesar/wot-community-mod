# Original work for the WheelOfTimeMod project (Milestone 2, Track C3).
# Headless Blender preview of one PBR map set: a 2x2-tiled floor (shows seams) and a sphere under
# a low grazing key light (shows normal/height/roughness response). CPU Cycles, so it never
# competes with GPU jobs. Usage:
#   blender --factory-startup -b -P blender_preview.py -- <map_dir> <name> <out.png> [samples]
import sys
from pathlib import Path

import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
map_dir, name, out = Path(argv[0]), argv[1], Path(argv[2])
samples = int(argv[3]) if len(argv) > 3 else 48

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = samples
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 1280, 640
scene.render.filepath = str(out)
scene.view_settings.view_transform = "Standard"


def img(key, colour):
    im = bpy.data.images.load(str(map_dir / f"{name}_{key}.png"))
    im.colorspace_settings.name = colour
    return im


def material(tile):
    m = bpy.data.materials.new(f"{name}_x{tile}")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (tile, tile, 1)
    nt.links.new(coord.outputs["UV"], mapping.inputs["Vector"])

    def tex(key, colour):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img(key, colour)
        nt.links.new(mapping.outputs["Vector"], t.inputs["Vector"])
        return t

    bc, ao = tex("BC", "sRGB"), tex("AO", "Non-Color")
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.6
    nt.links.new(bc.outputs["Color"], mix.inputs["A"])
    nt.links.new(ao.outputs["Color"], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    nt.links.new(tex("R", "Non-Color").outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(tex("M", "Non-Color").outputs["Color"], bsdf.inputs["Metallic"])
    # DirectX normal map: flip green for Blender (OpenGL convention)
    n = tex("N", "Non-Color")
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    comb = nt.nodes.new("ShaderNodeCombineColor")
    inv = nt.nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(n.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Red"], comb.inputs["Red"])
    nt.links.new(sep.outputs["Green"], inv.inputs[1])
    nt.links.new(inv.outputs["Value"], comb.inputs["Green"])
    nt.links.new(sep.outputs["Blue"], comb.inputs["Blue"])
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(comb.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return m


bpy.ops.mesh.primitive_plane_add(size=4, location=(0, 0, 0))
bpy.context.object.data.materials.append(material(2))         # 2x2 tiling: seams would show
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.7, location=(0.6, 0.4, 0.7), segments=96, ring_count=48)
bpy.ops.object.shade_smooth()
bpy.context.object.data.materials.append(material(2))

bpy.ops.object.light_add(type="SUN", location=(0, 0, 5), rotation=(1.25, 0.0, 0.9))
bpy.context.object.data.energy = 4.0
bpy.context.object.data.angle = 0.05
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.03, 0.035, 0.05, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
scene.world = world

bpy.ops.object.camera_add(location=(0, -4.6, 3.1), rotation=(0.98, 0, 0))
scene.camera = bpy.context.object
bpy.ops.render.render(write_still=True)
print("PREVIEW", out)
