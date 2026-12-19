extends CharacterBody3D
class_name Footballer

# Un futbolista en el campo: datos, equipo, estado y movimiento con inercia.

const BOUNDS_X := 52.5 + 3.0
const BOUNDS_Z := 34.0 + 3.0

var data: PlayerData
var team := 0
var group := "CM"
var role := "CM"  # puesto que ocupa en el sistema (Formations); group es su papel para la IA
var base_anchor := Vector3.ZERO  # en el marco del equipo: x = profundidad (negativo = campo propio), z = lateral (positivo = derecha)
var visual: PlayerVisual
var look: PlayerLook
var kick_cooldown := 0.0
var stun_timer := 0.0
var tackle_timer := 0.0
var tackle_resolved := false
var decision_timer := 0.0
var stamina := 1.0  # 1 = fresco; baja al correr y sobre todo al esprintar, y se recupera andando
var fatigue_scale := 1.0  # 180 s / duración de la parte: el desgaste por partido no depende de la duración elegida
var touch_timer := 0.0  # conducción al esprint: fase del toque actual (0 = el pie toca el balón, 1 = el siguiente)
var touch_lead := 0.6  # distancia actual del balón por delante del jugador al conducir

# `kit`: diccionario de equipación ya resuelto para este jugador (de campo o portero),
# ver _make_kits() en main.gd.
func setup(p_data: PlayerData, p_team: int, kit: Dictionary) -> void:
	data = p_data
	team = p_team
	group = group_for(p_data.position)
	role = p_data.position
	name = "%s_%d_%s" % ["L" if team == 0 else "V", data.number, data.player_name.validate_node_name()]
	collision_layer = 2
	collision_mask = 2
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

	look = PlayerLook.generate(data.player_name, data.position, data.look)
	visual = PlayerVisual.new()
	visual.name = "Visual"
	visual.configure(kit, look, data.number, data.player_name, is_goalkeeper())
	add_child(visual)

	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.7
	collider.shape = shape
	collider.position.y = 0.85
	add_child(collider)

func is_goalkeeper() -> bool:
	return group == "GK"

func forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

# Cansado, corre algo menos (hasta un 12 % con la energía a cero).
func run_speed() -> float:
	return (5.6 + data.pace * 0.03) * lerpf(0.88, 1.0, stamina)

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
	_spend_stamina(horizontal.length(), delta)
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

# Correr gasta energía y esprintar, el triple (menos cuanto mejor físico); andar o estar
# parado apenas la recupera, así que el cansancio se acumula a lo largo del partido: al
# final, un defensa ronda el 75 %, un medio el 65 % y un delantero la mitad; el que más
# esprinte, menos aún. Tasas por segundo con partes de 180 s; fatigue_scale las adapta a
# la duración elegida.
func _spend_stamina(speed: float, delta: float) -> void:
	var cruise := run_speed()
	var endurance := 1.35 - data.physical / 200.0
	var rate := 0.00045
	if speed > cruise * 1.06:
		rate = -0.006 * endurance
	elif speed > 2.5:
		rate = -0.0018 * endurance
	stamina = clampf(stamina + rate * delta * fatigue_scale, 0.0, 1.0)

func set_slot(slot: Array) -> void:
	role = str(slot[0])
	if not is_goalkeeper():
		group = group_for(role)
	base_anchor = Vector3(float(slot[1]), 0.0, float(slot[2]))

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
