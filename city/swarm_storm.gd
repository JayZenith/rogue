extends Node3D
## All of them as one thing, and it is never a body. It turns over the street with
## the router up in the middle, and it hits by changing what it is:
##   REACH   an arm of them rears up out of it and comes down on you, more than once
##   WAVE    it falls over into a roller and comes down the street: go to where it is low, and jump
##   RING    it is all round you and closing. There is one way through, or over the top
## Only a body that touches you hurts. After each of them it lies spread out and
## slow with the router bare, and then it goes off a long way before it comes again.
## From the ground there are always some of them under the router. Off the ground there are not.
## City coordinates, like the crowd's.

signal slammed(at: Vector3)
signal said(what: String, db: float, pitch: float)

const Difficulty = preload("res://player/difficulty.gd")
const Burst = preload("res://city/city_combat_fx.gd")
const RED := Color(1.0, 0.10, 0.05)
const MANY: int = 160
const GOLDEN: float = 2.399963
const TALL: float = 15.0
const TOP: float = 12.0 ## where the router rides

enum M { WHIRL, REACH, WAVE, RING, SPENT }

var crowd: Node3D
var player: Node3D
var up_time: float = 0.0
var active: bool = false
var slots: Array[int] = [] ## who is in each place, or -1
var core_at := Vector3.ZERO
var root := Vector3(0, 0, 6)
var stagger: float = 0.0
var mode: int = M.WHIRL
var bare: float = 0.0 ## 1: nobody is under the router
var hits: int = 0

var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _t: float = 0.0
var _turn: float = 0.0
var _go := Vector3.ZERO ## how fast the whole of it is travelling
var _wait: float = 2.0
var _away: float = 0.0 ## it keeps its distance for this long
var _side: float = 1.0
var _nth: int = 0
var _left: int = 0
var _mark := Vector3.ZERO
var _dir := Vector3.FORWARD
var _from := Vector3.ZERO
var _run: float = 20.0
var _low: float = 0.0 ## where along it the wave can be jumped
var _said: int = 0
var _hit: bool = false
var _brush: float = 0.0
var _air: float = 0.0 ## he is off the ground, or was a moment ago
var _was: float = 0.0
var _hurt: float = 0.0
var _core: MeshInstance3D
var _hot: StandardMaterial3D
var _light: OmniLight3D


func _ready() -> void:
	slots.resize(MANY)
	slots.fill(-1)
	_p.resize(MANY)
	_v.resize(MANY)
	var s := SphereMesh.new()
	s.radius = 0.85
	s.height = 1.7
	_hot = StandardMaterial3D.new()
	_hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hot.albedo_color = Color(5.0, 1.3, 0.8)
	s.material = _hot
	_core = MeshInstance3D.new()
	_core.mesh = s
	add_child(_core)
	_light = OmniLight3D.new()
	_light.light_color = RED
	_light.omni_range = 18.0
	add_child(_light)
	visible = false
	set_process(false)


func rise(at: Vector3, _face: float) -> void:
	root = Vector3(at.x, 0.0, at.z)
	core_at = root + Vector3.UP * TOP
	up_time = 0.0
	stagger = 0.0
	_hurt = 0.0
	bare = 0.0
	_go = Vector3.ZERO
	_wait = 1.6
	_away = 0.0
	_turn_to(M.WHIRL)
	active = true
	visible = true
	set_process(true)


## Lets go of everyone: dead, or `up` of them into the air, or spent.
func fall(kill: bool, up: int = 0) -> void:
	active = false
	visible = false
	set_process(false)
	var order: Array[int] = slots.duplicate()
	order.shuffle()
	slots.fill(-1)
	for i: int in order:
		if i < 0 or crowd.state[i] != crowd.CLING:
			continue
		var away: Vector3 = (crowd.pose[i].origin - (root + Vector3.UP * 5.0)).normalized()
		if kill:
			crowd.drop(i, Vector3(randf_range(-3, 3), randf_range(-1, 2), randf_range(-3, 3)))
		elif up > 0:
			up -= 1
			crowd.launch(i, away * 26.0 + Vector3.UP * 12.0)
		else:
			crowd.drop(i, away * 9.0)


## Give a free one a place, if there is one. It comes in from wherever it is.
func take(i: int) -> bool:
	var k: int = slots.find(-1)
	if k < 0:
		return false
	# Anywhere, once it is made: the holes you shoot in it do not fill in order.
	if up_time > 4.0:
		var open: Array[int] = []
		for j in MANY:
			if slots[j] < 0:
				open.append(j)
		k = open.pick_random()
	slots[k] = i
	_p[k] = crowd.pos[i]
	_v[k] = crowd.vel[i].limit_length(14.0)
	crowd.cling(i, Transform3D(Basis(Vector3.UP, crowd.yaw[i]), crowd.pos[i]))
	return true


func lose(i: int) -> void:
	var k: int = slots.find(i)
	if k >= 0:
		slots[k] = -1


func is_open() -> bool:
	return active and up_time > 3.0


func _turn_to(m: int) -> void:
	mode = m
	_t = 0.0
	_said = 0
	_hit = false


# ---------------------------------------------------------------- what it does next
func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	up_time += delta
	if stagger > _was:
		_hurt = 1.0
		Burst.spawn_sparks(get_parent(), to_global(core_at), Color(1.0, 0.55, 0.30), 26, 17.0)
	stagger = maxf(stagger - delta, 0.0)
	_was = stagger
	_hurt = move_toward(_hurt, 0.0, delta * 3.4)
	_brush -= delta
	var p: Vector3 = to_local(player.global_position) if is_instance_valid(player) else Vector3(0, 0, 30)
	_air = 0.9 if p.y > crowd.height(p) + 1.0 else maxf(_air - delta, 0.0)
	_t += delta
	_turn += delta * (1.5 if mode != M.SPENT else 0.45)
	var w: float = Difficulty.warn()
	match mode:
		M.WHIRL: _whirl(delta, p)
		M.REACH: _reach(p, w)
		M.WAVE: _wave(delta, p, w)
		M.RING: _ring(delta, p, w)
		M.SPENT:
			_go = _go.lerp(Vector3.ZERO, 1.0 - exp(-2.0 * delta))
			if _t > 2.8 * (1.3 if Difficulty.easy else 1.0):
				# And off, a long way, before it is anything again.
				_turn_to(M.WHIRL)
				_away = randf_range(3.2, 4.4) * Difficulty.rest()
				_wait = _away + 1.0
				_side = -_side
				_say(&"whoosh", -3.0, 0.5)
	if mode == M.WHIRL or mode == M.SPENT:
		root = _street(root + _go * delta, p)
	_move(delta)
	_touch(delta, p)
	_heart(delta)


func _whirl(delta: float, p: Vector3) -> void:
	var to: Vector3 = (p - root) * Vector3(1, 0, 1)
	var far: float = to.length()
	var way: Vector3 = to / maxf(far, 0.1)
	_away -= delta
	var keep: float = 25.0 if _away > 0.0 else 15.0
	var want: Vector3 = way * clampf((far - keep) * 1.2, -11.0, 8.0 if far < REACHES else 15.0) + way.cross(Vector3.UP) * _side * 4.5
	if up_time < 6.4:
		want = Vector3.ZERO
	_go = _go.lerp(want, 1.0 - exp(-1.8 * delta))
	if up_time < 6.4:
		return
	_wait -= delta
	if _wait > 0.0 or far > REACHES and _wait > -3.0 or player.get(&"_dead") == true:
		return
	_nth += 1
	match _nth % 4:
		1: _begin_reach(p)
		2: _begin_wave(p)
		3: _begin_ring(p)
		_: _begin_reach(p)


## Where it can be: over the street and the square.
func _street(at: Vector3, p: Vector3) -> Vector3:
	var to := Vector3(clampf(at.x, -13.0, 13.0), 0.0, clampf(at.z, -16.0, 38.0))
	if to.distance_to(at) > 0.01:
		_side = -_side if mode == M.WHIRL and absf(at.x) > 13.0 and signf(_go.x) == signf(at.x) and _go.length() < 3.0 else _side
	# Never on top of him unless that is what it is doing.
	var off: Vector3 = (to - p) * Vector3(1, 0, 1)
	if off.length() < 8.0:
		var out: Vector3 = p + (off.normalized() if off.length() > 0.2 else Vector3.BACK) * 8.0
		if absf(out.x) < 13.5 and out.z > -16.0 and out.z < 38.0:
			to = to.lerp(Vector3(out.x, 0, out.z), 0.12)
	return to


# ---- an arm of it
func _begin_reach(p: Vector3) -> void:
	_turn_to(M.REACH)
	_side = -_side # from the other side of it than the last time
	_left = int(Difficulty.pick(0, 1, 2))
	_mark = p
	_say(&"warden_inhale", 0.0, 1.0)


const REAR: float = 1.15
const REACHES: float = 24.0 ## from further off than this it comes nearer first
const STRIKE: float = 0.26

func _reach(p: Vector3, w: float) -> void:
	var rear: float = REAR * w
	if _t < rear * 0.78:
		var v: Vector3 = player.get(&"velocity")
		_mark = p * Vector3(1, 0, 1) + (v * Vector3(1, 0, 1)).limit_length(9.0) * 0.22
		_mark = root + (_mark - root).limit_length(44.0) # round a corner is no place to hide
		_mark.y = crowd.height(_mark)
	elif _said == 0:
		_said = 1
		_say(&"swarm_spear", 2.0, 0.8)
	if _t > rear + STRIKE and _said == 1:
		_said = 2
		slammed.emit(_mark)
	if _t > rear + STRIKE + (0.45 if _left > 0 else 0.9):
		if _left > 0:
			_left -= 1
			_turn_to(M.REACH)
			_side = -_side
			_t = REAR * w * 0.35 # it is most of the way up already
			_say(&"warden_inhale", -2.0, 1.25)
		else:
			_spend()


## A place `f` of the way out along the arm.
func _along(f: float) -> Vector3:
	var w: float = Difficulty.warn()
	var up: float = smoothstep(0.0, REAR * w * 0.6, _t)
	var down: float = clampf((_t - REAR * w) / STRIKE, 0.0, 1.0)
	down *= down
	var out: Vector3 = (_mark - root) * Vector3(1, 0, 1)
	var far: float = out.length()
	out = out / maxf(far, 0.1)
	var a: Vector3 = root + Vector3.UP * 7.0
	# Drawn back, out to one side of it where he can see all of it, and then over and down.
	var wide: Vector3 = out.cross(Vector3.UP) * _side
	var high: Vector3 = root + wide * 13.5 * up - out * 2.0 * up + Vector3.UP * lerpf(8.0, 20.0, up)
	var tip: Vector3 = high.lerp(_mark + Vector3.UP * 0.6, down) + Vector3.UP * 5.0 * down * (1.0 - down)
	var mid: Vector3 = (root + wide * 9.0 * up * (1.0 - down) + out * (far * 0.45 * down) + Vector3.UP * lerpf(8.5, 10.0, down))
	return a.lerp(mid, f).lerp(mid.lerp(tip, f), f)


# ---- it falls over
func _begin_wave(p: Vector3) -> void:
	_turn_to(M.WAVE)
	_from = root
	_dir = ((p - root) * Vector3(1, 0, 1)).normalized()
	_run = 20.0
	_low = 0.0
	_say(&"dread_groan", 3.0, 0.8)


const HEAP: float = 1.35 ## piling up
const ROLL: float = 13.5

func _wave(delta: float, p: Vector3, w: float) -> void:
	var heap: float = HEAP * w
	if _t < heap:
		if _t < heap * 0.75:
			_dir = ((p - _from) * Vector3(1, 0, 1)).normalized()
			_run = (p - _from).length() + 13.0
		elif _said == 0:
			_said = 1
			# Low to one side of where he is standing.
			_low = 3.4 * (1.0 if randf() < 0.5 else -1.0)
			_say(&"warden_roar", 0.0, 0.9)
		return
	if _said < 2:
		_said = 2
		_say(&"whoosh", 4.0, 0.55)
	var gone: float = (_t - heap) * ROLL
	root = _from + _dir * maxf(gone - 5.0, 0.0)
	if gone > _run:
		root = _street(root, root + Vector3.BACK * 50.0)
		slammed.emit(_from + _dir * _run)
		_spend()


## How high the roller stands `x` metres along it.
func _crest(x: float) -> float:
	return 1.1 + 3.4 * smoothstep(1.6, 4.6, absf(x - _low)) * smoothstep(10.5, 8.0, absf(x))


# ---- it is all round you
func _begin_ring(p: Vector3) -> void:
	_turn_to(M.RING)
	_mark = p * Vector3(1, 0, 1)
	_from = root
	_dir = ((root - p) * Vector3(1, 0, 1)).normalized()
	# Down the street rather than into a house.
	if absf(_mark.x + _dir.x * 14.0) > 16.0:
		_dir = Vector3(-signf(_mark.x) * 0.4, 0, 0.92 if _mark.z < 14.0 else -0.92).normalized()
	# The way through starts more or less where he is looking.
	var cam: Camera3D = get_viewport().get_camera_3d()
	var look: Vector3 = -cam.global_basis.z if cam != null else Vector3.FORWARD
	_low = atan2(look.z, look.x) + randf_range(0.35, 0.9) * (1.0 if randf() < 0.5 else -1.0)
	_say(&"dread_dark", 2.0, 1.1)


const CLOSE: float = 1.3 ## going round him
const SHUT: float = 2.6 ## and in
const DOOR: float = 0.62 ## half of the gap, in radians

func _ring(delta: float, p: Vector3, w: float) -> void:
	var round_: float = CLOSE * w
	if _t < round_ * 0.8:
		_mark = _mark.lerp(p * Vector3(1, 0, 1), 1.0 - exp(-6.0 * delta))
	elif _said == 0:
		_said = 1
		_say(&"warden_roar", -1.0, 1.15)
	_low += delta * 0.3 * _side # all of it, the way through as well
	root = _from.lerp(_mark, smoothstep(0.0, round_, _t))
	if _t > round_ + SHUT * w:
		slammed.emit(_mark)
		root = _street(_mark + _dir * 13.0, p) # and it comes away from him
		_spend()


func _spend() -> void:
	_go = Vector3.ZERO
	_turn_to(M.SPENT)
	_say(&"warden_growl1", -2.0, 0.8)


# ---------------------------------------------------------------- where each of them is
## Some of them stay under the router; more than a third of them can be an arm.
func _under(k: int) -> bool:
	return k % 8 == 0


func _in_arm(k: int) -> bool:
	return k % 5 in [0, 1, 3] and not _under(k)


func _place(k: int) -> Vector3:
	var f: float = (float(k) + 0.5) / float(MANY)
	var a: float = float(k) * GOLDEN
	var w: float = Difficulty.warn()
	if _under(k) and mode in [M.WHIRL, M.REACH]:
		# A dish between him and it, for as long as he is on the ground.
		var j: int = k / 8
		var r: float = 0.0 if j == 0 else 1.25 if j < 7 else 2.3
		var b: float = float(j) * TAU / (6.0 if j < 7 else 8.0) + _turn
		var eye: Vector3 = to_local(player.global_position) * Vector3(1, 0, 1) + Vector3.UP * 1.5
		var n: Vector3 = (eye - core_at).normalized()
		var x: Vector3 = n.cross(Vector3.UP).normalized()
		var y: Vector3 = x.cross(n)
		return core_at + n * 2.3 + (x * cos(b) + y * sin(b)) * r + Vector3.DOWN * (4.5 * bare + 0.95)
	match mode:
		M.REACH:
			if _in_arm(k):
				var g: float = pow(fposmod(f * 7.0, 1.0), 0.65)
				var thick: float = lerpf(1.3, 0.8, g) + 0.7 * smoothstep(0.80, 0.95, g)
				var at: Vector3 = _along(g)
				var on: Vector3 = (_along(minf(g + 0.05, 1.0)) - _along(g - 0.05)).normalized()
				var s: Vector3 = on.cross(Vector3.UP if absf(on.y) < 0.95 else Vector3.RIGHT).normalized()
				var b: float = a + _turn * 4.0
				return at + (s * cos(b) + s.cross(on) * sin(b)) * thick * (0.4 + 0.6 * fposmod(a, 1.0)) + Vector3.DOWN * 0.95
		M.WAVE:
			var heap: float = HEAP * w
			var x: float = (f * 2.0 - 1.0) * 10.0
			var up: float = smoothstep(0.0, heap * 0.7, _t)
			var gone: float = maxf(_t - heap, 0.0) * ROLL
			var tall: float = _crest(x) * (1.0 + 0.5 * up * (1.0 - smoothstep(0.0, 6.0, gone)))
			var r: float = tall * 0.5
			# Round and over: the front of it is always coming down.
			var b: float = float(k % 7) / 7.0 * TAU - _t * 4.2
			var side := Vector3(_dir.z, 0, -_dir.x)
			var c: Vector3 = _from + _dir * (gone - 2.0 * (1.0 - up)) + side * x * lerpf(0.5, 1.0, up)
			var at: Vector3 = c + _dir * cos(b) * r + Vector3.UP * (r + sin(b) * r - 0.25)
			at.y += crowd.height(at)
			return at
		M.RING:
			var in_: float = clampf((_t - CLOSE * w) / (SHUT * w), 0.0, 1.0)
			var r: float = lerpf(10.0, 1.3, in_ * in_ * (3.0 - 2.0 * in_))
			var b: float = _low + DOOR + fposmod(a, TAU) / TAU * (TAU - DOOR * 2.0)
			var at := _mark + Vector3(cos(b), 0, sin(b)) * r
			at.y = crowd.height(at) + (0.0 if k % 3 == 0 else 1.0 if k % 3 == 1 else 1.9) + 0.2 * sin(_t * 5.0 + a)
			return at
		M.SPENT:
			var r: float = 3.5 + 6.0 * sqrt(f)
			var b: float = a + _turn
			var at := root + Vector3(cos(b), 0, sin(b)) * r
			at.x = clampf(at.x, -19.0, 19.0)
			at.y = crowd.height(at) + 0.2 + 0.5 * absf(sin(_t * 1.4 + a))
			return at
	# The storm: narrow at the foot, open at the top, and it leans the way it goes.
	var h: float = pow(f, 0.8) * TALL
	var wide: float = 2.0 + 5.2 * pow(h / TALL, 1.6) + 0.5 * sin(_turn * 1.7 + h * 0.6)
	var b: float = a + _turn * lerpf(3.0, 1.4, h / TALL)
	var lean: Vector3 = _go * 0.16 * (h / TALL) - _go * 0.05
	var sway := Vector3(sin(_turn * 0.9 + h * 0.35), 0, cos(_turn * 0.7 + h * 0.3)) * h * 0.09
	return root + lean + sway + Vector3(cos(b) * wide, h + 0.3, sin(b) * wide)


## `at`, moved over until it is `room` from the line between him and it.
static func aside(at: Vector3, eye: Vector3, core: Vector3, room: float) -> Vector3:
	var on: Vector3 = Geometry3D.get_closest_point_to_segment(at, eye, core)
	var off: Vector3 = at + Vector3.UP * 0.95 - on
	if off.length() >= room:
		return at
	return on + (off.normalized() if off.length() > 0.05 else Vector3.RIGHT) * room - Vector3.UP * 0.95


func _move(delta: float) -> void:
	var fast: float = 34.0
	var tight: float = 7.0
	match mode:
		M.REACH:
			fast = 60.0
			tight = 13.0
		M.WAVE, M.RING: tight = 9.0
		M.SPENT:
			fast = 13.0
			tight = 3.0
	var eye: Vector3 = to_local(player.global_position) + Vector3.UP * 1.5
	for k in MANY:
		var i: int = slots[k]
		if i < 0:
			continue
		if crowd.state[i] != crowd.CLING:
			slots[k] = -1
			continue
		var to: Vector3 = _place(k)
		if bare > 0.0 and mode == M.WHIRL:
			to = aside(to, eye, core_at, 3.0 * bare)
		var want: Vector3 = ((to - _p[k]) * tight).limit_length(fast)
		_v[k] = _v[k].lerp(want, 1.0 - exp(-tight * 1.6 * delta))
		_p[k] += _v[k] * delta
		_p[k].y = maxf(_p[k].y, 0.05)
		# Head first, the way it is going; upright when it is hardly going anywhere.
		var y: Vector3 = (_v[k] + Vector3.UP * (7.0 if mode == M.SPENT else 2.5)).normalized()
		var z: Vector3 = (root - _p[k]) * Vector3(1, 0, 1) + Vector3(0.01, 0, 0)
		z = z - y * z.dot(y)
		z = z.normalized() if z.length_squared() > 0.001 else y.cross(Vector3.RIGHT).normalized()
		var was: Basis = crowd.pose[i].basis.orthonormalized()
		var now: Basis = was.slerp(Basis(y.cross(z), y, z).orthonormalized(), 1.0 - exp(-11.0 * delta))
		crowd.cling(i, Transform3D(now.scaled(Vector3.ONE * 1.2), _p[k]))
		crowd.vel[i] = _v[k]
		crowd.glow[i] = 0.55 if mode == M.SPENT else 1.35 + 1.3 * pow(maxf(sin(_turn * 3.0 - _p[k].y * 0.55), 0.0), 5.0) + (0.9 if _striking(k) else 0.0) - 0.35 * _t_dim(k)


## The dish under the router is dark: that is how you know it for what it is.
func _t_dim(k: int) -> float:
	return 1.0 if _under(k) else 0.0


## The ones that are about to be what hits you.
func _striking(k: int) -> bool:
	return mode == M.WAVE or mode == M.RING or mode == M.REACH and _in_arm(k)


# ---------------------------------------------------------------- hurting him
func _touch(delta: float, p: Vector3) -> void:
	if up_time < 6.4 or not is_instance_valid(player):
		return
	var live: bool = false
	var w: float = Difficulty.warn()
	match mode:
		M.REACH: live = _t > REAR * w and _t < REAR * w + STRIKE + 0.14
		M.WAVE: live = _t > HEAP * w
		M.RING: live = _t > CLOSE * w
		M.WHIRL: live = _brush <= 0.0 and _t > 2.0 # it goes round him when it gathers itself up
	if not live or _hit:
		return
	for k in MANY:
		var i: int = slots[k]
		if i < 0 or crowd.state[i] != crowd.CLING or mode != M.WHIRL and not _striking(k):
			continue
		# Where it is, and where it was a moment ago: they are quick.
		if not crowd.touches(i, p, delta):
			continue
		hits += 1
		var out: Vector3 = ((p - root) * Vector3(1, 0, 1)).normalized()
		match mode:
			M.WHIRL:
				_brush = 1.1
				player.call(&"_apply_damage", 14.0, 0.6, 0.8, out.rotated(Vector3.UP, 0.7) * 13.0, 3.0)
			M.WAVE:
				_hit = true
				player.call(&"_apply_damage", 30.0, 0.8, 1.2, _dir * 16.0, 5.0)
			M.RING:
				_hit = true
				player.call(&"_apply_damage", 26.0, 0.8, 1.0, _v[k].normalized() * 11.0, 4.0)
			M.REACH:
				_hit = true
				player.call(&"_apply_damage", 28.0, 0.8, 1.2, out * 15.0, 5.5)
		_say(&"hit", -2.0, 0.8)
		return


# ---------------------------------------------------------------- the router
func _heart(delta: float) -> void:
	var at: Vector3 = root + Vector3.UP * TOP + Vector3(sin(_turn * 0.9 + 4.0), 0.35 * sin(_turn * 2.0), cos(_turn * 0.7 + 3.4)) * 1.0
	match mode:
		M.WAVE: at = root - _dir * 1.5 + Vector3.UP * 8.5
		M.RING: at = _mark + _dir * 14.0 + Vector3.UP * 7.5 # outside of it, where he can look at both
		M.SPENT: at = root + Vector3.UP * (7.2 + 0.3 * sin(_t * 2.2))
	core_at = core_at.lerp(at, 1.0 - exp(-5.0 * delta))
	bare = move_toward(bare, 1.0 if _air > 0.0 or mode not in [M.WHIRL, M.REACH] else 0.0, delta * 5.0)
	_hot.albedo_color = Color(3.0, 0.55, 0.3).lerp(Color(5.0, 1.3, 0.8), bare).lerp(Color(1.6, 0.35, 0.15), _hurt)
	_core.position = core_at
	_core.scale = Vector3.ONE * (1.0 + 0.1 * sin(up_time * 9.0)) * (1.0 - 0.45 * _hurt) * smoothstep(0.5, 2.5, up_time)
	_light.position = core_at
	_light.light_energy = lerpf(4.0, 9.0, bare) * (0.85 + 0.15 * sin(up_time * 9.0))


func _say(n: StringName, db: float, pitch: float) -> void:
	said.emit(String(n), db, pitch)
