extends CharacterBody3D
class_name Footballer

# Un futbolista en el campo: datos, equipo, estado y movimiento con inercia.

const SKIN_TONES := [Color(0.93, 0.76, 0.62), Color(0.80, 0.60, 0.45), Color(0.66, 0.47, 0.33), Color(0.45, 0.30, 0.20), Color(0.30, 0.20, 0.14)]
const HAIR_COLORS := [Color(0.08, 0.06, 0.05), Color(0.22, 0.14, 0.08), Color(0.42, 0.28, 0.14), Color(0.72, 0.58, 0.32), Color(0.05, 0.05, 0.05)]
const BOUNDS_X := 52.5 + 3.0
const BOUNDS_Z := 34.0 + 3.0

var data: PlayerData
var team := 0
var group := "CM"
var base_anchor := Vector3.ZERO  # en el marco del equipo: x = profundidad (negativo = campo propio), z = lateral (positivo = derecha)
var visual: PlayerVisual
var kick_cooldown := 0.0
var stun_timer := 0.0
var tackle_timer := 0.0
var tackle_resolved := false
var decision_timer := 0.0

func setup(p_data: PlayerData, p_team: int, shirt: Color, shorts: Color, socks: Color) -> void:
	data = p_data
	team = p_team
	group = group_for(p_data.position)
	name = "%s_%d_%s" % ["L" if team == 0 else "V", data.number, data.player_name.validate_node_name()]
	collision_layer = 2
	collision_mask = 2
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

	var tone_index := posmod(hash(data.player_name), SKIN_TONES.size())
	var hair_index := posmod(hash(data.player_name + "h"), HAIR_COLORS.size())
	visual = PlayerVisual.new()
	visual.setup(shirt, shorts, socks, SKIN_TONES[tone_index], HAIR_COLORS[hair_index])
	add_child(visual)

	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	collider.shape = shape
	collider.position.y = 0.9
	add_child(collider)

func is_goalkeeper() -> bool:
	return group == "GK"

func forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func run_speed() -> float:
	return 5.6 + data.pace * 0.03

func sprint_speed() -> float:
	return run_speed() * 1.3

func tick(delta: float) -> void:
	kick_cooldown = maxf(0.0, kick_cooldown - delta)
	stun_timer = maxf(0.0, stun_timer - delta)
	if tackle_timer > 0.0:
		tackle_timer = maxf(0.0, tackle_timer - delta)
		if tackle_timer == 0.0:
			tackle_resolved = false

# Acelera hacia la velocidad deseada (inercia) y orienta el cuerpo.
func steer(desired: Vector3, accel: float, delta: float, look_at_point: Variant = null) -> void:
	if stun_timer > 0.0:
		desired = Vector3.ZERO
		accel = 14.0
	desired.y = 0.0
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(desired, accel * delta)
	velocity = horizontal
	move_and_slide()
	position.y = 0.0
	position.x = clampf(position.x, -BOUNDS_X, BOUNDS_X)
	position.z = clampf(position.z, -BOUNDS_Z, BOUNDS_Z)
	var face_dir := horizontal
	if horizontal.length() < 0.6 and look_at_point is Vector3:
		face_dir = (look_at_point as Vector3) - global_position
		face_dir.y = 0.0
	if face_dir.length() > 0.05:
		var turn_rate := 9.0 if horizontal.length() > 7.0 else 13.0
		rotation.y = lerp_angle(rotation.y, atan2(face_dir.x, face_dir.z), minf(1.0, delta * turn_rate))

func face(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length() > 0.01:
		rotation.y = atan2(direction.x, direction.z)

static func group_for(pos: String) -> String:
	match pos:
		"GK": return "GK"
		"CB", "SW": return "CB"
		"RB", "RWB": return "RB"
		"LB", "LWB": return "LB"
		"DM", "CDM": return "DM"
		"RM": return "RM"
		"LM": return "LM"
		"AM", "CAM": return "AM"
		"RW": return "RW"
		"LW": return "LW"
		"ST", "CF", "SS": return "FW"
	return "CM"

# Posición base del grupo en el saque inicial (marco del equipo) y separación entre jugadores del mismo grupo.
static func group_anchor(g: String) -> Vector3:
	match g:
		"GK": return Vector3(-49.0, 0, 0)
		"CB": return Vector3(-36.0, 0, 0)
		"RB": return Vector3(-33.0, 0, 22.0)
		"LB": return Vector3(-33.0, 0, -22.0)
		"DM": return Vector3(-27.0, 0, 0)
		"RM": return Vector3(-18.0, 0, 21.0)
		"LM": return Vector3(-18.0, 0, -21.0)
		"AM": return Vector3(-11.0, 0, 0)
		"RW": return Vector3(-7.0, 0, 22.0)
		"LW": return Vector3(-7.0, 0, -22.0)
		"FW": return Vector3(-2.5, 0, 0)
	return Vector3(-20.0, 0, 0)

static func group_spacing(g: String) -> float:
	match g:
		"CB": return 16.0
		"DM": return 12.0
		"CM": return 15.0
		"AM": return 14.0
		"FW": return 11.0
	return 10.0
