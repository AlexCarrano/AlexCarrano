"""Animación de la isla flotante: da una vuelta completa, en bucle, mientras flota.

Uso, desde la carpeta del repositorio:
  blender -b --python blender-test/animacion.py               # vídeo completo
  blender -b --python blender-test/animacion.py -- prueba     # 4 fotogramas rápidos para revisar el encuadre
  blender -b --python blender-test/animacion.py -- continuar  # retoma un render interrumpido
Tras "--" también se puede indicar la carpeta donde guardar los fotogramas.

Abre isla.blend (lo crea isla.py), añade la animación, renderiza los fotogramas en PNG
y los une en isla_girando.mp4 con ffmpeg.
Ejecutado desde Blender con interfaz, solo prepara la animación: se ve con Reproducir.
"""
import bpy, math, os, sys, glob, shutil, subprocess, tempfile

# ---------- ajustes ----------
FPS = 24
SEGUNDOS = 8                     # lo que tarda una vuelta completa
FLOTACION = 0.12                 # cuánto sube y baja (0 = no flota)
OSCILACIONES = 2                 # veces que sube y baja en cada vuelta
BRILLO_CRISTALES = (0.5, 1.5)    # brillo mínimo y máximo (iguales = sin pulso)
MUESTRAS = 48                    # calidad del render (más = menos ruido, más lento)
DISTANCIA_FOCAL = 32             # mm de la cámara (menor = se ve más alejada)

OUT = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PRUEBA = "prueba" in args
CONTINUAR = "continuar" in args
carpeta = [a for a in args if a not in ("prueba", "continuar")]
FOTOGRAMAS = carpeta[0] if carpeta else os.path.join(
    tempfile.gettempdir(), "isla_prueba" if PRUEBA else "isla_fotogramas")
VIDEO = os.path.join(OUT, "isla_girando.mp4")

if "IslaFlotante" not in bpy.data.objects:
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "isla.blend"))

scene = bpy.context.scene
root = bpy.data.objects["IslaFlotante"]
N = FPS * SEGUNDOS
scene.render.fps = FPS
scene.frame_start, scene.frame_end = 1, N
scene.camera.data.lens = DISTANCIA_FOCAL

# ---------- animación ----------
def curva(id_data, ruta, indice=0):
    """Curva de animación de una propiedad (vale para Blender 4.4+ y versiones anteriores)."""
    anim = id_data.animation_data
    try:
        from bpy_extras.anim_utils import action_get_channelbag_for_slot
        canales = action_get_channelbag_for_slot(anim.action, anim.action_slot).fcurves
    except ImportError:
        canales = anim.action.fcurves
    return canales.find(ruta, index=indice)


# Giro a velocidad constante: 0° en el fotograma 1 y 360° en el N+1, que equivale al 1
# (bucle sin salto). La interpolación lineal se fija a mano: keyframe_insert crea curvas
# Bézier, que frenarían la isla al principio y al final de cada vuelta.
root.rotation_euler.z = 0.0
root.keyframe_insert("rotation_euler", index=2, frame=1)
root.rotation_euler.z = 2 * math.pi
root.keyframe_insert("rotation_euler", index=2, frame=N + 1)
giro = curva(root, "rotation_euler", 2)
for punto in giro.keyframe_points:
    punto.interpolation = "LINEAR"
giro.extrapolation = "LINEAR"           # si se alarga la animación, sigue girando

# Flotación y pulso de brillo: curvas suaves entre los extremos, que también cierran el bucle
emision = bpy.data.materials["Cristal"].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"]
for k in range(2 * OSCILACIONES + 1):
    f = 1 + k * N / (2 * OSCILACIONES)
    arriba = k % 2 == 0
    root.location.z = FLOTACION if arriba else -FLOTACION
    root.keyframe_insert("location", index=2, frame=f)
    emision.default_value = BRILLO_CRISTALES[1] if arriba else BRILLO_CRISTALES[0]
    emision.keyframe_insert("default_value", frame=f)
scene.frame_set(1)


# ---------- render ----------
def renderizar():
    r = scene.render
    os.makedirs(FOTOGRAMAS, exist_ok=True)
    if not CONTINUAR:                    # empezar de cero: borrar fotogramas viejos
        for viejo in glob.glob(os.path.join(FOTOGRAMAS, "fotograma_*.png")):
            os.remove(viejo)
    r.filepath = os.path.join(FOTOGRAMAS, "fotograma_####")
    r.image_settings.file_format = "PNG"
    r.use_overwrite = not CONTINUAR      # al continuar, se salta los que ya existen
    r.use_placeholder = False
    r.use_persistent_data = True         # reutiliza datos entre fotogramas: más rápido
    scene.cycles.samples = 16 if PRUEBA else MUESTRAS
    if PRUEBA:
        r.resolution_percentage = 50
        scene.frame_step = N // 4
    bpy.ops.render.render(animation=True)

    if PRUEBA:
        print("PRUEBA LISTA:", FOTOGRAMAS)
        return
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        print("No se encontró ffmpeg; los fotogramas están en", FOTOGRAMAS)
        return
    subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-framerate", str(FPS), "-start_number", "1",
                    "-i", os.path.join(FOTOGRAMAS, "fotograma_%04d.png"), "-frames:v", str(N),
                    "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p",
                    "-movflags", "+faststart", VIDEO], check=True)
    print("VIDEO LISTO:", VIDEO)


if bpy.app.background:
    renderizar()
