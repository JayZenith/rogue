extends SkeletonModifier3D
## How he goes down. The knees first, then all of him, the way he was hit; he
## lands with his weight on the floor and stays as he landed.

const SECS: float = 0.95
## How thick he is round each of these, so that he lies on the floor and not in it.
const THICK: Dictionary = {"head.001": 0.12, "chest": 0.15, "hips": 0.12, "hand.L": 0.05, "hand.R": 0.05, "forearm.L": 0.07, "forearm.R": 0.07, "upper_arm.L": 0.12, "upper_arm.R": 0.12, "knee.L": 0.07, "knee.R": 0.07, "foot.L": 0.05, "foot.R": 0.05}
const BUCKLE: Dictionary = {"thigh.L": Vector3(-0.85, 0, 0.1), "thigh.R": Vector3(-0.6, 0, -0.1), "knee.L": Vector3(1.5, 0, 0), "knee.R": Vector3(1.2, 0, 0), "spine1": Vector3(0.3, 0, 0.1), "neck": Vector3(0.5, 0.2, 0)}

var way: float = 1.0 ## 1 on his face, -1 on his back
var over: float = 0.0 ## how far he has tipped, 0..1
var _t: float = 0.0
var _lies: Dictionary = {}


func _init(forward: float = 1.0) -> void:
	way = forward
	# No two the same.
	var a: float = randf()
	var c: float = randf()
	_lies = {"spine1": ["spine2", Vector3(0.10 * a - 0.05, 1, 0.02)], "chest": ["neck", Vector3(0.12 * c - 0.06, 1, 0.0)], "neck": ["head.001", Vector3(0.30 * a - 0.15, 1, 0.06)],
		"upper_arm.L": ["forearm.L", Vector3(1.0, 0.5 * a - 0.55, -0.05)], "forearm.L": ["hand.L", Vector3(0.7, 1.1 * a - 0.2, 0.0)],
		"upper_arm.R": ["forearm.R", Vector3(-0.75, -0.55 - 0.4 * c, -0.05)], "forearm.R": ["hand.R", Vector3(-0.9 + c, -0.8, 0.0)],
		"thigh.L": ["knee.L", Vector3(0.22 + 0.25 * c, -1, 0.0)], "knee.L": ["foot.L", Vector3(0.05 - 0.45 * c, -1, -0.02)],
		"thigh.R": ["knee.R", Vector3(-0.30 - 0.25 * a, -1, 0.10 * a)], "knee.R": ["foot.R", Vector3(-0.10 + 0.4 * a, -1, -0.12 * a)]}


## How the whole of him is turned, on top of the way he was facing.
func tip() -> Basis:
	return Basis(Vector3.UP, 0.25 * over) * Basis(Vector3.RIGHT, way * PI * 0.5 * over)


func done() -> bool:
	return over >= 1.0


## In the air he only goes limp: the rest of it takes a floor.
func step(delta: float, floored: bool = true) -> void:
	_t = _t + delta if floored else minf(_t + delta, maxf(_t, SECS * 0.42))
	var f: float = clampf(_t / SECS, 0.0, 1.0)
	over = pow(smoothstep(0.30, 1.0, f), 2.0)


func _process_modification() -> void:
	var s: Skeleton3D = get_skeleton()
	var down: float = smoothstep(0.0, 0.42, _t / SECS) * (1.0 - over)
	for n: String in BUCKLE:
		var r: Vector3 = (BUCKLE[n] as Vector3) * down
		if r.length() > 0.001:
			var i: int = s.find_bone(n)
			var x: Transform3D = s.get_bone_global_pose(i)
			s.set_bone_global_pose(i, Transform3D(Basis(r.normalized(), r.length()) * x.basis, x.origin))
	if over > 0.0:
		for n: String in _lies:
			var i: int = s.find_bone(n)
			var x: Transform3D = s.get_bone_global_pose(i)
			var now: Vector3 = (s.get_bone_global_pose(s.find_bone(_lies[n][0])).origin - x.origin).normalized()
			s.set_bone_global_pose(i, Transform3D(Basis(Quaternion.IDENTITY.slerp(Quaternion(now, (_lies[n][1] as Vector3).normalized()), over)) * x.basis, x.origin))
	# Whatever is lowest is on the floor.
	var g: Transform3D = s.global_transform
	var low: float = INF
	for n: String in THICK:
		low = minf(low, (g * s.get_bone_global_pose(s.find_bone(n)).origin).y - float(THICK[n]) * 0.8)
	var h: int = s.find_bone("hips")
	var hips: Transform3D = s.get_bone_global_pose(h)
	hips.origin += g.basis.inverse() * Vector3.UP * (g.origin.y - low)
	s.set_bone_global_pose(h, hips)
