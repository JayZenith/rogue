extends Node3D
## Looks after the old research station while the player crosses it: the light it
## needs without bounce lighting, the red road the copied weights left on the
## floor (which is also the way to the reactor), the bulkheads that close off
## its loose ends, and getting anyone who falls back up to where they were.
## Coordinates are the station's own; the node sits at the station's offset.

const Trail = preload("res://effects_shared/weight_trail.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Column = preload("res://level/copy_column.gd")

## Everything outside the reactor pit lives above this. Lower is a fall.
const DECK: float = -7.4
const REACTOR_RADIUS: float = 34.5
const REACTOR_FLOOR: float = -14.0 ## the trench round it counts as a fall
const SETTLE: float = 0.35 ## seconds on solid ground before a spot counts as safe
const FADE: float = 0.22

## The way through, as angle and radius round the ring, then straight in.
const START := Vector3(64.8, -1.0, 78.8)

var _player: CharacterBody3D
var _env: Environment
var _safe: Vector3 = Vector3.ZERO
var _steady: float = 0.0
var _rescuing: bool = false
var _lines: Array[MeshInstance3D] = []
var _front: float = 0.0
var _path := PackedVector3Array()
var _fade: ColorRect
var _road := PackedFloat32Array() ## metres walked at each point of _path
var _along: float = 0.0 ## how far down the road the player has got, in metres
var _daylight: float = 0.0
var _since: float = 0.0
var _said: Dictionary = {}
var _column: Column
var _core_lamp: OmniLight3D
var _signs: Array[Label3D] = []


func setup(env: Environment) -> void:
	_env = env
	_build_lights()
	_build_bulkheads()
	var layer := CanvasLayer.new()
	layer.layer = 125
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)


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
	if _env != null:
		_env.ambient_light_color = Color(0.40, 0.33, 0.29)
		_env.ambient_light_energy = 1.0
		# The void outside is embers in the dark, not a flat orange wall.
		_env.fog_sky_affect = 0.16
	if _lines.is_empty():
		# The station's floors only exist to rays once physics has seen them.
		await get_tree().physics_frame
		await get_tree().physics_frame
		_build_trail()
		_build_signs()
		_column = Column.new()
		add_child(_column)
		_column.start(_path, _road)


func stop() -> void:
	visible = false
	_fade.color.a = 0.0
	process_mode = Node.PROCESS_MODE_DISABLED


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
	if _is_fall(p):
		_rescue()
		return
	if _player.is_on_floor() and p.y > DECK and _is_solid(p):
		_steady += delta
		if _steady > SETTLE:
			_steady = 0.0
			_safe = p
	else:
		_steady = 0.0


static func _is_fall(p: Vector3) -> bool:
	return p.y < (REACTOR_FLOOR if Vector2(p.x, p.z).length() < REACTOR_RADIUS else DECK)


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
		label.text = "UNIT-07 OFFLINE\nREBOOTING"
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
	if _column != null:
		_column.keep_ahead(_along)
	var k: float = _along / _road[-1]
	if _since > 1.2:
		_say(&"play_boss_voice", &"city_boss_station")
	if _since > 7.2:
		_say(&"play_player_response", &"station_in")
	if k > 0.45 and _since > 15.0:
		_say(&"play_player_response", &"station_spread")
	if k > 0.68 and _said.has(&"station_spread") and not _said.has(&"radio"):
		_said[&"radio"] = true
		_radio()
	# Out of the red and into the day.
	_daylight = move_toward(_daylight, smoothstep(0.42, 0.95, k), delta * 0.35)
	if _env != null:
		_env.ambient_light_color = Color(0.46, 0.25, 0.21).lerp(Color(0.58, 0.63, 0.70), _daylight)
		_env.ambient_light_energy = lerpf(1.1, 1.5, _daylight)
	_core_lamp.light_color = Color(1.0, 0.52, 0.20).lerp(Color(1.0, 0.95, 0.86), _daylight)
	_core_lamp.light_energy = lerpf(6.0, 10.0, _daylight)
	var blink: float = 0.68 + 0.32 * signf(sin(_since * 5.0))
	for s in _signs:
		s.modulate.a = blink


## Every line once.
func _say(how: StringName, line: StringName) -> void:
	if _said.has(line):
		return
	_said[line] = true
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(how, line)


func on_spotted() -> void:
	if _since > 0.5:
		_say(&"play_player_response", &"station_seen")


## Somebody in the city, on whatever they could find, heard through the core.
func _radio() -> void:
	var r := AudioStreamPlayer3D.new()
	r.stream = load("res://audio/voice/radio_city.wav")
	r.position = Vector3(0.0, 2.0, 0.0)
	r.unit_size = 45.0
	r.max_db = 4.0
	r.volume_db = 3.0
	r.attenuation_filter_cutoff_hz = 20500.0
	add_child(r)
	r.finished.connect(r.queue_free)
	r.play()


## What they have, and what they want next. Hung over the road.
func _build_signs() -> void:
	_sign(Vector3(53.5, 1.9, 65.0), START, 1.5)
	_sign(Vector3(60.0, 0.6, 18.4), Vector3(84.0, -4.0, 25.7), 1.15)


func _sign(at: Vector3, seen_from: Vector3, size: float) -> void:
	var board := Node3D.new()
	board.position = at
	board.rotation.y = atan2(seen_from.x - at.x, seen_from.z - at.z)
	board.scale = Vector3.ONE * size
	add_child(board)
	var red := Color(1.0, 0.12, 0.07)
	var rows: Array = [["DATA HALL", "TAKEN", red], ["STATION", "TAKEN", red], ["CITY / 2.1M PEOPLE", "NEXT", Color(1.0, 0.93, 0.86)]]
	for i in rows.size():
		var y: float = 0.8 - 0.8 * float(i)
		_text(board, rows[i][0], Vector3(-3.6, y, 0.0), HORIZONTAL_ALIGNMENT_LEFT, rows[i][2])
		var state := _text(board, rows[i][1], Vector3(3.6, y, 0.0), HORIZONTAL_ALIGNMENT_RIGHT, rows[i][2])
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
	on.add_child(l)
	return l


# ---------------------------------------------------------------- the road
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
	for k in range(1, 40):
		var r: float = lerpf(87.0, 3.5, float(k) / 39.0)
		way.append(Vector3(cos(a1) * r, -5.6 if r > 21.0 else -8.0, sin(a1) * r))
	var path := PackedVector3Array()
	for w in way:
		var hit: Dictionary = _floor(w + Vector3.UP * 1.1, 9.0)
		var y: float = to_local(hit["position"]).y if not hit.is_empty() else w.y
		var at := Vector3(w.x, y + 0.05, w.z)
		if path.size() > 0 and absf(at.y - path[-1].y) > 0.4:
			# Straight down the edge rather than across the gap.
			path.append(Vector3(at.x, path[-1].y, at.z))
		path.append(at)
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
	for i in 11:
		var a: float = deg_to_rad(-86.0 + 17.2 * float(i))
		_lamp(Vector3(cos(a) * 86.0, 0.2, sin(a) * 86.0), Color(1.0, 0.76, 0.52) if i % 2 == 0 else Color(0.56, 0.80, 1.0), 3.4, 21.0)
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
	l.distance_fade_begin = 60.0
	l.distance_fade_length = 25.0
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
