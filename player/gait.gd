extends SkeletonModifier3D
## How he carries himself. The clips move his feet; this gives him a spine.
## Walking: chest open, chin level, shoulders answering the hips, hands low and
## late. Running: head still, chest over the front foot, elbows bent and driving.
## Gliding: one long line, feet together behind him, off the ground. Whatever he
## does, a foot that is down stays where it was put.

const STRIDE: float = 0.74 ## of the clip's; whoever moves him slows down to match

const REACH: float = 1.24 ## he is drawn smaller than he moves; a longer step makes up for it
const DOWN: float = 0.150 ## a foot lower than this is on the floor
const SOLE: float = 0.095 ## as near the floor as his ankle gets
const DRAG: float = 0.26 ## a planted foot gives way after this far

signal stepped(at: Vector3)

var walk: float = 0.0 ## how much of each, set by whoever owns him
var run: float = 0.0
var glide: float = 0.0
var glide_way := Vector3.BACK ## which way that takes him, as he faces: he leans into it
var air: float = 0.0 ## off the ground, out of a jump
var fall: float = 0.0 ## 0 going up, 1 coming down
var tall: float = 0.0 ## aiming: the clip sits down into it, and he does not
var arms: float = 1.0 ## less when his hands are wanted for something
var bank: float = 0.0
var _skel: Skeleton3D
var _b: Dictionary = {}
var _s: float = 0.0 ## which foot is forward, -1..1
var _late: float = 0.0
var _fingers: Array = []
var _tall: float = 0.0
var ground: bool = false ## there is a floor under him and he is using it
var still: bool = false
var sink: float = 0.0 ## metres his knees have given, on a spring
var sink_v: float = 0.0
var sink_to: float = 0.0
var jolt := Vector3.ZERO ## something hit him: a turn of the chest, on a spring
var jolt_v := Vector3.ZERO
var _pin: Dictionary = {"L": Vector3.INF, "R": Vector3.INF}
var _off: Dictionary = {"L": Vector3.ZERO, "R": Vector3.ZERO}
var own := Vector3.ZERO ## how far his own legs took him since last time; the rest is what he stands on moving
var _was := Vector3.INF
var _hold: float = 0.0
var _level: float = -1.0


func setup(skel: Skeleton3D) -> void:
	_skel = skel
	for n: String in ["hips", "spine1", "spine2", "chest", "neck", "head.001", "foot.L", "foot.R", "thigh.L", "thigh.R", "knee.L", "knee.R",
			"upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "hand.L", "hand.R"]:
		_b[n] = skel.find_bone(n)
	for s: String in ["L", "R"]:
		var a: Vector3 = skel.get_bone_global_pose(skel.find_bone("f_index.01." + s)).origin
		var c: Vector3 = skel.get_bone_global_pose(skel.find_bone("f_ring.01." + s)).origin
		var hand: Vector3 = _at("hand." + s)
		var tip: Vector3 = skel.get_bone_global_pose(skel.find_bone("f_middle.03." + s)).origin
		var k: Vector3 = skel.get_bone_global_pose(skel.find_bone("f_middle.01." + s)).origin
		# The fingers already bend a little the way they close.
		var way: float = signf((k - hand).cross(tip - k).dot(a - c))
		var joints: Array = []
		for f: String in ["f_index", "f_middle", "f_ring"]:
			for j: String in [".01.", ".02.", ".03."]:
				joints.append(skel.find_bone(f + j + s))
		_fingers.append([skel.find_bone("f_index.01." + s), skel.find_bone("f_ring.01." + s), way if way != 0.0 else 1.0, joints,
				[skel.find_bone("thumb.01." + s), skel.find_bone("thumb.02." + s), skel.find_bone("thumb.03." + s)]])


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
		_leg(side, foot[side])


## Two bones, the foot exactly there, the knee the way it was already pointing.
func _leg(side: String, foot: Transform3D) -> void:
	var a: Vector3 = _at("thigh." + side)
	var k: Vector3 = _at("knee." + side)
	var l1: float = a.distance_to(k)
	var l2: float = k.distance_to(_at("foot." + side))
	var to: Vector3 = foot.origin - a
	var d: float = clampf(to.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.998)
	var way: Vector3 = to.normalized()
	var out: Vector3 = (k - a) - way * (k - a).dot(way)
	# Nearly straight, it could point anywhere: then it points ahead of him.
	out += (Vector3.BACK - way * way.z) * 0.05
	out = out.normalized() if out.length() > 0.001 else Vector3.BACK
	var c: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	_aim("thigh." + side, "knee." + side, way * c + out * sqrt(1.0 - c * c), 1.0)
	_aim("knee." + side, "foot." + side, a + way * d - _at("knee." + side), 1.0)
	var f: Transform3D = _skel.get_bone_global_pose(_b["foot." + side])
	_skel.set_bone_global_pose(_b["foot." + side], Transform3D(foot.basis, f.origin))


## Down is down: from the moment it lands until it lifts, a foot does not move
## over the floor, whatever the clip and his speed make of each other.
func _plant(delta: float) -> void:
	var w: Transform3D = _skel.global_transform
	var inv: Transform3D = w.affine_inverse()
	var ride: Vector3 = w.origin - _was - own if _was != Vector3.INF else Vector3.ZERO
	_was = w.origin
	own = Vector3.ZERO
	if ground and _hold <= 0.0:
		# Just landed: they stay where they came down, from the first frame.
		_hold = 1.0
		_off = {"L": Vector3.ZERO, "R": Vector3.ZERO}
		_pin = {"L": Vector3.INF, "R": Vector3.INF}
	_hold = move_toward(_hold, 1.0 if ground else 0.0, delta * 8.0)
	var want: Dictionary = {}
	for side: String in ["L", "R"]:
		var x: Transform3D = _skel.get_bone_global_pose(_b["foot." + side])
		var at: Vector3 = w * x.origin
		var h: float = at.y - w.origin.y
		if ground and h < SOLE:
			at.y += (SOLE - h) # landing with his knees giving, the floor is still the floor
			h = SOLE
		var off: Vector3 = _off[side]
		var pin: Vector3 = _pin[side]
		if pin != Vector3.INF:
			pin += ride
		if off.length() > 0.8 or (pin != Vector3.INF and pin.distance_to(at) > 1.2):
			off = Vector3.ZERO # he was put somewhere else
			pin = Vector3.INF
		if ground and h < DOWN:
			if pin == Vector3.INF:
				pin = at + off
				if not still:
					stepped.emit(at)
			off = pin - at
			off.y = 0.0
			if off.length() > DRAG:
				off = off.limit_length(DRAG)
				pin = at + off
			if still and off.length() > 0.02:
				# Stopped with his feet anyhow: he sets them right, one and then the other.
				var other: String = "R" if side == "L" else "L"
				if side == "L" or (_off[other] as Vector3).length() < 0.09:
					off *= exp(-13.0 * delta)
					pin = at + off
		else:
			pin = Vector3.INF
			off *= exp(-11.0 * delta)
		_off[side] = off
		_pin[side] = pin
		var lift: float = minf(off.length() * 0.30, 0.05) if still else 0.0
		x.origin = inv * (at + (off + Vector3.UP * lift) * _hold)
		want[side] = x
	# The weight comes down through his knees and not through his shape.
	var g: Transform3D = _skel.get_bone_global_pose(_b["hips"])
	g.origin.y -= sink
	_skel.set_bone_global_pose(_b["hips"], g)
	for side: String in ["L", "R"]:
		_leg(side, want[side])


## Nobody runs with his fingers spread.
func _fists(w: float) -> void:
	if w < 0.02:
		return
	for h: Array in _fingers:
		var across: Vector3 = (_skel.get_bone_global_pose(h[0]).origin - _skel.get_bone_global_pose(h[1]).origin).normalized() * h[2]
		for i: int in h[3]:
			_bend(i, across, 0.62 * w)
		# The thumb folds down over them.
		var from: Vector3 = _skel.get_bone_global_pose(h[4][0]).origin
		var lies: Vector3 = _skel.get_bone_global_pose(h[4][2]).origin - from
		var turn: Vector3 = lies.cross(_skel.get_bone_global_pose(h[3][5]).origin - from)
		if turn.length_squared() > 0.0000001:
			for i: int in h[4]:
				_bend(i, turn.normalized(), 0.40 * w)


func _bend(i: int, axis: Vector3, by: float) -> void:
	var g: Transform3D = _skel.get_bone_global_pose(i)
	_skel.set_bone_global_pose(i, Transform3D(Basis(axis, by) * g.basis, g.origin))


## He takes his own weight, or somebody else's.
func give(speed: float) -> void:
	sink_v = minf(sink_v + speed, 3.4)


func _springs(delta: float) -> void:
	var d: float = minf(delta, 0.033)
	sink_v += ((sink_to - sink) * 210.0 - sink_v * 21.0) * d
	sink = clampf(sink + sink_v * d, -0.03, 0.24)
	jolt_v += (-jolt * 240.0 - jolt_v * 17.0) * d
	jolt = (jolt + jolt_v * d).limit_length(0.5)


## A longer stride about the hips, and the hips themselves on a level line.
func _stretch(r: float, delta: float) -> void:
	var hips: Transform3D = _skel.get_bone_global_pose(_b["hips"])
	var foot: Dictionary = {}
	for side: String in ["L", "R"]:
		var x: Transform3D = _skel.get_bone_global_pose(_b["foot." + side])
		x.origin.z = (x.origin.z - hips.origin.z) * lerpf(1.0, REACH, r) + hips.origin.z
		foot[side] = x
	_level = hips.origin.y if _level < 0.0 or r < 0.05 else lerpf(_level, hips.origin.y, 1.0 - exp(-2.5 * delta))
	hips.origin.y = lerpf(hips.origin.y, _level, 0.65 * r)
	_skel.set_bone_global_pose(_b["hips"], hips)
	for side: String in ["L", "R"]:
		_leg(side, foot[side])


func _process_modification_with_delta(delta: float) -> void:
	if _skel == null:
		return
	_springs(delta)
	if walk + run + glide + tall + air > 0.004:
		_carry(delta)
	if sink > 0.004 or jolt.length_squared() > 0.000004:
		_turn("spine1", Vector3(sink * 0.9, 0.0, 0.0) + jolt * 0.4)
		_turn("chest", Vector3(sink * 0.7, 0.0, 0.0) + jolt * 0.6)
		_turn("neck", Vector3(-sink * 1.3, 0.0, 0.0) - jolt * 0.55)
	if ground or _hold > 0.0:
		_plant(delta)
	else:
		_was = Vector3.INF


func _carry(delta: float) -> void:
	var step: float = clampf((_at("foot.L").z - _at("foot.R").z) / 0.62, -1.0, 1.0)
	_s = lerpf(_s, step, 1.0 - exp(-18.0 * delta))
	_late = lerpf(_late, _s, 1.0 - exp(-9.0 * delta))
	var w: float = walk
	var r: float = run * (1.0 - glide)
	var g: float = smoothstep(0.0, 1.0, glide)
	# The hips lead, the shoulders answer, the head does neither.
	var yaw: float = -0.15 * _s * w - 0.10 * _s * r
	var roll: float = 0.055 * _late * w
	var way: Vector3 = glide_way * Vector3(1, 0, 1)
	var lean: float = -0.055 * w + 0.06 * r + 0.34 * g * way.z
	roll -= 0.30 * g * way.x
	var foot: Dictionary = {}
	if r > 0.01:
		_stretch(r, delta)
	if maxf(w, tall) > 0.01:
		for side: String in ["L", "R"]:
			var x: Transform3D = _skel.get_bone_global_pose(_b["foot." + side])
			x.origin.z = lerpf(x.origin.z, (x.origin.z - _at("hips").z) * STRIDE + _at("hips").z, w)
			x.origin.x = lerpf(x.origin.x, (x.origin.x - _at("hips").x) * 0.62 + _at("hips").x, tall) # feet under him, not astride
			foot[side] = x
	if tall > 0.01:
		_turn("spine1", Vector3(-0.10 * tall, 0.0, 0.0))
	_turn("hips", Vector3(0.0, 0.07 * _s * w, -0.045 * _s * w))
	_turn("spine1", Vector3(lean * 0.45, yaw * 0.35, roll * 0.5 + bank * g * 0.3))
	_turn("chest", Vector3(lean * 0.55, yaw * 0.65, roll * 0.5 + bank * g * 0.3))
	# Running, the clip drops his head. He looks where he is going.
	_turn("neck", Vector3(-lean * 0.70 + 0.045 * w - 0.30 * r, -yaw * 0.8, -roll))
	_turn("head.001", Vector3(0.16 * r, 0.0, 0.0))
	if maxf(w, tall) > 0.01:
		_stand_tall(foot, maxf(w, tall * 0.80), delta)
	if g > 0.01:
		# Legs trail, one a little ahead of the other.
		var ahead: float = maxf(way.z, 0.0)
		var side: float = way.x * 0.55
		var back: float = maxf(-way.z, 0.0)
		_aim("thigh.L", "knee.L", Vector3(0.05 - side, -1.0, -0.42 * ahead + 0.50 * back + 0.03 * sin(_t * 2.3)), g)
		_aim("knee.L", "foot.L", Vector3(-side, -1.0, -1.15 * ahead - 0.25 * (1.0 - ahead)), g)
		_aim("thigh.R", "knee.R", Vector3(-0.07 - side, -1.0, 0.10 + 0.62 * back), g)
		_aim("knee.R", "foot.R", Vector3(-side, -1.0, -0.95 * ahead - 0.15 * (1.0 - ahead)), g)
		_turn("foot.L", Vector3((0.25 + 0.50 * ahead) * g, 0, 0))
		_turn("foot.R", Vector3((0.20 + 0.45 * ahead) * g, 0, 0))
	if air > 0.01 and g < 0.99:
		_fly(air * (1.0 - g))
	_t += delta
	_fists(r * clampf(arms, 0.0, 1.0))
	var a: float = clampf(arms, 0.0, 1.0)
	if a < 0.01 or w + r + g < 0.004 or air > 0.99:
		return
	for side: String in ["L", "R"]:
		var x: float = 1.0 if side == "L" else -1.0
		var sw: float = -_late * x # against the foot on its own side
		# Low and a little wide, the weight of the hand arriving after the elbow.
		var up_walk := Vector3(0.20 * x, -1.0, -0.06 + 0.30 * sw)
		var lo_walk := Vector3(0.05 * x, -1.0, 0.24 + 0.36 * sw)
		# Driven from the shoulder: the elbow goes well back, the hand never far in front.
		var dr: float = clampf(sw * 1.7, -1.0, 1.0)
		var up_run := Vector3(0.30 * x, -0.86, -0.42 + 0.66 * dr)
		var lo_run := Vector3(-0.10 * x - 0.14 * x * dr, -0.62 + 0.86 * dr, 0.80 - 0.10 * dr)
		var up_glide := Vector3(0.52 * x - 0.5 * way.x, -0.72, -0.70 * way.z)
		var lo_glide := Vector3(0.40 * x - 0.6 * way.x, -0.66, -0.86 * way.z + 0.25 * (1.0 - absf(way.z)))
		var all: float = maxf(maxf(w, r * 0.82) * (1.0 - air), g)
		var sum: float = maxf(w + r + g, 0.001)
		_aim("upper_arm." + side, "forearm." + side, (up_walk * w + up_run * r + up_glide * g) / sum, all * a)
		_aim("forearm." + side, "hand." + side, (lo_walk * w + lo_run * r + lo_glide * g) / sum, all * a)


## Going up, gathered in. Coming down, his arms out and bent for balance and one
## foot ahead of the other, reaching for the floor.
func _fly(w: float) -> void:
	var f: float = smoothstep(0.0, 1.0, fall)
	_turn("spine1", Vector3(lerpf(0.10, 0.04, f) * w, 0.0, 0.0))
	_turn("chest", Vector3(lerpf(0.06, 0.14, f) * w, 0.0, 0.0))
	_turn("neck", Vector3(lerpf(-0.12, -0.08, f) * w, 0.0, 0.0))
	var sway: float = 0.06 * sin(_t * 5.0)
	for side: String in ["L", "R"]:
		var x: float = 1.0 if side == "L" else -1.0
		var lead: float = 0.26 * x
		_aim("upper_arm." + side, "forearm." + side, Vector3(lerpf(0.34, 0.66, f) * x, lerpf(-0.95, -0.86 + sway * x, f), lerpf(-0.42, -0.22, f) + lead), 0.9 * w * clampf(arms, 0.0, 1.0))
		_aim("forearm." + side, "hand." + side, Vector3(lerpf(0.06, 0.40, f) * x, lerpf(-0.45, -0.34 + sway, f), 0.72 + lead), 0.9 * w * clampf(arms, 0.0, 1.0))
	var down: float = 0.85 * w * f * (1.0 - _hold)
	_aim("thigh.L", "knee.L", Vector3(0.10, -1.0, 0.16), down)
	_aim("knee.L", "foot.L", Vector3(0.02, -1.0, -0.62), down)
	_aim("thigh.R", "knee.R", Vector3(-0.10, -1.0, 0.52), down)
	_aim("knee.R", "foot.R", Vector3(-0.02, -1.0, -0.12), down)


var _t: float = 0.0
