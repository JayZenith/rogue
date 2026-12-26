extends SkeletonModifier3D
## A blow, taken standing. All of him whips the way it went, his arms and head
## late; then his feet catch, wide and low, and he comes up out of it. He never
## goes down for it. A lighter one only turns him from the hips up.

const SNAP: float = 0.045 ## struck, and already bent
const CATCH: float = 0.15 ## his feet have it from here
const RISES: float = 0.40
const SECS: float = 0.74
const LIGHT: float = 0.36

var _gait: SkeletonModifier3D
var _t: float = 9.0
var _way := Vector3.BACK ## where it pushes him, in his own terms
var _hard: float = 1.0
var _heavy: bool = false
var _side: float = 1.0
var _drop: float = 0.0


func setup(gait: SkeletonModifier3D) -> void:
	_gait = gait


func go(way: Vector3, hard: float, heavy: bool) -> void:
	if not heavy and _heavy and _t < SECS:
		return
	_t = 0.0
	_way = way.normalized()
	_hard = hard
	_heavy = heavy
	_side = signf(_way.x) if absf(_way.x) > 0.25 else (1.0 if randf() < 0.5 else -1.0)
	active = true


func stop() -> void:
	_t = 9.0
	_heavy = false


func _process_modification_with_delta(delta: float) -> void:
	_t += delta
	var secs: float = SECS if _heavy else LIGHT
	if _t >= secs:
		active = false
		return
	var s: Skeleton3D = get_skeleton()
	var hit: float = smoothstep(0.0, SNAP, _t)
	var over: Vector3 = Vector3.UP.cross(_way) # turns the top of him that way
	if not _heavy:
		var w: float = hit * (1.0 - smoothstep(0.08, LIGHT, _t)) * _hard
		_whip(over, w * 0.75, smoothstep(0.02, 0.10, _t))
		_fling(w * 0.45)
		return
	var whip: float = hit * (1.0 - smoothstep(CATCH * 0.7, CATCH + 0.13, _t))
	var brace: float = smoothstep(CATCH * 0.5, CATCH + 0.07, _t) * (1.0 - smoothstep(RISES, SECS, _t))
	var legs: float = smoothstep(0.0, 0.10, _t) * (1.0 - smoothstep(RISES + 0.06, SECS, _t))
	# The hips go first and low; the feet are put down either side of them.
	var foot: Dictionary = {}
	for n: String in ["L", "R"]:
		var x: float = 1.0 if n == "L" else -1.0
		var rest: Transform3D = s.get_bone_global_rest(s.find_bone("foot." + n))
		# The one on the side he is thrown to reaches out and catches him.
		var first: bool = x == _side
		rest.origin += Vector3(0.13 * x, 0.0, 0.0) + _way * (0.40 if first else -0.26)
		rest.origin.y += 0.10 * (1.0 - smoothstep(0.0, CATCH, _t)) if first else 0.0
		var now: Transform3D = s.get_bone_global_pose(s.find_bone("foot." + n))
		foot[n] = Transform3D(Basis(now.basis.get_rotation_quaternion().slerp(rest.basis.get_rotation_quaternion(), legs)).scaled(now.basis.get_scale()), now.origin.lerp(rest.origin, legs))
	var h: int = s.find_bone("hips")
	var hips: Transform3D = s.get_bone_global_pose(h)
	var stood: Vector3 = s.get_bone_global_rest(h).origin
	hips.origin = hips.origin.lerp(Vector3(stood.x, stood.y * (1.0 - 0.10 * whip - 0.25 * brace), stood.z) + _way * 0.10 * whip, legs)
	s.set_bone_global_pose(h, hips)
	for n: String in foot:
		_gait._leg(n, foot[n])
	_whip(over, whip * 1.05 * _hard, smoothstep(0.03, 0.12, _t))
	_fling(whip)
	if brace > 0.01:
		# Folded over his own front leg, against the way he slides; eyes up.
		_gait._turn("spine1", (Vector3(0.38, 0.0, 0.0) - over * 0.10) * brace)
		_gait._turn("chest", (Vector3(0.30, 0.16 * _side, 0.0) - over * 0.12) * brace)
		_gait._turn("neck", Vector3(-0.42, -0.10 * _side, 0.0) * brace)
		var near: String = "L" if _side > 0.0 else "R"
		var far: String = "R" if _side > 0.0 else "L"
		# One hand toward the floor, the other out behind for balance.
		_gait._aim("upper_arm." + near, "forearm." + near, Vector3(0.42 * _side, -1.0, 0.42), brace)
		_gait._aim("forearm." + near, "hand." + near, Vector3(0.10 * _side, -1.0, 0.30), brace)
		_gait._aim("upper_arm." + far, "forearm." + far, Vector3(-0.85 * _side, -0.55, -0.50), brace)
		_gait._aim("forearm." + far, "hand." + far, Vector3(-0.60 * _side, -0.70, -0.10), brace)


## Chest first. The head is left behind, and then it is not.
func _whip(over: Vector3, w: float, late: float) -> void:
	_gait._turn("spine1", over * 0.32 * w)
	_gait._turn("chest", (over * 0.42 + Vector3.UP * 0.34 * _side) * w)
	_gait._turn("neck", over * lerpf(-0.50, 0.38, late) * w)


## His arms stay where they were when the rest of him has gone.
func _fling(w: float) -> void:
	for n: String in ["L", "R"]:
		var x: float = 1.0 if n == "L" else -1.0
		_gait._aim("upper_arm." + n, "forearm." + n, Vector3(0.85 * x, -0.35, 0.0) - _way * 0.95, w * 0.85)
		_gait._aim("forearm." + n, "hand." + n, Vector3(0.35 * x, -0.10, 0.0) - _way * 1.1, w * 0.75)
