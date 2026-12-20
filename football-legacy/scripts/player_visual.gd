extends Node3D
class_name PlayerVisual

# Futbolista en 3D. El modelo con esqueleto y animaciones (assets/characters/footballer.glb)
# se genera con tools/blender/build_footballer.py. Aquí se monta:
#  - un AnimationTree: reposo / andar / trotar / esprintar mezclados por velocidad, poses
#    mantenidas (portero con el balón, saque de banda, celebraciones) y acciones de un
#    disparo (golpeo, pase, cabezazo, entrada, estirada...);
#  - la equipación con shaders propios (dibujo, dorsal, nombre, pliegues);
#  - el aspecto de cada jugador (piel, ojos, peinado, barba, rasgos de la cara, estatura);
#  - física secundaria (melena, coleta, bajo de la camiseta) y la mirada hacia el balón.

const MODEL: PackedScene = preload("res://assets/characters/footballer.glb")
const SHIRT_SHADER: Shader = preload("res://shaders/shirt.gdshader")
const KIT_SHADER: Shader = preload("res://shaders/kit_part.gdshader")
const SKIN_SHADER: Shader = preload("res://shaders/skin.gdshader")
const HAIR_SHADER: Shader = preload("res://shaders/hair.gdshader")
const EYE_SHADER: Shader = preload("res://shaders/eye.gdshader")

# Proporciones del modelo (BUILD en tools/blender/build_footballer.py): piernas al 90 % de las de
# referencia, así que cada ciclo avanza un 10 % menos y la cadencia es algo más viva.
const LEG_SCALE := 0.90
const WALK_SPEED := 1.3 * LEG_SCALE     # velocidad de cada ciclo (m/s)
const JOG_SPEED := 4.2 * LEG_SCALE
const SPRINT_SPEED := 7.0 * LEG_SCALE
const EYE_HEIGHT := 1.58     # altura de los ojos con height_scale = 1 (la imprime build_footballer.py)
const BASE_HEIGHT := 1.70    # estatura de la malla con height_scale = 1
const HEAD_SCALE := 1.06     # escala de la cabeza respecto a la malla de referencia
const STRIDE_FACTOR := 0.85  # < 1: zancada algo más corta y cadencia más viva que la real
# Momento del contacto en cada acción (s desde el inicio de la animación). La preparación se
# reproduce acelerada para que el golpeo coincida casi con la salida del balón.
const CONTACT := {"kick_shot": 7.0 / 30.0, "kick_pass": 6.0 / 30.0, "header": 11.0 / 30.0, "throw_in": 13.0 / 30.0}
const PATTERNS := {"plain": 0, "liso": 0, "vertical_stripes": 1, "rayas": 1, "hoops": 2, "aros": 2, "halves": 3, "mitades": 3,
	"sash": 4, "banda": 4, "pinstripes": 5, "rayas_finas": 5, "checks": 6, "cuadros": 6}
const NO_SHADOW := ["Ojos", "Cejas"]

static var _materials := {}

# Compatibilidad con la versión anterior (setup con colores sueltos).
var shirt_color := Color.WHITE
var shorts_color := Color(0.1, 0.1, 0.1)
var socks_color := Color.WHITE
var skin_color := Color(0.72, 0.52, 0.38)
var hair_color := Color(0.12, 0.08, 0.05)

var kit := {}
var look: PlayerLook
var number := 0
var full_name := ""
var goalkeeper := false
var look_target := Vector3.ZERO
var look_enabled := true

var pivot: Node3D
var model: Node3D
var skeleton: Skeleton3D
var tree: AnimationTree
var motion: SecondaryMotion
var marker: MeshInstance3D

var _built := false
var _action_node: AnimationNodeAnimation
var _hold_node: AnimationNodeAnimation
var _one_shot: AnimationNodeOneShot
var _hand_l := -1
var _hand_r := -1
var _speed := 0.0
var _prev_speed := 0.0
var _move := 0.0
var _hold := ""
var _hold_amount := 0.0
var _alert := 0.0
var _alert_target := 0.0
var _action_left := 0.0
var _fast_left := 0.0
var _lean := Vector2.ZERO
var _prev_yaw := 0.0
var _prev_pos := Vector3.ZERO
var _has_prev := false

func setup(shirt: Color, shorts: Color, socks: Color, skin: Color, hair: Color) -> void:
	shirt_color = shirt
	shorts_color = shorts
	socks_color = socks
	skin_color = skin
	hair_color = hair
	if kit.is_empty():
		kit = {"primary": shirt, "shorts": shorts, "socks": socks}

func configure(p_kit: Dictionary, p_look: PlayerLook, p_number: int, p_name: String, p_goalkeeper: bool) -> void:
	kit = p_kit
	look = p_look
	number = p_number
	full_name = p_name
	goalkeeper = p_goalkeeper
	shirt_color = kit.get("primary", shirt_color)
	shorts_color = kit.get("shorts", shorts_color)
	socks_color = kit.get("socks", socks_color)
	skin_color = look.skin_tone
	hair_color = look.hair_color

func _ready() -> void:
	_build()

func _build() -> void:
	if _built:
		return
	if look == null:
		look = PlayerLook.generate(str(get_instance_id()), "CM")
		look.skin_tone = skin_color
		look.hair_color = hair_color
	pivot = Node3D.new()
	pivot.name = "Pivot"
	add_child(pivot)
	model = MODEL.instantiate()
	pivot.add_child(model)
	pivot.scale = Vector3.ONE * look.height_scale
	skeleton = model.get_node("Rig/Skeleton3D") as Skeleton3D
	_hand_l = skeleton.find_bone("hand_L")
	_hand_r = skeleton.find_bone("hand_R")
	_setup_meshes()
	_setup_tree()
	motion = SecondaryMotion.new()
	motion.name = "SecondaryMotion"
	skeleton.add_child(motion)
	motion.configure(skeleton, look.hair_style)
	_build_marker()
	_built = true

# ---------------------------------------------------------------- mallas y materiales

func _setup_meshes() -> void:
	var keep_hair := "Pelo_" + look.hair_style
	var keep_beard := "Barba_" + look.facial_hair
	for child in skeleton.get_children():
		var mi := child as MeshInstance3D
		if mi == null:
			continue
		var n := String(mi.name)
		var unused := (n.begins_with("Pelo_") and n != keep_hair) or (n.begins_with("Barba_") and n != keep_beard) \
			or (n == "Guantes" and not goalkeeper)
		if unused:
			skeleton.remove_child(mi)
			mi.free()
			continue
		mi.material_override = _material_for(n)
		if n in NO_SHADOW or n.begins_with("Barba_"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for key: String in look.face:
			var idx := mi.find_blend_shape_by_name(key)
			if idx >= 0:
				mi.set_blend_shape_value(idx, float(look.face[key]))

func _material_for(mesh_name: String) -> Material:
	match mesh_name:
		"Cuerpo", "Cabeza":
			return _shared("skin:" + look.skin_tone.to_html(), func() -> Material:
				return _shader_material(SKIN_SHADER, {"skin_tone": look.skin_tone}))
		"Ojos":
			return _shared("eyes:" + look.eye_color.to_html(), func() -> Material:
				return _shader_material(EYE_SHADER, {"iris_color": look.eye_color}))
		"Camiseta":
			return _shirt_material()
		"Pantalon":
			var base: Color = kit.get("shorts", shorts_color)
			var stripe: Color = kit.get("shorts_stripe", base)
			var hem: Color = kit.get("shorts_hem", stripe)
			return _shared("shorts:%s%s%s" % [base.to_html(), stripe.to_html(), hem.to_html()], func() -> Material:
				return _shader_material(KIT_SHADER, {"base_color": base, "r_color": stripe, "g_color": hem, "roughness": 0.72}))
		"Medias":
			var base: Color = kit.get("socks", socks_color)
			var stripe: Color = kit.get("socks_stripe", base)
			var band: Color = kit.get("socks_band", stripe)
			return _shared("socks:%s%s%s" % [base.to_html(), stripe.to_html(), band.to_html()], func() -> Material:
				return _shader_material(KIT_SHADER, {"base_color": base, "r_color": stripe, "g_color": band, "roughness": 0.85}))
		"Botas":
			var c: Array = look.boot_colors
			return _shared("boots:%s%s%s" % [(c[0] as Color).to_html(), (c[1] as Color).to_html(), (c[2] as Color).to_html()], func() -> Material:
				return _shader_material(KIT_SHADER, {"base_color": c[0], "r_color": c[0], "g_color": c[1], "b_color": c[2], "b_is_shade": 0.0,
					"roughness": 0.32, "specular": 0.55}))
		"Guantes":
			var base: Color = kit.get("gloves", Color(0.95, 0.95, 0.95))
			var palm: Color = kit.get("gloves_palm", Color(0.12, 0.12, 0.12))
			var cuff: Color = kit.get("gloves_cuff", kit.get("primary", shirt_color))
			return _shared("gloves:%s%s%s" % [base.to_html(), palm.to_html(), cuff.to_html()], func() -> Material:
				return _shader_material(KIT_SHADER, {"base_color": base, "r_color": palm, "g_color": cuff, "roughness": 0.7}))
	if mesh_name == "Cejas" or mesh_name.begins_with("Pelo_") or mesh_name.begins_with("Barba_"):
		var density := 1.0
		var softness := 0.75
		var color := look.hair_color
		if mesh_name == "Barba_barba_corta":
			density = 0.55
			softness = 1.0
		elif mesh_name == "Pelo_rapado":
			density = 0.85
		elif mesh_name == "Cejas":
			color = look.hair_color.darkened(0.15)
		return _shared("hair:%s:%.2f:%.2f" % [color.to_html(), density, softness], func() -> Material:
			return _shader_material(HAIR_SHADER, {"hair_color": color, "density": density, "softness": softness}))
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color(0.6, 0.6, 0.6)
	return fallback

func _shared(key: String, make: Callable) -> Material:
	if not _materials.has(key):
		_materials[key] = make.call()
	return _materials[key]

func _shader_material(shader: Shader, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

func _shirt_material() -> ShaderMaterial:
	var primary: Color = kit.get("primary", shirt_color)
	var secondary: Color = kit.get("secondary", primary)
	var pattern := str(kit.get("pattern", "plain"))
	var params := {
		"primary": primary,
		"secondary": secondary,
		"sleeve_color": kit.get("sleeve", primary),
		"sleeve_follows_pattern": 1.0 if kit.get("sleeve_pattern", pattern in ["halves", "mitades"]) else 0.0,
		"trim_color": kit.get("trim", secondary),
		"number_color": kit.get("number", Color.WHITE),
		"outline_color": kit.get("number_outline", Color.BLACK),
		"outline_amount": float(kit.get("number_outline_amount", 1.0)),
		"badge_color": kit.get("badge", kit.get("trim", secondary)),
		"pattern": int(PATTERNS.get(pattern, 0)),
		"stripe_count": float(kit.get("stripes", 6)),
		"show_front_number": 1.0 if kit.get("front_number", true) else 0.0,
		"number_tex": ShirtPrint.number_texture(number),
		"name_tex": ShirtPrint.name_texture(full_name),
	}
	return _shader_material(SHIRT_SHADER, params)

# ---------------------------------------------------------------- animación

func _anim(anim_name: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = anim_name
	return a

func _setup_tree() -> void:
	var player := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	if player != null:
		for lib_name in player.get_animation_library_list():
			tree.add_animation_library(lib_name, player.get_animation_library(lib_name))
		model.remove_child(player)
		player.free()
	model.add_child(tree)
	tree.root_node = NodePath("..")

	var bt := AnimationNodeBlendTree.new()
	bt.add_node("idle", _anim("idle"), Vector2(0, 0))
	bt.add_node("idle_gk", _anim("gk_idle"), Vector2(0, 120))
	bt.add_node("alert", AnimationNodeBlend2.new(), Vector2(200, 60))
	bt.connect_node("alert", 0, "idle")
	bt.connect_node("alert", 1, "idle_gk")

	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 8.0
	loco.sync = true
	loco.add_blend_point(_anim("walk"), WALK_SPEED)
	loco.add_blend_point(_anim("jog"), JOG_SPEED)
	loco.add_blend_point(_anim("sprint"), SPRINT_SPEED)
	bt.add_node("loco", loco, Vector2(0, 260))
	bt.add_node("loco_speed", AnimationNodeTimeScale.new(), Vector2(200, 260))
	bt.connect_node("loco_speed", 0, "loco")

	bt.add_node("move", AnimationNodeBlend2.new(), Vector2(400, 150))
	bt.connect_node("move", 0, "alert")
	bt.connect_node("move", 1, "loco_speed")

	_hold_node = _anim("gk_hold")
	bt.add_node("hold_anim", _hold_node, Vector2(400, 320))
	bt.add_node("hold", AnimationNodeBlend2.new(), Vector2(600, 200))
	bt.connect_node("hold", 0, "move")
	bt.connect_node("hold", 1, "hold_anim")

	_action_node = _anim("kick_shot_R")
	bt.add_node("action_anim", _action_node, Vector2(400, 460))
	bt.add_node("action_speed", AnimationNodeTimeScale.new(), Vector2(600, 460))
	bt.connect_node("action_speed", 0, "action_anim")
	_one_shot = AnimationNodeOneShot.new()
	_one_shot.fadein_time = 0.07
	_one_shot.fadeout_time = 0.2
	bt.add_node("action", _one_shot, Vector2(800, 260))
	bt.connect_node("action", 0, "hold")
	bt.connect_node("action", 1, "action_speed")
	bt.connect_node("output", 0, "action")

	tree.tree_root = bt
	tree.active = true
	tree.set("parameters/loco_speed/scale", 1.0)
	tree.set("parameters/action_speed/scale", 1.0)

func _process(delta: float) -> void:
	if not _built or delta <= 0.0:
		return
	var body := get_parent()
	var vel := Vector3.ZERO
	if body is CharacterBody3D:
		vel = (body as CharacterBody3D).velocity
	elif _has_prev:
		vel = (global_position - _prev_pos) / delta
	vel.y = 0.0
	var yaw := global_rotation.y
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / delta if _has_prev else 0.0
	_prev_yaw = yaw
	_prev_pos = global_position
	_has_prev = true

	_speed = lerpf(_speed, minf(vel.length(), 14.0), 1.0 - exp(-delta * 12.0))
	# Girar en el sitio también mueve los pies (pasos cortos).
	var anim_speed := maxf(_speed, absf(yaw_rate) * 0.3)
	_move = move_toward(_move, clampf(anim_speed / 0.9, 0.0, 1.0), delta * 4.0)
	tree.set("parameters/move/blend_amount", smoothstep(0.0, 1.0, _move))
	var blend_pos := clampf(anim_speed * STRIDE_FACTOR, WALK_SPEED, SPRINT_SPEED)
	tree.set("parameters/loco/blend_position", blend_pos)
	tree.set("parameters/loco_speed/scale", clampf(anim_speed / blend_pos, 0.55, 1.8))

	_alert = move_toward(_alert, _alert_target, delta * 3.0)
	tree.set("parameters/alert/blend_amount", _alert)

	var hold_target := 0.0
	if _hold != "":
		if StringName(_hold) != _hold_node.animation:
			if _hold_amount < 0.02:
				_hold_node.animation = _hold
		else:
			hold_target = 1.0
	_hold_amount = move_toward(_hold_amount, hold_target, delta * 5.0)
	tree.set("parameters/hold/blend_amount", _hold_amount)

	if _fast_left > 0.0:
		_fast_left -= delta
		if _fast_left <= 0.0:
			tree.set("parameters/action_speed/scale", 1.0)
	_action_left = maxf(0.0, _action_left - delta)

	# Inclinación del cuerpo: hacia dentro en las curvas, adelante al acelerar.
	var accel := (_speed - _prev_speed) / delta
	_prev_speed = _speed
	var free := (1.0 - _hold_amount) * (0.3 if _action_left > 0.0 else 1.0)
	var target := Vector2(clampf(accel * 0.012, -0.08, 0.1), clampf(-yaw_rate * _speed * 0.02, -0.24, 0.24)) * free
	_lean = _lean.lerp(target, 1.0 - exp(-delta * 7.0))
	pivot.rotation = Vector3(_lean.x, 0.0, _lean.y)

	var w := 1.0 if look_enabled else 0.0
	if _action_left > 0.05:
		w = 0.0
	w *= 1.0 - _hold_amount
	motion.look_target = look_target
	motion.look_weight = w

func play_action(anim_name: String, start := 0.0, fast_scale := 1.0, fast_time := 0.0, fade_in := 0.07) -> void:
	if not _built or not tree.has_animation(anim_name):
		return
	var length := tree.get_animation(anim_name).length
	start = clampf(start, 0.0, length - 0.05)
	_action_node.animation = anim_name
	_action_node.use_custom_timeline = start > 0.0
	if start > 0.0:
		_action_node.timeline_length = length - start
		_action_node.start_offset = start
		_action_node.stretch_time_scale = false
		_action_node.loop_mode = Animation.LOOP_NONE
	_one_shot.fadein_time = fade_in
	tree.set("parameters/action_speed/scale", fast_scale)
	_fast_left = fast_time
	_action_left = length - start - fast_time * (fast_scale - 1.0)
	tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

# Acción con golpeo: arranca poco antes del contacto y acelera esa preparación.
func _play_contact(anim_name: String, base: String, windup: float, visible_time: float) -> void:
	var contact: float = CONTACT[base]
	play_action(anim_name, contact - windup, windup / visible_time, visible_time, 0.05)

func is_busy() -> bool:
	return _action_left > 0.0

func foot_side() -> String:
	return look.foot if look != null else "R"

# ---------------------------------------------------------------- acciones (API para main.gd)

func play_kick(strong := true) -> void:
	var base := "kick_shot" if strong else "kick_pass"
	_play_contact("%s_%s" % [base, foot_side()], base, 0.13 if strong else 0.11, 0.05)

# Golpeo con preparación (ver _defer_kick en main.gd): la animación arranca desde el principio
# (apoyo y armado de la pierna) y llega al contacto justo cuando sale el balón, `t` segundos
# después; la continuación del golpeo va a velocidad normal.
func play_windup(kind: String, t: float) -> void:
	var base := "kick_shot" if kind == "shot" or kind == "lob" else "kick_pass"
	var contact: float = CONTACT[base]
	play_action("%s_%s" % [base, foot_side()], 0.0, contact / maxf(t, 0.05), t, 0.06)

# Corta la acción en curso (golpeo que no llega a salir).
func cancel_action() -> void:
	if not _built:
		return
	tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	tree.set("parameters/action_speed/scale", 1.0)
	_fast_left = 0.0
	_action_left = 0.0

func play_header() -> void:
	_play_contact("header", "header", 0.16, 0.08)

func play_throw() -> void:
	_play_contact("throw_in", "throw_in", 0.15, 0.07)

func play_tackle() -> void:
	play_action("tackle_" + foot_side(), 0.0, 1.25, 0.2, 0.06)

func play_stumble() -> void:
	play_action("stumble", 0.0, 1.0, 0.0, 0.08)

func play_dive(to_left: bool) -> void:
	play_action("gk_dive_L" if to_left else "gk_dive_R", 0.1, 1.5, 0.12, 0.05)

func play_catch() -> void:
	play_action("gk_catch", 0.06, 1.3, 0.1, 0.06)

# Pose mantenida: "gk_hold", "throw_hold", "celebrate", "celebrate_arms" o "" para ninguna.
func set_hold(anim_name: String) -> void:
	_hold = anim_name

func celebrate() -> void:
	set_hold(look.celebration if look != null else "celebrate")

# Pose mantenida que se está viendo ahora y cuánto (0-1): al cambiar de una a otra, la
# anterior se desvanece del todo antes de que entre la nueva.
func hold_shown() -> String:
	return str(_hold_node.animation) if _built and _hold_amount > 0.0 else ""

func hold_weight() -> float:
	return _hold_amount

func set_alert(on: bool) -> void:
	_alert_target = 1.0 if on else 0.0

func set_look(target: Vector3, enabled := true) -> void:
	look_target = target
	look_enabled = enabled

# Punto entre las palmas, en coordenadas globales (para sujetar el balón).
func hands_point() -> Vector3:
	if not _built:
		return global_position + Vector3.UP * 1.2
	var l := skeleton.get_bone_global_pose(_hand_l)
	var r := skeleton.get_bone_global_pose(_hand_r)
	var pl := l.origin + l.basis.y.normalized() * 0.075
	var pr := r.origin + r.basis.y.normalized() * 0.075
	return skeleton.global_transform * ((pl + pr) * 0.5)

func set_marker(visible_marker: bool, color: Color = Color(1.0, 0.85, 0.1)) -> void:
	if marker == null:
		return
	marker.visible = visible_marker
	var mat := marker.material_override as StandardMaterial3D
	mat.albedo_color = color

func _build_marker() -> void:
	marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.7
	ring.rings = 32
	ring.ring_segments = 4
	marker.mesh = ring
	marker.scale = Vector3(1.0, 0.08, 1.0)
	marker.position.y = 0.03
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var marker_mat := StandardMaterial3D.new()
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = marker_mat
	marker.visible = false
	add_child(marker)
