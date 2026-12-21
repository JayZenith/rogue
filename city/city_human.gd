extends Node3D
## Procedural articulated downtown pedestrian for the quarantined city block.
##
## Purely ambient: plain Node3D (no physics body, no enemy/lock-on groups, no
## hit()/health) so player lock-on and robot combat ignore them. Before the
## boss shows up they stroll looping waypoint routes around the plaza, road
## and data-center forecourt with a procedural walk cycle (limb swing, body
## bob, sway, short pauses). When CityWorld.notify_boss_arrived() calls
## panic(), they spin around and sprint for the open quarantine checkpoint
## gate with a frantic flailing run, leave the block, then shrink/sink away
## and free themselves.

const STATE_WALK: int = 0
const STATE_FLEE: int = 1
const STATE_GONE: int = 2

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

# --- Body ------------------------------------------------------------------
var _rig: Node3D = null
var _anim: AnimationPlayer = null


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
	_play(&"move/walk", walk_speed / WALK_CLIP_SPEED)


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
	for c in [[&"walk", "_walk_neutral"], [&"run", "_run_fast_01"]]:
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


func is_walking() -> bool:
	return state == STATE_WALK


func is_fleeing() -> bool:
	return state == STATE_FLEE and not escaped


func has_escaped() -> bool:
	return escaped


func get_state() -> int:
	return state


func get_human_index() -> int:
	return human_index


func get_flee_speed() -> float:
	return _flee_speed


func get_flee_points() -> PackedVector2Array:
	return _flee_points


# ---------------------------------------------------------------------------
# Panic / flee plan
# ---------------------------------------------------------------------------
## Called by CityWorld.notify_boss_arrived(): flee away from the arena toward
## the open checkpoint gate and out onto the south street.
func panic(p_world_origin: Vector3, p_lane_bias: float = 0.0) -> void:
	if state == STATE_GONE or fleeing:
		return
	fleeing = true
	state = STATE_FLEE
	_escaped_t = -1.0
	var local_pos := Vector2(global_position.x - p_world_origin.x, global_position.z - p_world_origin.z)
	_flee_speed = _rng.randf_range(5.1, 6.9)
	_flee_points = _plan_flee(local_pos, p_lane_bias)
	_flee_index = 0
	_play(&"move/run", _flee_speed / RUN_CLIP_SPEED)


func _plan_flee(p: Vector2, bias: float) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	if p.y > 15.5:
		# Already on the south plaza: straight for the checkpoint gate.
		pts.append(Vector2(clampf(bias * 1.6, -2.8, 2.8), 42.0))
		pts.append(Vector2(bias * 2.4 + (2.4 if bias >= 0.0 else -2.4), 50.6))
	else:
		# Road / forecourt / flanks / north lane: swing around to the plaza's
		# north edge first, then stream out through the gate.
		var side: float = 1.0 if p.x >= 0.0 else -1.0
		pts.append(Vector2(side * 8.5 + bias * 0.4, 19.6))
		pts.append(Vector2(clampf(bias * 1.4, -2.6, 2.6), 42.0))
		pts.append(Vector2(bias * 2.2 + (2.2 if bias >= 0.0 else -2.2), 50.8))
	return PackedVector2Array(pts)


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
		if _escaped_t > 2.2:
			queue_free()
		return
	if state == STATE_FLEE:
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
		route_index = (route_index + 1) % route.size()
		return
	var dir: Vector2 = to_target / dist
	pos2 += dir * walk_speed * delta
	position.x = pos2.x
	position.z = pos2.y
	_face_toward(dir, delta, 7.5)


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
	if escaped:
		return
	escaped = true
	state = STATE_GONE
	_escaped_t = 0.0
