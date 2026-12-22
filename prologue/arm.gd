extends SkeletonModifier3D
## Puts one fingertip on a point: shoulder and elbow bend so that it gets there.

var chain: Array[StringName] = [] ## upper arm, forearm, hand, fingertip
var target := Vector3.ZERO ## world
var reach: float = 0.0 ## 0 the clip has the arm, 1 the finger is there
var out := Vector3.DOWN ## which way the elbow goes, world
var along := Vector3.DOWN ## which way the hand points, world
var _i: PackedInt32Array


func _turn(s: Skeleton3D, bone: int, about: Vector3, from: Vector3, to: Vector3) -> void:
	if from.length() < 0.001 or to.length() < 0.001:
		return
	var q := Quaternion(from.normalized(), to.normalized())
	var x: Transform3D = s.get_bone_global_pose(bone)
	s.set_bone_global_pose(bone, Transform3D(Basis(q) * x.basis, about + q * (x.origin - about)))


func _process_modification_with_delta(_d: float) -> void:
	if reach <= 0.001:
		return
	var s: Skeleton3D = get_skeleton()
	if _i.is_empty():
		for b in chain:
			_i.append(s.find_bone(b))
	var w: Transform3D = s.global_transform.affine_inverse()
	var a: Vector3 = s.get_bone_global_pose(_i[0]).origin
	var b: Vector3 = s.get_bone_global_pose(_i[1]).origin
	var c: Vector3 = s.get_bone_global_pose(_i[2]).origin
	var tip: Vector3 = s.get_bone_global_pose(_i[3]).origin
	var way: Vector3 = (w.basis * along).normalized()
	var k: float = smoothstep(0.0, 1.0, reach)
	# The hand turns towards the glass as it gets there.
	var hand: Vector3 = (tip - c).normalized().slerp(way, k)
	var goal: Vector3 = tip.lerp(w * target, k) - hand * tip.distance_to(c)
	var l1: float = a.distance_to(b)
	var l2: float = b.distance_to(c)
	var line: Vector3 = goal - a
	var d: float = clampf(line.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var n: Vector3 = line.normalized()
	var was: Vector3 = (b - a) - n * (b - a).dot(n)
	var pole: Vector3 = was.normalized().lerp((w.basis * out).normalized(), k)
	pole = (pole - n * pole.dot(n)).normalized()
	var x: float = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var elbow: Vector3 = a + n * x + pole * sqrt(maxf(l1 * l1 - x * x, 0.0))
	_turn(s, _i[0], a, b - a, elbow - a)
	b = s.get_bone_global_pose(_i[1]).origin
	c = s.get_bone_global_pose(_i[2]).origin
	_turn(s, _i[1], b, c - b, a + n * d - b)
	c = s.get_bone_global_pose(_i[2]).origin
	tip = s.get_bone_global_pose(_i[3]).origin
	_turn(s, _i[2], c, tip - c, hand)
