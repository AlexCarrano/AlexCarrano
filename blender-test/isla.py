"""Escena de prueba: isla flotante low-poly (estilo juego).
Uso: blender -b --python isla.py
Genera isla.blend, isla.glb e isla.png junto a este script.
"""
import bpy, bmesh, math, random, os
from mathutils import Vector

OUT = os.path.dirname(os.path.abspath(__file__))
random.seed(7)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def mat(name, color, rough=0.8, emit=None, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 1.2
    return m


def jitter(obj, amount, only_below=None):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        if only_below is None or v.co.z < only_below:
            v.co += Vector([random.uniform(-amount, amount) for _ in range(3)])
    bm.to_mesh(obj.data)
    bm.free()


def flat(obj, m):
    obj.data.materials.append(m)
    for p in obj.data.polygons:
        p.use_smooth = False


M_GRASS = mat("Hierba", (0.25, 0.6, 0.2))
M_DIRT = mat("Tierra", (0.4, 0.25, 0.13))
M_ROCK = mat("Roca", (0.45, 0.45, 0.5))
M_TRUNK = mat("Tronco", (0.35, 0.2, 0.1))
M_LEAF = mat("Hojas", (0.15, 0.5, 0.2))
M_CRYSTAL = mat("Cristal", (0.1, 0.45, 1.0), rough=0.1, emit=(0.1, 0.4, 1.0))
M_GOLD = mat("Oro", (1.0, 0.75, 0.2), rough=0.25, metal=1.0)
M_WOOD = mat("Madera", (0.55, 0.32, 0.15))

# Isla: parte superior (hierba) y cono invertido (tierra)
bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=3, depth=0.4, location=(0, 0, 0))
top = bpy.context.object; top.name = "Isla_Hierba"
jitter(top, 0.12); flat(top, M_GRASS)

bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=3, radius2=0, depth=3.5,
                                location=(0, 0, -1.95), rotation=(math.pi, 0, 0))
base = bpy.context.object; base.name = "Isla_Tierra"
jitter(base, 0.25); flat(base, M_DIRT)

# Árbol
bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.15, depth=1.6, location=(-1.2, 0.6, 1.0))
flat(bpy.context.object, M_TRUNK); bpy.context.object.name = "Arbol_Tronco"
for i, (z, r) in enumerate([(2.0, 1.0), (2.6, 0.75), (3.1, 0.5)]):
    bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=r, depth=0.9, location=(-1.2, 0.6, z))
    o = bpy.context.object; o.name = f"Arbol_Copa_{i}"
    jitter(o, 0.06); flat(o, M_LEAF)

# Rocas
for i in range(5):
    a = random.uniform(0, 2 * math.pi); d = random.uniform(1.6, 2.6)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=random.uniform(0.2, 0.4),
                                          location=(math.cos(a) * d, math.sin(a) * d, 0.25))
    o = bpy.context.object; o.name = f"Roca_{i}"
    o.scale.z = 0.6; jitter(o, 0.05); flat(o, M_ROCK)

# Cristales brillantes
for i, (x, y, h, tilt) in enumerate([(1.2, -0.8, 1.2, 0.0), (1.6, -0.3, 0.8, 0.3), (0.8, -1.2, 0.7, -0.35)]):
    bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.25, depth=h,
                                    location=(x, y, 0.2 + h / 2), rotation=(tilt, tilt * 0.5, 0))
    o = bpy.context.object; o.name = f"Cristal_{i}"; flat(o, M_CRYSTAL)

# Cofre del tesoro
bpy.ops.mesh.primitive_cube_add(size=1, location=(0.6, 1.3, 0.45))
c = bpy.context.object; c.name = "Cofre"; c.scale = (0.7, 0.45, 0.4)
c.rotation_euler.z = math.radians(-20); flat(c, M_WOOD)
bpy.ops.mesh.primitive_cube_add(size=1, location=(0.6, 1.3, 0.72))
t = bpy.context.object; t.name = "Cofre_Tapa"; t.scale = (0.76, 0.5, 0.18)
t.rotation_euler.z = math.radians(-20); flat(t, M_WOOD)
bpy.ops.mesh.primitive_cube_add(size=1, location=(0.6, 1.3, 0.6))
g = bpy.context.object; g.name = "Cofre_Banda"; g.scale = (0.1, 0.52, 0.62)
g.rotation_euler.z = math.radians(-20); flat(g, M_GOLD)

# Agrupar todo bajo un objeto raíz (útil para exportar a motores de juego)
bpy.ops.object.empty_add(location=(0, 0, 0)); root = bpy.context.object; root.name = "IslaFlotante"
for o in scene.objects:
    if o is not root:
        o.parent = root

# Cámara, luz y fondo
bpy.ops.object.camera_add(location=(10, -10, 5.5))
cam = bpy.context.object; scene.camera = cam
direction = Vector((0, 0, 0.6)) - cam.location
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 40

bpy.ops.object.light_add(type="SUN", location=(5, -3, 10))
sun = bpy.context.object; sun.data.energy = 3.2; sun.rotation_euler = (math.radians(40), math.radians(20), math.radians(30))
sun.data.angle = math.radians(5)

world = bpy.data.worlds.new("Cielo"); scene.world = world; world.use_nodes = True
nt = world.node_tree; bg = nt.nodes["Background"]
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
rng = nt.nodes.new("ShaderNodeMapRange")
rng.inputs["From Min"].default_value = -0.55; rng.inputs["From Max"].default_value = 0.1
ramp = nt.nodes.new("ShaderNodeValToRGB")
coord = nt.nodes.new("ShaderNodeTexCoord")
ramp.color_ramp.elements[0].color = (0.95, 0.7, 0.55, 1)
ramp.color_ramp.elements[1].color = (0.15, 0.35, 0.85, 1)
nt.links.new(coord.outputs["Generated"], sep.inputs["Vector"])
nt.links.new(sep.outputs["Z"], rng.inputs["Value"])
nt.links.new(rng.outputs["Result"], ramp.inputs["Fac"])
nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
bg.inputs["Strength"].default_value = 0.6

# Render
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
scene.render.filepath = os.path.join(OUT, "isla.png")
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Punchy"

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "isla.blend"))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "isla.glb"), export_format="GLB",
                          use_selection=False, export_cameras=False, export_lights=False)
bpy.ops.render.render(write_still=True)
print("LISTO")
