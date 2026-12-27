extends Node3D
## The bodies. Up to a few hundred, none of them a node: where each one is, what
## it is doing and how it looks is a row in a table, drawn as two batches.
## They run over whatever is low enough, round whatever is not, down the fronts
## of buildings, and can be told to stand in a line, make a ring or hang on to a
## shape. Everything here is in the city's own coordinates.

signal struck(i: int, at: Vector3, power: int) ## one of the player's shots reached a body (-1: a wall near them, -2: the bare core)
signal landed(i: int, at: Vector3)

const Bite = preload("res://effects_shared/bite.gd")
const Flesh = preload("res://city/swarm_body.gd")
const Difficulty = preload("res://player/difficulty.gd")
const Fx = preload("res://city/city_combat_fx.gd")

const MAX: int = 270
const NEAR_MAX: int = 8
const NEAR: float = 11.0
const SHADOW_MAX: int = 40
const SHADOW: float = 26.0 ## past this nobody can tell
const CELL: float = 1.5
const X0: float = -42.0
const Z0: float = -34.0
const NX: int = 56
const NZ: int = 51
const CLIMBABLE: float = 2.6 ## anything lower they go over
const RUN_SPEED: float = 6.6
const HIT_R: float = 0.62

## PERCH on a roof, WALL running down it, HUNT the player, HOLD a place given to
## it, LEAP through the air, CLING to a shape someone else moves, DOWN for good, FLY
## to wherever its place in the pattern is.
enum {OFF, PERCH, WALL, HUNT, HOLD, LEAP, CLING, DOWN, FLY}

var state := PackedInt32Array()
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var yaw := PackedFloat32Array()
var t := PackedFloat32Array()
var glow := PackedFloat32Array()
var goal := PackedVector3Array()
var goal_yaw := PackedFloat32Array()
var goal_speed := PackedFloat32Array()
var pose: Array[Transform3D] = [] ## WALL, CLING and DOWN: the whole of where it is
var slot := PackedVector3Array() ## HUNT: its place in the pattern on the ground
var tag := PackedInt32Array() ## whatever the fight wants to remember about it

var _from := PackedVector3Array()
var _dur := PackedFloat32Array()
var _arc := PackedFloat32Array()
var _clip: Array[StringName] = []
var _phase := PackedFloat32Array()
var _rate := PackedFloat32Array()
var _frame := PackedFloat32Array()
var _old_frame := PackedFloat32Array()
var _blend := PackedFloat32Array()
var _next := PackedInt32Array()
var _head := PackedInt32Array()
var _lane := PackedInt32Array()
var _spin := PackedVector3Array()

var player: Node3D
var haste: float = 1.0 ## how hard the air can be pushed: 1 drifting, 2 thrown
var heed: float = 0.0 ## 1: everyone on a roof puts their head on one side
var watching: bool = false ## in the air, whoever has nothing to do hangs still and looks
var hunting: bool = false ## whether the hunters may strike
var strikers: int = 2
var bite: float = 8.0
var mind: int = -1
var core_at := Vector3.ZERO ## the mind laid bare in the giant
var core_r: float = 0.0 ## 0 while it is covered
var core_bare: bool = false ## nobody is in front of it
const THROUGH: float = 0.75 ## what is left of a shot at the router that had to go through them

var lanes: Array = [] ## each {points, normals, along}: a way down from a roof
var _high := PackedFloat32Array() ## ground height per cell
var _flow := PackedInt32Array() ## steps to the player per cell
var _flow_t: float = 0.0
var _striking: Dictionary = {} ## i -> seconds into it
var _strike_wait: float = 1.0
var _bullets: Array = []
var _near: MultiMesh
var _shade: MultiMesh
var _buf_shade := PackedFloat32Array()
var _far: MultiMesh
var _still: MultiMesh
var _buf_near := PackedFloat32Array()
var _buf_far := PackedFloat32Array()
var _odd: int = 0
var _feet: AudioStreamPlayer
var _wings: AudioStreamPlayer
var hush: float = 0.0 ## 1 and none of them can be heard
## One of them going past his head, heard from where it is.
const PASSES: int = 5
const PASS_NEAR: float = 9.0
var _pass: Array[AudioStreamPlayer3D] = []
var _pass_of: PackedInt32Array = []
var _pass_wait: float = 0.0
var _time: float = 0.0
var _tilt := PackedFloat32Array()
var keep: bool = false ## the last of them: whatever falls now stays there
var heap := Vector3.INF ## and there are a lot of them here, so they lie on one another


func _ready() -> void:
	add_to_group(&"aimed_at")
	Flesh.bake()
	teach()
	_tilt.resize(MAX)
	for a: Variant in [state, pos, vel, yaw, t, glow, goal, goal_yaw, goal_speed, tag, slot, _from, _dur, _arc, _phase, _rate, _frame, _old_frame, _blend, _next, _lane, _spin]:
		a.resize(MAX)
	pose.resize(MAX)
	_clip.resize(MAX)
	_clip.fill(&"idle")
	_head.resize(NX * NZ)
	_near = _batch(Flesh.near_mesh, NEAR_MAX, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_far = _batch(Flesh.far_mesh, MAX, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# The light one throws the shadow for both.
	_shade = _batch(Flesh.far_mesh, SHADOW_MAX, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	_buf_shade.resize(SHADOW_MAX * 16)
	_buf_near.resize(NEAR_MAX * 16)
	_buf_far.resize(MAX * 16)
	_feet = _loop("res://audio/sfx/swarm_run.ogg")
	_wings = _loop("res://audio/sfx/swarm_air.ogg")
	for n in PASSES:
		var one := AudioStreamPlayer3D.new()
		one.stream = load("res://audio/sfx/swarm_pass_%d.wav" % (n + 1))
		one.bus = &"Air"
		one.unit_size = 7.0
		one.max_distance = 70.0
		one.attenuation_filter_cutoff_hz = 9000.0
		add_child(one)
		_pass.append(one)
		_pass_of.append(-1)
	_build_trails()
	get_tree().node_added.connect(_on_node_added)


## Heads that can go on one side, the way you look at a dog. How far travels with
## the blend: whole twos of it, forty to a full tilt.
static func teach() -> void:
	for m: ArrayMesh in [Flesh.near_mesh, Flesh.far_mesh]:
		var sh: Shader = (m.surface_get_material(0) as ShaderMaterial).shader
		if sh.code.contains("lean"):
			continue
		# The eyes are on the head, so whatever carries them is it.
		var a: Array = m.surface_get_arrays(0)
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var on: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var votes: Dictionary = {}
		for i in c.size():
			if c[i].a < 0.5:
				votes[int(on[i].x + 0.5)] = int(votes.get(int(on[i].x + 0.5), 0)) + 1
		var head: int = -1
		for k: int in votes:
			if head < 0 or votes[k] > votes[head]:
				head = k
		sh.code = sh.code.replace("INSTANCE_CUSTOM.z", "bl") \
			.replace("glow = INSTANCE_CUSTOM.w;", "glow = INSTANCE_CUSTOM.w; float bl = mod(INSTANCE_CUSTOM.z, 2.0); float lean = floor(INSTANCE_CUSTOM.z * 0.5) / 40.0 * 0.42;") \
			.replace("	// Never a body across the lens.", "	if (lean > 0.0 && abs(UV2.x - %d.0) < 0.5) { vec3 o = vec3(a0.w, a1.w, a2.w); mat2 r = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))); VERTEX -= o; VERTEX.xy = r * VERTEX.xy; VERTEX += o; NORMAL.xy = r * NORMAL.xy; }\n	// Never a body across the lens." % head)


func _batch(mesh: Mesh, count: int, shadow: GeometryInstance3D.ShadowCastingSetting) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-70, -4, -70), Vector3(140, 80, 150))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = shadow
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm


# ---------------------------------------------------------------- the ground
## Needs one physics frame after the city is built.
func survey() -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_high.resize(NX * NZ)
	_flow.resize(NX * NZ)
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	for z in NZ:
		for x in NX:
			var at: Vector3 = global_position + Vector3(X0 + (float(x) + 0.5) * CELL, 60.0, Z0 + (float(z) + 0.5) * CELL)
			q.from = at
			q.to = at + Vector3.DOWN * 62.0
			var hit: Dictionary = space.intersect_ray(q)
			_high[z * NX + x] = maxf((hit["position"] as Vector3).y, 0.0) if not hit.is_empty() else 0.0
	# Lamps, masts and tree tops are one ray wide; nobody stands on those.
	for i in _high.size():
		if _high[i] > CLIMBABLE:
			var alone: bool = true
			for d in [-1, 1, -NX, NX]:
				if i + d >= 0 and i + d < _high.size() and _high[i + d] > CLIMBABLE:
					alone = false
			if alone:
				_high[i] = 0.0


func cell(p: Vector3) -> int:
	return clampi(int((p.z - Z0) / CELL), 0, NZ - 1) * NX + clampi(int((p.x - X0) / CELL), 0, NX - 1)


func height(p: Vector3) -> float:
	var h: float = _high[cell(p)]
	return h if h <= CLIMBABLE else 0.0


## The top of whatever is there, walls and all.
func rise(p: Vector3) -> float:
	return _high[cell(p)]


func is_open(p: Vector3) -> bool:
	return absf(p.x) < 41.0 and p.z > -33.0 and p.z < 41.0 and _high[cell(p)] <= CLIMBABLE


## Steps from every cell to `p`, walking.
func _flood(p: Vector3) -> void:
	_flow.fill(9999)
	var start: int = cell(p)
	_flow[start] = 0
	var edge := PackedInt32Array([start])
	var step: int = 0
	while not edge.is_empty():
		step += 1
		var fresh := PackedInt32Array()
		for c in edge:
			var x: int = c % NX
			if x > 0 and _flow[c - 1] > step and _high[c - 1] <= CLIMBABLE:
				_flow[c - 1] = step
				fresh.append(c - 1)
			if x < NX - 1 and _flow[c + 1] > step and _high[c + 1] <= CLIMBABLE:
				_flow[c + 1] = step
				fresh.append(c + 1)
			if c >= NX and _flow[c - NX] > step and _high[c - NX] <= CLIMBABLE:
				_flow[c - NX] = step
				fresh.append(c - NX)
			if c < NX * (NZ - 1) and _flow[c + NX] > step and _high[c + NX] <= CLIMBABLE:
				_flow[c + NX] = step
				fresh.append(c + NX)
		edge = fresh


func _downhill(p: Vector3) -> Vector3:
	var c: int = cell(p)
	var x: int = c % NX
	var z: int = c / NX
	var here: int = _flow[c]
	var out := Vector3.ZERO
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if (dx == 0 and dz == 0) or x + dx < 0 or x + dx >= NX or z + dz < 0 or z + dz >= NZ:
				continue
			var f: int = _flow[(z + dz) * NX + x + dx]
			if f < here:
				out += Vector3(dx, 0.0, dz) * float(here - f)
			elif f == 9999:
				out -= Vector3(dx, 0.0, dz) * 0.35
	return out.normalized()


## A way down the front of a stack of boxes ({size, y}, widest first), on the
## side facing `out`, `u` metres along it from the middle.
func add_lane(base: Vector3, tiers: Array, out: Vector3, u: float) -> void:
	var along := Vector3(out.z, 0.0, -out.x)
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var room := Vector2.ZERO ## either way along the edge, up there
	for k in range(tiers.size() - 1, -1, -1):
		var size: Vector3 = tiers[k]["size"]
		var y0: float = tiers[k]["y"]
		var deep: float = (size.x if absf(out.x) > 0.5 else size.z) * 0.5
		var wide: float = (size.z if absf(out.x) > 0.5 else size.x) * 0.5 - 0.6
		var side: Vector3 = base + along * clampf(u, -wide, wide)
		if pts.is_empty():
			pts.append(side + out * (deep - 0.35) + Vector3.UP * (y0 + size.y + 0.62))
			nrm.append(Vector3.UP)
			room = Vector2(-wide, wide) - Vector2.ONE * clampf(u, -wide, wide)
		pts.append(side + out * (deep + 0.32) + Vector3.UP * (y0 + size.y - 0.1))
		nrm.append(out)
		pts.append(side + out * (deep + 0.32) + Vector3.UP * (y0 + 0.3))
		nrm.append(out)
	pts.append(pts[-1] + out * 1.3 + Vector3.DOWN * 0.3)
	nrm.append(Vector3.UP)
	lanes.append({"points": pts, "normals": nrm, "out": out, "base": base, "room": room})


# ---------------------------------------------------------------- telling them
func spawn(at: Vector3, how: int, face: float = 0.0) -> int:
	for i in MAX:
		if state[i] == OFF:
			state[i] = how
			pos[i] = at
			vel[i] = Vector3.ZERO
			yaw[i] = face
			t[i] = randf() * 10.0
			glow[i] = 1.0
			tag[i] = 0
			goal[i] = at
			slot[i] = at
			goal_yaw[i] = face
			goal_speed[i] = RUN_SPEED
			_phase[i] = randf() * 3.0
			_rate[i] = randf_range(0.92, 1.08)
			_blend[i] = 0.0
			_clip[i] = &"idle"
			_lane[i] = -1
			_tilt[i] = 0.0
			for s in TRAIL:
				_trail[i * TRAIL + s] = at
			return i
	return -1


## Standing at the top of a lane, looking down.
func perch(lane: int, shift: float = 0.0) -> int:
	if lanes[lane].get("gone", false):
		# That roof is in the street now.
		var left: Array = range(lanes.size()).filter(func(k: int) -> bool: return not lanes[k].get("gone", false))
		if left.is_empty():
			return -1
		lane = left.pick_random()
	var l: Dictionary = lanes[lane]
	var out: Vector3 = l["out"]
	# Next to somebody, not in him.
	var side := Vector3(out.z, 0.0, -out.x)
	var at: Vector3 = l["points"][0] + side * clampf(shift, l["room"].x, l["room"].y)
	for by: float in [0.0, 0.95, -0.95, 1.9, -1.9, 0.5, -0.5, 1.4, -1.4]:
		var p: Vector3 = l["points"][0] + side * clampf(shift + by, l["room"].x, l["room"].y)
		var free: bool = true
		for j in MAX:
			if state[j] == PERCH and pos[j].distance_squared_to(p) < 0.72:
				free = false
				break
		if free:
			at = p
			break
	var i: int = spawn(at, PERCH, atan2(out.x, out.z) + randf_range(-0.2, 0.2))
	if i >= 0:
		_lane[i] = lane
	return i


func descend(i: int) -> void:
	if state[i] == PERCH and _lane[i] >= 0:
		state[i] = WALL
		t[i] = 0.0
		vel[i] = Vector3(randf_range(7.5, 10.5), 0.0, 0.0)


func hold(i: int, at: Vector3, face: float, speed: float = 9.0) -> void:
	if state[i] == HUNT or state[i] == HOLD:
		state[i] = HOLD
		goal[i] = at
		goal_yaw[i] = face
		goal_speed[i] = speed
		_striking.erase(i)


func release(i: int) -> void:
	if state[i] == HOLD or state[i] == CLING:
		state[i] = HUNT
		glow[i] = 1.0


func leap(i: int, to: Vector3, secs: float, high: float) -> void:
	if state[i] == OFF or state[i] == DOWN:
		return
	_striking.erase(i)
	state[i] = LEAP
	_from[i] = pos[i]
	goal[i] = to
	_dur[i] = secs
	_arc[i] = high
	t[i] = 0.0


## Off the ground, or off the shape, and into the air.
func launch(i: int, push: Vector3 = Vector3.UP * 9.0) -> void:
	if state[i] == OFF or state[i] == DOWN or state[i] == FLY:
		return
	if state[i] != CLING and state[i] != WALL:
		pose[i] = Transform3D(Basis(Vector3.UP, yaw[i]), pos[i])
	_striking.erase(i)
	pose[i].basis = pose[i].basis.orthonormalized()
	pos[i] = pose[i].origin
	state[i] = FLY
	goal[i] = pos[i] + Vector3.UP * 6.0
	vel[i] = push
	t[i] = 0.0
	for s in TRAIL:
		_trail[i * TRAIL + s] = pos[i]


func cling(i: int, at: Transform3D) -> void:
	state[i] = CLING
	pose[i] = at
	pos[i] = at.origin


func drop(i: int, push: Vector3, dark: bool = true) -> void:
	if state[i] == OFF or state[i] == DOWN:
		return
	var up: Vector3 = pose[i].basis.y if state[i] == CLING or state[i] == WALL or state[i] == FLY else Vector3.UP
	if state[i] != CLING and state[i] != WALL and state[i] != FLY:
		pose[i] = Transform3D(Basis(Vector3.UP, yaw[i]), pos[i])
	_striking.erase(i)
	state[i] = DOWN
	# Tumbles about its middle, not its feet.
	pos[i] = pose[i].origin + up * 0.95
	vel[i] = push + Vector3(randf_range(-1, 1), randf_range(0.0, 1.2), randf_range(-1, 1))
	_spin[i] = Vector3(randf_range(-4, 4), randf_range(-1.5, 1.5), randf_range(-4, 4))
	t[i] = 0.0
	if dark:
		glow[i] = 0.0


func living() -> Array[int]:
	var out: Array[int] = []
	for i in MAX:
		if state[i] != OFF and state[i] != DOWN:
			out.append(i)
	return out


func count(which: int) -> int:
	return state.count(which)


func chest(i: int) -> Vector3:
	if state[i] == CLING or state[i] == WALL or state[i] == FLY:
		return pose[i] * Vector3(0.0, 1.15, 0.0)
	return pos[i] + Vector3.UP * (0.0 if state[i] == DOWN else 1.15)


## Whether this one is really touching him, now or on the way here since the last
## frame: from its feet to its head, and from his. `p` is where he stands.
const TOUCH: float = 0.85

func touches(i: int, p: Vector3, delta: float, room: float = TOUCH) -> bool:
	if pos[i].distance_squared_to(p) > 36.0:
		return false
	var whole: bool = state[i] in [CLING, WALL, FLY]
	var up: Vector3 = pose[i].basis.y if whole else Vector3.UP
	var at: Vector3 = pose[i].origin if whole else pos[i]
	var gone: Vector3 = vel[i] * delta
	for k in 1 + int(gone.length() / 0.5):
		var foot: Vector3 = at - gone.limit_length(0.5 * float(k))
		var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(p + Vector3.UP * 0.35, p + Vector3.UP * 1.55, foot + up * 0.3, foot + up * 1.6)
		if near[0].distance_to(near[1]) < room:
			return true
	return false


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_time += delta
	if _high.is_empty():
		return
	var p: Vector3 = to_local(player.global_position) if is_instance_valid(player) else Vector3(0, 0, 33)
	_flow_t -= delta
	if _flow_t <= 0.0:
		_flow_t = 0.32
		_flood(p)
	_odd = 1 - _odd
	_bin()
	_strikes(delta, p)
	_shots()
	var close: float = 0.0
	var over: float = 0.0
	for i in MAX:
		match state[i]:
			OFF: continue
			PERCH: _set_clip(i, &"idle", 0.9)
			WALL: _wall(i, delta)
			HUNT:
				_hunt(i, delta, p)
				close += 1.0 / (4.0 + pos[i].distance_to(p))
			HOLD:
				_hold(i, delta)
				close += 1.0 / (4.0 + pos[i].distance_to(p))
			LEAP: _leap(i, delta)
			CLING: _set_clip(i, &"run" if i % 3 else &"air", 0.55)
			DOWN: _down(i, delta)
			FLY:
				_fly(i, delta, p)
				over += (1.0 + 0.04 * vel[i].length()) / (6.0 + pos[i].distance_to(p))
		var c: Vector2 = Flesh.clips[_clip[i]]
		_phase[i] = fmod(_phase[i] + delta * _rate[i] * _speed_of(i), c.y)
		_frame[i] = c.x + _phase[i] * Flesh.FPS
		_blend[i] = maxf(_blend[i] - delta * 6.0, 0.0)
		var lean: float = 0.0
		match state[i]:
			PERCH: lean = heed
			HUNT: lean = 1.0 if _clip[i] == &"ready" and i != mind else 0.0
			FLY: lean = 1.0 if watching and i != mind and vel[i].length_squared() < 6.0 else 0.0
		_tilt[i] = move_toward(_tilt[i], lean, delta * 1.7)
	_draw_all()
	_draw_trails(delta)
	var heard: float = linear_to_db(maxf(1.0 - hush, 0.0001))
	var want: float = linear_to_db(clampf(close * 0.32, 0.0001, 0.8)) - 2.0 + heard
	if want > -50.0 and not _feet.playing:
		_feet.play()
	# You hear the size of it, and how near.
	var air: float = linear_to_db(clampf(over * 0.16, 0.0001, 1.0)) - 4.5 + heard
	if air > -40.0 and not _wings.playing:
		_wings.play()
	_wings.volume_db = lerpf(_wings.volume_db, air, 1.0 - exp(-6.0 * delta))
	_wings.pitch_scale = lerpf(_wings.pitch_scale, 0.85 + 0.25 * haste, 1.0 - exp(-3.0 * delta))
	_feet.volume_db = lerpf(_feet.volume_db, want, 1.0 - exp(-4.0 * delta))
	_go_past(delta, p)


func _loop(path: String) -> AudioStreamPlayer:
	var st := load(path) as AudioStreamOggVorbis
	st.loop = true
	var one := AudioStreamPlayer.new()
	one.stream = st
	one.bus = &"Air"
	one.volume_db = -80.0
	add_child(one)
	return one


func _go_past(delta: float, p: Vector3) -> void:
	_pass_wait -= delta
	var idle: int = -1
	for n in PASSES:
		if _pass[n].playing:
			_pass[n].position = pos[_pass_of[n]]
		else:
			idle = n
	if _pass_wait > 0.0 or idle < 0 or hush > 0.5:
		return
	var ear: Vector3 = p + Vector3.UP * 1.6
	for i in MAX:
		# On its way in, and fast.
		if state[i] != FLY and state[i] != LEAP or i in _pass_of and _pass[_pass_of.find(i)].playing:
			continue
		var to: Vector3 = ear - pos[i]
		if to.length_squared() > PASS_NEAR * PASS_NEAR or vel[i].length_squared() < 100.0 or vel[i].dot(to) < 0.0:
			continue
		_pass_of[idle] = i
		_pass[idle].position = pos[i]
		_pass[idle].pitch_scale = randf_range(0.85, 1.15)
		_pass[idle].volume_db = randf_range(-7.0, -3.0)
		_pass[idle].play()
		_pass_wait = randf_range(0.14, 0.45)
		return


var _pace := PackedFloat32Array()
var _went := PackedVector3Array()

func _speed_of(i: int) -> float:
	if _pace.size() != MAX:
		_pace.resize(MAX)
		_pace.fill(1.0)
	return _pace[i]


func _set_clip(i: int, name_: StringName, pace: float = 1.0) -> void:
	_speed_of(i)
	_pace[i] = pace
	if _clip[i] == name_:
		return
	_old_frame[i] = _frame[i]
	_blend[i] = 1.0
	_clip[i] = name_
	_phase[i] = randf() * Flesh.clips[name_].y if name_ != &"crouch" else 0.0


func _bin() -> void:
	_head.fill(-1)
	for i in MAX:
		if state[i] == HUNT or state[i] == HOLD:
			var c: int = cell(pos[i])
			_next[i] = _head[c]
			_head[c] = i


func _apart(i: int) -> Vector3:
	var out := Vector3.ZERO
	var c: int = cell(pos[i])
	for d in [0, -1, 1, -NX, NX]:
		if c + d < 0 or c + d >= _head.size():
			continue
		var j: int = _head[c + d]
		while j >= 0:
			if j != i:
				var v: Vector3 = pos[i] - pos[j]
				v.y = 0.0
				var l: float = v.length_squared()
				if l < 1.0:
					out += v / (l + 0.05) if l > 0.0001 else Vector3(randf() - 0.5, 0, randf() - 0.5)
			j = _next[j]
	return out


func _hunt(i: int, delta: float, p: Vector3) -> void:
	var to: Vector3 = p - pos[i]
	to.y = 0.0
	var d: float = to.length()
	var s: float = _striking.get(i, -1.0)
	var want := Vector3.ZERO
	var face: Vector3 = to
	if s >= 0.0:
		if s < 0.5:
			_set_clip(i, &"crouch", 0.0)
			glow[i] = 1.0 + s * 3.2
		else:
			_set_clip(i, &"air", 1.0)
			want = vel[i].normalized() * 14.0 if s > 0.56 else (to / maxf(d, 0.1)) * 14.0
			face = want
	elif i == mind:
		# Keeps the others between itself and you.
		var ring: float = 13.0
		want = _downhill(pos[i]) * 5.5 if d > ring + 2.0 else (-to / maxf(d, 0.1)) * 6.0 if d < ring - 3.0 else Vector3(-to.z, 0, to.x) / maxf(d, 0.1) * 2.4
	else:
		# Its place and nowhere else; round the houses first if it has to.
		var there: Vector3 = slot[i] - pos[i]
		there.y = 0.0
		var steps: float = float(_flow[cell(pos[i])]) * CELL
		if d > 9.0 and there.length() > 6.0 and steps > d * 1.7 + 4.0:
			want = _downhill(pos[i]) * RUN_SPEED * 1.35
		else:
			want = (there * 4.0).limit_length(11.0)
	if i % 2 == _odd or s >= 0.0:
		want += _apart(i) * (0.9 if s < 0.0 else 0.0)
		_steer(i, want, delta * (2.0 if s < 0.0 else 1.0), 9.0 if s < 0.0 else 30.0)
	var was: Vector3 = pos[i]
	_travel(i, delta)
	# As fast as it really went: against a wall it stands, it does not run on the spot.
	var v := (pos[i] - was) / maxf(delta, 0.001)
	v.y = 0.0
	v = v.limit_length(16.0)
	if _went.size() != MAX:
		_went.resize(MAX)
	_went[i] = v if s >= 0.0 else _went[i].lerp(v, 1.0 - exp(-12.0 * delta))
	v = _went[i]
	if s < 0.0:
		var sp: float = v.length()
		if sp > 3.4:
			_set_clip(i, &"run", sp / 6.0)
			face = v
		elif sp > 0.5:
			_set_clip(i, &"walk", sp / 1.7)
		else:
			_set_clip(i, &"ready", 1.0)
	if face.length_squared() > 0.01:
		yaw[i] = lerp_angle(yaw[i], atan2(face.x, face.z), 1.0 - exp(-10.0 * delta))


## Head first, belly to the ground, and upright when it has arrived.
func _fly(i: int, delta: float, p: Vector3) -> void:
	t[i] += delta
	var want: Vector3 = ((goal[i] - pos[i]) * 4.5 * haste).limit_length(30.0 * haste)
	vel[i] = vel[i].lerp(want, 1.0 - exp(-7.0 * haste * delta))
	pos[i] += vel[i] * delta
	var y: Vector3 = (vel[i] + Vector3.UP * 3.0).normalized()
	var to: Vector3 = p - pos[i]
	to.y = 0.0
	var z: Vector3 = Vector3.DOWN * 0.8 + to.normalized() * 0.7
	z -= y * z.dot(y)
	if z.length_squared() > 0.01:
		z = z.normalized()
		var b := Basis(y.cross(z), y, z)
		pose[i].basis = pose[i].basis.orthonormalized().slerp(b, 1.0 - exp(-9.0 * delta))
	pose[i].origin = pos[i]
	_set_clip(i, &"air", 0.6)


func _steer(i: int, want: Vector3, delta: float, grip: float) -> void:
	vel[i] = vel[i].lerp(want, 1.0 - exp(-grip * delta))


func _travel(i: int, delta: float) -> void:
	var to: Vector3 = pos[i] + Vector3(vel[i].x, 0, vel[i].z) * delta
	if not is_open(to):
		# Slide along whatever it is.
		var a := Vector3(to.x, to.y, pos[i].z)
		var b := Vector3(pos[i].x, to.y, to.z)
		to = a if is_open(a) else b if is_open(b) else pos[i] if is_open(pos[i]) else pos[i] + (Vector3(0, 0, 14) - pos[i]).normalized() * delta * 4.0
	var h: float = height(to + Vector3(vel[i].x, 0, vel[i].z) * 0.12)
	to.y = move_toward(pos[i].y, h, delta * (9.0 if h > pos[i].y else 6.0))
	pos[i] = to


func _hold(i: int, delta: float) -> void:
	var to: Vector3 = goal[i] - pos[i]
	to.y = 0.0
	var d: float = to.length()
	if d > 0.12:
		var v: Vector3 = to / d * minf(goal_speed[i], d / maxf(delta, 0.001))
		vel[i] = v
		pos[i] += v * delta
		pos[i].y = move_toward(pos[i].y, height(pos[i]), delta * 9.0)
	else:
		vel[i] = Vector3.ZERO
		pos[i].y = move_toward(pos[i].y, height(pos[i]), delta * 9.0)
	if d > 0.3:
		if goal_speed[i] > 3.4:
			_set_clip(i, &"run", clampf(goal_speed[i] / 6.0, 0.6, 1.9))
		else:
			_set_clip(i, &"walk", goal_speed[i] / 1.7)
		yaw[i] = lerp_angle(yaw[i], atan2(to.x, to.z), 1.0 - exp(-14.0 * delta))
	else:
		_set_clip(i, &"idle", 1.0)
		yaw[i] = lerp_angle(yaw[i], goal_yaw[i], 1.0 - exp(-14.0 * delta))


func _wall(i: int, delta: float) -> void:
	var l: Dictionary = lanes[_lane[i]]
	var pts: PackedVector3Array = l["points"]
	var nrm: PackedVector3Array = l["normals"]
	t[i] += delta * vel[i].x
	vel[i].x += delta * 5.0
	var left: float = t[i]
	for k in range(1, pts.size()):
		var span: float = pts[k].distance_to(pts[k - 1])
		if left <= span:
			var f: float = left / maxf(span, 0.01)
			var ahead: Vector3 = (pts[k] - pts[k - 1]).normalized()
			var up: Vector3 = nrm[k - 1].lerp(nrm[k], f).normalized()
			up = (up - ahead * up.dot(ahead)).normalized()
			var b := Basis(up.cross(ahead), up, ahead)
			var was: Basis = pose[i].basis.orthonormalized() if t[i] > 0.3 else b
			pose[i] = Transform3D(was.slerp(b.orthonormalized(), 1.0 - exp(-16.0 * delta)), pts[k - 1].lerp(pts[k], f) - up * 0.3)
			pos[i] = pose[i].origin
			_set_clip(i, &"run", vel[i].x / 6.0)
			return
		left -= span
	state[i] = HUNT
	pos[i] = Vector3(pts[-1].x, 0.0, pts[-1].z)
	yaw[i] = atan2(l["out"].x, l["out"].z)
	vel[i] = l["out"] * 7.0
	landed.emit(i, pos[i])


func _leap(i: int, delta: float) -> void:
	t[i] += delta
	var f: float = minf(t[i] / _dur[i], 1.0)
	var was: Vector3 = pos[i]
	pos[i] = _from[i].lerp(goal[i], f) + Vector3.UP * 4.0 * _arc[i] * f * (1.0 - f)
	var go: Vector3 = pos[i] - was
	vel[i] = go / maxf(delta, 0.001)
	if Vector2(go.x, go.z).length_squared() > 0.0001:
		yaw[i] = lerp_angle(yaw[i], atan2(go.x, go.z), 1.0 - exp(-12.0 * delta))
	_set_clip(i, &"air", 1.0)
	if f >= 1.0:
		state[i] = HUNT
		vel[i] = Vector3.ZERO
		landed.emit(i, pos[i])


func _down(i: int, delta: float) -> void:
	t[i] += delta
	var floor_y: float = height(pos[i]) + 0.22
	if keep and heap != Vector3.INF:
		floor_y += 1.5 * maxf(1.0 - Vector2(pos[i].x - heap.x, pos[i].z - heap.z).length() / 4.5, 0.0) * fposmod(float(i) * 0.618, 1.0)
	if pos[i].y > floor_y or vel[i].y > 0.0:
		vel[i].y -= 20.0 * delta
		pos[i] += vel[i] * delta
		if pos[i].y <= floor_y:
			pos[i].y = floor_y
			vel[i] = Vector3(vel[i].x * 0.2, 0.0, vel[i].z * 0.2)
			_spin[i] = Vector3.ZERO
		var b: Basis = pose[i].basis.orthonormalized()
		if _spin[i].length_squared() > 0.001:
			b = Basis(_spin[i].normalized(), _spin[i].length() * delta) * b
		pose[i] = Transform3D(b, Vector3.ZERO)
	else:
		# Whichever way it was falling, flat.
		vel[i] = Vector3.ZERO
		var b: Basis = pose[i].basis.orthonormalized()
		var lie := Vector3(b.y.x, 0.0, b.y.z)
		lie = lie.normalized() if lie.length() > 0.05 else Vector3.RIGHT
		var face: Vector3 = Vector3.UP if b.z.y >= 0.0 else Vector3.DOWN
		pose[i].basis = b.slerp(Basis(lie.cross(face), lie, face), 1.0 - exp(-9.0 * delta))
	pose[i].origin = pos[i] - pose[i].basis.y * 0.95
	if t[i] > 2.2 and not keep:
		# Nothing of it is wasted: it burns away from the edges in, where it lies.
		glow[i] = -clampf((t[i] - 2.2) / 1.1, 0.001, 1.0)
		if t[i] > 3.3:
			state[i] = OFF
	# Limbs where they were: a stopped stride, not a curled-up one.
	_set_clip(i, &"hurt" if t[i] < 0.25 else &"walk", 0.0 if t[i] > 0.6 else 1.2)


# ---------------------------------------------------------------- hurting you
func _strikes(delta: float, p: Vector3) -> void:
	for i: int in _striking.keys():
		if state[i] != HUNT:
			_striking.erase(i)
			continue
		var s: float = _striking[i] + delta
		_striking[i] = s
		if s > 0.5 and s < 0.85 and absf(p.y - pos[i].y) < 1.5 and Vector2(p.x - pos[i].x, p.z - pos[i].z).length() < 1.15:
			_hurt(bite, (p - pos[i]).normalized() * 7.0)
			s = 0.85
			_striking[i] = s
		if s >= 0.92:
			glow[i] = 1.0
			_striking.erase(i)
	_strike_wait -= delta
	if not hunting or _strike_wait > 0.0 or _striking.size() >= strikers:
		return
	# All at once, from all sides.
	var from: float = randf() * TAU
	for k in strikers:
		var way := Vector3(sin(from), 0, cos(from)).rotated(Vector3.UP, TAU * float(k) / float(strikers))
		var best: int = -1
		var near: float = 6.6
		for i in MAX:
			if state[i] == HUNT and i != mind and not _striking.has(i):
				var off: Vector3 = pos[i] - p
				var d: float = off.length()
				d += (1.0 - off.dot(way) / maxf(d, 0.1)) * 2.5
				if d < near:
					near = d
					best = i
		if best >= 0:
			_striking[best] = 0.0
			_strike_wait = randf_range(1.2, 2.0) * Difficulty.rest()


func _hurt(amount: float, push: Vector3) -> void:
	if is_instance_valid(player):
		player.call(&"_apply_damage", amount, 0.6, 0.7, push)


# ---------------------------------------------------------------- hurting them
var worth: float = 1.0 ## what the one that has just landed counts for

func _on_node_added(n: Node) -> void:
	if n is CharacterBody3D and &"charge_hits" in n and n.get(&"player_owned") == true:
		_bullets.append([n, Vector3.INF, false])


func _shots() -> void:
	for k in range(_bullets.size() - 1, -1, -1):
		var b: Node3D = _bullets[k][0] if is_instance_valid(_bullets[k][0]) else null
		if b == null or not b.is_inside_tree() or b.name == &"BulletCache":
			_bullets.remove_at(k)
			continue
		var at: Vector3 = to_local(b.global_position)
		var was: Vector3 = _bullets[k][1]
		_bullets[k][1] = at
		var power: int = b.get(&"charge_hits")
		if b.get(&"hit") == true:
			# Went off against something solid; whoever is near enough still feels it.
			_bullets.remove_at(k)
			if power > 1:
				worth = b.call(&"worth")
				struck.emit(-1, at, power)
			continue
		if was == Vector3.INF:
			was = at
		var hit: int = _first_on(was, at, HIT_R + 0.08 * float(power))
		if hit >= 0 and hit != mind and _for_core(was, at):
			# That one was meant for the router. It goes through them, and there is less of it when it gets there.
			hit = -1
			_bullets[k][2] = true
		var bare: Vector3 = Geometry3D.get_closest_point_to_segment(core_at, was, at)
		if core_r > 0.0 and bare.distance_to(core_at) < core_r and (hit < 0 or chest(hit).distance_to(was) > bare.distance_to(was)):
			var through: bool = _bullets[k][2] or not core_bare
			_bullets.remove_at(k)
			b.set(&"hit", true)
			b.call(&"explode")
			Bite.say(0.5 if through else 1.0)
			if is_instance_valid(player):
				player.call(&"on_bullet_hit", null, b.global_position, false)
			worth = b.call(&"worth") * (THROUGH if through else 1.0)
			struck.emit(-2, core_at, power)
			continue
		if hit >= 0:
			_bullets.remove_at(k)
			b.global_position = to_global(chest(hit))
			b.set(&"hit", true)
			b.call(&"explode")
			if is_instance_valid(player):
				# Red for the one that matters. The rest are hardly anything.
				Bite.say(1.0 if hit == mind else 0.0)
				player.call(&"on_bullet_hit", null, b.global_position, hit == mind)
			worth = b.call(&"worth")
			struck.emit(hit, to_local(b.global_position), power)


## Where a line of sight meets the first of them. None of them are solid, so nobody else can say.
func aim_at(from: Vector3, to: Vector3) -> Vector3:
	var a: Vector3 = to_local(from)
	var b: Vector3 = to_local(to)
	var i: int = _first_on(a, b, HIT_R)
	if core_r > 0.0:
		# Near enough is on it, whoever is in the way.
		if Geometry3D.get_closest_point_to_segment(core_at, a, b).distance_to(core_at) < core_r + 1.1:
			return to_global(core_at)
	return Vector3.INF if i < 0 else to_global(Geometry3D.get_closest_point_to_segment(chest(i), a, b))


## Is this one on its way to the router.
func _for_core(was: Vector3, at: Vector3) -> bool:
	if core_r <= 0.0:
		return false
	var way: Vector3 = (at - was).normalized()
	return way != Vector3.ZERO and (core_at - was).dot(way) > 0.0 and Geometry3D.get_closest_point_to_segment(core_at, was, was + way * 90.0).distance_to(core_at) < core_r


func _first_on(a: Vector3, b: Vector3, reach: float) -> int:
	var seg: Vector3 = b - a
	var len2: float = maxf(seg.length_squared(), 0.0001)
	var best: int = -1
	var first: float = 2.0
	for i in MAX:
		if state[i] == OFF or state[i] == DOWN:
			continue
		var up: Vector3 = pose[i].basis.y if state[i] == CLING or state[i] == WALL or state[i] == FLY else Vector3.UP
		var mid: Vector3 = pos[i] + up * 0.95
		var f: float = clampf((mid - a).dot(seg) / len2, 0.0, 1.0)
		var off: Vector3 = a + seg * f - mid
		# The lit one is what you are aiming at, and it does not hold still.
		var r: float = reach + (0.55 if i == mind else 0.0)
		if off.length_squared() > 3.6:
			continue
		var tall: float = off.dot(up)
		if absf(tall) < 1.05 and (off - up * tall).length() < r and f < first:
			first = f
			best = i
	return best


# ---------------------------------------------------------------- red smoke
const TRAIL: int = 12
const TRAIL_STEP: float = 0.045
const HEX: Array[Vector2] = [Vector2(1, 0), Vector2(0.5, 0.866), Vector2(-0.5, 0.866), Vector2(-1, 0), Vector2(-0.5, -0.866), Vector2(0.5, -0.866), Vector2(1, 0)]
var _trail := PackedVector3Array()
var _trail_t: float = 0.0
var _trail_mesh := ArrayMesh.new()
var _trail_v := PackedVector3Array()
var _trail_c := PackedColorArray()


func _build_trails() -> void:
	_trail.resize(MAX * TRAIL)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.mesh = _trail_mesh
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-70, -4, -70), Vector3(140, 80, 150))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)


func _draw_trails(delta: float) -> void:
	_trail_t += delta
	var push: bool = _trail_t >= TRAIL_STEP
	if push:
		_trail_t = fmod(_trail_t, TRAIL_STEP)
	_trail_mesh.clear_surfaces()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye: Vector3 = to_local(cam.global_position)
	_trail_v.clear()
	_trail_c.clear()
	for i in range(0, MAX):
		if state[i] != FLY and state[i] != CLING:
			continue
		var o: int = i * TRAIL
		if push:
			for s in range(TRAIL - 1, 0, -1):
				_trail[o + s] = _trail[o + s - 1]
		_trail[o] = pos[i]
		# A lamp on each, so the shape reads from the street.
		var mid: Vector3 = pos[i] + pose[i].basis.y * 1.1
		var toward: Vector3 = (eye - mid).normalized()
		var rx: Vector3 = Vector3.UP.cross(toward).normalized()
		var ry: Vector3 = toward.cross(rx)
		var far: float = eye.distance_to(mid)
		if far > 7.0:
			var size: float = (0.18 + far * 0.010) * (0.6 + 0.5 * glow[i])
			var hot := Color(3.4, 0.30, 0.13, 0.85)
			mid += toward * 0.5
			for s in 6:
				_trail_v.append_array([mid, mid + (rx * HEX[s].x + ry * HEX[s].y) * size, mid + (rx * HEX[s + 1].x + ry * HEX[s + 1].y) * size])
				_trail_c.append_array([hot, Color(3.0, 0.1, 0.03, 0.0), Color(3.0, 0.1, 0.03, 0.0)])
		var fast: float = clampf((vel[i].length() - 3.0) / 9.0, 0.0, 1.0)
		if state[i] == CLING:
			fast *= 0.35 * smoothstep(5.0, 16.0, far) # a hundred of these at once, and right in his face
		else:
			fast *= smoothstep(3.0, 13.0, far)
		if fast <= 0.0:
			continue
		var side: Vector3 = (_trail[o] - _trail[o + 3]).cross(eye - pos[i]).normalized() * 0.11
		for s in range(0, TRAIL - 1):
			var f: float = 1.0 - float(s) / float(TRAIL - 1)
			var g: float = 1.0 - float(s + 1) / float(TRAIL - 1)
			var c := Color(2.2, 0.16, 0.06, 0.55 * fast * f * f)
			var d := Color(2.2, 0.16, 0.06, 0.55 * fast * g * g)
			var a: Vector3 = _trail[o + s]
			var b: Vector3 = _trail[o + s + 1]
			_trail_v.append_array([a - side, a + side, b + side, a - side, b + side, b - side])
			_trail_c.append_array([c, c, d, c, d, d])
	if _trail_v.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _trail_v
	arrays[Mesh.ARRAY_COLOR] = _trail_c
	_trail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


# ---------------------------------------------------------------- drawing
func _draw_all() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = to_local(cam.global_position) if cam != null else Vector3.ZERO
	var look: Vector3 = -cam.global_basis.z if cam != null else Vector3.FORWARD
	var n: int = 0
	var f: int = 0
	var h: int = 0
	# The good body goes to whoever is nearest, not to whoever is first in the table.
	var first: Array = []
	for i in MAX:
		if state[i] != OFF:
			var away: float = eye.distance_squared_to(pos[i])
			if away < NEAR * NEAR:
				first.append([away, i])
	if first.size() > NEAR_MAX:
		first.sort()
	var good: Dictionary = {}
	for a: Array in first.slice(0, NEAR_MAX):
		good[a[1]] = true
	for i in MAX:
		var st: int = state[i]
		if st == OFF:
			continue
		var whole: bool = st == WALL or st == CLING or st == DOWN or st == FLY
		var at: Vector3 = pose[i].origin if whole else pos[i]
		var d: Vector3 = at - eye
		var dist: float = d.length_squared()
		if dist < SHADOW * SHADOW and h < SHADOW_MAX:
			_write(_buf_shade, h * 16, i, whole, at)
			h += 1
		if dist > 200.0 and d.dot(look) < 0.0:
			continue
		var close: bool = good.has(i)
		var o: int = (n if close else f) * 16
		if close:
			n += 1
			_write(_buf_near, o, i, whole, at)
		else:
			f += 1
			_write(_buf_far, o, i, whole, at)
	_near.visible_instance_count = n
	_far.visible_instance_count = f
	_shade.visible_instance_count = h
	if h > 0:
		_shade.buffer = _buf_shade
	if n > 0:
		_near.buffer = _buf_near
	if f > 0:
		_far.buffer = _buf_far


func _write(buf: PackedFloat32Array, o: int, i: int, whole: bool, at: Vector3) -> void:
	if whole:
		var b: Basis = pose[i].basis
		buf[o] = b.x.x
		buf[o + 1] = b.y.x
		buf[o + 2] = b.z.x
		buf[o + 4] = b.x.y
		buf[o + 5] = b.y.y
		buf[o + 6] = b.z.y
		buf[o + 8] = b.x.z
		buf[o + 9] = b.y.z
		buf[o + 10] = b.z.z
	else:
		var c: float = cos(yaw[i])
		var s: float = sin(yaw[i])
		buf[o] = c
		buf[o + 1] = 0.0
		buf[o + 2] = s
		buf[o + 4] = 0.0
		buf[o + 5] = 1.0
		buf[o + 6] = 0.0
		buf[o + 8] = -s
		buf[o + 9] = 0.0
		buf[o + 10] = c
	buf[o + 3] = at.x
	buf[o + 7] = at.y
	buf[o + 11] = at.z
	buf[o + 12] = _frame[i]
	buf[o + 13] = _old_frame[i]
	buf[o + 14] = _blend[i] + 2.0 * roundf(smoothstep(0.0, 1.0, _tilt[i]) * 40.0)
	buf[o + 15] = glow[i]
