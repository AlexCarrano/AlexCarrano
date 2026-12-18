"""Escena de prueba: isla flotante estilizada con formas suaves y orgánicas.
Uso: blender -b --python isla.py
Genera isla.blend, isla.glb e isla.png junto a este script.
"""
import bpy, bmesh, math, random, os
from mathutils import Vector, noise

OUT = os.path.dirname(os.path.abspath(__file__))
random.seed(7)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
ROOT_OBJS = []


# ---------- utilidades ----------
def mat(name, color, rough=0.7, emit=None, emit_strength=1.0, metal=0.0, trans=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Transmission Weight"].default_value = trans
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = emit_strength
    return m


def finish(obj, m, smooth=True, name=None):
    if name:
        obj.name = name
    obj.data.materials.clear()
    obj.data.materials.append(m)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    ROOT_OBJS.append(obj)
    return obj


def add_mod(obj, kind, **kw):
    md = obj.modifiers.new(kind.lower(), kind)
    for k, v in kw.items():
        setattr(md, k, v)
    return md


def noisy(obj, strength, scale, seed=0.0):
    """Desplaza los vértices con ruido 3D (relieve orgánico)."""
    obj.data.update()
    for v in obj.data.vertices:
        p = v.co * scale + Vector((seed, seed * 1.7, seed * 0.3))
        v.co += v.normal * noise.noise(p) * strength + noise.noise_vector(p) * strength * 0.4


def subdivided(obj, levels):
    bpy.context.view_layer.objects.active = obj
    md = add_mod(obj, "SUBSURF", levels=levels, render_levels=levels)
    bpy.ops.object.modifier_apply(modifier=md.name)


# ---------- materiales ----------
M_GRASS = mat("Hierba", (0.22, 0.55, 0.16), rough=0.85)
M_GRASS2 = mat("HierbaClara", (0.42, 0.7, 0.2), rough=0.85)
M_DIRT = mat("Tierra", (0.38, 0.22, 0.12), rough=0.95)
M_DIRT_DARK = mat("TierraOscura", (0.22, 0.13, 0.08), rough=0.95)
M_ROCK = mat("Roca", (0.42, 0.42, 0.46), rough=0.8)
M_TRUNK = mat("Tronco", (0.33, 0.19, 0.1), rough=0.9)
M_LEAF = mat("Hojas", (0.12, 0.45, 0.18), rough=0.75)
M_LEAF2 = mat("HojasClaras", (0.25, 0.6, 0.2), rough=0.75)
M_CRYSTAL = mat("Cristal", (0.05, 0.3, 0.9), rough=0.05, emit=(0.1, 0.4, 1.0), emit_strength=0.8)
M_GOLD = mat("Oro", (1.0, 0.72, 0.25), rough=0.2, metal=1.0)
M_WOOD = mat("Madera", (0.5, 0.28, 0.12), rough=0.7)
M_FLOWER_R = mat("FlorRoja", (0.95, 0.2, 0.25), rough=0.6)
M_FLOWER_Y = mat("FlorAmarilla", (1.0, 0.85, 0.2), rough=0.6)
M_WATER = mat("Agua", (0.2, 0.55, 0.8), rough=0.05, trans=0.6)

# ---------- isla ----------
# Superficie de hierba: disco subdividido con ondulaciones suaves
bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=3, depth=0.5, location=(0, 0, 0),
                                    end_fill_type="TRIFAN")
top = bpy.context.object
subdivided(top, 2)
noisy(top, 0.18, 0.9, seed=1.0)
for v in top.data.vertices:            # borde algo irregular
    r = math.hypot(v.co.x, v.co.y)
    if r > 2.5:
        k = 1 + noise.noise(Vector((v.co.x, v.co.y, 3.0)) * 0.8) * 0.12
        v.co.x *= k; v.co.y *= k
finish(top, M_GRASS, name="Isla_Hierba")

# Base de tierra/roca: cono alto con mucho detalle
bpy.ops.mesh.primitive_cone_add(vertices=96, radius1=2.95, radius2=0.08, depth=4.2,
                                location=(0, 0, -2.25), rotation=(math.pi, 0, 0), end_fill_type="TRIFAN")
base = bpy.context.object
bm = bmesh.new(); bm.from_mesh(base.data)   # cortes horizontales solo en los lados
side = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) > 1e-4
        and min(e.verts[0].co.length, e.verts[1].co.length) > 0.5]
bmesh.ops.subdivide_edges(bm, edges=side, cuts=40, use_grid_fill=True)
bm.to_mesh(base.data); bm.free()
subdivided(base, 1)
base.data.update()
for v in base.data.vertices:
    zw = (base.matrix_world @ v.co).z
    f = max(0.0, min(1.0, (-0.25 - zw) / 0.8))      # sin relieve junto a la hierba
    p = v.co * 0.8 + Vector((4.0, 6.8, 1.2))
    n = noise.noise(p) * 0.45 + noise.noise(v.co * 2.2 + Vector((9, 9, 9))) * 0.06
    v.co += v.normal * n * f + noise.noise_vector(p) * 0.15 * f
finish(base, M_DIRT, name="Isla_Tierra")
# Franjas oscuras por altura (estratos)
base.data.materials.append(M_DIRT_DARK)
for p in base.data.polygons:
    z = (base.matrix_world @ p.center).z
    if math.sin(z * 4.5 + noise.noise(p.center * 1.5) * 2) > 0.55:
        p.material_index = 1


# ---------- árbol ----------
def tree(x, y, s=1.0):
    curve = bpy.data.curves.new("TroncoCurva", "CURVE")
    curve.dimensions = "3D"
    sp = curve.splines.new("BEZIER"); sp.bezier_points.add(2)
    pts = [(0, 0, 0), (0.12, -0.05, 0.9), (-0.05, 0.08, 1.8)]
    for bp, co, rad in zip(sp.bezier_points, pts, (1.4, 1.0, 0.6)):
        bp.co = Vector(co) * s
        bp.handle_left_type = bp.handle_right_type = "AUTO"
        bp.radius = rad
    curve.bevel_depth = 0.14 * s; curve.bevel_resolution = 4; curve.resolution_u = 12
    curve.use_fill_caps = True
    o = bpy.data.objects.new("Arbol_Tronco", curve)
    scene.collection.objects.link(o); o.location = (x, y, 0.15)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.object
    noisy(o, 0.02, 6.0, seed=2.0)
    finish(o, M_TRUNK, name="Arbol_Tronco")
    # Copa: varias esferas deformadas
    blobs = [((0, 0, 2.1), 0.95), ((0.55, 0.2, 1.8), 0.7), ((-0.5, -0.25, 1.85), 0.72),
             ((0.1, -0.45, 2.5), 0.6), ((-0.15, 0.35, 2.6), 0.62), ((0.05, 0.05, 2.95), 0.5)]
    for i, (c, r) in enumerate(blobs):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=r * s,
                                              location=(x + c[0] * s, y + c[1] * s, 0.15 + c[2] * s))
        b = bpy.context.object
        noisy(b, 0.12 * s, 2.2, seed=i * 3.1)
        finish(b, M_LEAF if i % 2 == 0 else M_LEAF2, name=f"Arbol_Copa_{i}")


tree(-1.2, 0.7, 1.0)

# ---------- rocas suaves ----------
for i in range(7):
    a = random.uniform(0, 2 * math.pi); d = random.uniform(1.5, 2.6)
    r = random.uniform(0.18, 0.4)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=r,
                                          location=(math.cos(a) * d, math.sin(a) * d, 0.2 + r * 0.25))
    o = bpy.context.object
    o.scale = (1, random.uniform(0.7, 1.1), random.uniform(0.5, 0.75))
    o.rotation_euler.z = random.uniform(0, math.pi)
    noisy(o, r * 0.35, 1.0 / r, seed=i * 2.3)
    finish(o, M_ROCK, name=f"Roca_{i}")

# ---------- cristales (facetados a propósito, con bisel) ----------
crystals = [(1.2, -0.8, 1.3, 0.0, 0.0), (1.6, -0.35, 0.9, 0.35, 0.2), (0.85, -1.25, 0.8, -0.35, 0.1),
            (1.5, -1.1, 0.55, 0.25, -0.15)]
for i, (x, y, h, tx, ty) in enumerate(crystals):
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.18, depth=h,
                                        location=(x, y, 0.15 + h / 2), rotation=(tx, ty, 0))
    o = bpy.context.object
    bm = bmesh.new(); bm.from_mesh(o.data)
    top_verts = [v for v in bm.verts if v.co.z > 0]
    bmesh.ops.pointmerge(bm, verts=top_verts, merge_co=Vector((0, 0, h / 2 + 0.25)))
    bm.to_mesh(o.data); bm.free()
    finish(o, M_CRYSTAL, smooth=False, name=f"Cristal_{i}")
    add_mod(o, "BEVEL", width=0.02, segments=2)

# ---------- cofre redondeado ----------
cx, cy, rot = 0.55, 1.35, math.radians(-20)
bpy.ops.mesh.primitive_cube_add(size=1, location=(cx, cy, 0.45))
c = bpy.context.object; c.scale = (0.7, 0.45, 0.4); c.rotation_euler.z = rot
finish(c, M_WOOD, name="Cofre")
add_mod(c, "BEVEL", width=0.05, segments=4, affect="EDGES")
bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.225, depth=0.7, location=(cx, cy, 0.65),
                                    rotation=(0, math.pi / 2, rot))
lid = bpy.context.object
bm = bmesh.new(); bm.from_mesh(lid.data)   # media caña: quitar la mitad inferior (x local < 0)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > 0.01], context="VERTS")
bmesh.ops.holes_fill(bm, edges=bm.edges, sides=0)
bm.to_mesh(lid.data); bm.free()
finish(lid, M_WOOD, name="Cofre_Tapa")
add_mod(lid, "BEVEL", width=0.02, segments=3, limit_method="ANGLE")
for off in (-0.22, 0.22):                    # bandas doradas
    d = Vector((math.cos(rot), math.sin(rot), 0)) * off
    bpy.ops.mesh.primitive_cube_add(size=1, location=(cx + d.x, cy + d.y, 0.52))
    g = bpy.context.object; g.scale = (0.07, 0.48, 0.55); g.rotation_euler.z = rot
    finish(g, M_GOLD, name="Cofre_Banda")
    add_mod(g, "BEVEL", width=0.02, segments=3)


# ---------- hierba y flores ----------
def grass_tuft(x, y):
    for k in range(5):
        h = random.uniform(0.15, 0.3)
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.025, depth=h,
                                        location=(x + random.uniform(-0.06, 0.06), y + random.uniform(-0.06, 0.06), 0.2 + h / 2),
                                        rotation=(random.uniform(-0.4, 0.4), random.uniform(-0.4, 0.4), 0))
        finish(bpy.context.object, M_GRASS2, name="Hierba_Mata")


def flower(x, y, m):
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.012, depth=0.22, location=(x, y, 0.3))
    finish(bpy.context.object, M_LEAF2, name="Flor_Tallo")
    for k in range(5):
        a = k / 5 * 2 * math.pi
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.04,
                                             location=(x + math.cos(a) * 0.045, y + math.sin(a) * 0.045, 0.42))
        p = bpy.context.object; p.scale.z = 0.4
        finish(p, m, name="Flor_Petalo")
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.03, location=(x, y, 0.43))
    finish(bpy.context.object, M_FLOWER_Y, name="Flor_Centro")


def clear_spot(x, y):
    """Evita poner hierba/flores encima del cofre, el árbol o los cristales."""
    for px, py, r in [(-1.2, 0.7, 0.5), (cx, cy, 0.6), (1.25, -0.85, 0.7)]:
        if math.hypot(x - px, y - py) < r:
            return False
    return True


placed = 0
while placed < 22:
    a = random.uniform(0, 2 * math.pi); d = random.uniform(0.4, 2.5)
    x, y = math.cos(a) * d, math.sin(a) * d
    if clear_spot(x, y):
        grass_tuft(x, y); placed += 1
placed = 0
while placed < 9:
    a = random.uniform(0, 2 * math.pi); d = random.uniform(0.6, 2.4)
    x, y = math.cos(a) * d, math.sin(a) * d
    if clear_spot(x, y):
        flower(x, y, M_FLOWER_R if placed % 3 else M_FLOWER_Y); placed += 1

# ---------- agrupar ----------
bpy.ops.object.empty_add(location=(0, 0, 0)); root = bpy.context.object; root.name = "IslaFlotante"
for o in ROOT_OBJS:
    o.parent = root

# ---------- cámara, luz y cielo ----------
bpy.ops.object.camera_add(location=(10, -10, 5.5))
cam = bpy.context.object; scene.camera = cam
cam.rotation_euler = (Vector((0, 0, 0.1)) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 38

bpy.ops.object.light_add(type="SUN", location=(5, -3, 10))
sun = bpy.context.object; sun.data.energy = 3.5; sun.data.angle = math.radians(4)
sun.rotation_euler = (math.radians(40), math.radians(20), math.radians(30))

world = bpy.data.worlds.new("Cielo"); scene.world = world; world.use_nodes = True
nt = world.node_tree; bg = nt.nodes["Background"]
coord = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ")
rng = nt.nodes.new("ShaderNodeMapRange"); ramp = nt.nodes.new("ShaderNodeValToRGB")
rng.inputs["From Min"].default_value = -0.55; rng.inputs["From Max"].default_value = 0.1
ramp.color_ramp.elements[0].color = (0.95, 0.65, 0.5, 1)
ramp.color_ramp.elements[1].color = (0.15, 0.35, 0.85, 1)
nt.links.new(coord.outputs["Generated"], sep.inputs["Vector"])
nt.links.new(sep.outputs["Z"], rng.inputs["Value"])
nt.links.new(rng.outputs["Result"], ramp.inputs["Fac"])
nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
bg.inputs["Strength"].default_value = 0.6

# ---------- render ----------
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 96
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
scene.render.filepath = os.path.join(OUT, "isla.png")
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Punchy"

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "isla.blend"))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "isla.glb"), export_format="GLB",
                          export_apply=True, export_cameras=False, export_lights=False)
bpy.ops.render.render(write_still=True)
print("LISTO")
