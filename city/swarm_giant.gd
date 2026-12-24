extends Node3D
## The Warden, from memory. Every limb is a shell of living bodies hung on a
## black core; shoot them off and you see in. It walks by falling from one foot
## to the other, hits with its arms, and keeps the mind behind its ribs, where
## you have to dig. City coordinates, like the crowd's.

signal stepped(at: Vector3)
signal slammed(at: Vector3, radius: float)

const Difficulty = preload("res://player/difficulty.gd")
const Kit = preload("res://effects_shared/android_kit.gd")
const Fx = preload("res://city/city_swarm_fx.gd")
const Burst = preload("res://city/city_combat_fx.gd")
const RED := Color(1.0, 0.10, 0.05)
const HIP: float = 6.6
const LEG: float = 3.75
const UPPER: float = 4.5
const FORE: float = 5.0
const STRIDE: float = 3.6
const SLAM_R: float = 4.6
## Limb: [from joint, to joint, radius there, radius there, rows, bodies round]
const LIMBS: Array = [
	["hip_l", "knee_l", 1.0, 0.85, 2, 5], ["knee_l", "foot_l", 0.8, 0.62, 2, 3],
	["hip_r", "knee_r", 1.0, 0.85, 2, 5], ["knee_r", "foot_r", 0.8, 0.62, 2, 3],
	["pelvis", "belly", 1.35, 1.25, 1, 6], ["belly", "chest", 1.45, 2.15, 2, 7], ["chest", "neck", 2.2, 1.3, 1, 8],
	["shoulder_l", "elbow_l", 1.0, 0.8, 2, 4], ["elbow_l", "hand_l", 0.8, 0.7, 3, 3],
	["shoulder_r", "elbow_r", 1.0, 0.8, 2, 4], ["elbow_r", "hand_r", 0.8, 0.7, 3, 3],
	["neck", "head", 0.7, 0.9, 1, 6]]
const RIBS: Array = [5, 6] ## the limbs that cover the mind

var crowd: Node3D
var player: Node3D
var up_time: float = 0.0
var active: bool = false
var slots: Array = [] ## [limb, along 0..1, angle, body or -1, twist]
var core_at := Vector3.ZERO
var root := Vector3(0, 0, 2)
var facing: float = 0.0

var _j: Dictionary = {}
var _cores: Array[MeshInstance3D] = []
var _core: MeshInstance3D
var _core_light: OmniLight3D
var _eyes: OmniLight3D
var _feet: Dictionary = {}
var _hands: Dictionary = {}
var _lift: String = ""
var _lift_t: float = 0.0
var _lift_from := Vector3.ZERO
var _lift_to := Vector3.ZERO
var _attack: StringName = &""
var _at: float = 0.0
var _arm: String = "l"
var _mark := Vector3.ZERO
var _hit: bool = false
var _wait: float = 2.0
var _nth: int = 0
var _fill: float = 0.0
var _swing_a: float = 0.0
var stagger: float = 0.0
var _was: float = 0.0
var _hurt: float = 0.0 ## just been hit where it matters
var _hide: StandardMaterial3D
var _hot: StandardMaterial3D


func _ready() -> void:
	for l in LIMBS.size():
		var d: Array = LIMBS[l]
		for r in d[4]:
			for k in d[5]:
				slots.append([l, (float(r) + 0.5) / float(d[4]), TAU * (float(k) + 0.5 * float(r % 2)) / float(d[5]), -1, randf_range(-0.35, 0.35)])
	var hide := StandardMaterial3D.new()
	hide.albedo_color = Color(0.012, 0.010, 0.012)
	hide.roughness = 0.9
	hide.metallic = 0.3
	hide.emission_enabled = true
	hide.emission = Color(0.30, 0.010, 0.004)
	hide.emission_energy_multiplier = 0.06
	_hide = hide
	for d: Array in LIMBS:
		var c := CapsuleMesh.new()
		c.radius = 0.5
		c.height = 2.0
		c.radial_segments = 14
		c.rings = 4
		c.material = hide
		var mi := MeshInstance3D.new()
		mi.mesh = c
		add_child(mi)
		_cores.append(mi)
	var s := SphereMesh.new()
	s.radius = 0.85
	s.height = 1.7
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(5.0, 1.3, 0.8)
	s.material = hot
	_hot = hot
	_core = MeshInstance3D.new()
	_core.mesh = s
	add_child(_core)
	_core_light = OmniLight3D.new()
	_core_light.light_color = RED
	_core_light.omni_range = 16.0
	add_child(_core_light)
	_eyes = OmniLight3D.new()
	_eyes.light_color = RED
	_eyes.omni_range = 9.0
	_eyes.light_energy = 3.0
	add_child(_eyes)
	visible = false
	set_process(false)


func rise(at: Vector3, face: float) -> void:
	root = Vector3(at.x, 0.0, at.z)
	facing = face
	up_time = 0.0
	stagger = 0.0
	active = true
	_attack = &""
	_wait = 3.4
	_lift = ""
	for s: String in ["l", "r"]:
		_feet[s] = root + _side(s) * 1.5
		_hands[s] = root + _side(s) * 3.4 + _ahead() * 2.5 + Vector3.UP * 1.0
	visible = true
	set_process(true)
	_solve(0.0)


## Lets go of everyone: dead, or `up` of them into the air, `out` of them onto
## the ground round it, and the rest are spent.
func fall(kill: bool, up: int = 0, out: int = 0) -> void:
	active = false
	visible = false
	set_process(false)
	var order: Array = slots.duplicate()
	order.shuffle()
	for s: Array in order:
		var i: int = s[3]
		s[3] = -1
		if i < 0 or crowd.state[i] != crowd.CLING:
			continue
		var away: Vector3 = crowd.pose[i].origin - (root + Vector3.UP * 5.0)
		away = away.normalized()
		if kill:
			crowd.drop(i, Vector3(randf_range(-3, 3), randf_range(-1, 2), randf_range(-3, 3)))
		elif up > 0:
			up -= 1
			crowd.launch(i, away * 26.0 + Vector3.UP * 12.0)
		elif out > 0:
			out -= 1
			crowd.pos[i] = crowd.pose[i].origin
			var a: float = randf() * TAU
			crowd.leap(i, _ground(root + Vector3(cos(a), 0, sin(a)) * randf_range(5.0, 11.0)), randf_range(0.7, 1.2), 1.0)
		else:
			crowd.drop(i, away * 9.0)


func _ground(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -40, 40), 0.0, clampf(p.z, -2.5, 40))


func _side(s: String) -> Vector3:
	return Vector3(cos(facing), 0, -sin(facing)) * (1.0 if s == "l" else -1.0)


func _ahead() -> Vector3:
	return Vector3(sin(facing), 0, cos(facing))


# ---------------------------------------------------------------- the bodies in it
func filled() -> float:
	var n: int = 0
	for s: Array in slots:
		if s[3] >= 0:
			n += 1
	return float(n) / float(slots.size())


## 1 = you cannot see the mind at all.
func cover() -> float:
	var n: int = 0
	var all: int = 0
	for s: Array in slots:
		if s[0] in RIBS:
			all += 1
			if s[3] >= 0:
				n += 1
	return float(n) / float(all)


func is_open() -> bool:
	return active and up_time > 2.5 and cover() < 0.5


func seat(s: Array) -> Transform3D:
	var d: Array = LIMBS[s[0]]
	var a: Vector3 = _j[d[0]]
	var b: Vector3 = _j[d[1]]
	var ax: Vector3 = (b - a).normalized()
	var u: Vector3 = ax.cross(_ahead())
	u = (u if u.length() > 0.1 else ax.cross(Vector3.RIGHT)).normalized()
	var w: Vector3 = ax.cross(u)
	var out: Vector3 = u * cos(s[2]) + w * sin(s[2])
	var r: float = lerpf(d[2], d[3], s[1])
	# Belly to the limb, lying along it, heads every which way.
	var along: Vector3 = ax.rotated(out, s[4] + (PI if int(s[2] * 10.0) % 2 else 0.0))
	var basis := Basis(along.cross(-out), along, -out)
	return Transform3D(basis * 1.42, a.lerp(b, s[1]) + out * (r * 0.82) - along * 1.3)


## Give a free body a place, if there is one. They climb: feet first.
func take(i: int) -> bool:
	var open: Array = []
	for s: Array in slots:
		if s[3] < 0:
			open.append(s)
	if open.is_empty():
		return false
	# From the feet up while it is being made; the ribs last after that.
	var s: Array = open[randi() % mini(open.size(), 12)] if up_time < 5.0 else open.pick_random()
	if s[0] in RIBS and up_time > 5.0:
		s = open.pick_random()
	s[3] = i
	crowd.leap(i, seat(s).origin, randf_range(0.6, 1.1), randf_range(0.4, 1.3))
	return true


func lose(i: int) -> void:
	for s: Array in slots:
		if s[3] == i:
			s[3] = -1


# ---------------------------------------------------------------- moving
func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	up_time += delta
	# It only goes up when somebody has put one in the middle of it.
	if stagger > _was:
		_hurt = 1.0
		Burst.spawn_sparks(get_parent(), to_global(core_at), Color(1.0, 0.55, 0.30), 26, 17.0)
	stagger = maxf(stagger - delta, 0.0)
	_was = stagger
	var p: Vector3 = to_local(player.global_position) if is_instance_valid(player) else Vector3(0, 0, 30)
	var to: Vector3 = p - root
	to.y = 0.0
	var ready: bool = up_time > 3.0 and stagger <= 0.0
	if ready and _attack == &"":
		facing = lerp_angle(facing, atan2(to.x, to.z), 1.0 - exp(-1.3 * delta))
		if to.length() > 9.0:
			root = _ground(root + to.normalized() * delta * 2.7)
		_wait -= delta
		if _wait <= 0.0:
			_begin(p, to.length())
	_walk(delta)
	_solve(delta)
	if _attack != &"":
		_swing(delta, p)
	for s: Array in slots:
		var i: int = s[3]
		if i < 0:
			continue
		var st: int = crowd.state[i]
		if st == crowd.LEAP:
			# The place it is jumping for has moved.
			crowd.goal[i] = seat(s).origin
		elif st == crowd.CLING:
			crowd.cling(i, seat(s))
		elif st == crowd.HUNT:
			crowd.cling(i, seat(s))
			crowd.glow[i] = 1.0
		else:
			s[3] = -1
	var open: float = 1.0 - smoothstep(0.45, 0.75, cover())
	_hurt = move_toward(_hurt, 0.0, delta * 3.4)
	# Dull while it is covered: shots there do nothing. When they do it is
	# punched in and gutters: no glare, it is hit thirty times.
	_hot.albedo_color = Color(1.3, 0.10, 0.05).lerp(Color(5.0, 1.3, 0.8), open).lerp(Color(1.6, 0.35, 0.15), _hurt)
	_hide.emission_energy_multiplier = 0.06 + 0.9 * _hurt # it goes all the way down the limbs
	_core.scale = Vector3.ONE * (lerpf(0.4, 0.95, open) + 0.1 * sin(up_time * 9.0)) * (1.0 - 0.45 * _hurt) * smoothstep(0.5, 2.5, up_time)
	_core_light.light_energy = (1.5 + 9.0 * open) * (0.8 + 0.2 * sin(up_time * 9.0))


func _walk(delta: float) -> void:
	if _lift == "":
		var worst: String = ""
		var far: float = 1.5
		for s: String in ["l", "r"]:
			var d: float = (_feet[s] - (root + _side(s) * 1.5)).length()
			if d > far:
				far = d
				worst = s
		if worst != "":
			_lift = worst
			_lift_t = 0.0
			_lift_from = _feet[worst]
			_lift_to = _ground(root + _side(worst) * 1.5 + (root + _side(worst) * 1.5 - _feet[worst]).limit_length(STRIDE * 0.45))
		return
	_lift_t += delta / 0.85
	var f: float = minf(_lift_t, 1.0)
	# Slow to leave the ground, quick to find it.
	var e: float = f * f * (3.0 - 2.0 * f)
	_feet[_lift] = _lift_from.lerp(_lift_to, e) + Vector3.UP * sin(PI * pow(f, 1.4)) * 1.7
	if f >= 1.0:
		_feet[_lift] = _lift_to
		stepped.emit(_lift_to)
		_lift = ""


## While it is being made there is nothing to see of a limb nobody has got to yet.
func _bare() -> void:
	var on: Dictionary = {}
	for s: Array in slots:
		if s[3] >= 0 and crowd.state[s[3]] == crowd.CLING:
			on[s[0]] = int(on.get(s[0], 0)) + 1
	for l in _cores.size():
		_cores[l].visible = up_time > 5.0 or int(on.get(l, 0)) > 1


func _solve(delta: float) -> void:
	if up_time < 5.2:
		_bare()
	var grow: float = smoothstep(0.0, 2.8, up_time)
	var sink: float = 2.6 * smoothstep(0.0, 0.4, stagger)
	var fwd: Vector3 = _ahead()
	var side: Vector3 = _side("l")
	var mid: Vector3 = (_feet["l"] + _feet["r"]) * 0.5 if not _feet.is_empty() else root
	mid.y = 0.0
	var breath: float = sin(up_time * 1.6) * 0.12
	# Weight over whichever foot is down.
	var lean: float = 0.0
	if _lift != "":
		lean = (-1.0 if _lift == "l" else 1.0) * sin(PI * minf(_lift_t, 1.0)) * 0.7
	var hips: Vector3 = mid.lerp(root, 0.5) + Vector3.UP * (HIP * lerpf(0.25, 1.0, grow) - sink + breath * 0.5) + side * lean
	_j["pelvis"] = hips
	_j["belly"] = hips + Vector3.UP * 1.7 * grow + fwd * 0.5
	var back: Vector3 = fwd * -1.5 * _hurt * _hurt # folded back round the hole
	_j["chest"] = hips + Vector3.UP * (4.2 * grow + breath) + fwd * 1.5 + back
	_j["neck"] = hips + Vector3.UP * (5.7 * grow + breath) + fwd * 2.3 + back * 1.5
	var nod: Vector3 = fwd.rotated(Vector3.UP, sin(up_time * 0.9) * 0.25)
	_j["head"] = _j["neck"] + Vector3.UP * 0.9 * grow + nod * 1.5
	core_at = _j["chest"] + fwd * 1.0 + Vector3.DOWN * 0.3
	_core.position = core_at
	_core_light.position = core_at + fwd * 1.6
	_eyes.position = _j["head"] + nod * 1.6
	for s: String in ["l", "r"]:
		var o: Vector3 = _side(s)
		var hip: Vector3 = hips + o * 1.0
		_j["hip_" + s] = hip
		_j["foot_" + s] = _feet[s] + Vector3.UP * 0.4
		_j["knee_" + s] = _bend(hip, _j["foot_" + s], LEG, LEG, fwd + o * 0.35)
		var sh: Vector3 = _j["chest"] + o * 2.5 + Vector3.UP * 0.5
		_j["shoulder_" + s] = sh
		if _attack == &"" or _arm != s:
			# Knuckles nearly on the road.
			var other: String = "r" if s == "l" else "l"
			var rest: Vector3 = root + o * 3.3 + fwd * (2.2 + (_feet[other] - root).dot(fwd) * 0.8) + Vector3.UP * (1.3 + sin(up_time * 1.3 + (0.0 if s == "l" else 2.0)) * 0.5)
			_hands[s] = _hands[s].lerp(rest, 1.0 - exp(-3.0 * delta)) if delta > 0.0 else rest
		var hand: Vector3 = sh + (_hands[s] - sh).limit_length(UPPER + FORE - 0.05)
		_j["hand_" + s] = hand
		_j["elbow_" + s] = _bend(sh, hand, UPPER, FORE, o * 1.0 - fwd * 0.7 + Vector3.UP * 0.4)
	for l in LIMBS.size():
		var d: Array = LIMBS[l]
		var a: Vector3 = _j[d[0]]
		var b: Vector3 = _j[d[1]]
		var ax: Vector3 = b - a
		var len_: float = maxf(ax.length(), 0.1)
		var y: Vector3 = ax / len_
		var x: Vector3 = y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var r: float = (d[2] + d[3]) * 0.42 * smoothstep(0.2, 2.4, up_time)
		_cores[l].transform = Transform3D(Basis(x * r, y * (len_ + r) * 0.5, x.cross(y) * r), (a + b) * 0.5)


static func _bend(a: Vector3, b: Vector3, la: float, lb: float, hint: Vector3) -> Vector3:
	var to: Vector3 = b - a
	var d: float = clampf(to.length(), 0.1, la + lb - 0.01)
	var ax: Vector3 = to.normalized()
	var x: float = (la * la - lb * lb + d * d) / (2.0 * d)
	var h: float = sqrt(maxf(la * la - x * x, 0.0))
	var side: Vector3 = hint - ax * hint.dot(ax)
	return a + ax * x + (side.normalized() if side.length() > 0.01 else Vector3.UP) * h


# ---------------------------------------------------------------- hitting
const TELL: Dictionary = {&"slam": 1.4, &"sweep": 0.95, &"throw": 0.9}
var _hold: float = 0.0

func _begin(p: Vector3, far: float) -> void:
	_nth += 1
	_hold = 0.45 if Difficulty.hard and _nth % 4 == 0 else 0.0
	_at = 0.0
	_hit = false
	_arm = "l" if (p - root).dot(_side("l")) > 0.0 else "r"
	_attack = &"sweep" if _nth % 3 == 0 and far < 13.0 else &"slam" if far < 14.5 else &"throw"
	_mark = p
	if _attack == &"slam":
		_sound(&"warden_inhale", -4.0, 0.8)
	elif _attack == &"sweep":
		_sound(&"warden_roar", -7.0, 1.1)
		_swing_a = facing + (1.25 if _arm == "l" else -1.25)


func _swing(delta: float, p: Vector3) -> void:
	# The way up is the tell: that is what is longer or shorter. How it comes down is not.
	var w: float = Difficulty.warn()
	var was: float = _at
	_at += delta / (w if _at < TELL[_attack] else 1.0)
	if _hold > 0.0 and _attack == &"slam" and was < 0.70 and _at >= 0.70:
		# Up, and not yet. It has not picked the place either.
		_hold -= delta
		_at = 0.699
	var fwd: Vector3 = _ahead()
	match _attack:
		&"slam":
			if _at < 0.75:
				# Follows you, then commits.
				_mark = _mark.lerp(Vector3(p.x, 0.0, p.z), 1.0 - exp(-8.0 * delta))
				_mark = root + (_mark - root).limit_length(11.5)
				_hands[_arm] = _hands[_arm].lerp(root + fwd * 1.0 + _side(_arm) * 3.0 + Vector3.UP * 15.0, 1.0 - exp(-6.0 * delta))
				if _hold <= 0.0 and _at + delta / w >= 0.75:
					Fx.spawn_timed(get_parent(), to_global(_mark), RED, SLAM_R, 0.65 * w)
			elif _at < 1.4:
				_hands[_arm] = _hands[_arm].lerp(root + fwd * 1.5 + _side(_arm) * 2.6 + Vector3.UP * 16.0, 1.0 - exp(-6.0 * delta))
			elif _at < 1.56:
				_hands[_arm] = _hands[_arm].lerp(_mark + Vector3.UP * 0.5, 1.0 - exp(-26.0 * delta))
			elif not _hit:
				_hit = true
				_hands[_arm] = _mark + Vector3.UP * 0.5
				slammed.emit(_mark, SLAM_R)
				if is_instance_valid(player) and p.y < 2.6:
					player.call(&"apply_blast_damage", 34.0, to_global(_mark), SLAM_R, 17.0)
			elif _at > (3.3 if Difficulty.easy else 2.6):
				_done(0.8)
		&"sweep":
			if _at < 0.95:
				_hands[_arm] = _hands[_arm].lerp(root + Vector3(sin(_swing_a), 0, cos(_swing_a)) * 9.0 + Vector3.UP * 1.0, 1.0 - exp(-7.0 * delta))
			elif _at < 1.75:
				var f: float = (_at - 0.95) / 0.8
				var a: float = _swing_a + (-2.7 if _arm == "l" else 2.7) * f * f * (3.0 - 2.0 * f)
				_hands[_arm] = root + Vector3(sin(a), 0, cos(a)) * 9.6 + Vector3.UP * 0.9
				var e: Vector3 = _j["elbow_" + _arm]
				var h: Vector3 = _j["hand_" + _arm]
				var near: Vector3 = Geometry3D.get_closest_point_to_segment(p + Vector3.UP, e, h)
				if not _hit and is_instance_valid(player) and near.distance_to(p + Vector3.UP) < 1.7:
					_hit = true
					var away: Vector3 = (p - root).normalized()
					player.call(&"_apply_damage", 28.0, 0.8, 1.2, away * 18.0, 5.0)
			elif _at > 2.3:
				_done(0.9)
		&"throw":
			_hands[_arm] = _hands[_arm].lerp(root + _side(_arm) * (3.0 if _at > 0.8 else 5.0) + (fwd * 8.0 if _at > 0.8 else -fwd * 3.0) + Vector3.UP * 11.0, 1.0 - exp(-(14.0 if _at > 0.8 else 5.0) * delta))
			if _at > 0.9 and not _hit:
				_hit = true
				_sound(&"whoosh", -4.0, 0.6)
				var n: int = 0
				for s: Array in slots:
					if n < 4 and s[3] >= 0 and LIMBS[s[0]][1] == "hand_" + _arm and crowd.state[s[3]] == crowd.CLING:
						var i: int = s[3]
						s[3] = -1
						n += 1
						var spot: Vector3 = _ground(p + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)) * float(n - 1) * 0.6)
						crowd.pos[i] = crowd.pose[i].origin
						crowd.leap(i, spot, (0.95 + 0.12 * float(n)) * w, 0.9)
						crowd.tag[i] = 1
						Fx.spawn_timed(get_parent(), to_global(spot), RED, 1.9, (0.95 + 0.12 * float(n)) * w)
			if _at > 1.7:
				_done(0.9)


func _done(wait: float) -> void:
	_attack = &""
	_wait = wait * Difficulty.rest()
	if Difficulty.hard and _nth % 3 == 1:
		_wait = 0.12 # and the other arm


func _sound(n: StringName, db: float, pitch: float) -> void:
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"play_sfx", n, db, pitch)
