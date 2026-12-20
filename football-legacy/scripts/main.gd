extends Node3D

# Football Legacy 3D — partido 11 contra 11.
# El equipo local (lado 0) ataca hacia +X y lo controla el jugador humano.

const HALF_L := 52.5
const HALF_W := 34.0
const GOAL_HALF_W := 3.66
const GOAL_H := 2.44
const BALL_R := 0.11
const GRAVITY := 9.8
const CONTROL_RADIUS := 0.9
const GK_REACH := 1.8
const HALF_LENGTH_OPTIONS := [120.0, 180.0, 300.0]  # segundos reales por parte
const AIR_DRAG := 0.0045  # resistancia del aire: a = -AIR_DRAG · |v| · v
const MAGNUS := 0.11  # efecto: aceleración lateral por unidad de giro y de velocidad
const SPIN_DECAY := 0.6  # el giro lateral se pierde poco a poco en el aire
const TOUCH_FAR := 0.95  # con el balón más lejos que esto del pie no se puede golpear (se espera al toque)

enum Phase { MENU, PLAY, RESTART, GOAL, HALFTIME, FULLTIME, CEREMONY }
enum Restart { KICKOFF, THROW_IN, GOAL_KICK, CORNER }

var phase: Phase = Phase.MENU
var restart_kind: Restart = Restart.KICKOFF
var all_teams: Array[Dictionary] = []
var team_info: Array[Dictionary] = [{}, {}]
var kits: Array[Dictionary] = [{}, {}]
var home: Array[Footballer] = []
var away: Array[Footballer] = []
var ball: RigidBody3D
var ball_owner: Footballer = null
var last_kicker: Footballer = null
var gk_hands: Footballer = null  # portero que sujeta el balón con las manos
var goal_scorer: Footballer = null
var celebrating := {}  # Footballer -> animación de celebración
var close_target: Footballer = null  # protagonista del primer plano
var close_blend := 0.0
var fx_rng := RandomNumberGenerator.new()  # azar solo visual: no altera el del partido
var taker_locked := false
var last_touch_team := 0
var selected: Footballer = null
var human_team := 0
var score: Array[int] = [0, 0]
var half := 1
var clock := 0.0
var half_seconds := 180.0
var phase_timer := 0.0
var kickoff_team := 0
var difficulty := 1
var charge := 0.0
var launch_grace := 0.0  # tras un golpeo, nadie puede controlar el balón durante un instante
var throw_grace := 0.0  # el saque de banda sale desde detrás de la línea: no es fuera hasta que entra
var charge_action := ""
var ball_spin := 0.0  # giro lateral del balón en el aire (positivo: se va hacia la derecha de su marcha)
var pending_kick := {}  # golpeo en preparación (apoyo y armado de la pierna): {p, fn, t, aim}
var kick_animated := false  # el golpeo que sale ahora ya tiene su animación en marcha
var queued_kick: Array = []  # golpeo pedido con el balón lejos del pie: [acción, potencia, dirección, tiempo]
var lob_check := Vector3.INF  # autotest: dónde debía caer el último balón alto, para medir el error
var lob_airborne := false
var rng := RandomNumberGenerator.new()
var autotest := false
var autotest_log_timer := 0.0
var stats := {}

func _stat(key: String) -> void:
	stats[key] = int(stats.get(key, 0)) + 1

var camera: Camera3D
var cam_focus := Vector3.ZERO
var hud: CanvasLayer
var match_hud: MatchHud
var radar: Radar
var screen: Control  # pantalla de menú abierta (menú principal, preparación, alineación, copa...)
var pause_menu: PauseMenu
var input_guard := 0.0  # tras cerrar la pausa, un instante sin acciones (la tecla de aceptar es la de tiro)

# Preparación y modos de juego.
var settings := {"home": 0, "away": 1, "difficulty": 1, "length": 1, "stadium": 0, "time": 0, "camera": 1}
var options := {"camera": 1, "names": true, "radar": true}
var team_setup: Array[Dictionary] = [{}, {}]  # {team, formation, slots} de cada lado
var match_teams: Array[int] = [0, 1]
var cup: Cup = null
var ceremony: Ceremony = null  # entrega del trofeo tras la final
var ceremony_side := 0
const FINAL_STADIUM := 2  # la final de la copa: Estadio Olímpico Sierra, de noche
const FINAL_TIME := 2
var goal_log: Array[Dictionary] = []
var match_stats := {}
var penalties: Array = []

# Estadio, ambiente y redes.
const INTRO_LEN := 5.0
var stadium: Stadium
var ground_shadows: GroundShadows
var stadium_index := 0
var time_index := 0
var net_mats: Array[ShaderMaterial] = []
var net_bulge := PackedFloat32Array([0.0, 0.0])
var net_vel := PackedFloat32Array([0.0, 0.0])
var net_pending := -1  # red a la que va el balón tras un gol
var net_wait := 0.0
var net_speed := 0.0
var intro_time := 0.0  # plano aéreo del estadio antes del saque inicial
var menu_angle := 0.6

func _ready() -> void:
	rng.randomize()
	Controls.load_and_apply()
	all_teams = RosterDatabase.load_teams()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stadium="):
			stadium_index = clampi(int(arg.substr(10)), 0, Stadium.NAMES.size() - 1)
		elif arg.begins_with("--time="):
			time_index = clampi(int(arg.substr(7)), 0, Stadium.TIMES.size() - 1)
		elif arg.begins_with("--camera="):
			options["camera"] = clampi(int(arg.substr(9)), 0, CameraRig.NAMES.size() - 1)
	settings["stadium"] = stadium_index
	settings["time"] = time_index
	net_mats = PitchBuilder.build(self, HALF_L, HALF_W, GOAL_HALF_W, GOAL_H)
	ground_shadows = GroundShadows.new()
	add_child(ground_shadows)
	_apply_stadium(stadium_index, time_index)
	_spawn_ball()
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.far = 600.0
	add_child(camera)
	camera.current = true
	_build_hud()
	_place_camera(1.0)
	var viewer_spec := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_path = arg.substr(7)
		elif arg.begins_with("--viewer="):
			viewer_spec = arg.substr(9)
		elif arg == "--goalshot":
			goal_shot = true
		elif arg == "--introshot":
			intro_shot = true
		elif arg == "--netshot":
			net_shot = true
	if viewer_spec != "":
		# --viewer=equipo,jugador,ángulo,distancia : captura del visor de plantillas.
		var parts := viewer_spec.split(",")
		_open_viewer(int(parts[0]))
		viewer_index = clampi(int(parts[1]) if parts.size() > 1 else 0, 0, viewer_players.size() - 1)
		viewer_angle = deg_to_rad(float(parts[2])) if parts.size() > 2 else 0.0
		viewer_dist = float(parts[3]) if parts.size() > 3 else viewer_dist
		viewer_spin = false
		_update_viewer_label()
		viewer_cam_pos = _viewer_camera_spot()
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot_path)
		get_tree().quit()
		return
	if "--menushot" in OS.get_cmdline_user_args():
		_show_menu()
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot_path)
		get_tree().quit()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--uishot="):
			await _ui_shot(arg.substr(9))
			return
	if "--autotest" in OS.get_cmdline_user_args():
		_start_autotest("--human" in OS.get_cmdline_user_args())
	else:
		_show_menu()

# Con --headless, el renderer «dummy» de Godot 4.3 escribe «Parameter "m" is null» por cada
# malla que se libera al cerrar mientras su MeshInstance3D conserva material_override. Se
# quitan antes para que la salida del autotest muestre solo errores reales.
func _exit_tree() -> void:
	for g in find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).material_override = null

# ---------------------------------------------------------------- bucles

func _process(delta: float) -> void:
	_place_camera(delta)
	_update_ambience(delta)
	ground_shadows.update_shadows(_all_players(), ball.global_position, ball.visible and not viewer_active)
	if viewer_active:
		_viewer_input()
	if phase == Phase.MENU:
		return
	if intro_time > 0.0:
		var skip := Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("pass_ball") or Input.is_action_just_pressed("ui_accept")
		intro_time = 0.0 if skip else maxf(0.0, intro_time - delta)
		if intro_time <= 0.0:
			phase_timer = minf(phase_timer, 1.5)
			_show_message("Primera parte · Saque de centro: %s" % str(team_info[kickoff_team]["name"]), 2.0)
	_update_hud(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and phase not in [Phase.MENU, Phase.FULLTIME, Phase.CEREMONY] and not viewer_active and not autotest:
		get_viewport().set_input_as_handled()
		_open_pause()

func _physics_process(delta: float) -> void:
	if phase == Phase.MENU or phase == Phase.FULLTIME or phase == Phase.CEREMONY:
		return
	for p in _all_players():
		p.tick(delta)
	launch_grace = maxf(0.0, launch_grace - delta)
	throw_grace = maxf(0.0, throw_grace - delta)
	input_guard = maxf(0.0, input_guard - delta)
	if phase != Phase.PLAY and not pending_kick.is_empty():
		_cancel_pending_kick()
	if ball_owner != null and phase == Phase.PLAY:
		(match_stats["poss"] as Array)[ball_owner.team] += delta
	match phase:
		Phase.PLAY:
			clock += delta
			_update_human(delta, true)
			_update_ai(delta)
			_update_pending_kick(delta)
			_update_possession(delta)
			if ball_owner != null:
				_carry_ball(delta)
			_check_rules()
			_check_clock()
		Phase.RESTART:
			phase_timer -= delta
			if restart_kind == Restart.KICKOFF:
				for p in _all_players():
					p.steer(Vector3.ZERO, 30.0, delta, ball.global_position)
			else:
				_update_human(delta, false)
				_update_ai(delta)
			if ball_owner != null:
				_carry_ball(delta)
			if phase_timer <= 0.0:
				phase = Phase.PLAY
		Phase.GOAL, Phase.HALFTIME:
			phase_timer -= delta
			for p in _all_players():
				_celebration_move(p, delta)
			if phase_timer <= 0.0:
				if phase == Phase.HALFTIME:
					half = 2
					clock = 0.0
					if autotest:
						_print_stamina("descanso")
					for p in _all_players():
						p.stamina = minf(1.0, p.stamina + 0.15)  # el descanso repone algo de fuerzas
					_setup_kickoff(1)
				else:
					_setup_kickoff(kickoff_team)
	_ball_rolling_resistance(delta)
	_ball_air(delta)
	_update_visuals()
	if autotest:
		_autotest_tick(delta)

# ---------------------------------------------------------------- utilidades

func squad(side: int) -> Array[Footballer]:
	return home if side == 0 else away

func _all_players() -> Array[Footballer]:
	var result: Array[Footballer] = []
	result.append_array(home)
	result.append_array(away)
	return result

func attack_dir(side: int) -> float:
	return 1.0 if side == 0 else -1.0

# El marco de equipo es simétrico: x hacia la portería rival, z hacia la derecha.
func _to_world(side: int, local: Vector3) -> Vector3:
	var d := attack_dir(side)
	return Vector3(local.x * d, 0.0, local.z * d)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func radar_color(side: int) -> Color:
	if kits[side].is_empty():
		return Color.WHITE
	return kits[side]["shirt"]

func _goalkeeper(side: int) -> Footballer:
	for p in squad(side):
		if p.is_goalkeeper():
			return p
	return null

func _closest_to(list: Array[Footballer], point: Vector3, exclude_gk: bool, exclude: Footballer = null) -> Footballer:
	var best: Footballer = null
	var best_d := INF
	for p in list:
		if p == exclude or (exclude_gk and p.is_goalkeeper()):
			continue
		var d := _hdist(p.global_position, point)
		if d < best_d:
			best_d = d
			best = p
	return best

func _nearest_opponent(p: Footballer) -> Footballer:
	return _closest_to(squad(1 - p.team), p.global_position, false)

func _in_own_box(side: int, point: Vector3) -> bool:
	var goal_x := -HALF_L * attack_dir(side)
	return absf(point.x - goal_x) < 16.5 and absf(point.z) < 20.16 and signf(point.x) == signf(goal_x)

func _predicted_ball(from: Vector3) -> Vector3:
	var bp := ball.global_position
	var v := _flat(ball.linear_velocity)
	var t := clampf(_hdist(from, bp) / 9.0, 0.0, 1.2)
	if ball_owner == null and bp.y > 0.9:
		# Balón en el aire: ir al punto donde cae.
		var vy := ball.linear_velocity.y
		t = (vy + sqrt(maxf(vy * vy + 2.0 * GRAVITY * (bp.y - BALL_R), 0.0))) / GRAVITY
	return Vector3(clampf(bp.x + v.x * t, -HALF_L - 1.0, HALF_L + 1.0), 0.0, clampf(bp.z + v.z * t, -HALF_W - 1.0, HALF_W + 1.0))

func _show_message(text: String, seconds := 2.0) -> void:
	if match_hud != null:
		match_hud.show_message(text, seconds)
	if autotest:
		print("[%s] %s" % [_format_clock(), text])

# ---------------------------------------------------------------- partido

func _start_match(home_index: int, away_index: int) -> void:
	get_tree().paused = false
	_stop_ceremony()
	match_teams = [home_index, away_index]
	team_info[0] = all_teams[home_index]
	team_info[1] = all_teams[away_index]
	_clear_squads()
	_make_kits()
	_dress_crowd()
	for side in 2:
		if int(team_setup[side].get("team", -1)) != match_teams[side]:
			team_setup[side] = _default_setup(match_teams[side])
	_build_squad(0)
	_build_squad(1)
	score = [0, 0]
	half = 1
	clock = 0.0
	kickoff_team = 0
	goal_log.clear()
	penalties = []
	match_stats = {"poss": [0.0, 0.0], "shots": [0, 0], "on_target": [0, 0], "corners": [0, 0]}
	_close_screen()
	match_hud.visible = true
	match_hud.set_teams([kits[0]["field"], kits[1]["field"]], [team_info[0]["short"], team_info[1]["short"]], [team_info[0], team_info[1]])
	match_hud.show_names = bool(options["names"])
	match_hud.radar.visible = bool(options["radar"])
	cam_focus = Vector3.ZERO
	_setup_kickoff(0)
	# Plano aéreo del estadio mientras los equipos esperan el saque (se salta con tiro o pase).
	stadium.calm()
	intro_time = INTRO_LEN
	phase_timer += INTRO_LEN
	var intro_title := stadium.title()
	if cup != null:
		intro_title = "%s · %s" % [Cup.TITLE, cup.round_title()]
	_show_message("%s\n%s - %s" % [intro_title, str(team_info[0]["name"]), str(team_info[1]["name"])], INTRO_LEN - 0.4)

func _make_kits() -> void:
	var home_kit := team_kit(team_info[0], 0)
	var away_kit := team_kit(team_info[1], 0)
	if _color_distance(home_kit["primary"], away_kit["primary"]) < 0.35:
		away_kit = team_kit(team_info[1], 1)
		if _color_distance(home_kit["primary"], away_kit["primary"]) < 0.35:
			var home_light := (home_kit["primary"] as Color).get_luminance() >= 0.5
			away_kit = team_kit(team_info[1], 2, Color(0.12, 0.12, 0.14) if home_light else Color(0.92, 0.92, 0.92))
	kits[0] = {"shirt": home_kit["primary"], "field": home_kit, "keeper": keeper_kit(Color(0.2, 0.75, 0.3))}
	kits[1] = {"shirt": away_kit["primary"], "field": away_kit, "keeper": keeper_kit(Color(0.95, 0.55, 0.1))}

# Equipación de campo. variant 0 = titular (con el dibujo del JSON), 1 = alternativa con el
# color secundario, 2 = lisa de emergencia en `forced` si aún hay choque de colores.
func team_kit(team: Dictionary, variant := 0, forced := Color.WHITE) -> Dictionary:
	var spec: Dictionary = team.get("kit", {})
	var primary: Color = team["primary"]
	var secondary: Color = _spec_color(spec, "stripe_color", team["secondary"])
	var shorts: Color = _spec_color(spec, "shorts_color", team["shorts"])
	var socks: Color = _spec_color(spec, "socks_color", primary)
	var pattern := str(spec.get("pattern", "plain"))
	if variant == 1:
		var p0 := primary
		primary = team["secondary"]
		secondary = p0
		shorts = primary if p0.get_luminance() > 0.5 else p0
		socks = primary
		pattern = "plain"
	elif variant == 2:
		primary = forced
		secondary = Color(0.12, 0.12, 0.14) if forced.get_luminance() > 0.5 else Color(0.92, 0.92, 0.92)
		shorts = forced
		socks = forced
		pattern = "plain"
	var back_lum := secondary.get_luminance() if pattern != "plain" else primary.get_luminance()
	var light := (primary.get_luminance() + back_lum) * 0.5 > 0.5
	var ink := Color(0.06, 0.08, 0.16) if light else Color(0.97, 0.97, 0.97)
	var contrast := Color(0.08, 0.08, 0.1) if primary.get_luminance() > 0.5 else Color.WHITE
	var trim := secondary if _color_distance(primary, secondary) > 0.3 else contrast
	var shorts_ink := secondary if _color_distance(shorts, secondary) > 0.3 else primary
	if _color_distance(shorts, shorts_ink) < 0.3:
		shorts_ink = Color.WHITE if shorts.get_luminance() < 0.5 else Color(0.08, 0.08, 0.1)
	var socks_ink := trim if _color_distance(socks, trim) > 0.3 else (Color.WHITE if socks.get_luminance() < 0.5 else primary)
	var outline := Color.WHITE if ink.get_luminance() < 0.5 else Color(0.05, 0.05, 0.08)
	if pattern == "plain" and _color_distance(ink, secondary) > 0.3 and _color_distance(primary, secondary) > 0.3:
		outline = secondary
	return {
		"pattern": pattern,
		"primary": primary,
		"secondary": secondary,
		"stripes": int(spec.get("stripes", 6)),
		"sleeve": _spec_color(spec, "sleeve_color", primary),
		"trim": _spec_color(spec, "trim_color", trim),
		"badge": trim,
		"number": _spec_color(spec, "number_color", ink),
		"number_outline": outline,
		"number_outline_amount": 1.0 if pattern != "plain" else 0.8,
		"shorts": shorts,
		"shorts_stripe": shorts_ink,
		"shorts_hem": shorts_ink,
		"socks": socks,
		"socks_stripe": socks_ink,
		"socks_band": socks_ink,
	}

func keeper_kit(color: Color) -> Dictionary:
	var dark := color.darkened(0.45)
	return {
		"pattern": "plain", "primary": color, "secondary": dark, "sleeve": color, "trim": dark, "badge": dark,
		"number": Color(0.06, 0.06, 0.08), "number_outline": Color.WHITE, "number_outline_amount": 0.6,
		"shorts": Color(0.08, 0.08, 0.1), "shorts_stripe": color, "shorts_hem": color,
		"socks": color, "socks_stripe": dark, "socks_band": dark,
		"gloves": Color(0.95, 0.95, 0.95), "gloves_palm": Color(0.12, 0.12, 0.14), "gloves_cuff": color,
	}

func _spec_color(spec: Dictionary, key: String, fallback: Color) -> Color:
	var v: Variant = spec.get(key)
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return fallback

func _color_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()

# Sistema y reparto de puestos por defecto: el sistema del equipo y cada jugador en el puesto
# más parecido al suyo.
func _default_setup(team_index: int) -> Dictionary:
	var team: Dictionary = all_teams[team_index]
	var formation := str(team.get("formation", "4-4-2"))
	if not formation in Formations.NAMES:
		formation = "4-4-2"
	return {"team": team_index, "formation": formation, "slots": Formations.auto_assign(team["players"], formation)}

# Los once salen según el sistema elegido: cada puesto da su sitio en el saque inicial y el
# papel con el que se mueve la IA. Los jugadores que no tienen puesto no salen al campo.
func _build_squad(side: int) -> void:
	var players: Array = team_info[side]["players"]
	var setup: Dictionary = team_setup[side]
	var template := Formations.slots(str(setup["formation"]))
	var slots: Array[int] = setup["slots"]
	var kit := kits[side]
	for s in template.size():
		var pd := players[slots[s]] as PlayerData
		var p := Footballer.new()
		var keeper := Footballer.group_for(pd.position) == "GK"
		p.setup(pd, side, kit["keeper"] if keeper else kit["field"])
		p.set_slot(template[s])
		p.fatigue_scale = 180.0 / half_seconds
		add_child(p)
		squad(side).append(p)

# Cambio de sistema o de puestos durante el partido (desde la pausa): cada jugador toma su
# nuevo papel y su nuevo sitio sin moverse de donde está.
func _apply_lineup(side: int) -> void:
	var players: Array = team_info[side]["players"]
	var setup: Dictionary = team_setup[side]
	var template := Formations.slots(str(setup["formation"]))
	var slots: Array[int] = setup["slots"]
	for s in template.size():
		var pd := players[slots[s]] as PlayerData
		for p in squad(side):
			if p.data == pd:
				p.set_slot(template[s])

func _clear_squads() -> void:
	for p in _all_players():
		p.queue_free()
	home.clear()
	away.clear()
	selected = null
	ball_owner = null
	last_kicker = null
	goal_scorer = null
	close_target = null
	celebrating.clear()

func _setup_kickoff(team: int) -> void:
	_release_ball()
	celebrating.clear()
	goal_scorer = null
	for side in 2:
		for p in squad(side):
			p.global_position = _to_world(side, p.base_anchor)
			p.velocity = Vector3.ZERO
			p.face(Vector3(attack_dir(side), 0, 0))
			p.stun_timer = 0.0
			p.tackle_timer = 0.0
	var kicker := _closest_to(squad(team), Vector3.ZERO, true)
	kicker.global_position = Vector3(-0.65 * attack_dir(team), 0, 0)
	kicker.face(Vector3(attack_dir(team), 0, 0))
	_place_ball(Vector3(0, BALL_R, 0))
	_give_ball(kicker, true)
	kicker.decision_timer = 0.4
	restart_kind = Restart.KICKOFF
	phase = Phase.RESTART
	phase_timer = 1.5
	if team != human_team:
		_switch_to_closest(true)
	var half_text := "Primera parte" if half == 1 else "Segunda parte"
	_show_message("%s · Saque de centro: %s" % [half_text, str(team_info[team]["name"])], 2.0)

func _setup_restart(kind: Restart, team: int, spot: Vector3) -> void:
	_stat("reanudacion_%d" % kind)
	_release_ball()
	throw_grace = 0.0
	restart_kind = kind
	var taker: Footballer
	if kind == Restart.GOAL_KICK:
		taker = _goalkeeper(team)
	else:
		taker = _closest_to(squad(team), spot, true)
	var aim := Vector3(-spot.x, 0, -spot.z * 0.4)
	if kind == Restart.THROW_IN:
		aim = Vector3(attack_dir(team) * 0.6, 0, -signf(spot.z))
	aim = aim.normalized()
	taker.global_position = spot - aim * 0.62
	taker.velocity = Vector3.ZERO
	taker.face(aim)
	if kind == Restart.THROW_IN:
		_place_ball(taker.global_position + Vector3.UP * 1.8)
	else:
		_place_ball(Vector3(spot.x, BALL_R, spot.z))
	_give_ball(taker, true)
	taker.decision_timer = rng.randf_range(0.5, 1.0)
	for p in squad(1 - team):
		var off := _flat(p.global_position - spot)
		if off.length() < 9.15:
			var push := off.normalized() if off.length() > 0.1 else -aim
			p.global_position = spot + push * 9.15
	phase = Phase.RESTART
	phase_timer = 0.8
	if team == human_team and kind != Restart.GOAL_KICK:
		_select(taker)
	elif team != human_team:
		_switch_to_closest(true)
	if kind == Restart.CORNER:
		(match_stats["corners"] as Array)[team] += 1
	var names := {Restart.THROW_IN: "Saque de banda", Restart.GOAL_KICK: "Saque de puerta", Restart.CORNER: "Saque de esquina"}
	_show_message("%s · %s" % [str(names[kind]), str(team_info[team]["short"])], 1.5)

func _check_rules() -> void:
	# En el saque de banda el lanzador sostiene el balón por fuera de la línea; sigue en
	# juego hasta que, ya lanzado, entra al campo (o pasa el margen de throw_grace).
	if taker_locked and restart_kind == Restart.THROW_IN and ball_owner != null:
		return
	var bp := ball.global_position
	if throw_grace > 0.0 and absf(bp.z) <= HALF_W:
		throw_grace = 0.0
	if absf(bp.x) > HALF_L + BALL_R:
		if absf(bp.z) < GOAL_HALF_W and bp.y < GOAL_H:
			_goal_scored(0 if bp.x > 0.0 else 1)
			return
		var defending_side := 1 if bp.x > 0.0 else 0
		var sx := signf(bp.x)
		var sz := signf(bp.z) if absf(bp.z) > 0.01 else 1.0
		if last_touch_team == defending_side:
			_setup_restart(Restart.CORNER, 1 - defending_side, Vector3(sx * (HALF_L - 0.3), 0, sz * (HALF_W - 0.3)))
		else:
			_setup_restart(Restart.GOAL_KICK, defending_side, Vector3(sx * (HALF_L - 5.5), 0, sz * 5.0))
		return
	if absf(bp.z) > HALF_W + BALL_R and throw_grace <= 0.0:
		_setup_restart(Restart.THROW_IN, 1 - last_touch_team, Vector3(clampf(bp.x, -HALF_L + 1.0, HALF_L - 1.0), 0, signf(bp.z) * (HALF_W - 0.2)))

func _goal_scored(side: int) -> void:
	score[side] += 1
	stadium.on_goal(side)
	net_pending = 1 if ball.global_position.x > 0.0 else 0
	net_wait = 0.7
	net_speed = ball.linear_velocity.length()
	_release_ball()
	phase = Phase.GOAL
	phase_timer = 4.0
	kickoff_team = 1 - side
	var scorer := ""
	if last_kicker != null:
		scorer = last_kicker.data.player_name
		goal_log.append({"side": side, "name": scorer, "minute": _minute(), "own_goal": last_kicker.team != side})
		if last_kicker.team != side:
			scorer += " (p.p.)"
	_start_celebration(side)
	_show_message("¡GOOOL de %s!  %s" % [str(team_info[side]["name"]), scorer], 3.0)

func _check_clock() -> void:
	if clock < half_seconds:
		return
	if half == 1:
		phase = Phase.HALFTIME
		phase_timer = 3.0
		_release_ball()
		_show_message("Descanso  %s %d - %d %s" % [str(team_info[0]["short"]), score[0], score[1], str(team_info[1]["short"])], 3.0)
	else:
		phase = Phase.FULLTIME
		_release_ball()
		_stop_all_players()
		_show_fulltime()

# ---------------------------------------------------------------- celebraciones y animación

func _start_celebration(side: int) -> void:
	celebrating.clear()
	goal_scorer = last_kicker if last_kicker != null and last_kicker.team == side else null
	if goal_scorer == null:
		goal_scorer = _closest_to(squad(side), ball.global_position, true)
	if goal_scorer == null:
		return
	close_target = goal_scorer
	celebrating[goal_scorer] = goal_scorer.look.celebration
	for p in squad(side):
		if p != goal_scorer and not p.is_goalkeeper() and _hdist(p.global_position, goal_scorer.global_position) < 26.0:
			celebrating[p] = "celebrate_arms" if fx_rng.randf() < 0.5 else "celebrate"

# Durante el gol, el goleador frena poco a poco y se vuelve hacia la cámara del primer plano;
# los compañeros cercanos van a abrazarlo.
func _celebration_move(p: Footballer, delta: float) -> void:
	if phase == Phase.GOAL and goal_scorer != null and celebrating.has(p):
		if p == goal_scorer:
			p.steer(Vector3.ZERO, 5.0, delta, _close_cam_spot(p))
			return
		var to := _flat(goal_scorer.global_position - p.global_position)
		var dist := to.length()
		var desired := to / dist * minf(p.run_speed(), (dist - 1.8) * 2.0) if dist > 2.2 else Vector3.ZERO
		p.steer(desired, 14.0, delta, goal_scorer.global_position)
		return
	p.steer(Vector3.ZERO, 10.0, delta)

func _stop_all_players() -> void:
	for p in _all_players():
		p.velocity = Vector3.ZERO
		p.visual.set_hold("")

# Poses mantenidas, mirada y guardia del portero según lo que pasa en el partido.
func _update_visuals() -> void:
	var bp := ball.global_position
	for p in _all_players():
		var hold := ""
		var look_at := bp + Vector3.UP * 0.1
		if phase == Phase.GOAL and celebrating.has(p):
			var near_scorer := p == goal_scorer or (goal_scorer != null and _hdist(p.global_position, goal_scorer.global_position) < 3.0)
			if near_scorer and _flat(p.velocity).length() < 2.5:
				hold = str(celebrating[p])
			if p == goal_scorer:
				look_at = camera.global_position
			elif goal_scorer != null:
				look_at = goal_scorer.global_position + Vector3.UP * (PlayerVisual.EYE_HEIGHT * goal_scorer.look.height_scale - 0.06)
		elif _ball_in_hands(p):
			hold = "gk_hold" if p == gk_hands else "throw_hold"
		elif p == ball_owner:
			look_at = p.global_position + p.forward() * 6.0 + Vector3.UP * 0.4
		p.visual.set_hold(hold)
		p.visual.set_look(look_at)
		if p.is_goalkeeper():
			var own_goal_x := -HALF_L * attack_dir(p.team)
			p.visual.set_alert(phase == Phase.PLAY and ball_owner != p and absf(bp.x - own_goal_x) < 32.0)

# ---------------------------------------------------------------- balón

func _spawn_ball() -> void:
	ball = RigidBody3D.new()
	ball.name = "Ball"
	ball.mass = 0.43
	# Toda la resistencia (aire y césped) se aplica en el código, para poder calcular de antemano
	# dónde cae un pase; el motor no añade amortiguación propia.
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.linear_damp = 0.0
	ball.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.angular_damp = 0.3
	ball.continuous_cd = true
	ball.can_sleep = false
	ball.collision_layer = 4
	ball.collision_mask = 1
	var phys := PhysicsMaterial.new()
	phys.bounce = 0.48
	phys.friction = 0.7
	ball.physics_material_override = phys
	var mesh_node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = BALL_R
	mesh.height = BALL_R * 2.0
	mesh_node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.96, 0.94)
	mat.roughness = 0.4
	mesh_node.material_override = mat
	ball.add_child(mesh_node)
	# Parches oscuros para que se aprecie el giro.
	var patch_mat := StandardMaterial3D.new()
	patch_mat.albedo_color = Color(0.08, 0.08, 0.1)
	for dir: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var patch := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = BALL_R * 0.38
		pm.height = BALL_R * 0.2
		patch.mesh = pm
		patch.material_override = patch_mat
		patch.position = dir * BALL_R * 0.93
		if absf(dir.y) < 0.5:
			patch.rotation = Vector3(PI / 2.0, 0, 0) if absf(dir.z) > 0.5 else Vector3(0, 0, PI / 2.0)
		ball.add_child(patch)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = BALL_R
	shape.shape = sphere
	ball.add_child(shape)
	add_child(ball)
	_place_ball(Vector3(0, BALL_R, 0))

func _place_ball(pos: Vector3) -> void:
	var xf := Transform3D(Basis.IDENTITY, pos)
	ball.global_transform = xf
	PhysicsServer3D.body_set_state(ball.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO

func _give_ball(p: Footballer, lock: bool) -> void:
	ball_owner = p
	taker_locked = lock
	p.touch_lead = 0.6
	p.touch_timer = 0.0
	lob_check = Vector3.INF
	last_touch_team = p.team
	p.decision_timer = rng.randf_range(0.25, 0.5)
	if p.team == human_team:
		if not p.is_goalkeeper():
			_select(p)
	elif selected != null and _hdist(selected.global_position, ball.global_position) > 18.0:
		_switch_to_closest(true)

func _release_ball() -> void:
	ball_owner = null
	taker_locked = false
	gk_hands = null

# El portero sujeta el balón tras blocarlo hasta poco antes de sacar; en el saque de
# banda, el lanzador lo tiene sobre la cabeza.
func _ball_in_hands(p: Footballer) -> bool:
	if p == null or p != ball_owner:
		return false
	if taker_locked and restart_kind == Restart.THROW_IN:
		return true
	return p == gk_hands and p.decision_timer > 0.3

# Conducción: el balón va unos centímetros por delante del jugador; al correr, toques más largos.
# Al esprintar, en cambio, se lo adelanta a toques: el balón sale por delante, el jugador lo
# alcanza y lo vuelve a tocar. Entre toque y toque está lejos del pie: no se puede golpear y es
# más fácil quitárselo. Cuanto mejor regatea, más cortos y seguidos son los toques.
func _carry_ball(delta: float) -> void:
	var p := ball_owner
	var speed := _flat(p.velocity).length()
	var held := _ball_in_hands(p)
	var reach := 0.5 + clampf(speed / 10.0, 0.0, 1.0) * 0.25
	var waiting_kick := (not queued_kick.is_empty() and p == selected) or _winding_up(p)
	if not held and not taker_locked and not waiting_kick and speed > p.run_speed() * 1.04:
		var drib := p.data.dribbling / 100.0
		var period := lerpf(0.8, 0.6, drib)
		var long_touch := lerpf(2.0, 1.4, drib)
		p.touch_timer += delta / period
		if p.touch_timer >= 1.0:
			p.touch_timer -= 1.0
		var ph := p.touch_timer
		reach = 0.6 + (long_touch - 0.6) * 4.0 * ph * (1.0 - ph)
	else:
		p.touch_timer = 0.0
	# El balón vuelve al pie sin tirones cuando se deja de esprintar.
	p.touch_lead = reach if reach >= p.touch_lead else maxf(reach, p.touch_lead - delta * 8.0)
	var target := p.global_position + p.forward() * p.touch_lead
	target.y = BALL_R
	if held:
		target = p.visual.hands_point()
	var bp := ball.global_position
	if _hdist(bp, target) > 3.0:
		_stat("perdida_conduccion")
		_release_ball()
		return
	var gain := minf(12.0, 0.8 / maxf(delta, 0.001))
	var v := _flat(p.velocity) + (target - bp) * gain
	v.y = (target.y - bp.y) * gain
	ball.linear_velocity = v
	ball.angular_velocity = Vector3.ZERO if held else Vector3(v.z, 0.0, -v.x) / BALL_R

# Resistencia a la rodadura cuando el balón va por el suelo.
func _ball_rolling_resistance(delta: float) -> void:
	if ball_owner != null:
		return
	if ball.global_position.y > BALL_R + 0.04:
		return
	var v := ball.linear_velocity
	var h := _flat(v)
	var s := h.length()
	if s < 0.01:
		return
	var ns := maxf(0.0, s - (0.9 + 0.22 * s) * delta)
	h *= ns / s
	ball.linear_velocity = Vector3(h.x, v.y, h.z)
	ball.angular_velocity = Vector3(h.z, 0.0, -h.x) / BALL_R

# En el aire: resistancia (frena más cuanto más rápido va) y efecto (curva hacia un lado).
func _ball_air(delta: float) -> void:
	if ball_owner != null:
		ball_spin = 0.0
		return
	if ball.global_position.y <= BALL_R + 0.04:
		ball_spin = 0.0  # al botar o rodar, el efecto lateral desaparece
		if autotest and lob_airborne and lob_check != Vector3.INF:
			var e := _hdist(ball.global_position, lob_check)
			stats["alto_error_total"] = float(stats.get("alto_error_total", 0.0)) + e
			stats["alto_medidos"] = int(stats.get("alto_medidos", 0)) + 1
			stats["alto_error_max"] = maxf(float(stats.get("alto_error_max", 0.0)), e)
			lob_check = Vector3.INF
		lob_airborne = false
		return
	lob_airborne = true
	ball.linear_velocity = _air_step(ball.linear_velocity, ball_spin, delta)
	ball_spin *= maxf(0.0, 1.0 - SPIN_DECAY * delta)

func _air_step(v: Vector3, spin: float, delta: float) -> Vector3:
	var s := v.length()
	if s > 1.0:
		v -= v * minf(AIR_DRAG * s * delta, 0.5)
	var h := _flat(v)
	if absf(spin) > 0.01 and h.length() > 1.0:
		var right := Vector3(-h.z, 0.0, h.x) / h.length()
		v += right * (spin * MAGNUS * h.length() * delta)
	return v

# Simula el vuelo con las mismas cuentas que el partido (60 pasos por segundo): devuelve dónde
# vuelve a tocar el suelo.
func _simulate_flight(pos: Vector3, vel: Vector3, spin: float, max_t: float) -> Vector3:
	var dt := 1.0 / 60.0
	var p := pos
	var v := vel
	var sp := spin
	var t := 0.0
	while t < max_t:
		if p.y > BALL_R + 0.04:
			v = _air_step(v, sp, dt)
			sp *= maxf(0.0, 1.0 - SPIN_DECAY * dt)
		v.y -= GRAVITY * dt
		p += v * dt
		t += dt
		if p.y <= BALL_R and v.y < 0.0:
			break
	return p

# Velocidad de salida de un balón alto que tarda unos `t` segundos en caer en `dest`, contando con
# el aire y el efecto: se corrige el punto de mira hasta que la simulación cae donde se quiere.
func _lob_velocity(from: Vector3, dest: Vector3, t: float, spin: float) -> Vector3:
	var aim := dest
	var vel := Vector3.ZERO
	for i in 4:
		vel = _flat(aim - from) / t + Vector3.UP * (0.5 * GRAVITY * t + (BALL_R - from.y) / t)
		var err := _flat(dest - _simulate_flight(from, vel, spin, t * 2.0 + 1.0))
		if err.length() < 0.25:
			break
		aim += err
	return vel

# Centro desde la banda hacia el área: efecto hacia la portería rival (balón cerrado).
func _cross_spin(p: Footballer, from: Vector3, dest: Vector3) -> float:
	if absf(from.z) < 18.0 or absf(dest.z) > absf(from.z) - 8.0:
		return 0.0
	var h := _flat(dest - from)
	if h.length() < 12.0:
		return 0.0
	var right := Vector3(-h.z, 0.0, h.x) / h.length()
	var toward_goal := signf(right.x * attack_dir(p.team))
	return toward_goal * rng.randf_range(0.9, 1.5) * (0.6 + p.data.passing / 250.0)

# Velocidad inicial de un pase raso para que llegue a `distance` con `arrive` m/s.
func _ground_speed_for(distance: float, arrive: float) -> float:
	var s := arrive
	var x := 0.0
	var step := 0.25
	while x < distance:
		s += (0.9 + 0.22 * s) / s * step
		x += step
	return minf(s, 32.0)

# kind: "shot", "lob" (pase alto), "pass" o "header"; el saque de banda se detecta solo.
func _launch(p: Footballer, vel: Vector3, kind := "pass", spin := 0.0) -> void:
	var throw_in := taker_locked and restart_kind == Restart.THROW_IN and ball_owner == p
	_release_ball()
	queued_kick = []
	lob_check = Vector3.INF
	var bp := ball.global_position
	if bp.y < BALL_R:
		_place_ball(Vector3(bp.x, BALL_R, bp.z))
	ball.linear_velocity = vel
	ball_spin = spin
	var h := _flat(vel)
	ball.angular_velocity = Vector3(h.z, 0.0, -h.x) / BALL_R * 0.5 + Vector3.UP * spin * 12.0
	p.kick_cooldown = 0.4
	launch_grace = 0.18 if h.length() > 6.0 else 0.0
	p.face(h)
	if throw_in:
		throw_grace = 1.0
		p.visual.play_throw()
	elif kind == "header":
		p.visual.play_header()
	elif not kick_animated:
		p.visual.play_kick(kind != "pass")
	last_touch_team = p.team
	last_kicker = p

# Tiempo de vuelo de un pase alto (más tenso pasaría rozando las cabezas).
func _lob_time(dist: float) -> float:
	return 0.6 + dist * 0.022

# Golpeo con preparación: antes de que salga el balón el jugador planta el pie de apoyo y arma la
# pierna (más en un tiro fuerte). Mientras tanto frena, se orienta hacia donde va a golpear y
# se le puede quitar el balón. Al primer toque o en el saque de banda no hay preparación.
# Devuelve true si el golpeo queda preparado (`fn` lo hará en el momento del contacto).
const WINDUP := {"pass": 0.12, "lob": 0.17, "shot": 0.15}

func _defer_kick(p: Footballer, kind: String, aim: Vector3, power: float, fn: Callable) -> bool:
	if kick_animated or ball_owner != p or (taker_locked and restart_kind == Restart.THROW_IN):
		return false
	if not pending_kick.is_empty():
		return true  # ya está armando otro golpeo
	var t: float = WINDUP[kind] + (power * 0.1 if kind == "shot" else 0.0)
	pending_kick = {"p": p, "fn": fn, "t": t, "aim": aim}
	p.visual.play_windup(kind, t)
	return true

func _update_pending_kick(delta: float) -> void:
	if pending_kick.is_empty():
		return
	var p: Footballer = pending_kick["p"]
	if ball_owner != p:
		_cancel_pending_kick()  # le han quitado el balón mientras armaba la pierna
		return
	var to := _flat((pending_kick["aim"] as Vector3) - p.global_position)
	if to.length() > 0.3:
		p.rotation.y = rotate_toward(p.rotation.y, atan2(to.x, to.z), delta * 14.0)
	pending_kick["t"] = float(pending_kick["t"]) - delta
	if float(pending_kick["t"]) > 0.0:
		return
	var fn: Callable = pending_kick["fn"]
	pending_kick = {}
	kick_animated = true
	fn.call()
	kick_animated = false

func _cancel_pending_kick() -> void:
	var p: Footballer = pending_kick["p"]
	pending_kick = {}
	if is_instance_valid(p):
		p.visual.cancel_action()

func _winding_up(p: Footballer) -> bool:
	return not pending_kick.is_empty() and pending_kick["p"] == p

# ---------------------------------------------------------------- acciones

func _shoot(p: Footballer, power: float, aim_z: float) -> void:
	if _defer_kick(p, "shot", Vector3(HALF_L * attack_dir(p.team), 0.0, aim_z), power, _shoot.bind(p, power, aim_z)):
		return
	_stat("tiro")
	stadium.on_chance(p.team)
	var d := attack_dir(p.team)
	var bp := ball.global_position
	var acc := p.data.shooting / 100.0
	var target := Vector3(HALF_L * d, 0.0, aim_z)
	var opp := _nearest_opponent(p)
	var pressure := 1.0 if opp != null and _hdist(opp.global_position, p.global_position) < 2.5 else 0.0
	# Error lateral: peor cuanto peor tirador, más potencia, más presión, más lejos y más cansado.
	var range_m := _hdist(bp, target)
	var err := ((1.15 - acc) * 2.6 + power * power * 1.1 + pressure * 1.2 + maxf(0.0, range_m - 11.0) * 0.09) * (1.0 + (1.0 - p.stamina) * 0.4)
	target.z += rng.randf_range(-err, err)
	var h_target := lerpf(0.3, 1.9, power * 0.85) + rng.randf_range(-0.35, 0.35) + maxf(0.0, power - 0.82) * rng.randf_range(0.0, 9.0)
	if not match_stats.is_empty():
		(match_stats["shots"] as Array)[p.team] += 1
		if absf(target.z) < GOAL_HALF_W - 0.1 and h_target < GOAL_H - 0.1:
			(match_stats["on_target"] as Array)[p.team] += 1
	var speed := lerpf(17.5, 32.0, power) * (0.86 + acc * 0.18)
	var dir := _flat(target - bp)
	var dist := maxf(dir.length(), 1.0)
	dir /= dist
	var t := dist / speed
	var vy := clampf((h_target - bp.y) / t + 0.5 * GRAVITY * t, 0.4, 14.0)
	# Los tiros fuertes «se mueven» en el aire: un poco de efecto al azar.
	_launch(p, dir * speed + Vector3.UP * vy, "shot", rng.randf_range(-1.0, 1.0) * power * 0.7)

func _pass_to(p: Footballer, target: Footballer, lofted: bool, power := 0.5) -> void:
	if _defer_kick(p, "lob" if lofted else "pass", target.global_position, power, _pass_to.bind(p, target, lofted, power)):
		return
	var bp := ball.global_position
	var dist := _hdist(bp, target.global_position)
	var lead_time := dist / 19.0 if not lofted else _lob_time(dist)
	var dest := target.global_position + _flat(target.velocity) * lead_time * 0.8
	_pass_to_point(p, dest, lofted, power)

func _pass_to_point(p: Footballer, dest: Vector3, lofted: bool, power := 0.5, through := false) -> void:
	if _defer_kick(p, "lob" if lofted else "pass", dest, power, _pass_to_point.bind(p, dest, lofted, power, through)):
		return
	_stat("pase_alto" if lofted else ("pase_hueco" if through else "pase"))
	var bp := ball.global_position
	var to := _flat(dest - bp)
	var dist := maxf(to.length(), 2.0)
	var dir := to / dist
	var opp := _nearest_opponent(p)
	var pressure := 1.0 if opp != null and _hdist(opp.global_position, p.global_position) < 2.5 else 0.0
	var dev := (100.0 - p.data.passing) * 0.0022 * (1.0 + pressure) * (1.0 + (1.0 - p.stamina) * 0.5) + 0.01
	dir = dir.rotated(Vector3.UP, rng.randf_range(-dev, dev))
	if lofted:
		var t := _lob_time(dist)
		var land := Vector3(bp.x, 0.0, bp.z) + dir * dist
		var spin := _cross_spin(p, bp, land)
		_launch(p, _lob_velocity(bp, land, t, spin), "lob", spin)
		lob_check = land
		lob_airborne = false
		if absf(spin) > 0.0:
			_stat("centro_con_efecto")
	else:
		# Pase raso: sale tenso y llega con 8,5-15 m/s según lo cargado; al hueco, más suave para
		# que no se le vaya al compañero.
		var arrive := lerpf(4.0, 7.5, power) if through else lerpf(8.5, 15.0, power)
		var speed := _ground_speed_for(dist, arrive)
		_launch(p, dir * speed, "pass")

# Pase al hueco: al espacio por delante del compañero, para que lo alcance en carrera.
func _through_pass(p: Footballer, target: Footballer, power: float) -> void:
	if _defer_kick(p, "pass", target.global_position, power, _through_pass.bind(p, target, power)):
		return
	var d := attack_dir(p.team)
	var run_dir := Vector3(d, 0.0, 0.0)
	var tv := _flat(target.velocity)
	if tv.length() > 2.0:
		run_dir = (run_dir * 0.6 + tv.normalized() * 0.4).normalized()
	var dest := target.global_position + run_dir * lerpf(5.0, 13.0, power)
	dest.x = clampf(dest.x, -HALF_L + 4.0, HALF_L - 4.0)
	dest.z = clampf(dest.z, -HALF_W + 2.0, HALF_W - 2.0)
	_pass_to_point(p, dest, false, power, true)

# Receptor del pase al hueco: el compañero más adelantado en la dirección indicada que tenga
# espacio por delante.
func _pick_through_target(p: Footballer, dir_hint: Vector3) -> Footballer:
	var d := attack_dir(p.team)
	var dir := dir_hint.normalized() if dir_hint.length() > 0.2 else Vector3(d, 0.0, 0.0)
	var best: Footballer = null
	var best_score := -INF
	for t in squad(p.team):
		if t == p or t.is_goalkeeper():
			continue
		var to := _flat(t.global_position - p.global_position)
		var dist := to.length()
		var progress := to.x * d
		if dist < 5.0 or dist > 50.0 or progress < -2.0:
			continue
		var cosv := dir.dot(to / dist)
		if cosv < 0.3:
			continue
		var spot := t.global_position + Vector3(d * 8.0, 0.0, 0.0)
		var opp := _closest_to(squad(1 - p.team), spot, false)
		var space := minf(_hdist(opp.global_position, spot), 10.0) if opp != null else 10.0
		var score_v := cosv * 2.0 + progress * 0.08 + space * 0.15 - dist * 0.02
		if score_v > best_score:
			best_score = score_v
			best = t
	return best

# La IA busca un pase al hueco si un compañero de ataque tiene espacio por delante.
func _ai_through_option(p: Footballer) -> Footballer:
	var d := attack_dir(p.team)
	for t in squad(p.team):
		if t == p or not t.group in ["FW", "RW", "LW", "AM", "RM", "LM"]:
			continue
		var progress := (t.global_position.x - p.global_position.x) * d
		if progress < 3.0 or absf(t.global_position.x) > HALF_L - 14.0:
			continue
		var spot := t.global_position + Vector3(d * 9.0, 0.0, 0.0)
		var opp := _closest_to(squad(1 - p.team), spot, true)
		# Carrera: vale si el rival más cercano no llega claramente antes al hueco.
		if opp != null and _hdist(opp.global_position, spot) < _hdist(t.global_position, spot) - 1.5:
			continue
		if _lane_clearance(p, t) < 1.5:
			continue
		return t
	return null

# Elige receptor según la dirección indicada (pase asistido estilo clásico).
func _pick_pass_target(p: Footballer, dir_hint: Vector3) -> Footballer:
	var dir := dir_hint.normalized() if dir_hint.length() > 0.2 else p.forward()
	var best: Footballer = null
	var best_score := -INF
	for t in squad(p.team):
		if t == p:
			continue
		var to := _flat(t.global_position - p.global_position)
		var dist := to.length()
		if dist < 3.0 or dist > 60.0:
			continue
		var cosv := dir.dot(to / dist)
		if cosv < 0.45:
			continue
		var score_v := cosv * 3.0 - dist * 0.035 + _lane_clearance(p, t) * 0.12
		if score_v > best_score:
			best_score = score_v
			best = t
	return best

# Distancia mínima de un rival a la línea de pase.
func _lane_clearance(p: Footballer, t: Footballer) -> float:
	var a := _flat(p.global_position)
	var b := _flat(t.global_position)
	var best := 8.0
	for o in squad(1 - p.team):
		var c := _flat(o.global_position)
		var ab := b - a
		var u := clampf((c - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
		best = minf(best, c.distance_to(a + ab * u))
	return best

func _best_ai_pass(p: Footballer) -> Footballer:
	var d := attack_dir(p.team)
	var best: Footballer = null
	var best_score := 0.4
	for t in squad(p.team):
		if t == p or (t.is_goalkeeper() and not p.is_goalkeeper()):
			continue
		var dist := _hdist(t.global_position, p.global_position)
		if dist < 5.0 or dist > 50.0:
			continue
		var progress := (t.global_position.x - p.global_position.x) * d
		if progress < -10.0 and not p.is_goalkeeper():
			continue
		var opp := _nearest_opponent(t)
		var openness := minf(_hdist(opp.global_position, t.global_position), 10.0) if opp != null else 10.0
		var lane := _lane_clearance(p, t)
		if lane < 1.2 and dist < 25.0:
			continue
		var score_v := progress * 0.18 + openness * 0.35 + minf(lane, 5.0) * 0.4 - dist * 0.03 + rng.randf_range(-0.4, 0.4)
		if score_v > best_score:
			best_score = score_v
			best = t
	return best

func _header(p: Footballer) -> void:
	_stat("cabezazo")
	var d := attack_dir(p.team)
	var bp := ball.global_position
	var goal := Vector3(HALF_L * d, 0.0, rng.randf_range(-3.0, 3.0))
	var to := _flat(goal - bp)
	if to.length() < 20.0:
		_launch(p, to.normalized() * 13.0 + Vector3.UP * rng.randf_range(-1.0, 1.5), "header")
	else:
		var dir := Vector3(d, 0.0, rng.randf_range(-0.6, 0.6)).normalized()
		_launch(p, dir * 11.0 + Vector3.UP * 5.0, "header")
	p.kick_cooldown = 0.5

# ---------------------------------------------------------------- control humano

# Dirección pedida, con zona muerta circular (el stick no se engancha a los ejes). Con el stick,
# a partir del 70 % del recorrido ya se va a la velocidad completa; con menos, se camina.
func _input_vector() -> Vector3:
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var m := v.length()
	if m < 0.001:
		return Vector3.ZERO
	return Vector3(v.x, 0.0, v.y) / m * minf(1.0, m / 0.7)

func _select(p: Footballer) -> void:
	if p == null or p.team != human_team:
		return
	if selected != null and is_instance_valid(selected):
		selected.visual.set_marker(false)
	selected = p
	p.visual.set_marker(true)
	charge_action = ""
	charge = 0.0

func _switch_to_closest(include_current := false) -> void:
	if human_team < 0:
		return
	var exclude: Footballer = null if include_current else selected
	var p := _closest_to(squad(human_team), _predicted_ball(ball.global_position), true, exclude)
	_select(p)

func _update_human(delta: float, allow_actions: bool) -> void:
	if human_team < 0 or selected == null:
		return
	var has_ball := ball_owner == selected
	if allow_actions and Input.is_action_just_pressed("switch_player") and not has_ball:
		_switch_to_closest()
	var p := selected
	if _winding_up(p):
		p.steer(Vector3.ZERO, 30.0, delta, ball.global_position)  # pie de apoyo: frena para golpear
		return
	var input := _input_vector()
	var sprint := Input.is_action_pressed("sprint")
	var speed := p.sprint_speed() if sprint else p.run_speed()
	if has_ball:
		speed *= 0.93 if sprint else 0.85
	var desired := input * speed
	var defending := ball_owner != null and ball_owner.team != human_team
	if has_ball and taker_locked:
		desired = Vector3.ZERO
		if input.length() > 0.2:
			p.face(input)
	elif p.tackle_timer > 0.0:
		desired = _flat(ball.global_position - p.global_position).normalized() * p.sprint_speed() * 1.3
	elif input.length() < 0.1:
		if defending and Input.is_action_pressed("pass_ball"):
			# Presión: persigue al poseedor.
			desired = _flat(ball.global_position - p.global_position).normalized() * p.sprint_speed()
		elif ball_owner == null and last_touch_team == human_team:
			# Recepción asistida: se acerca al balón que le llega.
			var to := _flat(_predicted_ball(p.global_position) - p.global_position)
			if to.length() > 0.4 and to.length() < 30.0:
				desired = to.normalized() * minf(p.run_speed(), to.length() * 3.0)
	if not has_ball or not taker_locked:
		# Con el balón y esprintando se gira peor: hay que frenar para cambiar de dirección.
		var accel := 22.0 if has_ball and sprint else 40.0
		p.steer(desired, accel, delta, ball.global_position)
	if not allow_actions or input_guard > 0.0:
		return
	# Golpeo pedido entre dos toques: sale en cuanto el balón vuelve al pie.
	if not queued_kick.is_empty():
		queued_kick[3] = float(queued_kick[3]) - delta
		if ball_owner != p or float(queued_kick[3]) <= 0.0:
			queued_kick = []
		elif p.touch_lead <= TOUCH_FAR:
			var q := queued_kick
			queued_kick = []
			_execute_human_kick(p, str(q[0]), float(q[1]), q[2] as Vector3)
			return

	if defending:
		charge_action = ""
		if Input.is_action_just_pressed("shoot") and p.tackle_timer <= 0.0 and p.stun_timer <= 0.0:
			p.tackle_timer = 0.45
			p.tackle_resolved = false
			p.visual.play_tackle()
		return
	for action: String in ["shoot", "pass_ball", "lob_pass", "through_pass"]:
		if Input.is_action_just_pressed(action):
			charge_action = action
			charge = 0.0
	if charge_action == "":
		return
	if Input.is_action_pressed(charge_action):
		charge = minf(1.0, charge + delta * 1.5)
		return
	_execute_human_kick(p, charge_action, maxf(charge, 0.12), input)
	charge_action = ""
	charge = 0.0

func _execute_human_kick(p: Footballer, action: String, power: float, input: Vector3) -> void:
	var bp := ball.global_position
	var can_touch := ball_owner == p
	if ball_owner == null and p.kick_cooldown <= 0.0 and _hdist(p.global_position, bp) < 1.5 and bp.y < 1.2:
		can_touch = true  # disparo o pase al primer toque
	if not can_touch:
		return
	if ball_owner == p and p.touch_lead > TOUCH_FAR and not taker_locked:
		# El balón va por delante tras un toque largo: se golpea cuando el jugador lo alcanza.
		queued_kick = [action, power, input, 0.7]
		return
	if taker_locked and action == "shoot":
		action = "lob_pass" if restart_kind != Restart.KICKOFF else "pass_ball"
	if taker_locked and (restart_kind == Restart.THROW_IN or restart_kind == Restart.GOAL_KICK) and action == "through_pass":
		action = "pass_ball"
	if taker_locked and restart_kind == Restart.THROW_IN:
		action = "lob_pass"
	match action:
		"shoot":
			var aim_z := input.z * 3.0 if absf(input.z) > 0.2 else rng.randf_range(-1.5, 1.5)
			_shoot(p, power, aim_z)
		"through_pass":
			var runner := _pick_through_target(p, input)
			if runner != null:
				_through_pass(p, runner, power)
				_select(runner)
			else:
				var dir := input.normalized() if input.length() > 0.2 else p.forward()
				_pass_to_point(p, p.global_position + dir * lerpf(12.0, 30.0, power), false, power, true)
		"pass_ball", "lob_pass":
			var lofted := action == "lob_pass"
			var target := _pick_pass_target(p, input)
			if target != null:
				_pass_to(p, target, lofted, power)
				_select(target)
			else:
				var dir := input.normalized() if input.length() > 0.2 else p.forward()
				_pass_to_point(p, p.global_position + dir * lerpf(8.0, 35.0, power), lofted, power)

# ---------------------------------------------------------------- IA

func _cpu_factor(side: int) -> float:
	if side == human_team:
		return 0.85
	return [0.65, 1.0, 1.35][difficulty]

func _pick_chaser(side: int) -> Footballer:
	var best: Footballer = null
	var best_d := INF
	for p in squad(side):
		if p.is_goalkeeper() or p.kick_cooldown > 0.0:
			continue
		var d := _hdist(p.global_position, _predicted_ball(p.global_position))
		if d < best_d:
			best_d = d
			best = p
	return best

func _update_ai(delta: float) -> void:
	for side in 2:
		var has_ball := ball_owner != null and ball_owner.team == side
		var chaser: Footballer = null
		var cover: Footballer = null
		if not has_ball:
			if ball_owner == null:
				chaser = _pick_chaser(side)
			else:
				var own_goal := Vector3(-HALF_L * attack_dir(side), 0, 0)
				if side != human_team:
					chaser = _pick_chaser(side)
					cover = _closest_to(squad(side), ball.global_position.lerp(own_goal, 0.3), true, chaser)
				else:
					# El humano presiona; un compañero cubre la línea de pase hacia la portería.
					cover = _closest_to(squad(side), ball.global_position.lerp(own_goal, 0.3), true, selected)
		for p in squad(side):
			if p == selected:
				continue
			if p == ball_owner:
				_ai_with_ball(p, delta)
				continue
			if p.is_goalkeeper():
				_ai_goalkeeper(p, delta)
				continue
			var target: Vector3
			var urgent := false
			if p == chaser:
				target = _predicted_ball(p.global_position)
				urgent = true
				if ball_owner != null and taker_locked:
					# Respeta la distancia en las reanudaciones.
					var own_goal := Vector3(-HALF_L * attack_dir(side), 0, 0)
					target = ball.global_position + _flat(own_goal - ball.global_position).normalized() * 9.5
					urgent = false
			elif p == cover:
				var own_goal := Vector3(-HALF_L * attack_dir(side), 0, 0)
				target = ball.global_position.lerp(own_goal, 0.3)
			else:
				target = _anchor_for(p)
			_ai_move_to(p, target, urgent, delta)

func _anchor_for(p: Footballer) -> Vector3:
	var side := p.team
	var d := attack_dir(side)
	var bp := ball.global_position
	var ball_x := bp.x * d
	var ball_z := bp.z * d
	var in_possession := ball_owner != null and ball_owner.team == side
	var a := p.base_anchor
	var x := a.x + clampf(ball_x, -35.0, 35.0) * 0.55 + (8.0 if in_possession else -2.0)
	if in_possession and p.group in ["FW", "RW", "LW", "AM"]:
		x += 5.0
	x = clampf(x, -HALF_L + 5.0, HALF_L - 7.0)
	var z := a.z * (1.0 if in_possession else 0.75) + clampf(ball_z, -30.0, 30.0) * 0.3
	z = clampf(z, -HALF_W + 2.0, HALF_W - 2.0)
	return _to_world(side, Vector3(x, 0, z))

func _ai_move_to(p: Footballer, target: Vector3, urgent: bool, delta: float) -> void:
	var to := _flat(target - p.global_position)
	var dist := to.length()
	var speed: float
	if urgent:
		speed = p.sprint_speed() if dist > 3.0 else p.run_speed()
		speed *= minf(1.0, 0.92 + 0.08 * _cpu_factor(p.team))
	elif dist > 10.0:
		speed = p.run_speed() * 0.95
	elif dist > 2.0:
		speed = p.run_speed() * 0.6
	else:
		speed = dist * 1.2
	var desired := to.normalized() * speed if dist > 0.05 else Vector3.ZERO
	p.steer(desired, 26.0, delta, ball.global_position)

func _ai_with_ball(p: Footballer, delta: float) -> void:
	if _winding_up(p):
		p.steer(Vector3.ZERO, 30.0, delta)
		return
	var d := attack_dir(p.team)
	if taker_locked or p.is_goalkeeper():
		p.steer(Vector3.ZERO, 30.0, delta)
		if phase != Phase.PLAY:
			return
		p.decision_timer -= delta
		if p.decision_timer > 0.0:
			return
		if p.is_goalkeeper():
			var target := _best_ai_pass(p)
			if target != null:
				_pass_to(p, target, _hdist(target.global_position, p.global_position) > 25.0 or _lane_clearance(p, target) < 2.0)
			else:
				_pass_to_point(p, Vector3(d * 8.0, 0, rng.randf_range(-15.0, 15.0)), true)
			return
		_ai_restart_kick(p)
		return

	var pos := p.global_position
	var goal := Vector3(HALF_L * d, 0, 0)
	var to_goal := _flat(goal - pos)
	var dist := to_goal.length()
	var dir := to_goal / maxf(dist, 0.1)
	var opp := _nearest_opponent(p)
	var nd := _hdist(opp.global_position, pos) if opp != null else 99.0
	if opp != null and nd < 5.0:
		var away_v := _flat(pos - opp.global_position)
		var side_v := Vector3(-dir.z, 0, dir.x)
		if side_v.dot(away_v) < 0.0:
			side_v = -side_v
		dir = (dir + side_v * (5.0 - nd) / 5.0 * 0.9).normalized()
	if absf(pos.z) > HALF_W - 5.0:
		dir.z -= signf(pos.z) * 0.7
		dir = dir.normalized()
	var space := nd > 6.0
	var speed := p.sprint_speed() * 0.9 if space and dist > 22.0 else p.run_speed() * 0.88
	p.steer(dir * speed, 28.0, delta)

	p.decision_timer -= delta
	if p.decision_timer > 0.0 or p.touch_lead > TOUCH_FAR:
		return
	p.decision_timer = rng.randf_range(0.25, 0.5) / _cpu_factor(p.team)
	var shoot_chance := 0.0
	if dist < 17.0:
		shoot_chance = 0.7
	elif dist < 27.0:
		shoot_chance = 0.18 + p.data.shooting * 0.002
	if absf(pos.z) > 18.0:
		shoot_chance *= 0.3
	if rng.randf() < shoot_chance:
		var gk := _goalkeeper(1 - p.team)
		var sz := -signf(gk.global_position.z) if gk != null and absf(gk.global_position.z) > 0.3 else (1.0 if rng.randf() < 0.5 else -1.0)
		_shoot(p, rng.randf_range(0.5, 0.88), sz * rng.randf_range(2.0, 3.3))
		return
	var pressure := nd < 3.0
	var pass_chance := 0.3 if pressure else 0.04 + p.data.passing * 0.001
	if nd > 7.0 and dist > 25.0:
		pass_chance *= 0.4
	if rng.randf() < pass_chance:
		var runner := _ai_through_option(p) if rng.randf() < 0.45 else null
		if runner != null:
			_through_pass(p, runner, rng.randf_range(0.35, 0.75))
			return
		var target := _best_ai_pass(p)
		if target != null:
			var lofted := _lane_clearance(p, target) < 1.0 or _hdist(target.global_position, pos) > 32.0
			_pass_to(p, target, lofted, rng.randf_range(0.35, 0.7))

func _ai_restart_kick(p: Footballer) -> void:
	var d := attack_dir(p.team)
	match restart_kind:
		Restart.CORNER:
			var spot := Vector3(HALF_L * d - d * rng.randf_range(6.0, 12.0), 0, rng.randf_range(-6.0, 6.0))
			_pass_to_point(p, spot, true)
		Restart.KICKOFF:
			var target := _closest_to(squad(p.team), p.global_position, true, p)
			_pass_to(p, target, false, 0.2)
		_:
			var target := _best_ai_pass(p)
			if target == null:
				target = _closest_to(squad(p.team), p.global_position, true, p)
			_pass_to(p, target, restart_kind == Restart.THROW_IN)

func _ai_goalkeeper(p: Footballer, delta: float) -> void:
	var d := attack_dir(p.team)
	var goal_x := -HALF_L * d
	var bp := ball.global_position
	var bv := ball.linear_velocity
	var target := Vector3.ZERO
	var urgent := false
	if ball_owner == null and bv.x * -d > 4.0:
		var line_x := goal_x + d * 1.0
		var t := (line_x - bp.x) / bv.x
		if t > 0.0 and t < 1.6:
			var cross_z := bp.z + bv.z * t
			if absf(cross_z) < GOAL_HALF_W + 1.5:
				target = Vector3(line_x, 0, clampf(cross_z, -GOAL_HALF_W + 0.2, GOAL_HALF_W - 0.2))
				urgent = true
				if t < 0.3 and _flat(bv).length() > 12.0:
					_gk_reach_visual(p, Vector3(line_x, bp.y, cross_z), false, 0.9)
	if not urgent:
		var everyone := _all_players()
		var closest := _closest_to(everyone, bp, false)
		if ball_owner == null and _in_own_box(p.team, bp) and closest == p and _flat(bv).length() < 14.0:
			target = bp
			urgent = true
		else:
			var to_ball := _flat(bp - Vector3(goal_x, 0, 0))
			var out := clampf(to_ball.length() * 0.1, 1.0, 5.5)
			if ball_owner != null and ball_owner.team == p.team:
				out = 8.0
			target = Vector3(goal_x, 0, 0) + to_ball.normalized() * out
			target.z = clampf(target.z, -GOAL_HALF_W, GOAL_HALF_W)
	var to := _flat(target - p.global_position)
	var speed := p.run_speed() * (0.85 + p.data.rating * 0.002) if urgent else p.run_speed() * 0.8
	var desired := to.normalized() * minf(speed, to.length() * 4.0) if to.length() > 0.05 else Vector3.ZERO
	p.steer(desired, 45.0 if urgent else 25.0, delta, bp)
	# Se desplaza de lado sin dejar de mirar al balón.
	var to_ball := _flat(bp - p.global_position)
	if _flat(p.velocity).length() < 4.0 and to_ball.length() > 0.5:
		p.rotation.y = lerp_angle(p.rotation.y, atan2(to_ball.x, to_ball.z), minf(1.0, delta * 10.0))

# ---------------------------------------------------------------- posesión

func _update_possession(delta: float) -> void:
	if ball_owner != null:
		if not taker_locked:
			_contest(delta)
		return
	if launch_grace > 0.0:
		return
	var bp := ball.global_position
	var bspeed := ball.linear_velocity.length()
	var best: Footballer = null
	var best_d := INF
	for p in _all_players():
		if p.kick_cooldown > 0.0 or p.stun_timer > 0.0:
			continue
		var dx := _hdist(p.global_position, bp)
		var reach := CONTROL_RADIUS
		var max_h := 1.0
		if p.is_goalkeeper() and _in_own_box(p.team, bp):
			reach = GK_REACH
			max_h = 2.6
		if dx < reach and bp.y < max_h and dx < best_d:
			best = p
			best_d = dx
		elif dx < 0.8 and bp.y >= 1.2 and bp.y < 2.2 and not p.is_goalkeeper():
			_header(p)
			return
	if best == null:
		return
	if best.is_goalkeeper() and bspeed > 14.0 and _in_own_box(best.team, bp):
		# Tiro que llega al portero: lo para (y a veces lo bloca) o se le escapa. Cuesta más
		# cuanto más rápido viene y más lejos del cuerpo pasa.
		# La distancia que cuenta es por dónde pasa el balón respecto al portero (no dónde está
		# ahora): la menor distancia de su trayectoria al cuerpo, más si va alto, junto al larguero.
		var miss := best_d
		var vh := _flat(ball.linear_velocity)
		var rel := _flat(best.global_position - bp)
		if vh.length() > 1.0 and rel.dot(vh) > 0.0:
			var dir_h := vh.normalized()
			miss = absf(rel.x * dir_h.z - rel.z * dir_h.x)
		miss += maxf(0.0, bp.y - 1.9) * 0.8
		best_d = miss
		var save := clampf(0.75 + (best.data.rating - 75) * 0.012 - (bspeed - 14.0) * 0.012 - miss * 0.22, 0.15, 0.95)
		if rng.randf() > save:
			best.kick_cooldown = 1.0
			_gk_reach_visual(best, bp, false, 0.55)
			_stat("portero_batido")
			return  # el portero no llega: el balón sigue su trayectoria
		if bspeed > 24.0 or best_d > 0.9 or rng.randf() < 0.35:
			_gk_reach_visual(best, bp, false, 0.55)
			var v := ball.linear_velocity
			ball.linear_velocity = Vector3(-v.x * 0.3, absf(v.y) * 0.4 + 2.0, v.z * 0.5 + rng.randf_range(-5.0, 5.0))
			lob_check = Vector3.INF
			best.kick_cooldown = 0.8
			last_touch_team = best.team
			_stat("parada")
			_show_message("¡Paradón de %s!" % best.data.player_name, 1.2)
			return
		_stat("blocaje")
		_gk_reach_visual(best, bp, true, 0.55)
		_show_message("Atrapa %s" % best.data.player_name, 1.0)
	elif bspeed > 19.0 and not best.is_goalkeeper():
		if rng.randf() > 0.5:
			best.kick_cooldown = 0.25
			ball.linear_velocity *= 0.7
			last_touch_team = best.team
			return
	var from_rival := last_touch_team != best.team
	if not best.is_goalkeeper() and bspeed > 7.0:
		# Controlar un balón que llega con fuerza frena un momento (menos cuanto mejor regatea).
		best.control_timer = minf(0.28, (bspeed - 7.0) * 0.022) * lerpf(1.25, 0.7, best.data.dribbling / 100.0)
	_give_ball(best, false)
	if best.is_goalkeeper() and from_rival and _in_own_box(best.team, bp):
		# Lo bloca con las manos: lo sujeta un momento antes de sacar.
		gk_hands = best
		best.decision_timer = rng.randf_range(0.9, 1.5)
		if bp.y > 0.4 and not best.visual.is_busy():
			best.visual.play_catch()

# Animación del portero al llegar al balón: estirada si está lejos del cuerpo, blocaje si no.
func _gk_reach_visual(gk: Footballer, point: Vector3, catching: bool, dive_from: float) -> void:
	if gk.visual.is_busy():
		return
	var lateral := (point - gk.global_position).dot(gk.global_transform.basis.x)
	if absf(lateral) > dive_from:
		gk.visual.play_dive(lateral > 0.0)
	elif catching or point.y > 0.5:
		gk.visual.play_catch()

func _contest(delta: float) -> void:
	var owner_p := ball_owner
	if owner_p == gk_hands:
		return  # no se le puede disputar el balón al portero que lo tiene en las manos
	var bp := ball.global_position
	for p in squad(1 - owner_p.team):
		if p.stun_timer > 0.0:
			continue
		var dist := _hdist(p.global_position, bp)
		if p.tackle_timer > 0.0 and not p.tackle_resolved and dist < 1.4:
			p.tackle_resolved = true
			var chance := clampf(0.55 + (p.data.defending - owner_p.data.dribbling) * 0.012, 0.2, 0.85)
			if rng.randf() < chance:
				_steal(p, owner_p)
			else:
				p.stun_timer = 0.7
				p.tackle_timer = 0.0
				p.visual.play_stumble()
			return
		if dist < 1.05:
			var is_human := p == selected
			var rate := 0.35 if is_human else 0.9 * _cpu_factor(p.team)
			rate *= clampf(1.0 + (p.data.defending - owner_p.data.dribbling) * 0.03, 0.3, 2.0)
			if owner_p.touch_lead > 1.1:
				rate *= 2.2  # toque largo: el balón está suelto un momento
			if rng.randf() < rate * delta:
				_steal(p, owner_p)
				return

func _steal(p: Footballer, victim: Footballer) -> void:
	_stat("robo")
	victim.stun_timer = 0.45
	victim.visual.play_stumble()
	if p.tackle_timer <= 0.0 and not p.visual.is_busy() and fx_rng.randf() < 0.5:
		p.visual.play_tackle()
	_give_ball(p, false)

# ---------------------------------------------------------------- estadio y ambiente

func _apply_stadium(s: int, t: int) -> void:
	stadium_index = s
	time_index = t
	if is_instance_valid(stadium):
		for g in stadium.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).material_override = null
		remove_child(stadium)
		stadium.queue_free()
	stadium = Stadium.create(s, t)
	add_child(stadium)
	var shade := stadium.shadow_setup()
	var shade_lights: Array[Vector3] = []
	shade_lights.assign(shade["lights"])
	ground_shadows.configure(shade_lights, float(shade["streak"]), float(shade["contact"]))
	if not kits[0].is_empty():
		_dress_crowd()

# El público lleva los colores de las camisetas de cada equipo.
func _dress_crowd() -> void:
	var colors := []
	for side in 2:
		var field: Dictionary = kits[side]["field"]
		colors.append([field["primary"], field["secondary"]])
	stadium.setup_crowd(colors[0], colors[1])
	stadium.setup_flags(FlagArt.texture_for(team_info[0]), FlagArt.texture_for(team_info[1]))

func _update_ambience(delta: float) -> void:
	var owner_side := ball_owner.team if ball_owner != null else -1
	var bx := ball.global_position.x if ball != null and phase != Phase.MENU else 0.0
	stadium.update(delta, bx, owner_side)
	if phase == Phase.CEREMONY:
		stadium.set_scoreboard("¡CAMPEONES!\n%s" % str(team_info[ceremony_side]["name"]).to_upper())
	elif phase != Phase.MENU and not team_info[0].is_empty():
		stadium.set_scoreboard("%s  %d - %d  %s\n%s" % [str(team_info[0]["short"]), score[0], score[1], str(team_info[1]["short"]), _format_clock()])
	else:
		stadium.set_scoreboard("FOOTBALL LEGACY 3D")
	# La red se comba cuando el balón llega al fondo (o se frena contra ella) y vuelve oscilando.
	if net_pending >= 0:
		net_wait -= delta
		var bp := ball.global_position
		if absf(bp.x) > HALF_L + 1.2 or ball.linear_velocity.length() < net_speed * 0.45 or net_wait <= 0.0:
			net_vel[net_pending] += clampf(net_speed * 0.16, 1.0, 4.5)
			net_mats[net_pending].set_shader_parameter("bulge_center", _net_contact(bp))
			net_pending = -1
	for i in 2:
		if absf(net_bulge[i]) < 0.0005 and absf(net_vel[i]) < 0.0005:
			continue
		net_vel[i] += (-120.0 * net_bulge[i] - 6.5 * net_vel[i]) * delta
		net_bulge[i] += net_vel[i] * delta
		net_mats[i].set_shader_parameter("bulge", net_bulge[i])

# Punto del paño más cercano al balón (fondo, techo o lateral): ahí se centra la comba.
func _net_contact(bp: Vector3) -> Vector3:
	var back := HALF_L + PitchBuilder.NET_DEPTH + PitchBuilder.POST_R * 2.0
	var to_back := back - absf(bp.x)
	var to_top := GOAL_H - bp.y
	var to_side := GOAL_HALF_W - absf(bp.z)
	if to_back <= to_top and to_back <= to_side:
		return Vector3(signf(bp.x) * back, bp.y, bp.z)
	if to_top <= to_side:
		return Vector3(bp.x, GOAL_H, bp.z)
	return Vector3(bp.x, bp.y, signf(bp.z) * GOAL_HALF_W)

# ---------------------------------------------------------------- cámara y HUD

func camera_kind() -> int:
	return int(options["camera"])

func _place_camera(delta: float) -> void:
	if viewer_active:
		_place_viewer_camera(delta)
		return
	if phase == Phase.CEREMONY and is_instance_valid(ceremony):
		ceremony.place_camera(camera, delta)
		return
	var kind := camera_kind()
	camera.fov = move_toward(camera.fov, float(CameraRig.FOV[kind]), delta * 20.0)
	if phase == Phase.MENU:
		# Vuelta lenta por dentro del estadio detrás del menú.
		menu_angle += delta * 0.05
		camera.global_position = Vector3(sin(menu_angle) * 58.0, 24.0, cos(menu_angle) * 40.0)
		camera.look_at(Vector3(0, 3.0, 0), Vector3.UP)
		cam_focus = Vector3.ZERO
		return
	if intro_time > 0.0:
		# Presentación: del aire hasta el plano de juego. La altura depende de la distancia al
		# centro, de modo que la cámara sólo baja cuando ya está dentro del anillo de cubiertas
		# (sin atravesar ninguna) y acaba justo en la posición de juego de la cámara elegida.
		var u := smoothstep(0.0, 1.0, 1.0 - intro_time / INTRO_LEN)
		camera.global_position = intro_camera_point(kind, u)
		camera.look_at(Vector3(0, 4.0, 0).lerp(CameraRig.look_for(kind, Vector3.ZERO), u), Vector3.UP)
		cam_focus = Vector3.ZERO
		return
	var bp := ball.global_position if ball != null else Vector3.ZERO
	var focus := CameraRig.focus_for(kind, bp, HALF_L)
	cam_focus = cam_focus.lerp(focus, minf(1.0, delta * float(CameraRig.FOLLOW_RATE[kind])))
	var cam_pos := CameraRig.position_for(kind, cam_focus)
	var cam_look := CameraRig.look_for(kind, cam_focus)
	# Primer plano del goleador durante la celebración.
	var has_close := is_instance_valid(close_target)
	var want_close := 1.0 if has_close and phase == Phase.GOAL and phase_timer < 3.3 else 0.0
	close_blend = move_toward(close_blend, want_close, delta * 1.1)
	if close_blend > 0.0 and has_close:
		var sp := close_target.global_position
		var t := smoothstep(0.0, 1.0, close_blend)
		cam_pos = cam_pos.lerp(_close_cam_spot(close_target), t)
		cam_look = cam_look.lerp(sp + Vector3(0, 1.1, 0), t)
	camera.global_position = cam_pos
	camera.look_at(cam_look, Vector3.UP)

# Recorrido de la presentación (u de 0 a 1): baja en espiral desde 130 m de radio y 82 m de
# altura hasta el sitio de la cámara de juego, siempre por encima de las cubiertas.
static func intro_camera_point(kind: int, u: float) -> Vector3:
	var end := CameraRig.position_for(kind, Vector3.ZERO)
	var a := lerpf(-1.25, 0.0, u)
	var r := lerpf(130.0, end.z, u)
	var h := end.y + (82.0 - end.y) * sqrt(maxf(0.0, (r - end.z) / (130.0 - end.z)))
	return Vector3(sin(a) * r, h, cos(a) * r)

# Sitio de la cámara del primer plano: a un lado del protagonista, hacia el centro del campo.
func _close_cam_spot(p: Footballer) -> Vector3:
	var sp := p.global_position
	var side_x := -attack_dir(p.team) * 2.4
	var side_z := 6.8 if sp.z < 22.0 else -6.8
	return sp + Vector3(side_x, 2.0, side_z)

func _format_clock() -> String:
	var game_seconds := int(clock / half_seconds * 2700.0) + (2700 if half == 2 else 0)
	return "%02d:%02d" % [game_seconds / 60, game_seconds % 60]

func _minute() -> int:
	var game_seconds := int(clock / half_seconds * 2700.0)
	return mini(game_seconds / 60 + 1, 45) + (45 if half == 2 else 0)

func _update_hud(delta: float) -> void:
	if team_info[0].is_empty():
		return
	match_hud.update_hud(delta, score, _format_clock(), half, selected, charge, charge_action != "")

func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	return l

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	match_hud = MatchHud.new()
	match_hud.game = self
	match_hud.visible = false
	match_hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.add_child(match_hud)
	radar = match_hud.radar
	radar.game = self

# ---------------------------------------------------------------- pantallas y modos

func _set_screen(node: Control) -> void:
	_close_screen()
	screen = node
	hud.add_child(node)

func _close_screen() -> void:
	if is_instance_valid(screen):
		screen.queue_free()
	screen = null

func _kit_for_team(team_index: int) -> Dictionary:
	return team_kit(all_teams[team_index], 0)

func _show_menu() -> void:
	_close_pause()
	_stop_ceremony()
	phase = Phase.MENU
	intro_time = 0.0
	_clear_squads()
	_release_ball()
	_place_ball(Vector3(0, BALL_R, 0))
	match_hud.visible = false
	var menu := MainMenu.new()
	menu.chosen.connect(_on_mode_chosen)
	_set_screen(menu)

func _on_mode_chosen(mode: String) -> void:
	match mode:
		"amistoso":
			_show_setup(false)
		"copa":
			_show_setup(true)
		"plantillas":
			_close_screen()
			_open_viewer(int(settings["home"]))
		"opciones":
			_show_options()
		"salir":
			get_tree().quit()

func _show_setup(for_cup: bool) -> void:
	settings["camera"] = options["camera"]
	settings["stadium"] = stadium_index
	settings["time"] = time_index
	var setup := MatchSetup.new()
	setup.setup(all_teams, settings, for_cup, _kit_for_team, _apply_stadium)
	setup.confirmed.connect(_on_setup_confirmed.bind(for_cup))
	setup.back.connect(_show_menu)
	_set_screen(setup)

func _on_setup_confirmed(chosen_settings: Dictionary, for_cup: bool) -> void:
	settings = chosen_settings.duplicate()
	options["camera"] = int(settings["camera"])
	difficulty = int(settings["difficulty"])
	half_seconds = HALF_LENGTH_OPTIONS[int(settings["length"])]
	if for_cup:
		cup = Cup.create(all_teams, int(settings["home"]))
		_show_cup(true)
	else:
		cup = null
		_show_lineup(int(settings["home"]), int(settings["away"]))

# Alineación del equipo del jugador antes del partido.
func _show_lineup(home_index: int, away_index: int) -> void:
	if int(team_setup[0].get("team", -1)) != home_index:
		team_setup[0] = _default_setup(home_index)
	var lineup := TeamScreen.new()
	lineup.setup(all_teams[home_index], _kit_for_team(home_index), str(team_setup[0]["formation"]), team_setup[0]["slots"], "¡A jugar!")
	lineup.done.connect(_on_lineup_done.bind(home_index, away_index))
	lineup.back.connect(_on_lineup_back)
	_set_screen(lineup)

func _on_lineup_done(formation: String, slots: Array[int], home_index: int, away_index: int) -> void:
	team_setup[0] = {"team": home_index, "formation": formation, "slots": slots.duplicate()}
	human_team = 0
	_start_match(home_index, away_index)

func _on_lineup_back() -> void:
	if cup != null:
		_show_cup()
	else:
		_show_setup(false)

# Grupos y cuadro de la copa (con draw_anim, presentando el sorteo).
func _show_cup(draw_anim := false) -> void:
	var view := CupScreen.new()
	view.setup(cup, _kit_for_team, draw_anim)
	view.play.connect(_on_cup_play)
	view.leave.connect(_on_cup_leave)
	_set_screen(view)

# Presentación del partido de la copa que toca y, tras ella, la alineación. La final se juega
# siempre en el Estadio Olímpico Sierra, de noche; el resto, en el estadio y a la hora elegidos.
func _on_cup_play() -> void:
	var next := cup.next_user_match()
	if next.size() != 2:
		return
	var want_stadium := FINAL_STADIUM if cup.is_final() else int(settings["stadium"])
	var want_time := FINAL_TIME if cup.is_final() else int(settings["time"])
	if want_stadium != stadium_index or want_time != time_index:
		_apply_stadium(want_stadium, want_time)
	var card := PhaseCard.new()
	card.setup(cup, int(next[0]), int(next[1]), _kit_for_team, stadium.title())
	card.done.connect(_show_lineup.bind(int(next[0]), int(next[1])))
	card.back.connect(_show_cup)
	_set_screen(card)

func _on_cup_leave() -> void:
	cup = null
	_show_menu()

func _show_options() -> void:
	var view := OptionsScreen.new()
	view.setup(options)
	view.closed.connect(_show_menu)
	_set_screen(view)

# ---------------------------------------------------------------- pausa

func _open_pause() -> void:
	if is_instance_valid(pause_menu):
		return
	charge_action = ""
	charge = 0.0
	get_tree().paused = true
	pause_menu = PauseMenu.new()
	pause_menu.camera_kind = camera_kind()
	pause_menu.score_text = "%s %d - %d %s · %s" % [str(team_info[0]["short"]), score[0], score[1], str(team_info[1]["short"]), _format_clock()]
	pause_menu.resume.connect(_close_pause)
	pause_menu.lineup.connect(_pause_lineup)
	pause_menu.camera_changed.connect(_on_pause_camera)
	pause_menu.quit_match.connect(_quit_match)
	hud.add_child(pause_menu)

func _close_pause() -> void:
	if is_instance_valid(pause_menu):
		pause_menu.queue_free()
	pause_menu = null
	if get_tree().paused:
		get_tree().paused = false
		input_guard = 0.25

func _on_pause_camera(kind: int) -> void:
	options["camera"] = kind

func _pause_lineup() -> void:
	var setup: Dictionary = team_setup[human_team]
	var lineup := TeamScreen.new()
	lineup.process_mode = Node.PROCESS_MODE_ALWAYS
	lineup.setup(team_info[human_team], kits[human_team]["field"], str(setup["formation"]), setup["slots"], "Volver al partido")
	lineup.done.connect(_on_pause_lineup_done.bind(lineup))
	lineup.back.connect(_on_pause_lineup_back.bind(lineup))
	pause_menu.visible = false
	pause_menu.set_process_unhandled_input(false)
	hud.add_child(lineup)

func _on_pause_lineup_done(formation: String, slots: Array[int], lineup: TeamScreen) -> void:
	team_setup[human_team] = {"team": match_teams[human_team], "formation": formation, "slots": slots.duplicate()}
	_apply_lineup(human_team)
	_on_pause_lineup_back(lineup)

func _on_pause_lineup_back(lineup: TeamScreen) -> void:
	lineup.queue_free()
	if is_instance_valid(pause_menu):
		pause_menu.visible = true
		pause_menu.set_process_unhandled_input(true)
		pause_menu.focus_first()

func _quit_match() -> void:
	cup = null
	_show_menu()

# ---------------------------------------------------------------- final del partido

# Autotest: energía de cada equipo (mínima, mediana y media por línea).
func _print_stamina(moment: String) -> void:
	for side in 2:
		var all: Array[float] = []
		var by_line := {}
		for p in squad(side):
			all.append(p.stamina)
			var line := Formations.line(p.role)
			if not by_line.has(line):
				by_line[line] = []
			(by_line[line] as Array).append(p.stamina)
		all.sort()
		var parts: Array[String] = []
		for line in by_line:
			var values: Array = by_line[line]
			var total := 0.0
			for v in values:
				total += float(v)
			parts.append("%s %.2f" % [["POR", "DEF", "MED", "DEL"][int(line)], total / values.size()])
		print("energía %s %s: mínima %.2f, mediana %.2f (%s)" % [moment, str(team_info[side]["short"]), all[0], all[all.size() / 2], ", ".join(parts)])

func _show_fulltime() -> void:
	if autotest:
		print("estadísticas: ", stats)
		print("partido: ", match_stats)
		print("goles: ", goal_log)
		_print_stamina("final")
		print("FINAL  %s %d - %d %s" % [str(team_info[0]["short"]), score[0], score[1], str(team_info[1]["short"])])
		get_tree().quit()
		return
	match_hud.visible = false
	var result := ResultScreen.new()
	if cup != null:
		# En la fase de grupos vale el empate; en las eliminatorias se decide en los penaltis.
		var round_name := cup.round_title()
		var was_final := cup.is_final()
		if score[0] == score[1] and cup.is_knockout():
			penalties = cup.shootout(match_teams[0], match_teams[1])
		result.title = "%s · %s" % [Cup.TITLE, round_name]
		cup.record_user_match(match_teams[0], match_teams[1], score, penalties)
		result.buttons = [["Entrega del trofeo", "ceremony"]] if was_final else [["Continuar", "cup"]]
	else:
		result.title = "Partido amistoso · Final"
		result.buttons = [["Menú principal", "menu"], ["Revancha", "again"]]
	result.names = [str(team_info[0]["name"]), str(team_info[1]["name"])]
	result.kits = [kits[0]["field"], kits[1]["field"]]
	result.teams = [team_info[0], team_info[1]]
	result.score = score.duplicate()
	result.pens = penalties
	result.goals = goal_log.duplicate()
	result.stats = _stats_table()
	result.chosen.connect(_on_result_chosen)
	_set_screen(result)

func _stats_table() -> Dictionary:
	var poss: Array = match_stats["poss"]
	var total := maxf(0.001, float(poss[0]) + float(poss[1]))
	var p0 := roundi(float(poss[0]) / total * 100.0)
	return {
		"Posesión": ["%d %%" % p0, "%d %%" % (100 - p0)],
		"Tiros": match_stats["shots"],
		"Tiros a puerta": match_stats["on_target"],
		"Córneres": match_stats["corners"],
	}

func _on_result_chosen(key: String) -> void:
	match key:
		"cup":
			_show_cup()
		"ceremony":
			_start_ceremony(0 if cup.champion() == match_teams[0] else 1)
		"again":
			_show_lineup(match_teams[0], match_teams[1])
		_:
			_show_menu()

# ---------------------------------------------------------------- entrega del trofeo

# Tras la final: los campeones (side) celebran con la copa en el campo y su afición estalla.
func _start_ceremony(side: int) -> void:
	_stop_ceremony()
	_close_pause()
	phase = Phase.CEREMONY
	ceremony_side = side
	match_hud.visible = false
	_release_ball()
	ball.visible = false
	ball.freeze = true
	var field: Dictionary = kits[side]["field"]
	var palette: Array[Color] = []
	palette.append(field["primary"])
	palette.append(field["secondary"])
	ceremony = Ceremony.new()
	ceremony.setup(squad(side).duplicate(), squad(1 - side).duplicate(), palette, stadium.time_of_day)
	add_child(ceremony)
	stadium.celebrate(side)
	var banner := ChampionBanner.new()
	var user_team: Dictionary = team_info[human_team] if human_team >= 0 else {}
	banner.setup(team_info[side], field, side == human_team, user_team)
	banner.skip.connect(ceremony.skip_to_lift)
	banner.continue_pressed.connect(_on_ceremony_continue)
	ceremony.lifted.connect(banner.reveal)
	_set_screen(banner)

# La fiesta sigue detrás del cuadro final de la copa.
func _on_ceremony_continue() -> void:
	if cup != null:
		_show_cup()
	else:
		_show_menu()

func _stop_ceremony() -> void:
	if is_instance_valid(ceremony):
		ceremony.release()
		ceremony.queue_free()
		stadium.calm()
	ceremony = null
	if ball != null and ball.freeze:
		ball.freeze = false
		ball.visible = true

# ---------------------------------------------------------------- visor de plantillas

const VIEWER_ORIGIN := Vector3(0.0, 0.0, 22.0)
const VIEWER_SPACING := 4.0

var viewer_active := false
var viewer_team := 0
var viewer_index := 0
var viewer_angle := 0.0
var viewer_spin := true
var viewer_dist := 2.5
var viewer_players: Array[Footballer] = []
var viewer_panel: PanelContainer
var viewer_label: Label
var viewer_cam_pos := Vector3.ZERO

func _open_viewer(team_index: int) -> void:
	_close_viewer(false)
	_close_screen()
	phase = Phase.MENU
	viewer_active = true
	viewer_team = posmod(team_index, all_teams.size())
	viewer_index = 0
	for p in _all_players():
		p.visible = false
	var team: Dictionary = all_teams[viewer_team]
	var field := team_kit(team, 0)
	var keeper := keeper_kit(Color(0.2, 0.75, 0.3))
	var players: Array = team["players"]
	for i in players.size():
		var pd := players[i] as PlayerData
		var p := Footballer.new()
		p.setup(pd, 0, keeper if Footballer.group_for(pd.position) == "GK" else field)
		add_child(p)
		p.global_position = VIEWER_ORIGIN + Vector3((i - (players.size() - 1) / 2.0) * VIEWER_SPACING, 0.0, 0.0)
		p.face(Vector3(0, 0, 1))
		viewer_players.append(p)
	_build_viewer_ui()
	_update_viewer_label()
	viewer_cam_pos = _viewer_camera_spot()

func _close_viewer(back_to_menu := true) -> void:
	for p in viewer_players:
		p.queue_free()
	viewer_players.clear()
	viewer_active = false
	if is_instance_valid(viewer_panel):
		viewer_panel.queue_free()
	for p in _all_players():
		p.visible = true
	if back_to_menu:
		_show_menu()

func _viewer_step(step: int) -> void:
	if viewer_players.is_empty():
		return
	viewer_index = posmod(viewer_index + step, viewer_players.size())
	_update_viewer_label()

func _viewer_input() -> void:
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("move_left"):
		_viewer_step(-1)
	elif Input.is_action_just_pressed("ui_right") or Input.is_action_just_pressed("move_right"):
		_viewer_step(1)
	elif Input.is_action_just_pressed("ui_cancel"):
		_close_viewer()

func _viewer_camera_spot() -> Vector3:
	var p := viewer_players[viewer_index]
	var eye := PlayerVisual.EYE_HEIGHT * p.look.height_scale
	return p.global_position + Vector3(sin(viewer_angle) * viewer_dist, lerpf(eye * 0.88, eye - 0.01, _viewer_zoom()), cos(viewer_angle) * viewer_dist)

func _viewer_zoom() -> float:
	return clampf((2.5 - viewer_dist) / 1.6, 0.0, 1.0)

func _place_viewer_camera(delta: float) -> void:
	if viewer_players.is_empty():
		return
	if viewer_spin:
		viewer_angle += delta * 0.42
	var p := viewer_players[viewer_index]
	viewer_cam_pos = viewer_cam_pos.lerp(_viewer_camera_spot(), minf(1.0, delta * 3.0))
	camera.global_position = viewer_cam_pos
	var eye := PlayerVisual.EYE_HEIGHT * p.look.height_scale
	camera.look_at(p.global_position + Vector3.UP * lerpf(eye * 0.69, eye - 0.035, _viewer_zoom()), Vector3.UP)
	for q in viewer_players:
		q.visual.set_look(camera.global_position)

func _update_viewer_label() -> void:
	if viewer_label == null or viewer_players.is_empty():
		return
	var p := viewer_players[viewer_index]
	var team: Dictionary = all_teams[viewer_team]
	viewer_label.text = "%s\n%d · %s   %s · media %d" % [str(team["name"]), p.data.number, p.data.player_name, p.data.position, p.data.rating]

func _build_viewer_ui() -> void:
	viewer_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.12, 0.82)
	style.set_content_margin_all(14)
	style.set_corner_radius_all(6)
	viewer_panel.add_theme_stylebox_override("panel", style)
	hud.add_child(viewer_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	viewer_panel.add_child(column)
	viewer_label = _label("", 20)
	viewer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(viewer_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	var buttons := [["◀ Anterior", func() -> void: _viewer_step(-1)], ["Siguiente ▶", func() -> void: _viewer_step(1)],
		["Girar", func() -> void: viewer_spin = not viewer_spin], ["Otro equipo", func() -> void: _open_viewer(viewer_team + 1)],
		["Volver", func() -> void: _close_viewer()]]
	for item: Array in buttons:
		var b := Button.new()
		b.text = str(item[0])
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(item[1] as Callable)
		row.add_child(b)
	viewer_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)

# ---------------------------------------------------------------- prueba automática

# --uishot=NOMBRE : captura una pantalla para revisarla sin jugar: menu, amistoso, copa,
# alineacion, opciones, resultado, pausa; de la copa, sorteo, grupos, cuadro, campeon, fase,
# fase_final y ceremonia (esta, con --at=segundos desde que empieza la entrega).
func _ui_shot(which: String) -> void:
	var wait := 1.2
	match which:
		"menu":
			_show_menu()
		"amistoso":
			_show_setup(false)
		"copa":
			_show_setup(true)
		"alineacion":
			_show_lineup(0, 1)
		"opciones":
			_show_options()
		"sorteo":
			cup = Cup.create(all_teams, 0, 7)
			_show_cup(true)
			wait = 2.4
		"grupos":
			cup = _test_cup(2)
			_show_cup()
		"cuadro":
			cup = _test_cup(4)
			_show_cup()
		"campeon":
			cup = _test_cup(99)
			_show_cup()
		"fase":
			cup = _test_cup(1)
			_on_cup_play()
			wait = 2.6
		"fase_final":
			cup = _test_cup(5)
			_on_cup_play()
			wait = 2.6
		"ceremonia":
			human_team = 0
			_start_match(0, 1)
			intro_time = 0.0
			match_hud.show_message("", 0.0)
			score = [2, 1]
			await get_tree().create_timer(0.6).timeout
			phase = Phase.FULLTIME
			_stop_all_players()
			_start_ceremony(0)
			wait = 7.0
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--at="):
					wait = float(a.substr(5))
		"resultado", "pausa", "pausa_controles", "partido":
			human_team = 0
			_start_match(0, 1)
			intro_time = 0.0
			phase_timer = 0.0
			match_hud.show_message("", 0.0)
			score = [2, 1]
			goal_log = [{"side": 0, "name": "Jugador A", "minute": 23, "own_goal": false},
				{"side": 1, "name": "Jugador B", "minute": 51, "own_goal": false},
				{"side": 0, "name": "Jugador C", "minute": 77, "own_goal": false}]
			match_stats = {"poss": [31.0, 26.0], "shots": [9, 6], "on_target": [5, 2], "corners": [4, 3]}
			await get_tree().create_timer(2.5).timeout
			if which == "resultado":
				phase = Phase.FULLTIME
				_stop_all_players()
				_show_fulltime()
			elif which.begins_with("pausa"):
				_open_pause()
				if which == "pausa_controles":
					pause_menu._toggle_controls()
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_path)
	get_tree().quit()

# Copa de prueba (siempre el mismo sorteo) en la que el jugador gana sus primeros partidos.
func _test_cup(wins: int) -> Cup:
	var c := Cup.create(all_teams, 0, 7)
	for i in wins:
		var next := c.next_user_match()
		if next.is_empty():
			break
		c.record_user_match(int(next[0]), int(next[1]), [2 + i % 2, i % 3] as Array[int], [])
	return c

func _save_shot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_path)
	print("captura guardada: ", shot_path)
	get_tree().quit()

func _set_action(action: String, pressed: bool) -> void:
	if pressed and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not pressed and Input.is_action_pressed(action):
		Input.action_release(action)
# godot --headless -- --autotest : partido CPU contra CPU acelerado que imprime eventos.

var autotest_human := false
var shot_path := ""
var shot_taken := 0
var goal_shot := false
var intro_shot := false
var net_shot := false

func _start_autotest(with_human: bool) -> void:
	autotest = true
	autotest_human = with_human
	half_seconds = 60.0
	human_team = 0 if with_human else -1
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 64
	# --teams=local,visitante elige los equipos por índice (por defecto, los dos primeros).
	var home_index := 0
	var away_index := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--teams="):
			var parts := a.substr(8).split(",")
			home_index = team_index_from_arg(parts[0], 0)
			away_index = team_index_from_arg(parts[1], 1) if parts.size() > 1 else (home_index + 1) % all_teams.size()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--half="):
			half_seconds = clampf(float(a.substr(7)), 10.0, 600.0)
	_start_match(home_index, away_index)

# Equipo de la línea de comandos: por índice (0, 1...) o por abreviatura (ARG, BRA, ROJ...).
func team_index_from_arg(text: String, fallback: int) -> int:
	if text.is_valid_int():
		return clampi(int(text), 0, all_teams.size() - 1)
	for i in all_teams.size():
		if str(all_teams[i]["short"]).to_upper() == text.strip_edges().to_upper():
			return i
	push_warning("Equipo desconocido: %s" % text)
	return fallback

func _autotest_tick(delta: float) -> void:
	autotest_log_timer += delta
	if shot_path != "" and shot_taken == 0:
		# El primer plano se captura al final de la celebración, cuando el goleador ya mira a cámara.
		var ready_shot := phase == Phase.GOAL and close_blend >= 1.0 and phase_timer < 1.2 if goal_shot else clock > 6.0
		if intro_shot:
			ready_shot = intro_time > 0.0 and intro_time < INTRO_LEN * 0.62
		elif net_shot:
			# Justo cuando la red llega a su máxima comba (normalmente aún con la cámara de juego).
			ready_shot = phase == Phase.GOAL and (
				(net_bulge[0] > 0.05 and net_vel[0] <= 0.0) or (net_bulge[1] > 0.05 and net_vel[1] <= 0.0))
		if ready_shot:
			shot_taken = 1
			_save_shot()
	if autotest_human:
		# Pulsaciones simuladas: corre hacia la portería rival, carga y suelta tiros, pases y cambios.
		var cycle := fmod(clock, 3.0)
		Input.action_press("move_right")
		_set_action("move_up", fmod(clock, 5.0) < 1.0)
		_set_action("sprint", cycle < 1.5)
		_set_action("shoot", cycle > 1.0 and cycle < 1.5)
		_set_action("pass_ball", cycle > 2.0 and cycle < 2.2)
		_set_action("lob_pass", fmod(clock, 7.0) > 6.0 and fmod(clock, 7.0) < 6.3)
		_set_action("through_pass", fmod(clock, 9.0) > 8.0 and fmod(clock, 9.0) < 8.2)
		_set_action("switch_player", fmod(clock, 4.0) < 0.05)
	var bp := ball.global_position
	if bp.y < -1.0 or is_nan(bp.x):
		push_error("Balón fuera del mundo: %s" % bp)
		get_tree().quit(1)
	if ball_owner == null:
		stats["t_suelto"] = float(stats.get("t_suelto", 0.0)) + delta
	else:
		stats["t_pos"] = float(stats.get("t_pos", 0.0)) + delta
	if autotest_log_timer >= 10.0:
		autotest_log_timer = 0.0
		var owner_name := ball_owner.data.player_name if ball_owner != null else "-"
		print("[%s] balón=(%.1f, %.2f, %.1f) poseedor=%s marcador=%d-%d" % [_format_clock(), bp.x, bp.y, bp.z, owner_name, score[0], score[1]])
