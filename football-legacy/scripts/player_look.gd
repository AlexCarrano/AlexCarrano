extends RefCounted
class_name PlayerLook

# Aspecto de un futbolista: tono de piel, peinado, vello facial, ojos, rasgos de la cara,
# estatura, pie bueno y botas. Se deriva del nombre (siempre sale igual para el mismo
# jugador) y cada dato puede fijarse con un bloque "look" en data/rosters.json:
#   "look": {"skin": 2, "hair": "rizado", "hair_color": "#2a1a10", "facial_hair": "perilla",
#            "eyes": "#3a5a7a", "height": 1.84, "foot": "L", "boots": "#d01818",
#            "face": {"nariz_grande": 0.6, "menton_marcado": 0.4}}
# Los rostros son genéricos: no reproducen la imagen de personas reales.

const HAIR_STYLES := ["corto", "peinado", "rapado", "rizado", "cresta", "melena", "coleta", "calvo"]
const HAIR_WEIGHTS := [26, 20, 16, 14, 7, 8, 5, 4]
const FACIAL_HAIR := ["", "barba_corta", "barba", "perilla", "bigote"]
const FACIAL_WEIGHTS := [46, 24, 14, 10, 6]
const FACE_GROUPS := [["nariz_grande", "nariz_chata", "nariz_fina"], ["cara_alargada", "cara_redonda"]]
const FACE_SINGLES := ["mandibula_ancha", "menton_marcado", "pomulos_altos", "cejas_prominentes", "labios_gruesos", "orejas_grandes"]
const SKIN_TONES := [Color(0.94, 0.78, 0.66), Color(0.87, 0.68, 0.54), Color(0.77, 0.57, 0.43), Color(0.63, 0.44, 0.31),
	Color(0.47, 0.31, 0.21), Color(0.32, 0.21, 0.15)]
const HAIR_COLORS := [Color(0.04, 0.035, 0.03), Color(0.10, 0.07, 0.045), Color(0.21, 0.14, 0.085), Color(0.37, 0.25, 0.14),
	Color(0.64, 0.50, 0.30), Color(0.46, 0.22, 0.11)]
const EYE_COLORS := [Color(0.20, 0.12, 0.06), Color(0.31, 0.19, 0.09), Color(0.38, 0.31, 0.15), Color(0.24, 0.37, 0.22),
	Color(0.27, 0.44, 0.64)]
# [caña, suela, cordones]
const BOOTS := [
	[Color(0.05, 0.05, 0.06), Color(0.92, 0.92, 0.92), Color(0.92, 0.92, 0.92)],
	[Color(0.93, 0.93, 0.94), Color(0.08, 0.08, 0.09), Color(0.95, 0.95, 0.95)],
	[Color(0.80, 0.08, 0.08), Color(0.95, 0.95, 0.95), Color(0.95, 0.95, 0.95)],
	[Color(0.10, 0.25, 0.75), Color(0.95, 0.95, 0.95), Color(0.95, 0.95, 0.95)],
	[Color(0.85, 0.66, 0.20), Color(0.08, 0.08, 0.08), Color(0.95, 0.95, 0.95)],
	[Color(0.86, 0.95, 0.12), Color(0.06, 0.06, 0.06), Color(0.06, 0.06, 0.06)],
	[Color(0.98, 0.45, 0.08), Color(0.95, 0.95, 0.95), Color(0.95, 0.95, 0.95)],
	[Color(0.70, 0.72, 0.75), Color(0.06, 0.06, 0.07), Color(0.95, 0.95, 0.95)],
]

var skin_index := 1
var skin_tone: Color = SKIN_TONES[1]
var hair_style := "corto"
var hair_color: Color = HAIR_COLORS[1]
var facial_hair := ""
var eye_color: Color = EYE_COLORS[1]
var face := {}
var height_scale := 1.0
# Estatura de ficha que corresponde a height_scale = 1. La malla mide menos (PlayerVisual.BASE_HEIGHT):
# los futbolistas tienen proporciones más compactas, pero las diferencias entre ellos se conservan.
const REFERENCE_HEIGHT := 1.80
var foot := "R"
var boot_colors: Array = BOOTS[0]
var celebration := "celebrate"

static func generate(seed_text: String, position: String, overrides: Dictionary = {}) -> PlayerLook:
	var look := PlayerLook.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("look:" + seed_text)
	look.skin_index = rng.randi_range(0, SKIN_TONES.size() - 1)
	# Un tono de piel fijado en el JSON se aplica ya aquí, para que el pelo y los ojos que se
	# eligen a continuación vayan con él.
	var fixed_skin: Variant = overrides.get("skin")
	if fixed_skin is int or fixed_skin is float:
		look.skin_index = clampi(int(fixed_skin), 0, SKIN_TONES.size() - 1)
	var dark := look.skin_index >= 3
	look.hair_style = _weighted(rng, HAIR_STYLES, HAIR_WEIGHTS)
	if dark and look.hair_style in ["peinado", "coleta"] and rng.randf() < 0.5:
		look.hair_style = "rizado"
	var hair_index := rng.randi_range(0, 3) if dark else rng.randi_range(0, HAIR_COLORS.size() - 1)
	if dark:
		hair_index = mini(hair_index, 1)
	look.hair_color = HAIR_COLORS[hair_index]
	look.facial_hair = _weighted(rng, FACIAL_HAIR, FACIAL_WEIGHTS)
	var eye_index := rng.randi_range(0, EYE_COLORS.size() - 1) if look.skin_index <= 1 else rng.randi_range(0, 2 if look.skin_index == 2 else 1)
	look.eye_color = EYE_COLORS[eye_index]
	for group: Array in FACE_GROUPS:
		if rng.randf() < 0.7:
			look.face[group[rng.randi_range(0, group.size() - 1)]] = rng.randf_range(0.25, 0.9)
	for key: String in FACE_SINGLES:
		if rng.randf() < 0.45:
			look.face[key] = rng.randf_range(0.2, 0.85)
	look.height_scale = rng.randf_range(0.955, 1.045) + (0.02 if position in ["GK", "CB"] else 0.0)
	look.foot = "L" if rng.randf() < 0.22 else "R"
	look.boot_colors = BOOTS[rng.randi_range(0, BOOTS.size() - 1)]
	look.celebration = "celebrate" if rng.randf() < 0.6 else "celebrate_arms"
	look.skin_tone = SKIN_TONES[look.skin_index]
	look._apply_overrides(overrides)
	return look

static func _weighted(rng: RandomNumberGenerator, items: Array, weights: Array) -> String:
	var total := 0
	for w: int in weights:
		total += w
	var r := rng.randi_range(0, total - 1)
	for i in items.size():
		r -= int(weights[i])
		if r < 0:
			return str(items[i])
	return str(items[0])

static func _color(value: Variant, fallback: Color) -> Color:
	if value is String and Color.html_is_valid(value):
		return Color.html(value)
	return fallback

func _apply_overrides(o: Dictionary) -> void:
	if o.is_empty():
		return
	if o.has("skin"):
		var s: Variant = o["skin"]
		if s is String:
			skin_tone = _color(s, skin_tone)
		else:
			skin_index = clampi(int(s), 0, SKIN_TONES.size() - 1)
			skin_tone = SKIN_TONES[skin_index]
	if o.get("hair", "") in HAIR_STYLES:
		hair_style = str(o["hair"])
	hair_color = _color(o.get("hair_color"), hair_color)
	if o.has("facial_hair") and str(o["facial_hair"]) in FACIAL_HAIR:
		facial_hair = str(o["facial_hair"])
	eye_color = _color(o.get("eyes"), eye_color)
	if o.has("height"):
		var hgt := float(o["height"])
		height_scale = clampf(hgt / REFERENCE_HEIGHT if hgt > 1.3 else hgt, 0.88, 1.12)
	if str(o.get("foot", "")).to_upper() in ["L", "R"]:
		foot = str(o["foot"]).to_upper()
	if o.has("boots"):
		var c := _color(o["boots"], boot_colors[0])
		boot_colors = [c, boot_colors[1], boot_colors[2]]
	if o.get("face") is Dictionary:
		for key: Variant in (o["face"] as Dictionary):
			face[str(key)] = clampf(float(o["face"][key]), 0.0, 1.0)
	if o.get("celebration", "") in ["celebrate", "celebrate_arms"]:
		celebration = str(o["celebration"])
