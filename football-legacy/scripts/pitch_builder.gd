extends RefCounted
class_name PitchBuilder

# Lo físico del campo, igual en todos los estadios: suelo con rozamiento, porterías (postes,
# larguero, armazón y una red que frena el balón y se comba con él) y banderines de córner.
# El césped, las gradas, el público y la luz los pone Stadium.

const NET_SHADER := preload("res://shaders/net.gdshader")
const FLAG_SHADER := preload("res://shaders/flag.gdshader")
const NET_DEPTH := 2.0
const POST_R := 0.06

# Devuelve los materiales de las dos redes (0 = portería de x negativa, 1 = de x positiva).
static func build(root: Node3D, half_l: float, half_w: float, goal_half_w: float, goal_h: float) -> Array[ShaderMaterial]:
	_ground(root)
	var nets: Array[ShaderMaterial] = []
	nets.append(_goal(root, half_l, -1.0, goal_half_w, goal_h))
	nets.append(_goal(root, half_l, 1.0, goal_half_w, goal_h))
	var i := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_corner_flag(root, Vector3(sx * half_l, 0, sz * half_w), i * 1.7)
			i += 1
	return nets

static func _ground(root: Node3D) -> void:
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

static func _goal(root: Node3D, half_l: float, side: float, goal_half_w: float, goal_h: float) -> ShaderMaterial:
	var x := half_l * side
	var frame_mat := _material(Color(0.97, 0.97, 0.95))
	frame_mat.roughness = 0.35

	var posts := StaticBody3D.new()
	posts.collision_layer = 1
	posts.collision_mask = 0
	var post_phys := PhysicsMaterial.new()
	post_phys.bounce = 0.35
	posts.physics_material_override = post_phys
	root.add_child(posts)
	for z: float in [-goal_half_w - POST_R, goal_half_w + POST_R]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = POST_R
		cyl.bottom_radius = POST_R
		cyl.height = goal_h + POST_R
		post.mesh = cyl
		post.position = Vector3(x + side * POST_R, (goal_h + POST_R) / 2.0, z)
		post.material_override = frame_mat
		posts.add_child(post)
		var post_shape := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = POST_R
		cs.height = goal_h
		post_shape.shape = cs
		post_shape.position = Vector3(post.position.x, goal_h / 2.0, z)
		posts.add_child(post_shape)
	var bar := MeshInstance3D.new()
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = POST_R
	bar_mesh.bottom_radius = POST_R
	bar_mesh.height = goal_half_w * 2.0 + POST_R * 4.0
	bar.mesh = bar_mesh
	bar.rotation.x = PI / 2.0
	bar.position = Vector3(x + side * POST_R, goal_h + POST_R, 0)
	bar.material_override = frame_mat
	posts.add_child(bar)
	var bar_shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(POST_R * 2.0, POST_R * 2.0, bar_mesh.height)
	bar_shape.shape = bs
	bar_shape.position = bar.position
	posts.add_child(bar_shape)

	# Armazón trasero: tubos finos que sujetan la red.
	var line_x := x + side * POST_R * 2.0
	var back_x := x + side * (NET_DEPTH + POST_R * 2.0)
	var tube_mat := _material(Color(0.85, 0.86, 0.88))
	for z: float in [-goal_half_w, goal_half_w]:
		_tube(root, Vector3(line_x, goal_h, z), Vector3(back_x, goal_h, z), 0.022, tube_mat)
		_tube(root, Vector3(back_x, 0.0, z), Vector3(back_x, goal_h, z), 0.022, tube_mat)
	_tube(root, Vector3(back_x, goal_h, -goal_half_w), Vector3(back_x, goal_h, goal_half_w), 0.022, tube_mat)
	_tube(root, Vector3(back_x, 0.02, -goal_half_w), Vector3(back_x, 0.02, goal_half_w), 0.022, tube_mat)

	# Red física: absorbe el balón (cajas invisibles).
	var net := StaticBody3D.new()
	net.collision_layer = 1
	net.collision_mask = 0
	var net_phys := PhysicsMaterial.new()
	net_phys.bounce = 0.0
	net_phys.absorbent = true
	net_phys.friction = 1.0
	net.physics_material_override = net_phys
	root.add_child(net)
	var mid_x := x + side * (NET_DEPTH / 2.0 + POST_R * 2.0)
	_net_box(net, Vector3(back_x, goal_h / 2.0, 0), Vector3(0.05, goal_h, goal_half_w * 2.0))
	_net_box(net, Vector3(mid_x, goal_h, 0), Vector3(NET_DEPTH, 0.05, goal_half_w * 2.0))
	for z: float in [-goal_half_w - 0.05, goal_half_w + 0.05]:
		_net_box(net, Vector3(mid_x, goal_h / 2.0, z), Vector3(NET_DEPTH, goal_h, 0.05))

	# Red visible: cuatro paños subdivididos para que puedan combarse.
	var buf := StandGeometry.Buf.new()
	var w := goal_half_w * 2.0
	_net_panel(buf, Vector3(back_x, 0.0, -goal_half_w), Vector3(0, 0, 1), w, Vector3.UP, goal_h, Vector3(side, 0, 0))
	_net_panel(buf, Vector3(line_x, goal_h, -goal_half_w), Vector3(0, 0, 1), w, Vector3(side, 0, 0), NET_DEPTH, Vector3.UP)
	for z: float in [-goal_half_w, goal_half_w]:
		_net_panel(buf, Vector3(line_x, 0.0, z), Vector3(side, 0, 0), NET_DEPTH, Vector3.UP, goal_h, Vector3(0, 0, signf(z)))
	var mat := ShaderMaterial.new()
	mat.shader = NET_SHADER
	var mesh := ArrayMesh.new()
	buf.commit(mesh, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 0.6
	root.add_child(mi)
	return mat

static func _net_box(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(size.x, 0.2), maxf(size.y, 0.2), maxf(size.z, 0.2))
	shape.shape = box
	shape.position = pos
	body.add_child(shape)

# Paño de red de lu x lv metros a partir de `origin`, con la normal hacia fuera de la portería.
static func _net_panel(buf: StandGeometry.Buf, origin: Vector3, du: Vector3, lu: float, dv: Vector3, lv: float, nrm: Vector3) -> void:
	var nu := maxi(2, int(ceil(lu / 0.3)))
	var nv := maxi(2, int(ceil(lv / 0.3)))
	for i in nu:
		for j in nv:
			var corners := []
			var uvs := []
			var free := []
			for c: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				var u := c.x / nu * lu
				var v := c.y / nv * lv
				corners.append(origin + du * u + dv * v)
				uvs.append(Vector2(u, v))
				free.append(Vector2(sin(PI * c.x / nu) * sin(PI * c.y / nv), 0.0))
			buf.quad(corners, [nrm, nrm, nrm, nrm], uvs, free, Color.WHITE)

static func _tube(root: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var node := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = a.distance_to(b)
	cyl.radial_segments = 8
	node.mesh = cyl
	var dir := (b - a).normalized()
	var ref := Vector3.FORWARD if absf(dir.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var bx := ref.cross(dir).normalized()
	node.transform = Transform3D(Basis(bx, dir, bx.cross(dir)), (a + b) * 0.5)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)

static func _corner_flag(root: Node3D, pos: Vector3, phase: float) -> void:
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.016
	cyl.bottom_radius = 0.02
	cyl.height = 1.55
	cyl.radial_segments = 8
	pole.mesh = cyl
	pole.position = pos + Vector3(0, 0.775, 0)
	pole.material_override = _material(Color(0.95, 0.95, 0.95))
	root.add_child(pole)
	var cloth := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.46, 0.34)
	q.subdivide_width = 8
	q.subdivide_depth = 4
	q.center_offset = Vector3(0.23, 0.0, 0.0)
	cloth.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = FLAG_SHADER
	mat.set_shader_parameter("phase", phase)
	mat.set_shader_parameter("checks", 1.0)
	cloth.material_override = mat
	cloth.position = pos + Vector3(0, 1.36, 0)
	# Todas ondean hacia el mismo lado: el del viento.
	cloth.rotation.y = deg_to_rad(-25.0)
	root.add_child(cloth)

static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat
