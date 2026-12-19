"""Extrae la cabeza base realista del paquete «Human Base Meshes» de Blender a un archivo de datos.

El paquete (Blender Studio, licencia CC0 1.0, dominio público) se descarga de
  https://download.blender.org/demo/asset-bundles/human-base-meshes/
Se usa la malla «GEO-head_animation_realistic» (topología pensada para animación) a nivel
base, sin hombros, y los centros de sus globos oculares. build_footballer.py la encaja en
el esqueleto del futbolista y le añade los rasgos variables.

Uso, desde la carpeta football-legacy:
  blender -b --disable-autoexec --python tools/blender/extract_head.py -- RUTA/human_base_meshes_bundle.blend
Escribe tools/blender/data/cabeza_base.json.
"""
import bpy, bmesh, json, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "data", "cabeza_base.json")
HEAD = "GEO-head_animation_realistic"
CUT_BELOW_EYES = 0.25   # se descarta lo que queda más de 25 cm por debajo de los ojos (hombros)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if not args:
    sys.exit("falta la ruta a human_base_meshes_bundle.blend")
names = [HEAD, HEAD + ".sclera.L", HEAD + ".sclera.R"]
with bpy.data.libraries.load(args[0], link=False) as (src, dst):
    dst.objects = list(names)
for o in dst.objects:
    bpy.context.scene.collection.objects.link(o)
bpy.context.view_layer.update()
head = bpy.data.objects[HEAD]
eye_l = bpy.data.objects[HEAD + ".sclera.L"]
eye_r = bpy.data.objects[HEAD + ".sclera.R"]
M = head.matrix_world
mid = (eye_l.matrix_world.translation + eye_r.matrix_world.translation) / 2

bm = bmesh.new()
bm.from_mesh(head.data)          # nivel base: el modificador Multires no se aplica
bm.transform(M)
bm.verts.ensure_lookup_table()
cut = mid.z - CUT_BELOW_EYES
doomed = [f for f in bm.faces if min(v.co.z for v in f.verts) < cut]
bmesh.ops.delete(bm, geom=doomed, context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
bm.verts.ensure_lookup_table()
bm.verts.index_update()

# Centra en x y simetriza: cada vértice con su espejo (o sobre el plano medio).
for v in bm.verts:
    v.co.x -= mid.x
from mathutils import kdtree
kd = kdtree.KDTree(len(bm.verts))
for v in bm.verts:
    kd.insert(v.co, v.index)
kd.balance()
worst = 0.0
new = {}
for v in bm.verts:
    m = Vector((-v.co.x, v.co.y, v.co.z))
    co, idx, dist = kd.find(m)
    worst = max(worst, dist)
    if dist < 0.002:
        o = bm.verts[idx].co
        new[v.index] = Vector(((v.co.x - o.x) / 2, (v.co.y + o.y) / 2, (v.co.z + o.z) / 2))
for i, co in new.items():
    bm.verts[i].co = co
print("asimetría máxima corregida: %.5f m" % worst)

verts = [round(c, 5) for v in bm.verts for c in v.co]
faces = [[v.index for v in f.verts] for f in bm.faces]
radius = max(eye_l.dimensions) / 2
eyes = {side: [round(c, 5) for c in (o.matrix_world.translation - Vector((mid.x, 0, 0)))] for side, o in (("L", eye_l), ("R", eye_r))}
data = {
    "fuente": "Blender Studio, Human Base Meshes v1.4.1, objeto %s (nivel base, sin hombros)" % HEAD,
    "licencia": "CC0 1.0 (dominio público)",
    "verts": verts,
    "faces": faces,
    "ojos": eyes,
    "radio_ojo": round(radius, 5),
}
os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w") as fh:
    json.dump(data, fh, separators=(",", ":"))
print("escrito", OUT, len(bm.verts), "vértices", len(faces), "caras", os.path.getsize(OUT) // 1024, "KB")
