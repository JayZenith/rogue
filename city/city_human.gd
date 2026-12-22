extends Node3D
## Procedural articulated downtown pedestrian for the quarantined city block.
##
## Purely ambient: plain Node3D (no physics body, no enemy/lock-on groups, no
## hit()/health) so player lock-on and robot combat ignore them. Before the
## boss shows up they stroll looping waypoint routes around the plaza, road
## and data-center forecourt with a procedural walk cycle (limb swing, body
## bob, sway, short pauses). When the swarm comes they run for cover and stay
## down until the player reaches them, then make for the gate. The swarm does
## not hunt them. It just does not go round them.

const STATE_WALK: int = 0
const STATE_FLEE: int = 1
const STATE_GONE: int = 2
const STATE_HIDE: int = 3
const STATE_DOWN: int = 4
const STATE_STARE: int = 5
const Face = preload("res://city/face.gd")
const Bend = preload("res://origin/gen_body.gd").Bend

# Microsoft Rocketbox avatars (MIT, see city/real/CREDITS.md): one skinned mesh
# per person, driven by motion-captured clips that share the same bone names.
const PEOPLE: String = "res://city/real/people/"
const AVATARS: Array[Array] = [
	["Male_Adult_08", "m014"], ["Female_Adult_01", "f001"], ["Male_Adult_04", "m006"],
	["Female_Adult_08", "f008"], ["Male_Adult_12", "m007"], ["Female_Adult_14", "f017"]]
const RUN_CLIP_SPEED: float = 5.2
const WALK_CLIP_SPEED: float = 1.35

static var _libs: Dictionary = {}
static var _mats: Dictionary = {}

# --- Identity / route state ------------------------------------------------
var human_index: int = 0
var route: PackedVector2Array = PackedVector2Array()
var route_index: int = 0
var walk_speed: float = 1.3
var state: int = STATE_WALK
var fleeing: bool = false
var escaped: bool = false
var world_origin: Vector3 = Vector3.ZERO

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _yaw: float = 0.0

# --- Flee state ------------------------------------------------------------
var _flee_points: PackedVector2Array = PackedVector2Array()
var _flee_index: int = 0
var _flee_speed: float = 5.8
var _escaped_t: float = -1.0
var _hidden: bool = false
var _down_t: float = 0.0
var _push := Vector3.ZERO

# --- Body ------------------------------------------------------------------
var _rig: Node3D = null
var _anim: AnimationPlayer = null
var _bend: Bend ## where the head is turned
var _nod := Vector3.ZERO
var _face: Face
var face_at := Vector2.INF ## stood still, this is what they look at
var _trip_t: float = -1.0
var _wait_t: float = 0.0


## Instances the avatar and assigns the pedestrian's loop route.
## `p_route` is a closed polyline in city-local XZ metres; this node is
## parented under CityWorld, so `p_route` points map straight to local X/Z.
func build(p_index: int, p_route: PackedVector2Array, p_speed: float, p_start_route_index: int, p_lateral_offset: float = 0.0) -> void:
	human_index = p_index
	route = p_route
	route_index = p_start_route_index % maxi(route.size(), 1)
	walk_speed = maxf(p_speed, 0.4)
	state = STATE_WALK
	fleeing = false
	escaped = false
	_rng.seed = 5011 + p_index * 7919
	_build_body()
	if route.size() > 0:
		var start: Vector2 = route[route_index]
		_apply_lateral(start, p_lateral_offset)
		# Face the next waypoint initially.
		var next_pt: Vector2 = route[(route_index + 1) % route.size()]
		var d: Vector2 = next_pt - start
		_yaw = atan2(d.x, d.y) if d.length_squared() > 0.0001 else 0.0
		rotation.y = _yaw
	position.y = 0.02
	set_process(true)


var _lateral: float = 0.0
var mates: Array = [] ## the first of them keeps the conversation going
var _floor: float = 0.0
var _turn_n: int = 0
var round_trip: bool = false ## off the end of the street and in again at the other
var stop_at_end: bool = false ## walk the route once and stand there

func _apply_lateral(pt: Vector2, _unused: float = 0.0) -> void:
	position.x = pt.x
	position.z = pt.y


# ---------------------------------------------------------------------------
# Body
# ---------------------------------------------------------------------------
func _build_body() -> void:
	var who: Array = AVATARS[human_index % AVATARS.size()]
	var female: bool = String(who[0]).begins_with("Female")
	_rig = (load(PEOPLE + "%s/%s.fbx" % [who[0], who[0]]) as PackedScene).instantiate() as Node3D
	_rig.scale = Vector3.ONE * _rng.randf_range(0.96, 1.04)
	add_child(_rig)
	# Repeat avatars get darker or lighter clothes so no two look identical.
	var shade: float = [1.0, 0.62, 0.82][(human_index / AVATARS.size()) % 3]
	for n in _rig.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _material(who, mi.mesh.surface_get_material(i).resource_name.get_slice("_", 1), shade))
	_anim = _rig.get_node(^"AnimationPlayer") as AnimationPlayer
	_anim.add_animation_library(&"move", _library(female, _rig.get_node(^"Skeleton3D") as Skeleton3D))
	_bend = Bend.new()
	_rig.get_node(^"Skeleton3D").add_child(_bend)
	_play(&"move/walk", walk_speed / WALK_CLIP_SPEED)


## Chin up (positive) or down, radians.
func look_up(k: float, secs: float = 0.5) -> void:
	var to := Vector3(-k, 0, 0)
	create_tween().tween_method(func(v: Vector3) -> void:
		_nod = v
		_bend.turn = {&"Bip01 Neck": v * 0.45, &"Bip01 Head": v * 0.55}, _nod, to, secs).set_trans(Tween.TRANS_SINE)


## Bones (without the "Bip01 ") turned about the body's own axes, over and above
## whatever the clip is doing. Empty lets go.
func hold(turn: Dictionary, secs: float = 0.4) -> void:
	var from: Dictionary = _bend.turn.duplicate()
	var to: Dictionary = {}
	for b: String in turn:
		to[StringName("Bip01 " + b)] = turn[b]
	create_tween().tween_method(func(k: float) -> void:
		var now: Dictionary = {}
		for b: StringName in from.keys() + to.keys():
			now[b] = (from.get(b, Vector3.ZERO) as Vector3).lerp(to.get(b, Vector3.ZERO), k)
		_bend.turn = now, 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE)


func clip(which: StringName) -> void:
	_anim.play(StringName("move/" + which), 0.5)


func settled() -> bool:
	return route.is_empty() or Vector2(position.x, position.z).distance_to(route[-1]) < 0.3


## Stop where you are. What is that?
func stare(at: Vector2, up: float) -> void:
	if state != STATE_WALK:
		return
	state = STATE_STARE
	face_at = at
	_anim.play(&"move/idle", 0.35, 0.8)
	look_up(up, 0.6)


## Give them a face that moves: `part` is whose lines come out of it.
func face(part: StringName) -> void:
	if _face == null:
		_face = Face.new()
		_rig.get_node(^"Skeleton3D").add_child(_face)
	_face.part = part


## Saying something, with their hands.
func speak(on: bool) -> void:
	_anim.play(&"move/talk" if on else &"move/listen", 0.45)


## Walk there and stand, looking at `at`.
func go(pts: PackedVector2Array, speed: float, at: Vector2) -> void:
	state = STATE_WALK
	route = pts
	route_index = 0
	walk_speed = speed
	stop_at_end = true
	face_at = at
	_stride(speed)


## Already there.
func arrive() -> void:
	if route.is_empty():
		return
	position.x = route[-1].x
	position.z = route[-1].y
	route_index = route.size() - 1


## Already running, and this far along.
func rush_from(at: Vector2) -> void:
	position.x = at.x
	position.z = at.y
	var gate: float = clampf(at.x * 0.6, -2.8, 2.8)
	_flee_points = PackedVector2Array([Vector2(at.x, 33.0), Vector2(gate, 42.0), Vector2(gate * 0.6, 50.4)])
	if at.y > 32.0:
		_flee_points.remove_at(0)
	_flee_index = 0
	_yaw = 0.0
	rotation.y = 0.0


## Goes down in the rush, and gets up again.
func trip() -> void:
	if state == STATE_FLEE:
		_trip_t = 0.0
		_anim.speed_scale = 0.3


## Will not go on without them.
func wait_for(secs: float, at: Vector2) -> void:
	if state == STATE_FLEE:
		_wait_t = secs
		face_at = at
		_anim.play(&"move/crouch", 0.25)


## Nobody walks faster than a walk: past that they run.
func _stride(speed: float) -> void:
	if speed > 2.3:
		_play(&"move/run", clampf(speed / RUN_CLIP_SPEED, 0.72, 1.2))
	else:
		_play(&"move/walk", speed / WALK_CLIP_SPEED)


## Stood with these people, talking. One of them has the floor at a time.
func chat(with: Array, at: Vector2) -> void:
	mates = with
	face_at = at
	stop_at_end = true
	position.x = route[-1].x
	position.z = route[-1].y
	_yaw = atan2(at.x - position.x, at.y - position.z)
	rotation.y = _yaw
	_anim.play(&"move/listen")
	_anim.seek(_rng.randf() * _anim.current_animation_length)
	_floor = _rng.randf_range(0.5, 2.5)


func _pass_it_on(delta: float) -> void:
	_floor -= delta
	if _floor > 0.0:
		return
	_floor = _rng.randf_range(3.0, 6.5)
	_turn_n += 1
	for k in mates.size():
		if is_instance_valid(mates[k]) and mates[k].state == STATE_WALK:
			mates[k].speak(k == _turn_n % mates.size())


func _play(clip: StringName, rate: float) -> void:
	_anim.play(clip, 0.25, rate)
	_anim.seek(_rng.randf() * _anim.current_animation_length)


static func _material(who: Array, part: String, shade: float) -> StandardMaterial3D:
	var key: String = "%s|%s|%.2f" % [who[1], part, shade]
	if _mats.has(key):
		return _mats[key]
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


## Walk + run clips with root travel stripped (the route code moves the node).
static func _library(female: bool, skel: Skeleton3D) -> AnimationLibrary:
	if _libs.has(female):
		return _libs[female]
	var lib := AnimationLibrary.new()
	var g: String = "f" if female else "m"
	for c in [[&"walk", "_walk_neutral"], [&"run", "_run_fast_01"], [&"crouch", "_crouch_idle"],
			[&"idle", "_idle_neutral_01"], [&"look", "_idle_look_around_01"],
			[&"talk", "_gestic_talk_neutral_02" if female else "_gestic_talk_relaxed_02"],
			[&"listen", "_gestic_listen_neutral_03" if female else "_gestic_listen_neutral_02"]]:
		var src: Node = (load(PEOPLE + "anim/%s%s.fbx" % [g, c[1]]) as PackedScene).instantiate()
		var ap := src.get_node(^"AnimationPlayer") as AnimationPlayer
		var an := ap.get_animation(ap.get_animation_list()[0]).duplicate(true) as Animation
		src.free()
		for t in range(an.get_track_count() - 1, -1, -1):
			var path: NodePath = an.track_get_path(t)
			if path.get_subname_count() == 0 or skel.find_bone(path.get_subname(0)) < 0:
				an.remove_track(t)
			elif an.track_get_type(t) == Animation.TYPE_POSITION_3D:
				if path.get_subname(0) != "Bip01":
					continue
				for k in an.track_get_key_count(t):
					var v: Vector3 = an.track_get_key_value(t, k)
					an.track_set_key_value(t, k, Vector3(0.0, v.y, 0.0))
		an.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(c[0], an)
	_libs[female] = lib
	return lib


func is_fleeing() -> bool:
	return state == STATE_FLEE and not escaped


# ---------------------------------------------------------------------------
# Getting out
# ---------------------------------------------------------------------------
## Run for `spot` and stay down behind it until someone comes.
func hide_at(spot: Vector2) -> void:
	if state != STATE_WALK:
		return
	state = STATE_HIDE
	_hidden = false
	_flee_speed = _rng.randf_range(5.0, 6.2)
	_flee_points = _way(Vector2(position.x, position.z), spot)
	_flee_index = 0
	_play(&"move/run", _flee_speed / RUN_CLIP_SPEED)


## Straight for the gate, round the data center and not through it.
func run_out() -> void:
	if state != STATE_WALK and state != STATE_HIDE and state != STATE_STARE:
		return
	look_up(0.0, 0.3)
	fleeing = true
	state = STATE_FLEE
	if human_index % 3 != 2:
		face(&"")
		_face.shouting = true
	_flee_speed = _rng.randf_range(5.4, 6.8)
	var gate: float = _rng.randf_range(-2.6, 2.6)
	_flee_points = _way(Vector2(position.x, position.z), Vector2(gate, 42.0))
	_flee_points.append(Vector2(gate * 0.5, 50.4)) # down into the subway
	_flee_index = 0
	_play(&"move/run", _flee_speed / RUN_CLIP_SPEED)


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
	if state == STATE_DOWN or state == STATE_GONE:
		return
	state = STATE_DOWN
	_down_t = 0.0
	_push = Vector3(push.x, 0.0, push.z)
	_anim.speed_scale = 0.25


func is_out() -> bool:
	return escaped


func is_down() -> bool:
	return state == STATE_DOWN


func is_hiding() -> bool:
	return state == STATE_HIDE


# ---------------------------------------------------------------------------
# Per-frame simulation
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _rig == null:
		return
	if state == STATE_GONE:
		# Keep sprinting down the street until out of sight.
		position += Vector3(sin(_yaw), 0.0, cos(_yaw)) * _flee_speed * delta
		_escaped_t += delta
		if _escaped_t > 0.45:
			queue_free()
		return
	if state == STATE_DOWN:
		_down_t += delta
		_push = _push.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * delta))
		position += _push * delta
		var f: float = smoothstep(0.0, 0.45, _down_t)
		_rig.rotation.x = -1.5 * f
		_rig.position.y = 0.16 * f
		if _down_t > 0.5:
			_anim.pause()
		return
	if state == STATE_HIDE and _hidden:
		return
	if state == STATE_STARE:
		_face_toward(face_at - Vector2(position.x, position.z), delta, 5.0)
		return
	if _trip_t >= 0.0:
		# Down on their hands, then up.
		_trip_t += delta
		var d: float = smoothstep(0.0, 0.32, _trip_t) * (1.0 - smoothstep(1.35, 2.0, _trip_t))
		_rig.rotation.x = 1.28 * d
		_rig.position.y = 0.20 * d
		position += Vector3(sin(_yaw), 0, cos(_yaw)) * 2.6 * maxf(0.4 - _trip_t, 0.0) * delta * 4.0
		if _trip_t < 2.0:
			return
		_trip_t = -1.0
		_play(&"move/run", _flee_speed / RUN_CLIP_SPEED)
	if _wait_t > 0.0:
		_wait_t -= delta
		_face_toward(face_at - Vector2(position.x, position.z), delta, 9.0)
		if _wait_t > 0.0:
			return
		_play(&"move/run", _flee_speed / RUN_CLIP_SPEED)
	if state == STATE_FLEE or state == STATE_HIDE:
		_update_flee(delta)
	else:
		_update_walk(delta)


func _face_toward(dir: Vector2, delta: float, rate: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	# Local forward is +Z; yaw rotates +Z onto (sin(yaw), cos(yaw)).
	var target_yaw: float = atan2(dir.x, dir.y)
	_yaw = lerp_angle(_yaw, target_yaw, 1.0 - exp(-rate * delta))
	rotation.y = _yaw


func _update_walk(delta: float) -> void:
	if route.is_empty():
		return
	var pos2 := Vector2(position.x, position.z)
	var target: Vector2 = route[route_index]
	var to_target: Vector2 = target - pos2
	var dist: float = to_target.length()
	if dist < 0.22:
		if stop_at_end and route_index == route.size() - 1:
			if _anim.current_animation in ["move/walk", "move/run"]:
				_stand()
			if not mates.is_empty() and mates[0] == self:
				_pass_it_on(delta)
			if face_at != Vector2.INF:
				_face_toward(face_at - pos2, delta, 4.0)
			return
		if round_trip and route_index == route.size() - 1:
			position.x = route[0].x
			position.z = route[0].y
			route_index = 1
			return
		route_index = (route_index + 1) % route.size()
		return
	var dir: Vector2 = to_target / dist
	pos2 += dir * walk_speed * delta
	position.x = pos2.x
	position.z = pos2.y
	_face_toward(dir, delta, 7.5)


## Both feet under, near enough, and still.
func _stand() -> void:
	_play([&"move/idle", &"move/listen", &"move/look", &"move/idle"][human_index % 4], _rng.randf_range(0.85, 1.05))


func _update_flee(delta: float) -> void:
	if _flee_points.is_empty():
		_begin_escape()
		return
	var pos2 := Vector2(position.x, position.z)
	var target: Vector2 = _flee_points[mini(_flee_index, _flee_points.size() - 1)]
	var to_target: Vector2 = target - pos2
	var dist: float = to_target.length()
	if dist < 0.45:
		_flee_index += 1
		if _flee_index >= _flee_points.size():
			_begin_escape()
			return
		return
	var dir: Vector2 = to_target / dist
	var step: float = _flee_speed * delta
	pos2 += dir * step
	position.x = pos2.x
	position.z = pos2.y
	_face_toward(dir, delta, 11.0)


## Reached the street beyond the checkpoint.
func _begin_escape() -> void:
	if state == STATE_HIDE:
		_hidden = true
		_play(&"move/crouch", 1.0)
		return
	if escaped:
		return
	escaped = true
	state = STATE_GONE
	_escaped_t = 0.0
