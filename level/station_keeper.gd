extends Node3D
## Looks after the old research station while the player crosses it: the light it
## needs without bounce lighting, the red road the copied weights left on the
## floor (which is also the way to the reactor), the bulkheads that close off
## its loose ends, and getting anyone who falls back up to where they were.
## Coordinates are the station's own; the node sits at the station's offset.

const Trail = preload("res://effects_shared/weight_trail.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Talk = preload("res://audio/talk.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const ViewQuality = preload("res://effects_shared/view_quality.gd")
## All of it, back to back: a run to the light takes thirty seconds, this seventeen.
const LINES: Array = [&"swarm_station", &"unit07_station_go"]

## Everything outside the reactor pit lives above this. Lower is a fall.
const DECK: float = -7.4
const REACTOR_RADIUS: float = 34.5
const REACTOR_FLOOR: float = -9.0 ## nothing down there any more: it counts as a fall
const Ride = preload("res://level/ride.gd")
const BRIDGE := Vector3(0.956305, 0.0, 0.292372) ## out from the light, along the bridge
const DOCK: float = 24.2 ## where the last sled is waiting
const RAIL := Vector3(61.1, -1.2, 74.35) ## the road goes over the deck's closed rail here
const SETTLE: float = 0.35 ## seconds on solid ground before a spot counts as safe
const FADE: float = 0.22

## The way through, as angle and radius round the ring, then straight in.
const START := Vector3(64.8, -1.0, 78.8)
const FAR: float = 96.0
const EDGE: float = 20.5 ## the balcony ends this far from the light
const LIGHT := Vector3(0.0, -3.6, 0.0)
const DUSK := Color(0.47, 0.50, 0.58)
const DAY := Color(0.60, 0.64, 0.70)

var _player: CharacterBody3D
var _env: Environment
var _safe: Vector3 = Vector3.ZERO
var _steady: float = 0.0
var _rescuing: bool = false
var _wedged: float = 0.0 ## seconds of trying to move and not moving
var _was_at := Vector3.ZERO
var _lines: Array[MeshInstance3D] = []
var _front: float = 0.0
var _path := PackedVector3Array()
var _fade: ColorRect
var _hint: Label
var _at_rail: float = 0.0 ## seconds spent up against the rail
var _road := PackedFloat32Array() ## metres walked at each point of _path
var _along: float = 0.0 ## how far down the road the player has got, in metres
var _daylight: float = 0.0
var _since: float = 0.0
var _talk: Talk
var _far_was: float = 0.0
var _core_lamp: OmniLight3D
var _sled: Node3D
var _dock_lamp: SpotLight3D
var _signs: Array[Label3D] = []


func setup(env: Environment) -> void:
	_env = env
	_grade()
	_build_lights()
	_build_bulkheads()
	_talk = Talk.new()
	add_child(_talk)
	preload("res://audio/room_air.gd").add(self, "res://audio/sfx/station_air.ogg", -5.0)
	var layer := CanvasLayer.new()
	layer.layer = 125
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	_hint = Label.new()
	_hint.add_theme_font_size_override(&"font_size", 34)
	_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_hint.add_theme_constant_override(&"outline_size", 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.80
	_hint.anchor_bottom = 0.80
	_hint.modulate.a = 0.0
	layer.add_child(_hint)


func start(player: Node3D) -> void:
	_player = player as CharacterBody3D
	_safe = START + Vector3.UP * 0.4
	_front = 0.0
	_rescuing = false
	_since = 0.0
	if _player != null:
		_player.call(&"revive", 3.0)
		# Arrive looking down the road, not wherever you happened to be looking.
		var pad: Node = _player.get(&"player_input")
		var was: Variant = pad.get(&"lock_point")
		pad.set(&"scripted", true)
		pad.set(&"lock_point", to_global(Vector3(52.0, -2.0, 63.0)))
		for i in 90:
			pad.call(&"_track_lock_camera", 1.0 / 60.0)
		pad.set(&"lock_point", was)
		pad.set(&"scripted", false)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	ViewQuality.begin(get_window(), 0.5, self)
	_see(FAR)
	_talk.cut_to(LINES)
	if _lines.is_empty():
		# The station's floors only exist to rays once physics has seen them.
		await get_tree().physics_frame
		await get_tree().physics_frame
		_build_trail()
		_build_signs()


func stop() -> void:
	visible = false
	ViewQuality.end(get_window(), self)
	_see(0.0)
	_talk.hush()
	_fade.color.a = 0.0
	process_mode = Node.PROCESS_MODE_DISABLED


## How far the player's camera draws; 0 puts it back.
func _see(far: float) -> void:
	if not is_instance_valid(_player):
		return
	var cam := _player.get(&"player_input").get(&"camera_camera") as Camera3D
	if cam == null:
		return
	if _far_was == 0.0:
		_far_was = cam.far
	cam.far = far if far > 0.0 else _far_was


## The red is what they brought with them: the road, their lamps, their eyes. The
## place itself is cold steel, so there is something for the red to show up on.
func _grade() -> void:
	if _env == null:
		return
	_env.ambient_light_color = DUSK
	_env.ambient_light_energy = 1.6
	_env.adjustment_saturation = 1.06
	(load("res://effects_shared/look.gd") as Script).call(&"dress", _env, &"station")
	_env.tonemap_agx_contrast = 1.18
	# Dark haze, complete just before FAR: nothing past it has to be drawn.
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 30.0
	_env.fog_depth_end = FAR - 4.0
	_env.fog_depth_curve = 1.2
	_env.fog_density = 1.0
	_env.fog_light_color = Color(0.03, 0.038, 0.054)
	_env.fog_sky_affect = 1.0
	_env.ssao_enabled = false


# ---------------------------------------------------------------- falling
func _physics_process(delta: float) -> void:
	_front += delta * 26.0
	if _front < 260.0:
		for line in _lines:
			Trail.light(line, _front, 0.7)
	if _rescuing or not is_instance_valid(_player):
		return
	if _player.get(&"_dead") == true:
		_fallen()
		return
	_story(delta)
	var p: Vector3 = to_local(_player.global_position)
	_over_the_rail(p, delta)
	if _is_fall(p):
		_rescue()
		return
	if _is_wedged(p, delta):
		_rescue()
		return
	# Only where he can walk: not from the bottom of a gap.
	if _player.is_on_floor() and p.y > DECK and Vector2(_player.velocity.x, _player.velocity.z).length() > 1.0 and _is_solid(p):
		_steady += delta
		if _steady > SETTLE:
			_steady = 0.0
			_safe = p
	else:
		_steady = 0.0


## The road runs into a rail, and over it. Said only to somebody who has stopped there.
func _over_the_rail(p: Vector3, delta: float) -> void:
	var near: bool = p.y > RAIL.y - 1.5 and Vector2(p.x - RAIL.x, p.z - RAIL.z).length() < 4.0
	_at_rail = _at_rail + delta if near else 0.0
	if near:
		_hint.text = "%s     JUMP" % (Comfort.named("jump") if Comfort.pad else "SPACE")
	_hint.modulate.a = move_toward(_hint.modulate.a, 0.9 if _at_rail > 0.5 else 0.0, delta * 3.0)


static func _is_fall(p: Vector3) -> bool:
	return p.y < (REACTOR_FLOOR if Vector2(p.x, p.z).length() < REACTOR_RADIUS else DECK)


## Down between a wall and a crate, where there is floor but no way out of it.
func _is_wedged(p: Vector3, delta: float) -> bool:
	var tries: bool = (_player.get(&"player_input").get(&"motion") as Vector2).length() > 0.3
	if Vector2(p.x - _was_at.x, p.z - _was_at.z).length() > 0.15:
		_was_at = p
		_wedged = 0.0
	elif tries:
		_wedged += delta
	if _wedged < 1.0:
		return false
	_wedged = 0.4 # not every frame
	for i in 8:
		if not _player.test_move(_player.global_transform, Vector3(0.45, 0.0, 0.0).rotated(Vector3.UP, i * PI / 4.0)):
			return false
	return true


## Floor on every side, so nobody is put back on an edge.
func _is_solid(p: Vector3) -> bool:
	for d: Vector3 in [Vector3(1.3, 0, 0), Vector3(-1.3, 0, 0), Vector3(0, 0, 1.3), Vector3(0, 0, -1.3)]:
		if _floor(p + d + Vector3.UP * 0.9, 1.9).is_empty():
			return false
	return true


func _floor(from: Vector3, depth: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(to_global(from), to_global(from + Vector3.DOWN * depth), 1)
	if is_instance_valid(_player):
		q.exclude = [_player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _rescue() -> void:
	_rescuing = true
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"play_sfx", &"whoosh", -10.0, 0.8)
	var tw := create_tween()
	tw.tween_property(_fade, ^"color:a", 1.0, FADE)
	tw.tween_callback(_put_back)
	tw.tween_interval(0.08)
	tw.tween_property(_fade, ^"color:a", 0.0, FADE * 1.6)


func _put_back() -> void:
	_rescuing = false
	_steady = 0.0
	_wedged = 0.0
	if not is_instance_valid(_player):
		return
	_player.global_position = to_global(_safe + Vector3.UP * 0.15)
	_player.velocity = Vector3.ZERO
	_player.set(&"_knockback_velocity", Vector3.ZERO)
	_player.call(&"set_respawn_position", _player.global_position)
	_player.reset_physics_interpolation()


## Killed here, you get up here. The hall is behind you.
func _fallen() -> void:
	_rescuing = true
	var label: Label = _player.get(&"_death_label")
	if label != null:
		label.text = "PACE OFFLINE\nREBOOTING"
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(_fade, ^"color:a", 1.0, 0.45)
	tw.tween_callback(func() -> void:
		_put_back()
		if is_instance_valid(_player):
			_player.call(&"revive", 3.0)
		get_tree().call_group(&"rogue_patrol", &"hold_fire", 4.0))
	tw.tween_interval(0.25)
	tw.tween_property(_fade, ^"color:a", 0.0, 0.6)


# ---------------------------------------------------------------- the story
## Between the hall and the city: whose place this was, whose it is now, and
## who is still on the other side of the light.
func _story(delta: float) -> void:
	_since += delta
	if _path.is_empty():
		return
	var p: Vector3 = to_local(_player.global_position)
	var best: float = INF
	for i in _path.size():
		var d: float = p.distance_squared_to(_path[i])
		if d < best:
			best = d
			_along = _road[i]
	var k: float = _along / _road[-1]
	# Out of the red and into the day.
	_daylight = move_toward(_daylight, smoothstep(0.42, 0.95, k), delta * 0.35)
	if _env != null:
		_env.ambient_light_color = DUSK.lerp(DAY, _daylight)
		_env.ambient_light_energy = lerpf(1.6, 1.8, _daylight)
	_core_lamp.light_color = Color(1.0, 0.52, 0.20).lerp(Color(1.0, 0.95, 0.86), _daylight)
	_core_lamp.light_energy = lerpf(6.0, 10.0, _daylight)
	var blink: float = 0.68 + 0.32 * signf(sin(_since * 5.0))
	for s in _signs:
		s.modulate.a = blink


## What they have, and what they want next. Hung over the road.
func _build_signs() -> void:
	_sign(Vector3(59.6, 0.75, 72.4), START, 0.72)
	_sign(Vector3(60.0, 0.6, 18.4), Vector3(84.0, -4.0, 25.7), 1.15)


func _sign(at: Vector3, seen_from: Vector3, size: float) -> void:
	var board := Node3D.new()
	board.position = at
	board.rotation.y = atan2(seen_from.x - at.x, seen_from.z - at.z)
	board.scale = Vector3.ONE * size * 0.9
	add_child(board)
	# Something dark behind the words, or the beams at the back of the hall run through them.
	var back := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(9.8, 2.9, 0.10)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.012, 0.012, 0.015)
	paint.roughness = 0.7
	slab.material = paint
	back.mesh = slab
	back.position = Vector3(0, 0, -0.09)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# It goes after the words, never before them.
	back.visibility_range_begin = 9.0 * size
	back.visibility_range_begin_margin = 1.5
	back.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	board.add_child(back)
	var red := Color(1.0, 0.12, 0.07)
	var rows: Array = [["DATA HALL", "TAKEN", red], ["STATION", "TAKEN", red], ["CITY / 2 MILLION PEOPLE", "NEXT", Color(1.0, 0.93, 0.86)]]
	for i in rows.size():
		var y: float = 0.8 - 0.8 * float(i)
		_text(board, rows[i][0], Vector3(-4.3, y, 0.0), HORIZONTAL_ALIGNMENT_LEFT, rows[i][2])
		var state := _text(board, rows[i][1], Vector3(4.3, y, 0.0), HORIZONTAL_ALIGNMENT_RIGHT, rows[i][2])
		if i == 2:
			_signs.append(state)


func _text(on: Node3D, words: String, at: Vector3, side: HorizontalAlignment, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font = ThinBar.lettering()
	l.font_size = 72
	l.pixel_size = 0.0066
	l.outline_size = 0
	l.horizontal_alignment = side
	l.modulate = color
	l.position = at
	l.double_sided = false
	# Nobody wants to look at the back of a letter from inside it.
	l.visibility_range_begin = 9.0 * on.scale.x + 2.0
	l.visibility_range_begin_margin = 1.5
	l.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	on.add_child(l)
	return l


# ---------------------------------------------------------------- the road
## Off the edge, past the light on one side of it, and away up into the dark.
static func _rail(s: float, y: float) -> Vector3:
	var side := Vector3(-BRIDGE.z, 0, BRIDGE.x)
	return BRIDGE * (EDGE - s) + side * (0.030 * s * s) + Vector3.UP * (y + 0.004 * s * s)


func _dock(y: float) -> void:
	_sled = Ride.sled()
	add_child(_sled)
	_sled.position = Vector3(BRIDGE.x * DOCK, y, BRIDGE.z * DOCK)
	_sled.rotation.y = atan2(BRIDGE.x, BRIDGE.z)
	var steel := Ride._steel(Color(0.36, 0.37, 0.39), 0.35)
	for side: float in [-1.22, 1.22]:
		for k in 26:
			var a: Vector3 = _rail(-6.5 + 1.6 * float(k) if k > 4 else 1.3 * float(k) - 6.5, y)
			var b: Vector3 = _rail(-6.5 + 1.6 * float(k + 1) if k > 3 else 1.3 * float(k + 1) - 6.5, y)
			if k * 1.3 < 6.5:
				a = BRIDGE * (EDGE + 6.5 - 1.3 * float(k)) + Vector3.UP * y
				b = BRIDGE * (EDGE + 6.5 - 1.3 * float(k + 1)) + Vector3.UP * y
			var d: Vector3 = b - a
			if d.length() < 0.05:
				continue
			var out: Vector3 = d.normalized().cross(Vector3.UP) * side
			var bar: MeshInstance3D = Ride._box(self, Vector3(0.14, 0.12, d.length() + 0.06), (a + b) * 0.5 + out + Vector3.UP * 0.03, steel)
			bar.basis = Basis.looking_at(d.normalized(), Vector3.UP)
	_dock_lamp = SpotLight3D.new()
	_dock_lamp.light_color = Color(1.0, 0.72, 0.44)
	_dock_lamp.light_energy = 9.0
	_dock_lamp.spot_range = 9.0
	_dock_lamp.spot_angle = 32.0
	_dock_lamp.position = _sled.position + Vector3.UP * 6.5
	_dock_lamp.rotation.x = -PI * 0.5
	add_child(_dock_lamp)
	_sign(_sled.position + Vector3.UP * 3.4 - BRIDGE * 2.0, _sled.position + BRIDGE * 14.0 + Vector3.UP * 2.0, 0.6)


## Stood on it.
func is_aboard(at: Vector3) -> bool:
	if _sled == null:
		return false
	var p: Vector3 = _sled.global_transform.affine_inverse() * at
	return absf(p.x) < 1.15 and absf(p.z) < 2.2 and p.y > -0.4 and p.y < 3.0


## Clamps off, and it goes: him on the back of it, getting small.
func depart(film: Node3D, rider: Node3D) -> void:
	_talk.hush()
	var at: Vector3 = _sled.position
	Ride.board(_sled, rider)
	var side := Vector3(-BRIDGE.z, 0, BRIDGE.x)
	film.call(&"cut", at - side * 3.0 + BRIDGE * 2.2 + Vector3.UP * 1.9, at - BRIDGE * 0.8 + Vector3.UP * 1.35, 46.0, 3.0, at - side * 2.2 + BRIDGE * 1.4 + Vector3.UP * 1.9, at - BRIDGE * 11.0 + side * 2.0 + Vector3.UP * 1.0)
	var y: float = at.y
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_method(func(s: float) -> void:
		var here: Vector3 = _rail(s, y)
		var there: Vector3 = _rail(s + 0.5, y)
		_sled.position = here
		_sled.basis = Basis.looking_at((there - here).normalized(), Vector3.UP), EDGE - DOCK, 40.0, 2.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


func _build_trail() -> void:
	var way: Array[Vector3] = []
	# Off the arrival deck, down onto the ring road, round it, over the bridge.
	var a0: float = atan2(START.z, START.x)
	var a1: float = atan2(0.292372, 0.956305) # the bridge's own bearing
	for k in 9:
		var r: float = lerpf(101.0, 87.0, float(k) / 8.0)
		way.append(Vector3(cos(a0) * r, -0.6 if r > 94.5 else -5.6, sin(a0) * r))
	for k in range(1, 40):
		var a: float = lerpf(a0, a1, float(k) / 39.0)
		way.append(Vector3(cos(a) * 87.0, -5.6, sin(a) * 87.0))
	for k in range(1, 33):
		var r: float = lerpf(87.0, EDGE, float(k) / 32.0)
		way.append(Vector3(cos(a1) * r, -5.6, sin(a1) * r))
	var path := PackedVector3Array()
	for w in way:
		var hit: Dictionary = _floor(w + Vector3.UP * 1.1, 9.0)
		var y: float = to_local(hit["position"]).y if not hit.is_empty() else w.y
		var at := Vector3(w.x, y + 0.05, w.z)
		if path.size() > 0 and absf(at.y - path[-1].y) > 0.4:
			# Straight down the edge rather than across the gap.
			path.append(Vector3(at.x, path[-1].y, at.z))
		path.append(at)
	# Past the balcony it goes the way the sleds went.
	var last: Vector3 = path[-1]
	for k in range(1, 22):
		path.append(_rail(float(k) * 1.4, last.y))
	# The last step of the path is the lip of the balcony; the sled stands on the floor behind it.
	var under: Dictionary = _floor(BRIDGE * DOCK + Vector3.UP * (last.y + 2.0), 4.0)
	_dock(to_local(under["position"]).y + 0.03 if not under.is_empty() else last.y)
	_path = path
	_road = PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		_road.append(_road[-1] + path[i].distance_to(path[i - 1]))
	for i in 3:
		var line := Trail.build(path, 0.5, (float(i) - 1.0) * 0.42, float(i) * 0.41)
		add_child(line)
		Trail.light(line, 0.0)
		_lines.append(line)


# ---------------------------------------------------------------- light
func _build_lights() -> void:
	# Round the ring road: work lamps, warm and cold by turns.
	for i in 7:
		var a: float = deg_to_rad(-86.0 + 28.6 * float(i))
		_lamp(Vector3(cos(a) * 86.0, 0.2, sin(a) * 86.0), Color(1.0, 0.76, 0.52) if i % 2 == 0 else Color(0.56, 0.80, 1.0), 5.0, 27.0)
	# The bridge, and the balcony at the end of it.
	_lamp(Vector3(66.0, -2.4, 17.6), Color(1.0, 0.72, 0.46), 2.4, 16.0)
	_lamp(Vector3(50.0, -2.4, 13.4), Color(1.0, 0.30, 0.18), 2.6, 16.0)
	_lamp(Vector3(33.0, -1.5, 8.8), Color(0.56, 0.86, 1.0), 2.2, 17.0)
	# The reactor hall: the core's own glow, and cold light up from the trench.
	_core_lamp = _lamp(Vector3(0.0, 2.6, 0.0), Color(1.0, 0.52, 0.20), 7.0, 40.0)
	for i in 3:
		var a: float = deg_to_rad(77.0 + 120.0 * float(i))
		_lamp(Vector3(cos(a) * 24.0, -9.0, sin(a) * 24.0), Color(0.30, 0.86, 0.84), 3.6, 22.0)
	# The shut doors at either end.
	_lamp(Vector3(5.0, -1.5, 90.0), Color(1.0, 0.24, 0.14), 3.0, 20.0)
	_lamp(Vector3(-4.0, -1.5, -90.0), Color(1.0, 0.24, 0.14), 3.0, 20.0)


func _lamp(at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.1
	l.light_specular = 0.35
	l.distance_fade_enabled = true
	l.distance_fade_begin = 36.0
	l.distance_fade_length = 12.0
	add_child(l)
	return l


# ---------------------------------------------------------------- closed off
## The ring stops short at both ends, over nothing. Heavy doors, shut.
func _build_bulkheads() -> void:
	_bulkhead(Vector3(-3.6, 0.0, 100.0), 0.0)
	_bulkhead(Vector3(-12.6, 0.0, -100.0), 0.0)


func _bulkhead(at: Vector3, turn: float) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.y = turn
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 40.0, 52.0)
	shape.shape = box
	body.add_child(shape)
	var steel: Material = load("res://level/geometry/models/tile_rivet_panels.tres")
	var dark: Material = load("res://level/geometry/models/tile_painted_gun_metal.tres")
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.6, 0.10, 0.05)
	_slab(body, Vector3(1.0, 26.0, 50.0), Vector3(0.0, 2.0, 0.0), dark)
	for k in 7:
		var z: float = -21.0 + 7.0 * float(k)
		_slab(body, Vector3(0.7, 26.0, 1.1), Vector3(0.75, 2.0, z), steel)
		if k < 6:
			for y: float in [-3.4, 1.4]:
				_slab(body, Vector3(0.1, 0.12, 4.6), Vector3(0.62, y, z + 3.5), glow)
	for y: float in [-2.4, 2.4]:
		_slab(body, Vector3(0.9, 0.9, 50.0), Vector3(0.8, y, 0.0), steel)


func _slab(on: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(mi)
