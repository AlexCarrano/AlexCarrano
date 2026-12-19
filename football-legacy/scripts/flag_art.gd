extends RefCounted
class_name FlagArt

# Banderas de los equipos. Las selecciones usan la de su país (assets/flags, dibujadas con
# tools/make_flags.py); los clubes, un estandarte con los colores y el dibujo de su camiseta.

const FLAG_PATH := "res://assets/flags/%s.png"

static var _club_cache := {}

# Bandera del país del equipo, o null si es un club.
static func national_texture(team: Dictionary) -> Texture2D:
	var code := str(team.get("flag", ""))
	if code == "" or not ResourceLoader.exists(FLAG_PATH % code):
		return null
	return load(FLAG_PATH % code) as Texture2D

# Bandera para la grada: la del país o, si es un club, su estandarte.
static func texture_for(team: Dictionary) -> Texture2D:
	var national := national_texture(team)
	return national if national != null else club_banner(team)

static func club_banner(team: Dictionary) -> Texture2D:
	var key := str(team.get("id", "club"))
	if _club_cache.has(key):
		return _club_cache[key]
	var primary: Color = team.get("primary", Color(0.2, 0.3, 0.8))
	var secondary: Color = team.get("secondary", Color.WHITE)
	var kit: Dictionary = team.get("kit", {}) if team.get("kit") is Dictionary else {}
	var pattern := str(kit.get("pattern", "plain"))
	var w := 120
	var h := 80
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(primary)
	match pattern:
		"vertical_stripes", "rayas", "pinstripes", "rayas_finas":
			var n := 6
			for i in n:
				if i % 2 == 1:
					img.fill_rect(Rect2i(i * w / n, 0, w / n, h), secondary)
		"hoops", "aros":
			for i in 5:
				if i % 2 == 1:
					img.fill_rect(Rect2i(0, i * h / 5, w, h / 5), secondary)
		"halves", "mitades":
			img.fill_rect(Rect2i(w / 2, 0, w / 2, h), secondary)
		"checks", "cuadros":
			for row in 4:
				for col in 6:
					if (row + col) % 2 == 1:
						img.fill_rect(Rect2i(col * w / 6, row * h / 4, w / 6, h / 4), secondary)
		"sash", "banda":
			for y in h:
				var x0 := int(float(y) / h * w) - 14
				img.fill_rect(Rect2i(x0, y, 28, 1), secondary)
		_:
			img.fill_rect(Rect2i(0, h * 3 / 8, w, h / 4), secondary)
	# Ribete con el color secundario, como un estandarte de peña.
	img.fill_rect(Rect2i(0, 0, w, 4), secondary)
	img.fill_rect(Rect2i(0, h - 4, w, 4), secondary)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_club_cache[key] = tex
	return tex
