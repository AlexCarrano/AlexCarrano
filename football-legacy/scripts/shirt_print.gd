extends RefCounted
class_name ShirtPrint

# Compone en la CPU las texturas del dorsal y del nombre de cada camiseta a partir de
# los atlas de glifos (ver tools/make_glyphs.py). R = relleno, G = contorno.

const NUMBER_SIZE := Vector2i(256, 208)  # misma proporción que la caja del dorsal (27 x 22 cm)
const NAME_SIZE := Vector2i(512, 85)     # caja del nombre (30 x 5 cm)

const ACCENT_FALLBACK := {"Å": "A", "Ā": "A", "Ć": "C", "Č": "C", "Ę": "E", "Ě": "E", "Ğ": "G", "İ": "I", "Ł": "L", "Ń": "N",
	"Ň": "N", "Ő": "Ö", "Ř": "R", "Ś": "S", "Š": "S", "Ş": "S", "Ť": "T", "Ů": "U", "Ű": "Ü", "Ý": "Y", "Ź": "Z", "Ż": "Z", "Ž": "Z"}

static var _atlases := {}
static var _number_cache := {}

static func _atlas(path: String) -> Image:
	if _atlases.has(path):
		return _atlases[path]
	var res: Variant = load(path)
	var img: Image = null
	if res is Image:
		img = (res as Image).duplicate()
	elif res is Texture2D:
		img = (res as Texture2D).get_image()
	if img == null:
		push_warning("No se pudo cargar el atlas %s" % path)
		img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	_atlases[path] = img
	return img

# Apellido(s) para la espalda: se quita el nombre de pila.
static func shirt_name(full_name: String) -> String:
	var parts := full_name.strip_edges().split(" ", false)
	if parts.size() >= 2:
		parts.remove_at(0)
	return " ".join(parts).to_upper()

static func _glyph_key(cells: Dictionary, ch: String) -> String:
	if cells.has(ch):
		return ch
	var up := ch.to_upper()
	if cells.has(up):
		return up
	if ACCENT_FALLBACK.has(up) and cells.has(ACCENT_FALLBACK[up]):
		return ACCENT_FALLBACK[up]
	return ""

# Texto en una línea con el tamaño nativo del atlas. Devuelve la imagen recortada
# a la altura de las mayúsculas (más un margen para acentos y contorno).
static func render_line(text: String, font: Dictionary, tracking: float, accent_room: float) -> Image:
	var atlas := _atlas(str(font["atlas"]))
	var cells: Dictionary = font["cells"]
	var stroke := int(font["stroke"])
	var keys: Array[String] = []
	var width := float(stroke * 2)
	for i in text.length():
		var key := _glyph_key(cells, text[i])
		if key == "":
			continue
		keys.append(key)
		width += float(cells[key][4]) + tracking
	if keys.is_empty():
		return null
	width -= tracking
	var cell_h := int(cells[keys[0]][3])
	var img := Image.create(int(ceil(width)) + 2, cell_h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var x := 0.0
	for key in keys:
		var c: Array = cells[key]
		img.blend_rect(atlas, Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3])), Vector2i(int(round(x)), 0))
		x += float(c[4]) + tracking
	# Recorta por arriba (deja `accent_room` de la altura de mayúscula para tildes) y por abajo.
	var cap := int(font["cap_bottom"]) - int(font["cap_top"])
	var top := maxi(0, int(font["cap_top"]) - stroke - 1 - int(accent_room * cap))
	var bottom := mini(cell_h, int(font["cap_bottom"]) + stroke + 2)
	return img.get_region(Rect2i(0, top, img.get_width(), bottom - top))

# Encaja la imagen en una caja: primero estrecha en horizontal hasta `min_squeeze`,
# después reduce de forma uniforme. `fill` es la fracción de la altura de la caja a ocupar.
static func fit(src: Image, size: Vector2i, fill: float, min_squeeze: float) -> Image:
	var dst := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	dst.fill(Color(0, 0, 0, 0))
	if src != null:
		var scale := size.y * fill / float(src.get_height())
		var w := src.get_width() * scale
		var h := src.get_height() * scale
		var max_w := size.x * 0.96
		if w > max_w:
			var squeeze := maxf(min_squeeze, max_w / w)
			w *= squeeze
			if w > max_w:
				h *= max_w / w
				w = max_w
		var scaled := src.duplicate() as Image
		scaled.resize(maxi(1, int(w)), maxi(1, int(h)), Image.INTERPOLATE_CUBIC)
		dst.blend_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), Vector2i((size.x - scaled.get_width()) / 2, (size.y - scaled.get_height()) / 2))
	dst.generate_mipmaps()
	return dst

static func number_texture(number: int) -> ImageTexture:
	if _number_cache.has(number):
		return _number_cache[number]
	var line := render_line(str(number), KitGlyphs.DIGITS, -6.0, 0.0) if number > 0 else null
	var tex := ImageTexture.create_from_image(fit(line, NUMBER_SIZE, 0.94, 0.72))
	_number_cache[number] = tex
	return tex

static func name_texture(full_name: String) -> ImageTexture:
	var line := render_line(shirt_name(full_name), KitGlyphs.LETTERS, 5.0, 0.24)
	return ImageTexture.create_from_image(fit(line, NAME_SIZE, 0.86, 0.55))
