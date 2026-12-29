extends Node3D
## One person in the city. Ambient: no physics body, nothing to lock on to.
## Their legs go at the speed the ground does, they turn by stepping round, they
## look at whoever is talking, and when it all goes wrong they do what people do:
## freeze, look, run and look back.

const STATE_WALK: int = 0
const STATE_FLEE: int = 1
const STATE_GONE: int = 2
const STATE_STARE: int = 5
const Face = preload("res://city/face.gd")
const WayDown = preload("res://city/way_down.gd")
const Bend = preload("res://origin/gen_body.gd").Bend

# Microsoft Rocketbox avatars (MIT, see city/real/CREDITS.md): one skinned mesh
# per person. moves/f.res and m.res are motion capture from the same library, with
# the ground they cover taken out of the hips and kept beside the clip:
# "speed" for a gait, "root" (x, z, yaw at 30 a second) for a step or a turn.
const PEOPLE: String = "res://city/real/people/"
const AVATARS: Array[Array] = [
	["Male_Adult_08", "m014"], ["Female_Adult_01", "f001"], ["Male_Adult_04", "m006"],
	["Female_Adult_08", "f008"], ["Male_Adult_12", "m007"], ["Female_Adult_14", "f017"],
	# Everyone from here on is somebody else. Him, her, him, her, so that odd is still a woman.
	["Male_Adult_01", "m002"], ["Female_Adult_02", "f002"],
	["Male_Adult_02", "m003"], ["Female_Adult_03", "f003"],
	["Male_Adult_03", "m004"], ["Female_Adult_04", "f004"],
	["Male_Adult_05", "m009"], ["Female_Adult_05", "f005"],
	["Male_Adult_06", "m011"], ["Female_Adult_07", "f007"],
	["Male_Adult_07", "m013"], ["Female_Adult_09", "f009"],
	["Male_Adult_09", "m017"], ["Female_Adult_11", "f011"],
	["Male_Adult_10", "m024"], ["Female_Adult_13", "f019"],
	["Male_Adult_11", "m001"], ["Female_Adult_15", "f018"],
	["Male_Adult_13", "m010"], ["Female_Adult_17", "f006"],
	]
const STANDS: Dictionary = {&"calm": [&"idle", &"idle3", &"wait", &"idle2"], &"tense": [&"nervous", &"tense", &"nervous2", &"tense"]}
const TALKS: Dictionary = {&"calm": [&"talk", &"talk2", &"excited"], &"tense": [&"worried", &"low", &"worried"], &"hot": [&"angry", &"excited", &"angry"]}
const HEARS: Dictionary = {&"calm": [&"listen", &"listen2"], &"tense": [&"tense", &"nervous"]}
const EYES: float = 1.55
const RESTS: Array[StringName] = [&"idle", &"idle2", &"idle3", &"listen", &"listen2", &"tense"]



## Whatever the clip does with it, a head is held up, and looks where they look.
class Neck extends Bend:
	var up: float = 0.0 ## 1: hardly leans over at all
	var on: float = 0.0 ## 1: the clip does not decide where it points either

	func _process_modification_with_delta(delta: float) -> void:
		if up > 0.001:
			var s: Skeleton3D = get_skeleton()
			var i: int = s.find_bone(&"Bip01 Head")
			var x: Transform3D = s.get_bone_global_pose(i)
			var rest: Basis = s.get_bone_global_rest(i).basis.orthonormalized()
			var e: Vector3 = (x.basis.orthonormalized() * rest.inverse()).get_euler()
			var lean: float = signf(e.z) * (minf(absf(e.z), 0.06) + maxf(absf(e.z) - 0.06, 0.0) * 0.2)
			e = Vector3(e.x * (1.0 - 0.7 * on * up), e.y * (1.0 - 0.8 * on * up), lerpf(e.z, lean, up))
			s.set_bone_global_pose(i, Transform3D((Basis.from_euler(e) * rest).scaled_local(x.basis.get_scale()), x.origin))
		super(delta)


static var _libs: Dictionary = {}
static var _mats: Dictionary = {}
static var round_him: Node3D ## the robot in the road

var human_index: int = 0
var route: PackedVector2Array = PackedVector2Array()
var route_index: int = 0
var walk_speed: float = 1.3
var state: int = STATE_WALK
var fleeing: bool = false
var escaped: bool = false
var world_origin: Vector3 = Vector3.ZERO
var mates: Array = [] ## the first of them keeps the conversation going
var round_trip: bool = false ## off the end of the street and in again at the other
var stop_at_end: bool = false ## walk the route once and stand there
var face_at := Vector2.INF ## stood still, this is where they face
var gaze: Variant = null ## a person, or a place in the world: what their eyes are on
var mood: StringName = &"calm"
var nerves: float = 0.0 ## shaking, and nothing they can do about it
var fixed: bool = false ## cannot look away
var level: bool = false ## the chin stays down and the eyes do the looking up. Tipped back, all you see of a face is jaw
var fine: bool = false ## better skin and cloth, and arms that hang like arms. Before build().

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _yaw: float = 0.0
var _pace: float = 0.0 ## how fast they are really going
var _her: int = 0
var _rig: Node3D = null
var _anim: AnimationPlayer = null
var _bend: Bend
var _neck: Neck ## the same one, if they have the kind that stays level
var upright: bool = false ## their head stays level, and on what they look at
var _face: Face
var _held: Dictionary = {} ## bone -> turn, over and above the clip
var _hold_tw: Tween
var _tip: float = 0.0 ## chin
var _ease: float = 0.0 ## how loose the arms are
var _head := Vector2.ZERO ## yaw, pitch of the look
var _glance := Vector2.ZERO
var steady: bool = false ## in close: the eyes wander, the head does not
var _glance_t: float = 0.0
var _base: StringName = &"idle" ## what they do when nothing else is asked of them
var _still: bool = false
var _once: float = -1.0
var _turn: Animation ## stepping round
var _turn_t: float = 0.0
var _turn_from: float = 0.0
var _turn_by: float = 0.0
var _turn_rate: float = 1.0
var _floor: float = 0.0
var _turn_n: int = 0

var _flee_points: PackedVector2Array = PackedVector2Array()
var _flee_index: int = 0
var _flee_speed: float = 5.0
var _under: float = 0.0 ## how far down the stairs
var _escaped_t: float = -1.0
var _freeze: float = 0.0 ## before the legs get the message
var _back: float = 3.0 ## until they look over their shoulder
var _limp: bool = false
var _push := Vector3.ZERO


## `p_route` is in city-local XZ metres; this node sits under CityWorld.
func build(p_index: int, p_route: PackedVector2Array, p_speed: float, p_start_route_index: int, _p_lateral_offset: float = 0.0) -> void:
	human_index = p_index
	route = p_route
	route_index = p_start_route_index % maxi(route.size(), 1)
	walk_speed = maxf(p_speed, 0.4)
	_rng.seed = 5011 + p_index * 7919
	_build_body()
	if route.size() > 0:
		var start: Vector2 = route[route_index]
		position.x = start.x
		position.z = start.y
		var d: Vector2 = route[(route_index + 1) % route.size()] - start
		_yaw = atan2(d.x, d.y) if d.length_squared() > 0.0001 else 0.0
		rotation.y = _yaw
	position.y = 0.02
	set_process(true)


func _build_body() -> void:
	var who: Array = AVATARS[human_index % AVATARS.size()]
	var female: bool = String(who[0]).begins_with("Female")
	_her = 1 if female else 0
	_rig = (load(PEOPLE + "%s/%s.fbx" % [who[0], who[0]]) as PackedScene).instantiate() as Node3D
	_rig.scale = Vector3.ONE * _rng.randf_range(0.96, 1.04)
	add_child(_rig)
	# Repeat avatars get darker or lighter clothes so no two look identical.
	var shade: float = [1.0, 0.62, 0.82][(human_index / AVATARS.size()) % 3]
	for n in _rig.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _material(who, mi.mesh.surface_get_material(i).resource_name.get_slice("_", 1), shade, fine))
	_anim = _rig.get_node(^"AnimationPlayer") as AnimationPlayer
	if not _libs.has(female):
		_libs[female] = load(PEOPLE + "moves/%s.res" % ("f" if female else "m"))
	_anim.add_animation_library(&"move", _libs[female])
	var skel := _rig.get_node(^"Skeleton3D") as Skeleton3D
	_neck = Neck.new()
	_bend = _neck
	skel.add_child(_bend)
	_face = Face.new()
	skel.add_child(_face)
	_pace = walk_speed
	_stride(walk_speed)
	_anim.seek(_rng.randf() * _anim.current_animation_length, true)


# ---------------------------------------------------------------- the body
## Into this clip. `at`: how far in to start, 0 to 1; long ones start anywhere.
func _put(which: StringName, blend: float = 0.35, rate: float = 1.0, at: float = -1.0) -> void:
	var full := StringName("move/" + which)
	_anim.speed_scale = rate
	if _anim.current_animation == full:
		return
	_anim.play(full, blend)
	var secs: float = _anim.current_animation_length
	if at < 0.0:
		at = _rng.randf_range(0.02, 0.6) if secs > 9.0 else 0.0
	_anim.seek(at * secs)


func _play(which: StringName, rate: float) -> void:
	_put(StringName(String(which).trim_prefix("move/")), 0.32, rate)


## Do this from now on.
func clip(which: StringName, blend: float = 0.5) -> void:
	_base = which
	_once = -1.0
	if settled():
		_still = true
	_put(which, blend)


## Do this one thing, and then go back to what you were doing.
func once(which: StringName, blend: float = 0.3, rate: float = 1.0) -> void:
	if not _still or _turn != null or _once > 0.0:
		return
	_put(which, blend, rate, 0.0)
	_once = _anim.current_animation_length / rate - 0.35


## Bones (without the "Bip01 ") turned about the body's own axes, over and above
## whatever the clip is doing. Empty lets go.
func hold(turn: Dictionary, secs: float = 0.4) -> void:
	var from: Dictionary = _held.duplicate()
	var to: Dictionary = {}
	for b: String in turn:
		to[StringName("Bip01 " + b)] = turn[b]
	if _hold_tw != null:
		_hold_tw.kill()
	_hold_tw = create_tween()
	_hold_tw.tween_method(func(k: float) -> void:
		var now: Dictionary = {}
		for b: StringName in from.keys() + to.keys():
			now[b] = (from.get(b, Vector3.ZERO) as Vector3).lerp(to.get(b, Vector3.ZERO), k)
		_held = now
		_pose(), 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE)


const ARM: Array = [[&"Bip01 R UpperArm", &"Bip01 R Forearm"], [&"Bip01 R Forearm", &"Bip01 R Hand"]]
var _at: Callable ## where, in the world, for as long as they are pointing
var _arm: float = 0.0

## Point at a thing, wherever it goes. They turn to it first. Callable() lets the arm down.
func point(at: Callable) -> void:
	_at = at
	_bend.aim = ARM
	if at.is_valid():
		hold({"R Hand": Vector3.ZERO}, 0.25)
	else:
		hold({}, 0.5)
		gaze = null


func _pointing(delta: float) -> void:
	var on: float = 0.0
	if _at.is_valid():
		var w: Vector3 = _at.call()
		_bend.aim_at = _bend.aim_at.lerp(w, 1.0 - exp(-9.0 * delta)) if _arm > 0.02 else w
		gaze = w
		var d: Vector3 = (get_parent() as Node3D).to_local(w) - position
		face_at = Vector2(position.x + d.x, position.z + d.z)
		# Not across themselves, and not behind their own back.
		on = 1.0 if absf(wrapf(atan2(d.x, d.z) - _yaw, -PI, PI)) < 1.25 else 0.0
	_arm = move_toward(_arm, on, delta * 3.6)
	_bend.aim_k = smoothstep(0.0, 1.0, _arm)


## Chin up (positive) or down, radians.
func look_up(k: float, secs: float = 0.5) -> void:
	create_tween().tween_method(func(f: float) -> void:
		_tip = f
		_pose(), _tip, k, secs).set_trans(Tween.TRANS_SINE)


func _pose() -> void:
	var now: Dictionary = _held.duplicate()
	var p: float = _head.y + _tip
	var round_: float = _head.x * (0.5 if upright else 1.0) # half way round, or the two together put the head on one side
	var v := Vector3(0, _head.x, 0) + Vector3(cos(round_), 0, -sin(round_)) * -p
	for b: Array in [[&"Bip01 Spine1", 0.16], [&"Bip01 Neck", 0.34], [&"Bip01 Head", 0.50]]:
		now[b[0]] = (now.get(b[0], Vector3.ZERO) as Vector3) + v * float(b[1])
	if _ease > 0.01:
		# Nobody at rest has two straight arms, and never the same two.
		var l: float = _ease * (0.6 + 0.8 * fposmod(float(human_index) * 0.618, 1.0))
		var q: float = _ease * (0.6 + 0.8 * fposmod(float(human_index) * 0.382 + 0.5, 1.0))
		for b: Array in [[&"Bip01 L Forearm", -0.24 * l], [&"Bip01 R Forearm", -0.24 * q], [&"Bip01 L UpperArm", 0.07 * l], [&"Bip01 R UpperArm", 0.07 * q]]:
			now[b[0]] = (now.get(b[0], Vector3.ZERO) as Vector3) + Vector3(b[1], 0, 0)
	if nerves > 0.0:
		var s: float = Time.get_ticks_msec() * 0.001
		var q: float = sin(s * 53.0) * (0.65 + 0.35 * sin(s * 3.1)) * nerves
		var r: float = sin(s * 47.0 + 1.0) * (0.65 + 0.35 * sin(s * 2.3)) * nerves
		for b: Array in [[&"Bip01 Head", Vector3(0.006 * q, 0.005 * r, 0.004 * q)], [&"Bip01 Spine1", Vector3(0.004 * r, 0, 0.003 * q)], [&"Bip01 L Forearm", Vector3(0.020 * q, 0, 0.012 * r)], [&"Bip01 R Forearm", Vector3(0.022 * r, 0, 0.012 * q)]]:
			now[b[0]] = (now.get(b[0], Vector3.ZERO) as Vector3) + (b[1] as Vector3)
	_bend.turn = now


## Eyes first, then the head, then as much of the shoulders as it takes.
func _look(delta: float) -> void:
	if _arm > 0.0 or _at.is_valid():
		_pointing(delta)
	var want := Vector2.ZERO
	var at := Vector3.INF
	if gaze is Vector3:
		at = (get_parent() as Node3D).to_local(gaze)
	elif is_instance_valid(gaze) and gaze is Node3D:
		at = (get_parent() as Node3D).to_local((gaze as Node3D).global_position) + Vector3(0, EYES, 0)
	elif _still and face_at != Vector2.INF:
		at = Vector3(face_at.x, position.y + EYES, face_at.y)
	if at != Vector3.INF:
		var d: Vector3 = at - position - Vector3(0, 1.05 if _still and _low() else EYES, 0)
		var y: float = wrapf(atan2(d.x, d.z) - _yaw, -PI, PI)
		if absf(y) < 2.4 and d.length() > 0.15:
			want = Vector2(clampf(y, -1.1, 1.1), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.65))
	_glance_t -= delta
	if _glance_t < 0.0:
		# Nobody stares.
		var off: bool = _glance == Vector2.ZERO and _rng.randf() < 0.45
		_glance = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.3)) * (0.55 if mood == &"tense" else 0.32) if off else Vector2.ZERO
		_glance_t = _rng.randf_range(0.5, 1.1) if off else _rng.randf_range(1.6, 4.5)
	if state == STATE_FLEE:
		_back -= delta
		if _back < 0.0 and _pace > 3.0:
			want = Vector2(1.25 if human_index % 2 else -1.25, 0.1)
			if _back < -0.65:
				_back = _rng.randf_range(2.0, 5.0)
	elif not fixed and not steady:
		want += _glance
	if fine:
		_ease = move_toward(_ease, 1.0 if _still and _held.is_empty() and not _low() and _base in RESTS else 0.0, delta * 2.0)
	# The head goes with the words.
	want.y -= (0.04 if level else 0.15) * _face.shape.x
	_face.eyes = _face.eyes.lerp((want + (_glance * 0.6 if steady and not fixed else Vector2.ZERO) - _head).clamp(Vector2(-0.42, -0.25), Vector2(0.42, 0.25)), 1.0 - exp(-22.0 * delta))
	if level: # up into his head is how people look when they are falling asleep
		_face.eyes.y = minf(_face.eyes.y, 0.045)
	if upright and _neck != null:
		_neck.up = move_toward(_neck.up, 0.0 if _low() else 1.0, delta * 2.5)
		_neck.on = move_toward(_neck.on, 1.0 if at != Vector3.INF else 0.0, delta * 2.0)
	var to: Vector2 = want * 0.88
	if level:
		to.y = clampf(to.y - 0.09, -0.30, -0.05)
	_head = _head.lerp(to, 1.0 - exp(-(8.0 if state == STATE_FLEE else 4.6) * delta))
	_pose()


## Step round to face this way.
func _swing(to_yaw: float, rate: float = 1.0) -> void:
	_turn_by = wrapf(to_yaw - _yaw, -PI, PI)
	var a: float = rad_to_deg(absf(_turn_by))
	var which := StringName("turn_%s%d" % ["l" if _turn_by > 0.0 else "r", 60 if a < 75.0 else 90 if a < 105.0 else 120 if a < 150.0 else 180])
	_turn_from = _yaw
	_turn_t = 0.0
	_once = -1.0
	_pace = 0.0
	_put(which, 0.18, rate, 0.0)
	_turn = _anim.get_animation(StringName("move/" + which))
	_turn_rate = rate * _turn.length / clampf(_turn.length, 1.0, 1.7)
	_anim.speed_scale = _turn_rate


func _swinging(delta: float) -> bool:
	if _turn == null:
		return false
	var r: PackedVector3Array = _turn.get_meta(&"root")
	var was: Vector3 = r[mini(int(_turn_t * 30.0), r.size() - 1)]
	_turn_t += delta * _turn_rate
	var now: Vector3 = r[mini(int(_turn_t * 30.0), r.size() - 1)]
	_yaw = _turn_from + _turn_by * now.z / r[-1].z
	rotation.y = _yaw
	var by: Vector3 = Vector3(now.x - was.x, 0, now.y - was.y).rotated(Vector3.UP, _turn_from)
	position += by
	if _still and not route.is_empty() and stop_at_end:
		route[-1] += Vector2(by.x, by.z)
	if _turn_t > _turn.length - 0.12:
		_turn = null
		if _still:
			_put(_base, 0.3)
	return true


## Standing here: facing the right way, and not like a post.
func _stay(delta: float) -> void:
	if _swinging(delta):
		return
	if _once > 0.0:
		_once -= delta
		if _once <= 0.0:
			_put(_base, 0.4)
		return
	if face_at != Vector2.INF and not _low():
		var d := face_at - Vector2(position.x, position.z)
		var a: float = atan2(d.x, d.y)
		if d.length() > 0.2 and absf(wrapf(a - _yaw, -PI, PI)) > 0.72:
			_swing(a, 1.45 if mood == &"tense" else 1.0)


## Where a bone of theirs is, in the world.
func bone(b: String) -> Transform3D:
	var s := _rig.get_node(^"Skeleton3D") as Skeleton3D
	return s.global_transform * s.get_bone_global_pose(s.find_bone("Bip01 " + b))


## Whose lines come out of this face.
func face(part: StringName) -> void:
	_face.part = part


func feel(m: StringName, look: StringName = &"") -> void:
	mood = m
	_face.mood = look


## Saying something, with their hands. `how` if it matters.
func speak(on: bool, how: StringName = &"") -> void:
	if not _still:
		return
	if on:
		var from: Array = TALKS[how] if TALKS.has(how) else TALKS[mood]
		_base = how if how != &"" and not TALKS.has(how) else from[_rng.randi() % from.size()]
	else:
		_base = HEARS[mood][human_index % 2]
	_face.chatter = on and _face.part == &""
	_once = -1.0
	if _turn == null:
		_put(_base, 0.4)


func _low() -> bool:
	return String(_base).begins_with("sit") or String(_base).begins_with("crouch")


func settled() -> bool:
	return route.is_empty() or Vector2(position.x, position.z).distance_to(route[-1]) < 0.3


## Stop where you are. What is that?
func stare(at: Vector2, up: float, how: StringName = &"tense") -> void:
	if state != STATE_WALK:
		return
	state = STATE_STARE
	mates = []
	_face.chatter = false
	_still = true
	_pace = 0.0
	feel(&"tense", &"fear")
	face_at = at
	gaze = (get_parent() as Node3D).to_global(Vector3(at.x, 1.5 + tan(up) * maxf(Vector2(position.x, position.z).distance_to(at), 1.0), at.y))
	clip(how, 0.35)
	if how == &"film":
		carry()


## A phone, in the hand that is up.
func carry(left: bool = false) -> void:
	var hand := BoneAttachment3D.new()
	hand.name = &"Carried"
	hand.bone_name = "Bip01 %s Hand" % ("L" if left else "R")
	_rig.get_node(^"Skeleton3D").add_child(hand)
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.150, 0.074, 0.008)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.02, 0.025)
	m.roughness = 0.55 # any smoother and it is a mirror, and then a white square on his face
	m.metallic_specular = 0.25
	b.material = m
	mi.mesh = b
	mi.position = Vector3(0.105, 0.0, 0.035)
	hand.add_child(mi)


func empty_hands() -> void:
	for n in _rig.get_node(^"Skeleton3D").get_children():
		if n is BoneAttachment3D and String(n.name).begins_with("Carried"):
			n.queue_free()


## Walk there and stand, looking at `at`.
func go(pts: PackedVector2Array, speed: float, at: Vector2) -> void:
	state = STATE_WALK
	route = pts
	route_index = 0
	walk_speed = speed
	stop_at_end = true
	face_at = at


## Already running, and this far along.
func rush_from(at: Vector2) -> void:
	position.x = at.x
	position.z = at.y
	var gate: float = clampf(at.x * 0.55, -2.1, 2.1)
	_flee_points = PackedVector2Array([Vector2(at.x, 33.0), Vector2(gate, 42.0), Vector2(gate * 0.6, 50.4)])
	while _flee_points.size() > 1 and _flee_points[0].y < at.y + 1.0:
		_flee_points.remove_at(0)
	_flee_index = 0
	_freeze = 0.0
	_turn = null
	_still = false
	hold({}, 0.01)
	_pace = _flee_speed
	_stride(_pace)
	_anim.seek(_rng.randf() * _anim.current_animation_length)
	_yaw = 0.0
	rotation.y = 0.0


## Nobody walks faster than a walk: past that they run.
func _stride(speed: float) -> void:
	_still = false
	_once = -1.0
	var which: StringName = [&"walk", &"walk2", &"brisk"][human_index % 3]
	if speed < 1.05:
		which = &"stroll"
	elif speed > 3.6:
		which = &"hurt" if _limp else &"run"
	elif speed > 2.2:
		which = &"hurt" if _limp else &"jog"
	var n := StringName("move/" + which)
	if _anim.current_animation == n:
		return
	# From one gait into the other on the same foot; nobody starts in step with anybody.
	var at: float = _rng.randf()
	var now: Animation = _anim.get_animation(_anim.current_animation) if _anim.current_animation != "" else null
	if now != null and now.has_meta(&"speed"):
		at = _anim.current_animation_position / now.length
	_put(which, 0.30, 1.0, at)


## The legs go at the speed the ground does.
func _in_step(to: float, delta: float) -> void:
	_pace = move_toward(_pace, to, (6.5 if to > 2.0 or _pace > 2.0 else 2.6) * delta)
	var a: Animation = _anim.get_animation(_anim.current_animation)
	if a != null and a.has_meta(&"speed"):
		_anim.speed_scale = clampf(_pace / (float(a.get_meta(&"speed")) * _rig.scale.x), 0.55, 1.4)


## Where to lean so as not to walk into anybody. Steering, never a shove.
func _make_room(dir: Vector2) -> Vector2:
	var push := Vector2.ZERO
	var side := Vector2(-dir.y, dir.x)
	var far_off: float = 1.1 + 0.28 * _pace
	for h: Node in get_parent().get_children():
		if h == self or not (h is Node3D) or h.get_script() != get_script() or h.get(&"state") == STATE_GONE:
			continue
		push += _round_it(Vector2((h as Node3D).position.x, (h as Node3D).position.z), 0.85, dir, side, far_off)
	if is_instance_valid(round_him) and round_him.is_inside_tree():
		var at: Vector3 = (get_parent() as Node3D).to_local(round_him.global_position)
		push += _round_it(Vector2(at.x, at.z), 1.1, dir, side, far_off + 1.0)
	return push.limit_length(0.9)


func _round_it(at: Vector2, wide: float, dir: Vector2, side: Vector2, far_off: float) -> Vector2:
	var d: Vector2 = at - Vector2(position.x, position.z)
	var ahead: float = d.dot(dir)
	var s: float = d.dot(side)
	if ahead < -0.15 or ahead > far_off or absf(s) > wide:
		return Vector2.ZERO
	return side * -(signf(s) if absf(s) > 0.03 else (1.0 if human_index % 2 else -1.0)) * (1.0 - absf(s) / wide) * (1.0 - 0.6 * ahead / far_off) * 1.5


## Stood with these people, talking. One of them has the floor at a time.
func chat(with: Array, at: Vector2) -> void:
	mates = with
	face_at = at
	stop_at_end = true
	_still = true
	_pace = 0.0
	position.x = route[-1].x
	position.z = route[-1].y
	_yaw = atan2(at.x - position.x, at.y - position.z)
	rotation.y = _yaw
	_base = HEARS[&"calm"][human_index % 2]
	_put(_base, 0.0, 1.0, _rng.randf() * 0.8)
	_floor = _rng.randf_range(0.2, 1.2)


func _pass_it_on(delta: float) -> void:
	_floor -= delta
	if _floor > 0.0:
		return
	_floor = _rng.randf_range(3.5, 7.5)
	_turn_n += 1
	say_to(mates, _turn_n % mates.size(), _turn_n % 3 == 0)


## `who` of them is talking now, and the rest are listening to that one.
static func say_to(them: Array, who: int, nods: bool = false) -> void:
	for k in them.size():
		if not is_instance_valid(them[k]) or them[k].state != STATE_WALK:
			continue
		them[k].speak(k == who)
		them[k].gaze = them[(who + 1) % them.size()] if k == who else them[who]
		if k != who and nods:
			them[k].once([&"nod", &"nod2", &"laugh"][k % 3] if them[k].mood == &"calm" else &"nod")


static var _grain: Texture2D

## Pores, or threads: the same fine bumps at two sizes.
static func _bumps() -> Texture2D:
	if _grain == null:
		var no := FastNoiseLite.new()
		no.noise_type = FastNoiseLite.TYPE_CELLULAR
		no.frequency = 0.11
		no.seed = 3
		var im: Image = no.get_seamless_image(256, 256)
		im.convert(Image.FORMAT_RGBA8)
		im.bump_map_to_normal_map(3.0)
		im.generate_mipmaps(true)
		_grain = ImageTexture.create_from_image(im)
	return _grain


static func _material(who: Array, part: String, shade: float, better: bool = false) -> Material:
	var key: String = "%s|%s|%.2f|%s" % [who[1], part, shade, better]
	if _mats.has(key):
		return _mats[key]
	if better and part != "opacity":
		var f := ShaderMaterial.new()
		f.shader = load("res://city/real/person.gdshader")
		f.set_shader_parameter(&"tex", load(PEOPLE + "%s/%s_%s_color.jpg" % [who[0], who[1], part]))
		f.set_shader_parameter(&"grain", _bumps())
		f.set_shader_parameter(&"mottle", preload("res://city/city_real.gd").macro_noise())
		f.set_shader_parameter(&"cloth", 0.0 if part == "head" else 1.0)
		f.set_shader_parameter(&"shade", shade)
		_mats[key] = f
		return f
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(PEOPLE + "%s/%s_%s_color.%s" % [who[0], who[1], part, "png" if part == "opacity" else "jpg"])
	m.roughness = 0.58 if part == "head" else 0.85
	m.metallic_specular = 0.35
	if part == "body":
		m.albedo_color = Color(shade, shade, shade)
	elif part == "opacity":
		# Hair and lash cards.
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.4
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


func is_fleeing() -> bool:
	return state == STATE_FLEE and not escaped


# ---------------------------------------------------------------- getting out
var _press: bool = false ## up against the gates, or on the way to it

## To the gates, which are shut. This is their place in the crush. `now`: already there.
func press(slot: Vector2, now: bool = false) -> void:
	run_out()
	if state != STATE_FLEE:
		return
	_press = true
	_flee_points = _way(Vector2(position.x, position.z), slot)
	_freeze = 0.0 if now else _freeze
	if now:
		position.x = slot.x
		position.z = slot.y
		_flee_index = _flee_points.size()
		_yaw = 0.35 * sin(float(human_index) * 2.1)
		rotation.y = _yaw
		_crush(0.0)
		_anim.seek(_rng.randf() * _anim.current_animation_length)


## They have opened. In, this side of it, `after` whoever is in front.
func through(x: float, after: float) -> void:
	if state != STATE_FLEE:
		return
	_press = false
	_still = false
	_turn = null
	_once = -1.0
	face_at = Vector2.INF
	_flee_points = PackedVector2Array([Vector2(x * 0.75, 50.4)])
	_flee_index = 0
	_freeze = after


## Nowhere further to go. Most of them are at the bars; some cannot stop looking back.
func _crush(delta: float) -> void:
	if not _still:
		_stand()
	face_at = Vector2(position.x, 60.0) if human_index % 3 else Vector2(position.x * 0.5, 20.0)
	_stay(delta)


## Straight for the gate, round the data center and not through it.
func run_out() -> void:
	if state != STATE_WALK and state != STATE_STARE and not _press:
		return
	_press = false
	fleeing = true
	state = STATE_FLEE
	mates = []
	gaze = null
	empty_hands()
	feel(&"tense", &"fear")
	_flee_speed = _rng.randf_range(4.7, 5.9) - 0.4 * _her
	var gate: float = _rng.randf_range(-2.1, 2.1)
	_flee_points = PackedVector2Array() if position.z > 41.0 else _way(Vector2(position.x, position.z), Vector2(gate, 42.0)) # nobody goes back for it
	_flee_points.append(Vector2(gate * 0.5, 50.4)) # down into the subway
	_flee_index = 0
	# Some people take a moment longer than others.
	_freeze = _rng.randf_range(0.12, 0.75)
	_turn = null
	_still = false
	hold({}, 0.2)


## Off this street by the nearest side street, and out of it.
func away() -> void:
	run_out()
	if state != STATE_FLEE:
		return
	var s: float = signf(position.x) if absf(position.x) > 0.3 else (1.0 if human_index % 2 else -1.0)
	_flee_points = PackedVector2Array([Vector2(s * 14.0, 20.5), Vector2(s * 26.0, 17.2), Vector2(s * 52.0, 17.2)])
	if position.z > 27.0:
		_flee_points.insert(0, Vector2(s * 10.5, 27.0))


static func _way(from: Vector2, to: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if from.y < -2.5 and absf(from.x) < 14.5 or to.y < -2.5 and from.y > -2.5:
		var side: float = 15.5 * (signf(from.x) if absf(from.x) > 1.0 else 1.0)
		if from.y < -2.5:
			pts.append(Vector2(side, from.y))
			pts.append(Vector2(side, 1.0))
		else:
			pts.append(Vector2(side, 1.0))
			pts.append(Vector2(side, to.y))
	if to.y > 30.0 and from.y < 15.5:
		# Between the planters.
		pts.append(Vector2(clampf(from.x, -8.0, 8.0), 19.0))
	pts.append(to)
	return pts


## Not attacked. Just in the way.
func trample(push: Vector3) -> void:
	if state != STATE_FLEE or _limp:
		return
	_limp = true
	_flee_speed = minf(_flee_speed, 4.3)
	_push = Vector3(push.x, 0.0, push.z)


## Out loud, from where they are, with their mouth.
func shout(stream: AudioStream) -> void:
	var v := AudioStreamPlayer3D.new()
	v.stream = stream
	v.unit_size = 6.0
	v.max_db = -1.0
	v.pitch_scale = _rng.randf_range(0.96, 1.05)
	v.bus = &"SFX"
	v.position = Vector3.UP * 1.6
	add_child(v)
	v.play()
	_face.shouting = true
	v.finished.connect(func() -> void:
		_face.shouting = false
		v.queue_free())


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if _rig == null:
		return
	match state:
		STATE_GONE:
			position += Vector3(sin(_yaw), 0.0, cos(_yaw)) * _flee_speed * delta
			_go_under()
			_escaped_t += delta
			if _escaped_t > 0.6:
				queue_free()
			return
		STATE_STARE:
			_stay(delta)
		STATE_FLEE:
			_flee(delta)
			_go_under()
		_:
			_walk(delta)
	_look(delta)


## Round towards `dir` no faster than a body can, going the way it faces.
func _steer(dir: Vector2, dist: float, speed: float, delta: float) -> void:
	dir = (dir + _make_room(dir) * (clampf((dist - 0.5) / 1.5, 0.0, 1.0) if stop_at_end else 1.0)).normalized()
	var off: float = wrapf(atan2(dir.x, dir.y) - _yaw, -PI, PI)
	_yaw += clampf(off * 7.0, -3.2 if speed < 2.5 else -4.6, 3.2 if speed < 2.5 else 4.6) * delta
	rotation.y = _yaw
	_in_step(speed * clampf(cos(off), 0.35, 1.0), delta)
	# The last step or two goes where it is meant to.
	var way := Vector2(sin(_yaw), cos(_yaw)).lerp(dir, clampf(1.4 - dist, 0.0, 1.0)).normalized()
	var by: float = minf(_pace * delta, dist)
	position.x += way.x * by
	position.z += way.y * by


## From standing: turn first, if it is behind you.
func _set_off(dir: Vector2, speed: float) -> bool:
	if not _still and _pace > 0.2:
		return true
	var off: float = wrapf(atan2(dir.x, dir.y) - _yaw, -PI, PI)
	if absf(off) > 1.0:
		_still = false
		_swing(_yaw + off, 1.7 if speed > 2.2 else 1.25)
		return false
	return true


func _walk(delta: float) -> void:
	if route.is_empty():
		return
	if not _still and _swinging(delta):
		return
	var to: Vector2 = route[route_index] - Vector2(position.x, position.z)
	var dist: float = to.length()
	var last: bool = route_index == route.size() - 1
	if stop_at_end and last and dist < (0.45 if _still else 0.12):
		if not _still:
			_stand()
		if not mates.is_empty() and mates[0] == self:
			_pass_it_on(delta)
		if _in_my_way():
			return
		_stay(delta)
		return
	if dist < (0.22 if last else 0.6) and not (stop_at_end and last):
		if round_trip and last:
			position.x = route[0].x
			position.z = route[0].y
			route_index = 1
			return
		route_index = (route_index + 1) % route.size()
		return
	var dir: Vector2 = to / dist
	if not _set_off(dir, walk_speed):
		return
	var want: float = walk_speed
	if stop_at_end and last:
		# Nobody stops dead.
		want = minf(want, maxf(sqrt(2.0 * (4.5 if walk_speed > 2.0 else 1.6) * dist), 0.35))
	_stride(walk_speed if want > 2.2 or walk_speed < 2.2 else want)
	_steer(dir, dist, want, delta)


## Somebody seven stone heavier is coming through. Half a step, and back to what they were saying.
func _in_my_way() -> bool:
	if not is_instance_valid(round_him) or not round_him.is_inside_tree() or _low():
		return false
	var at: Vector3 = (get_parent() as Node3D).to_local(round_him.global_position)
	var d := Vector2(position.x - at.x, position.z - at.z)
	if absf(at.y - position.y) > 1.5 or d.length() > 0.80:
		return false
	d = d.normalized() if d.length() > 0.05 else Vector2.RIGHT
	var to: Vector2 = Vector2(at.x, at.z) + d.rotated(0.35 if human_index % 2 else -0.35) * 1.25
	go(PackedVector2Array([to]), 1.6, face_at)
	return true


func _stand() -> void:
	_pace = 0.0
	_still = true
	_base = STANDS[mood][human_index % 4]
	_put(_base, 0.45)


## The stairs, if there are any under them.
func _go_under() -> void:
	var deep: float = WayDown.down(position.x, position.z)
	if deep > 0.0 or _under > 0.0:
		position.y += _under - deep
		_under = deep


func _flee(delta: float) -> void:
	if _push.length_squared() > 0.01:
		# Knocked sideways, and still running.
		_push = _push.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * delta))
		position += _push * delta
	if _freeze > 0.0:
		_freeze -= delta
		return
	if _swinging(delta):
		return
	if _press and _flee_index >= _flee_points.size():
		_crush(delta)
		return
	if _flee_index >= _flee_points.size():
		escaped = true
		state = STATE_GONE
		_escaped_t = 0.0
		return
	var to: Vector2 = _flee_points[_flee_index] - Vector2(position.x, position.z)
	var dist: float = to.length()
	var last: bool = _press and _flee_index == _flee_points.size() - 1
	if dist < (0.2 if last else 1.0):
		_flee_index += 1
		return
	if not _set_off(to / dist, _flee_speed):
		return
	var speed: float = _flee_speed if not last else clampf(sqrt(9.0 * dist), 0.6, _flee_speed)
	_stride(speed)
	stop_at_end = last
	_steer(to / dist, dist, speed, delta)
	if position.z > 41.0 and absf(position.x) < 4.0:
		# The way in has sides, and somebody's elbow is not a reason to be in one.
		position.x = lerpf(position.x, clampf(position.x, -2.2, 2.2), 1.0 - exp(-9.0 * delta))


func _face_toward(dir: Vector2, delta: float, rate: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	_yaw = lerp_angle(_yaw, atan2(dir.x, dir.y), 1.0 - exp(-rate * delta))
	rotation.y = _yaw
