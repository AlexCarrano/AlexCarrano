"""Genera el futbolista base de Football Legacy 3D y lo exporta a GLB para Godot.

Incluye: cuerpo con proporciones reales; cabeza realista tomada de la malla CC0
«Human Base Meshes» de Blender Studio (tools/blender/data/cabeza_base.json, que se
genera con extract_head.py) con shape keys para variar el rostro; ojos, cejas,
equipación (camiseta, pantalón, medias, botas, guantes de portero), peinados, vello
facial, esqueleto de juego con huesos de física secundaria (pelo y faldón) y
animaciones. Para generar el GLB no hace falta el paquete de Blender Studio: basta
con el JSON incluido.

Uso, desde la carpeta football-legacy:
  blender -b --python tools/blender/build_footballer.py              # genera assets/characters/footballer.glb
  blender -b --python tools/blender/build_footballer.py -- preview   # además renderiza vistas de comprobación
  blender -b --python tools/blender/build_footballer.py -- blend     # además guarda footballer.blend
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix, Quaternion, Euler, noise, kdtree

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(PROJECT, "assets", "characters")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW_DIR = next((a.split("=", 1)[1] for a in ARGS if a.startswith("previewdir=")), os.path.join(OUT_DIR, "preview"))

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30

# El personaje mira hacia -Y (convención de Blender); su izquierda es +X.
# Al exportar a glTF queda mirando hacia +Z, que es el "adelante" del juego.


# ---------------------------------------------------------------- utilidades
def smoothstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def mat(name, color, rough=0.7):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    return m


def link(obj):
    scene.collection.objects.link(obj)
    return obj


def mesh_object(name, verts, faces, material=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    obj = link(bpy.data.objects.new(name, me))
    if material:
        obj.data.materials.append(material)
    for p in me.polygons:
        p.use_smooth = True
    return obj


def activate(obj):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply_modifiers(obj):
    activate(obj)
    for md in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)


def set_color_attribute(obj, name, fn):
    """Atributo de color por esquina; fn(co) -> (r, g, b, a). Lo usan los shaders de Godot como máscaras."""
    me = obj.data
    attr = me.color_attributes.get(name) or me.color_attributes.new(name, "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            attr.data[li].color = fn(co)
    me.color_attributes.active_color = attr
    return attr


def gaussian(co, center, sigma):
    d = Vector(((co[0] - center[0]) / sigma[0], (co[1] - center[1]) / sigma[1], (co[2] - center[2]) / sigma[2]))
    return math.exp(-0.5 * d.length_squared)


# ---------------------------------------------------------------- esqueleto
# Proporciones de un adulto de 1,80 m. Brazos en pose A (45°), que deforma mejor que la T.
ARM_DIR = Vector((0.70, 0.0, -0.714)).normalized()
SHOULDER_J = Vector((0.19, 0.012, 1.445))
ELBOW = SHOULDER_J + ARM_DIR * 0.29
WRIST = ELBOW + ARM_DIR * 0.25
FINGERS = WRIST + ARM_DIR * 0.165
HIP_J = Vector((0.092, 0.0, 0.915))
KNEE = Vector((0.095, -0.012, 0.50))
ANKLE = Vector((0.095, 0.02, 0.09))
BALL = Vector((0.095, -0.105, 0.03))
TOE = Vector((0.095, -0.185, 0.028))

# nombre, cabeza, cola, padre, deforma
BONES = [
    ("root", (0, 0, 0), (0, 0, 0.25), None, False),
    ("hips", (0, 0, 0.94), (0, 0, 1.06), "root", True),
    ("spine", (0, 0, 1.06), (0, 0.0, 1.22), "hips", True),
    ("chest", (0, 0, 1.22), (0, 0.006, 1.44), "spine", True),
    ("neck", (0, 0.012, 1.47), (0, 0.018, 1.585), "chest", True),
    ("head", (0, 0.018, 1.585), (0, 0.018, 1.80), "neck", True),
    ("shoulder_L", (0.03, 0.01, 1.44), (0.175, 0.012, 1.455), "chest", True),
    ("upper_arm_L", SHOULDER_J, ELBOW, "shoulder_L", True),
    ("forearm_L", ELBOW, WRIST, "upper_arm_L", True),
    ("hand_L", WRIST, FINGERS, "forearm_L", True),
    ("thigh_L", HIP_J, KNEE, "hips", True),
    ("shin_L", KNEE, ANKLE, "thigh_L", True),
    ("foot_L", ANKLE, BALL, "shin_L", True),
    ("toe_L", BALL, TOE, "foot_L", True),
    # Física secundaria (se simulan en Godot): melena, coleta y faldón de la camiseta.
    ("hair_1", (0, 0.067, 1.70), (0, 0.081, 1.635), "head", True),
    ("hair_2", (0, 0.081, 1.635), (0, 0.087, 1.57), "hair_1", True),
    ("hair_3", (0, 0.087, 1.57), (0, 0.089, 1.505), "hair_2", True),
    ("hair_end", (0, 0.089, 1.505), (0, 0.089, 1.47), "hair_3", False),
    ("tail_1", (0, 0.081, 1.71), (0, 0.114, 1.668), "head", True),
    ("tail_2", (0, 0.114, 1.668), (0, 0.125, 1.61), "tail_1", True),
    ("tail_3", (0, 0.125, 1.61), (0, 0.121, 1.55), "tail_2", True),
    ("tail_end", (0, 0.121, 1.55), (0, 0.119, 1.52), "tail_3", False),
    ("hem_F", (0, -0.11, 1.07), (0, -0.118, 0.90), "spine", True),
    ("hem_B", (0, 0.105, 1.07), (0, 0.113, 0.90), "spine", True),
    ("hem_L", (0.148, 0.0, 1.07), (0.158, 0.0, 0.90), "spine", True),
    ("hem_F_end", (0, -0.118, 0.90), (0, -0.12, 0.86), "hem_F", False),
    ("hem_B_end", (0, 0.113, 0.90), (0, 0.115, 0.86), "hem_B", False),
    ("hem_L_end", (0.158, 0.0, 0.90), (0.16, 0.0, 0.86), "hem_L", False),
]
SECONDARY_BONES = {"hair_1", "hair_2", "hair_3", "tail_1", "tail_2", "tail_3", "hem_F", "hem_B", "hem_L", "hem_R"}


def mirror_name(n):
    if n.endswith("_L"):
        return n[:-2] + "_R"
    if n.endswith("_R"):
        return n[:-2] + "_L"
    if "_L_" in n:
        return n.replace("_L_", "_R_")
    return n


def build_armature():
    arm_data = bpy.data.armatures.new("Rig")
    arm = link(bpy.data.objects.new("Rig", arm_data))
    activate(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    specs = []
    for name, h, t, parent, deform in BONES:
        specs.append((name, Vector(h), Vector(t), parent, deform))
        if name.endswith("_L") or "_L_" in name:
            mh, mt = Vector(h), Vector(t)
            mh.x, mt.x = -mh.x, -mt.x
            specs.append((mirror_name(name), mh, mt, mirror_name(parent) if parent else None, deform))
    for name, h, t, parent, deform in specs:
        b = eb.new(name)
        b.head, b.tail = h, t
        b.use_deform = deform
        b.roll = 0.0
    for name, h, t, parent, deform in specs:
        if parent:
            eb[name].parent = eb[parent]
            eb[name].use_connect = (eb[parent].tail - eb[name].head).length < 1e-4
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm


# ---------------------------------------------------------------- cuerpo
def build_body():
    """Cuerpo a partir de un esqueleto de vértices con el modificador Skin + subdivisión."""
    pts, edges = [], []
    names = {}

    def P(name, co, r, parent=None, mirror=True):
        names[name] = len(pts)
        pts.append((Vector(co), r))
        if parent:
            edges.append((names[parent], names[name]))
        if mirror and co[0] != 0:
            mname = mirror_name(name)
            names[mname] = len(pts)
            mco = Vector(co)
            mco.x = -mco.x
            pts.append((mco, r))
            if parent:
                edges.append((names[mirror_name(parent)], names[mname]))

    P("pelvis", (0, 0.0, 0.94), (0.180, 0.125))
    P("abdomen", (0, -0.012, 1.04), (0.168, 0.118), "pelvis")
    P("waist", (0, 0.0, 1.13), (0.160, 0.112), "abdomen")
    P("ribs", (0, 0.0, 1.24), (0.175, 0.122), "waist")
    P("chest", (0, -0.006, 1.34), (0.190, 0.128), "ribs")
    P("upper_chest", (0, 0.006, 1.43), (0.178, 0.112), "chest")
    P("neck_base", (0, 0.014, 1.505), (0.060, 0.057), "upper_chest")
    P("neck_top", (0, 0.018, 1.585), (0.050, 0.049), "neck_base")
    # Brazos
    P("clav_L", (0.10, 0.01, 1.462), (0.065, 0.062), "upper_chest")
    P("shoulder_L", tuple(SHOULDER_J), (0.068, 0.064), "clav_L")
    P("arm_mid_L", tuple(SHOULDER_J + ARM_DIR * 0.13), (0.056, 0.058), "shoulder_L")
    P("elbow_L", tuple(ELBOW), (0.042, 0.044), "arm_mid_L")
    P("forearm_L", tuple(ELBOW + ARM_DIR * 0.07), (0.047, 0.044), "elbow_L")
    P("wrist_L", tuple(WRIST), (0.030, 0.022), "forearm_L")
    P("palm_L", tuple(WRIST + ARM_DIR * 0.07), (0.043, 0.017), "wrist_L")
    P("fingers_L", tuple(WRIST + ARM_DIR * 0.155), (0.037, 0.013), "palm_L")
    P("thumb_L", tuple(WRIST + ARM_DIR * 0.035 + Vector((0, -0.024, 0))), (0.013, 0.013), "wrist_L")
    P("thumb_tip_L", tuple(WRIST + ARM_DIR * 0.075 + Vector((0, -0.046, 0))), (0.010, 0.010), "thumb_L")
    # Piernas
    P("hip_L", tuple(HIP_J + Vector((0, 0, -0.01))), (0.098, 0.100), "pelvis")
    P("thigh_up_L", (0.098, -0.005, 0.80), (0.094, 0.100), "hip_L")
    P("thigh_mid_L", (0.097, -0.010, 0.68), (0.082, 0.088), "thigh_up_L")
    P("knee_L", tuple(KNEE), (0.058, 0.062), "thigh_mid_L")
    P("calf_L", (0.095, 0.010, 0.37), (0.062, 0.068), "knee_L")
    P("shin_low_L", (0.095, 0.016, 0.22), (0.045, 0.047), "calf_L")
    P("ankle_L", tuple(ANKLE), (0.037, 0.041), "shin_low_L")
    P("foot_mid_L", (0.095, -0.055, 0.045), (0.042, 0.030), "ankle_L")
    P("toe_L", tuple(TOE + Vector((0, 0.01, 0.0))), (0.036, 0.020), "foot_mid_L")
    P("heel_L", (0.095, 0.05, 0.04), (0.030, 0.030), "ankle_L")

    me = bpy.data.meshes.new("Body")
    me.from_pydata([tuple(p[0]) for p in pts], edges, [])
    obj = link(bpy.data.objects.new("Body", me))
    skin = obj.modifiers.new("skin", "SKIN")
    skin.use_smooth_shade = True
    skin.branch_smoothing = 0.3
    for i, (co, r) in enumerate(pts):
        sv = me.skin_vertices[0].data[i]
        sv.radius = r
        sv.use_root = (i == names["pelvis"])
    sub = obj.modifiers.new("sub", "SUBSURF")
    sub.levels = 2
    apply_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


# ---------------------------------------------------------------- cabeza
# Malla base: la cabeza realista «GEO-head_animation_realistic» del paquete Human Base Meshes de
# Blender Studio (CC0 1.0, dominio público), extraída con tools/blender/extract_head.py. Aquí se
# encaja en el esqueleto (ojos a la altura EYE_Z, cuello sobre el del cuerpo) y se le añaden los
# rasgos variables como shape keys.
HEAD_DATA = os.path.join(HERE, "data", "cabeza_base.json")
HEAD_SHIFT_Y = 0.028         # desplazamiento hacia atrás: el cuello de la malla cae sobre el del cuerpo
HEAD_CY = -0.0225            # centro del cráneo (y), para medir el azimut del pelo y la barba
HEAD_TOP = 1.811
EYE_Z = 1.697
EYE_X = 0.0323
EYE_Y = -0.0978
NECK_CUT = 1.49              # por debajo se borra: lo tapa la camiseta
NECK_FIT = (1.575, 1.53)     # entre estas alturas el cuello pasa a apoyarse sobre el del cuerpo
BODY_NECK_TOP = 1.505        # la piel del cuerpo termina aquí, ya dentro del cuello de la cabeza
EAR_ROOT = Vector((0.072, -0.012, 1.668))
MOUTH_Z = 1.6245             # línea de los labios
MOUTH_X = 0.026              # comisuras

FACE_KEYS = ["nariz_grande", "nariz_chata", "nariz_fina", "mandibula_ancha", "menton_marcado", "pomulos_altos",
             "cejas_prominentes", "cara_alargada", "cara_redonda", "labios_gruesos", "orejas_grandes"]


def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return 0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)


def load_head_base():
    """Vértices y caras de la cabeza base ya encajada, centros y radio de los globos oculares."""
    with open(HEAD_DATA) as fh:
        d = json.load(fh)
    v = d["verts"]
    off = Vector((0.0, HEAD_SHIFT_Y, EYE_Z - d["ojos"]["L"][2]))
    verts = [Vector((v[i], v[i + 1], v[i + 2])) + off for i in range(0, len(v), 3)]
    eyes = [Vector(d["ojos"][s]) + off for s in ("L", "R")]
    return verts, d["faces"], eyes, d["radio_ojo"]


def fit_neck(verts, body):
    """Hacia abajo, el cuello de la cabeza pasa a apoyarse sobre el del cuerpo (2 mm por fuera)."""
    for i, co in enumerate(verts):
        w = smoothstep(NECK_FIT[0], NECK_FIT[1], co.z)
        if w <= 0.0:
            continue
        ok, loc, nrm, _idx = body.closest_point_on_mesh(co)
        if ok:
            verts[i] = co.lerp(loc + nrm * 0.002, w)


def ear_weight(co):
    """1 en el pabellón de la oreja, 0 en el cráneo y en la cara."""
    out = smoothstep(EAR_ROOT.x - 0.002, EAR_ROOT.x + 0.006, abs(co[0]))
    dy = abs(co[1] - EAR_ROOT.y) - 0.018
    dz = abs(co[2] - EAR_ROOT.z) - 0.038
    return out * smoothstep(0.008, 0.0, dy) * smoothstep(0.008, 0.0, dz)


def lip_mask(co):
    """1 en el rojo de los labios, con el borde suavizado (arco de Cupido arriba)."""
    if co[1] > -0.098:
        return 0.0
    x = abs(co[0])
    u = x / MOUTH_X
    dz = co[2] - MOUTH_Z
    if dz >= 0.0:
        h = 0.0098 - 0.0014 * math.exp(-(x / 0.0045) ** 2) + 0.0006 * math.exp(-((x - 0.007) / 0.004) ** 2)
    else:
        h = 0.0100
    h *= 1.0 - 0.62 * min(u, 1.0) ** 2
    r = math.sqrt(u ** 4 + (dz / max(h, 0.0015)) ** 2)
    return smoothstep(1.0, 0.78, r)


def face_offset(co, n, key):
    """Desplazamiento de un vértice de la cabeza base para el rasgo 'key' a valor 1."""
    x = abs(co.x)
    s = 1.0 if co.x >= 0.0 else -1.0
    q = (x, co.y, co.z)
    d = Vector()
    nose = gaussian(q, (0.0, -0.13, 1.668), (0.017, 0.04, 0.022)) * smoothstep(-0.110, -0.122, co.y)
    if key == "nariz_grande":
        d = (co - Vector((0.0, -0.108, 1.670))) * (0.30 * nose)
    elif key == "nariz_chata":
        d.y += 0.0075 * gaussian(q, (0.0, -0.137, 1.658), (0.011, 0.04, 0.012)) * nose
        d.y += 0.0030 * gaussian(q, (0.0, -0.120, 1.686), (0.007, 0.04, 0.012))
        d.x += s * 0.0045 * gaussian(q, (0.017, -0.124, 1.651), (0.007, 0.04, 0.008))
    elif key == "nariz_fina":
        d.x -= co.x * 0.25 * nose
        d.y -= 0.0025 * gaussian(q, (0.0, -0.121, 1.684), (0.006, 0.04, 0.014))
    elif key == "mandibula_ancha":
        jaw = smoothstep(0.012, 0.05, x) * gaussian(q, (0.055, -0.04, 1.598), (0.04, 0.06, 0.022)) * smoothstep(0.02, -0.01, co.y)
        d.x += s * 0.010 * jaw
    elif key == "menton_marcado":
        chin = gaussian(q, (0.0, -0.112, 1.592), (0.019, 0.04, 0.013))
        d += Vector((0.0, -0.0065, -0.0035)) * chin
        d.x += s * 0.003 * gaussian(q, (0.017, -0.108, 1.590), (0.008, 0.04, 0.012))
    elif key == "pomulos_altos":
        g = gaussian(q, (0.054, -0.088, 1.676), (0.013, 0.04, 0.010))
        d += n * 0.0045 * g + Vector((0.0, 0.0, 0.0015 * g))
        d -= n * 0.0020 * gaussian(q, (0.050, -0.085, 1.645), (0.013, 0.04, 0.013))
    elif key == "cejas_prominentes":
        d += n * 0.0045 * gaussian(q, (0.030, -0.115, 1.713), (0.022, 0.04, 0.0065))
    elif key == "cara_alargada":
        t = smoothstep(1.665, 1.60, co.z) * smoothstep(NECK_FIT[1], NECK_FIT[0], co.z) * smoothstep(0.01, -0.04, co.y)
        d += Vector((0.0, -0.003 * smoothstep(-0.06, -0.10, co.y), -0.012)) * t
    elif key == "cara_redonda":
        d += n * 0.0055 * gaussian(q, (0.048, -0.085, 1.640), (0.020, 0.04, 0.020))
        d.x += s * 0.0035 * gaussian(q, (0.060, -0.050, 1.630), (0.015, 0.05, 0.030))
    elif key == "labios_gruesos":
        lip = lip_mask(co)
        d += n * 0.0022 * lip
        d.z += (co.z - MOUTH_Z) * 0.22 * lip
    elif key == "orejas_grandes":
        root = Vector((s * EAR_ROOT.x, EAR_ROOT.y, EAR_ROOT.z))
        d = (co - root) * (0.30 * ear_weight(co))
    return d


HEAD_SECTIONS = []   # (z, semiancho, profundidad delantera, trasera, centro y) medidos sobre la cabeza


def measure_head_sections(head, ears):
    HEAD_SECTIONS.clear()
    cos = [v.co for v in head.data.vertices if v.index not in ears]
    z = 1.60
    while z <= HEAD_TOP:
        band = [c for c in cos if abs(c.z - z) < 0.004]
        side = [c for c in band if abs(c.x) > 0.02] or band
        if band:
            front = min(c.y for c in side)
            back = max(c.y for c in band)
            yc = (front + back) / 2
            HEAD_SECTIONS.append((z, max(abs(c.x) for c in band), yc - front, back - yc, yc))
        z += 0.005


def head_section(z):
    """Semiancho, profundidad delantera y trasera y centro y de la cabeza a la altura z."""
    rows = HEAD_SECTIONS
    if z <= rows[0][0]:
        return rows[0][1:]
    for a, b in zip(rows, rows[1:]):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(lerp(a[i], b[i], t) for i in range(1, 5))
    return rows[-1][1:]


def build_head(skin_mat, body):
    verts, faces, eyes, eye_radius = load_head_base()
    fit_neck(verts, body)
    obj = mesh_object("Head", verts, faces, skin_mat)
    # Fuera lo que queda dentro de la camiseta: bajo NECK_CUT o, más arriba, fuera del escote.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    doomed = []
    for f in bm.faces:
        c = f.calc_center_median()
        if max(v.co.z for v in f.verts) < NECK_CUT or (c.z < NECK_FIT[1] and neck_ratio(c) > 1.02):
            doomed.append(f)
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    me = obj.data
    for p in me.polygons:
        p.use_smooth = True
    me.update()
    base = [v.co.copy() for v in me.vertices]
    normals = [v.normal.copy() for v in me.vertices]
    obj.shape_key_add(name="Basis")
    for key in FACE_KEYS:
        sk = obj.shape_key_add(name=key, from_mix=False)
        for i, (co, n) in enumerate(zip(base, normals)):
            sk.data[i].co = co + face_offset(co, n, key)
    ears = {i for i, co in enumerate(base) if ear_weight(co) > 0.5}
    obj["eyes"] = [list(e) for e in eyes]
    obj["eye_radius"] = eye_radius
    measure_head_sections(obj, ears)
    return obj, ears


def build_eyes(head, eye_mat):
    """Globos oculares con la máscara de iris y pupila en el color de vértice (R = iris, G = pupila)."""
    objs = []
    radius = head["eye_radius"]
    for c in head["eyes"]:
        center = Vector(c)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=24, radius=radius)
        # Gira la esfera para que un polo mire hacia delante (-Y)
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
        bmesh.ops.translate(bm, verts=bm.verts, vec=center)
        me = bpy.data.meshes.new("Eye")
        bm.to_mesh(me)
        bm.free()
        obj = link(bpy.data.objects.new("Eye", me))
        obj.data.materials.append(eye_mat)
        for p in me.polygons:
            p.use_smooth = True

        def eye_mask(co, c=center):
            d = (co - c).normalized()
            ang = math.degrees(math.acos(max(-1.0, min(1.0, -d.y))))
            iris = 1.0 - smoothstep(27.0, 30.0, ang)
            pupil = 1.0 - smoothstep(10.0, 12.5, ang)
            return (iris, pupil, 0.0, 1.0)

        set_color_attribute(obj, "Col", eye_mask)
        objs.append(obj)
    activate(objs[0])
    objs[1].select_set(True)
    bpy.ops.object.join()
    objs[0].name = "Ojos"
    return objs[0]


def head_tint(co):
    """Matiz de la piel de la cara (multiplica el color de piel en Godot)."""
    x = abs(co.x)
    q = (x, co.y, co.z)
    r = g = b = 1.0
    lips = lip_mask(co)
    r, g, b = lerp(r, 0.86, lips), lerp(g, 0.60, lips), lerp(b, 0.58, lips)
    # Interior de la boca y de las fosas nasales, más oscuro
    mouth = smoothstep(-0.113, -0.100, co.y) * smoothstep(-0.060, -0.075, co.y) * smoothstep(MOUTH_X + 0.003, MOUTH_X - 0.004, x) \
        * smoothstep(0.012, 0.004, abs(co.z - MOUTH_Z))
    r, g, b = lerp(r, 0.30, mouth), lerp(g, 0.12, mouth), lerp(b, 0.12, mouth)
    nostril = gaussian(q, (0.010, -0.122, 1.649), (0.0055, 0.006, 0.0045))
    r, g, b = r * (1.0 - 0.55 * nostril), g * (1.0 - 0.62 * nostril), b * (1.0 - 0.62 * nostril)
    blush = gaussian(q, (0.048, -0.09, 1.655), (0.018, 0.05, 0.016)) * smoothstep(-0.06, -0.09, co.y)
    g, b = g - 0.06 * blush, b - 0.05 * blush
    socket = gaussian(q, (EYE_X, EYE_Y - 0.012, EYE_Z + 0.002), (0.019, 0.05, 0.012)) * smoothstep(-0.07, -0.10, co.y)
    r, g, b = r - 0.08 * socket, g - 0.10 * socket, b - 0.08 * socket
    return (max(r, 0.0), max(g, 0.0), max(b, 0.0), 1.0)


# ---------------------------------------------------------------- capas sobre el cuerpo
def kd_from(obj, filter_fn=None):
    verts = [v for v in obj.data.vertices if filter_fn is None or filter_fn(v.co)]
    kd = kdtree.KDTree(len(verts))
    for v in verts:
        kd.insert(v.co, v.index)
    kd.balance()
    return kd


def transfer_weights(src, dst, kd, k=4, only=None):
    """Copia los pesos de src a dst (media ponderada de los k vértices más cercanos)."""
    names = {g.index: g.name for g in src.vertex_groups}
    for n in names.values():
        if n not in dst.vertex_groups:
            dst.vertex_groups.new(name=n)
    src_v = src.data.vertices
    for v in dst.data.vertices:
        if only is not None and not only(v):
            continue
        acc, total = {}, 0.0
        for co, idx, dist in kd.find_n(v.co, k):
            w = 1.0 / max(dist, 1e-4) ** 2
            total += w
            for g in src_v[idx].groups:
                acc[g.group] = acc.get(g.group, 0.0) + g.weight * w
        for gi, val in acc.items():
            if val / total > 0.01:
                dst.vertex_groups[names[gi]].add([v.index], val / total, "REPLACE")


def follow_shape_keys(dst, src, kd, k=4, min_disp=0.0002):
    """Crea en dst las shape keys de src que lo afectan: cada vértice se mueve como sus vecinos en src."""
    if not src.data.shape_keys:
        return
    keys = src.data.shape_keys.key_blocks
    basis = keys[0]
    near = [kd.find_n(v.co, k) for v in dst.data.vertices]
    for kb in keys[1:]:
        offsets, biggest = [], 0.0
        for found in near:
            d, total = Vector(), 0.0
            for co, idx, dist in found:
                w = 1.0 / max(dist, 1e-4) ** 2
                d += (kb.data[idx].co - basis.data[idx].co) * w
                total += w
            d /= total
            offsets.append(d)
            biggest = max(biggest, d.length)
        if biggest < min_disp:
            continue
        if not dst.data.shape_keys:
            dst.shape_key_add(name="Basis")
        sk = dst.shape_key_add(name=kb.name, from_mix=False)
        for v, d in zip(dst.data.vertices, offsets):
            sk.data[v.index].co = v.co + d


def follow_eyes(eyes, head):
    """Los ojos se mueven en bloque con las shape keys que desplazan las cuencas."""
    keys = head.data.shape_keys.key_blocks
    basis = keys[0]
    me = eyes.data
    sides = {}
    for side in (1, -1):
        idx = [v.index for v in me.vertices if v.co.x * side > 0]
        center = sum((me.vertices[i].co for i in idx), Vector()) / len(idx)
        lids = [v.index for v in head.data.vertices if (v.co - center).length < 0.017 and v.co.y < center.y]
        sides[side] = (idx, lids)
    for kb in keys[1:]:
        moves = {}
        for side, (idx, lids) in sides.items():
            d = sum((kb.data[i].co - basis.data[i].co for i in lids), Vector()) / max(len(lids), 1)
            moves[side] = d
        if max(d.length for d in moves.values()) < 0.0002:
            continue
        if not me.shape_keys:
            eyes.shape_key_add(name="Basis")
        sk = eyes.shape_key_add(name=kb.name, from_mix=False)
        for side, (idx, lids) in sides.items():
            for i in idx:
                sk.data[i].co = me.vertices[i].co + moves[side]


def shell_from(src, name, face_fn, offset_fn, material, rim_depth=0.0015, exclude=None, rim=True):
    """Nueva malla con las caras de src que cumplen face_fn(centro), desplazadas por su normal.
    Añade un borde que vuelve hacia la superficie para que no se vea el hueco."""
    me = src.data
    me.update()
    faces = [p for p in me.polygons if face_fn(p.center) and not (exclude and any(exclude(vi) for vi in p.vertices))]
    vmap, verts = {}, []
    for f in faces:
        for vi in f.vertices:
            if vi not in vmap:
                v = me.vertices[vi]
                vmap[vi] = len(verts)
                verts.append(v.co + v.normal * offset_fn(v.co, v.normal))
    new_faces = [tuple(vmap[vi] for vi in f.vertices) for f in faces]
    edge_count = {}
    for f in faces:
        n = len(f.vertices)
        for i in range(n):
            a, b = f.vertices[i], f.vertices[(i + 1) % n]
            key = (min(a, b), max(a, b))
            edge_count[key] = edge_count.get(key, 0) + 1
    inner = {}
    for f in (faces if rim else []):
        n = len(f.vertices)
        for i in range(n):
            a, b = f.vertices[i], f.vertices[(i + 1) % n]
            if edge_count[(min(a, b), max(a, b))] != 1:
                continue
            for vi in (a, b):
                if vi not in inner:
                    v = me.vertices[vi]
                    inner[vi] = len(verts)
                    verts.append(v.co - v.normal * rim_depth)
            new_faces.append((vmap[b], vmap[a], inner[a], inner[b]))
    obj = mesh_object(name, verts, new_faces, material)
    obj["rim_start"] = len(vmap)
    return obj


# ---------------------------------------------------------------- pelo, cejas y vello facial
def azimuth(co):
    """Ángulo alrededor de la cabeza en grados: 0 delante, 180 detrás."""
    return abs(math.degrees(math.atan2(co[0], -(co[1] - HEAD_CY))))


def interp_table(table, x):
    if x <= table[0][0]:
        return table[0][1]
    for (x0, y0), (x1, y1) in zip(table, table[1:]):
        if x <= x1:
            return lerp(y0, y1, (x - x0) / (x1 - x0))
    return table[-1][1]


HAIRLINE = [(0, 1.771), (20, 1.769), (40, 1.761), (55, 1.750), (66, 1.736), (76, 1.715), (82, 1.690), (86, 1.684),
            (90, 1.706), (100, 1.713), (110, 1.708), (122, 1.682), (138, 1.648), (160, 1.622), (180, 1.614)]
BEARD_LINE = [(0, 1.70), (40, 1.70), (55, 1.664), (68, 1.672), (80, 1.688), (92, 1.700), (104, 1.704), (120, 1.70)]
BEARD_NECK = [(0, 1.566), (35, 1.570), (60, 1.584), (80, 1.606), (95, 1.632), (110, 1.66)]


def hair_field(co, drop=0.0):
    """Metros por encima de la línea del pelo (negativo = piel)."""
    return co[2] - (interp_table(HAIRLINE, azimuth(co)) - drop)


def top_factor(co):
    return smoothstep(1.70, 1.80, co[2])


def n3(co, scale, seed=0.0):
    return noise.noise(Vector((co[0] * scale + seed, co[1] * scale + seed * 1.3, co[2] * scale)))


HAIR_STYLES = {
    # nombre: (grosor sobre el cuero cabelludo, bajada de la línea del pelo)
    "rapado": (lambda co, n: 0.0022 + 0.0005 * n3(co, 300), 0.0),
    "corto": (lambda co, n: 0.0050 + 0.0080 * top_factor(co) + 0.0020 * n3(co, 70, 3.1), 0.002),
    "peinado": (lambda co, n: 0.0070 + 0.0070 * top_factor(co) + 0.0014 * math.sin(co[0] * 420.0) * smoothstep(1.72, 1.77, co[2])
                + 0.0065 * smoothstep(-0.05, -0.09, co[1]) * smoothstep(1.745, 1.775, co[2]), 0.0),
    "rizado": (lambda co, n: 0.015 + 0.012 * top_factor(co) + 0.0065 * abs(n3(co, 95, 7.7)) + 0.003 * n3(co, 40, 1.2), 0.004),
    "cresta": (lambda co, n: 0.0018 + 0.034 * math.exp(-(co[0] / 0.013) ** 2) * smoothstep(1.70, 1.765, co[2]) * smoothstep(0.11, 0.05, co[1]), 0.0),
    "melena": (lambda co, n: 0.009 + 0.006 * top_factor(co) + 0.0015 * n3(co, 60, 2.2), 0.003),
    "coleta": (lambda co, n: 0.0050 + 0.0030 * top_factor(co), 0.0),
}
FACIAL_HAIR = {
    "barba": 0.0042,
    "barba_corta": 0.0012,
    "perilla": 0.0036,
    "bigote": 0.0032,
}


def ellipse_field(co, cx, cz, rx, rz):
    """Distancia aproximada en metros al borde de la elipse (x, z): positiva dentro. Es métrica
    en todas direcciones (primer orden), así el degradado del borde mide lo mismo a lo largo
    que a lo ancho aunque la elipse sea muy alargada, como la del bigote."""
    dx = (abs(co[0]) - cx) / rx
    dz = (co[2] - cz) / rz
    f = math.sqrt(dx * dx + dz * dz)
    g = math.sqrt((dx / rx) ** 2 + (dz / rz) ** 2)
    inner = min(rx, rz)
    if g < 1e-9:
        return inner
    return min((1.0 - f) * f / g, inner)


def moustache_field(co):
    """Bigote: franja entre el labio superior y la nariz que se estrecha y cae hacia las comisuras."""
    if co[1] >= -0.07:
        return -1.0
    u = min(abs(co[0]) / 0.031, 1.0)
    top = 1.6462 - 0.0075 * u * u
    bottom = 1.6334 - 0.0035 * u * u
    return min(top - co[2], co[2] - bottom, 0.031 - abs(co[0]))


def beard_field(co, style):
    """Metros dentro de la zona de vello facial (negativo = fuera)."""
    front = 0.03 - co[1]
    mouth = -ellipse_field(co, 0.0, 1.6225, 0.0255, 0.0160) if co[1] < -0.06 else 1.0
    moustache = moustache_field(co)
    if style in ("barba", "barba_corta"):
        az = azimuth(co)
        full = min(interp_table(BEARD_LINE, az) - co[2], co[2] - interp_table(BEARD_NECK, az), front, mouth)
        # mejillas: la barba no sube por encima de la línea que va de la comisura a la patilla
        cheek = (1.637 + 0.75 * max(abs(co[0]) - 0.03, 0.0)) - co[2] if co[1] < 0.0 else 1.0
        full = min(full, cheek)
        return max(full, moustache)
    if style == "perilla":
        chin = ellipse_field(co, 0.0, 1.5935, 0.0235, 0.0215) if co[1] < -0.05 else -1.0
        return max(min(chin, mouth), moustache)
    if style == "bigote":
        return moustache
    return -1.0


def fine_copy(head):
    """Copia de la cabeza con cada cara partida en cuatro (sin suavizar): de ella salen el pelo y las
    barbas, así el borde que se funde con la piel tiene vértices de sobra aunque la cabeza sea ligera."""
    obj = link(bpy.data.objects.new("CabezaFina", head.data.copy()))
    obj.shape_key_clear()
    md = obj.modifiers.new("sub", "SUBSURF")
    md.subdivision_type = "SIMPLE"
    md.levels = 1
    apply_modifiers(obj)
    return obj


def build_hair_styles(head, m_hair):
    src = fine_copy(head)
    near_ear = [ear_weight(v.co) > 0.2 for v in src.data.vertices]
    exclude = lambda vi: near_ear[vi]
    kd = kd_from(src)
    objs = []
    for style, (fn, drop) in HAIR_STYLES.items():
        def thick(co, nrm, f=fn, d=drop):
            return f(co, nrm) * (0.35 + 0.65 * smoothstep(-0.002, 0.012, hair_field(co, d)))

        obj = shell_from(src, "Pelo_" + style, lambda c, d=drop: hair_field(c, d) > -0.011, thick, m_hair, exclude=exclude)
        rim = obj["rim_start"]
        me = obj.data
        # Alfa (canal R): se desvanece justo en la línea del pelo, calculada sobre la cabeza sin desplazar
        alpha = []
        for v in me.vertices:
            _co, idx, _d = kd.find(v.co)
            alpha.append(0.0 if v.index >= rim else min(max(0.5 + hair_field(src.data.vertices[idx].co, drop) / 0.016, 0.0), 1.0))
        set_color_attribute(obj, "Col", lambda co: (1.0, 1.0, 1.0, 1.0))
        attr = me.color_attributes["Col"]
        for poly in me.polygons:
            for li in poly.loop_indices:
                attr.data[li].color = (alpha[me.loops[li].vertex_index], 1.0, 1.0, 1.0)
        if style == "melena":
            add_hair_curtain(obj)
        elif style == "coleta":
            add_ponytail(obj)
        objs.append(obj)
    for style, depth in FACIAL_HAIR.items():
        obj = shell_from(src, "Barba_" + style, lambda c, s=style: beard_field(c, s) > -0.0065,
                         lambda co, nrm, t=depth, s=style: t * (0.75 + 0.25 * n3(co, 120)) * (0.3 + 0.7 * smoothstep(-0.001, 0.006, beard_field(co, s))),
                         m_hair, rim_depth=0.001, exclude=exclude)
        rim = obj["rim_start"]
        me = obj.data
        alpha = []
        for v in me.vertices:
            _co, idx, _d = kd.find(v.co)
            alpha.append(0.0 if v.index >= rim else min(max(0.5 + beard_field(src.data.vertices[idx].co, style) / 0.010, 0.0), 1.0))
        set_color_attribute(obj, "Col", lambda co: (1.0, 1.0, 1.0, 1.0))
        attr = me.color_attributes["Col"]
        for poly in me.polygons:
            for li in poly.loop_indices:
                attr.data[li].color = (alpha[me.loops[li].vertex_index], 1.0, 1.0, 1.0)
        objs.append(obj)
    bpy.data.objects.remove(src, do_unlink=True)
    return objs


def append_geometry(obj, verts, faces, colors=None):
    """Añade vértices y caras a una malla que ya tiene atributo de color; devuelve el índice inicial.
    colors: color por vértice nuevo (por defecto blanco opaco)."""
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    col = bm.loops.layers.color.get("Col")
    start = len(bm.verts)
    new = [bm.verts.new(v) for v in verts]
    index = {v: i for i, v in enumerate(new)}
    for f in faces:
        face = bm.faces.new([new[i] for i in f])
        face.smooth = True
        if col is not None:
            for loop in face.loops:
                loop[col] = colors[index[loop.vert]] if colors else (1.0, 1.0, 1.0, 1.0)
    bm.to_mesh(me)
    bm.free()
    return start


def add_hair_curtain(obj):
    """Melena: lámina que cae desde el cráneo hasta la base del cuello, abierta por delante."""
    rows = 8
    ring = list(range(72, 289, 6))  # de la sien izquierda, por la nuca, a la sien derecha
    verts, faces, colors = [], [], []
    for a in ring:
        th = math.radians(a)
        side_ang = a if a <= 180 else 360 - a  # 0 delante, 180 detrás
        for r in range(rows + 1):
            t = r / rows
            z_top = 1.738
            z_end = lerp(1.598, 1.552, smoothstep(85, 165, side_ang))
            z = lerp(z_top, z_end, t)
            w, df, db, yc = head_section(max(z, 1.69) if t < 0.3 else 1.69)
            back = math.cos(th) < 0
            grow = smoothstep(0.0, 0.35, t)
            rad_x = w + 0.004 + 0.008 * grow + 0.008 * t
            rad_y = (db + 0.004 + 0.010 * grow + 0.008 * t) if back else (df + 0.006)
            wav = 0.0018 * math.sin(a * 0.35 + r * 1.3) * t
            verts.append(Vector(((rad_x + wav) * math.sin(th), -(rad_y + wav) * math.cos(th) + yc, z)))
            colors.append((smoothstep(1.0, 0.72, t) * smoothstep(0.0, 0.05, t + 0.05), 1.0, 1.0, 1.0))
    for i in range(len(ring) - 1):
        for r in range(rows):
            a = i * (rows + 1) + r
            b = (i + 1) * (rows + 1) + r
            faces.append((a, b, b + 1, a + 1))
    start = append_geometry(obj, verts, faces, colors)
    obj["chain_start"] = start


def add_ponytail(obj):
    path = [Vector((0, 0.069, 1.716)), Vector((0, 0.097, 1.700)), Vector((0, 0.117, 1.665)),
            Vector((0, 0.125, 1.620)), Vector((0, 0.122, 1.575)), Vector((0, 0.116, 1.535))]
    radii = [0.014, 0.018, 0.017, 0.014, 0.010, 0.005]
    seg = 10
    verts, faces = [], []
    for i, (p, r) in enumerate(zip(path, radii)):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = Vector((1, 0, 0))
        up = d.cross(side).normalized()
        for k in range(seg):
            a = 2 * math.pi * k / seg
            verts.append(p + (side * math.cos(a) + up * math.sin(a)) * r)
    for i in range(len(path) - 1):
        for k in range(seg):
            a, b = i * seg + k, i * seg + (k + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    colors = [(smoothstep(len(path) - 1.0, len(path) - 2.2, i // seg), 1.0, 1.0, 1.0) for i in range(len(verts))]
    start = append_geometry(obj, verts, faces, colors)
    obj["chain_start"] = start


def build_brows(head, m_hair):
    """Cejas: tiras proyectadas sobre el arco superciliar."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    verts, faces = [], []
    steps = 9
    fades = []
    for side in (1, -1):
        base = len(verts)
        for i in range(steps + 1):
            t = i / steps
            x = lerp(0.011, 0.052, t)
            zc = 1.7165 + 0.0045 * (1.0 - ((t - 0.42) / 0.58) ** 2) - 0.004 * smoothstep(0.7, 1.0, t)
            half = lerp(0.0036, 0.0016, t)
            for dz in (-half, half):
                hit, loc, nrm, idx = head.ray_cast(Vector((x * side, -0.3, zc + dz)), Vector((0, 1, 0)), depsgraph=depsgraph)
                verts.append(loc + nrm * 0.0014 if hit else Vector((x * side, -0.098, zc + dz)))
                fades.append(smoothstep(0.0, 0.25, t) * smoothstep(1.0, 0.8, t) * 0.6 + 0.4)
        for i in range(steps):
            a = base + i * 2
            f = (a, a + 2, a + 3, a + 1)
            faces.append(f if side > 0 else (f[0], f[3], f[2], f[1]))
    obj = mesh_object("Cejas", verts, faces, m_hair)
    me = obj.data
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            attr.data[li].color = (fades[vi], 1.0, 1.0, 1.0)
    return obj


# ---------------------------------------------------------------- equipación
SLEEVE_LEN = 0.165   # largo de la manga desde el hombro, a lo largo del brazo
HEM_Z = 0.86
SHORTS_TOP = 1.005
SHORTS_LEG_Z = 0.615     # pantalón largo, a un palmo de la rodilla
SOCK_TOP = 0.455
NECK_RX, NECK_RY, NECK_TILT = 0.068, 0.072, 0.15


def arm_param(co):
    """Distancia a lo largo del brazo desde el hombro y distancia al eje del brazo."""
    side = 1.0 if co[0] >= 0 else -1.0
    j = Vector((SHOULDER_J.x * side, SHOULDER_J.y, SHOULDER_J.z))
    d = Vector((ARM_DIR.x * side, ARM_DIR.y, ARM_DIR.z))
    rel = Vector(co) - j
    t = rel.dot(d)
    radial = (rel - d * t).length
    return t, radial


def neck_ratio(co):
    """Distancia elíptica al eje (inclinado) del cuello; 1 = borde del escote."""
    yc = NECK_TILT * (co[2] - 1.50)
    return math.sqrt((co[0] / NECK_RX) ** 2 + ((co[1] - yc) / NECK_RY) ** 2)


def skin_mesh(name, points, edges, root, levels=2):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p[0]) for p in points], edges, [])
    obj = link(bpy.data.objects.new(name, me))
    skin = obj.modifiers.new("skin", "SKIN")
    skin.use_smooth_shade = True
    skin.branch_smoothing = 0.3
    for i, (co, r) in enumerate(points):
        sv = me.skin_vertices[0].data[i]
        sv.radius = r
        sv.use_root = (i == root)
    sub = obj.modifiers.new("sub", "SUBSURF")
    sub.levels = levels
    apply_modifiers(obj)
    return obj


def cut(obj, co, no, region=None):
    """Corta la malla con un plano y borra lo que queda del lado de la normal (solo dentro de 'region')."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    if region is None:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    else:
        vs = {v for v in bm.verts if region(v.co)}
        geom = list(vs) + [e for e in bm.edges if e.verts[0] in vs and e.verts[1] in vs] + \
            [f for f in bm.faces if all(v in vs for v in f.verts)]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_outer=True)
    bm.to_mesh(obj.data)
    bm.free()


def neck_cutter():
    verts, faces = [], []
    seg = 48
    for z in (1.40, 1.80):
        yc = NECK_TILT * (z - 1.50)
        for k in range(seg):
            a = 2 * math.pi * k / seg
            verts.append(Vector((NECK_RX * math.cos(a), yc + NECK_RY * math.sin(a), z)))
    for k in range(seg):
        a, b = k, (k + 1) % seg
        faces.append((a, b, b + seg, a + seg))
    faces.append(tuple(reversed(range(seg))))
    faces.append(tuple(range(seg, 2 * seg)))
    return mesh_object("CorteCuello", verts, faces)


def boolean_cut(obj, cutter):
    md = obj.modifiers.new("bool", "BOOLEAN")
    md.operation = "DIFFERENCE"
    md.object = cutter
    md.solver = "EXACT"
    apply_modifiers(obj)
    bpy.data.objects.remove(cutter, do_unlink=True)


def delete_faces(obj, pred):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    doomed = [f for f in bm.faces if pred(f)]
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    return len(doomed)


def shrink_outside(obj, target, offset, group=None):
    md = obj.modifiers.new("wrap", "SHRINKWRAP")
    md.target = target
    md.wrap_method = "NEAREST_SURFACEPOINT"
    md.wrap_mode = "OUTSIDE"
    md.offset = offset
    if group:
        md.vertex_group = group
    apply_modifiers(obj)


def boundary_kds(obj, classify):
    """KD-trees de los vértices de borde agrupados por tipo (classify(co) -> nombre)."""
    me = obj.data
    count = {}
    for p in me.polygons:
        n = len(p.vertices)
        for i in range(n):
            a, b = p.vertices[i], p.vertices[(i + 1) % n]
            key = (min(a, b), max(a, b))
            count[key] = count.get(key, 0) + 1
    groups = {}
    for (a, b), c in count.items():
        if c == 1:
            for i in (a, b):
                co = me.vertices[i].co
                groups.setdefault(classify(co), set()).add(i)
    kds = {}
    for name, ids in groups.items():
        kd = kdtree.KDTree(len(ids))
        for i in ids:
            kd.insert(me.vertices[i].co, i)
        kd.balance()
        kds[name] = kd
    return kds


def dist_to(kds, name, co):
    kd = kds.get(name)
    if kd is None:
        return 1.0
    return kd.find(co)[2]


def add_rim(obj, depth=0.004):
    """Da grosor a los bordes abiertos de una prenda: una tira que se dobla hacia dentro."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    boundary = [e for e in bm.edges if e.is_boundary]
    inner = {}
    for e in boundary:
        for v in e.verts:
            if v not in inner:
                inner[v] = bm.verts.new(v.co - v.normal * depth)
    for e in boundary:
        f = e.link_faces[0]
        a, b = e.verts
        for loop in f.loops:
            if loop.vert == a and loop.link_loop_next.vert == b:
                break
        else:
            a, b = b, a
        nf = bm.faces.new((b, a, inner[a], inner[b]))
        nf.smooth = True
    bm.to_mesh(obj.data)
    bm.free()


def fold(obj, fn):
    """Pliegues: desplaza cada vértice por su normal fn(co) metros. Devuelve el desplazamiento por vértice."""
    me = obj.data
    me.update()
    normals = [v.normal.copy() for v in me.vertices]
    amount = []
    for v, n in zip(me.vertices, normals):
        f = fn(v.co)
        amount.append(f)
        v.co += n * f
    for p in me.polygons:
        p.use_smooth = True
    return amount


def cylindrical_uv(obj, z0, z1):
    """UV0: u alrededor del torso (0 = costado izquierdo, 0,25 = pecho, 0,75 = espalda), v = altura.
    UV1: posición en reposo (x, z) para dibujos que dependen del lado o de diagonales."""
    me = obj.data
    uv0 = me.uv_layers.new(name="UVMap")
    uv1 = me.uv_layers.new(name="Rest")
    for poly in me.polygons:
        us = []
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            us.append((math.atan2(-co.y, co.x) / (2 * math.pi)) % 1.0)
        if max(us) - min(us) > 0.5:
            us = [u + 1.0 if u < 0.5 else u for u in us]
        for li, u in zip(poly.loop_indices, us):
            co = me.vertices[me.loops[li].vertex_index].co
            uv0.data[li].uv = (u, (co.z - z0) / (z1 - z0))
            uv1.data[li].uv = (co.x + 0.5, co.z - 0.8)
    me.uv_layers.active = uv0


def fold_shade(amount_by_vertex, scale=0.008):
    """Canal B de las máscaras: 0,5 neutro, menos en los valles de los pliegues (sombra en el shader)."""
    return lambda vi: min(max(0.5 + amount_by_vertex[vi] / scale * 0.5, 0.0), 1.0) if vi < len(amount_by_vertex) else 0.5


def set_masks(obj, fn_co, shade=None):
    me = obj.data
    attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            r, g = fn_co(me.vertices[vi].co)
            b = shade(vi) if shade else 0.5
            attr.data[li].color = (r, g, b, 1.0)
    me.color_attributes.active_color = attr


def build_shorts(body, m_shorts):
    pts = [(Vector((0, 0.0, 1.035)), (0.182, 0.132)),
           (Vector((0, 0.0, 0.935)), (0.200, 0.146))]
    edges = [(0, 1)]
    for side in (1, -1):
        base = len(pts)
        pts.append((Vector((0.100 * side, -0.002, 0.82)), (0.124, 0.126)))
        pts.append((Vector((0.104 * side, -0.008, 0.575)), (0.117, 0.117)))
        edges += [(1, base), (base, base + 1)]
    shorts = skin_mesh("Pantalon", pts, edges, 1, levels=3)
    cut(shorts, Vector((0, 0, SHORTS_TOP)), Vector((0, 0, 1)))
    cut(shorts, Vector((0, 0, SHORTS_LEG_Z)), Vector((0, 0, -1)))
    shrink_outside(shorts, body, 0.012)
    # Por encima del bajo de la camiseta el pantalón queda oculto: se ciñe al cuerpo
    g = shorts.vertex_groups.new(name="cintura")
    for v in shorts.data.vertices:
        w = smoothstep(HEM_Z - 0.01, HEM_Z + 0.04, v.co.z)
        if w > 0:
            g.add([v.index], w, "REPLACE")
    md = shorts.modifiers.new("wrap", "SHRINKWRAP")
    md.target = body
    md.wrap_method = "NEAREST_SURFACEPOINT"
    md.wrap_mode = "ON_SURFACE"
    md.offset = 0.012
    md.vertex_group = "cintura"
    apply_modifiers(shorts)
    shorts.vertex_groups.remove(shorts.vertex_groups["cintura"])
    kds = boundary_kds(shorts, lambda co: "leg" if co.z < 0.8 else "waist")
    amount = fold(shorts, lambda co: 0.0035 * n3(co, 9, 4.0) * smoothstep(0.90, 0.74, co.z)
                  + 0.0022 * math.sin(co.z * 160 + n3(co, 12) * 3) * smoothstep(0.80, 0.68, co.z)
                  + 0.005 * smoothstep(0.71, SHORTS_LEG_Z, co.z))
    add_rim(shorts, 0.005)
    shorts.data.materials.append(m_shorts)

    def masks(co):
        hem = smoothstep(0.022, 0.015, dist_to(kds, "leg", co))
        stripe = 0.0
        if co.z < 0.97:
            side = 1 if co.x >= 0 else -1
            lat = math.degrees(math.atan2(-(co.y + 0.005), (co.x - 0.103 * side) * side))
            stripe = smoothstep(14, 9, abs(lat))
        return stripe, hem

    set_masks(shorts, masks, fold_shade(amount))
    cylindrical_uv(shorts, 0.58, 1.02)
    return shorts


def shirt_looseness(co):
    """Holgura de la camiseta sobre la piel, en metros."""
    t, rad = arm_param(co)
    if abs(co[0]) > 0.15 and t > 0.0 and rad < 0.12:  # manga
        return 0.010 + 0.006 * smoothstep(0.03, SLEEVE_LEN, t)
    z = co[2]
    loose = 0.009 + 0.017 * smoothstep(1.12, 0.87, z)
    loose += 0.003 * smoothstep(0.02, 0.09, co[1]) * smoothstep(1.0, 1.25, z)  # espalda algo más suelta
    # axila: poca holgura para que las capas no se crucen
    loose -= 0.004 * gaussian((abs(co[0]), co[1], z), (0.175, 0.0, 1.33), (0.03, 0.06, 0.05))
    return loose


def build_shirt(body, shorts, m_shirt):
    """Camiseta: capa cerrada sobre todo el cuerpo, con el escote abierto por booleana y cortes limpios."""
    me = body.data.copy()
    me.name = "Camiseta"
    shirt = link(bpy.data.objects.new("Camiseta", me))
    shirt.data.materials.clear()
    for a in [a.name for a in me.color_attributes]:
        me.color_attributes.remove(me.color_attributes[a])
    sub = shirt.modifiers.new("sub", "SUBSURF")
    sub.levels = 1
    apply_modifiers(shirt)
    me = shirt.data
    me.update()
    normals = [v.normal.copy() for v in me.vertices]
    for v, n in zip(me.vertices, normals):
        v.co += n * shirt_looseness(v.co)
    me.update()
    md = shirt.modifiers.new("bool", "BOOLEAN")
    md.operation = "DIFFERENCE"
    md.solver = "EXACT"
    md.use_self = True
    cutter = neck_cutter()
    md.object = cutter
    apply_modifiers(shirt)
    bpy.data.objects.remove(cutter, do_unlink=True)
    shirt.data.materials.clear()
    # La booleana deja las paredes del cilindro dentro del volumen: se quitan para abrir el escote
    delete_faces(shirt, lambda f: all((abs(neck_ratio(v.co) - 1.0) < 0.012 and v.co.z > 1.399) or (abs(v.co.z - 1.40) < 0.0005 and neck_ratio(v.co) < 1.01) for v in f.verts))
    cut(shirt, Vector((0, 0, HEM_Z)), Vector((0, 0, -1)))
    for side in (1, -1):
        d = Vector((ARM_DIR.x * side, ARM_DIR.y, ARM_DIR.z))
        j = Vector((SHOULDER_J.x * side, SHOULDER_J.y, SHOULDER_J.z))
        cut(shirt, j + d * SLEEVE_LEN, d, region=lambda c, s=side: c.x * s > 0 and arm_param(c)[0] > 0.10 and arm_param(c)[1] < 0.12)
    # Restos sueltos (piezas no conectadas con el torso)
    bm = bmesh.new()
    bm.from_mesh(shirt.data)
    bm.verts.ensure_lookup_table()
    seen, islands = set(), []
    for v0 in bm.verts:
        if v0 in seen:
            continue
        stack, island = [v0], []
        seen.add(v0)
        while stack:
            v = stack.pop()
            island.append(v)
            for e in v.link_edges:
                o = e.other_vert(v)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        islands.append(island)
    islands.sort(key=len, reverse=True)
    for island in islands[1:]:
        bmesh.ops.delete(bm, geom=island, context="VERTS")
    bm.to_mesh(shirt.data)
    bm.free()
    kds = boundary_kds(shirt, lambda co: "hem" if co.z < HEM_Z + 0.05 else ("sleeve" if abs(co.x) > 0.22 else "collar"))

    def folds(co):
        t, rad = arm_param(co)
        on_sleeve = t > 0.0 and abs(co.x) > 0.17 and rad < 0.12
        f = 0.0042 * n3(Vector((co.x, co.y, co.z * 4.5)), 8, 1.0) * smoothstep(1.17, 0.95, co.z)
        f += 0.0018 * n3(co, 22, 5.0) * smoothstep(1.0, 1.25, co.z)
        f += 0.0014 * math.sin(co.z * 130 + 3 * n3(co, 10, 2.0)) * smoothstep(1.12, 0.98, co.z) * smoothstep(0.88, 0.95, co.z)
        if on_sleeve:
            f += 0.0022 * math.sin(t * 90.0 + 2.0 * n3(co, 30))
        # pliegue diagonal de la axila al pecho
        f -= 0.0022 * gaussian((abs(co.x), co.y, co.z), (0.16, -0.08, 1.31), (0.025, 0.06, 0.03))
        return f

    amount = fold(shirt, folds)
    add_rim(shirt, 0.004)
    shirt.data.materials.append(m_shirt)

    def masks(co):
        t, rad = arm_param(co)
        sleeve = smoothstep(-0.012, 0.012, t) if abs(co.x) > 0.15 and rad < 0.12 else 0.0
        collar = min(max((1.30 - neck_ratio(co)) / 0.16, 0.0), 1.0) if co.z > 1.40 else 0.0
        cuff = min(max((t - (SLEEVE_LEN - 0.024)) / 0.012, 0.0), 1.0) if abs(co.x) > 0.15 and rad < 0.12 else 0.0
        return sleeve, max(collar, cuff)

    set_masks(shirt, masks, fold_shade(amount))
    cylindrical_uv(shirt, 0.85, 1.55)
    return shirt


def build_socks(body, m_socks):
    def sel(c):
        return 0.07 < c.z < SOCK_TOP and abs(c.x) > 0.02

    def off(co, n):
        pad = smoothstep(0.0, -0.03, co.y) * smoothstep(0.16, 0.2, co.z) * smoothstep(0.41, 0.37, co.z)
        return 0.0042 + 0.0030 * pad + 0.0025 * smoothstep(SOCK_TOP - 0.05, SOCK_TOP - 0.02, co.z)

    socks = shell_from(body, "Medias", lambda c: 0.07 < c.z < SOCK_TOP + 0.03 and abs(c.x) > 0.02, off, m_socks, rim=False)
    cut(socks, Vector((0, 0, SOCK_TOP)), Vector((0, 0, 1)))
    add_rim(socks, 0.004)
    amount = fold(socks, lambda co: 0.0012 * math.sin(co.z * 260 + 4 * n3(co, 25)) * smoothstep(0.2, 0.1, co.z))
    set_masks(socks, lambda co: (smoothstep(SOCK_TOP - 0.068, SOCK_TOP - 0.062, co.z) * smoothstep(SOCK_TOP - 0.048, SOCK_TOP - 0.054, co.z),
                                 smoothstep(SOCK_TOP - 0.040, SOCK_TOP - 0.033, co.z)), fold_shade(amount, 0.003))
    return socks


def boot_sections(body):
    """Secciones de la bota a partir del pie del cuerpo, con holgura."""
    pts = [v.co for v in body.data.vertices if v.co.x > 0 and v.co.z < 0.15]
    sections = []
    y = 0.095
    while y > -0.215:
        sl = [p for p in pts if abs(p.y - y) < 0.006]
        if sl:
            xs = [p.x for p in sl]
            zs = [p.z for p in sl if p.z < 0.15]
            sections.append([y, (min(xs) + max(xs)) / 2, (max(xs) - min(xs)) / 2, max(zs)])
        y -= 0.012
    return sections


def build_boots(body, m_boots):
    raw = boot_sections(body)
    secs = []
    for y, cx, hw, top in raw:
        h = min(top + 0.008, 0.112 - 0.02 * smoothstep(0.0, -0.06, y))
        secs.append((y, cx, hw + 0.0065, h))
    # Puntera algo más larga y afilada que el pie
    y0, cx0, hw0, h0 = secs[-1]
    secs.append((y0 - 0.010, cx0, hw0 * 0.62, h0 * 0.85))
    secs.append((y0 - 0.016, cx0, hw0 * 0.25, h0 * 0.62))
    # Talón: cierra por detrás
    y1, cx1, hw1, h1 = secs[0]
    secs.insert(0, (y1 + 0.008, cx1, hw1 * 0.55, h1 * 0.96))
    verts, faces = [], []
    seg = 20
    sole = 0.008
    for side in (1, -1):
        base = len(verts)
        for y, cx, hw, h in secs:
            for k in range(seg):
                a = 2 * math.pi * k / seg
                ca, sa = math.cos(a), math.sin(a)
                x = hw * (abs(ca) ** 0.7) * (1 if ca >= 0 else -1)
                z = sole + (h - sole) * (0.5 + 0.5 * (abs(sa) ** 0.75) * (1 if sa >= 0 else -1))
                if sa < -0.45:
                    z = sole - 0.004 * (1 - abs(ca))
                verts.append(Vector(((cx + x) * side, y, z)))
        n = len(secs)
        for i in range(n - 1):
            for k in range(seg):
                a = base + i * seg + k
                b = base + i * seg + (k + 1) % seg
                f = (a, b, b + seg, a + seg)
                faces.append(f if side < 0 else (f[0], f[3], f[2], f[1]))
        for cap, sign in ((0, 1), (n - 1, -1)):
            c = len(verts)
            ring = [verts[base + cap * seg + k] for k in range(seg)]
            verts.append(sum(ring, Vector()) / seg)
            for k in range(seg):
                a = base + cap * seg + k
                b = base + cap * seg + (k + 1) % seg
                faces.append((a, b, c) if sign * side > 0 else (b, a, c))
        # Tacos
        for sx, sy in ((-0.021, -0.17), (0.021, -0.17), (-0.025, -0.115), (0.025, -0.115), (-0.019, 0.05), (0.019, 0.05)):
            c0 = len(verts)
            px, py = (secs[0][1] + sx) * side, sy
            for k in range(8):
                a = 2 * math.pi * k / 8
                verts.append(Vector((px + math.cos(a) * 0.0065, py + math.sin(a) * 0.0065, sole)))
                verts.append(Vector((px + math.cos(a) * 0.0045, py + math.sin(a) * 0.0045, sole - 0.011)))
            for k in range(8):
                a, b = c0 + 2 * k, c0 + 2 * ((k + 1) % 8)
                faces.append((a, b, b + 1, a + 1))
            faces.append(tuple(c0 + 2 * k + 1 for k in range(8)))
    boots = mesh_object("Botas", verts, faces, m_boots)
    boots.data.update()
    # Normales hacia fuera aunque el sentido del loft se haya invertido
    bm = bmesh.new()
    bm.from_mesh(boots.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(boots.data)
    bm.free()

    def masks(co):
        side = 1 if co.x >= 0 else -1
        lateral = abs(co.x) - 0.095
        outer = smoothstep(0.022, 0.03, abs(lateral))
        band = smoothstep(0.004, 0.0, abs(co.z - (0.040 + 0.10 * (co.y + 0.04)) ))
        stripe = outer * band * smoothstep(0.065, 0.04, co.y) * smoothstep(-0.135, -0.10, co.y)
        sole_m = smoothstep(sole + 0.006, sole + 0.002, co.z)
        laces = smoothstep(0.012, 0.006, abs(lateral)) * smoothstep(-0.13, -0.10, co.y) * smoothstep(0.03, 0.0, co.y) * smoothstep(0.045, 0.06, co.z)
        return stripe, max(sole_m, 0.0), laces

    me = boots.data
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        for li in poly.loop_indices:
            r, g, b = masks(me.vertices[me.loops[li].vertex_index].co)
            attr.data[li].color = (r, g, b, 1.0)
    for side, s in (("_L", 1), ("_R", -1)):
        gf, gt, gs = (boots.vertex_groups.new(name=n + side) for n in ("foot", "toe", "shin"))
        for v in boots.data.vertices:
            if v.co.x * s <= 0:
                continue
            toe = smoothstep(-0.088, -0.122, v.co.y)
            shin = 0.35 * smoothstep(0.075, 0.105, v.co.z) * smoothstep(-0.01, 0.03, v.co.y)
            gt.add([v.index], toe, "REPLACE")
            gf.add([v.index], (1.0 - toe) * (1.0 - shin), "REPLACE")
            if shin > 0:
                gs.add([v.index], shin, "REPLACE")
    return boots


def build_gloves(body, m_gloves):
    def sel(c):
        return abs(c[0]) > 0.3 and arm_param(c)[0] > 0.505

    def off(co, n):
        t, rad = arm_param(co)
        return 0.0075 + 0.0055 * smoothstep(0.545, 0.52, t)

    gloves = shell_from(body, "Guantes", sel, off, m_gloves, rim_depth=0.006)
    me = gloves.data
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            t, rad = arm_param(co)
            side = 1.0 if co.x >= 0 else -1.0
            axis = Vector((SHOULDER_J.x * side, SHOULDER_J.y, SHOULDER_J.z)) + Vector((ARM_DIR.x * side, 0.0, ARM_DIR.z)) * t
            palm_n = Vector((-0.714 * side, 0.0, -0.70))  # la palma mira hacia el muslo en la pose A
            palm = smoothstep(0.0, 0.006, (co - axis).dot(palm_n)) * smoothstep(0.56, 0.575, t)
            cuff = smoothstep(0.55, 0.535, t)
            attr.data[li].color = (palm, cuff, 0.5, 1.0)
    return gloves


def hide_covered_body(body):
    """Borra la piel que queda bajo la ropa: no se ve y así no asoma al animar."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    doomed = []
    for f in bm.faces:
        c = f.calc_center_median()
        t, rad = arm_param(c)
        if abs(c.x) > 0.15 and t > -0.02 and rad < 0.11:
            if t < SLEEVE_LEN - 0.045:
                doomed.append(f)
            continue
        if c.z > BODY_NECK_TOP:
            doomed.append(f)  # cuello: lo cubre el de la cabeza
        elif c.z > HEM_Z + 0.03:
            if neck_ratio(c) > 1.18 or c.z < 1.40:
                doomed.append(f)
        elif SHORTS_LEG_Z + 0.03 < c.z <= HEM_Z + 0.03:
            doomed.append(f)
        elif c.z < SOCK_TOP - 0.035:
            doomed.append(f)
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bm.to_mesh(body.data)
    bm.free()


# ---------------------------------------------------------------- pesos y esqueleto
def bind(obj, arm):
    obj.parent = arm
    md = obj.modifiers.new("Armature", "ARMATURE")
    md.object = arm


def head_weights(head):
    """Mismo reparto cabeza/cuello/pecho que el cuello del cuerpo (neck_override), para que no se separen."""
    groups = {n: head.vertex_groups.get(n) or head.vertex_groups.new(name=n) for n in ("head", "neck", "chest")}
    for v in head.data.vertices:
        s_ = v.co.z - 0.25 * v.co.y
        w_head = smoothstep(1.565, 1.60, s_)
        w_neck = (1.0 - w_head) * smoothstep(1.455, 1.50, v.co.z)
        for name, w in (("head", w_head), ("neck", w_neck), ("chest", 1.0 - w_head - w_neck)):
            if w > 0.0005:
                groups[name].add([v.index], w, "REPLACE")


def neck_override(body):
    """El cuello del cuerpo usa el mismo reparto cabeza/cuello que la cabeza, para que no se separen."""
    groups = {n: body.vertex_groups.get(n) or body.vertex_groups.new(name=n) for n in ("head", "neck", "chest")}
    for v in body.data.vertices:
        if abs(v.co.x) > 0.085 or v.co.z < 1.455:
            continue
        b = smoothstep(1.455, 1.49, v.co.z)
        s_ = v.co.z - 0.25 * v.co.y
        w_head = smoothstep(1.565, 1.60, s_)
        w_neck = (1.0 - w_head) * smoothstep(1.455, 1.50, v.co.z)
        w_chest = 1.0 - w_head - w_neck
        for g in v.groups:
            g.weight *= (1.0 - b)
        for name, w in (("head", w_head), ("neck", w_neck), ("chest", w_chest)):
            old = 0.0
            for g in v.groups:
                if g.group == groups[name].index:
                    old = g.weight
            if w * b + old > 0.0005:
                groups[name].add([v.index], w * b + old, "REPLACE")


def chain_weights(obj, chain, z_levels, base_bone="head", start=0):
    """Reparte por altura los vértices (desde 'start') a lo largo de una cadena de huesos."""
    groups = [obj.vertex_groups.get(n) or obj.vertex_groups.new(name=n) for n in [base_bone] + chain]
    for v in obj.data.vertices:
        if v.index < start:
            continue
        z = v.co.z
        ws = [1.0] + [0.0] * len(chain)
        for i in range(len(z_levels) - 1):
            hi, lo = z_levels[i], z_levels[i + 1]
            if z <= hi:
                t = smoothstep(hi, lo, z)
                ws = [0.0] * len(groups)
                ws[i], ws[i + 1] = 1.0 - t, t
        for g in list(obj.vertex_groups):
            g.remove([v.index])
        for g, w in zip(groups, ws):
            if w > 0.001:
                g.add([v.index], w, "REPLACE")


def hem_weights(shirt):
    """Parte del faldón de la camiseta sigue a los huesos de física (se agitan en Godot)."""
    dirs = {"hem_F": Vector((0, -1, 0)), "hem_B": Vector((0, 1, 0)), "hem_L": Vector((1, 0, 0)), "hem_R": Vector((-1, 0, 0))}
    groups = {n: shirt.vertex_groups.get(n) or shirt.vertex_groups.new(name=n) for n in dirs}
    for v in shirt.data.vertices:
        h = 0.6 * smoothstep(1.0, 0.885, v.co.z)
        if h <= 0.0:
            continue
        flat = Vector((v.co.x, v.co.y * 1.3, 0.0))
        if flat.length < 1e-6:
            continue
        flat.normalize()
        ws = {n: max(flat.dot(d), 0.0) ** 2 for n, d in dirs.items()}
        tot = sum(ws.values())
        for g in v.groups:
            g.weight *= (1.0 - h)
        for n, w in ws.items():
            if w / tot * h > 0.01:
                groups[n].add([v.index], w / tot * h, "REPLACE")


def normalize_weights(obj, limit=4):
    vg = obj.vertex_groups
    empty = 0
    for v in obj.data.vertices:
        gs = sorted(((g.weight, g.group) for g in v.groups if g.weight > 1e-4), reverse=True)
        for g in list(v.groups):
            if g.weight <= 1e-4:
                vg[g.group].remove([v.index])
        keep = gs[:limit]
        for w, gi in gs[limit:]:
            vg[gi].remove([v.index])
        tot = sum(w for w, _ in keep)
        if tot <= 0:
            empty += 1
            continue
        for w, gi in keep:
            vg[gi].add([v.index], w / tot, "REPLACE")
    return empty


def rig_character(parts):
    arm, body, head = parts["rig"], parts["body"], parts["head"]
    # 1. Cuerpo: pesos automáticos (calor) solo con los huesos principales
    for b in arm.data.bones:
        if b.name in SECONDARY_BONES:
            b.use_deform = False
    activate(body)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    for b in arm.data.bones:
        if b.name in SECONDARY_BONES:
            b.use_deform = True
    neck_override(body)
    # 2. Cabeza y todo lo que va pegado a ella
    head_weights(head)
    kd_head = kd_from(head)
    eyes = parts["eyes"]
    g = eyes.vertex_groups.new(name="head")
    g.add([v.index for v in eyes.data.vertices], 1.0, "REPLACE")
    for o in parts["hairs"] + [parts["brows"]]:
        transfer_weights(head, o, kd_head)
        if o.name == "Pelo_melena":
            chain_weights(o, ["hair_1", "hair_2", "hair_3"], [1.70, 1.635, 1.57, 1.505], start=o["chain_start"])
        elif o.name == "Pelo_coleta":
            chain_weights(o, ["tail_1", "tail_2", "tail_3"], [1.71, 1.668, 1.61, 1.55], start=o["chain_start"])
    # 3. Ropa: pesos del cuerpo completo (antes de borrar la piel oculta)
    kd_body = kd_from(body)
    for key in ("shirt", "shorts", "socks", "gloves"):
        transfer_weights(body, parts[key], kd_body, k=6)
    hem_weights(parts["shirt"])
    # 4. Normalizar, limitar a 4 huesos por vértice y enlazar al esqueleto
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        empty = normalize_weights(o)
        if empty:
            print("aviso: %s tiene %d vértices sin peso" % (o.name, empty))
        if o is not body:
            bind(o, arm)


# ---------------------------------------------------------------- proporciones
# Todo se modela con las medidas de referencia de arriba (adulto de 1,80 m). Con los pesos ya
# puestos, el cuerpo se recompone con estas proporciones: más bajo y robusto, con piernas y cuello
# más cortos, hombros y pecho más anchos, brazos y piernas más gruesos y la cabeza algo mayor.
# Cada hueso tiene su transformación y cada vértice se mueve con la mezcla de las de sus huesos
# (también los shape keys), así que ropa, pelo y rasgos de la cara siguen encajando. Las
# animaciones se escriben en medidas de referencia y adapt_spec() las lleva a las nuevas.
BUILD = dict(
    leg_len=0.90,      # muslo + espinilla (el pie conserva su tamaño)
    torso_len=0.97,    # cadera -> hombros
    neck_len=0.78,
    head=1.06,         # escala de la cabeza, con pelo, ojos y barba
    arm_len=0.95,      # brazo + antebrazo (la mano conserva su tamaño)
    hips_w=1.12,       # anchura de cadera; también separa un poco las piernas
    waist_w=1.20,      # cintura casi tan ancha como el pecho: tronco de bloque, poco entallado
    chest_w=1.24,      # pecho
    shoulder_w=1.29,   # hombros (y la base del cuello): espalda cuadrada
    hips_d=1.08,       # profundidad
    chest_d=1.14,
    square=0.07,       # sección del tronco más cuadrada que ovalada (esquinas hacia fuera)
    neck_thick=0.16,   # engrosamiento extra en mitad del cuello
)
# Grosor de cada tramo a lo largo del hueso (0 = cabeza del hueso, 1 = cola).
LIMB_THICK = {
    "thigh": [(0.0, 1.20), (0.5, 1.22), (1.0, 1.12)],
    "shin": [(0.0, 1.12), (0.3, 1.20), (0.85, 1.08), (1.0, 1.02)],
    "upper_arm": [(0.0, 1.25), (0.5, 1.24), (1.0, 1.15)],
    "forearm": [(0.0, 1.15), (0.3, 1.18), (1.0, 1.07)],
    "hand": [(0.0, 1.06), (1.0, 1.06)],
}
HIPS_REF_Z = 0.94
NECK_REF = (Vector((0, 0.012, 1.47)), Vector((0, 0.018, 1.585)))   # cabeza y cola del hueso neck
HIP_NEW_Z = 0.09 + (HIP_J.z - 0.09) * BUILD["leg_len"]              # el tobillo no cambia de altura
HIPS_NEW_Z = HIP_NEW_Z + (HIPS_REF_Z - HIP_J.z) * BUILD["torso_len"]


def smooth_table(table, x):
    """Como interp_table, pero con transiciones suaves entre puntos (sin aristas en la superficie)."""
    if x <= table[0][0]:
        return table[0][1]
    for (x0, y0), (x1, y1) in zip(table, table[1:]):
        if x <= x1:
            return lerp(y0, y1, smoothstep(x0, x1, x))
    return table[-1][1]


def torso_map(co):
    """Tronco: más ancho y profundo según la altura, algo más corto y de sección más cuadrada."""
    B = BUILD
    sx = smooth_table([(0.94, B["hips_w"]), (1.13, B["waist_w"]), (1.32, B["chest_w"]), (1.44, B["shoulder_w"])], co[2])
    sy = smooth_table([(0.94, B["hips_d"]), (1.13, (B["hips_d"] + B["chest_d"]) * 0.5), (1.32, B["chest_d"])], co[2])
    # Esquinas: lo que está en diagonal (entre el frente y el costado) sale un poco hacia fuera,
    # así la sección pasa de óvalo a rectángulo de esquinas redondeadas. Nada en el eje (el hueso).
    u, v = co[0] / 0.16, (co[1] - 0.01) / 0.11
    r2 = u * u + v * v
    k = 1.0
    if r2 > 1e-6:
        k += B["square"] * (2.0 * u * v / r2) ** 2 * smooth_table([(0.90, 0.3), (1.10, 1.0), (1.50, 1.0)], co[2]) * min(r2, 1.0)
    return Vector((co[0] * sx * k, 0.01 + (co[1] - 0.01) * sy * k, HIPS_NEW_Z + (co[2] - HIPS_REF_Z) * B["torso_len"]))


NECK_HEAD_NEW = torso_map(NECK_REF[0])
NECK_TAIL_NEW = NECK_HEAD_NEW + (NECK_REF[1] - NECK_REF[0]) * BUILD["neck_len"]


def head_map(co):
    """Cabeza (y todo lo que va con ella): escala uniforme sobre la base del cráneo."""
    return NECK_TAIL_NEW + (Vector(co) - NECK_REF[1]) * BUILD["head"]


def neck_map(co):
    """Cuello: pasa del tronco (abajo) a la cabeza (arriba), algo más corto y más grueso."""
    t = smoothstep(NECK_REF[0].z, NECK_REF[1].z, co[2])
    p = torso_map(co).lerp(head_map(co), t)
    axis = Vector((0.0, lerp(NECK_REF[0].y, NECK_REF[1].y, t), co[2]))
    a = torso_map(axis).lerp(head_map(axis), t)
    u = min(max((co[2] - NECK_REF[0].z) / (NECK_REF[1].z - NECK_REF[0].z), 0.0), 1.0)
    k = 1.0 + BUILD["neck_thick"] * math.sin(math.pi * u) ** 2
    d = p - a
    return Vector((a.x + d.x * k, a.y + d.y * k, p.z))


def limb_map(h, t, h2, t2, thick):
    """Tramo de brazo o pierna: se lleva del hueso (h, t) al (h2, t2) y engorda según 'thick'."""
    d, d2 = t - h, t2 - h2
    L, L2 = d.length, d2.length
    dn, dn2 = d / L, d2 / L2
    rot = dn.rotation_difference(dn2)

    def fn(co):
        rel = Vector(co) - h
        s = rel.dot(dn)
        perp = rel - dn * s
        k = smooth_table(thick, min(max(s / L, 0.0), 1.0))
        return h2 + dn2 * (s / L * L2) + (rot @ perp) * k
    return fn


def new_skeleton():
    """Posición nueva de cada articulación de las extremidades (lado izquierdo; la derecha es simétrica)."""
    B = BUILD
    sj = torso_map(SHOULDER_J)
    elbow = sj + ARM_DIR * ((ELBOW - SHOULDER_J).length * B["arm_len"])
    wrist = elbow + ARM_DIR * ((WRIST - ELBOW).length * B["arm_len"])
    fingers = wrist + (FINGERS - WRIST)
    ankle = Vector((ANKLE.x * B["hips_w"], ANKLE.y, ANKLE.z))
    knee = ankle + Vector((KNEE.x * B["hips_w"] - ankle.x, (KNEE.y - ANKLE.y) * B["leg_len"], (KNEE.z - ANKLE.z) * B["leg_len"]))
    hip = Vector((HIP_J.x * B["hips_w"], HIP_J.y, HIP_NEW_Z))
    shift = ankle - ANKLE
    return {"shoulder": sj, "elbow": elbow, "wrist": wrist, "fingers": fingers, "hip": hip, "knee": knee, "ankle": ankle,
            "ball": BALL + shift, "toe": TOE + shift, "foot_shift": shift}


SKEL_NEW = new_skeleton()


def mirror_x(v, side):
    return Vector((v.x * side, v.y, v.z))


def bone_maps():
    """Nombre del hueso -> función que lleva un punto de la pose de referencia a la nueva."""
    S = SKEL_NEW
    maps = {}
    for n in ("hips", "spine", "chest", "shoulder_L", "shoulder_R", "hem_F", "hem_B", "hem_L", "hem_R"):
        maps[n] = torso_map
    maps["neck"] = neck_map
    for n in ("head", "hair_1", "hair_2", "hair_3", "tail_1", "tail_2", "tail_3"):
        maps[n] = head_map
    for s, side in (("L", 1.0), ("R", -1.0)):
        def m(v):
            return mirror_x(v, side)
        chains = [("upper_arm", SHOULDER_J, ELBOW, S["shoulder"], S["elbow"]),
                  ("forearm", ELBOW, WRIST, S["elbow"], S["wrist"]),
                  ("hand", WRIST, FINGERS, S["wrist"], S["fingers"]),
                  ("thigh", HIP_J, KNEE, S["hip"], S["knee"]),
                  ("shin", KNEE, ANKLE, S["knee"], S["ankle"])]
        for name, h, t, h2, t2 in chains:
            maps["%s_%s" % (name, s)] = limb_map(m(h), m(t), m(h2), m(t2), LIMB_THICK[name])
        shift = m(S["foot_shift"])
        for name in ("foot", "toe"):
            maps["%s_%s" % (name, s)] = lambda co, sh=shift: Vector(co) + sh
    return maps


def reproportion(parts):
    """Aplica las proporciones de BUILD a todas las mallas (con sus shape keys) y al esqueleto."""
    arm = parts["rig"]
    maps = bone_maps()
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        me = o.data
        fns = [maps.get(g.name) for g in o.vertex_groups]
        weights = [[(g.group, g.weight) for g in v.groups if g.weight > 0.0 and fns[g.group] is not None] for v in me.vertices]

        def deform(i, co):
            ws = weights[i]
            if not ws:
                return Vector(co)
            out, tot = Vector(), 0.0
            for gi, w in ws:
                out += fns[gi](co) * w
                tot += w
            return out / tot

        if me.shape_keys:
            for kb in me.shape_keys.key_blocks:
                new = [deform(i, kb.data[i].co) for i in range(len(kb.data))]
                for i, c in enumerate(new):
                    kb.data[i].co = c
        new = [deform(v.index, v.co) for v in me.vertices]
        for v, c in zip(me.vertices, new):
            v.co = c
        me.update()
    # Esqueleto: cada hueso con la transformación de su zona
    S = SKEL_NEW
    joints = {}
    for s, side in (("L", 1.0), ("R", -1.0)):
        def m(v):
            return mirror_x(v, side)
        joints.update({
            "upper_arm_" + s: (m(S["shoulder"]), m(S["elbow"])), "forearm_" + s: (m(S["elbow"]), m(S["wrist"])),
            "hand_" + s: (m(S["wrist"]), m(S["fingers"])), "thigh_" + s: (m(S["hip"]), m(S["knee"])),
            "shin_" + s: (m(S["knee"]), m(S["ankle"])), "foot_" + s: (m(S["ankle"]), m(S["ball"])),
            "toe_" + s: (m(S["ball"]), m(S["toe"]))})
    activate(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    old = {b.name: (b.head.copy(), b.tail.copy()) for b in eb}
    for b in eb:
        if b.name == "root":
            continue
        h, t = old[b.name]
        if b.name in joints:
            nh, nt = joints[b.name]
        else:
            # Los huesos finales (hair_end, hem_F_end...) siguen a su padre.
            owner = b.parent.name if b.name.endswith("_end") else b.name
            fn = maps.get(owner, torso_map)
            nh, nt = fn(h), fn(t)
        b.head, b.tail = nh, nt
        b.roll = 0.0
    bpy.ops.object.mode_set(mode="OBJECT")
    print("proporciones: estatura %.3f m, ojos %.3f m, cadera %.3f m" % (
        head_map(Vector((0, 0, HEAD_TOP))).z, head_map(Vector((0, EYE_Y, EYE_Z))).z, HIP_NEW_Z))


def contact_ankle_z(pitch):
    """Altura del tobillo con el pie apoyado de puntera (pitch > 0) o de talón (pitch < 0)."""
    if pitch > 0.0:
        return foot_from_ball(Vector((0.0, 0.0, 0.09)) + BALL_OFF, pitch, 0.0).z
    if pitch < 0.0:
        return foot_from_heel(Vector((0.0, 0.0, 0.09)) + HEEL_PT, pitch, 0.0).z
    return 0.09


def adapt_spec(spec):
    """Lleva una pose escrita con las medidas de referencia a las proporciones de BUILD: pasos y
    alturas del pie según el largo de pierna, manos según el largo de brazo y desde el hombro nuevo."""
    B = BUILD
    out = dict(spec)
    out["hips_pos"] = spec["hips_pos"] * B["leg_len"]
    for s, side in (("L", 1.0), ("R", -1.0)):
        f = dict(spec["foot_" + s])
        a = f["ankle"]
        zc = contact_ankle_z(f.get("pitch", 0.0))
        z = a.z if a.z <= zc else zc + (a.z - zc) * B["leg_len"]
        f["ankle"] = Vector((a.x * B["hips_w"], a.y * B["leg_len"], z))
        out["foot_" + s] = f
        h = dict(spec["hand_" + s])
        h["pos"] = mirror_x(SKEL_NEW["shoulder"], side) + (h["pos"] - mirror_x(SHOULDER_J, side)) * B["arm_len"]
        out["hand_" + s] = h
    return out


# ---------------------------------------------------------------- animaciones
FPS = 30
LOOP_FRAMES = 20          # todos los ciclos de locomoción duran lo mismo para mezclarse en fase
ARM_POLE = Vector((0.0, 1.0, 0.0))
LEG_POLE = Vector((0.0, -1.0, 0.0))
HEEL_PT = Vector((0.0, 0.052, -0.080))   # talón respecto al tobillo
BALL_OFF = BALL - ANKLE


def eq(e):
    return Euler((math.radians(e[0]), math.radians(e[1]), math.radians(e[2])), "XYZ").to_quaternion()


def frame_basis(dirv, pole):
    y = dirv.normalized()
    z = pole - y * pole.dot(y)
    if z.length < 1e-6:
        z = Vector((0, 0, 1)) if abs(y.z) < 0.9 else Vector((0, -1, 0))
        z = z - y * z.dot(y)
    z.normalize()
    x = y.cross(z)
    return Matrix((x, y, z)).transposed()


def frame_delta(rest_dir, rest_pole, new_dir, new_pole):
    return (frame_basis(new_dir, new_pole) @ frame_basis(rest_dir, rest_pole).transposed()).to_quaternion()


def ik2(a, t, l1, l2, pole):
    d = t - a
    dist = min(max(d.length, 1e-4), (l1 + l2) * 0.9995)
    dn = d.normalized()
    cos_a = min(max((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist), -1.0), 1.0)
    sin_a = math.sqrt(max(0.0, 1.0 - cos_a * cos_a))
    perp = pole - dn * pole.dot(dn)
    if perp.length < 1e-6:
        perp = Vector((0, 0, 1))
    perp.normalize()
    joint = a + dn * (l1 * cos_a) + perp * (l1 * sin_a)
    end = a + dn * dist
    return joint, end


def blend(a, b, t):
    """Interpola especificaciones de pose (dicts, tuplas, vectores y números)."""
    if isinstance(a, dict):
        return {k: (blend(a[k], b[k], t) if k in b else a[k]) for k in a}
    if isinstance(a, Vector):
        return a.lerp(b, t)
    if isinstance(a, tuple):
        return tuple(x + (y - x) * t for x, y in zip(a, b))
    if isinstance(a, (int, float)):
        return a + (b - a) * t
    return a if t < 0.5 else b


def copy_spec(spec):
    if isinstance(spec, dict):
        return {k: copy_spec(v) for k, v in spec.items()}
    if isinstance(spec, Vector):
        return spec.copy()
    return spec


def mirror_spec(spec):
    """Pose simétrica (izquierda <-> derecha)."""
    def mv(v):
        return Vector((-v.x, v.y, v.z))

    def me(e):
        return (e[0], -e[1], -e[2])

    out = {}
    for k, v in spec.items():
        k2 = mirror_name(k)
        if k in ("hips_pos",):
            out[k2] = mv(v)
        elif isinstance(v, tuple):
            out[k2] = me(v)
        elif isinstance(v, dict):
            d = {}
            for kk, vv in v.items():
                if isinstance(vv, Vector):
                    d[kk] = mv(vv)
                elif kk in ("yaw",):
                    d[kk] = -vv
                elif kk == "wrist":
                    d[kk] = me(vv)
                else:
                    d[kk] = vv
            out[k2] = d
        else:
            out[k2] = v
    return out


def base_spec():
    return {
        "hips_pos": Vector((0, 0, 0)), "hips": (0.0, 0.0, 0.0), "spine": (0.0, 0.0, 0.0), "chest": (0.0, 0.0, 0.0),
        "neck": (0.0, 0.0, 0.0), "head": (0.0, 0.0, 0.0), "clav_L": 0.0, "clav_R": 0.0,
        "foot_L": {"ankle": Vector((0.105, 0.02, 0.09)), "pitch": 0.0, "yaw": 4.0, "toe": 0.0, "space": 0.0},
        "foot_R": {"ankle": Vector((-0.105, 0.02, 0.09)), "pitch": 0.0, "yaw": -4.0, "toe": 0.0, "space": 0.0},
        "hand_L": {"pos": Vector((0.235, 0.035, 0.93)), "pole": Vector((0.35, 1.0, 0.0)), "wrist": (0.0, 0.0, 0.0)},
        "hand_R": {"pos": Vector((-0.235, 0.035, 0.93)), "pole": Vector((-0.35, 1.0, 0.0)), "wrist": (0.0, 0.0, 0.0)},
    }


class PoseSolver:
    def __init__(self, arm):
        bones = arm.data.bones
        self.arm = arm
        self.rest_rot = {b.name: b.matrix_local.to_quaternion() for b in bones}
        self.head = {b.name: b.head_local.copy() for b in bones}
        self.tail = {b.name: b.tail_local.copy() for b in bones}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in bones}
        self.order = [b.name for b in bones]

    def length(self, name):
        return (self.tail[name] - self.head[name]).length

    def solve(self, spec):
        spec = adapt_spec(spec)
        H, D, P = self.head, {}, {}
        D["root"] = Quaternion()
        P["root"] = H["root"].copy()
        P["hips"] = H["hips"] + spec["hips_pos"]
        D["hips"] = eq(spec["hips"])

        def place(b, parent):
            P[b] = P[parent] + D[parent] @ (H[b] - H[parent])

        for b, parent in (("spine", "hips"), ("chest", "spine"), ("neck", "chest"), ("head", "neck")):
            place(b, parent)
            D[b] = D[parent] @ eq(spec[b])
        for s, sign in (("L", 1.0), ("R", -1.0)):
            sh = "shoulder_" + s
            place(sh, "chest")
            D[sh] = D["chest"] @ eq((0.0, -spec["clav_" + s] * sign, 0.0))
            ua, fa, hd = "upper_arm_" + s, "forearm_" + s, "hand_" + s
            place(ua, sh)
            hand = spec["hand_" + s]
            target = P["chest"] + D["chest"] @ (hand["pos"] - H["chest"])
            pole = D["chest"] @ hand["pole"].normalized()
            l1, l2 = self.length(ua), self.length(fa)
            elbow, wrist = ik2(P[ua], target, l1, l2, pole)
            D[ua] = frame_delta(H[fa] - H[ua], ARM_POLE, elbow - P[ua], pole)
            P[fa] = elbow
            D[fa] = frame_delta(H[hd] - H[fa], ARM_POLE, wrist - elbow, pole)
            P[hd] = wrist
            D[hd] = D[fa] @ eq(hand["wrist"])
            th, sn, ft, te = "thigh_" + s, "shin_" + s, "foot_" + s, "toe_" + s
            place(th, "hips")
            foot = spec["foot_" + s]
            rot = eq((0.0, 0.0, foot["yaw"])) @ eq((foot["pitch"], 0.0, 0.0))
            ankle = foot["ankle"].copy()
            kpole = foot["knee"].normalized() if "knee" in foot else eq((0.0, 0.0, foot["yaw"])) @ LEG_POLE
            sp = foot.get("space", 0.0)
            if sp > 0.0:  # pie dado en el espacio de la cadera (saltos y estiradas), mezclable con el del suelo
                local = P["hips"] + D["hips"] @ (ankle - H["hips"])
                ankle = ankle.lerp(local, sp)
                rot = rot.slerp(D["hips"] @ rot, sp)
                kpole = kpole.lerp(D["hips"] @ kpole, sp)
            l1, l2 = self.length(th), self.length(sn)
            knee, ank = ik2(P[th], ankle, l1, l2, kpole)
            D[th] = frame_delta(H[sn] - H[th], LEG_POLE, knee - P[th], kpole)
            P[sn] = knee
            D[sn] = frame_delta(H[ft] - H[sn], LEG_POLE, ank - knee, kpole)
            P[ft] = ank
            D[ft] = rot
            D[te] = rot @ eq((foot["toe"], 0.0, 0.0))
        # Huesos secundarios: siguen a su padre (la física se añade en Godot)
        for b in self.order:
            if b not in D:
                D[b] = D[self.parent[b]]
        local = {}
        for b in self.order:
            if b == "root":
                continue
            p = self.parent[b]
            q = self.rest_rot[b].inverted() @ D[p].inverted() @ D[b] @ self.rest_rot[b]
            local[b] = q
        loc = self.rest_rot["hips"].inverted() @ spec["hips_pos"]
        return local, loc


def foot_from_ball(ball, pitch, yaw):
    rot = eq((0.0, 0.0, yaw)) @ eq((pitch, 0.0, 0.0))
    return ball - rot @ BALL_OFF


def foot_from_heel(heel, pitch, yaw):
    rot = eq((0.0, 0.0, yaw)) @ eq((pitch, 0.0, 0.0))
    return heel - rot @ HEEL_PT


def spline(points, u):
    """Catmull-Rom por puntos (u_i, valor) con u en [0, 1]."""
    for i in range(len(points) - 1):
        u0, u1 = points[i][0], points[i + 1][0]
        if u <= u1 or i == len(points) - 2:
            t = min(max((u - u0) / (u1 - u0), 0.0), 1.0)
            p0 = points[max(i - 1, 0)][1]
            p1, p2 = points[i][1], points[i + 1][1]
            p3 = points[min(i + 2, len(points) - 1)][1]
            return catmull(p0, p1, p2, p3, t)
    return points[-1][1]


GAITS = {
    # v: velocidad de referencia (m/s); duty: fracción del ciclo con el pie en el suelo
    "walk": dict(v=1.3, duty=0.60, front=0.45, width=0.10, hip_z=-0.03, bob=0.010, bob_mode="walk", lean=3.0, chest=2.0,
                 yaw=5.0, twist=6.0, roll=2.5, swing=[(0.0, Vector((0.0, 0.0))), (0.3, Vector((0.0, 0.035))), (0.6, Vector((0.0, 0.03))),
                                                      (1.0, Vector((0.0, 0.0)))],
                 pitch_to=28.0, pitch_td=-12.0, heel_off=0.55, arm_f=Vector((0.0, -0.13, 0.95)), arm_b=Vector((0.0, 0.11, 0.95)),
                 arm_x=0.225, head=-2.0),
    "jog": dict(v=4.2, duty=0.27, front=0.35, width=0.09, hip_z=-0.06, bob=0.032, bob_mode="run", lean=8.5, chest=4.5,
                yaw=8.0, twist=12.0, roll=4.0, swing=None, lift=(0.28, 0.32), pitch_to=40.0, pitch_td=-4.0, heel_off=0.35,
                arm_f=Vector((0.0, -0.22, 1.18)), arm_b=Vector((0.0, 0.16, 1.02)), arm_x=0.19, head=-9.0),
    "sprint": dict(v=7.0, duty=0.17, front=0.32, width=0.08, hip_z=-0.075, bob=0.036, bob_mode="run", lean=13.0, chest=6.5,
                   yaw=10.0, twist=16.0, roll=4.0, swing=None, lift=(0.40, 0.40), pitch_to=46.0, pitch_td=-2.0, heel_off=0.2,
                   arm_f=Vector((0.0, -0.30, 1.28)), arm_b=Vector((0.0, 0.24, 1.06)), arm_x=0.17, head=-14.0),
}


def gait_spec(phase, g):
    spec = base_spec()
    T = LOOP_FRAMES / FPS
    S = g["v"] * g["duty"] * T
    for s, off, sign in (("L", 0.0, 1.0), ("R", 0.5, -1.0)):
        ph = (phase + off) % 1.0
        yaw = 4.0 * sign
        y_td, y_to = -S * g["front"], S * (1.0 - g["front"])
        if ph < g["duty"]:
            t = ph / g["duty"]
            y = lerp(y_td, y_to, t)
            if t < 0.2 and g["pitch_td"] < 0:
                pitch = lerp(g["pitch_td"], 0.0, smoothstep(0.0, 0.2, t))
                heel = Vector((0.0, y, 0.09)) + HEEL_PT
                ankle = foot_from_heel(heel, pitch, 0.0)
            else:
                pitch = g["pitch_to"] * smoothstep(g["heel_off"], 1.0, t) ** 1.5
                ball = Vector((0.0, y, 0.09)) + BALL_OFF
                ankle = foot_from_ball(ball, pitch, 0.0)
                if g["pitch_td"] < 0 and t < 0.2:
                    pass
            spec["foot_" + s] = {"ankle": Vector((g["width"] * sign, ankle.y, ankle.z)), "pitch": pitch, "yaw": yaw,
                                 "toe": -pitch * 0.85, "space": 0.0}
        else:
            u = (ph - g["duty"]) / (1.0 - g["duty"])
            ball_to = Vector((0.0, y_to, 0.09)) + BALL_OFF
            a_to = foot_from_ball(ball_to, g["pitch_to"], 0.0)
            heel_td = Vector((0.0, y_td, 0.09)) + HEEL_PT
            a_td = foot_from_heel(heel_td, g["pitch_td"], 0.0) if g["pitch_td"] < 0 else Vector((0.0, y_td, 0.09 + 0.01))
            if g["swing"]:  # caminar: trayectoria baja
                y = lerp(a_to.y, a_td.y, smoothstep(0.0, 1.0, u))
                z = lerp(a_to.z, a_td.z, u) + spline(g["swing"], u).y
            else:
                lift_back, lift_mid = g["lift"]
                ys = [(0.0, a_to.y), (0.28, a_to.y * 0.55 + 0.05), (0.62, -0.05), (0.86, a_td.y - 0.07), (1.0, a_td.y)]
                zs = [(0.0, a_to.z), (0.28, lift_back), (0.62, lift_mid), (0.86, 0.17), (1.0, a_td.z)]
                y = spline(ys, u)
                z = spline(zs, u)
            pitch = spline([(0.0, g["pitch_to"]), (0.35, g["pitch_to"] * 0.8), (0.7, 12.0), (1.0, g["pitch_td"])], u)
            spec["foot_" + s] = {"ankle": Vector((g["width"] * sign, y, z)), "pitch": pitch, "yaw": yaw, "toe": 0.0, "space": 0.0}
        # Brazos: opuestos a la pierna del mismo lado
        a = -math.cos(2 * math.pi * ph)  # -1 atrás, +1 delante
        f = (a + 1.0) * 0.5
        pos = g["arm_b"].lerp(g["arm_f"], smoothstep(0.0, 1.0, f))
        pos.z += 0.02 * math.sin(math.pi * f)
        spec["hand_" + s] = {"pos": Vector((g["arm_x"] * sign, pos.y, pos.z)), "pole": Vector((0.45 * sign, 1.0, -0.3)), "wrist": (0.0, 0.0, 0.0)}
    c = math.cos(2 * math.pi * phase)
    if g["bob_mode"] == "run":
        bob = -g["bob"] * math.cos(4 * math.pi * (phase - g["duty"] * 0.5))
    else:
        bob = g["bob"] * math.cos(4 * math.pi * (phase - 0.25))
    spec["hips_pos"] = Vector((0.006 * math.sin(2 * math.pi * phase), 0.0, g["hip_z"] + bob))
    spec["hips"] = (g["lean"], g["roll"] * math.sin(2 * math.pi * phase), -g["yaw"] * c)
    spec["spine"] = (g["chest"] * 0.5, 0.0, g["twist"] * 0.45 * c)
    spec["chest"] = (g["chest"] * 0.5, -g["roll"] * 0.6 * math.sin(2 * math.pi * phase), g["twist"] * 0.55 * c)
    spec["neck"] = (g["head"] * 0.4, 0.0, -g["twist"] * 0.25 * c)
    spec["head"] = (-(g["lean"] + g["chest"]) * 0.6 + g["head"] * 0.6, 0.0, -(g["twist"] - g["yaw"]) * 0.5 * c)
    return spec


# Poses clave reutilizables
def stand(**kw):
    s = base_spec()
    s["hips_pos"] = Vector((0, 0, -0.015))
    for k, v in kw.items():
        s[k] = v
    return s


def foot(x, y, z=0.09, pitch=0.0, yaw=0.0, toe=0.0, space=0.0, knee=None):
    d = {"ankle": Vector((x, y, z)), "pitch": pitch, "yaw": yaw, "toe": toe, "space": space}
    if knee is not None:
        d["knee"] = Vector(knee)
    return d


def hand(x, y, z, pole=None, wrist=(0.0, 0.0, 0.0)):
    sign = 1.0 if x >= 0 else -1.0
    return {"pos": Vector((x, y, z)), "pole": Vector(pole) if pole else Vector((0.4 * sign, 1.0, -0.2)), "wrist": wrist}


def gk_ready():
    return stand(hips_pos=Vector((0, 0.0, -0.17)), hips=(22.0, 0.0, 0.0), spine=(8.0, 0, 0), chest=(4.0, 0, 0), neck=(-6, 0, 0), head=(-22.0, 0, 0),
                 foot_L=foot(0.20, 0.0, pitch=8.0, yaw=10.0, toe=-8.0), foot_R=foot(-0.20, 0.0, pitch=8.0, yaw=-10.0, toe=-8.0),
                 hand_L=hand(0.30, -0.30, 1.05, wrist=(-30, 0, 0)), hand_R=hand(-0.30, -0.30, 1.05, wrist=(-30, 0, 0)))


def kick_keys():
    """Disparo con la derecha: contacto en el fotograma 7."""
    k0 = stand(foot_L=foot(0.10, -0.05), foot_R=foot(-0.09, 0.12, z=0.13, pitch=35, toe=-25), hips=(6, 0, 0),
               hand_L=hand(0.26, -0.05, 0.98), hand_R=hand(-0.24, 0.08, 0.95))
    k4 = stand(hips_pos=Vector((0.035, 0.01, -0.09)), hips=(2, -8, 20), spine=(-2, 0, -6), chest=(-6, -5, -8), head=(8, 0, 4),
               foot_L=foot(0.13, -0.15, yaw=10, knee=(0.2, -1, 0)), foot_R=foot(-0.05, 0.47, z=0.56, pitch=82, yaw=-5),
               hand_L=hand(0.54, -0.14, 1.24), hand_R=hand(-0.27, 0.26, 1.06), clav_L=14.0)
    k7 = stand(hips_pos=Vector((0.03, -0.05, -0.08)), hips=(12, -4, -8), spine=(6, 0, -4), chest=(4, -3, -9), head=(16, 0, 0),
               foot_L=foot(0.13, -0.15, yaw=10, knee=(0.2, -1, 0)), foot_R=foot(-0.03, -0.17, z=0.13, pitch=58, yaw=-4),
               hand_L=hand(0.46, -0.20, 1.17), hand_R=hand(-0.27, 0.15, 1.02), clav_L=8.0)
    k11 = stand(hips_pos=Vector((0.02, -0.12, 0.0)), hips=(-8, -2, -20), spine=(-5, 0, -7), chest=(-7, 0, -9), head=(16, 0, 4),
                foot_L=foot(0.13, -0.15, z=0.14, pitch=32, yaw=10, toe=-24), foot_R=foot(-0.03, -0.74, z=0.80, pitch=38, yaw=-4),
                hand_L=hand(0.46, -0.32, 1.12), hand_R=hand(-0.32, 0.24, 1.12), clav_L=8.0)
    # Cae sobre la pierna que golpea: paso largo y cadera baja, con peso
    k17 = stand(hips_pos=Vector((0.0, -0.20, -0.08)), hips=(9, 0, -6), spine=(3, 0, 0), foot_L=foot(0.11, -0.02, z=0.13, pitch=34, toe=-26),
                foot_R=foot(-0.10, -0.50), hand_L=hand(0.30, -0.14, 0.98), hand_R=hand(-0.28, 0.10, 0.96))
    k23 = stand(hips_pos=Vector((0.0, -0.10, -0.02)), hips=(4, 0, 0), foot_L=foot(0.11, -0.12), foot_R=foot(-0.10, -0.28),
                hand_L=hand(0.25, 0.0, 0.94), hand_R=hand(-0.25, 0.0, 0.94))
    return [(0, k0), (4, k4), (7, k7), (11, k11), (17, k17), (23, k23)]


def pass_keys():
    """Pase con el interior del pie derecho: contacto en el fotograma 6."""
    k0 = stand(foot_L=foot(0.10, -0.04), foot_R=foot(-0.10, 0.08, z=0.11, pitch=20, toe=-15), hips=(5, 0, 0))
    k3 = stand(hips_pos=Vector((0.03, 0.0, -0.04)), hips=(5, -4, 10), chest=(0, 0, -6), head=(8, 0, 0),
               foot_L=foot(0.12, -0.10, yaw=8, knee=(0.2, -1, 0)), foot_R=foot(-0.13, 0.29, z=0.27, pitch=12, yaw=-55, knee=(-1, -0.6, 0)),
               hand_L=hand(0.40, -0.10, 1.08), hand_R=hand(-0.31, 0.14, 1.01))
    k6 = stand(hips_pos=Vector((0.03, -0.03, -0.04)), hips=(6, -3, -6), chest=(2, 0, -2), head=(12, 0, 0),
               foot_L=foot(0.12, -0.10, yaw=8, knee=(0.2, -1, 0)), foot_R=foot(-0.04, -0.15, z=0.115, pitch=-6, yaw=-62, knee=(-1, -0.6, 0)),
               hand_L=hand(0.36, -0.12, 1.04), hand_R=hand(-0.30, 0.05, 1.00))
    k10 = stand(hips_pos=Vector((0.02, -0.06, -0.03)), hips=(4, -2, -12), chest=(0, 0, -4), head=(10, 0, 0),
                foot_L=foot(0.12, -0.10, z=0.11, pitch=14, yaw=8, toe=-12), foot_R=foot(-0.03, -0.44, z=0.25, pitch=0, yaw=-48, knee=(-1, -0.6, 0)),
                hand_L=hand(0.33, -0.15, 1.00), hand_R=hand(-0.28, 0.08, 0.98))
    k15 = stand(hips_pos=Vector((0.0, -0.10, -0.02)), foot_L=foot(0.11, -0.06, z=0.11, pitch=20, toe=-15), foot_R=foot(-0.09, -0.26))
    k19 = stand(hips_pos=Vector((0.0, -0.08, -0.015)), foot_L=foot(0.11, -0.10), foot_R=foot(-0.10, -0.20))
    return [(0, k0), (3, k3), (6, k6), (10, k10), (15, k15), (19, k19)]


def header_keys():
    k0 = stand()
    k4 = stand(hips_pos=Vector((0, 0.03, -0.13)), hips=(16, 0, 0), chest=(6, 0, 0), head=(-10, 0, 0),
               foot_L=foot(0.12, 0.0), foot_R=foot(-0.12, 0.0), hand_L=hand(0.30, 0.15, 0.95), hand_R=hand(-0.30, 0.15, 0.95))
    k9 = stand(hips_pos=Vector((0, 0.02, 0.24)), hips=(-4, 0, 0), spine=(-4, 0, 0), chest=(-8, 0, 0), neck=(-2, 0, 0), head=(-6, 0, 0),
               foot_L=foot(0.11, 0.08, z=0.30, pitch=35, toe=-10), foot_R=foot(-0.11, 0.06, z=0.27, pitch=35, toe=-10),
               hand_L=hand(0.40, -0.12, 1.40), hand_R=hand(-0.40, -0.12, 1.40), clav_L=12.0, clav_R=12.0)
    k12 = stand(hips_pos=Vector((0, -0.02, 0.22)), hips=(6, 0, 0), spine=(8, 0, 0), chest=(12, 0, 0), neck=(10, 0, 0), head=(14, 0, 0),
                foot_L=foot(0.11, 0.10, z=0.30, pitch=35, toe=-10), foot_R=foot(-0.11, 0.08, z=0.28, pitch=35, toe=-10),
                hand_L=hand(0.36, 0.05, 1.28), hand_R=hand(-0.36, 0.05, 1.28), clav_L=6.0, clav_R=6.0)
    k16 = stand(hips_pos=Vector((0, -0.04, -0.09)), hips=(12, 0, 0), chest=(4, 0, 0), head=(-6, 0, 0),
                foot_L=foot(0.12, 0.0), foot_R=foot(-0.12, -0.02), hand_L=hand(0.30, -0.05, 0.98), hand_R=hand(-0.30, -0.05, 0.98))
    k20 = stand()
    return [(0, k0), (4, k4), (9, k9), (12, k12), (16, k16), (20, k20)]


def tackle_keys():
    """Entrada de pie: estira la pierna derecha hacia delante y a un lado."""
    k0 = stand()
    k5 = stand(hips_pos=Vector((0.05, -0.05, -0.22)), hips=(14, 6, -14), spine=(8, 0, 0), chest=(8, 4, -4), head=(-12, 0, 6),
               foot_L=foot(0.16, 0.10, pitch=6, yaw=12, toe=-6), foot_R=foot(-0.30, -0.55, z=0.10, pitch=-10, yaw=-50, knee=(-0.7, -0.7, 0.4)),
               hand_L=hand(0.42, 0.05, 1.12), hand_R=hand(-0.40, -0.15, 1.05))
    k11 = stand(hips_pos=Vector((0.05, -0.07, -0.24)), hips=(16, 6, -14), spine=(8, 0, 0), chest=(8, 4, -4), head=(-12, 0, 6),
                foot_L=foot(0.16, 0.10, pitch=6, yaw=12, toe=-6), foot_R=foot(-0.31, -0.58, z=0.09, pitch=-10, yaw=-52, knee=(-0.7, -0.7, 0.4)),
                hand_L=hand(0.42, 0.05, 1.10), hand_R=hand(-0.40, -0.15, 1.03))
    k19 = stand()
    return [(0, k0), (5, k5), (11, k11), (19, k19)]


def stumble_keys():
    k0 = stand()
    k4 = stand(hips_pos=Vector((0.03, 0.05, -0.04)), hips=(-10, 8, 6), spine=(-6, 4, 0), chest=(-8, 6, 8), head=(-10, 6, 0),
               foot_L=foot(0.12, 0.05), foot_R=foot(-0.13, -0.10, z=0.16, pitch=15),
               hand_L=hand(0.45, -0.10, 1.30), hand_R=hand(-0.40, 0.05, 1.32), clav_L=15.0, clav_R=12.0)
    k10 = stand(hips_pos=Vector((-0.02, -0.12, -0.07)), hips=(18, -4, -4), spine=(8, 0, 0), chest=(8, -4, -4), head=(-12, 0, 0),
                foot_L=foot(0.10, 0.12, z=0.12, pitch=30, toe=-25), foot_R=foot(-0.12, -0.32),
                hand_L=hand(0.40, -0.25, 1.10), hand_R=hand(-0.38, -0.20, 1.05))
    k16 = stand(hips_pos=Vector((0.0, -0.15, -0.04)), hips=(6, 0, 0), foot_L=foot(0.11, -0.22), foot_R=foot(-0.12, -0.30),
                hand_L=hand(0.30, -0.08, 1.00), hand_R=hand(-0.30, -0.05, 1.00))
    k23 = stand(hips_pos=Vector((0.0, -0.18, -0.015)), foot_L=foot(0.11, -0.24), foot_R=foot(-0.11, -0.30))
    return [(0, k0), (4, k4), (10, k10), (16, k16), (23, k23)]


def dive_keys():
    """Estirada del portero hacia su izquierda (+X)."""
    k0 = gk_ready()
    k5 = gk_ready()
    k5.update(hips_pos=Vector((0.10, 0.0, -0.24)), hips=(18, 12, 8), chest=(2, 10, 0), head=(-18, 8, 0),
              foot_L=foot(0.26, 0.0, pitch=12, yaw=20, toe=-10), foot_R=foot(-0.14, 0.02, z=0.12, pitch=30, toe=-20),
              hand_L=hand(0.45, -0.25, 1.30), hand_R=hand(-0.10, -0.30, 1.25))
    k12 = stand(hips_pos=Vector((0.55, 0.0, -0.36)), hips=(6, 72, 4), spine=(0, 8, 0), chest=(-4, 6, 0), neck=(0, 0, 0), head=(-10, -10, 0),
                foot_L=foot(0.12, 0.06, z=0.16, pitch=20, space=1.0), foot_R=foot(-0.10, 0.14, z=0.24, pitch=30, space=1.0),
                hand_L=hand(0.14, -0.08, 2.00, wrist=(0, 0, 0)), hand_R=hand(-0.02, -0.10, 2.00))
    k18 = stand(hips_pos=Vector((0.62, 0.0, -0.74)), hips=(6, 84, 4), spine=(0, 4, 0), chest=(-4, 2, 0), head=(-6, -16, 0),
                foot_L=foot(0.12, 0.06, z=0.15, pitch=20, space=1.0), foot_R=foot(-0.10, 0.16, z=0.22, pitch=30, space=1.0),
                hand_L=hand(0.12, -0.12, 1.98), hand_R=hand(-0.02, -0.16, 1.96))
    k26 = copy_spec(k18)
    k26["hips"] = (6, 82, 4)
    k36 = stand(hips_pos=Vector((0.35, 0.0, -0.45)), hips=(30, 30, 0), spine=(10, 6, 0), chest=(6, 0, 0), head=(-20, 0, 0),
                foot_L=foot(0.30, 0.05, pitch=10, yaw=20), foot_R=foot(0.05, 0.15, z=0.10, pitch=30),
                hand_L=hand(0.30, -0.25, 0.80), hand_R=hand(-0.20, -0.25, 0.90))
    k46 = gk_ready()
    return [(0, k0), (5, k5), (12, k12), (18, k18), (26, k26), (36, k36), (46, k46)]


def catch_keys():
    k0 = gk_ready()
    k5 = gk_ready()
    k5.update(hips_pos=Vector((0, 0.0, -0.10)), hips=(12, 0, 0), head=(-14, 0, 0),
              hand_L=hand(0.09, -0.46, 1.28, pole=(1, 0.3, -1), wrist=(-40, 0, 0)), hand_R=hand(-0.09, -0.46, 1.28, pole=(-1, 0.3, -1), wrist=(-40, 0, 0)))
    k10 = gk_ready()
    k10.update(hips_pos=Vector((0, 0.03, -0.08)), hips=(16, 0, 0), chest=(12, 0, 0), head=(4, 0, 0),
               hand_L=hand(0.10, -0.24, 1.18, pole=(1, 0.3, -1.5), wrist=(-60, 0, 0)), hand_R=hand(-0.10, -0.24, 1.18, pole=(-1, 0.3, -1.5), wrist=(-60, 0, 0)))
    k15 = copy_spec(k10)
    return [(0, k0), (5, k5), (10, k10), (15, k15)]


def gk_hold_spec(t):
    s = stand(hips=(4, 0, 0), chest=(4 + 1.5 * math.sin(2 * math.pi * t), 0, 0), head=(-4, 0, 0),
              hand_L=hand(0.10, -0.22, 1.20, pole=(1, 0.3, -1.5), wrist=(-60, 0, 0)), hand_R=hand(-0.10, -0.22, 1.20, pole=(-1, 0.3, -1.5), wrist=(-60, 0, 0)))
    return s


def throw_keys():
    over = dict(hand_L=hand(0.11, 0.10, 1.80, pole=(1, 0.2, -1), wrist=(40, 0, 0)), hand_R=hand(-0.11, 0.10, 1.80, pole=(-1, 0.2, -1), wrist=(40, 0, 0)))
    k0 = stand(foot_L=foot(0.12, -0.10), foot_R=foot(-0.12, 0.08), chest=(-8, 0, 0), head=(-4, 0, 0), **over)
    k8 = stand(hips_pos=Vector((0, 0.04, -0.03)), hips=(-6, 0, 0), spine=(-8, 0, 0), chest=(-12, 0, 0), neck=(6, 0, 0), head=(12, 0, 0),
               foot_L=foot(0.12, -0.10), foot_R=foot(-0.12, 0.08, z=0.11, pitch=18, toe=-15),
               hand_L=hand(0.11, 0.20, 1.68, pole=(1, 0.2, -1), wrist=(40, 0, 0)), hand_R=hand(-0.11, 0.20, 1.68, pole=(-1, 0.2, -1), wrist=(40, 0, 0)))
    k13 = stand(hips_pos=Vector((0, -0.04, -0.02)), hips=(6, 0, 0), spine=(8, 0, 0), chest=(10, 0, 0), head=(-6, 0, 0),
                foot_L=foot(0.12, -0.10), foot_R=foot(-0.12, 0.08, z=0.12, pitch=28, toe=-25),
                hand_L=hand(0.11, -0.26, 1.82, pole=(1, 0.5, -1), wrist=(-10, 0, 0)), hand_R=hand(-0.11, -0.26, 1.82, pole=(-1, 0.5, -1), wrist=(-10, 0, 0)))
    k18 = stand(hips_pos=Vector((0, -0.06, -0.03)), hips=(10, 0, 0), spine=(10, 0, 0), chest=(10, 0, 0), head=(-10, 0, 0),
                foot_L=foot(0.12, -0.10), foot_R=foot(-0.12, 0.06, z=0.12, pitch=28, toe=-25),
                hand_L=hand(0.16, -0.42, 1.42), hand_R=hand(-0.16, -0.42, 1.42))
    k24 = stand(foot_L=foot(0.12, -0.10), foot_R=foot(-0.12, 0.04))
    return [(0, k0), (8, k8), (13, k13), (18, k18), (24, k24)]


def throw_hold_spec(t):
    w = math.sin(2 * math.pi * t)
    return stand(foot_L=foot(0.12, -0.10), foot_R=foot(-0.12, 0.08), chest=(-8 + 1.5 * w, 0, 0), head=(-4, 0, 2 * w),
                 hand_L=hand(0.11, 0.10 + 0.01 * w, 1.80, pole=(1, 0.2, -1), wrist=(40, 0, 0)),
                 hand_R=hand(-0.11, 0.10 + 0.01 * w, 1.80, pole=(-1, 0.2, -1), wrist=(40, 0, 0)))


def idle_spec(t):
    w = math.sin(2 * math.pi * t)
    b = math.sin(4 * math.pi * t)
    return stand(hips_pos=Vector((0.012 * w, 0.0, -0.018 + 0.003 * b)), hips=(2.0, -1.5 * w, 1.0 * w), spine=(1.0 + 0.6 * b, 0, 0),
                 chest=(1.0 + 0.8 * b, 0.8 * w, -1.0 * w), neck=(0, 0, 0), head=(-2.0, 0, 6.0 * math.sin(2 * math.pi * t + 0.8)),
                 foot_L=foot(0.12, 0.02, yaw=8.0), foot_R=foot(-0.12, -0.03, yaw=-8.0),
                 hand_L=hand(0.235, 0.03, 0.935 + 0.004 * b), hand_R=hand(-0.235, 0.03, 0.935 + 0.004 * b))


def gk_idle_spec(t):
    s = gk_ready()
    b = math.sin(2 * math.pi * t * 2)
    s["hips_pos"] = Vector((0.0, 0.0, -0.17 + 0.012 * b))
    for side in ("L", "R"):
        s["foot_" + side]["pitch"] = 8.0 + 4.0 * b
    s["hand_L"]["pos"].z += 0.01 * b
    s["hand_R"]["pos"].z += 0.01 * b
    return s


def celebrate_spec(t):
    """Saltos con puño en alto, alternando brazos."""
    ph = (t * 2.0) % 1.0
    up = math.sin(math.pi * ph) ** 2
    crouch = 1.0 - up
    side = 1.0 if t < 0.5 else -1.0
    s = stand(hips_pos=Vector((0.0, 0.0, -0.10 * crouch + 0.20 * up)), hips=(10 * crouch - 4 * up, 0, 6 * side), chest=(-8 * up, 0, 0),
              head=(-14 * up, 0, 0), foot_L=foot(0.13, 0.0, z=0.09 + 0.22 * up, pitch=30 * up, toe=-20 * up),
              foot_R=foot(-0.13, 0.0, z=0.09 + 0.22 * up, pitch=30 * up, toe=-20 * up))
    punch = hand(0.16 * side, -0.05, 1.52 + 0.45 * up, pole=(side, 0.6, -0.4), wrist=(0, 0, 0))
    other = hand(-0.30 * side, -0.10, 1.10 + 0.05 * up)
    s["hand_L" if side > 0 else "hand_R"] = punch
    s["hand_R" if side > 0 else "hand_L"] = other
    s["clav_L" if side > 0 else "clav_R"] = 12.0
    return s


def celebrate_arms_spec(t):
    """Brazos abiertos mirando a la grada."""
    w = math.sin(2 * math.pi * t)
    return stand(hips_pos=Vector((0.0, 0.0, -0.02)), hips=(-2, 0, 10 * w), spine=(-4, 0, 6 * w), chest=(-8, 0, 8 * w), neck=(-6, 0, 0),
                 head=(-14, 0, 10 * w), foot_L=foot(0.16, 0.0, yaw=10), foot_R=foot(-0.16, 0.0, yaw=-10),
                 hand_L=hand(0.62, -0.05, 1.62 + 0.04 * w, pole=(0, 1, -0.6)), hand_R=hand(-0.62, -0.05, 1.62 - 0.04 * w, pole=(0, 1, -0.6)),
                 clav_L=14.0, clav_R=14.0)


def keyed(keys, f):
    for (f0, a), (f1, b) in zip(keys, keys[1:]):
        if f <= f1:
            t = (f - f0) / max(f1 - f0, 1)
            return blend(a, b, smoothstep(0.0, 1.0, t))
    return keys[-1][1]


def animation_library():
    """nombre -> (fotogramas, función f -> especificación de pose)."""
    lib = {}
    for name, gait in (("walk_loop", "walk"), ("jog_loop", "jog"), ("sprint_loop", "sprint")):
        lib[name] = (LOOP_FRAMES, lambda f, g=GAITS[gait]: gait_spec(f / LOOP_FRAMES, g))
    lib["idle_loop"] = (60, lambda f: idle_spec(f / 60.0))
    lib["gk_idle_loop"] = (30, lambda f: gk_idle_spec(f / 30.0))
    lib["gk_hold_loop"] = (40, lambda f: gk_hold_spec(f / 40.0))
    lib["throw_hold_loop"] = (40, lambda f: throw_hold_spec(f / 40.0))
    lib["celebrate_loop"] = (40, lambda f: celebrate_spec(f / 40.0))
    lib["celebrate_arms_loop"] = (60, lambda f: celebrate_arms_spec(f / 60.0))
    for name, fn in (("kick_shot", kick_keys), ("kick_pass", pass_keys), ("header", header_keys), ("tackle", tackle_keys),
                     ("stumble", stumble_keys), ("gk_dive", dive_keys), ("gk_catch", catch_keys), ("throw_in", throw_keys)):
        keys = fn()
        frames = keys[-1][0]
        if name in ("kick_shot", "kick_pass", "tackle", "gk_dive"):
            suffix_r, suffix_l = ("_R", "_L") if name != "gk_dive" else ("_L", "_R")
            lib[name + suffix_r] = (frames, lambda f, k=keys: keyed(k, f))
            mk = [(fr, mirror_spec(sp)) for fr, sp in keys]
            lib[name + suffix_l] = (frames, lambda f, k=mk: keyed(k, f))
        else:
            lib[name] = (frames, lambda f, k=keys: keyed(k, f))
    return lib


def bake_animations(arm, only=None):
    solver = PoseSolver(arm)
    arm.animation_data_create()
    lib = animation_library()
    pbones = arm.pose.bones
    for name, (frames, fn) in lib.items():
        if only and name not in only:
            continue
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        arm.animation_data.action = act
        prev = {}
        for f in range(frames + 1):
            spec = fn(f) if not name.endswith("_loop") or f < frames else fn(0)
            local, loc = solver.solve(spec)
            for b, q in local.items():
                if b in SECONDARY_BONES or b.endswith("_end"):
                    continue
                if b in prev and prev[b].dot(q) < 0:
                    q = -q
                prev[b] = q
                pb = pbones[b]
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=f, group=b)
            pbones["hips"].location = loc
            pbones["hips"].keyframe_insert("location", frame=f, group="hips")
        act.use_frame_range = True
        act.frame_start, act.frame_end = 0, frames
    arm.animation_data.action = None
    for pb in pbones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    return lib


# ---------------------------------------------------------------- vista previa (Cycles)
PREVIEW_COLORS = {
    # material: (color base, color del canal R, color del canal G, uso del canal B)
    "Camiseta": ((0.07, 0.25, 0.62), (0.07, 0.25, 0.62), (0.92, 0.92, 0.92), "fold"),
    "Pantalon": ((0.05, 0.06, 0.10), (0.95, 0.95, 0.95), (0.05, 0.06, 0.10), "fold"),
    "Medias": ((0.92, 0.92, 0.92), (0.07, 0.25, 0.62), (0.07, 0.25, 0.62), "fold"),
    "Botas": ((0.03, 0.03, 0.035), (0.9, 0.9, 0.9), (0.75, 0.75, 0.72), "laces"),
    "Guantes": ((0.2, 0.75, 0.3), (0.92, 0.92, 0.9), (0.1, 0.1, 0.1), "fold"),
}


def preview_materials():
    """Materiales de Blender que leen las máscaras de color, solo para las vistas previas."""
    def with_attr(m, build):
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        build(nt, attr, bsdf)

    def mix(nt, a, b, fac):
        m = nt.nodes.new("ShaderNodeMix")
        m.data_type = "RGBA"
        for inp, val in (("A", a), ("B", b)):
            if isinstance(val, tuple):
                m.inputs[inp].default_value = (*val, 1.0) if len(val) == 3 else val
            else:
                nt.links.new(val, m.inputs[inp])
        if isinstance(fac, float):
            m.inputs["Factor"].default_value = fac
        else:
            nt.links.new(fac, m.inputs["Factor"])
        return m

    def skin(nt, attr, bsdf):
        m = mix(nt, tuple(bsdf.inputs["Base Color"].default_value), attr.outputs["Color"], 1.0)
        m.blend_type = "MULTIPLY"
        nt.links.new(m.outputs["Result"], bsdf.inputs["Base Color"])

    def eye(nt, attr, bsdf):
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(attr.outputs["Color"], sep.inputs["Color"])
        m1 = mix(nt, (0.92, 0.92, 0.9), (0.25, 0.14, 0.06), sep.outputs["Red"])
        m2 = mix(nt, m1.outputs["Result"], (0.01, 0.01, 0.01), sep.outputs["Green"])
        nt.links.new(m2.outputs["Result"], bsdf.inputs["Base Color"])

    def hair(nt, attr, bsdf):
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(attr.outputs["Color"], sep.inputs["Color"])
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = 900.0
        coord = nt.nodes.new("ShaderNodeTexCoord")
        nt.links.new(coord.outputs["Object"], tex.inputs["Vector"])
        cmp = nt.nodes.new("ShaderNodeMath")
        cmp.operation = "GREATER_THAN"
        nt.links.new(sep.outputs["Red"], cmp.inputs[0])
        nt.links.new(tex.outputs["Fac"], cmp.inputs[1])
        nt.links.new(cmp.outputs["Value"], bsdf.inputs["Alpha"])

    def kit(colors):
        base, rcol, gcol, bmode = colors

        def build(nt, attr, bsdf):
            sep = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(attr.outputs["Color"], sep.inputs["Color"])
            m1 = mix(nt, base, rcol, sep.outputs["Red"])
            m2 = mix(nt, m1.outputs["Result"], gcol, sep.outputs["Green"])
            out = m2
            if bmode == "fold":
                sh = nt.nodes.new("ShaderNodeMapRange")
                sh.inputs["To Min"].default_value = 0.72
                sh.inputs["To Max"].default_value = 1.12
                nt.links.new(sep.outputs["Blue"], sh.inputs["Value"])
                out = mix(nt, m2.outputs["Result"], (1.0, 1.0, 1.0), 1.0)
                out.blend_type = "MULTIPLY"
                rgb = nt.nodes.new("ShaderNodeCombineColor")
                for ch in ("Red", "Green", "Blue"):
                    nt.links.new(sh.outputs["Result"], rgb.inputs[ch])
                nt.links.new(rgb.outputs["Color"], out.inputs["B"])
            elif bmode == "laces":
                out = mix(nt, m2.outputs["Result"], (0.85, 0.85, 0.85), sep.outputs["Blue"])
            nt.links.new(out.outputs["Result"], bsdf.inputs["Base Color"])
        return build

    if "Piel" in bpy.data.materials:
        with_attr(bpy.data.materials["Piel"], skin)
    if "OjoMat" in bpy.data.materials:
        with_attr(bpy.data.materials["OjoMat"], eye)
    if "Pelo" in bpy.data.materials:
        with_attr(bpy.data.materials["Pelo"], hair)
    for name, colors in PREVIEW_COLORS.items():
        if name in bpy.data.materials:
            with_attr(bpy.data.materials[name], kit(colors))


def setup_preview_scene():
    preview_materials()
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 640
    scene.render.resolution_y = 800
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.58, 0.62, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world
    sun = link(bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN")))
    sun.data.energy = 3.5
    sun.rotation_euler = Euler((math.radians(50), 0, math.radians(-30)), "XYZ")
    fill = link(bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "AREA")))
    fill.data.energy = 120
    fill.data.size = 2.0
    fill.location = (1.5, -2.5, 1.8)
    fill.rotation_euler = Euler((math.radians(65), 0, math.radians(30)), "XYZ")
    cam = link(bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")))
    scene.camera = cam
    return cam


def render_view(cam, name, location, target, lens=50, res=(640, 800)):
    scene.render.resolution_x, scene.render.resolution_y = res
    cam.location = Vector(location)
    direction = Vector(target) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    scene.render.filepath = os.path.join(PREVIEW_DIR, name + ".png")
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- construcción
def make_materials():
    return {
        "Piel": mat("Piel", (0.80, 0.60, 0.45), 0.55),
        "OjoMat": mat("OjoMat", (0.95, 0.95, 0.95), 0.2),
        "Pelo": mat("Pelo", (0.07, 0.045, 0.03), 0.6),
        "Camiseta": mat("Camiseta", (0.42, 0.66, 0.88), 0.8),
        "Pantalon": mat("Pantalon", (0.05, 0.06, 0.10), 0.8),
        "Medias": mat("Medias", (0.95, 0.95, 0.95), 0.85),
        "Botas": mat("Botas", (0.03, 0.03, 0.035), 0.35),
        "Guantes": mat("Guantes", (0.2, 0.75, 0.3), 0.7),
    }


def build_character():
    m = make_materials()
    arm = build_armature()
    body = build_body()
    body.name = body.data.name = "Cuerpo"
    body.data.materials.append(m["Piel"])
    set_color_attribute(body, "Col", lambda co: (1.0, 1.0, 1.0, 1.0))
    head, eyes, brows, hairs = build_head_parts(m, body)
    shorts = build_shorts(body, m["Pantalon"])
    shirt = build_shirt(body, shorts, m["Camiseta"])
    socks = build_socks(body, m["Medias"])
    boots = build_boots(body, m["Botas"])
    gloves = build_gloves(body, m["Guantes"])
    parts = {"rig": arm, "body": body, "head": head, "eyes": eyes, "brows": brows, "hairs": hairs,
             "shirt": shirt, "shorts": shorts, "socks": socks, "boots": boots, "gloves": gloves,
             }
    return parts


def build_head_parts(m, body):
    """Cabeza con su color de piel, ojos, cejas, peinados y vello facial, todos con los rasgos del rostro."""
    head, _ears = build_head(m["Piel"], body)
    head.name = head.data.name = "Cabeza"
    set_color_attribute(head, "Col", head_tint)
    eyes = build_eyes(head, m["OjoMat"])
    brows = build_brows(head, m["Pelo"])
    hairs = build_hair_styles(head, m["Pelo"])
    # El pelo sigue los rasgos de la cara y del cráneo, no el de las orejas (si no, se levantaría con ellas).
    kd_head = kd_from(head, lambda co: ear_weight(co) < 0.05)
    for o in hairs + [brows]:
        follow_shape_keys(o, head, kd_head)
    follow_eyes(eyes, head)
    return head, eyes, brows, hairs


def show_only(objs, visible):
    for o in objs:
        o.hide_render = o not in visible


def set_face_key(name, value):
    for o in bpy.data.objects:
        if o.type == "MESH" and o.data.shape_keys and name in o.data.shape_keys.key_blocks:
            o.data.shape_keys.key_blocks[name].value = value


def export_glb(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in bpy.context.view_layer.objects:
        o.select_set(o.type in ("MESH", "ARMATURE"))
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    kwargs = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=False, export_yup=True,
                  export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=1,
                  export_skins=True, export_def_bones=False, export_influence_nb=4, export_morph=True, export_morph_normal=True,
                  export_texcoords=True, export_normals=True, export_tangents=False, export_materials="EXPORT",
                  export_optimize_animation_size=False, export_reset_pose_bones=True, export_anim_single_armature=True,
                  export_extras=False, export_cameras=False, export_lights=False)
    if "export_vertex_color" in props:
        kwargs["export_vertex_color"] = "ACTIVE"
    if "export_all_vertex_colors" in props:
        kwargs["export_all_vertex_colors"] = False
    if "export_colors" in props:
        kwargs["export_colors"] = True
    missing = [k for k in kwargs if k not in props]
    if missing:
        print("exportador glTF: opciones no disponibles", missing)
    bpy.ops.export_scene.gltf(**{k: v for k, v in kwargs.items() if k in props})
    print("exportado", path, os.path.getsize(path) // 1024, "KB")


def pose_at(arm, action, frame):
    arm.animation_data.action = bpy.data.actions[action]
    if hasattr(arm.animation_data, "action_suitable_slots") and arm.animation_data.action_slot is None:
        slots = arm.animation_data.action_suitable_slots
        if slots:
            arm.animation_data.action_slot = slots[0]
    scene.frame_set(frame)


def main():
    parts = build_character()
    body, head, arm = parts["body"], parts["head"], parts["rig"]
    rig_character(parts)
    hide_covered_body(body)
    reproportion(parts)
    only = None
    for a in ARGS:
        if a.startswith("anims="):
            only = set(a.split("=", 1)[1].split(","))
    lib = bake_animations(arm, only)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    total = 0
    for o in meshes:
        total += len(o.data.vertices)
        print("%-22s caras=%6d vértices=%6d shape keys=%d" % (o.name, len(o.data.polygons), len(o.data.vertices),
                                                            len(o.data.shape_keys.key_blocks) - 1 if o.data.shape_keys else 0))
    print("vértices totales", total, "animaciones", len(bpy.data.actions))
    if "noexport" not in ARGS:
        export_glb(os.path.join(OUT_DIR, "footballer.glb"))
    if "blend" in ARGS:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "footballer.blend"))

    if "preview" in ARGS or "poses" in ARGS:
        cam = setup_preview_scene()
        hair = {o.name: o for o in parts["hairs"]}
        base = [o for o in meshes if not (o.name.startswith("Pelo_") or o.name.startswith("Barba_") or o.name == "Guantes")]
        show_only(meshes, base + [hair["Pelo_corto"]])
    # Las cámaras de las vistas previas se escribieron para las medidas de referencia.
    dz = head_map(Vector((0, EYE_Y, EYE_Z))).z - EYE_Z   # la cara baja con las proporciones nuevas
    bz = HIPS_NEW_Z - HIPS_REF_Z

    def up(p, d):
        return (p[0], p[1], p[2] + d)

    if "poses" in ARGS:
        shots = [("sprint_loop", 3), ("sprint_loop", 13), ("jog_loop", 5), ("walk_loop", 4), ("kick_shot_R", 4), ("kick_shot_R", 7),
                 ("kick_shot_R", 11), ("kick_pass_R", 6), ("header", 9), ("tackle_R", 8), ("gk_dive_L", 14), ("gk_idle_loop", 0),
                 ("gk_catch", 12), ("throw_in", 8), ("celebrate_loop", 8), ("celebrate_arms_loop", 10), ("idle_loop", 0), ("stumble", 6)]
        for name, f in shots:
            if name not in bpy.data.actions:
                continue
            pose_at(arm, name, f)
            render_view(cam, "pose_%s_%02d" % (name, f), up((3.2, -3.0, 1.3), bz), up((0, 0, 0.85), bz), lens=55, res=(400, 500))
        arm.animation_data.action = None
        for pb in arm.pose.bones:  # sin acción, la última pose se queda puesta: volver a la de reposo
            pb.rotation_quaternion = Quaternion()
            pb.location = Vector()
        scene.frame_set(0)
    if "preview" in ARGS:
        render_view(cam, "cuerpo_frente", up((0, -4.2, 1.0), bz), up((0, 0, 0.92), bz), lens=60)
        render_view(cam, "cuerpo_lado", up((4.2, 0, 1.0), bz), up((0, 0, 0.92), bz), lens=60)
        render_view(cam, "cuerpo_espalda", up((0.8, 4.1, 1.3), bz), up((0, 0, 0.92), bz), lens=60)
        render_view(cam, "torso", up((1.0, -1.9, 1.45), bz), up((0, 0, 1.2), bz), lens=60)
        render_view(cam, "piernas", (0.9, -1.6, 0.4), (0.0, 0.0, 0.35), lens=60)
        render_view(cam, "cara_frente", up((0, -0.75, 1.69), dz), up((0, 0, 1.68), dz), lens=85, res=(600, 600))
        render_view(cam, "cara_tres_cuartos", up((0.5, -0.55, 1.71), dz), up((0, 0, 1.68), dz), lens=85, res=(600, 600))
        variants = [
            ("var_peinado_barba", "Pelo_peinado", "Barba_barba", {"mandibula_ancha": 0.6}),
            ("var_rizado", "Pelo_rizado", None, {"nariz_grande": 0.8, "labios_gruesos": 0.7}),
            ("var_melena_perilla", "Pelo_melena", "Barba_perilla", {"cara_alargada": 0.7, "nariz_fina": 0.8}),
            ("var_rapado_barba_corta", "Pelo_rapado", "Barba_barba_corta", {"menton_marcado": 0.8, "cejas_prominentes": 0.7}),
            ("var_cresta_bigote", "Pelo_cresta", "Barba_bigote", {"cara_redonda": 0.8, "nariz_chata": 0.7}),
            ("var_coleta", "Pelo_coleta", None, {"pomulos_altos": 0.9, "orejas_grandes": 0.6}),
        ]
        for name, hair_name, beard, keys in variants:
            vis = base + [hair[hair_name]] + ([hair[beard]] if beard else [])
            show_only(meshes, vis)
            for k, v in keys.items():
                set_face_key(k, v)
            render_view(cam, name, up((0.42, -0.62, 1.72), dz), up((0, 0, 1.675), dz), lens=85, res=(480, 480))
            for k in keys:
                set_face_key(k, 0.0)
        show_only(meshes, base + [hair["Pelo_corto"], bpy.data.objects["Guantes"]])
        render_view(cam, "guantes", up((1.1, -1.0, 0.95), bz), up((0.55, 0.0, 0.95), bz), lens=70, res=(500, 500))


main()
