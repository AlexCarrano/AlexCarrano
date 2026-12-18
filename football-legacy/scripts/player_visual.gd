extends Node3D
class_name PlayerVisual

# Rig procedural provisional. Sustituir por modelos GLB con esqueleto más adelante.
var shirt_color := Color.WHITE
var shorts_color := Color(0.1, 0.1, 0.1)
var socks_color := Color.WHITE
var skin_color := Color(0.72, 0.52, 0.38)
var hair_color := Color(0.12, 0.08, 0.05)

var body_root: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var head: MeshInstance3D
var torso: MeshInstance3D
var marker: MeshInstance3D
var animation_blend := 0.0
var kick_blend := 0.0
var gait_phase := 0.0
var previous_position := Vector3.ZERO
var has_previous := false

func setup(shirt: Color, shorts: Color, socks: Color, skin: Color, hair: Color) -> void:
	shirt_color = shirt
	shorts_color = shorts
	socks_color = socks
	skin_color = skin
	hair_color = hair

func _ready() -> void:
	_build_rig()

func _process(delta: float) -> void:
	var pos := global_position
	var speed := 0.0
	if has_previous:
		speed = minf(pos.distance_to(previous_position) / maxf(delta, 0.0001), 12.0)
	previous_position = pos
	has_previous = true

	var target_blend := clampf(speed / 7.0, 0.0, 1.0)
	animation_blend = move_toward(animation_blend, target_blend, delta * 5.5)
	kick_blend = move_toward(kick_blend, 0.0, delta * 4.0)
	gait_phase += delta * lerpf(2.0, 11.0, animation_blend)

	var swing := sin(gait_phase) * 0.72 * animation_blend
	left_leg.rotation.x = lerp_angle(left_leg.rotation.x, swing + kick_blend * 0.5, minf(delta * 12.0, 1.0))
	right_leg.rotation.x = lerp_angle(right_leg.rotation.x, -swing - kick_blend * 1.8, minf(delta * 12.0, 1.0))
	left_arm.rotation.x = lerp_angle(left_arm.rotation.x, -swing * 0.55, minf(delta * 10.0, 1.0))
	right_arm.rotation.x = lerp_angle(right_arm.rotation.x, swing * 0.55, minf(delta * 10.0, 1.0))
	torso.rotation.z = lerp_angle(torso.rotation.z, sin(gait_phase * 0.5) * 0.06 * animation_blend, minf(delta * 8.0, 1.0))
	body_root.rotation.x = lerpf(body_root.rotation.x, 0.12 * animation_blend, minf(delta * 6.0, 1.0))
	body_root.position.y = lerpf(body_root.position.y, absf(sin(gait_phase)) * 0.05 * animation_blend, minf(delta * 10.0, 1.0))

func play_kick() -> void:
	kick_blend = 1.0

func set_marker(visible_marker: bool, color: Color = Color(1.0, 0.85, 0.1)) -> void:
	if marker == null:
		return
	marker.visible = visible_marker
	var mat := marker.material_override as StandardMaterial3D
	mat.albedo_color = color

func _build_rig() -> void:
	body_root = Node3D.new()
	add_child(body_root)

	torso = _mesh(_capsule(0.3, 0.8), Vector3(0, 1.17, 0), shirt_color)
	torso.scale = Vector3(1.0, 1.0, 0.72)
	body_root.add_child(torso)

	var neck := _mesh(_capsule(0.08, 0.2), Vector3(0, 1.6, 0), skin_color)
	body_root.add_child(neck)

	head = _mesh(_sphere(0.15), Vector3(0, 1.76, 0), skin_color)
	head.scale = Vector3(0.92, 1.12, 1.0)
	body_root.add_child(head)
	var hair := _mesh(_sphere(0.158), Vector3(0, 0.035, -0.012), hair_color)
	hair.scale = Vector3(1.0, 0.8, 1.0)
	head.add_child(hair)

	var shorts := _mesh(_box(Vector3(0.44, 0.26, 0.28)), Vector3(0, 0.8, 0), shorts_color)
	body_root.add_child(shorts)

	left_arm = _arm(Vector3(-0.36, 1.46, 0))
	right_arm = _arm(Vector3(0.36, 1.46, 0))
	left_leg = _leg(Vector3(-0.12, 0.86, 0))
	right_leg = _leg(Vector3(0.12, 0.86, 0))
	body_root.add_child(left_arm)
	body_root.add_child(right_arm)
	body_root.add_child(left_leg)
	body_root.add_child(right_leg)

	marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.7
	ring.rings = 32
	ring.ring_segments = 4
	marker.mesh = ring
	marker.scale = Vector3(1.0, 0.08, 1.0)
	marker.position.y = 0.03
	var marker_mat := StandardMaterial3D.new()
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = marker_mat
	marker.visible = false
	add_child(marker)

func _arm(pos: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.add_child(_mesh(_capsule(0.07, 0.3), Vector3(0, -0.12, 0), shirt_color))  # manga
	pivot.add_child(_mesh(_capsule(0.055, 0.42), Vector3(0, -0.42, 0), skin_color))  # antebrazo
	return pivot

func _leg(pos: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.add_child(_mesh(_capsule(0.085, 0.42), Vector3(0, -0.2, 0), skin_color))  # muslo
	pivot.add_child(_mesh(_capsule(0.07, 0.44), Vector3(0, -0.56, 0), socks_color))  # media
	pivot.add_child(_mesh(_box(Vector3(0.11, 0.07, 0.25)), Vector3(0, -0.82, 0.05), Color(0.06, 0.06, 0.06)))  # bota
	return pivot

func _mesh(mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = _material(color)
	return node

func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(height, radius * 2.0)
	m.radial_segments = 12
	m.rings = 4
	return m

func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m

func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	return material
