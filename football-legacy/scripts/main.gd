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

enum Phase { MENU, PLAY, RESTART, GOAL, HALFTIME, FULLTIME }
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
var charge_action := ""
var rng := RandomNumberGenerator.new()
var autotest := false
var autotest_log_timer := 0.0
var stats := {}

func _stat(key: String) -> void:
	stats[key] = int(stats.get(key, 0)) + 1

var camera: Camera3D
var cam_focus := Vector3.ZERO
var hud: CanvasLayer
var match_hud: Control
var score_label: Label
var clock_label: Label
var message_label: Label
var player_label: Label
var power_bar: ProgressBar
var radar: Radar
var menu_panel: PanelContainer
var home_option: OptionButton
var away_option: OptionButton
var difficulty_option: OptionButton
var length_option: OptionButton
var message_time := 0.0

func _ready() -> void:
	rng.randomize()
	all_teams = RosterDatabase.load_teams()
	PitchBuilder.build(self, HALF_L, HALF_W, GOAL_HALF_W, GOAL_H)
	_spawn_ball()
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.far = 600.0
	add_child(camera)
	camera.current = true
	_build_hud()
	_place_camera(1.0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_path = arg.substr(7)
	if "--menushot" in OS.get_cmdline_user_args():
		_show_menu()
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot_path)
		get_tree().quit()
		return
	if "--autotest" in OS.get_cmdline_user_args():
		_start_autotest("--human" in OS.get_cmdline_user_args())
	else:
		_show_menu()

# ---------------------------------------------------------------- bucles

func _process(delta: float) -> void:
	_place_camera(delta)
	if phase == Phase.MENU:
		return
	_update_hud(delta)
	if Input.is_action_just_pressed("ui_cancel") and phase != Phase.FULLTIME:
		_show_menu()

func _physics_process(delta: float) -> void:
	if phase == Phase.MENU or phase == Phase.FULLTIME:
		return
	for p in _all_players():
		p.tick(delta)
	launch_grace = maxf(0.0, launch_grace - delta)
	match phase:
		Phase.PLAY:
			clock += delta
			_update_human(delta, true)
			_update_ai(delta)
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
				p.steer(Vector3.ZERO, 10.0, delta)
			if phase_timer <= 0.0:
				if phase == Phase.HALFTIME:
					half = 2
					clock = 0.0
					_setup_kickoff(1)
				else:
					_setup_kickoff(kickoff_team)
	_ball_rolling_resistance(delta)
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
	if message_label != null:
		message_label.text = text
	message_time = seconds
	if autotest:
		print("[%s] %s" % [_format_clock(), text])

# ---------------------------------------------------------------- partido

func _start_match(home_index: int, away_index: int) -> void:
	team_info[0] = all_teams[home_index]
	team_info[1] = all_teams[away_index]
	for p in _all_players():
		p.queue_free()
	home.clear()
	away.clear()
	selected = null
	_make_kits()
	_build_squad(0)
	_build_squad(1)
	score = [0, 0]
	half = 1
	clock = 0.0
	if is_instance_valid(menu_panel):
		menu_panel.queue_free()
	match_hud.visible = true
	_setup_kickoff(0)

func _make_kits() -> void:
	var home_shirt: Color = team_info[0]["primary"]
	var away_shirt: Color = team_info[1]["primary"]
	var away_shorts: Color = team_info[1]["shorts"]
	if _color_distance(home_shirt, away_shirt) < 0.35:
		away_shirt = team_info[1]["secondary"]
		away_shorts = team_info[1]["primary"]
		if _color_distance(home_shirt, away_shirt) < 0.35:
			away_shirt = Color(0.9, 0.9, 0.9) if home_shirt.get_luminance() < 0.5 else Color(0.12, 0.12, 0.14)
	kits[0] = {"shirt": home_shirt, "shorts": team_info[0]["shorts"], "socks": home_shirt, "gk": Color(0.2, 0.75, 0.3)}
	kits[1] = {"shirt": away_shirt, "shorts": away_shorts, "socks": away_shirt, "gk": Color(0.95, 0.55, 0.1)}

func _color_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()

func _build_squad(side: int) -> void:
	var players: Array = team_info[side]["players"]
	var counts := {}
	for item: Variant in players:
		var g := Footballer.group_for((item as PlayerData).position)
		counts[g] = int(counts.get(g, 0)) + 1
	var seen := {}
	var kit := kits[side]
	for item: Variant in players:
		var pd := item as PlayerData
		var p := Footballer.new()
		var g := Footballer.group_for(pd.position)
		var shirt: Color = kit["gk"] if g == "GK" else kit["shirt"]
		var shorts: Color = Color(0.1, 0.1, 0.1) if g == "GK" else kit["shorts"]
		p.setup(pd, side, shirt, shorts, shirt)
		var k := int(seen.get(g, 0))
		seen[g] = k + 1
		var n := int(counts[g])
		var anchor := Footballer.group_anchor(g)
		anchor.z += (k - (n - 1) / 2.0) * Footballer.group_spacing(g)
		p.base_anchor = anchor
		add_child(p)
		squad(side).append(p)

func _setup_kickoff(team: int) -> void:
	_release_ball()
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
	var names := {Restart.THROW_IN: "Saque de banda", Restart.GOAL_KICK: "Saque de puerta", Restart.CORNER: "Saque de esquina"}
	_show_message("%s · %s" % [str(names[kind]), str(team_info[team]["short"])], 1.5)

func _check_rules() -> void:
	var bp := ball.global_position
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
	if absf(bp.z) > HALF_W + BALL_R:
		_setup_restart(Restart.THROW_IN, 1 - last_touch_team, Vector3(clampf(bp.x, -HALF_L + 1.0, HALF_L - 1.0), 0, signf(bp.z) * (HALF_W - 0.2)))

func _goal_scored(side: int) -> void:
	score[side] += 1
	_release_ball()
	phase = Phase.GOAL
	phase_timer = 3.0
	kickoff_team = 1 - side
	var scorer := ""
	if last_kicker != null:
		scorer = last_kicker.data.player_name
		if last_kicker.team != side:
			scorer += " (p.p.)"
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
		_show_fulltime()

# ---------------------------------------------------------------- balón

func _spawn_ball() -> void:
	ball = RigidBody3D.new()
	ball.name = "Ball"
	ball.mass = 0.43
	ball.linear_damp = 0.05
	ball.angular_damp = 0.5
	ball.continuous_cd = true
	ball.can_sleep = false
	ball.collision_layer = 4
	ball.collision_mask = 1
	var phys := PhysicsMaterial.new()
	phys.bounce = 0.4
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

# Conducción: el balón va unos centímetros por delante del jugador; al correr, toques más largos.
func _carry_ball(delta: float) -> void:
	var p := ball_owner
	var speed := _flat(p.velocity).length()
	var reach := 0.5 + clampf(speed / 10.0, 0.0, 1.0) * 0.4
	var target := p.global_position + p.forward() * reach
	target.y = BALL_R
	var bp := ball.global_position
	if _hdist(bp, target) > 3.0:
		_stat("perdida_conduccion")
		_release_ball()
		return
	var gain := minf(12.0, 0.8 / maxf(delta, 0.001))
	var v := _flat(p.velocity) + (target - bp) * gain
	v.y = (BALL_R - bp.y) * gain
	ball.linear_velocity = v
	ball.angular_velocity = Vector3(v.z, 0.0, -v.x) / BALL_R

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

# Velocidad inicial de un pase raso para que llegue a `distance` con `arrive` m/s.
func _ground_speed_for(distance: float, arrive: float) -> float:
	var s := arrive
	var x := 0.0
	var step := 0.25
	while x < distance:
		s += (0.9 + 0.22 * s) / s * step
		x += step
	return minf(s, 32.0)

func _launch(p: Footballer, vel: Vector3) -> void:
	_release_ball()
	var bp := ball.global_position
	if bp.y < BALL_R:
		_place_ball(Vector3(bp.x, BALL_R, bp.z))
	ball.linear_velocity = vel
	var h := _flat(vel)
	ball.angular_velocity = Vector3(h.z, 0.0, -h.x) / BALL_R * 0.5
	p.kick_cooldown = 0.4
	launch_grace = 0.18 if h.length() > 6.0 else 0.0
	p.face(h)
	p.visual.play_kick()
	last_touch_team = p.team
	last_kicker = p

# ---------------------------------------------------------------- acciones

func _shoot(p: Footballer, power: float, aim_z: float) -> void:
	_stat("tiro")
	var d := attack_dir(p.team)
	var bp := ball.global_position
	var acc := p.data.shooting / 100.0
	var target := Vector3(HALF_L * d, 0.0, aim_z)
	var opp := _nearest_opponent(p)
	var pressure := 1.0 if opp != null and _hdist(opp.global_position, p.global_position) < 2.5 else 0.0
	var err := (1.15 - acc) * 2.6 + power * power * 1.1 + pressure * 1.2
	target.z += rng.randf_range(-err, err)
	var h_target := lerpf(0.3, 1.9, power * 0.85) + rng.randf_range(-0.35, 0.35) + maxf(0.0, power - 0.82) * rng.randf_range(0.0, 9.0)
	var speed := lerpf(15.0, 31.0, power) * (0.86 + acc * 0.18)
	var dir := _flat(target - bp)
	var dist := maxf(dir.length(), 1.0)
	dir /= dist
	var t := dist / speed
	var vy := clampf((h_target - bp.y) / t + 0.5 * GRAVITY * t, 0.4, 14.0)
	_launch(p, dir * speed + Vector3.UP * vy)

func _pass_to(p: Footballer, target: Footballer, lofted: bool, power := 0.5) -> void:
	var bp := ball.global_position
	var dist := _hdist(bp, target.global_position)
	var lead_time := dist / 15.0 if not lofted else 0.6 + dist * 0.022
	var dest := target.global_position + _flat(target.velocity) * lead_time * 0.8
	_pass_to_point(p, dest, lofted, power)

func _pass_to_point(p: Footballer, dest: Vector3, lofted: bool, power := 0.5) -> void:
	_stat("pase_alto" if lofted else "pase")
	var bp := ball.global_position
	var to := _flat(dest - bp)
	var dist := maxf(to.length(), 2.0)
	var dir := to / dist
	var opp := _nearest_opponent(p)
	var pressure := 1.0 if opp != null and _hdist(opp.global_position, p.global_position) < 2.5 else 0.0
	var dev := (100.0 - p.data.passing) * 0.0022 * (1.0 + pressure) + 0.01
	dir = dir.rotated(Vector3.UP, rng.randf_range(-dev, dev))
	if lofted:
		var t := 0.6 + dist * 0.022
		var vh := dist / t * 1.03
		_launch(p, dir * vh + Vector3.UP * (0.5 * GRAVITY * t))
	else:
		var speed := _ground_speed_for(dist, 3.0 + power * 4.0)
		_launch(p, dir * speed)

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
		_launch(p, to.normalized() * 13.0 + Vector3.UP * rng.randf_range(-1.0, 1.5))
	else:
		var dir := Vector3(d, 0.0, rng.randf_range(-0.6, 0.6)).normalized()
		_launch(p, dir * 11.0 + Vector3.UP * 5.0)
	p.kick_cooldown = 0.5

# ---------------------------------------------------------------- control humano

func _input_vector() -> Vector3:
	var v := Vector3(Input.get_axis("move_left", "move_right"), 0.0, Input.get_axis("move_up", "move_down"))
	return v.normalized() if v.length() > 1.0 else v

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
		p.steer(desired, 40.0, delta, ball.global_position)
	if not allow_actions:
		return

	if defending:
		charge_action = ""
		if Input.is_action_just_pressed("shoot") and p.tackle_timer <= 0.0 and p.stun_timer <= 0.0:
			p.tackle_timer = 0.45
			p.tackle_resolved = false
			p.visual.play_kick()
		return
	for action: String in ["shoot", "pass_ball", "lob_pass"]:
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
	if taker_locked and action == "shoot":
		action = "lob_pass" if restart_kind != Restart.KICKOFF else "pass_ball"
	if taker_locked and restart_kind == Restart.THROW_IN:
		action = "lob_pass"
	match action:
		"shoot":
			var aim_z := input.z * 3.0 if absf(input.z) > 0.2 else rng.randf_range(-1.5, 1.5)
			_shoot(p, power, aim_z)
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
	if p.decision_timer > 0.0:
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
		var target := _best_ai_pass(p)
		if target != null:
			var lofted := _lane_clearance(p, target) < 1.0 or _hdist(target.global_position, pos) > 32.0
			_pass_to(p, target, lofted)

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
		elif dx < 0.8 and bp.y >= 1.3 and bp.y < 2.3 and not p.is_goalkeeper():
			_header(p)
			return
	if best == null:
		return
	if best.is_goalkeeper() and bspeed > 14.0 and _in_own_box(best.team, bp):
		var chance := clampf(0.62 + (best.data.rating - 75) * 0.02 - (bspeed - 14.0) * 0.02 - best_d * 0.28, 0.08, 0.92)
		if rng.randf() > chance:
			best.kick_cooldown = 1.0
			best.visual.play_kick()
			if best_d > 0.9 or rng.randf() < 0.35:
				return  # el portero no llega: el balón sigue su trayectoria
			var v := ball.linear_velocity
			ball.linear_velocity = Vector3(-v.x * 0.3, absf(v.y) * 0.4 + 2.0, v.z * 0.5 + rng.randf_range(-5.0, 5.0))
			best.kick_cooldown = 0.8
			best.visual.play_kick()
			last_touch_team = best.team
			_show_message("¡Paradón de %s!" % best.data.player_name, 1.2)
			return
		_show_message("Atrapa %s" % best.data.player_name, 1.0)
	elif bspeed > 19.0 and not best.is_goalkeeper():
		if rng.randf() > 0.5:
			best.kick_cooldown = 0.25
			ball.linear_velocity *= 0.7
			last_touch_team = best.team
			return
	_give_ball(best, false)

func _contest(delta: float) -> void:
	var owner_p := ball_owner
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
			return
		if dist < 1.05:
			var is_human := p == selected
			var rate := 0.35 if is_human else 0.9 * _cpu_factor(p.team)
			rate *= clampf(1.0 + (p.data.defending - owner_p.data.dribbling) * 0.03, 0.3, 2.0)
			if rng.randf() < rate * delta:
				_steal(p, owner_p)
				return

func _steal(p: Footballer, victim: Footballer) -> void:
	_stat("robo")
	victim.stun_timer = 0.45
	_give_ball(p, false)

# ---------------------------------------------------------------- cámara y HUD

func _place_camera(delta: float) -> void:
	var bp := ball.global_position if ball != null else Vector3.ZERO
	var focus := Vector3(clampf(bp.x, -HALF_L + 14.0, HALF_L - 14.0), 0, clampf(bp.z * 0.6, -14.0, 14.0))
	if phase == Phase.MENU:
		focus = Vector3.ZERO
	cam_focus = cam_focus.lerp(focus, minf(1.0, delta * 2.5))
	camera.global_position = cam_focus + Vector3(0, 20.0, 40.0)
	camera.look_at(cam_focus + Vector3(0, 0, -3.0), Vector3.UP)

func _format_clock() -> String:
	var game_seconds := int(clock / half_seconds * 2700.0) + (2700 if half == 2 else 0)
	return "%02d:%02d" % [game_seconds / 60, game_seconds % 60]

func _update_hud(delta: float) -> void:
	if team_info[0].is_empty():
		return
	score_label.text = "%s  %d - %d  %s" % [str(team_info[0]["short"]), score[0], score[1], str(team_info[1]["short"])]
	clock_label.text = _format_clock()
	message_time -= delta
	message_label.visible = message_time > 0.0
	if selected != null:
		player_label.text = "%d · %s  (%s)" % [selected.data.number, selected.data.player_name, selected.data.position]
	power_bar.value = charge * 100.0
	power_bar.visible = charge_action != ""

func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	return l

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	match_hud = Control.new()
	match_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	match_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match_hud.visible = false
	hud.add_child(match_hud)

	var top := PanelContainer.new()
	top.position = Vector2(20, 16)
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.03, 0.05, 0.12, 0.82)
	top_style.set_content_margin_all(10)
	top_style.set_corner_radius_all(4)
	top.add_theme_stylebox_override("panel", top_style)
	match_hud.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	top.add_child(row)
	score_label = _label("", 24)
	row.add_child(score_label)
	clock_label = _label("00:00", 22)
	clock_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.3))
	row.add_child(clock_label)

	message_label = _label("", 26)
	message_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.position.y = 80
	message_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	match_hud.add_child(message_label)

	player_label = _label("", 18)
	player_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	player_label.position = Vector2(20, 610)
	match_hud.add_child(player_label)

	power_bar = ProgressBar.new()
	power_bar.position = Vector2(20, 640)
	power_bar.custom_minimum_size = Vector2(240, 16)
	power_bar.size = Vector2(240, 16)
	power_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.75, 0.1)
	power_bar.add_theme_stylebox_override("fill", fill)
	power_bar.visible = false
	match_hud.add_child(power_bar)

	var help := _label("WASD/Flechas: mover · Shift: sprint · Espacio: tiro (mantén = potencia) / entrada · E: pase / presión · Q: pase alto · Tab: cambiar · Esc: menú", 13)
	help.position = Vector2(20, 694)
	match_hud.add_child(help)

	radar = Radar.new()
	radar.game = self
	radar.size = Vector2(220, 142)
	radar.position = Vector2(1280 - 240, 720 - 162)
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match_hud.add_child(radar)

func _show_menu() -> void:
	phase = Phase.MENU
	match_hud.visible = false
	if is_instance_valid(menu_panel):
		menu_panel.queue_free()
	menu_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.12, 0.9)
	style.set_content_margin_all(22)
	style.set_corner_radius_all(6)
	menu_panel.add_theme_stylebox_override("panel", style)
	hud.add_child(menu_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.custom_minimum_size = Vector2(420, 0)
	menu_panel.add_child(column)
	var title := _label("FOOTBALL LEGACY 3D", 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var subtitle := _label("Fútbol clásico en 3D", 16)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	home_option = _team_option(column, "Local (tú)", 0)
	away_option = _team_option(column, "Visitante (CPU)", 1)
	difficulty_option = _option(column, "Dificultad", ["Fácil", "Normal", "Difícil"], difficulty)
	length_option = _option(column, "Duración por parte", ["2 min", "3 min", "5 min"], HALF_LENGTH_OPTIONS.find(half_seconds))

	var play := Button.new()
	play.text = "Jugar partido"
	play.pressed.connect(_on_play_pressed)
	column.add_child(play)
	var league := Button.new()
	league.text = "Liga (próximamente)"
	league.disabled = true
	column.add_child(league)
	var master := Button.new()
	master.text = "Master League (próximamente)"
	master.disabled = true
	column.add_child(master)
	menu_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	play.grab_focus()

func _team_option(parent: Control, caption: String, default_index: int) -> OptionButton:
	var names: Array[String] = []
	for t in all_teams:
		names.append(str(t["name"]))
	return _option(parent, caption, names, default_index)

func _option(parent: Control, caption: String, items: Array, selected_index: int) -> OptionButton:
	var row := HBoxContainer.new()
	var l := _label(caption, 16)
	l.custom_minimum_size = Vector2(190, 0)
	row.add_child(l)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: Variant in items:
		opt.add_item(str(item))
	opt.select(clampi(selected_index, 0, items.size() - 1))
	row.add_child(opt)
	parent.add_child(row)
	return opt

func _on_play_pressed() -> void:
	var h := home_option.selected
	var a := away_option.selected
	if h == a:
		a = (a + 1) % all_teams.size()
	difficulty = difficulty_option.selected
	half_seconds = HALF_LENGTH_OPTIONS[length_option.selected]
	human_team = 0
	_start_match(h, a)

func _show_fulltime() -> void:
	if autotest:
		print("estadísticas: ", stats)
		print("FINAL  %s %d - %d %s" % [str(team_info[0]["short"]), score[0], score[1], str(team_info[1]["short"])])
		get_tree().quit()
		return
	menu_panel = PanelContainer.new()
	hud.add_child(menu_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	menu_panel.add_child(column)
	var l := _label("Final del partido\n%s %d - %d %s" % [str(team_info[0]["name"]), score[0], score[1], str(team_info[1]["name"])], 28)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(l)
	var back := Button.new()
	back.text = "Volver al menú"
	back.pressed.connect(_show_menu)
	column.add_child(back)
	menu_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	back.grab_focus()

# ---------------------------------------------------------------- prueba automática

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

func _start_autotest(with_human: bool) -> void:
	autotest = true
	autotest_human = with_human
	half_seconds = 60.0
	human_team = 0 if with_human else -1
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 64
	_start_match(0, 1)

func _autotest_tick(delta: float) -> void:
	autotest_log_timer += delta
	if shot_path != "" and shot_taken == 0 and clock > 6.0:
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
