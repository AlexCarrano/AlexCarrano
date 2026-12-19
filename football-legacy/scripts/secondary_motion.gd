extends SkeletonModifier3D
class_name SecondaryMotion

# Movimiento secundario aplicado sobre la pose ya animada (cada fotograma, sin guardar):
#  - cuello y cabeza giran hacia un punto (normalmente el balón), con límites y suavizado;
#  - cadenas de muelles para la melena, la coleta y los cuatro faldones del bajo de la
#    camiseta. Las partículas viven en coordenadas globales: la inercia y el aire las
#    retrasan cuando el jugador arranca, frena o gira.

const STEP := 1.0 / 60.0
const MAX_STEPS := 4

var look_target := Vector3.ZERO   # coordenadas globales
var look_weight := 0.0            # 0..1, se suaviza aquí

var _look_w := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _acc := 0.0
var _chest := -1
var _neck := -1
var _head := -1
var _chains: Array[Dictionary] = []

func configure(skel: Skeleton3D, hair_style: String) -> void:
	_chest = skel.find_bone("chest")
	_neck = skel.find_bone("neck")
	_head = skel.find_bone("head")
	var hs := PlayerVisual.HEAD_SCALE
	var head_spheres := [[Vector3(0.0, 0.085, 0.032) * hs, 0.088 * hs], [Vector3(0.0, -0.075, -0.005) * hs, 0.062 * hs],
		[Vector3(0.0, -0.17, -0.03) * hs, 0.10 * hs]]
	if hair_style == "melena":
		_add_chain(skel, ["hair_1", "hair_2", "hair_3"], "hair_end",
			{"stiffness": 260.0, "damping": 0.16, "drag": 1.4, "gravity": Vector3(0, -1.5, 0), "max_angle": deg_to_rad(55.0), "spheres": head_spheres})
	elif hair_style == "coleta":
		_add_chain(skel, ["tail_1", "tail_2", "tail_3"], "tail_end",
			{"stiffness": 140.0, "damping": 0.12, "drag": 2.2, "gravity": Vector3(0, -1.0, 0), "max_angle": deg_to_rad(75.0), "spheres": head_spheres})
	for side: String in ["F", "B", "L", "R"]:
		var bone := "hem_" + side
		var b := skel.find_bone(bone)
		if b < 0:
			continue
		var o := skel.get_bone_rest(b).origin
		var outward := Vector3(o.x, 0.0, o.z).normalized()
		_add_chain(skel, [bone], bone + "_end",
			{"stiffness": 520.0, "damping": 0.22, "drag": 0.7, "gravity": Vector3.ZERO, "max_angle": deg_to_rad(24.0), "outward": outward})

func _add_chain(skel: Skeleton3D, names: Array, end_name: String, params: Dictionary) -> void:
	var bones := PackedInt32Array()
	var tails: Array[Vector3] = []
	for i in names.size():
		var b := skel.find_bone(str(names[i]))
		var child_name := str(names[i + 1]) if i + 1 < names.size() else end_name
		var c := skel.find_bone(child_name)
		if b < 0 or c < 0:
			return
		bones.append(b)
		tails.append(skel.get_bone_rest(c).origin)
	var chain := {"bones": bones, "tails": tails, "parent": skel.get_bone_parent(bones[0]), "params": params,
		"pos": [], "prev": [], "head_prev": Vector3.INF}
	_chains.append(chain)

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _head < 0:
		return
	var dt := clampf(get_process_delta_time(), 0.0, 0.1)
	var xf := sk.global_transform
	var xf_inv := xf.affine_inverse()
	var head_g := _apply_look(sk, xf_inv, dt)
	_acc = minf(_acc + dt, STEP * MAX_STEPS)
	var steps := 0
	while _acc >= STEP:
		_acc -= STEP
		steps += 1
	for chain in _chains:
		var parent_bone := int(chain["parent"])
		var parent_g := head_g if parent_bone == _head else sk.get_bone_global_pose(parent_bone)
		_simulate(sk, xf, xf_inv, chain, parent_g, head_g, steps, dt)

# Gira cuello (40 %) y cabeza (60 %) hacia el objetivo. Devuelve la pose global nueva de la cabeza.
func _apply_look(sk: Skeleton3D, xf_inv: Transform3D, dt: float) -> Transform3D:
	var chest_g := sk.get_bone_global_pose(_chest)
	var neck_g := sk.get_bone_global_pose(_neck)
	var head_g := sk.get_bone_global_pose(_head)
	var k := 1.0 - exp(-dt * 6.0)
	_look_w = lerpf(_look_w, clampf(look_weight, 0.0, 1.0), k)
	var target_s := xf_inv * look_target
	var eye := head_g * (Vector3(0.0, 0.112, 0.115) * PlayerVisual.HEAD_SCALE)
	var to := target_s - eye
	if to.length() > 0.35:
		var local := chest_g.basis.inverse() * to.normalized()
		var yaw := clampf(atan2(local.x, local.z), -1.15, 1.15)
		var pitch := clampf(asin(clampf(local.y, -1.0, 1.0)), -0.6, 0.45)
		_yaw = lerpf(_yaw, yaw, k)
		_pitch = lerpf(_pitch, pitch, k)
	if _look_w < 0.005:
		return head_g
	var desired_c := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var desired := (chest_g.basis * desired_c).normalized()
	var face := head_g.basis.z.normalized()
	if face.dot(desired) < -0.9:
		return head_g
	var q_w := Quaternion.IDENTITY.slerp(Quaternion(face, desired), _look_w)
	var q_n := Quaternion.IDENTITY.slerp(q_w, 0.4)
	var neck_basis := Basis(q_n) * neck_g.basis
	var head_basis := Basis(q_w) * head_g.basis
	var head_origin := neck_g.origin + q_n * (head_g.origin - neck_g.origin)
	sk.set_bone_pose_rotation(_neck, (chest_g.basis.inverse() * neck_basis).get_rotation_quaternion())
	sk.set_bone_pose_rotation(_head, (neck_basis.inverse() * head_basis).get_rotation_quaternion())
	return Transform3D(head_basis, head_origin)

func _simulate(sk: Skeleton3D, xf: Transform3D, xf_inv: Transform3D, chain: Dictionary, parent_g: Transform3D, head_g: Transform3D, steps: int, dt: float) -> void:
	var bones: PackedInt32Array = chain["bones"]
	var tails: Array[Vector3] = chain["tails"]
	var pos: Array = chain["pos"]
	var prev: Array = chain["prev"]
	var p: Dictionary = chain["params"]
	var stiffness: float = p["stiffness"]
	var damping: float = p["damping"]
	var drag: float = p["drag"]
	var gravity: Vector3 = p["gravity"]
	var max_angle: float = p["max_angle"]
	var spheres: Array = []
	for s: Array in p.get("spheres", []):
		spheres.append([xf * (head_g * (s[0] as Vector3)), float(s[1]) * xf.basis.get_scale().x])
	var outward := Vector3.ZERO
	if p.has("outward"):
		outward = (xf.basis * (parent_g.basis * (p["outward"] as Vector3))).normalized()
	var reset := pos.size() != bones.size()
	if reset:
		pos.clear()
		prev.clear()
	# Velocidad de la raíz de la cadena (para el rozamiento con el aire).
	var root_w := xf * (parent_g * sk.get_bone_rest(bones[0]).origin)
	var head_prev: Vector3 = chain["head_prev"]
	var root_vel := Vector3.ZERO
	if head_prev != Vector3.INF and dt > 0.0:
		root_vel = (root_w - head_prev) / dt
		if root_vel.length() > 25.0:  # teletransporte (saque, reposición): reinicia
			reset = true
			root_vel = Vector3.ZERO
	chain["head_prev"] = root_w
	var cur := parent_g
	for i in bones.size():
		var b := bones[i]
		var g := cur * sk.get_bone_rest(b)
		var head_s := g.origin
		var tail_rest_s := g * tails[i]
		var head_w := xf * head_s
		var tail_rest_w := xf * tail_rest_s
		var length := head_w.distance_to(tail_rest_w)
		if reset:
			if pos.size() <= i:
				pos.append(tail_rest_w)
				prev.append(tail_rest_w)
			else:
				pos[i] = tail_rest_w
				prev[i] = tail_rest_w
		var x: Vector3 = pos[i]
		var xp: Vector3 = prev[i]
		var rest_dir := (tail_rest_w - head_w).normalized()
		for _s in steps:
			var accel := (tail_rest_w - x) * stiffness + gravity - root_vel * drag
			var nx := x + (x - xp) * (1.0 - damping) + accel * STEP * STEP
			for sph: Array in spheres:
				var c: Vector3 = sph[0]
				var r: float = sph[1]
				var d := nx - c
				if d.length() < r:
					nx = c + d.normalized() * r
			var dir := (nx - head_w).normalized()
			var ang := rest_dir.angle_to(dir)
			if ang > max_angle:
				dir = rest_dir.slerp(dir, max_angle / ang).normalized()
			nx = head_w + dir * length
			if outward != Vector3.ZERO:
				var off := (nx - tail_rest_w).dot(outward)
				if off < 0.0:
					nx = head_w + ((nx - outward * off) - head_w).normalized() * length
			xp = x
			x = nx
		pos[i] = x
		prev[i] = xp
		var dir_rest_s := (tail_rest_s - head_s).normalized()
		var dir_new_s := (xf_inv * x - head_s).normalized()
		var new_basis := g.basis
		if dir_rest_s.dot(dir_new_s) < 0.99999:
			new_basis = Basis(Quaternion(dir_rest_s, dir_new_s)) * g.basis
		sk.set_bone_pose_rotation(b, (cur.basis.inverse() * new_basis).get_rotation_quaternion())
		cur = Transform3D(new_basis, head_s)
