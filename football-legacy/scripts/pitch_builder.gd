extends RefCounted
class_name PitchBuilder

# Construye el estadio: luz, cielo, suelo físico, marcas reglamentarias,
# porterías con red y colisiones, vallas publicitarias y gradas.

const LINE_COLOR := Color(0.95, 0.96, 0.92)
const LINE_WIDTH := 0.12
const LINE_Y := 0.012

static func build(root: Node3D, half_l: float, half_w: float, goal_half_w: float, goal_h: float) -> void:
	_environment(root)
	_ground(root, half_l, half_w)
	_markings(root, half_l, half_w)
	_goal(root, half_l, 1.0, goal_half_w, goal_h)
	_goal(root, half_l, -1.0, goal_half_w, goal_h)
	_stadium(root, half_l, half_w)

static func _environment(root: Node3D) -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.72)
	sky_mat.sky_horizon_color = Color(0.68, 0.76, 0.86)
	sky_mat.ground_horizon_color = Color(0.5, 0.55, 0.6)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.22)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	root.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	root.add_child(sun)

static func _ground(root: Node3D, half_l: float, half_w: float) -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_mat := PhysicsMaterial.new()
	floor_mat.friction = 0.8
	floor_mat.bounce = 0.0
	floor_body.physics_material_override = floor_mat
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(220.0, 1.0, 180.0)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	root.add_child(floor_body)

	_plane(root, Vector2(220.0, 180.0), Vector3(0, -0.002, 0), Color(0.07, 0.17, 0.07))
	var stripes := 14
	var stripe_len := (half_l * 2.0 + 8.0) / stripes
	for i in stripes:
		var x := -half_l - 4.0 + stripe_len * (i + 0.5)
		var color := Color(0.11, 0.27, 0.11) if i % 2 == 0 else Color(0.09, 0.23, 0.09)
		_plane(root, Vector2(stripe_len, half_w * 2.0 + 8.0), Vector3(x, 0.002, 0), color)

static func _markings(root: Node3D, half_l: float, half_w: float) -> void:
	_rect(root, 0.0, 0.0, half_l * 2.0, half_w * 2.0)
	_line(root, Vector3(0, 0, -half_w), Vector3(0, 0, half_w))
	_arc(root, Vector3.ZERO, 9.15, 0.0, TAU, 72)
	_spot(root, Vector3.ZERO)
	for s: float in [-1.0, 1.0]:
		var goal_x := half_l * s
		_rect(root, goal_x - s * 8.25, 0.0, 16.5, 40.32)  # área grande
		_rect(root, goal_x - s * 2.75, 0.0, 5.5, 18.32)  # área pequeña
		var spot := Vector3(goal_x - s * 11.0, 0, 0)
		_spot(root, spot)
		# Semicírculo del área: solo la parte fuera del área grande.
		var a := acos(5.5 / 9.15)
		var facing := PI if s > 0.0 else 0.0
		_arc(root, spot, 9.15, facing - a, facing + a, 20)
		for z: float in [-1.0, 1.0]:
			_arc(root, Vector3(goal_x, 0, z * half_w), 1.0, 0.0, TAU, 12, true, s, z)
			_corner_flag(root, Vector3(goal_x, 0, z * half_w))

static func _goal(root: Node3D, half_l: float, side: float, goal_half_w: float, goal_h: float) -> void:
	var x := half_l * side
	var depth := 2.0
	var post_r := 0.06
	var frame_mat := _material(Color(0.97, 0.97, 0.95))
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_color = Color(0.95, 0.95, 0.95, 0.28)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var posts := StaticBody3D.new()
	posts.collision_layer = 1
	posts.collision_mask = 0
	var post_phys := PhysicsMaterial.new()
	post_phys.bounce = 0.35
	posts.physics_material_override = post_phys
	root.add_child(posts)
	for z: float in [-goal_half_w - post_r, goal_half_w + post_r]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = post_r
		cyl.bottom_radius = post_r
		cyl.height = goal_h
		post.mesh = cyl
		post.position = Vector3(x + side * post_r, goal_h / 2.0, z)
		post.material_override = frame_mat
		posts.add_child(post)
		var post_shape := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = post_r
		cs.height = goal_h
		post_shape.shape = cs
		post_shape.position = post.position
		posts.add_child(post_shape)
	var bar := MeshInstance3D.new()
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(post_r * 2.0, post_r * 2.0, goal_half_w * 2.0 + post_r * 4.0)
	bar.mesh = bar_mesh
	bar.position = Vector3(x + side * post_r, goal_h + post_r, 0)
	bar.material_override = frame_mat
	posts.add_child(bar)
	var bar_shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bar_mesh.size
	bar_shape.shape = bs
	bar_shape.position = bar.position
	posts.add_child(bar_shape)

	# Red: absorbe el balón.
	var net := StaticBody3D.new()
	net.collision_layer = 1
	net.collision_mask = 0
	var net_phys := PhysicsMaterial.new()
	net_phys.bounce = 0.0
	net_phys.absorbent = true
	net_phys.friction = 1.0
	net.physics_material_override = net_phys
	root.add_child(net)
	var back_x := x + side * (depth + post_r * 2.0)
	var mid_x := x + side * (depth / 2.0 + post_r * 2.0)
	_net_panel(net, Vector3(back_x, goal_h / 2.0, 0), Vector3(0.05, goal_h, goal_half_w * 2.0), net_mat)
	_net_panel(net, Vector3(mid_x, goal_h, 0), Vector3(depth, 0.05, goal_half_w * 2.0), net_mat)
	for z: float in [-goal_half_w - 0.05, goal_half_w + 0.05]:
		_net_panel(net, Vector3(mid_x, goal_h / 2.0, z), Vector3(depth, goal_h, 0.05), net_mat)

static func _net_panel(body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh_node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_node.mesh = mesh
	mesh_node.position = pos
	mesh_node.material_override = mat
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_node)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(size.x, 0.2), maxf(size.y, 0.2), maxf(size.z, 0.2))
	shape.shape = box
	shape.position = pos
	body.add_child(shape)

static func _stadium(root: Node3D, half_l: float, half_w: float) -> void:
	# Vallas publicitarias genéricas.
	var board_colors := [Color(0.1, 0.2, 0.55), Color(0.85, 0.85, 0.85), Color(0.75, 0.15, 0.12), Color(0.1, 0.45, 0.25)]
	var board_len := 10.0
	var count_l := int((half_l * 2.0 + 10.0) / board_len)
	for i in count_l:
		var bx := -half_l - 5.0 + board_len * (i + 0.5)
		var c: Color = board_colors[i % board_colors.size()]
		_box(root, Vector3(bx, 0.45, -half_w - 5.0), Vector3(board_len - 0.2, 0.9, 0.15), c)
	var count_w := int((half_w * 2.0) / board_len)
	for i in count_w:
		var bz := -half_w + board_len * (i + 0.5)
		var c: Color = board_colors[(i + 1) % board_colors.size()]
		for s: float in [-1.0, 1.0]:
			_box(root, Vector3(s * (half_l + 6.0), 0.45, bz), Vector3(0.15, 0.9, board_len - 0.2), c)

	# Gradas escalonadas con "público" de colores.
	var crowd_colors := [Color(0.26, 0.22, 0.2), Color(0.34, 0.27, 0.22), Color(0.22, 0.2, 0.22)]
	for tier in 4:
		var h := 1.5 + tier * 2.2
		var offset := 9.0 + tier * 3.2
		var c: Color = crowd_colors[tier % crowd_colors.size()]
		_box(root, Vector3(0, h / 2.0, -half_w - offset), Vector3(half_l * 2.0 + 30.0, h, 3.2), c)
		for s: float in [-1.0, 1.0]:
			_box(root, Vector3(s * (half_l + offset + 1.0), h / 2.0, 0), Vector3(3.2, h, half_w * 2.0 + 24.0), c)
	# Techo de la tribuna principal (lado opuesto a la cámara).
	_box(root, Vector3(0, 11.5, -half_w - 16.0), Vector3(half_l * 2.0 + 30.0, 0.4, 12.0), Color(0.6, 0.62, 0.66))

static func _corner_flag(root: Node3D, pos: Vector3) -> void:
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.02
	cyl.height = 1.5
	pole.mesh = cyl
	pole.position = pos + Vector3(0, 0.75, 0)
	pole.material_override = _material(Color(0.95, 0.95, 0.95))
	root.add_child(pole)
	_box(root, pos + Vector3(0.0, 1.35, 0.2), Vector3(0.02, 0.28, 0.38), Color(1.0, 0.85, 0.1))

# --- Primitivas ---

static func _rect(root: Node3D, cx: float, cz: float, sx: float, sz: float) -> void:
	var x0 := cx - sx / 2.0
	var x1 := cx + sx / 2.0
	var z0 := cz - sz / 2.0
	var z1 := cz + sz / 2.0
	_line(root, Vector3(x0, 0, z0), Vector3(x1, 0, z0))
	_line(root, Vector3(x0, 0, z1), Vector3(x1, 0, z1))
	_line(root, Vector3(x0, 0, z0), Vector3(x0, 0, z1))
	_line(root, Vector3(x1, 0, z0), Vector3(x1, 0, z1))

static func _line(root: Node3D, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.001:
		return
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(LINE_WIDTH, 0.01, length + LINE_WIDTH)
	node.mesh = mesh
	node.position = (a + b) / 2.0 + Vector3(0, LINE_Y, 0)
	node.rotation.y = atan2(b.x - a.x, b.z - a.z)
	node.material_override = _material(LINE_COLOR)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)

# Arco de circunferencia formado por segmentos. Para las esquinas (corner=true)
# solo se dibuja el cuarto de círculo dentro del campo.
static func _arc(root: Node3D, center: Vector3, radius: float, a0: float, a1: float, segments: int, corner := false, sx := 1.0, sz := 1.0) -> void:
	if corner:
		var base := atan2(-sz, -sx)
		a0 = base - PI / 4.0
		a1 = base + PI / 4.0
	for i in segments:
		var t0 := lerpf(a0, a1, float(i) / segments)
		var t1 := lerpf(a0, a1, float(i + 1) / segments)
		var p0 := center + Vector3(cos(t0) * radius, 0, sin(t0) * radius)
		var p1 := center + Vector3(cos(t1) * radius, 0, sin(t1) * radius)
		_line(root, p0, p1)

static func _spot(root: Node3D, pos: Vector3) -> void:
	var node := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.15
	cyl.bottom_radius = 0.15
	cyl.height = 0.01
	node.mesh = cyl
	node.position = pos + Vector3(0, LINE_Y, 0)
	node.material_override = _material(LINE_COLOR)
	root.add_child(node)

static func _plane(root: Node3D, size: Vector2, pos: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	var mat := _material(color)
	mat.roughness = 1.0
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)

static func _box(root: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = _material(color)
	root.add_child(node)

static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat
