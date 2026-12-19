extends Control
class_name TeamBadge

# Distintivo de un equipo: la bandera de su país si es una selección o, si es un club, un
# escudo dibujado con los colores y el dibujo de su camiseta (no usa escudos reales).

var primary := Color(0.2, 0.3, 0.8)
var secondary := Color.WHITE
var pattern := "plain"
var stripes := 6
var flag: Texture2D = null
var _size_px := 48.0

func _init(size_px := 48.0) -> void:
	_size_px = size_px
	custom_minimum_size = Vector2(size_px * 0.84, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func set_kit(kit: Dictionary) -> void:
	primary = kit.get("primary", primary)
	secondary = kit.get("secondary", secondary)
	pattern = str(kit.get("pattern", "plain"))
	stripes = int(kit.get("stripes", 6))
	queue_redraw()

# Equipo completo: bandera si es una selección; si no, el escudo con los colores del kit.
func set_team(team: Dictionary, kit: Dictionary) -> void:
	set_kit(kit)
	flag = FlagArt.national_texture(team)
	custom_minimum_size = Vector2(_size_px * 1.2, _size_px * 0.8) if flag != null else Vector2(_size_px * 0.84, _size_px)
	queue_redraw()

func _shield() -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var pts := PackedVector2Array([Vector2(0.06 * w, 0.06 * h), Vector2(0.5 * w, 0.0), Vector2(0.94 * w, 0.06 * h), Vector2(0.94 * w, 0.52 * h)])
	for k in range(1, 9):
		var t := k / 8.0
		pts.append(_quad(Vector2(0.94 * w, 0.52 * h), Vector2(0.94 * w, 0.84 * h), Vector2(0.5 * w, h), t))
	for k in range(1, 9):
		var t := k / 8.0
		pts.append(_quad(Vector2(0.5 * w, h), Vector2(0.06 * w, 0.84 * h), Vector2(0.06 * w, 0.52 * h), t))
	return pts

func _quad(a: Vector2, c: Vector2, b: Vector2, t: float) -> Vector2:
	return a.lerp(c, t).lerp(c.lerp(b, t), t)

func _fill_clipped(shape: PackedVector2Array, poly: PackedVector2Array, color: Color) -> void:
	for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, shape):
		if part.size() >= 3 and absf(_area(part)) > 0.5:
			draw_colored_polygon(part, color)

func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var j := (i + 1) % poly.size()
		a += poly[i].x * poly[j].y - poly[j].x * poly[i].y
	return a * 0.5

func _rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])

# Bandera con un poco de tela: franjas suaves de luz y sombra y un borde fino.
func _draw_flag() -> void:
	var h := minf(size.y, size.x / 1.5)
	var r := Rect2((size - Vector2(h * 1.5, h)) * 0.5, Vector2(h * 1.5, h))
	draw_texture_rect(flag, r, false)
	var folds := 3
	for i in folds:
		var x0 := r.position.x + r.size.x * i / folds
		var xm := x0 + r.size.x * 0.5 / folds
		var x1 := x0 + r.size.x / folds
		var top := r.position.y
		var bottom := r.end.y
		var light := Color(1, 1, 1, 0.15)
		var dark := Color(0, 0, 0, 0.12)
		draw_polygon(PackedVector2Array([Vector2(x0, top), Vector2(xm, top), Vector2(xm, bottom), Vector2(x0, bottom)]),
			PackedColorArray([dark, light, light, dark]))
		draw_polygon(PackedVector2Array([Vector2(xm, top), Vector2(x1, top), Vector2(x1, bottom), Vector2(xm, bottom)]),
			PackedColorArray([light, dark, dark, light]))
	draw_rect(r, Color(0.02, 0.03, 0.06, 0.85), false, maxf(1.0, h * 0.04))

func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return  # aún sin tamaño (antes de colocarlo el contenedor)
	if flag != null:
		_draw_flag()
		return
	var shape := _shield()
	var w := size.x
	var h := size.y
	draw_colored_polygon(shape, primary)
	match pattern:
		"vertical_stripes", "rayas", "pinstripes", "rayas_finas":
			var n := maxi(3, stripes if pattern in ["vertical_stripes", "rayas"] else stripes * 2)
			var sw := w / n
			var thin := pattern in ["pinstripes", "rayas_finas"]
			for i in n:
				if i % 2 == 1:
					var x0 := i * sw + (sw * 0.35 if thin else 0.0)
					var x1 := (i + 1) * sw - (sw * 0.35 if thin else 0.0)
					_fill_clipped(shape, _rect(x0, 0, x1, h), secondary)
		"hoops", "aros":
			var n := 5
			for i in n:
				if i % 2 == 1:
					_fill_clipped(shape, _rect(0, h * i / n, w, h * (i + 1) / n), secondary)
		"halves", "mitades":
			_fill_clipped(shape, _rect(w * 0.5, 0, w, h), secondary)
		"checks", "cuadros":
			var n := 5
			for row in n + 1:
				for col in n:
					if (row + col) % 2 == 1:
						_fill_clipped(shape, _rect(w * col / n, h * row / n, w * (col + 1) / n, h * (row + 1) / n), secondary)
		"sash", "banda":
			var band := PackedVector2Array([Vector2(-0.1 * w, 0.18 * h), Vector2(0.18 * w, -0.05 * h), Vector2(1.1 * w, 0.82 * h), Vector2(0.82 * w, 1.05 * h)])
			_fill_clipped(shape, band, secondary)
		_:
			_fill_clipped(shape, _rect(0, 0, w, h * 0.3), secondary)
	var edge := Color(0.02, 0.03, 0.06, 0.9)
	var loop := shape.duplicate()
	loop.append(shape[0])
	draw_polyline(loop, edge, maxf(1.5, w * 0.05), true)
	var shine := Color(1, 1, 1, 0.12)
	_fill_clipped(shape, _rect(0, 0, w * 0.5, h), shine)
