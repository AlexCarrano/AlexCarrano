extends RefCounted
class_name StandGeometry

# Mallas del estadio. Una «sección» es el borde delantero de una grada a ras de suelo: una
# polilínea en el plano XZ con la normal hacia fuera del campo y el parámetro t (metros sobre
# ese borde). Cada fila sale de desplazar el borde a lo largo de la normal, así una misma
# descripción sirve para tribunas rectas, esquinas curvas y anillos completos.
#
# Una grada (tier) se describe con un diccionario:
#   d0, y0       desplazamiento y altura de la primera huella
#   rows         número de filas
#   depth, rise  fondo y altura de cada escalón
#   front_h      altura del antepecho sobre la primera huella
#   front_base   altura a la que empieza el muro delantero (0 = desde el suelo)
#   soffit_to    para gradas elevadas: hasta dónde llega el techo plano que hay debajo
#   back_h       altura del muro trasero sobre la última fila
#   back_dark    el muro trasero es la boca oscura de un vestíbulo
#   exterior     cerrar la grada por detrás con una fachada hasta el suelo
#   led          la cara del antepecho es una pantalla LED

const SEAT_PITCH := 0.55
const PARAPET := 0.25
const BACK_WALL := 0.3

# Acumulador de geometría: vértices con normal, UV, UV2 y color, y triángulos orientados.
class Buf extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()

	func is_empty() -> bool:
		return v.is_empty()

	func _vert(p: Vector3, nrm: Vector3, t: Vector2, t2: Vector2, c: Color) -> int:
		v.append(p)
		n.append(nrm)
		uv.append(t)
		uv2.append(t2)
		col.append(c)
		return v.size() - 1

	# Cuadrilátero con las esquinas en orden alrededor del borde. Godot dibuja las caras cuyos
	# vértices se ven en sentido horario: se ordenan según hacia dónde apuntan las normales.
	func quad(p: Array, nrm: Array, t: Array, t2: Array, c: Color) -> void:
		var i0 := _vert(p[0], nrm[0], t[0], t2[0], c)
		var i1 := _vert(p[1], nrm[1], t[1], t2[1], c)
		var i2 := _vert(p[2], nrm[2], t[2], t2[2], c)
		var i3 := _vert(p[3], nrm[3], t[3], t2[3], c)
		var facing: Vector3 = nrm[0] + nrm[1] + nrm[2] + nrm[3]
		var a: Vector3 = p[0]
		var b: Vector3 = p[1]
		var c2: Vector3 = p[2]
		var d: Vector3 = p[3]
		var cross: Vector3 = (b - a).cross(c2 - a) + (c2 - a).cross(d - a)
		if cross.dot(facing) > 0.0:
			idx.append_array([i0, i2, i1, i0, i3, i2])
		else:
			idx.append_array([i0, i1, i2, i0, i2, i3])

	# Cuadrilátero plano de una sola normal (lo más habitual).
	func flat(a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3, t := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], c2 := Color.WHITE) -> void:
		quad([a, b, c, d], [nrm, nrm, nrm, nrm], t, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], c2)

	# Polígono plano (puede ser cóncavo) dado en 2D y su colocación en 3D.
	func polygon(pts2: PackedVector2Array, pts3: PackedVector3Array, nrm: Vector3) -> void:
		var tri := Geometry2D.triangulate_polygon(pts2)
		if tri.is_empty():
			return
		var base := v.size()
		for i in pts3.size():
			_vert(pts3[i], nrm, pts2[i], Vector2.ZERO, Color.WHITE)
		for k in range(0, tri.size(), 3):
			var a := pts3[tri[k]]
			var cross := (pts3[tri[k + 1]] - a).cross(pts3[tri[k + 2]] - a)
			if cross.dot(nrm) > 0.0:
				idx.append_array([base + tri[k], base + tri[k + 2], base + tri[k + 1]])
			else:
				idx.append_array([base + tri[k], base + tri[k + 1], base + tri[k + 2]])

	# Caja alineada con una base (ejes x, y, z ya escalados a la mitad del tamaño).
	func box(center: Vector3, ax: Vector3, ay: Vector3, az: Vector3, color := Color.WHITE) -> void:
		var faces := [[ax, ay, az], [-ax, ay, -az], [az, ay, -ax], [-az, ay, ax], [ay, -az, ax], [-ay, az, ax]]
		for f: Array in faces:
			var nrm: Vector3 = (f[0] as Vector3).normalized()
			var c: Vector3 = center + f[0]
			var u: Vector3 = f[2]
			var w: Vector3 = f[1]
			flat(c - u - w, c + u - w, c + u + w, c - u + w, nrm, [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], color)

	func commit(mesh: ArrayMesh, mat: Material) -> void:
		if v.is_empty():
			return
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

# ---------------------------------------------------------------- secciones

# Tramo recto. Se recorre de izquierda a derecha según se mira desde el campo, igual que el
# anillo, para que los anuncios de los antepechos se lean bien.
static func straight(a: Vector2, b: Vector2, tag := "") -> Dictionary:
	var dir := (b - a).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	if nrm.dot((a + b) * 0.5) < 0.0:
		nrm = -nrm
	if dir.dot(Vector2(-nrm.y, nrm.x)) < 0.0:
		var tmp := a
		a = b
		b = tmp
	var length := a.distance_to(b)
	var steps := maxi(1, int(ceil(length / 12.0)))
	var pts := PackedVector2Array()
	var nrms := PackedVector2Array()
	var t := PackedFloat32Array()
	for i in steps + 1:
		var f := float(i) / steps
		pts.append(a.lerp(b, f))
		nrms.append(nrm)
		t.append(length * f)
	return {"pts": pts, "nrm": nrms, "t": t, "tag": tag}

static func arc(center: Vector2, radius: float, a0: float, a1: float, tag := "") -> Dictionary:
	var steps := maxi(2, int(ceil(absf(a1 - a0) * radius / 3.0)))
	var pts := PackedVector2Array()
	var nrms := PackedVector2Array()
	var t := PackedFloat32Array()
	for i in steps + 1:
		var th := lerpf(a0, a1, float(i) / steps)
		var nn := Vector2(cos(th), sin(th))
		pts.append(center + nn * radius)
		nrms.append(nn)
		t.append(absf(th - a0) * radius)
	return {"pts": pts, "nrm": nrms, "t": t, "tag": tag}

# Anillo: rectángulo de semiejes (hx, hz) con las esquinas redondeadas de radio r. Con r = hz
# sale la forma de un estadio olímpico (rectas laterales y fondos semicirculares).
static func ring(hx: float, hz: float, r: float) -> Array:
	var ix := hx - r
	var iz := hz - r
	var out := []
	if ix > 0.01:
		out.append(straight(Vector2(-ix, -hz), Vector2(ix, -hz), "far"))
	out.append(arc(Vector2(ix, -iz), r, -PI / 2.0, 0.0, "corner_fe"))
	if iz > 0.01:
		out.append(straight(Vector2(hx, -iz), Vector2(hx, iz), "east"))
	out.append(arc(Vector2(ix, iz), r, 0.0, PI / 2.0, "corner_ne"))
	if ix > 0.01:
		out.append(straight(Vector2(ix, hz), Vector2(-ix, hz), "near"))
	out.append(arc(Vector2(-ix, iz), r, PI / 2.0, PI, "corner_nw"))
	if iz > 0.01:
		out.append(straight(Vector2(-hx, iz), Vector2(-hx, -iz), "west"))
	out.append(arc(Vector2(-ix, -iz), r, PI, PI * 1.5, "corner_fw"))
	return out

static func offset(sec: Dictionary, d: float) -> PackedVector2Array:
	var pts: PackedVector2Array = sec["pts"]
	var nrm: PackedVector2Array = sec["nrm"]
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = pts[i] + nrm[i] * d
	return out

static func lengths(p: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(p.size())
	out[0] = 0.0
	for i in range(1, p.size()):
		out[i] = out[i - 1] + p[i].distance_to(p[i - 1])
	return out

static func v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

static func n3(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.0, p.y)

static func tier_top(tier: Dictionary) -> float:
	return float(tier["y0"]) + (int(tier["rows"]) - 1) * float(tier["rise"])

static func tier_end(tier: Dictionary) -> float:
	return float(tier["d0"]) + int(tier["rows"]) * float(tier["depth"])

# ---------------------------------------------------------------- gradas

# Huellas y contrahuellas van a `seats` (shader de asientos); la cara del antepecho a `front`
# (o a `led` si es pantalla); remates, muros, techos inferiores, fachadas y tapas a `walls`; las
# bocas de los vestíbulos a `dark`.
static func build_tier(sec: Dictionary, tier: Dictionary, seats: Buf, walls: Buf, front_buf: Buf, dark: Buf, led: Buf, caps: bool) -> void:
	var d0: float = tier["d0"]
	var y0: float = tier["y0"]
	var rows: int = tier["rows"]
	var depth: float = tier["depth"]
	var rise: float = tier["rise"]
	var front_h: float = tier.get("front_h", 1.0)
	var front_base: float = tier.get("front_base", 0.0)
	var back_h: float = tier.get("back_h", 2.5)
	var base_t: PackedFloat32Array = sec["t"]
	var nrm: PackedVector2Array = sec["nrm"]
	var count := base_t.size()
	var prev_s := PackedFloat32Array()
	for k in rows:
		var df := d0 + k * depth
		var y := y0 + k * rise
		var front := offset(sec, df)
		var back := offset(sec, df + depth)
		var s := lengths(offset(sec, df + depth * 0.5))
		for i in count - 1:
			var dt := maxf(base_t[i + 1] - base_t[i], 0.001)
			var scale := (s[i + 1] - s[i]) / dt
			var u2a := Vector2(base_t[i], k + 0.5)
			var u2b := Vector2(base_t[i + 1], k + 0.5)
			seats.quad(
				[v3(front[i], y), v3(front[i + 1], y), v3(back[i + 1], y), v3(back[i], y)],
				[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP],
				[Vector2(s[i], 0.0), Vector2(s[i + 1], 0.0), Vector2(s[i + 1], 1.0), Vector2(s[i], 1.0)],
				[u2a, u2b, u2b, u2a], Color(1.0, clampf(scale / 4.0, 0.0, 1.0), 0.0, 1.0))
			if k > 0:
				# Contrahuella: en ella se ven los respaldos de la fila anterior.
				var yb := y - rise
				var ps := (prev_s[i + 1] - prev_s[i]) / dt
				var na := -n3(nrm[i])
				var nb := -n3(nrm[i + 1])
				var p2a := Vector2(base_t[i], k - 0.5)
				var p2b := Vector2(base_t[i + 1], k - 0.5)
				seats.quad(
					[v3(front[i], yb), v3(front[i + 1], yb), v3(front[i + 1], y), v3(front[i], y)],
					[na, nb, nb, na],
					[Vector2(prev_s[i], 1.0), Vector2(prev_s[i + 1], 1.0), Vector2(prev_s[i + 1], 2.0), Vector2(prev_s[i], 2.0)],
					[p2a, p2b, p2b, p2a], Color(0.0, clampf(ps / 4.0, 0.0, 1.0), 0.0, 1.0))
		prev_s = s

	# Antepecho delantero.
	var top := y0 + front_h
	var fw := offset(sec, d0 - PARAPET)
	var fb := offset(sec, d0)
	var fs := lengths(fw)
	var led_h: float = minf(tier.get("led_h", 1.0), top - front_base) if tier.get("led", false) else 0.0
	for i in count - 1:
		var na := -n3(nrm[i])
		var nb := -n3(nrm[i + 1])
		if top - led_h > front_base + 0.01:
			front_buf.quad([v3(fw[i], front_base), v3(fw[i + 1], front_base), v3(fw[i + 1], top - led_h), v3(fw[i], top - led_h)],
				[na, nb, nb, na], [Vector2(fs[i], 0), Vector2(fs[i + 1], 0), Vector2(fs[i + 1], 1), Vector2(fs[i], 1)],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)
		if led_h > 0.0:
			led.quad([v3(fw[i], top - led_h), v3(fw[i + 1], top - led_h), v3(fw[i + 1], top), v3(fw[i], top)],
				[na, nb, nb, na], [Vector2(fs[i], 1.0), Vector2(fs[i + 1], 1.0), Vector2(fs[i + 1], 0.0), Vector2(fs[i], 0.0)],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)
		walls.flat(v3(fw[i], top), v3(fw[i + 1], top), v3(fb[i + 1], top), v3(fb[i], top), Vector3.UP)
		walls.quad([v3(fb[i], y0), v3(fb[i + 1], y0), v3(fb[i + 1], top), v3(fb[i], top)],
			[-na, -nb, -nb, -na], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN],
			[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)

	# Techo plano bajo una grada elevada (lo que se ve desde el campo sobre el vestíbulo).
	var d_end := tier_end(tier)
	var soffit_to: float = tier.get("soffit_to", d_end + BACK_WALL)
	if front_base > 0.01:
		var sa := offset(sec, d0 - PARAPET)
		var sb := offset(sec, soffit_to)
		for i in count - 1:
			walls.flat(v3(sa[i], front_base), v3(sa[i + 1], front_base), v3(sb[i + 1], front_base), v3(sb[i], front_base), Vector3.DOWN)

	# Muro trasero, su remate y la fachada exterior.
	var y_top := tier_top(tier)
	var wall_top := y_top + back_h
	var bw := offset(sec, d_end)
	var bx := offset(sec, d_end + BACK_WALL)
	var back_buf := dark if tier.get("back_dark", false) else walls
	for i in count - 1:
		var na := -n3(nrm[i])
		var nb := -n3(nrm[i + 1])
		back_buf.quad([v3(bw[i], y_top), v3(bw[i + 1], y_top), v3(bw[i + 1], wall_top), v3(bw[i], wall_top)],
			[na, nb, nb, na], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN],
			[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)
		walls.flat(v3(bw[i], wall_top), v3(bw[i + 1], wall_top), v3(bx[i + 1], wall_top), v3(bx[i], wall_top), Vector3.UP)
		if tier.get("exterior", false):
			walls.quad([v3(bx[i], 0.0), v3(bx[i + 1], 0.0), v3(bx[i + 1], wall_top), v3(bx[i], wall_top)],
				[-na, -nb, -nb, -na], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)

	if caps:
		var profile := PackedVector2Array()
		profile.append(Vector2(d0 - PARAPET, front_base))
		profile.append(Vector2(d0 - PARAPET, top))
		profile.append(Vector2(d0, top))
		profile.append(Vector2(d0, y0))
		for k in rows:
			profile.append(Vector2(d0 + (k + 1) * depth, y0 + k * rise))
			if k < rows - 1:
				profile.append(Vector2(d0 + (k + 1) * depth, y0 + (k + 1) * rise))
		profile.append(Vector2(d_end, wall_top))
		profile.append(Vector2(d_end + BACK_WALL, wall_top))
		if front_base <= 0.01:
			profile.append(Vector2(d_end + BACK_WALL, 0.0))
		elif soffit_to < d_end:
			profile.append(Vector2(d_end + BACK_WALL, 0.0))
			profile.append(Vector2(soffit_to, 0.0))
			profile.append(Vector2(soffit_to, front_base))
		else:
			profile.append(Vector2(d_end + BACK_WALL, front_base))
		_caps(sec, profile, walls)

# Tapas laterales de una sección recta: el perfil (desplazamiento, altura) en cada extremo.
static func _caps(sec: Dictionary, profile: PackedVector2Array, buf: Buf) -> void:
	var pts: PackedVector2Array = sec["pts"]
	var nrm: PackedVector2Array = sec["nrm"]
	var last := pts.size() - 1
	for end: int in [0, last]:
		var tangent := (pts[1] - pts[0]).normalized() if end == 0 else (pts[last] - pts[last - 1]).normalized()
		var facing := -n3(tangent) if end == 0 else n3(tangent)
		var p3 := PackedVector3Array()
		for q in profile:
			p3.append(v3(pts[end] + nrm[end] * q.x, q.y))
		buf.polygon(profile, p3, facing)

# ---------------------------------------------------------------- cubiertas

# roof: d0, y0 (borde delantero, cara superior), d1, y1 (borde trasero), thick (canto),
# fascia (altura del frente), lamps (fila de focos colgada bajo el frente).
static func build_roof(sec: Dictionary, roof: Dictionary, top_buf: Buf, under: Buf, fascia: Buf, lamps: Buf, caps: bool) -> void:
	var d0: float = roof["d0"]
	var y0: float = roof["y0"]
	var d1: float = roof["d1"]
	var y1: float = roof["y1"]
	var thick: float = roof.get("thick", 1.2)
	var fh: float = roof.get("fascia", 1.8)
	var nrm: PackedVector2Array = sec["nrm"]
	var count := nrm.size()
	var front := offset(sec, d0)
	var back := offset(sec, d1)
	var beam := offset(sec, d0 + 0.8)
	var fs := lengths(front)
	var m := (y1 - y0) / (d1 - d0)
	# La chapa de arriba lleva UV en metros (x a lo largo del frente, y hacia atrás) para el
	# shader de la cubierta.
	var slope_len := Vector2(d1 - d0, y1 - y0).length()
	for i in count - 1:
		var up_a := Vector3(-m * nrm[i].x, 1.0, -m * nrm[i].y).normalized()
		var up_b := Vector3(-m * nrm[i + 1].x, 1.0, -m * nrm[i + 1].y).normalized()
		var uv4 := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
		var z4 := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		top_buf.quad([v3(front[i], y0), v3(front[i + 1], y0), v3(back[i + 1], y1), v3(back[i], y1)], [up_a, up_b, up_b, up_a],
			[Vector2(fs[i], 0.0), Vector2(fs[i + 1], 0.0), Vector2(fs[i + 1], slope_len), Vector2(fs[i], slope_len)], z4, Color.WHITE)
		under.quad([v3(beam[i], y0 - thick), v3(beam[i + 1], y0 - thick), v3(back[i + 1], y1 - thick), v3(back[i], y1 - thick)], [-up_a, -up_b, -up_b, -up_a], uv4, z4, Color.WHITE)
		var na := -n3(nrm[i])
		var nb := -n3(nrm[i + 1])
		fascia.quad([v3(front[i], y0 - fh), v3(front[i + 1], y0 - fh), v3(front[i + 1], y0), v3(front[i], y0)], [na, nb, nb, na],
			[Vector2(fs[i], 1.0), Vector2(fs[i + 1], 1.0), Vector2(fs[i + 1], 0.0), Vector2(fs[i], 0.0)], z4, Color.WHITE)
		fascia.flat(v3(front[i], y0 - fh), v3(front[i + 1], y0 - fh), v3(beam[i + 1], y0 - fh), v3(beam[i], y0 - fh), Vector3.DOWN)
		fascia.quad([v3(beam[i], y0 - fh), v3(beam[i + 1], y0 - fh), v3(beam[i + 1], y0 - thick), v3(beam[i], y0 - thick)], [-na, -nb, -nb, -na], uv4, z4, Color.WHITE)
		top_buf.quad([v3(back[i], y1 - thick), v3(back[i + 1], y1 - thick), v3(back[i + 1], y1), v3(back[i], y1)], [-na, -nb, -nb, -na],
			[Vector2(fs[i], 0.0), Vector2(fs[i + 1], 0.0), Vector2(fs[i + 1], thick), Vector2(fs[i], thick)], z4, Color.WHITE)
	if roof.get("lamps", false):
		# Fila de focos inclinada hacia el campo, colgada bajo el frente de la cubierta.
		var lh: float = roof.get("lamp_h", 1.1)
		var la := offset(sec, d0 + 0.25 + lh * 0.55)
		var lb := offset(sec, d0 + 0.25)
		var ls := lengths(la)
		var spacing: float = roof.get("lamp_spacing", 1.25)
		for i in count - 1:
			var ya := y0 - fh - lh
			var yb := y0 - fh
			var e1 := v3(la[i + 1], ya) - v3(la[i], ya)
			var e2 := v3(lb[i], yb) - v3(la[i], ya)
			var nn := e1.cross(e2).normalized()
			if nn.dot(-n3(nrm[i])) < 0.0:
				nn = -nn
			lamps.quad([v3(la[i], ya), v3(la[i + 1], ya), v3(lb[i + 1], yb), v3(lb[i], yb)], [nn, nn, nn, nn],
				[Vector2(ls[i] / spacing, 1.0), Vector2(ls[i + 1] / spacing, 1.0), Vector2(ls[i + 1] / spacing, 0.0), Vector2(ls[i] / spacing, 0.0)],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)
	if caps:
		var profile := PackedVector2Array([Vector2(d0, y0 - fh), Vector2(d0, y0), Vector2(d1, y1), Vector2(d1, y1 - thick), Vector2(d0 + 0.8, y0 - thick), Vector2(d0 + 0.8, y0 - fh)])
		_caps(sec, profile, fascia)

# Pilares: a lo largo de la sección, cada `spacing` metros, en el desplazamiento d.
static func columns(sec: Dictionary, d: float, y_from: float, y_to: float, spacing: float, half_w: float, buf: Buf) -> void:
	var pts := offset(sec, d)
	var nrm: PackedVector2Array = sec["nrm"]
	var s := lengths(pts)
	var total := s[s.size() - 1]
	var count := maxi(2, int(round(total / spacing)) + 1)
	var i := 0
	for c in count:
		var sc := total * float(c) / (count - 1)
		while i < pts.size() - 2 and s[i + 1] < sc:
			i += 1
		var f := clampf((sc - s[i]) / maxf(s[i + 1] - s[i], 0.001), 0.0, 1.0)
		var p := pts[i].lerp(pts[i + 1], f)
		var nn := n3(nrm[i].lerp(nrm[i + 1], f).normalized())
		var tangent := Vector3.UP.cross(nn).normalized()
		var hy := (y_to - y_from) * 0.5
		buf.box(v3(p, y_from + hy), tangent * half_w, Vector3.UP * hy, nn * half_w)

# ---------------------------------------------------------------- público

# Asientos ocupados de una grada. Por cada espectador devuelve seis valores: x, y, z (base de
# la figura), nx, nz (mirando al campo) y la fracción a lo largo de la sección.
static func tier_seats(sec: Dictionary, tier: Dictionary, seat_cfg: Dictionary, attendance: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var d0: float = tier["d0"]
	var y0: float = tier["y0"]
	var rows: int = tier["rows"]
	var depth: float = tier["depth"]
	var rise: float = tier["rise"]
	var standing: bool = tier.get("terrace", false)
	var base_t: PackedFloat32Array = sec["t"]
	var nrm: PackedVector2Array = sec["nrm"]
	var total_t := base_t[base_t.size() - 1]
	var period: float = seat_cfg.get("aisle_period", 16.0)
	var block_bias := {}
	for k in rows:
		var dseat := d0 + k * depth + depth * (0.62 if not standing else 0.5)
		var pts := offset(sec, dseat)
		var s := lengths(pts)
		var total := s[s.size() - 1]
		var pitch := SEAT_PITCH if not standing else 0.62
		var n_seats := int(total / pitch)
		var i := 0
		for j in n_seats:
			var sj := (j + 0.5) * pitch
			while i < pts.size() - 2 and s[i + 1] < sj:
				i += 1
			var f := clampf((sj - s[i]) / maxf(s[i + 1] - s[i], 0.001), 0.0, 1.0)
			var t := lerpf(base_t[i], base_t[i + 1], f)
			var scale := (s[i + 1] - s[i]) / maxf(base_t[i + 1] - base_t[i], 0.001)
			if not standing and in_aisle(t, scale, k, seat_cfg):
				continue
			# La asistencia varía por bloques: unos casi llenos y otros con huecos.
			var block := int(floor(t / period))
			if not block_bias.has(block):
				block_bias[block] = rng.randf_range(-0.22, 0.22)
			var local := clampf(attendance + float(block_bias[block]) * (1.0 - attendance) * 2.2, 0.0, 1.0)
			if rng.randf() > local:
				continue
			var p := pts[i].lerp(pts[i + 1], f)
			var nn := nrm[i].lerp(nrm[i + 1], f).normalized()
			if standing:
				p += Vector2(-nn.y, nn.x) * rng.randf_range(-0.12, 0.12)
			out.append_array([p.x, y0 + k * rise, p.y, -nn.x, -nn.y, t / maxf(total_t, 0.001)])
	return out

# Misma regla de pasillos y bocas que dibuja seats.gdshader.
static func in_aisle(t: float, scale: float, row: int, cfg: Dictionary) -> bool:
	var period: float = cfg.get("aisle_period", 16.0)
	var width: float = cfg.get("aisle_width", 1.2)
	var half_p := period * 0.5
	var from_aisle := absf(fposmod(t + half_p, period) - half_p) * scale
	if from_aisle < width * 0.5 + 0.15:
		return true
	var vom: float = cfg.get("vomitory_row", -10.0)
	if vom >= 0.0 and row >= vom and row < vom + 3.0:
		var aisle_id := floorf((t + half_p) / period)
		if fposmod(aisle_id, 2.0) < 1.0 and from_aisle < 2.1:
			return true
	return false

# ---------------------------------------------------------------- vallas

# Valla recta de a a b mirando al campo. La cara va a `face` (UV.x = metros, UV.y = 0 arriba),
# el resto del mueble a `frame`. s0 desplaza los anuncios para que cada tramo empiece distinto.
static func board(a: Vector2, b: Vector2, height: float, s0: float, face: Buf, frame: Buf) -> void:
	var dir := (b - a).normalized()
	var out_n := Vector2(-dir.y, dir.x)
	if out_n.dot((a + b) * 0.5) < 0.0:
		out_n = -out_n
	if dir.dot(Vector2(-out_n.y, out_n.x)) < 0.0:
		var tmp := a
		a = b
		b = tmp
		dir = -dir
	var lean := out_n * 0.12
	var base := 0.03
	var length := a.distance_to(b)
	var fn := (-n3(out_n) * height + Vector3.UP * 0.12).normalized()
	face.quad([v3(a, base), v3(b, base), v3(b + lean, base + height), v3(a + lean, base + height)], [fn, fn, fn, fn],
		[Vector2(s0, 1.0), Vector2(s0 + length, 1.0), Vector2(s0 + length, 0.0), Vector2(s0, 0.0)],
		[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Color.WHITE)
	var back_a := a + out_n * 0.35
	var back_b := b + out_n * 0.35
	frame.flat(v3(back_a, 0.0), v3(back_b, 0.0), v3(back_b, base + height), v3(back_a, base + height), n3(out_n))
	frame.flat(v3(a + lean, base + height), v3(b + lean, base + height), v3(back_b, base + height), v3(back_a, base + height), Vector3.UP)
	for end: Array in [[a, back_a, -dir], [b, back_b, dir]]:
		var p: Vector2 = end[0]
		var q: Vector2 = end[1]
		var nn := n3(end[2])
		frame.flat(v3(p, 0.0), v3(q, 0.0), v3(q, base + height), v3(p + lean, base + height), nn)
