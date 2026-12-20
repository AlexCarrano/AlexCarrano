extends Node3D
class_name Ceremony

# Entrega del trofeo al acabar la final de la Copa Legacy. Los campeones se juntan delante de
# la tribuna principal alrededor de su capitán, que tiene la copa en las manos; a los pocos
# segundos la levanta y empieza la fiesta: compañeros saltando, lluvia de confeti, cañones de
# serpentinas, chorros de chispas y, al atardecer y de noche, fuegos artificiales. Cada pocos
# segundos el capitán baja la copa y la vuelve a levantar. Los subcampeones miran desde un
# lado. La cámara abre con un plano general y después gira despacio a ras de césped.

signal lifted

const CENTER := Vector3(0.0, 0.0, 9.0)
const LIFT_AT := 3.6          # segundos hasta que el capitán levanta la copa
const PUMP_EVERY := 6.5       # cada cuánto la baja y la vuelve a levantar
const PUMP_DOWN := 1.6        # cuánto la tiene abajo
const FRONT := [-1.3, 1.3, -2.6, 2.6, -3.9, 3.9]       # fila delantera (x)
const BACK := [-0.65, 0.65, -1.95, 1.95, -3.25, 3.25]  # fila de atrás (x)

var winners: Array[Footballer] = []
var losers: Array[Footballer] = []
var captain: Footballer
var palette: Array[Color] = []    # colores del campeón (confeti)
var time_of_day := 0
var time := 0.0
var is_lifted := false
var trophy: Trophy

var _spots := {}                  # Footballer -> destino
var _hop := {}                    # Footballer -> [fase, ritmo, altura]
var _sad := {}                    # subcampeones que miran al suelo
var _rng := RandomNumberGenerator.new()
var _raised := false              # la copa está arriba ahora
var _next_pump := 0.0
var _rain: CPUParticles3D
var _cannons: Array[CPUParticles3D] = []
var _gerbs: Array[CPUParticles3D] = []
var _gerb_left := 0.0
var _next_firework := 0.0
var _trophy_pos := Vector3.ZERO
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_ready := false
var _spark_mat: StandardMaterial3D
var _streak_mat: ShaderMaterial

func setup(p_winners: Array[Footballer], p_losers: Array[Footballer], p_palette: Array[Color], p_time_of_day: int) -> void:
	winners = p_winners
	losers = p_losers
	palette = p_palette
	time_of_day = p_time_of_day
	_rng.randomize()

func _ready() -> void:
	name = "Ceremony"
	captain = _pick_captain()
	_place_players()
	trophy = Trophy.new()
	trophy.time_of_day = time_of_day
	add_child(trophy)
	_trophy_pos = _chest_point()
	trophy.global_position = _trophy_pos
	var shine := OmniLight3D.new()
	shine.light_color = Color(1.0, 0.92, 0.75)
	shine.light_energy = 0.9 if time_of_day == 2 else 0.5
	shine.omni_range = 2.2
	shine.position = Vector3(0, 0.45, 0.55)
	trophy.add_child(shine)
	captain.visual.set_hold("gk_hold")
	_build_effects()

# El capitán: el jugador de campo con mejor media.
func _pick_captain() -> Footballer:
	var best: Footballer = null
	for p in winners:
		if p.is_goalkeeper():
			continue
		if best == null or p.data.rating > best.data.rating:
			best = p
	return best if best != null else winners[0]

# Los campeones empiezan algo apartados de su sitio y llegan corriendo; los subcampeones ya
# están en su sitio, a un lado, mirando.
func _place_players() -> void:
	var others: Array[Footballer] = []
	for p in winners:
		if p != captain:
			others.append(p)
	others.sort_custom(func(a: Footballer, b: Footballer) -> bool: return int(a.is_goalkeeper()) < int(b.is_goalkeeper()))
	_spots[captain] = CENTER + Vector3(0, 0, 1.0)
	for i in others.size():
		var x: float
		var z: float
		if i < FRONT.size():
			x = FRONT[i]
			z = CENTER.z + 0.25
		else:
			x = BACK[(i - FRONT.size()) % BACK.size()]
			z = CENTER.z - 1.05 - 1.2 * ((i - FRONT.size()) / BACK.size())
		_spots[others[i]] = Vector3(x, 0, z)
	for p in winners:
		var spot: Vector3 = _spots[p]
		var out := Vector3(spot.x, 0, spot.z - CENTER.z).normalized() if p != captain else Vector3.ZERO
		p.global_position = spot + out * _rng.randf_range(2.5, 4.5) + Vector3(_rng.randf_range(-1, 1), 0, -_rng.randf_range(0.5, 2.0))
		p.velocity = Vector3.ZERO
		p.face(Vector3(0, 0, 1))
		_hop[p] = [_rng.randf_range(0.0, TAU), _rng.randf_range(6.5, 8.5), _rng.randf_range(0.14, 0.26)]
	# Subcampeones: en un arco a un lado, de cara al grupo.
	var focus := CENTER + Vector3(0, 0, 1.0)
	for i in losers.size():
		var p := losers[i]
		var u := float(i) / maxf(1.0, losers.size() - 1)
		var a := lerpf(-1.25, -2.35, u)
		var r := 12.0 + (i % 2) * 1.3
		_spots[p] = focus + Vector3(sin(a) * r, 0, cos(a) * r)
		p.global_position = _spots[p]
		p.velocity = Vector3.ZERO
		p.face(CENTER - p.global_position)
		if _rng.randf() < 0.5:
			_sad[p] = true
	for p in winners + losers:
		p.visual.set_hold("")
		p.visual.set_marker(false)
		p.visual.set_alert(false)
		p.stun_timer = 0.0

func _chest_point() -> Vector3:
	return captain.global_position + captain.forward() * 0.34 + Vector3.UP * 1.0

# ---------------------------------------------------------------- bucle

func _physics_process(delta: float) -> void:
	time += delta
	for p in winners + losers:
		var spot: Vector3 = _spots[p]
		var to := spot - p.global_position
		to.y = 0.0
		var d := to.length()
		var speed := 4.2 if winners.has(p) else 1.4
		var desired := to / d * minf(speed, d * 1.8) if d > 0.15 else Vector3.ZERO
		var look_point := p.global_position + Vector3(0, 0, 6) if winners.has(p) else CENTER
		p.steer(desired, 9.0, delta, look_point)
	if not is_lifted and time >= LIFT_AT:
		_lift()
	if is_lifted:
		_pump(delta)
		_effects(delta)

func _process(delta: float) -> void:
	_follow_trophy(delta)
	for p in winners:
		var bounce := 0.0
		if is_lifted:
			var h: Array = _hop[p]
			var amount := float(h[2]) * (0.45 if p == captain else 1.0)
			bounce = amount * maxf(0.0, sin(time * float(h[1]) + float(h[0])))
		p.visual.position.y = bounce
		if p != captain:
			p.visual.set_look(trophy.global_position + Vector3.UP * 0.3)
	for p in losers:
		var look_point := p.global_position + p.forward() * 1.6 if _sad.has(p) else captain.global_position + Vector3.UP * 1.6
		p.visual.set_look(look_point)

func skip_to_lift() -> void:
	if is_lifted:
		return
	time = LIFT_AT
	for p in winners:
		p.global_position = _spots[p]
		p.velocity = Vector3.ZERO
		p.face(Vector3(0, 0, 1))
	_lift()

func _lift() -> void:
	is_lifted = true
	_raised = true
	_next_pump = time + PUMP_EVERY
	captain.visual.set_hold("throw_hold")
	for p in winners:
		if p != captain:
			p.visual.set_hold(p.look.celebration if _rng.randf() < 0.55 else ("celebrate_arms" if _rng.randf() < 0.5 else "celebrate"))
	_burst()
	_rain.emitting = true
	_next_firework = time + 0.3
	lifted.emit()

# Baja la copa un momento y la vuelve a levantar (con otra salva de serpentinas).
func _pump(_delta: float) -> void:
	if _raised and time >= _next_pump:
		_raised = false
		captain.visual.set_hold("gk_hold")
		_next_pump = time + PUMP_DOWN
	elif not _raised and time >= _next_pump:
		_raised = true
		captain.visual.set_hold("throw_hold")
		_next_pump = time + PUMP_EVERY
		_burst()

# La copa va entre las manos del capitán. Mientras cambia de pose (los brazos pasan por abajo),
# se queda delante del pecho para no atravesarle el cuerpo.
func _follow_trophy(delta: float) -> void:
	var v := captain.visual
	var target := _chest_point()
	var shown := v.hold_shown()
	if v.hold_weight() > 0.6:
		if shown == "throw_hold":
			target = v.hands_point() + Vector3.DOWN * 0.12
		elif shown == "gk_hold":
			target = v.hands_point() + Vector3.DOWN * 0.3
	_trophy_pos = _trophy_pos.lerp(target, 1.0 - exp(-delta * 16.0))
	trophy.global_position = _trophy_pos
	trophy.global_rotation = Vector3(0.0, captain.global_rotation.y, 0.0)

# Al acabar (o salir), los jugadores vuelven a su pose normal.
func release() -> void:
	for p in winners + losers:
		if is_instance_valid(p):
			p.visual.position.y = 0.0
			p.visual.set_hold("")

# ---------------------------------------------------------------- cámara

# Plano general que se acerca hasta que el capitán levanta la copa; después, vuelta lenta a la
# altura de los ojos alrededor del grupo, algo por debajo de la copa.
func place_camera(cam: Camera3D, delta: float) -> void:
	var focus := CENTER + Vector3(0, 0, 1.0)
	var pos: Vector3
	var look: Vector3
	if time < LIFT_AT:
		var u := smoothstep(0.0, 1.0, time / LIFT_AT)
		var a := lerpf(0.8, 0.3, u)
		var r := lerpf(20.0, 10.5, u)
		pos = focus + Vector3(sin(a) * r, lerpf(7.0, 2.6, u), cos(a) * r)
		look = focus + Vector3(0, lerpf(0.9, 1.6, u), 0)
	else:
		var t := time - LIFT_AT
		var a := 0.3 - t * 0.085
		var r := 9.0 + 0.9 * sin(t * 0.21)
		pos = focus + Vector3(sin(a) * r, 1.3 + 0.35 * sin(t * 0.17), cos(a) * r)
		look = focus + Vector3(0, 2.05, 0)
	if not _cam_ready:
		_cam_ready = true
		_cam_pos = pos
		_cam_look = look
	var k := 1.0 - exp(-delta * 2.5)
	_cam_pos = _cam_pos.lerp(pos, k)
	_cam_look = _cam_look.lerp(look, k)
	cam.fov = move_toward(cam.fov, 40.0, delta * 20.0)
	cam.global_position = _cam_pos
	cam.look_at(_cam_look, Vector3.UP)

# ---------------------------------------------------------------- efectos

func _build_effects() -> void:
	# Los colores del campeón salen el doble que el dorado y el plateado.
	var colors: Array[Color] = []
	colors.append_array(palette)
	colors.append(UiKit.ACCENT)
	colors.append_array(palette)
	colors.append(Color(0.95, 0.95, 0.97))
	var confetti := _flat_material()
	# Lluvia de confeti sobre el grupo.
	_rain = _particles(900, 5.6, _quad(0.062, 0.042), confetti)
	_rain.emitting = false
	_rain.position = CENTER + Vector3(0, 12.0, 0.5)
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(9.0, 0.6, 6.0)
	_rain.direction = Vector3(0, -1, 0)
	_rain.spread = 35.0
	_rain.initial_velocity_min = 0.2
	_rain.initial_velocity_max = 0.9
	_rain.gravity = Vector3(0, -2.4, 0)
	_rain.damping_min = 1.6
	_rain.damping_max = 1.9
	_rain.color_initial_ramp = _palette_ramp(colors)
	# Cañones de serpentinas alrededor del grupo.
	var streamer := _flat_material()
	for corner: Vector3 in [Vector3(-5.0, 0, -2.4), Vector3(5.0, 0, -2.4), Vector3(-3.6, 0, 2.6), Vector3(3.6, 0, 2.6)]:
		var c := _particles(170, 3.6, _quad(0.035, 0.16), streamer)
		c.one_shot = true
		c.explosiveness = 0.92
		c.emitting = false
		c.position = CENTER + corner
		c.direction = Vector3(-corner.x * 0.05, 1.0, -corner.z * 0.05).normalized()
		c.spread = 13.0
		c.initial_velocity_min = 10.0
		c.initial_velocity_max = 14.0
		c.gravity = Vector3(0, -6.0, 0)
		c.damping_min = 3.2
		c.damping_max = 4.0
		c.color_initial_ramp = _palette_ramp([UiKit.ACCENT, Color(0.86, 0.87, 0.9), UiKit.ACCENT.lightened(0.3)] as Array[Color])
		_cannons.append(c)
	# Chorros de chispas detrás del grupo.
	_spark_mat = _spark_material()
	_streak_mat = ShaderMaterial.new()
	_streak_mat.shader = preload("res://shaders/spark_streak.gdshader")
	for x: float in [-6.4, -3.2, 0.0, 3.2, 6.4]:
		var g := _particles(110, 1.1, _quad(0.07, 0.55), _streak_mat)
		g.particle_flag_align_y = true
		g.position = CENTER + Vector3(x, 0.05, -3.4)
		g.direction = Vector3.UP
		g.spread = 7.0
		g.initial_velocity_min = 7.0
		g.initial_velocity_max = 9.5
		g.gravity = Vector3(0, -9.8, 0)
		g.color_ramp = _fade_ramp(Color(1.0, 0.78, 0.38))
		_gerbs.append(g)

func _burst() -> void:
	for c in _cannons:
		c.restart()
		c.emitting = true
	_gerb_left = 3.6
	for g in _gerbs:
		g.emitting = true

func _effects(delta: float) -> void:
	if _gerb_left > 0.0:
		_gerb_left -= delta
		if _gerb_left <= 0.0:
			for g in _gerbs:
				g.emitting = false
	if time_of_day >= 1 and time >= _next_firework:
		_next_firework = time + _rng.randf_range(0.45, 1.05)
		_firework()

# Una carcasa de fuegos artificiales sobre el campo, por detrás del grupo visto desde la
# cámara: a una altura que caiga en la mitad de arriba del plano (que mira casi horizontal) y
# lo bastante cerca para que no la tape la grada del fondo.
func _firework() -> void:
	var focus := CENTER + Vector3(0, 0, 1.0)
	var ahead := focus - _cam_pos
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.1 else Vector3(0, 0, -1)
	var side := ahead.cross(Vector3.UP)
	var dist := _rng.randf_range(14.0, 24.0)
	var pos := focus + ahead * dist + side * _rng.randf_range(-0.55, 0.55) * dist
	var flat := Vector2(pos.x - _cam_pos.x, pos.z - _cam_pos.z).length()
	var look_flat := maxf(0.1, Vector2(_cam_look.x - _cam_pos.x, _cam_look.z - _cam_pos.z).length())
	var pitch := atan2(_cam_look.y - _cam_pos.y, look_flat)
	pos.y = _cam_pos.y + flat * tan(pitch + deg_to_rad(_rng.randf_range(11.0, 16.0)))
	var hues: Array[Color] = []
	hues.append_array(palette)
	hues.append(UiKit.ACCENT)
	hues.append(Color(1, 1, 1))
	var color := hues[_rng.randi_range(0, hues.size() - 1)]
	if color.get_luminance() < 0.25:
		color = color.lightened(0.5)  # los colores muy oscuros no se verían en el cielo
	var f := _particles(160, 1.9, _quad(0.14, 1.1), _streak_mat)
	f.particle_flag_align_y = true
	f.one_shot = true
	f.explosiveness = 1.0
	f.position = pos
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.3
	f.direction = Vector3.UP
	f.spread = 180.0
	f.initial_velocity_min = 6.8
	f.initial_velocity_max = 7.6
	f.gravity = Vector3(0, -1.8, 0)
	f.damping_min = 3.6
	f.damping_max = 4.2
	f.color_ramp = _burst_ramp(color)
	f.restart()
	# Destello del estallido: un punto de luz grande que se apaga enseguida.
	var flash := _particles(1, 0.3, _quad(4.5, 4.5), _spark_mat)
	flash.one_shot = true
	flash.explosiveness = 1.0
	flash.position = pos
	flash.initial_velocity_min = 0.0
	flash.initial_velocity_max = 0.0
	flash.gravity = Vector3.ZERO
	flash.color_ramp = _fade_ramp(color.lerp(Color.WHITE, 0.6))
	flash.restart()
	for node: Node in [f, flash]:
		get_tree().create_timer(2.6).timeout.connect(node.queue_free)

# Emisor parado: hay que ponerlo en marcha (emitting o restart) después de configurarlo. Si
# entrase en la escena emitiendo, empezaría con los valores por defecto (y un emisor de una
# sola vez ya no volvería a soltar sus partículas).
func _particles(amount: int, lifetime: float, mesh: Mesh, mat: Material) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.mesh = mesh
	p.material_override = mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.local_coords = false
	add_child(p)
	return p

func _quad(w: float, h: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	return q

# Papelitos: sin sombreado (se ven vivos a cualquier hora), del color de cada partícula.
func _flat_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return m

# Chispas: puntos de luz redondos que se suman al fondo (con el brillo de la noche, resplandecen).
func _spark_material() -> StandardMaterial3D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.35, Color(1, 1, 1, 0.8))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.disable_fog = true
	return m

# Colores sueltos (sin mezcla entre ellos) para que cada papelito salga de uno.
func _palette_ramp(colors: Array[Color]) -> Gradient:
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.set_offset(0, 0.0)
	g.set_color(0, colors[0])
	g.set_offset(1, 1.0)
	g.set_color(1, colors[colors.size() - 1])
	for i in range(1, colors.size()):
		g.add_point(float(i) / colors.size(), colors[i])
	return g

# Estallido: blanco al salir, del color de la carcasa casi toda la vida y apagándose al final.
func _burst_ramp(color: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1))
	g.add_point(0.12, color)
	g.add_point(0.7, color * 0.85)
	g.set_color(g.get_point_count() - 1, Color(0, 0, 0))
	return g

# Del color vivo al negro (en mezcla aditiva, el negro no se ve): la chispa se apaga.
func _fade_ramp(color: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1).lerp(color, 0.4))
	g.add_point(0.25, color)
	g.set_color(g.get_point_count() - 1, Color(0, 0, 0))
	return g
