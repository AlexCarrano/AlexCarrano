extends Node3D
class_name Stadium

# Estadio completo: césped, gradas con público, cubiertas, focos, vallas LED, videomarcadores,
# banquillos, alrededores, cielo y luz según la hora. Los cuatro diseños son originales; se
# construyen por código a partir de la descripción de sus tribunas (StandGeometry).

const NAMES := ["Estadio del Puerto", "Parque Ribera", "Estadio Olímpico Sierra", "Campo Municipal"]
const TIMES := ["Día", "Atardecer", "Noche"]
const PITCH_SHADER := preload("res://shaders/pitch.gdshader")
const SEATS_SHADER := preload("res://shaders/seats.gdshader")
const CROWD_SHADER := preload("res://shaders/crowd.gdshader")
const LED_SHADER := preload("res://shaders/led_board.gdshader")
const LAMP_SHADER := preload("res://shaders/lamp.gdshader")
const SKY_SHADER := preload("res://shaders/sky.gdshader")
const CROWD_FLAG_SHADER := preload("res://shaders/crowd_flag.gdshader")
const BUILDING_SHADER := preload("res://shaders/building.gdshader")
const ROOF_SHADER := preload("res://shaders/roof.gdshader")
const ADS_PATH := "res://assets/stadium/ads.png"
const FIGURE := Vector2(0.62, 1.7)
const FLAG_SIZE := Vector2(2.0, 1.33)
const FLAGS_PER_SIDE := [36, 24]  # banderas de la afición local y de la visitante
const STRIDE := 20  # floats por espectador en el búfer del MultiMesh: 12 transformación, 4 color, 4 datos
const NEUTRAL_CLOTHES := [
	Color(0.10, 0.11, 0.16), Color(0.05, 0.05, 0.06), Color(0.30, 0.31, 0.33), Color(0.84, 0.84, 0.82),
	Color(0.55, 0.47, 0.36), Color(0.14, 0.24, 0.17), Color(0.30, 0.20, 0.14), Color(0.22, 0.30, 0.48),
	Color(0.52, 0.15, 0.13), Color(0.68, 0.60, 0.28), Color(0.40, 0.42, 0.46), Color(0.16, 0.16, 0.30),
]

static var _ads_texture: ImageTexture

var preset := 0
var time_of_day := 0
var spec := {}
var rng := RandomNumberGenerator.new()
var crowd_mat: ShaderMaterial
var board_mat: ShaderMaterial
var ribbon_mat: ShaderMaterial
var lamp_mats: Array[ShaderMaterial] = []
var screen_labels: Array[Label3D] = []
var crowd_sets: Array[Dictionary] = []
var bench_sets: Array[Dictionary] = []
var excite := PackedFloat32Array([0.0, 0.0])
var burst := PackedFloat32Array([0.0, 0.0])
var hold := PackedFloat32Array([0.0, 0.0])
var goal_timer := 0.0
var scoreboard := ""
var key_light: DirectionalLight3D
var lamps_on := 0.0
var flag_mats: Array[ShaderMaterial] = []  # banderas de la grada: local, visitante

static func create(preset_index: int, time_index: int) -> Stadium:
	var s := Stadium.new()
	s.name = "Stadium"
	s.preset = clampi(preset_index, 0, NAMES.size() - 1)
	s.time_of_day = clampi(time_index, 0, TIMES.size() - 1)
	s._build()
	return s

func title() -> String:
	return "%s · %s" % [NAMES[preset], TIMES[time_of_day]]

# ---------------------------------------------------------------- construcción

func _build() -> void:
	rng.seed = 1009 + preset * 7919
	spec = _spec_for(preset)
	lamps_on = [0.0, 0.75, 1.0][time_of_day]
	crowd_mat = ShaderMaterial.new()
	crowd_mat.shader = CROWD_SHADER
	board_mat = _led_material(0.9, bool(spec["boards"].get("led", true)))
	ribbon_mat = _led_material(1.3, true)
	ribbon_mat.set_shader_parameter("brightness", 0.9)
	_environment()
	_pitch_surface()
	for stand: Dictionary in spec["stands"]:
		_stand(stand)
	_boards()
	_dugouts()
	for sc: Dictionary in spec["screens"]:
		_screen(sc)
	for m: Dictionary in spec["masts"]:
		_mast(m)
	_surroundings()
	setup_crowd([Color(0.15, 0.32, 0.72), Color(0.95, 0.95, 0.95)], [Color(0.75, 0.12, 0.12), Color(0.08, 0.08, 0.1)])

func _material(color: Color, roughness := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

func _led_material(height: float, led: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LED_SHADER
	m.set_shader_parameter("ads", _ads())
	m.set_shader_parameter("slot_width", height * 8.0)
	m.set_shader_parameter("led", 1.0 if led else 0.0)
	return m

func _lamp_material(grid: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LAMP_SHADER
	m.set_shader_parameter("grid", grid)
	m.set_shader_parameter("lamps_on", lamps_on)
	lamp_mats.append(m)
	return m

static func _ads() -> ImageTexture:
	if _ads_texture == null:
		var img: Image = (load(ADS_PATH) as Image).duplicate()
		img.generate_mipmaps()
		_ads_texture = ImageTexture.create_from_image(img)
	return _ads_texture

func _environment() -> void:
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	sky_mat.set_shader_parameter("hills", float(spec.get("hills", 0.0)))
	key_light = DirectionalLight3D.new()
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 140.0
	add_child(key_light)
	match time_of_day:
		0:
			sky_mat.set_shader_parameter("top_color", Color(0.20, 0.42, 0.75))
			sky_mat.set_shader_parameter("horizon_color", Color(0.70, 0.79, 0.90))
			sky_mat.set_shader_parameter("ground_color", Color(0.24, 0.25, 0.27))
			sky_mat.set_shader_parameter("hill_color", Color(0.20, 0.28, 0.22))
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_energy = 0.45
			env.fog_light_color = Color(0.70, 0.78, 0.88)
			env.fog_density = 0.00035
			key_light.rotation_degrees = Vector3(-55, -30, 0)
			key_light.light_color = Color(1.0, 0.97, 0.92)
			key_light.light_energy = 1.15
		1:
			sky_mat.set_shader_parameter("top_color", Color(0.13, 0.17, 0.36))
			sky_mat.set_shader_parameter("horizon_color", Color(0.98, 0.56, 0.30))
			sky_mat.set_shader_parameter("ground_color", Color(0.16, 0.13, 0.13))
			sky_mat.set_shader_parameter("sun_tint", Color(1.0, 0.62, 0.32))
			sky_mat.set_shader_parameter("sun_size", 0.035)
			sky_mat.set_shader_parameter("sun_glow", 0.8)
			sky_mat.set_shader_parameter("clouds", 0.45)
			sky_mat.set_shader_parameter("cloud_color", Color(1.0, 0.76, 0.6))
			sky_mat.set_shader_parameter("cloud_shadow", Color(0.42, 0.30, 0.38))
			sky_mat.set_shader_parameter("hill_color", Color(0.22, 0.17, 0.22))
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_energy = 0.55
			env.fog_light_color = Color(0.78, 0.52, 0.42)
			env.fog_density = 0.0009
			key_light.rotation_degrees = Vector3(-13, -80, 0)
			key_light.light_color = Color(1.0, 0.70, 0.45)
			key_light.light_energy = 1.1
			_fill_light(Vector3(-65, 160, 0), Color(0.9, 0.93, 1.0), 0.35)
			_glow(env, 0.55)
		_:
			sky_mat.set_shader_parameter("top_color", Color(0.008, 0.012, 0.035))
			sky_mat.set_shader_parameter("horizon_color", Color(0.05, 0.06, 0.10))
			sky_mat.set_shader_parameter("ground_color", Color(0.02, 0.02, 0.025))
			sky_mat.set_shader_parameter("clouds", 0.2)
			sky_mat.set_shader_parameter("cloud_color", Color(0.07, 0.08, 0.11))
			sky_mat.set_shader_parameter("cloud_shadow", Color(0.04, 0.045, 0.06))
			sky_mat.set_shader_parameter("stars", 0.9)
			sky_mat.set_shader_parameter("hill_color", Color(0.015, 0.018, 0.025))
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.30, 0.32, 0.38)
			env.ambient_light_energy = 0.6
			env.fog_light_color = Color(0.06, 0.07, 0.10)
			env.fog_density = 0.0008
			# Los focos: una luz principal con sombra y tres de relleno desde los otros lados.
			key_light.rotation_degrees = Vector3(-58, -20, 0)
			key_light.light_color = Color(0.95, 0.97, 1.0)
			key_light.light_energy = 1.2
			_fill_light(Vector3(-50, 160, 0), Color(0.95, 0.97, 1.0), 0.5)
			_fill_light(Vector3(-45, 90, 0), Color(0.95, 0.97, 1.0), 0.28)
			_fill_light(Vector3(-45, -90, 0), Color(0.95, 0.97, 1.0), 0.28)
			_glow(env, 0.9)
			# De noche no hay una sombra principal: cada jugador lleva una por foco (GroundShadows).
			key_light.shadow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

# Focos para las sombras pintadas bajo los jugadores (GroundShadows): las torres de luz del
# estadio o, en el Estadio del Puerto, que lleva los focos en la cubierta, cuatro puntos en las
# esquinas del borde de la cubierta.
func shadow_setup() -> Dictionary:
	var lights: Array[Vector3] = []
	for m: Dictionary in spec["masts"]:
		var pos: Vector2 = m["pos"]
		lights.append(Vector3(pos.x, float(m["h"]) + (m["head"] as Vector2).y * 0.5, pos.y))
	if lights.is_empty():
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				lights.append(Vector3(sx * 58.9, 32.0, sz * 38.9))
	# De día, una sombra tenue por torre (como si los focos siguieran encendidos) ayuda a
	# distinguir a los jugadores sobre el césped sin competir con la sombra del sol.
	var streak: float = [0.12, 0.12, 0.38][time_of_day]
	if lights.size() > 4:
		streak *= 0.8
	return {"lights": lights, "streak": streak, "contact": 0.3}

func _fill_light(rot: Vector3, color: Color, energy: float) -> void:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = rot
	l.light_color = color
	l.light_energy = energy
	l.light_specular = 0.3
	add_child(l)

func _glow(env: Environment, intensity: float) -> void:
	env.glow_enabled = true
	env.glow_intensity = intensity
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

func _pitch_surface() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = PITCH_SHADER
	mat.set_shader_parameter("grass_color", spec["grass"])
	mat.set_shader_parameter("mow_pattern", int(spec["mow"]))
	mat.set_shader_parameter("stripe_width", float(spec.get("stripe", 5.25)))
	mat.set_shader_parameter("stripe_contrast", float(spec.get("contrast", 0.13)))
	mat.set_shader_parameter("wear", float(spec.get("wear", 0.25)))
	mat.set_shader_parameter("grass_extent", float(spec.get("extent", 8.0)))
	mat.set_shader_parameter("apron_color", spec["apron"])
	mat.set_shader_parameter("track", 1.0 if spec.get("track", false) else 0.0)
	mat.set_shader_parameter("track_color", spec.get("track_color", Color(0.42, 0.13, 0.09)))
	# Césped algo apagado para que las camisetas resalten; al atardecer, la luz anaranjada ya
	# lo apaga bastante y se le quita menos color.
	mat.set_shader_parameter("grass_saturation", [0.72, 0.92, 0.8][time_of_day])
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = spec["ground"]
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Terreno exterior: un marco alrededor del césped (sin solaparse con él, que de lejos los
	# dos planos se pelean por la profundidad y salen franjas).
	var gx: float = (spec["ground"] as Vector2).x * 0.5 - 0.5
	var gz: float = (spec["ground"] as Vector2).y * 0.5 - 0.5
	var e := 700.0
	var y := -0.03
	var frame := StandGeometry.Buf.new()
	for r: Rect2 in [Rect2(-e, -e, 2.0 * e, e - gz), Rect2(-e, gz, 2.0 * e, e - gz), Rect2(-e, -gz, e - gx, 2.0 * gz), Rect2(gx, -gz, e - gx, 2.0 * gz)]:
		frame.flat(Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y), Vector3.UP)
	var om := ArrayMesh.new()
	frame.commit(om, _material((spec["outer"] as Color) * _night_dim(), 1.0))
	var outer := MeshInstance3D.new()
	outer.mesh = om
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer)

func _night_dim() -> float:
	return 0.32 if time_of_day == 2 else 1.0

func _seat_material(cfg: Dictionary, terrace: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SEATS_SHADER
	m.set_shader_parameter("seat_a", cfg["a"])
	m.set_shader_parameter("seat_b", cfg.get("b", cfg["a"]))
	m.set_shader_parameter("seat_c", cfg.get("c", cfg["a"]))
	m.set_shader_parameter("seat_pattern", int(cfg.get("pattern", 0)))
	m.set_shader_parameter("concrete", spec["concrete"])
	m.set_shader_parameter("aisle_period", float(cfg.get("aisle_period", 16.0)))
	m.set_shader_parameter("aisle_width", float(cfg.get("aisle_width", 1.2)))
	m.set_shader_parameter("vomitory_row", float(cfg.get("vomitory_row", -10.0)))
	m.set_shader_parameter("terrace", 1.0 if terrace else 0.0)
	return m

func _stand(stand: Dictionary) -> void:
	var caps: bool = stand.get("caps", false)
	var roof: Dictionary = stand.get("roof", {})
	var tiers: Array = stand["tiers"]
	var wall_mat := _material(spec["concrete"])
	var paint_mat := _material(spec["paint"], 0.7)
	var dark_mat := _material(Color(0.05, 0.05, 0.06), 1.0)
	var roof_mat := ShaderMaterial.new()
	roof_mat.shader = ROOF_SHADER
	# De noche los focos son luces direccionales que alumbran todo: lo que queda fuera del
	# estadio (cubiertas por arriba, terreno, edificios) se oscurece a mano.
	roof_mat.set_shader_parameter("roof_color", (spec["roof_top"] as Color) * _night_dim())
	roof_mat.set_shader_parameter("skylight", 1.0 if roof.get("skylights", true) else 0.0)
	var under_mat := _material(spec["roof_under"], 0.9)
	var fascia_mat := _material(spec["fascia"], 0.6)
	var seat_mats := []
	for tier: Dictionary in tiers:
		var cfg: Dictionary = spec["seats"].duplicate()
		cfg.merge(tier.get("seats", {}), true)
		seat_mats.append([_seat_material(cfg, tier.get("terrace", false)), cfg])
	for sec: Dictionary in stand["sections"]:
		var mesh := ArrayMesh.new()
		var walls := StandGeometry.Buf.new()
		var paint := StandGeometry.Buf.new()
		var dark := StandGeometry.Buf.new()
		var led := StandGeometry.Buf.new()
		var roof_top := StandGeometry.Buf.new()
		var under := StandGeometry.Buf.new()
		var fascia := StandGeometry.Buf.new()
		var lamps := StandGeometry.Buf.new()
		for ti in tiers.size():
			var tier: Dictionary = tiers[ti]
			var seats := StandGeometry.Buf.new()
			# El antepecho de la grada baja va pintado; el de las altas es de hormigón o LED.
			StandGeometry.build_tier(sec, tier, seats, walls, paint if ti == 0 else walls, dark, led, caps)
			seats.commit(mesh, seat_mats[ti][0])
			var data := StandGeometry.tier_seats(sec, tier, seat_mats[ti][1], float(stand.get("attendance", spec["attendance"])), rng)
			_add_crowd(data, _away_rules(stand, str(sec["tag"]), ti))
		var roofed := not roof.is_empty() and (not roof.has("only") or (roof["only"] as Array).has(sec["tag"]))
		if roofed:
			StandGeometry.build_roof(sec, roof, roof_top, under, fascia, lamps, caps or roof.has("only"))
			if roof.has("back_columns"):
				StandGeometry.columns(sec, float(roof["d1"]) - 0.6, 0.0, float(roof["y1"]) - float(roof.get("thick", 1.2)), float(roof["back_columns"]), 0.35, walls)
			if roof.has("front_columns"):
				StandGeometry.columns(sec, float(roof["d0"]) + 0.9, 0.0, float(roof["y0"]) - float(roof.get("fascia", 1.8)), float(roof["front_columns"]), 0.12, fascia)
		walls.commit(mesh, wall_mat)
		paint.commit(mesh, paint_mat)
		dark.commit(mesh, dark_mat)
		led.commit(mesh, ribbon_mat)
		roof_top.commit(mesh, roof_mat)
		under.commit(mesh, under_mat)
		fascia.commit(mesh, fascia_mat)
		if not lamps.is_empty():
			lamps.commit(mesh, _lamp_material(Vector2(1.0, 1.0)))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		add_child(mi)

func _away_rules(stand: Dictionary, tag: String, tier_index: int) -> Array:
	var out := []
	for rule: Dictionary in stand.get("away", []):
		if str(rule["tag"]) == tag and int(rule.get("tier", 0)) == tier_index:
			out.append(Vector2(float(rule["from"]), float(rule["to"])))
	return out

# ---------------------------------------------------------------- público

func _figure_mesh() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.center_offset = Vector3(0.0, 0.5, 0.0)
	return q

# data: x, y, z, nx, nz, fracción (StandGeometry.tier_seats). away: intervalos de la
# fracción que ocupa la afición visitante.
func _add_crowd(data: PackedFloat32Array, away: Array, bench_team := -1) -> void:
	var n := data.size() / 6
	if n == 0:
		return
	var buf := PackedFloat32Array()
	buf.resize(n * STRIDE)
	var zone := PackedByteArray()
	zone.resize(n)
	for i in n:
		var o := Vector3(data[i * 6], data[i * 6 + 1] + 0.06, data[i * 6 + 2])
		var inward := Vector3(data[i * 6 + 3], 0.0, data[i * 6 + 4])
		var bx := Vector3.UP.cross(inward).normalized() * FIGURE.x
		var b := i * STRIDE
		buf[b] = bx.x
		buf[b + 1] = 0.0
		buf[b + 2] = inward.x
		buf[b + 3] = o.x
		buf[b + 4] = 0.0
		buf[b + 5] = FIGURE.y
		buf[b + 6] = 0.0
		buf[b + 7] = o.y
		buf[b + 8] = bx.z
		buf[b + 9] = 0.0
		buf[b + 10] = inward.z
		buf[b + 11] = o.z
		buf[b + 16] = rng.randf()
		var r := rng.randf()
		buf[b + 18] = rng.randf_range(0.0, 0.35) if r < 0.55 else (rng.randf_range(0.35, 0.65) if r < 0.85 else rng.randf_range(0.65, 1.0))
		buf[b + 19] = rng.randf()
		var frac := data[i * 6 + 5]
		var is_away := false
		for span: Vector2 in away:
			if frac >= span.x and frac <= span.y:
				is_away = true
		zone[i] = 1 if is_away else 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _figure_mesh()
	mm.instance_count = n
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 1.0
	add_child(mmi)
	var entry := {"mm": mm, "buf": buf, "zone": zone, "seed": rng.randi()}
	if bench_team >= 0:
		entry["team"] = bench_team
		bench_sets.append(entry)
	else:
		crowd_sets.append(entry)

func crowd_count() -> int:
	var total := 0
	for entry in crowd_sets:
		total += (entry["mm"] as MultiMesh).instance_count
	return total

# Viste al público con los colores de cada equipo: buena parte de la afición lleva la
# camiseta; el resto, ropa de calle. En los banquillos, chándal del equipo.
func setup_crowd(home_colors: Array, away_colors: Array) -> void:
	var colors := [home_colors, away_colors]
	for entry in crowd_sets:
		var buf: PackedFloat32Array = entry["buf"]
		var zone: PackedByteArray = entry["zone"]
		var r := RandomNumberGenerator.new()
		r.seed = int(entry["seed"])
		for i in zone.size():
			var side := int(zone[i])
			var team := float(side)
			if side == 0 and r.randf() < 0.15:
				team = 0.5
			var fan := r.randf() < (0.72 if side == 1 else 0.55)
			var c: Color
			if fan and team != 0.5:
				var pal: Array = colors[side]
				c = pal[0] if r.randf() < 0.7 or pal.size() < 2 else pal[1]
				c = c.darkened(r.randf_range(0.0, 0.18))
			else:
				c = NEUTRAL_CLOTHES[r.randi() % NEUTRAL_CLOTHES.size()]
				c = c.lightened(r.randf_range(0.0, 0.1))
			var b := i * STRIDE
			buf[b + 12] = c.r
			buf[b + 13] = c.g
			buf[b + 14] = c.b
			buf[b + 15] = 1.0
			buf[b + 17] = team
		(entry["mm"] as MultiMesh).buffer = buf
	for entry in bench_sets:
		var buf: PackedFloat32Array = entry["buf"]
		var pal: Array = colors[int(entry["team"])]
		var tracksuit: Color = (pal[0] as Color).darkened(0.25)
		for i in (entry["zone"] as PackedByteArray).size():
			var b := i * STRIDE
			buf[b + 12] = tracksuit.r
			buf[b + 13] = tracksuit.g
			buf[b + 14] = tracksuit.b
			buf[b + 15] = 1.0
			buf[b + 17] = float(entry["team"])
		(entry["mm"] as MultiMesh).buffer = buf

# Banderas que agita la afición: unas cuantas por zona, sobre espectadores de cada hinchada.
# Llevan la bandera del país o, si es un club, su estandarte (FlagArt).
func setup_flags(home_tex: Texture2D, away_tex: Texture2D) -> void:
	if flag_mats.is_empty():
		_build_flags()
	flag_mats[0].set_shader_parameter("flag_tex", home_tex)
	flag_mats[1].set_shader_parameter("flag_tex", away_tex)

func _build_flags() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4242 + preset
	var total := [0, 0]
	for entry in crowd_sets:
		var zone: PackedByteArray = entry["zone"]
		for i in zone.size():
			total[int(zone[i])] += 1
	var picks: Array = [[], []]
	for entry in crowd_sets:
		var buf: PackedFloat32Array = entry["buf"]
		var zone: PackedByteArray = entry["zone"]
		for i in zone.size():
			var side := int(zone[i])
			if r.randf() * float(total[side]) > float(FLAGS_PER_SIDE[side]):
				continue
			var b := i * STRIDE
			var o := Vector3(buf[b + 3], buf[b + 7], buf[b + 11])
			var inward := Vector3(buf[b + 2], 0.0, buf[b + 10]).normalized()
			var right := Vector3.UP.cross(inward).normalized()
			var lean := r.randf_range(-0.12, 0.12)
			var basis := Basis(right * FLAG_SIZE.x, (Vector3.UP + right * lean).normalized() * FLAG_SIZE.y, inward)
			var pos := o + Vector3.UP * (FIGURE.y + FLAG_SIZE.y * 0.5 + 0.15) + right * (FLAG_SIZE.x * 0.5 - 0.25)
			(picks[side] as Array).append(Transform3D(basis, pos))
	for side in 2:
		var list: Array = picks[side]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.subdivide_width = 10
		q.subdivide_depth = 3
		mm.mesh = q
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, list[k])
			mm.set_instance_custom_data(k, Color(r.randf(), r.randf(), 1.0 if r.randf() < 0.6 else 0.0, float(side)))
		var mat := ShaderMaterial.new()
		mat.shader = CROWD_FLAG_SHADER
		mat.set_shader_parameter("night", 1.0 if time_of_day == 2 else 0.0)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "CrowdFlags%d" % side
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		flag_mats.append(mat)

# ---------------------------------------------------------------- vallas, banquillos, pantallas

func _boards() -> void:
	var b: Dictionary = spec["boards"]
	var z: float = b["side_z"]
	var x: float = b["end_x"]
	var ez: float = b.get("end_half", 30.0)
	var gap: float = b.get("gap", 10.5)
	var h: float = 0.9
	var face := StandGeometry.Buf.new()
	var frame := StandGeometry.Buf.new()
	var slot := h * 8.0
	StandGeometry.board(Vector2(-x + 0.5, -z), Vector2(x - 0.5, -z), h, 0.0, face, frame)
	StandGeometry.board(Vector2(-x + 0.5, z), Vector2(-gap, z), h, slot * 3.0, face, frame)
	StandGeometry.board(Vector2(gap, z), Vector2(x - 0.5, z), h, slot * 5.0, face, frame)
	StandGeometry.board(Vector2(x, -ez), Vector2(x, ez), h, slot * 2.0 + 1.3, face, frame)
	StandGeometry.board(Vector2(-x, -ez), Vector2(-x, ez), h, slot * 4.0 + 2.1, face, frame)
	var mesh := ArrayMesh.new()
	face.commit(mesh, board_mat)
	frame.commit(mesh, _material(Color(0.08, 0.08, 0.09), 0.6))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)

func _dugouts() -> void:
	var z: float = spec["dugout_z"]
	var shell := StandGeometry.Buf.new()
	var seats := StandGeometry.Buf.new()
	var glass := StandGeometry.Buf.new()
	for side in 2:
		var cx := 5.5 * (-1.0 if side == 0 else 1.0)
		var hw := 2.5
		var depth := 1.8
		# Fondo, techo inclinado y laterales transparentes.
		shell.box(Vector3(cx, 1.15, z + depth), Vector3(hw, 0, 0), Vector3(0, 1.15, 0), Vector3(0, 0, 0.08))
		shell.box(Vector3(cx, 2.3, z + depth * 0.5 - 0.1), Vector3(hw + 0.05, 0, 0), Vector3(0, 0.06, 0), Vector3(0, 0, depth * 0.5 + 0.2))
		for e: float in [-1.0, 1.0]:
			glass.box(Vector3(cx + e * hw, 1.15, z + depth * 0.5), Vector3(0.02, 0, 0), Vector3(0, 1.15, 0), Vector3(0, 0, depth * 0.5))
		seats.box(Vector3(cx, 0.22, z + 1.25), Vector3(hw - 0.15, 0, 0), Vector3(0, 0.22, 0), Vector3(0, 0, 0.25))
		seats.box(Vector3(cx, 0.75, z + 1.55), Vector3(hw - 0.15, 0, 0), Vector3(0, 0.32, 0), Vector3(0, 0, 0.06))
		# Suplentes y cuerpo técnico sentados.
		var data := PackedFloat32Array()
		for k in 7:
			data.append_array([cx - 2.0 + k * 0.66, 0.06, z + 1.2, 0.0, -1.0, 0.0])
		_add_crowd(data, [], side)
	var mesh := ArrayMesh.new()
	shell.commit(mesh, _material(Color(0.85, 0.86, 0.88), 0.5))
	seats.commit(mesh, _material(Color(0.12, 0.18, 0.35), 0.6))
	var glass_mat := _material(Color(0.75, 0.85, 0.9, 0.25), 0.1)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.commit(mesh, glass_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)

# Videomarcador: marco, pantalla y texto con el marcador.
func _screen(sc: Dictionary) -> void:
	var root := Node3D.new()
	var pos: Vector3 = sc["pos"]
	var facing: Vector3 = (sc["facing"] as Vector3).normalized()
	var w: float = sc["w"]
	var h: float = sc["h"]
	root.position = pos
	root.basis = Basis.looking_at(-facing, Vector3.UP)
	add_child(root)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(w + 0.8, h + 0.8, 0.6)
	frame.mesh = fm
	frame.position.z = -0.32
	frame.material_override = _material(Color(0.07, 0.07, 0.08), 0.5)
	root.add_child(frame)
	var panel := MeshInstance3D.new()
	var pm := QuadMesh.new()
	pm.size = Vector2(w, h)
	panel.mesh = pm
	var pmat := _material(Color(0.01, 0.012, 0.02), 0.3)
	pmat.emission_enabled = true
	pmat.emission = Color(0.02, 0.03, 0.06)
	panel.material_override = pmat
	root.add_child(panel)
	var label := Label3D.new()
	label.text = "FOOTBALL LEGACY 3D"
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = w / 1000.0
	label.modulate = Color(1.25, 1.2, 1.0) if time_of_day == 2 else Color(1.0, 0.96, 0.8)
	label.position.z = 0.05
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(label)
	screen_labels.append(label)
	var legs_from: float = sc.get("legs", -1.0)
	if legs_from >= 0.0:
		var leg_h := pos.y - h * 0.5 - legs_from
		for e: float in [-1.0, 1.0]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.45, leg_h, 0.45)
			leg.mesh = lm
			leg.position = Vector3(e * w * 0.35, -h * 0.5 - leg_h * 0.5, -0.32)
			leg.material_override = _material(Color(0.25, 0.26, 0.28), 0.6)
			root.add_child(leg)

func set_scoreboard(text: String) -> void:
	if text == scoreboard:
		return
	scoreboard = text
	for l in screen_labels:
		l.text = text

# Torre de focos: poste y cabezal con lámparas, apuntado al campo.
func _mast(m: Dictionary) -> void:
	var base: Vector2 = m["pos"]
	var height: float = m["h"]
	var head: Vector2 = m["head"]
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35 if height < 30.0 else 0.6
	cyl.bottom_radius = 0.7 if height < 30.0 else 1.3
	cyl.height = height
	cyl.radial_segments = 10
	pole.mesh = cyl
	pole.position = Vector3(base.x, height * 0.5, base.y)
	pole.material_override = _material(Color(0.55, 0.56, 0.58), 0.5)
	add_child(pole)
	var head_pos := Vector3(base.x, height + head.y * 0.5, base.y)
	var target := Vector3(base.x * 0.3, 0.0, base.y * 0.3)
	var hn := Node3D.new()
	hn.position = head_pos
	hn.basis = Basis.looking_at(head_pos - target, Vector3.UP)
	add_child(hn)
	var lamp := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = head
	lamp.mesh = q
	lamp.material_override = _lamp_material(m.get("grid", Vector2(head.x, head.y)))
	hn.add_child(lamp)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(head.x + 0.3, head.y + 0.3, 0.5)
	back.mesh = bm
	back.position.z = -0.27
	back.material_override = _material(Color(0.3, 0.31, 0.33), 0.5)
	hn.add_child(back)

# ---------------------------------------------------------------- alrededores

func _surroundings() -> void:
	match str(spec.get("surround", "")):
		"city":
			_buildings(150.0, 330.0, 46, Vector2(12, 60))
		"town":
			_houses()
		"country":
			_trees(70)
		"mountains":
			_buildings(170.0, 300.0, 18, Vector2(8, 22))
			_trees(40, 140.0, 260.0)

# Bloques de edificios con ventanas (shaders/building.gdshader). El color va por vértice en sRGB
# y el alfa lleva una semilla para que cada edificio encienda ventanas distintas.
func _buildings(r0: float, r1: float, count: int, height: Vector2) -> void:
	var buf := StandGeometry.Buf.new()
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(r0, r1)
		var c := Vector3(cos(a) * r * 1.25, 0.0, sin(a) * r)
		var h := rng.randf_range(height.x, height.y)
		var hx := rng.randf_range(7.0, 17.0)
		var hz := rng.randf_range(7.0, 15.0)
		var basis := Basis(Vector3.UP, rng.randf() * TAU)
		var tint := Color(0.30, 0.31, 0.34).lerp(Color(0.52, 0.46, 0.38), rng.randf()) * rng.randf_range(0.8, 1.1)
		if time_of_day == 2:
			tint = tint.darkened(0.55)
		tint.a = rng.randf()
		var corners: Array[Vector3] = [
			c - basis.x * hx - basis.z * hz, c + basis.x * hx - basis.z * hz,
			c + basis.x * hx + basis.z * hz, c - basis.x * hx + basis.z * hz]
		var up := Vector3.UP * h
		for k in 4:
			var p0 := corners[k]
			var p1 := corners[(k + 1) % 4]
			var nrm := (p1 - p0).cross(Vector3.UP).normalized()
			if nrm.dot((p0 + p1) * 0.5 - c) < 0.0:
				nrm = -nrm
			var length := p0.distance_to(p1)
			buf.flat(p0, p1, p1 + up, p0 + up, nrm, [Vector2(0, 0), Vector2(length, 0), Vector2(length, h), Vector2(0, h)], tint)
		var roof_tint := tint.darkened(0.3)
		roof_tint.a = tint.a
		buf.flat(corners[0] + up, corners[1] + up, corners[2] + up, corners[3] + up, Vector3.UP,
			[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], roof_tint)
	var mesh := ArrayMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = BUILDING_SHADER
	mat.set_shader_parameter("night", [0.0, 0.45, 1.0][time_of_day])
	buf.commit(mesh, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _houses() -> void:
	var walls := StandGeometry.Buf.new()
	var roofs := StandGeometry.Buf.new()
	for i in 70:
		var a := rng.randf() * TAU
		var r := rng.randf_range(95.0, 210.0)
		var c := Vector3(cos(a) * r * 1.2, 0.0, sin(a) * r)
		var w := rng.randf_range(7.0, 11.0)
		var d := rng.randf_range(6.0, 9.0)
		var h := rng.randf_range(5.0, 8.5)
		var basis := Basis(Vector3.UP, a + (PI * 0.5 if rng.randf() < 0.5 else 0.0))
		walls.box(c + Vector3.UP * h * 0.5, basis.x * w * 0.5, Vector3.UP * h * 0.5, basis.z * d * 0.5)
		# Tejado a dos aguas.
		var ridge := c + Vector3.UP * (h + d * 0.35)
		var ex := basis.x * (w * 0.5 + 0.3)
		var ez := basis.z * (d * 0.5 + 0.4)
		var top := Vector3.UP * h
		for e: float in [-1.0, 1.0]:
			var nrm := (basis.z * e * 0.35 + Vector3.UP * 0.5).normalized()
			roofs.flat(c + top - ex + ez * e, c + top + ex + ez * e, ridge + ex, ridge - ex, nrm)
			var tn: Vector3 = basis.x * e
			var gable := PackedVector3Array([c + top + ex * e * 0.95 - ez, c + top + ex * e * 0.95 + ez, ridge + ex * e * 0.95])
			walls.polygon(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)]), gable, tn)
	var mesh := ArrayMesh.new()
	walls.commit(mesh, _material(Color(0.52, 0.47, 0.40) if time_of_day != 2 else Color(0.22, 0.2, 0.18), 0.9))
	roofs.commit(mesh, _material(Color(0.32, 0.12, 0.09) if time_of_day != 2 else Color(0.12, 0.06, 0.05), 0.85))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_trees(30, 90.0, 180.0)

func _trees(count: int, r0 := 72.0, r1 := 160.0) -> void:
	var crowns := MultiMesh.new()
	crowns.transform_format = MultiMesh.TRANSFORM_3D
	crowns.use_colors = true
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.0
	crown_mesh.height = 2.0
	crown_mesh.radial_segments = 10
	crown_mesh.rings = 6
	crowns.mesh = crown_mesh
	crowns.instance_count = count * 3
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.3
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 6
	trunks.mesh = trunk_mesh
	trunks.instance_count = count
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(r0, r1)
		var p := Vector3(cos(a) * r * 1.25, 0.0, sin(a) * r)
		var h := rng.randf_range(6.0, 13.0)
		var cr := h * rng.randf_range(0.28, 0.4)
		trunks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, h * 0.6, 1.0)), p + Vector3.UP * h * 0.3))
		var g := Color(0.12, 0.22, 0.07).lerp(Color(0.22, 0.32, 0.11), rng.randf())
		if time_of_day == 2:
			g = g.darkened(0.6)
		# Copa irregular: tres bolas achatadas de tamaños distintos.
		for k in 3:
			var off := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.35), rng.randf_range(-0.5, 0.5)) * cr * (0.0 if k == 0 else 1.0)
			var sc := cr * (1.0 if k == 0 else rng.randf_range(0.6, 0.8))
			crowns.set_instance_transform(i * 3 + k, Transform3D(Basis.from_scale(Vector3(sc, sc * 0.85, sc)), p + Vector3.UP * (h * 0.6 + cr * 0.7) + off))
			crowns.set_instance_color(i * 3 + k, g * rng.randf_range(0.85, 1.1))
	var crown_mat := _material(Color.WHITE, 1.0)
	crown_mat.vertex_color_use_as_albedo = true
	crown_mat.vertex_color_is_srgb = true
	for pair: Array in [[crowns, crown_mat], [trunks, _material(Color(0.28, 0.2, 0.14), 1.0)]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = pair[0]
		mmi.material_override = pair[1]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

# ---------------------------------------------------------------- ambiente del partido

# Emoción de cada afición: sube cuando su equipo ataca cerca del área rival, se dispara con
# los tiros y estalla con los goles (y la del rival enmudece).
func update(delta: float, ball_x: float, owner_side: int) -> void:
	for side in 2:
		hold[side] = maxf(0.0, hold[side] - delta)
		if hold[side] <= 0.0:
			burst[side] = maxf(0.0, burst[side] - delta * 0.35)
		var attack := 1.0 if side == 0 else -1.0
		var danger := clampf((ball_x * attack - 18.0) / 28.0, 0.0, 1.0)
		var pressure := danger * (0.42 if owner_side == side else 0.22)
		var target := maxf(0.08 + pressure, burst[side])
		if hold[1 - side] > 2.0:
			target = 0.0
		var rate := 3.0 if target > excite[side] else 1.2
		excite[side] = lerpf(excite[side], target, 1.0 - exp(-delta * rate))
	crowd_mat.set_shader_parameter("excite_home", excite[0])
	crowd_mat.set_shader_parameter("excite_away", excite[1])
	for side in flag_mats.size():
		flag_mats[side].set_shader_parameter("excite", excite[side])
	if goal_timer > 0.0:
		goal_timer -= delta
		if goal_timer <= 0.0:
			board_mat.set_shader_parameter("goal_mode", 0.0)
			ribbon_mat.set_shader_parameter("goal_mode", 0.0)

func on_chance(side: int) -> void:
	burst[side] = maxf(burst[side], 0.72)
	hold[side] = maxf(hold[side], 0.8)

func on_goal(side: int) -> void:
	burst[side] = 1.0
	hold[side] = 6.0
	goal_timer = 6.0
	board_mat.set_shader_parameter("goal_mode", 1.0)
	ribbon_mat.set_shader_parameter("goal_mode", 1.0)

# Fiesta del campeón (entrega del trofeo): su afición, a tope y sin parar; la otra, callada.
func celebrate(side: int) -> void:
	calm()
	burst[side] = 1.0
	hold[side] = 1.0e6

func calm() -> void:
	for side in 2:
		burst[side] = 0.0
		hold[side] = 0.0
	goal_timer = 0.0
	board_mat.set_shader_parameter("goal_mode", 0.0)
	ribbon_mat.set_shader_parameter("goal_mode", 0.0)

# ---------------------------------------------------------------- diseños

# Altura de la cara inferior de una cubierta a la distancia d del frente de la tribuna.
static func _roof_under(roof: Dictionary, d: float) -> float:
	var d0: float = roof["d0"]
	var y0: float = roof["y0"]
	var slope: float = (float(roof["y1"]) - y0) / (float(roof["d1"]) - d0)
	return y0 + slope * (d - d0) - float(roof.get("thick", 1.2))

static func _spec_for(index: int) -> Dictionary:
	match index:
		1:
			return _ribera()
		2:
			return _sierra()
		3:
			return _municipal()
	return _puerto()

# Estadio del Puerto: cuenco moderno de dos anillos, cubierta completa con focos en el borde,
# antepecho LED en el anillo superior y videomarcadores colgados en los fondos.
static func _puerto() -> Dictionary:
	var lower := {"d0": 0.0, "y0": 1.3, "rows": 22, "depth": 0.8, "rise": 0.38, "front_h": 1.0, "back_dark": true, "seats": {"vomitory_row": 9.0}}
	var upper := {"d0": 14.5, "y0": 14.0, "rows": 20, "depth": 0.85, "rise": 0.56, "front_h": 1.1, "front_base": 12.4, "soffit_to": 17.6,
		"back_h": 3.0, "exterior": true, "led": true, "led_h": 1.3, "seats": {"vomitory_row": 6.0}}
	lower["back_h"] = 12.4 - StandGeometry.tier_top(lower) + 0.05
	return {
		"grass": Color(0.11, 0.25, 0.07), "mow": 0, "stripe": 5.25, "contrast": 0.13, "wear": 0.2, "extent": 8.0,
		"apron": Color(0.10, 0.19, 0.08), "ground": Vector2(200, 150), "outer": Color(0.22, 0.23, 0.24),
		"concrete": Color(0.42, 0.42, 0.41), "paint": Color(0.05, 0.10, 0.24), "roof_top": Color(0.33, 0.335, 0.34),
		"roof_under": Color(0.32, 0.33, 0.36), "fascia": Color(0.58, 0.59, 0.62),
		"seats": {"a": Color(0.06, 0.16, 0.42), "b": Color(0.10, 0.25, 0.55), "c": Color(0.62, 0.63, 0.66), "pattern": 1, "aisle_period": 16.0},
		"attendance": 0.93,
		"stands": [{
			"sections": StandGeometry.ring(62.5, 42.5, 22.0), "tiers": [lower, upper],
			"roof": {"d0": 4.0, "y0": 32.5, "d1": 33.5, "y1": 29.6, "thick": 1.4, "fascia": 2.2, "lamps": true, "lamp_h": 1.2},
			"away": [{"tag": "east", "tier": 0, "from": 0.0, "to": 0.5}],
		}],
		"boards": {"side_z": 38.5, "end_x": 57.5, "end_half": 30.0, "led": true},
		"dugout_z": 39.4,
		"screens": [
			{"pos": Vector3(67.0, 25.1, 0.0), "facing": Vector3(-1, 0, 0), "w": 13.0, "h": 7.0},
			{"pos": Vector3(-67.0, 25.1, 0.0), "facing": Vector3(1, 0, 0), "w": 13.0, "h": 7.0},
		],
		"masts": [], "surround": "city", "hills": 0.0,
	}

# Parque Ribera: cuatro tribunas separadas y pegadas al campo, a la inglesa. Tribuna norte de
# dos pisos, fondo de pie, columnas bajo las cubiertas de los fondos y torres de focos en las esquinas.
static func _ribera() -> Dictionary:
	var far_lower := {"d0": 0.0, "y0": 1.0, "rows": 16, "depth": 0.78, "rise": 0.34, "front_h": 1.0, "back_dark": true}
	var far_upper := {"d0": 10.5, "y0": 9.6, "rows": 15, "depth": 0.82, "rise": 0.5, "front_h": 1.1, "front_base": 8.0, "soffit_to": 12.48,
		"back_h": 2.2, "exterior": true, "seats": {"vomitory_row": 4.0}}
	far_lower["back_h"] = 8.0 - StandGeometry.tier_top(far_lower) + 0.05
	# Tribuna principal (lado de la cámara): dos anfiteatros y una cubierta alta que deja libre
	# la posición de la cámara de juego, que llega a 20 m de altura sobre la grada baja.
	var main_lower := {"d0": 0.0, "y0": 1.2, "rows": 16, "depth": 0.78, "rise": 0.34, "front_h": 1.0, "back_dark": true}
	var main_upper := {"d0": 10.5, "y0": 9.6, "rows": 15, "depth": 0.82, "rise": 0.5, "front_h": 1.1, "front_base": 8.0, "soffit_to": 12.48,
		"exterior": true, "seats": {"vomitory_row": 4.0}}
	main_lower["back_h"] = 8.0 - StandGeometry.tier_top(main_lower) + 0.05
	# El borde de la cubierta queda a 3 m del frente para que no roce las cámaras del menú y de
	# la presentación, que pasan por z = 40 a unos 24 m de altura.
	var main_roof := {"d0": 3.0, "y0": 25.5, "d1": 24.5, "y1": 24.6, "thick": 0.9, "fascia": 1.6, "back_columns": 12.0}
	main_upper["back_h"] = _roof_under(main_roof, StandGeometry.tier_end(main_upper) + StandGeometry.BACK_WALL) - StandGeometry.tier_top(main_upper) + 0.15
	var east := {"d0": 0.0, "y0": 0.8, "rows": 18, "depth": 0.75, "rise": 0.33, "front_h": 1.0, "back_h": 2.6, "exterior": true}
	var west := {"d0": 0.0, "y0": 0.7, "rows": 24, "depth": 0.55, "rise": 0.27, "front_h": 1.1, "back_h": 2.6, "exterior": true, "terrace": true}
	var end_roof := {"d0": 0.5, "y0": 11.4, "d1": 14.4, "y1": 11.0, "thick": 0.7, "fascia": 1.1, "front_columns": 10.0}
	return {
		"grass": Color(0.10, 0.24, 0.07), "mow": 1, "stripe": 5.25, "contrast": 0.12, "wear": 0.3, "extent": 5.0,
		"apron": Color(0.10, 0.18, 0.08), "ground": Vector2(170, 140), "outer": Color(0.17, 0.24, 0.12),
		"concrete": Color(0.44, 0.43, 0.41), "paint": Color(0.40, 0.04, 0.04), "roof_top": Color(0.31, 0.32, 0.33),
		"roof_under": Color(0.42, 0.43, 0.45), "fascia": Color(0.20, 0.21, 0.23),
		"seats": {"a": Color(0.50, 0.04, 0.04), "b": Color(0.66, 0.66, 0.66), "c": Color(0.50, 0.04, 0.04), "pattern": 3, "aisle_period": 14.0},
		"attendance": 0.88,
		"stands": [
			{"sections": [StandGeometry.straight(Vector2(-50, -39.5), Vector2(50, -39.5), "far")], "tiers": [far_lower, far_upper], "caps": true,
				"roof": {"d0": 1.0, "y0": 20.6, "d1": 24.5, "y1": 19.9, "thick": 0.9, "fascia": 1.6, "back_columns": 12.0}},
			{"sections": [StandGeometry.straight(Vector2(50, 39.5), Vector2(-50, 39.5), "near")], "tiers": [main_lower, main_upper], "caps": true,
				"roof": main_roof},
			{"sections": [StandGeometry.straight(Vector2(59, -30.5), Vector2(59, 30.5), "east")], "tiers": [east], "caps": true, "roof": end_roof,
				"away": [{"tag": "east", "tier": 0, "from": 0.6, "to": 1.0}]},
			{"sections": [StandGeometry.straight(Vector2(-59, 30.5), Vector2(-59, -30.5), "west")], "tiers": [west], "caps": true, "roof": end_roof,
				"attendance": 0.95},
		],
		"boards": {"side_z": 37.6, "end_x": 57.0, "end_half": 29.0, "led": true},
		"dugout_z": 37.0,
		"screens": [{"pos": Vector3(-60.0, 10.0, -45.0), "facing": Vector3(60, 0, 45), "w": 9.0, "h": 5.0, "legs": 0.0}],
		"masts": [
			{"pos": Vector2(66, 47), "h": 40.0, "head": Vector2(7, 4)}, {"pos": Vector2(-66, 47), "h": 40.0, "head": Vector2(7, 4)},
			{"pos": Vector2(66, -47), "h": 40.0, "head": Vector2(7, 4)}, {"pos": Vector2(-66, -47), "h": 40.0, "head": Vector2(7, 4)},
		],
		"surround": "town", "hills": 0.7,
	}

# Estadio Olímpico Sierra: gran cuenco con pista de atletismo, cubierta solo sobre las rectas,
# cuatro torres de focos y montañas alrededor.
static func _sierra() -> Dictionary:
	var lower := {"d0": 0.0, "y0": 2.2, "rows": 26, "depth": 0.8, "rise": 0.4, "front_h": 1.0, "back_dark": true, "seats": {"vomitory_row": 10.0}}
	var upper := {"d0": 18.5, "y0": 16.6, "rows": 20, "depth": 0.85, "rise": 0.56, "front_h": 1.1, "front_base": 14.9, "soffit_to": 20.8,
		"back_h": 2.6, "exterior": true}
	lower["back_h"] = 14.9 - StandGeometry.tier_top(lower) + 0.05
	var roof := {"d0": 8.0, "y0": 35.0, "d1": 37.5, "y1": 32.6, "thick": 1.2, "fascia": 1.5, "lamps": true, "lamp_h": 1.2, "only": ["far", "near"]}
	# El muro trasero de la grada alta sube hasta la cubierta, que apoya en él.
	upper["back_h"] = _roof_under(roof, StandGeometry.tier_end(upper) + StandGeometry.BACK_WALL) - StandGeometry.tier_top(upper) + 0.15
	return {
		"grass": Color(0.11, 0.26, 0.08), "mow": 3, "stripe": 6.0, "contrast": 0.12, "wear": 0.22, "extent": 8.0, "track": true,
		"track_color": Color(0.42, 0.13, 0.09),
		"apron": Color(0.12, 0.20, 0.09), "ground": Vector2(240, 150), "outer": Color(0.20, 0.22, 0.17),
		"concrete": Color(0.46, 0.45, 0.43), "paint": Color(0.12, 0.13, 0.16), "roof_top": Color(0.35, 0.35, 0.35),
		"roof_under": Color(0.36, 0.37, 0.39), "fascia": Color(0.46, 0.20, 0.05),
		"seats": {"a": Color(0.62, 0.28, 0.04), "b": Color(0.68, 0.52, 0.06), "c": Color(0.64, 0.64, 0.62), "pattern": 1, "aisle_period": 18.0},
		"attendance": 0.72,
		"stands": [{
			"sections": StandGeometry.ring(90.2, 48.0, 48.0), "tiers": [lower, upper],
			"roof": roof,
			"away": [{"tag": "corner_nw", "tier": 0, "from": 0.55, "to": 1.0}, {"tag": "corner_fw", "tier": 0, "from": 0.0, "to": 0.45}],
		}],
		"boards": {"side_z": 35.8, "end_x": 57.5, "end_half": 30.0, "led": true},
		"dugout_z": 37.2,
		"screens": [
			{"pos": Vector3(126.0, 34.0, 0.0), "facing": Vector3(-1, 0, 0), "w": 16.0, "h": 8.0, "legs": 26.0},
			{"pos": Vector3(-126.0, 34.0, 0.0), "facing": Vector3(1, 0, 0), "w": 16.0, "h": 8.0, "legs": 26.0},
		],
		"masts": [
			{"pos": Vector2(55, 92), "h": 62.0, "head": Vector2(10, 5)}, {"pos": Vector2(-55, 92), "h": 62.0, "head": Vector2(10, 5)},
			{"pos": Vector2(55, -92), "h": 62.0, "head": Vector2(10, 5)}, {"pos": Vector2(-55, -92), "h": 62.0, "head": Vector2(10, 5)},
		],
		"surround": "mountains", "hills": 1.0,
	}

# Campo Municipal: tribuna cubierta pequeña, graderíos de pie sin cubrir, seis postes de luz,
# vallas impresas, césped más castigado y árboles alrededor.
static func _municipal() -> Dictionary:
	var main := {"d0": 0.0, "y0": 0.9, "rows": 10, "depth": 0.75, "rise": 0.34, "front_h": 1.0, "back_h": 2.4, "exterior": true}
	var terrace := {"d0": 0.0, "y0": 0.4, "rows": 6, "depth": 0.6, "rise": 0.28, "front_h": 1.0, "back_h": 1.2, "exterior": true, "terrace": true}
	var low := {"d0": 0.0, "y0": 0.3, "rows": 4, "depth": 0.6, "rise": 0.26, "front_h": 0.9, "back_h": 1.1, "exterior": true, "terrace": true}
	var masts := []
	# Los postes del lado de la cámara van detrás de su recorrido (llega a z = 54) para no taparla.
	for x: float in [-42.0, 0.0, 42.0]:
		masts.append({"pos": Vector2(x, -51.0), "h": 24.0, "head": Vector2(3.6, 2.0), "grid": Vector2(4, 2)})
		masts.append({"pos": Vector2(x, 58.0), "h": 26.0, "head": Vector2(3.6, 2.0), "grid": Vector2(4, 2)})
	return {
		"grass": Color(0.13, 0.25, 0.08), "mow": 2, "stripe": 5.6, "contrast": 0.1, "wear": 0.5, "extent": 4.5,
		"apron": Color(0.16, 0.21, 0.10), "ground": Vector2(170, 130), "outer": Color(0.16, 0.23, 0.10),
		"concrete": Color(0.48, 0.47, 0.45), "paint": Color(0.07, 0.20, 0.11), "roof_top": Color(0.36, 0.38, 0.40),
		"roof_under": Color(0.50, 0.51, 0.52), "fascia": Color(0.06, 0.18, 0.10),
		"seats": {"a": Color(0.05, 0.27, 0.12), "pattern": 0, "aisle_period": 12.0},
		"attendance": 0.42,
		"stands": [
			{"sections": [StandGeometry.straight(Vector2(-30, -40), Vector2(30, -40), "far")], "tiers": [main], "caps": true,
				"roof": {"d0": -0.6, "y0": 8.4, "d1": 8.2, "y1": 7.6, "thick": 0.5, "fascia": 0.8, "front_columns": 7.5}, "attendance": 0.6},
			{"sections": [StandGeometry.straight(Vector2(-52, -40), Vector2(-32, -40), "far_w")], "tiers": [terrace], "caps": true},
			{"sections": [StandGeometry.straight(Vector2(32, -40), Vector2(52, -40), "far_e")], "tiers": [terrace], "caps": true,
				"away": [{"tag": "far_e", "tier": 0, "from": 0.0, "to": 1.0}]},
			{"sections": [StandGeometry.straight(Vector2(50, 40), Vector2(9, 40), "near_e")], "tiers": [terrace], "caps": true},
			{"sections": [StandGeometry.straight(Vector2(-9, 40), Vector2(-50, 40), "near_w")], "tiers": [terrace], "caps": true},
			{"sections": [StandGeometry.straight(Vector2(-59, 24), Vector2(-59, -24), "west")], "tiers": [low], "caps": true},
		],
		"boards": {"side_z": 38.0, "end_x": 57.0, "end_half": 26.0, "led": false, "gap": 9.0},
		"dugout_z": 37.6,
		"screens": [{"pos": Vector3(60.0, 4.6, -24.0), "facing": Vector3(-1, 0, 0.35), "w": 6.0, "h": 3.0, "legs": 0.0}],
		"masts": masts, "surround": "country", "hills": 0.9,
	}
