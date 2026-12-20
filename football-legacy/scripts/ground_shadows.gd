extends MultiMeshInstance3D
class_name GroundShadows

# Sombras pintadas sobre el césped bajo cada jugador y bajo el balón. Ayudan a ver a los
# jugadores desde la cámara de juego:
# - una mancha de contacto bajo los pies, siempre;
# - con los focos encendidos, una sombra alargada por cada torre de luz, que se alarga cuanto
#   más lejos está el jugador de la torre (la «X» de los partidos de noche);
# - el balón, una mancha que se aclara al subir y, de noche, una por foco que se separa con la
#   altura y ayuda a calcular dónde cae.
# Todo va en un solo MultiMesh que se recoloca en cada fotograma.

const SHADER := preload("res://shaders/ground_shadow.gdshader")
const MAX_LIGHTS := 6
const MAX_INSTANCES := 23 * (MAX_LIGHTS + 1) + MAX_LIGHTS + 1
const LIFT := 0.035  # sobre el césped, para que no se pelee con él por la profundidad
const STREAK_WIDTH := 0.62
const BLOB_SIZE := 1.05

var lights: Array[Vector3] = []  # foco: x, altura, z
var streak := 0.0  # opacidad de cada sombra de foco (0 = sin focos)
var contact := 0.3  # opacidad de la mancha de contacto

func _init() -> void:
	name = "GroundShadows"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	mm.instance_count = MAX_INSTANCES
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-80.0, -1.0, -60.0), Vector3(160.0, 4.0, 120.0))

func configure(p_lights: Array[Vector3], p_streak: float, p_contact: float) -> void:
	lights.assign(p_lights.slice(0, MAX_LIGHTS))
	streak = p_streak
	contact = p_contact

func update_shadows(players: Array[Footballer], ball_pos: Vector3, ball_visible: bool) -> void:
	var mm := multimesh
	var i := 0
	for p in players:
		if not p.visible:
			continue
		var feet := Vector3(p.global_position.x, LIFT, p.global_position.z)
		var h := PlayerVisual.BASE_HEIGHT * p.look.height_scale
		i = _blob(mm, i, feet, BLOB_SIZE, contact)
		if streak > 0.0:
			for l in lights:
				i = _streak(mm, i, feet, h, l)
	if ball_visible:
		var ground := Vector3(ball_pos.x, LIFT, ball_pos.z)
		var hgt := maxf(0.0, ball_pos.y - 0.11)
		i = _blob(mm, i, ground, 0.42 + hgt * 0.06, contact * 1.4 / (1.0 + hgt * 0.5))
		if streak > 0.0:
			for l in lights:
				var d := Vector2(ground.x - l.x, ground.z - l.z)
				var off := d.normalized() * (d.length() * hgt / maxf(1.0, l.y - hgt))
				i = _blob(mm, i, ground + Vector3(off.x, 0.0, off.y), 0.34, streak * 0.8)
	mm.visible_instance_count = i

func _blob(mm: MultiMesh, i: int, at: Vector3, size: float, alpha: float) -> int:
	if i >= MAX_INSTANCES or alpha <= 0.0:
		return i
	mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, 1.0, size)), at))
	mm.set_instance_custom_data(i, Color(alpha, 0.0, 0.0, 0.0))
	return i + 1

func _streak(mm: MultiMesh, i: int, feet: Vector3, h: float, light: Vector3) -> int:
	if i >= MAX_INSTANCES:
		return i
	var d := Vector2(feet.x - light.x, feet.z - light.z)
	var dist := d.length()
	if dist < 0.5:
		return i
	var dir := d / dist
	var length := clampf(h * dist / maxf(1.0, light.y - h), 0.6, 9.0)
	var x_axis := Vector3(dir.x, 0.0, dir.y) * length
	var z_axis := Vector3(-dir.y, 0.0, dir.x) * STREAK_WIDTH
	var center := feet + Vector3(dir.x, 0.0, dir.y) * (length * 0.5)
	mm.set_instance_transform(i, Transform3D(Basis(x_axis, Vector3.UP, z_axis), center))
	mm.set_instance_custom_data(i, Color(streak, 1.0, 0.0, 0.0))
	return i + 1
