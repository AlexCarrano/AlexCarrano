extends Node3D
class_name Trophy

# Trofeo de la Copa Legacy, de diseño propio y hecho por código: peana octogonal de piedra
# verde con dos filetes dorados, pie, tallo con nudo, copa abierta con un anillo en relieve y
# dos asas en forma de lazo. Mide unos 0,56 m; el origen está en la base.

const HEIGHT := 0.56
const GOLD_SHADER := preload("res://shaders/trophy_gold.gdshader")
const STUDIO := [0.32, 0.45, 0.8]  # reflejo propio del oro según la hora (día, atardecer, noche)

# Perfiles (radio, altura) para girar alrededor del eje Y, de abajo arriba.
const PLINTH := [
	Vector2(0.0, 0.0), Vector2(0.104, 0.0), Vector2(0.104, 0.012), Vector2(0.094, 0.02),
	Vector2(0.094, 0.083), Vector2(0.084, 0.093), Vector2(0.0, 0.093)]
const BODY := [
	Vector2(0.0, 0.093), Vector2(0.074, 0.093), Vector2(0.078, 0.099), Vector2(0.074, 0.107),
	Vector2(0.058, 0.118), Vector2(0.042, 0.132), Vector2(0.03, 0.15), Vector2(0.025, 0.175),
	Vector2(0.024, 0.192), Vector2(0.03, 0.2), Vector2(0.04, 0.208), Vector2(0.042, 0.214),
	Vector2(0.036, 0.222), Vector2(0.026, 0.232), Vector2(0.022, 0.255), Vector2(0.024, 0.275),
	Vector2(0.034, 0.29), Vector2(0.056, 0.306), Vector2(0.08, 0.328), Vector2(0.097, 0.356),
	Vector2(0.108, 0.39), Vector2(0.114, 0.418), Vector2(0.121, 0.424), Vector2(0.122, 0.436),
	Vector2(0.116, 0.442), Vector2(0.118, 0.47), Vector2(0.123, 0.5), Vector2(0.13, 0.526),
	Vector2(0.137, 0.541), Vector2(0.139, 0.551), Vector2(0.133, 0.556), Vector2(0.126, 0.548),
	Vector2(0.118, 0.51), Vector2(0.108, 0.46), Vector2(0.096, 0.41), Vector2(0.074, 0.365),
	Vector2(0.044, 0.335), Vector2(0.0, 0.322)]
const BANDS := [[0.018, 0.028, 0.097], [0.072, 0.081, 0.097]]  # filetes de la peana: y0, y1, radio

static var _meshes := {}

var time_of_day := 0  # 0 día, 1 atardecer, 2 noche (antes de añadirlo a la escena)

func _ready() -> void:
	if _meshes.is_empty():
		_meshes = _build_meshes()
	var gold := ShaderMaterial.new()
	gold.shader = GOLD_SHADER
	gold.set_shader_parameter("studio", float(STUDIO[clampi(time_of_day, 0, 2)]))
	for key: String in ["plinth", "bands", "body", "handles"]:
		var mi := MeshInstance3D.new()
		mi.name = key.capitalize()
		mi.mesh = _meshes[key]
		mi.material_override = _meshes["stone"] if key == "plinth" else gold
		add_child(mi)

static func _build_meshes() -> Dictionary:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.035, 0.15, 0.1)
	stone.roughness = 0.22
	stone.metallic_specular = 0.8
	var bands := ArrayMesh.new()
	for b: Array in BANDS:
		var r := float(b[2])
		var ring := PackedVector2Array([Vector2(r - 0.004, float(b[0])), Vector2(r, float(b[0]) + 0.002),
			Vector2(r, float(b[1]) - 0.002), Vector2(r - 0.004, float(b[1]))])
		_lathe(ring, 8, bands)
	var handles := ArrayMesh.new()
	for side: float in [1.0, -1.0]:
		_handle(side, handles)
	return {
		"plinth": _lathe(PackedVector2Array(PLINTH), 8, null, 0.0),
		"bands": bands,
		"body": _lathe(PackedVector2Array(BODY), 40),
		"handles": handles,
		"stone": stone,
	}

# Superficie de revolución. Las normales se suavizan entre tramos que doblan menos de
# smooth_deg grados; si doblan más, queda una arista viva. Con segments = 8 sale octogonal.
static func _lathe(profile: PackedVector2Array, segments: int, into: ArrayMesh = null, smooth_deg := 42.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	var seg_n: Array[Vector2] = []
	for i in n - 1:
		var d := profile[i + 1] - profile[i]
		seg_n.append(Vector2(d.y, -d.x).normalized())
	var limit := cos(deg_to_rad(smooth_deg))
	for i in n - 1:
		var nb := seg_n[i]
		var nt := seg_n[i]
		if i > 0 and seg_n[i - 1].dot(seg_n[i]) > limit:
			nb = (seg_n[i - 1] + seg_n[i]).normalized()
		if i < n - 2 and seg_n[i + 1].dot(seg_n[i]) > limit:
			nt = (seg_n[i + 1] + seg_n[i]).normalized()
		var flat := segments <= 8
		for j in segments:
			var a0 := TAU * j / segments
			var a1 := TAU * (j + 1) / segments
			var b0 := _ring_point(profile[i], a0)
			var b1 := _ring_point(profile[i], a1)
			var t0 := _ring_point(profile[i + 1], a0)
			var t1 := _ring_point(profile[i + 1], a1)
			# En la peana octogonal cada cara es plana (normal del centro de la cara).
			var am := (a0 + a1) * 0.5
			var nb0 := _ring_normal(nb, am if flat else a0)
			var nb1 := _ring_normal(nb, am if flat else a1)
			var nt0 := _ring_normal(nt, am if flat else a0)
			var nt1 := _ring_normal(nt, am if flat else a1)
			_tri(st, [b0, t1, t0], [nb0, nt1, nt0])
			_tri(st, [b0, b1, t1], [nb0, nb1, nt1])
	return st.commit(into)

static func _ring_point(p: Vector2, a: float) -> Vector3:
	return Vector3(p.x * cos(a), p.y, p.x * sin(a))

static func _ring_normal(n2: Vector2, a: float) -> Vector3:
	return Vector3(n2.x * cos(a), n2.y, n2.x * sin(a)).normalized()

static func _tri(st: SurfaceTool, pts: Array, normals: Array) -> void:
	for k in 3:
		st.set_normal(normals[k])
		st.add_vertex(pts[k])

# Asa: un tubo que sale del borde de la copa, se abre en lazo y vuelve a la panza.
static func _handle(side: float, into: ArrayMesh) -> void:
	var p0 := Vector2(0.118, 0.498)
	var p1 := Vector2(0.245, 0.545)
	var p2 := Vector2(0.255, 0.37)
	var p3 := Vector2(0.098, 0.37)
	var steps := 22
	var around := 10
	var radius := 0.0105
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for s in steps + 1:
		var t := float(s) / steps
		var c := _bezier(p0, p1, p2, p3, t)
		var d := _bezier(p0, p1, p2, p3, minf(1.0, t + 0.01)) - _bezier(p0, p1, p2, p3, maxf(0.0, t - 0.01))
		var tangent := Vector3(d.x * side, d.y, 0.0).normalized()
		var binormal := Vector3(0, 0, 1)
		var normal := binormal.cross(tangent).normalized()
		# Más fina en los extremos, donde se une a la copa.
		var r := radius * (0.75 + 0.25 * sin(t * PI))
		var ring: Array = []
		for k in around:
			var phi := TAU * k / around
			var dir := (normal * cos(phi) + binormal * sin(phi)).normalized()
			ring.append([Vector3(c.x * side, c.y, 0.0) + dir * r, dir])
		rings.append(ring)
	for s in steps:
		for k in around:
			var k1 := (k + 1) % around
			var b0: Array = rings[s][k]
			var b1: Array = rings[s][k1]
			var t0: Array = rings[s + 1][k]
			var t1: Array = rings[s + 1][k1]
			# El marco (normal = binormal × tangente) es directo en los dos lados: mismo sentido.
			_tri(st, [b0[0], t0[0], t1[0]], [b0[1], t0[1], t1[1]])
			_tri(st, [b0[0], t1[0], b1[0]], [b0[1], t1[1], b1[1]])
	st.commit(into)

static func _bezier(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t
