extends SkeletonModifier3D
## How he carries himself. The clips move his feet; this gives him a spine.
## Walking: chest open, chin level, shoulders answering the hips, hands low and
## late. Running: head still, chest over the front foot, arms trailing. Gliding:
## one long line, feet together behind him, off the ground.

const STRIDE: float = 0.74 ## of the clip's; whoever moves him slows down to match

var walk: float = 0.0 ## how much of each, set by whoever owns him
var run: float = 0.0
var glide: float = 0.0
var arms: float = 1.0 ## less when his hands are wanted for something
var bank: float = 0.0
var _skel: Skeleton3D
var _b: Dictionary = {}
var _s: float = 0.0 ## which foot is forward, -1..1
var _late: float = 0.0
var _tall: float = 0.0


func setup(skel: Skeleton3D) -> void:
	_skel = skel
	for n: String in ["hips", "spine1", "spine2", "chest", "neck", "head.001", "foot.L", "foot.R", "thigh.L", "thigh.R", "knee.L", "knee.R",
			"upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "hand.L", "hand.R"]:
		_b[n] = skel.find_bone(n)


func _at(n: String) -> Vector3:
	return _skel.get_bone_global_pose(_b[n]).origin


## Turned about the body's own axes, carrying what hangs from it.
func _turn(n: String, r: Vector3) -> void:
	var i: int = _b[n]
	if i < 0 or r.length_squared() < 0.0000001:
		return
	var g: Transform3D = _skel.get_bone_global_pose(i)
	_skel.set_bone_global_pose(i, Transform3D(Basis(r.normalized(), r.length()) * g.basis, g.origin))


func _aim(a: String, b: String, way: Vector3, w: float) -> void:
	var g: Transform3D = _skel.get_bone_global_pose(_b[a])
	var now: Vector3 = (_at(b) - g.origin).normalized()
	_skel.set_bone_global_pose(_b[a], Transform3D(Basis(Quaternion.IDENTITY.slerp(Quaternion(now, way.normalized()), w)) * g.basis, g.origin))


## The clip walks him with his knees bent. Up, until the leg he is stood on is
## nearly straight; the feet stay where the clip put them.
func _stand_tall(foot: Dictionary, w: float, delta: float) -> void:
	var on: String = "L" if foot["L"].origin.y < foot["R"].origin.y else "R"
	var h: Vector3 = _at("thigh." + on)
	var long: float = h.distance_to(_at("knee." + on)) + _at("knee." + on).distance_to(_at("foot." + on))
	var flat := Vector2(foot[on].origin.x - h.x, foot[on].origin.z - h.z).length()
	var want: float = foot[on].origin.y + sqrt(maxf(pow(long * 0.985, 2.0) - flat * flat, 0.0)) - h.y
	want = clampf(want, 0.0, long * 0.24)
	_tall = lerpf(_tall, want, 1.0 - exp(-(12.0 if want > _tall else 1.6) * delta))
	var hips: Transform3D = _skel.get_bone_global_pose(_b["hips"])
	hips.origin.y += _tall * w
	_skel.set_bone_global_pose(_b["hips"], hips)
	for side: String in ["L", "R"]:
		var a: Vector3 = _at("thigh." + side)
		var k: Vector3 = _at("knee." + side)
		var l1: float = a.distance_to(k)
		var l2: float = k.distance_to(_at("foot." + side))
		var to: Vector3 = foot[side].origin - a
		var d: float = clampf(to.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.998)
		var way: Vector3 = to.normalized()
		var out: Vector3 = (k - a) - way * (k - a).dot(way)
		out = out.normalized() if out.length() > 0.01 else Vector3.BACK
		var c: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
		var knee: Vector3 = way * c + out * sqrt(1.0 - c * c)
		_aim("thigh." + side, "knee." + side, knee, 1.0)
		_aim("knee." + side, "foot." + side, a + way * d - _at("knee." + side), 1.0)
		var f: Transform3D = _skel.get_bone_global_pose(_b["foot." + side])
		_skel.set_bone_global_pose(_b["foot." + side], Transform3D((foot[side] as Transform3D).basis, f.origin))


func _process_modification_with_delta(delta: float) -> void:
	if _skel == null or walk + run + glide < 0.004:
		return
	var step: float = clampf((_at("foot.L").z - _at("foot.R").z) / 0.62, -1.0, 1.0)
	_s = lerpf(_s, step, 1.0 - exp(-18.0 * delta))
	_late = lerpf(_late, _s, 1.0 - exp(-9.0 * delta))
	var w: float = walk
	var r: float = run * (1.0 - glide)
	var g: float = smoothstep(0.0, 1.0, glide)
	# The hips lead, the shoulders answer, the head does neither.
	var yaw: float = -0.15 * _s * w - 0.10 * _s * r
	var roll: float = 0.055 * _late * w
	var lean: float = -0.055 * w + 0.20 * r + 0.34 * g
	var foot: Dictionary = {}
	if w > 0.01:
		for side: String in ["L", "R"]:
			var x: Transform3D = _skel.get_bone_global_pose(_b["foot." + side])
			x.origin.z = lerpf(x.origin.z, (x.origin.z - _at("hips").z) * STRIDE + _at("hips").z, w)
			foot[side] = x
	_turn("hips", Vector3(0.0, 0.07 * _s * w, -0.045 * _s * w))
	_turn("spine1", Vector3(lean * 0.45, yaw * 0.35, roll * 0.5 + bank * g * 0.3))
	_turn("chest", Vector3(lean * 0.55, yaw * 0.65, roll * 0.5 + bank * g * 0.3))
	_turn("neck", Vector3(-lean * 0.70 + 0.045 * w, -yaw * 0.8, -roll))
	if w > 0.01:
		_stand_tall(foot, w, delta)
	if g > 0.01:
		# Legs trail, one a little ahead of the other.
		_aim("thigh.L", "knee.L", Vector3(0.05, -1.0, -0.42 + 0.03 * sin(_t * 2.3)), g)
		_aim("knee.L", "foot.L", Vector3(0.0, -1.0, -1.15), g)
		_aim("thigh.R", "knee.R", Vector3(-0.07, -1.0, 0.10), g)
		_aim("knee.R", "foot.R", Vector3(0.0, -1.0, -0.95), g)
		_turn("foot.L", Vector3(0.75 * g, 0, 0))
		_turn("foot.R", Vector3(0.65 * g, 0, 0))
	_t += delta
	var a: float = clampf(arms, 0.0, 1.0)
	if a < 0.01:
		return
	for side: String in ["L", "R"]:
		var x: float = 1.0 if side == "L" else -1.0
		var sw: float = -_late * x # against the foot on its own side
		# Low and a little wide, the weight of the hand arriving after the elbow.
		var up_walk := Vector3(0.20 * x, -1.0, -0.06 + 0.30 * sw)
		var lo_walk := Vector3(0.05 * x, -1.0, 0.24 + 0.36 * sw)
		var up_run := Vector3(0.30 * x, -0.88, -0.62 + 0.26 * sw)
		var lo_run := Vector3(0.10 * x, -0.80, -0.20 + 0.42 * sw)
		var up_glide := Vector3(0.52 * x, -0.72, -0.70)
		var lo_glide := Vector3(0.40 * x, -0.66, -0.86)
		var all: float = maxf(maxf(w, r * 0.82), g)
		var sum: float = maxf(w + r + g, 0.001)
		_aim("upper_arm." + side, "forearm." + side, (up_walk * w + up_run * r + up_glide * g) / sum, all * a)
		_aim("forearm." + side, "hand." + side, (lo_walk * w + lo_run * r + lo_glide * g) / sum, all * a)


var _t: float = 0.0
