extends SkeletonModifier3D
## Both hands round it in front of his chest, being pushed apart, then both arms straight out.
## Runs after the animation and the gun arm, so it works over any step he is taking.

var _nova: Node3D
var _skel: Skeleton3D
var _spine: Array[int] = []
var _arms: Array = []
var _head: int = -1


func setup(nova: Node3D, skel: Skeleton3D) -> void:
	_nova = nova
	_skel = skel
	for n: String in ["spine1", "spine2", "chest"]:
		_spine.append(skel.find_bone(n))
	_head = skel.find_bone("head.001")
	for s: String in ["L", "R"]:
		_arms.append([skel.find_bone("upper_arm." + s), skel.find_bone("forearm." + s), skel.find_bone("hand." + s)])


func _process_modification() -> void:
	var w: float = smoothstep(0.0, 1.0, _nova.weight)
	if w <= 0.003:
		return
	var swing: float = _nova.swing
	# The model faces +Z: he hunches in over it, rears back, and puts his back into it.
	var bend: float = 0.10 + 0.20 * _nova.k if swing <= 0.0 else lerpf(0.0, 0.42, swing)
	bend += minf(swing, 0.0) * 1.5
	for i in _spine.size():
		var g: Transform3D = _skel.get_bone_global_pose(_spine[i])
		_skel.set_bone_global_pose(_spine[i], Transform3D(Basis(Vector3.RIGHT, bend * w / 3.0) * g.basis, g.origin))
	var inv: Transform3D = _skel.global_transform.affine_inverse()
	var c: Vector3 = inv * _nova.centre()
	var r: float = _nova.radius() / maxf(_skel.global_basis.get_scale().x, 0.01)
	var chest: Vector3 = _skel.get_bone_global_pose(_spine[2]).origin
	# It shakes him, near the top.
	var tremble: float = 0.012 * _nova.k * _nova.k * (1.0 if swing <= 0.0 else 0.0)
	for n in _arms.size():
		var a: Array = _arms[n]
		var from: Vector3 = _skel.get_bone_global_pose(a[0]).origin
		var side: Vector3 = Vector3.RIGHT * signf(from.x - chest.x)
		# One a little over it and one a little under, both of them holding it in.
		var up: Vector3 = Vector3.UP * (0.10 if n == 1 else -0.10) * (1.0 - maxf(swing, 0.0))
		var hold: Vector3 = c + side * (r * 0.80 + 0.07) + up * (0.5 + r) - Vector3.BACK * (r * 0.25 + 0.04)
		var push: Vector3 = c + side * (r * 0.35 + 0.05) - Vector3.BACK * (r * 0.95 + 0.05)
		var to: Vector3 = hold.lerp(push, smoothstep(0.0, 0.6, swing)) + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * tremble
		_reach(a, to, side * 1.0 + Vector3.DOWN * 0.45 - Vector3.BACK * 0.25, w)
		_nova.shoulders[n] = _skel.global_transform * _skel.get_bone_global_pose(a[0]).origin
		_nova.elbows[n] = _skel.global_transform * _skel.get_bone_global_pose(a[1]).origin
		_nova.hands[n] = _skel.global_transform * _skel.get_bone_global_pose(a[2]).origin
	_look(w)


## His eyes stay on what he is going to hit, however far back he leans.
func _look(w: float) -> void:
	if _head < 0:
		return
	var way: Vector3 = (_skel.global_basis.inverse() * _nova.aim()).normalized()
	var yaw: float = clampf(atan2(way.x, way.z), -1.0, 1.0)
	var pitch: float = clampf(asin(clampf(way.y, -1.0, 1.0)), -0.7, 0.7)
	var g: Transform3D = _skel.get_bone_global_pose(_head)
	var to := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch) * _skel.get_bone_global_rest(_head).basis
	_skel.set_bone_global_pose(_head, Transform3D(Basis(g.basis.get_rotation_quaternion().slerp(to.get_rotation_quaternion(), w)).scaled_local(g.basis.get_scale()), g.origin))


## Two bones, one target.
func _reach(a: Array, to: Vector3, pole: Vector3, w: float) -> void:
	var s: Vector3 = _skel.get_bone_global_pose(a[0]).origin
	var e: Vector3 = _skel.get_bone_global_pose(a[1]).origin
	var h: Vector3 = _skel.get_bone_global_pose(a[2]).origin
	var l1: float = s.distance_to(e)
	var l2: float = e.distance_to(h)
	var way: Vector3 = to - s
	var d: float = clampf(way.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.985)
	way = way.normalized()
	var along: float = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var off: Vector3 = (pole - way * pole.dot(way)).normalized() * sqrt(maxf(0.0, l1 * l1 - along * along))
	_turn(a[0], (e - s).normalized(), (way * along + off).normalized(), w)
	var e2: Vector3 = _skel.get_bone_global_pose(a[1]).origin
	var h2: Vector3 = _skel.get_bone_global_pose(a[2]).origin
	_turn(a[1], (h2 - e2).normalized(), (s + way * d - e2).normalized(), w)


func _turn(bone: int, from: Vector3, to: Vector3, w: float) -> void:
	var g: Transform3D = _skel.get_bone_global_pose(bone)
	var q := Quaternion.IDENTITY.slerp(Quaternion(from, to), w)
	_skel.set_bone_global_pose(bone, Transform3D(Basis(q) * g.basis, g.origin))
