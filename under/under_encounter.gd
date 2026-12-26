extends Node3D
## The turning point. They are not hiding, they are being kept: fed, lit, locked
## in. What keeps them is made of him, so alone he cannot touch it.
## He slows down until they can follow (pace). They hear what he cannot, and he
## does what they cannot (raise). Only then does he ask, because only now can
## they answer (decide). In that order, because it is the order.

signal go_down()

const Comfort = preload("res://effects_shared/comfort.gd")
const Difficulty = preload("res://player/difficulty.gd")
const Station = preload("res://under/deep_station.gd")
const Film = preload("res://city/swarm_film.gd")
const Talk = preload("res://audio/talk.gd")
const Human = preload("res://city/city_human.gd")
const Keeper = preload("res://under/keeper.gd")
const Vault = preload("res://under/vault.gd")
const WayDown = preload("res://city/way_down.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const UP: float = Station.UP
const GOLD := Color(1.0, 0.56, 0.17)
const BLUE := Color(0.30, 0.62, 1.0)
const START := Vector3(-5.0, 0.15, 104.0)
const H := Vector3(-0.5, UP, 7.2) ## where he stands to be looked at
const EYE: float = 1.52
## [who, where]. Maya, Ray, two you work with, the one who will not wear it, everyone else.
const CAST: Array = [[1, Vector2(-0.35, 4.75)], [4, Vector2(0.75, 4.2)], [5, Vector2(2.3, 3.0)], [0, Vector2(-1.5, 3.3)], [3, Vector2(2.6, 4.5)],
	[2, Vector2(0.2, 2.6)], [7, Vector2(3.6, 2.2)], [8, Vector2(-1.4, 1.7)], [9, Vector2(1.0, 0.8)], [11, Vector2(3.4, 0.2)]] ## ten of them are awake
const MAYA: int = 0
const RAY: int = 1
const BEA: int = 2
const SAM: int = 3
const NO: int = 4 ## keeps her own head
const SPOT: Array = [MAYA, RAY, BEA, SAM] ## who hears it next

enum Act { WALK, MEET, HUNT, DOOR, LEAVE, CROSS }

const Thought = preload("res://player/thought.gd")
var act: int = Act.WALK
var station: Station
var player: Node3D
var film: Film
var talk: Talk
var _who: Array[Node3D] = []
var _on: Array[float] = [] ## how much of a thread there is to each
var _deck: Node3D
var _gone: bool = false ## the film has been skipped
var _t: float = 0.0
var _pulse: float = 0.0
var _rate: float = 0.5
var _rush: float = 0.0 ## him, thinking at his own speed
var _threads: ImmediateMesh
var _bright: float = 1.0
var keeper: Keeper
var _heard: bool = false ## what she has to say about it, once
var _stage: int = 0 ## 0 on his own, 1 with them, 2 it is on the link too
var _st: float = 0.0
var _spot: int = -1 ## whose turn it is
var _next: float = 0.0
var _mark_t: float = 0.0
var _beam: SpotLight3D
var _shaft: MeshInstance3D
var _dying: bool = false
var _hud: CanvasLayer
var _fade: ColorRect
var _hint: Label
var _air: AudioStreamPlayer
var _near: OmniLight3D
var _torch: Array[SpotLight3D] = []
var _left: bool = false
var _score: AudioStreamPlayer
var _vault: Vault
var _all_seen: bool = false
var _clock: float = -1.0 ## seconds until it has built the next one


## The same pulse all the way down; how close it is changes.
func _music(db: float, pitch: float, secs: float) -> void:
	var tw := _score.create_tween().set_parallel()
	tw.tween_property(_score, ^"volume_db", db, secs)
	tw.tween_property(_score, ^"pitch_scale", pitch, secs)


func setup(p_player: Node3D) -> void:
	player = p_player
	station = Station.new()
	add_child(station)
	station.build()
	film = Film.new()
	add_child(film)
	talk = Talk.new()
	add_child(talk)
	_deck = Node3D.new()
	_deck.position.y = UP
	add_child(_deck)
	Human.round_him = player
	for k in CAST.size():
		var h: Node3D = Human.new()
		_deck.add_child(h)
		h.set(&"fine", true)
		var at: Vector2 = CAST[k][1]
		h.call(&"build", CAST[k][0], PackedVector2Array([at]), 1.4, 0)
		h.set(&"stop_at_end", true)
		h.call(&"face", {MAYA: &"maya", RAY: &"ray", BEA: &"bea", NO: &"none"}.get(k, &"all"))
		h.set(&"face_at", Vector2(H.x, H.z))
		h.call(&"feel", &"tense", [&"worry", &"fear", &"worry", &""][k % 4])
		_who.append(h)
		_on.append(0.0)
	keeper = Keeper.new()
	add_child(keeper)
	keeper.setup(player)
	keeper.hurt.connect(_on_hurt)
	keeper.moved.connect(_on_moved)
	_build_beam()
	var mi := MeshInstance3D.new()
	_threads = ImmediateMesh.new()
	mi.mesh = _threads
	mi.extra_cull_margin = 200.0
	# A bright wire with a glow round it, not a rope.
	var m := station._shader("""
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float wire = exp(-x * x * 42.0);
	float halo = exp(-x * x * 5.0) - 0.0067;
	ALBEDO = COLOR.rgb * COLOR.a * (wire * 2.2 + max(halo, 0.0) * 0.14);
}""")
	mi.material_override = m
	add_child(mi)
	_near = OmniLight3D.new()
	_near.light_color = Color(0.55, 0.78, 1.0)
	_near.omni_range = 5.5
	_near.light_energy = 0.9
	_near.light_specular = 0.25
	add_child(_near)
	for k in 2:
		var s := SpotLight3D.new()
		s.light_color = Color(1.0, 0.95, 0.85)
		s.light_energy = 0.0
		s.spot_range = 22.0
		s.spot_angle = 17.0
		s.shadow_enabled = k == 0
		s.light_volumetric_fog_energy = 0.22 # a beam, not a wall of white
		s.position = Vector3(0.75 + 1.5 * float(k), UP + 1.35, 4.2 - 1.2 * float(k))
		add_child(s)
		s.look_at_from_position(s.position, Vector3(-2.6, 1.6, 11.0))
		_torch.append(s)
	_build_hud()
	_air = AudioStreamPlayer.new()
	var st := load("res://audio/sfx/under_air.wav") as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = int(st.get_length() * st.mix_rate)
	_air.stream = st
	_air.bus = &"Air" # nothing turns the tunnel down
	_air.volume_db = -9.0
	add_child(_air)
	_score = AudioStreamPlayer.new()
	var os: AudioStreamOggVorbis = load("res://audio/music_under.ogg")
	os.loop = true
	_score.stream = os
	_score.volume_db = -17.0
	_score.bus = &"Music"
	add_child(_score)


func start() -> void:
	_air.play()
	station.light_banks(0, 5)
	player.global_position = to_global(START)
	player.set(&"velocity", Vector3.ZERO)
	player.set(&"_knockback_velocity", Vector3.ZERO)
	player.call(&"revive", 3.0) # whatever the last place did to him stays there
	player.call(&"set_respawn_position", to_global(START))
	player.reset_physics_interpolation()
	_turn(PI)
	_fade.color.a = 1.0
	_fade.create_tween().tween_property(_fade, ^"color:a", 0.0, 2.2)
	if (get_parent().get(&"_cue") as String) in ["link", "vote"]:
		act = Act.MEET
		return
	_walk_the_line()


## Down the middle of a dead line, with the water moving.
func _walk_the_line() -> void:
	_gone = false
	film.begin(player)
	_score.play()
	_walk(-0.42)
	_cut(Vector3(-3.7, 0.45, 94.5), Vector3(-5.0, 1.15, 104.0), 42.0, 4.0, Vector3(-3.9, 0.5, 93.8), Vector3(-5.0, 1.2, 101.0))
	await _wait(0.8)
	# It is on every speaker down here, and it has already counted him.
	_tell([&"keeper_walk"])
	await _wait(2.6)
	_cut(Vector3(-4.2, 2.5, 106.5), Vector3(-5.0, 1.5, 78.0), 50.0, 7.0, Vector3(-4.6, 2.0, 101.6))
	await _until_quiet(0.1)
	# On his mark: how far he got depends on how long it talked.
	_walk(0.0)
	player.global_position = to_global(Vector3(-5.0, START.y, 97.5))
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	_turn(PI)
	# Everybody. On shelves, with their eyes shut, and nobody has had to hold them down.
	_cut(Vector3(-4.35, 1.66, 85.4), Vector3(-3.0, 1.18, 87.0), 40.0, 4.2, Vector3(-4.35, 1.66, 81.6), Vector3(-3.0, 1.18, 83.2))
	await _wait(4.0)
	_cut(Vector3(-5.0, 2.55, 93.0), Vector3(-5.0, 1.35, 70.0), 46.0, 3.4, Vector3(-5.0, 2.35, 90.4), Vector3(-5.0, 1.45, 68.0))
	await _wait(3.2)
	film.finish(Vector3(-5.0, 1.8, 60.0), true)
	_say_hint(_glide_key(), 4.0)
	_hint.create_tween().tween_method(func(_f: float) -> void:
		if _hint.text.ends_with("GLIDE"):
			_hint.text = _glide_key(), 0.0, 1.0, 5.0)


func _glide_key() -> String:
	return "HOLD  %s     GLIDE" % (Comfort.named("glide") if Comfort.pad else "SHIFT")


# ---------------------------------------------------------------- 1. found
func _meet() -> void:
	act = Act.MEET
	_gone = false
	_say_hint("", 0.0)
	_music(-22.0, 0.94, 1.2)
	film.begin(player)
	player.global_position = to_global(Vector3(-4.6, 0.15, 14.6))
	player.set(&"velocity", Vector3.ZERO) # he may have come in gliding
	player.reset_physics_interpolation()
	_turn(PI)
	var maya: Node3D = _who[MAYA]
	var ray: Node3D = _who[RAY]
	for h in _who:
		h.set(&"face_at", Vector2(-4.0, 13.0))
	for k in [2, 5, 6, 9]:
		_who[k].call(&"hold", {"Spine1": Vector3(0.18, 0, 0), "Neck": Vector3(0.1, 0, 0)}, 0.2)
	maya.position = Vector3(3.0, 0.02, -3.0)
	_send(maya, [Vector2(3.0, -2.9)], 1.0, Vector2(-4.0, 13.0))
	# What they see: two blue eyes in a tunnel.
	_cut(Vector3(-2.3, 2.5, 6.4), Vector3(-4.6, 1.35, 14.6), 34.0, 3.8, Vector3(-2.6, 2.4, 7.4))
	_sound("player_step", -2.0, 0.8)
	await _wait(0.7)
	_sound("breaker", -8.0, 1.6)
	for s in _torch:
		s.look_at(to_global(Vector3(-4.5, 1.3, 14.6)))
		s.light_energy = 34.0
	_tell([&"under_who"])
	# He puts himself between it and the rest of them, and that is all he has.
	ray.call(&"clip", &"idle", 0.2)
	ray.call(&"hold", {"R UpperArm": Vector3(-0.75, 0, -0.55), "R Forearm": Vector3(-0.35, 0, 0), "L UpperArm": Vector3(-0.75, 0, 0.55), "L Forearm": Vector3(-0.35, 0, 0), "Spine1": Vector3(-0.10, 0, 0)}, 0.3)
	for i in range(4, _who.size()):
		var h: Node3D = _who[i]
		_send(h, [Vector2(h.position.x + 0.5, h.position.z - 1.7)], 2.6, Vector2(-4.0, 13.0))
	await _wait(1.5)
	# He took a step or two to stop. Back on his mark while nobody is looking at him.
	player.global_position = to_global(Vector3(-4.6, 0.15, 14.6))
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	# What he sees.
	_cut(Vector3(-3.0, 1.75, 11.6), Vector3(0.6, UP + 1.35, 3.6), 36.0, 3.0, Vector3(-2.8, 1.8, 11.2))
	await _until_quiet()
	# And through the middle of them:
	_send(maya, [Vector2(1.7, 2.0), CAST[MAYA][1]], 4.4, Vector2(-4.6, 14.0))
	_cut(Vector3(-1.7, 2.5, 7.4), Vector3(1.4, UP + 1.45, 2.0), 40.0, 6.4, Vector3(-1.5, 2.5, 7.0), Vector3(0.2, UP + 1.45, 4.4))
	await _wait(0.4)
	_tell([&"under_stop"])
	await _wait(1.6)
	ray.call(&"hold", {}, 1.6)
	await _until_quiet()
	# It answers before he can, out of the ceiling, and it is not angry.
	_cut(Vector3(-0.2, UP + 1.1, 9.0), Vector3(-0.9, UP + 3.4, -6.0), 58.0, 7.0, Vector3(-0.2, UP + 1.2, 8.0), Vector3(-0.8, UP + 3.0, -6.0))
	for h in _who:
		h.call(&"look_up", 0.30, 0.7)
	await _say([&"fake_seven3"])
	# Anything she could ask, both of them know. So she says that.
	_cut(Vector3(-1.45, 2.42, 6.6), Vector3(-0.35, UP + 1.50, 4.75), 30.0, 5.0, Vector3(-1.38, 2.41, 6.45))
	for h in _who:
		h.call(&"look_up", 0.0, 0.7)
	await _say([&"under_test"], MAYA)
	_cut(Vector3(-3.5, 1.75, 11.9), Vector3(-4.6, 1.62, 14.6), 30.0, 5.0, Vector3(-3.56, 1.74, 12.05))
	await _say([&"fake_seven4"])
	# It asks to be trusted. He says what is true.
	_cut(Vector3(-3.95, 1.74, 12.7), Vector3(-4.6, 1.64, 14.6), 27.0, 7.0, Vector3(-4.05, 1.72, 13.0))
	await _wait(1.3)
	await _say([&"unit07_under_not"])
	_cut(Vector3(-1.45, 2.42, 6.6), Vector3(-0.35, UP + 1.50, 4.75), 26.0, 5.5, Vector3(-1.25, 2.40, 6.2))
	await _wait(1.5)
	_tell([&"under_him"])
	for s in _torch:
		s.create_tween().tween_property(s, ^"light_energy", 1.6, 1.4)
	await _until_quiet()
	for k in [2, 5, 6, 9]:
		_who[k].call(&"hold", {}, 0.8)
	# Up onto the platform. Nobody backs away.
	player.global_position = to_global(H + Vector3(0, 0.02, 1.0))
	player.reset_physics_interpolation()
	_face_him()
	_walk(-0.35)
	_near.light_energy = 1.5
	_cut(Vector3(2.5, UP + 1.45, 5.4), Vector3(-0.45, UP + 1.38, 6.35), 50.0, 5.0, Vector3(2.3, UP + 1.45, 5.4), Vector3(-0.42, UP + 1.38, 5.95)) # clear of the column
	await _wait(1.0)
	_walk(0.0)
	_place()
	# It has lost her, and it does not raise its voice.
	_cut(Vector3(-0.2, UP + 1.1, 9.0), Vector3(-0.6, UP + 3.0, -6.0), 54.0, 4.0, Vector3(-0.2, UP + 1.15, 8.5))
	await _say([&"fake_seven5"])
	_on_maya(5.0, 0.95)
	_tell([&"under_kept"])
	await _wait(1.5)
	# All the same, and the same distance apart. One has something old on it.
	_cut(Vector3(6.3, UP + 1.55, -3.9), Vector3(8.0, UP + 0.4, -7.4), 50.0, 5.2, Vector3(6.1, UP + 1.6, -5.4), Vector3(6.4, UP + 0.2, -11.0))
	await _wait(4.9)
	_on_maya(6.0, 1.25)
	await _until_quiet()
	# How they all got here. He would know: it was his line.
	var his: Vector3 = _who[RAY].position * Vector3(1, 0, 1) + Vector3.UP * UP
	_cut(his + Vector3(-0.60, 1.62, 1.25), his + Vector3(0, 1.58, 0), 30.0, 3.4, his + Vector3(-0.52, 1.62, 1.08))
	_tell([&"under_trains"])
	await _wait(3.2)
	_cut(Vector3(-2.6, UP + 1.5, 7.6), Vector3(-5.1, 2.4, -6.0), 46.0, 4.2, Vector3(-3.0, UP + 1.6, 6.5), Vector3(-5.1, 2.4, -14.0)) # his train
	await _wait(3.4)
	_cut(his + Vector3(-0.60, 1.62, 1.25), his + Vector3(0, 1.58, 0), 27.0, 4.0, his + Vector3(-0.50, 1.62, 1.02))
	await _until_quiet()
	var hers := Vector3(_who[NO].position.x, UP, _who[NO].position.z) # she stepped back from the light, and stayed there
	_cut(hers + Vector3(-0.52, 1.57, 1.32), hers + Vector3(0, 1.50, 0), 30.0, 4.0, hers + Vector3(-0.44, 1.57, 1.14))
	_tell([&"under_warm"])
	await _wait(2.4)
	# The way out: open, lit, and everybody with their back to it.
	_cut(Vector3(-4.4, UP + 1.0, 8.6), Vector3(-5.0, 1.8, 40.0), 50.0, 3.6, Vector3(-4.6, UP + 0.9, 10.4))
	await _until_quiet(0.5)
	# And the one who looks after them.
	_air.create_tween().tween_property(_air, ^"volume_db", -20.0, 0.5)
	_sound("lamp_buzz", -2.0, 0.6)
	_cut(H + Vector3(0.75, 1.25, 2.6), Vector3(2.4, UP + 2.6, -14.0), 48.0, 6.2, H + Vector3(0.6, 1.35, 1.9))
	for h in _who:
		h.set(&"face_at", Vector2(3.0, -20.0))
	_tell([&"keeper_open"])
	await _wait(1.9)
	station.dark(2.6)
	_sound("breaker", 0.0, 0.6)
	await _wait(1.0)
	_sound("breaker", 0.0, 0.7)
	await _wait(1.0)
	_sound("breaker", 2.0, 0.8)
	await _until_quiet(0.1)
	_air.create_tween().tween_property(_air, ^"volume_db", -9.0, 2.0)
	# Up on the ceiling: him. His own shape, looking down, before the dark closes over it.
	keeper.visible = true
	keeper.place(0)
	keeper.bare(true)
	var on_it := SpotLight3D.new()
	on_it.light_color = Color(1.0, 0.95, 0.86)
	on_it.light_energy = 0.0
	on_it.spot_range = 14.0
	on_it.spot_angle = 26.0
	add_child(on_it)
	on_it.look_at_from_position(to_global(Keeper.PERCH[0][0] + Vector3(-2.6, -4.0, 4.4)), to_global(Keeper.PERCH[0][0]))
	on_it.create_tween().tween_property(on_it, ^"light_energy", 26.0, 0.25)
	var up: Vector3 = Keeper.PERCH[0][0]
	_cut(up + Vector3(-2.2, -2.9, 5.0), up + Vector3(-0.35, -0.1, 0.5), 44.0, 3.3, up + Vector3(-1.8, -2.6, 4.2))
	_sound("dread_groan", 0.0, 0.7)
	await _wait(0.7)
	keeper.body.eye.emission_energy_multiplier = 20.0
	keeper.create_tween().tween_property(keeper, ^"stare", 1.0, 0.16)
	keeper._flick = 2.4
	_sound("warden_shriek1", -5.0, 1.2)
	film.shake = 0.3
	for i in _who.size():
		_huddle(i, 5.2)
	await _wait(1.3)
	_sound("dread_neck", -4.0, 0.8)
	keeper.bare(false)
	keeper._flick = 2.4
	on_it.create_tween().tween_property(on_it, ^"light_energy", 0.0, 0.35)
	await _wait(0.7)
	on_it.queue_free()
	film.finish(up + Vector3(0, -1.0, 0))
	act = Act.HUNT
	_stage = 0
	_st = 0.0
	keeper.hunting = true
	_music(-7.0, 1.0, 0.4)


# ---------------------------------------------------------------- 2. alone, and then not
## Behind him, against the wall.
## Nobody goes through a column: round the near side of it, and not up against it either.
const COLUMN_X: float = 1.3
const BERTH: float = 0.88

func _send(who: Node3D, by: Array, speed: float, at: Vector2) -> void:
	var from := Vector2(who.position.x, who.position.z)
	var path := PackedVector2Array()
	for stop: Vector2 in by:
		var to: Vector2 = _clear(stop)
		var round_: Array[Vector2] = []
		for k in 7:
			var c := Vector2(COLUMN_X, 8.0 - 6.0 * float(k))
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(c, from, to)
			if near.distance_to(c) < BERTH - 0.08 and near.distance_to(from) > 0.05 and near.distance_to(to) > 0.05:
				var side: Vector2 = (near - c).normalized() if near.distance_to(c) > 0.01 else (to - from).orthogonal().normalized()
				round_.append(c + side * (BERTH + 0.12))
		round_.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
		path.append_array(PackedVector2Array(round_))
		path.append(to)
		from = to
	who.call(&"go", path, speed, at)


func _clear(v: Vector2) -> Vector2:
	for k in 7:
		var c := Vector2(COLUMN_X, 8.0 - 6.0 * float(k))
		if v.distance_to(c) < BERTH:
			return c + ((v - c).normalized() if v.distance_to(c) > 0.01 else Vector2.RIGHT) * BERTH
	return v


func _huddle(i: int, speed: float) -> void:
	var to := _clear(Vector2(3.0 + 1.05 * float(i % 6), 9.0 + 0.95 * float(i / 6)))
	if _gone:
		_who[i].position = Vector3(to.x, 0.02, to.y)
	_send(_who[i], [to], speed, Vector2(3.0, -4.0))


func _hunt(delta: float) -> void:
	_st += delta
	if _dying:
		return
	if player.get(&"_dead") == true:
		_fallen()
		return
	var k: Vector2 = Vector2(keeper.at.x, keeper.at.z)
	match _stage:
		0:
			if _once(&"miss", 4.0):
				talk.say([&"unit07_under_miss"])
			if (_st > 12.5 or (_st > 7.0 and float(player.get(&"health")) < (60.0 if Difficulty.hard else 45.0))) and not talk.busy() and keeper._busy != "lunge":
				_link_up()
		1:
			_mark_t -= delta
			_next -= delta
			if _spot >= 0:
				for i in SPOT:
					_who[i].set(&"face_at", k)
				keeper.marked = move_toward(keeper.marked, 1.0, delta * 4.0)
				if _mark_t <= 0.0:
					_unspot()
			else:
				keeper.marked = move_toward(keeper.marked, 0.0, delta * 3.5)
				if _next <= 0.0:
					_spot_it()
		2:
			keeper.marked = move_toward(keeper.marked, 0.0, delta * 5.0)
			_rush = 0.6 if _beam.light_energy < 1.0 else move_toward(_rush, 0.0, delta)
			if _once(&"up", 1.4 if _heard else 5.2):
				# Nobody told it about her.
				if not _heard:
					talk.cut_to([&"under_up"])
				_heard = true
				keeper.leap(6 if to_local(player.global_position).x < 2.0 else 0, 0.5)
				_who[NO].call(&"clip", &"idle2", 0.2)
				_who[NO].call(&"point", _it)
				_sound("lamp_on", 2.0, 0.9)
				_next = 0.75
			if _said.has(&"up"):
				_next -= delta
				var on: bool = _next <= 0.0
				if on and not keeper.lit:
					keeper.bare(true)
					_sound("lamp_on", -4.0, 1.2)
				_beam.light_energy = move_toward(_beam.light_energy, 110.0, delta * 400.0)
				_who[NO].set(&"face_at", k)
				_shine(delta)


const TOUCH: Dictionary = {"R UpperArm": Vector3(-0.75, 0, 0.22), "R Forearm": Vector3(-1.55, 0, 0), "Head": Vector3(0.10, 0, 0.05)}
const RAISED: Dictionary = {"R UpperArm": Vector3(-2.35, 0, 0.10), "R Forearm": Vector3(-0.15, 0, 0), "Head": Vector3(-0.10, 0, 0)}
var _said: Dictionary = {}
var _by: int = 0

## Where it really is.
func _it() -> Vector3:
	return to_global(keeper.at)


func _once(what: StringName, after: float) -> bool:
	if _st < after or _said.has(what):
		return false
	_said[what] = true
	return true


func _spot_it() -> void:
	_spot = SPOT[_by % SPOT.size()]
	if _by > 0 and _by < 4:
		_put_on(_spot, _spot)
		if not talk.busy():
			talk.say([[&"under_ray2", &"under_got", &"under_got"][_by - 1]])
	# And whoever has been listening to that.
	for i in range(4, _who.size()):
		if i != NO and i % 4 == _by % 4 and _by > 1:
			_put_on(i, i)
	_by += 1
	_mark_t = 6.0
	_who[_spot].call(&"clip", &"idle2", 0.2)
	_who[_spot].call(&"point", _it)
	_sound("link_send", 1.0, 0.9 + 0.08 * float(_by % 4))


func _unspot() -> void:
	if _spot < 0:
		return
	_who[_spot].call(&"point", Callable())
	_spot = -1
	_next = 0.9


func _on_moved() -> void:
	if act != Act.HUNT:
		return
	if _stage == 1 and _mark_t < 5.0:
		_unspot()
	elif _stage == 2 and keeper.lit:
		keeper.bare(false)
		_next = 0.8


func _on_hurt(_power: int) -> void:
	if act != Act.HUNT:
		return
	if _stage == 1 and keeper.boss.health <= 12:
		# It learns that, too.
		keeper.boss.health = 12
		_stage = 2
		_st = 0.0
		_unspot()
		keeper.leap()
		if not _heard:
			talk.cut_to([&"under_deaf"])
		_sound("warden_gaze", -8.0, 1.6)
	elif _stage == 2 and keeper.boss.health <= 0:
		_won()


func _fallen() -> void:
	_dying = true
	_unspot()
	keeper.hunting = false
	var label: Label = player.get(&"_death_label")
	if label != null:
		label.text = "PACE OFFLINE\nREBOOTING"
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_property(_fade, ^"color:a", 1.0, 0.4)
	tw.tween_callback(func() -> void:
		player.global_position = to_global(H)
		player.set(&"velocity", Vector3.ZERO)
		player.set(&"_knockback_velocity", Vector3.ZERO)
		player.reset_physics_interpolation()
		player.call(&"revive", 3.0)
		keeper.fresh()
		keeper.place(4)
		if _stage > 0:
			# From when they opened their eyes to it. Nobody has to say any of it twice.
			_stage = 1
			_st = 0.0
			_said.erase(&"up")
			_rush = 0.0
			_beam.light_energy = 0.0
			_shaft.visible = false
			_who[NO].call(&"hold", {}, 0.3)
			keeper.marked = 1.0
			_spot_it()
		keeper._wait = 2.4
		keeper.hunting = true
		_dying = false)
	tw.tween_interval(0.2)
	tw.tween_property(_fade, ^"color:a", 0.0, 0.5)


## The lamp she would sooner trust.
func _build_beam() -> void:
	_beam = SpotLight3D.new()
	_beam.light_color = Color(1.0, 0.96, 0.88)
	_beam.light_energy = 0.0
	_beam.spot_range = 24.0
	_beam.spot_angle = 14.0
	_beam.shadow_enabled = true
	add_child(_beam)
	_shaft = MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 0.02
	c.height = 1.0
	c.cap_top = false
	c.cap_bottom = false
	c.radial_segments = 28
	_shaft.mesh = c
	_shaft.material_override = station._shader("""
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float k = 0.0;
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), VIEW)), 2.0);
	ALBEDO = vec3(1.0, 0.95, 0.85) * edge * (0.05 + 0.34 * pow(clamp(UV.y * 2.0, 0.0, 1.0), 3.0)) * k;
}""")
	_shaft.visible = false
	add_child(_shaft)


func _shine(delta: float) -> void:
	var from: Vector3 = _deck.position + _who[NO].position + Vector3(0.1, 1.45, -0.35)
	var to: Vector3 = keeper.at
	_beam.position = from
	var want: Basis = Basis.looking_at(to - from, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.BACK)
	_beam.basis = _beam.basis.orthonormalized().slerp(want, 1.0 - exp(-7.0 * delta))
	var far: float = from.distance_to(to)
	var way: Vector3 = -_beam.basis.z
	var b := Basis(_beam.basis.x * far * 0.22, way * far, _beam.basis.y * far * 0.22)
	_shaft.transform = Transform3D(b, from + way * far * 0.5)
	_shaft.visible = true
	(_shaft.material_override as ShaderMaterial).set_shader_parameter(&"k", clampf(_beam.light_energy / 110.0, 0.0, 1.0))


## Slower. Until somebody else can be there too.
func _link_up() -> void:
	act = Act.MEET
	_gone = false
	_music(-15.0, 1.0, 0.6)
	keeper.hunting = false
	keeper._busy = ""
	keeper.place(4)
	film.begin(player)
	_place()
	var maya: Node3D = _who[MAYA]
	maya.position = Vector3(1.0, 0.02, 3.4)
	_send(maya, [CAST[MAYA][1]], 4.6, Vector2(H.x, H.z))
	_near.light_energy = 1.5
	_cut(Vector3(-2.0, UP + 1.5, 8.6), Vector3(-0.3, UP + 1.45, 5.4), 38.0, 5.6, Vector3(-1.7, UP + 1.5, 8.2))
	_tell([&"under_band"])
	await _wait(1.9)
	_cut(Vector3(0.62, UP + 1.60, 6.05), Vector3(-0.35, UP + 1.55, 4.75), 30.0, 5.0, Vector3(0.36, UP + 1.59, 5.8))
	await _until_quiet()
	maya.call(&"clip", &"idle") # she has asked. She does not look round while she waits
	maya.set(&"steady", true)
	# Everything after this is because he said yes to it.
	var mind := Thought.new()
	add_child(mind)
	mind.act(Thought.LINK, "LET HER IN")
	await mind.said_yes
	mind.queue_free()
	WayDown.wear(maya, 0)
	maya.call(&"clip", &"idle")
	_cut(Vector3(0.75, UP + 1.62, 5.85), Vector3(-0.33, UP + 1.60, 4.75), 24.0, 2.4, Vector3(0.62, UP + 1.62, 5.75))
	_sound("lamp_on", -6.0, 1.5)
	await _wait(0.9)
	# All of it at once, the way he always has.
	_on[MAYA] = 1.0
	_rush = 1.0
	_rate = 4.5
	_sound("link_open", 2.0, 1.7)
	_sound("warden_gaze", -14.0, 2.0)
	maya.call(&"hold", {"Head": Vector3(0.30, 0, 0.12), "Neck": Vector3(0.16, 0, 0), "Spine1": Vector3(0.10, 0, 0), "R UpperArm": Vector3(-0.7, 0, 0.2), "R Forearm": Vector3(-1.5, 0, 0)}, 0.25)
	await _wait(0.6)
	_side(3.0)
	await _say([&"under_wait"], MAYA)
	_on_hero(8.0)
	await _say([&"keeper_slow"])
	_calm(3.2)
	maya.call(&"clip", &"idle")
	await _say([&"unit07_under_fast"])
	_sound("link_tune", -7.0, 0.85)
	maya.call(&"hold", {}, 1.2)
	_cut(Vector3(0.45, UP + 1.60, 5.95), Vector3(-0.35, UP + 1.57, 4.75), 26.0, 4.6, Vector3(0.28, UP + 1.60, 5.75))
	_sound("link_open", -4.0, 0.9)
	maya.call(&"look_up", 0.08, 1.4)
	await _wait(0.7)
	await _say([&"under_there"], MAYA)
	# It goes both ways. This is the way he had never had it.
	_sound("link_send", 3.0, 0.8)
	_pulse = 0.0
	_rate = -0.8
	station.think(Vector3(-0.4, UP + 1.5, 4.8), 4.2)
	_sound("link_open", 0.0, 0.7)
	_cut(Vector3(0.35, UP + 1.45, 9.4), Vector3(1.6, UP + 2.5, -5.0), 58.0, 5.0, Vector3(0.40, UP + 1.55, 9.0), Vector3(2.8, UP + 3.2, -7.0)) # him, her arm and where it points
	_tell([&"under_hear"])
	await _wait(1.5)
	create_tween().tween_property(keeper, ^"marked", 1.0, 0.5)
	_sound("dread_sting", -8.0, 1.2)
	await _wait(1.3)
	maya.call(&"point", _it)
	await _until_quiet(0.0)
	maya.set(&"steady", false)
	_rate = -0.8
	_rush = 0.0
	_on[MAYA] = 1.0
	_bright = 0.45
	keeper.marked = 1.0
	film.finish(keeper.at)
	_huddle(MAYA, 5.0)
	pass
	act = Act.HUNT
	_stage = 1
	_st = 0.0
	_by = 0
	if Difficulty.hard:
		# He was never going to win that one. It does not cost him the next.
		player.set(&"health", maxf(float(player.get(&"health")), 60.0))
	keeper.alone = false
	keeper.hunting = true
	keeper._wait = 2.6
	_music(-6.0, 1.06, 0.3)
	talk.say([&"unit07_under_dog"])
	_spot_it()


# ---------------------------------------------------------------- 3. let out
func _won() -> void:
	act = Act.DOOR
	_gone = false
	_music(-40.0, 0.9, 1.4)
	film.begin(player)
	_rush = 0.0
	var me: Vector3 = to_local(player.global_position)
	var down := Vector3(3.6, UP, clampf(me.z - 4.0, -9.0, 1.0))
	player.global_position = to_global(down + Vector3(-0.3, 0.02, 4.4)) # behind the lens
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	_turn(PI)
	_cut(down + Vector3(2.7, 0.6, 2.7), down + Vector3(0, 2.2, 0), 54.0, 1.8, down + Vector3(2.4, 0.7, 2.3), down + Vector3(0, 0.6, 0.2))
	keeper._put(keeper._pose(down + Vector3(-0.2, 4.4, -0.3), Vector3(0.25, 0, 1.0).normalized(), Vector3.DOWN)) # right over it, or it is not in the picture until it lands
	keeper.fall(down)
	for h in _who:
		h.call(&"point", Callable()) # she was still showing him where it was, with her back to everybody
	_sound("warden_die", -6.0, 1.3)
	await _wait(0.75)
	film.shake = 0.45
	_beam.light_energy = 40.0
	_beam.basis = Basis.looking_at(down - _beam.position, Vector3.UP)
	_shaft.visible = false
	await _wait(1.1)
	# With the light on it, it is him.
	var face: Vector3 = to_local(keeper.body.at_bone("head.001")) if not _gone else down
	_cut(face + Vector3(-0.75, 0.72, 0.62), face, 34.0, 4.6, face + Vector3(-0.55, 0.62, 0.50))
	await _wait(0.6)
	await _say([&"keeper_end"])
	# Nobody has an answer to that.
	_who[MAYA].position = Vector3(down.x + 0.9, 0.02, down.z + 2.9)
	_send(_who[MAYA], [Vector2(down.x + 0.9, down.z + 2.8)], 1.2, Vector2(down.x, down.z))
	var her := Vector3(down.x + 0.9, UP, down.z + 2.8)
	_cut(her + Vector3(-0.75, 1.35, -1.2), her + Vector3(0, 1.52, 0), 30.0, 2.6, her + Vector3(-0.65, 1.38, -1.05))
	await _wait(1.8)
	keeper.go_dark()
	_beam.create_tween().tween_property(_beam, ^"light_energy", 0.0, 1.0)
	# What it was holding, it lets go of: the lights, and then the lock.
	_cut(down + Vector3(2.7, 1.2, 3.6), down + Vector3(0.6, 1.7, -14.0), 56.0, 4.4, down + Vector3(2.8, 1.9, 4.2))
	_sound("under_power", 2.0, 1.0)
	station.light_banks(0, 5)
	await _wait(2.2)
	var d: Vector3 = Station.DOOR
	_vault = Vault.new()
	_vault.position = d + Vector3(0, 0, -9.4)
	add_child(_vault)
	_cut(d + Vector3(-2.1, 1.0, 7.2), d + Vector3(0, 1.9, 0), 46.0, 3.6, d + Vector3(-1.4, 1.2, 5.6))
	_sound("breaker", 2.0, 0.55)
	await _wait(0.5)
	_sound("under_heave", 0.0, 0.9)
	_sound("warden_scrape", -6.0, 0.55)
	create_tween().tween_method(station.part, 0.0, 1.0, 2.4).set_trans(Tween.TRANS_QUAD)
	await _wait(2.5)
	station.part(1.0)
	station.unblock()
	var here := Vector3(d.x - 0.2, UP, d.z + 7.6)
	player.global_position = to_global(here)
	player.reset_physics_interpolation()
	_turn(PI)
	for i in _who.size():
		if i != NO:
			_put_on(i, i)
		_who[i].call(&"hold", {}, 0.1)
	_bright = 0.5
	await _ask(d, here)


func _ask(d: Vector3, me: Vector3) -> void:
	# A half circle, and he is part of it.
	for i in _who.size():
		var a: float = lerpf(-1.45, 1.45, (float(i) + 0.5) / float(_who.size()))
		var r: float = 2.9 + 1.0 * float(i % 2)
		var to := Vector2(me.x + sin(a) * r, me.z + cos(a) * r)
		match i:
			MAYA: to = Vector2(me.x + 1.0, me.z + 1.15)
			RAY: to = Vector2(me.x - 1.05, me.z + 1.35)
			NO: to = Vector2(me.x - 0.1, me.z + 2.1)
		to = _clear(to)
		# Up behind him, each to where they are going to stand: nobody has to cross anybody.
		var from: Vector2 = to if _gone else _clear(to + Vector2(0.0, 1.5 + 0.5 * fposmod(float(i) * 0.618, 1.0)))
		_who[i].position = Vector3(from.x, 0.02, from.y)
		_who[i].set(&"_yaw", PI)
		_who[i].rotation.y = PI
		_send(_who[i], [to], 1.0 + 0.35 * fposmod(float(i) * 0.382, 1.0), Vector2(me.x, me.z))
	var her := Vector3(me.x + 1.0, UP, me.z + 1.15)
	_near.light_energy = 1.2
	_cut(me + Vector3(2.0, 2.35, 6.8), me + Vector3(0, 1.15, -0.6), 40.0, 3.6, me + Vector3(1.85, 2.25, 6.2))
	await _wait(1.0)
	_music(-20.0, 1.0, 5.0)
	_tell([&"unit07_under_ask2"])
	await _wait(2.4)
	_turn(0.0)
	_air.create_tween().tween_property(_air, ^"volume_db", -11.0, 1.5)
	_his_face(me, 30.0, 7.0, 1.75, 1.35)
	await _wait(2.6)
	# Who he is asking.
	_cut(me + Vector3(-1.16, 1.92, -1.55), me + Vector3(0.16, 1.36, 2.1), 42.0, 3.4, me + Vector3(-1.04, 1.88, -1.40))
	await _wait(3.4)
	_his_face(me, 28.0, 7.0, 1.50, 1.30)
	await _until_quiet()
	# What it is going to be, said out loud, by the only one who could know.
	_cut(me + Vector3(-0.80, 1.62, -0.65), me + Vector3(-1.05, 1.56, 1.35), 28.0, 3.0, me + Vector3(-0.86, 1.62, -0.45))
	await _say([&"under_ray4"], RAY)
	_his_face(me, 26.0, 12.0, 1.55, 1.34)
	await _he_says(&"unit07_under_look", me, [BEA])
	# The only question there is.
	_cut(me + Vector3(0.70, 1.62, -0.45), her + Vector3(0, 1.54, 0), 27.0, 3.0, me + Vector3(0.74, 1.61, -0.35))
	await _say([&"under_think"], MAYA)
	_his_face(me, 28.0, 14.0, 1.50, 1.24)
	await _he_says(&"unit07_under_think", me, [5, NO])
	await _wait(0.4)
	var hers := Vector3(me.x - 0.1, UP, me.z + 2.1)
	_cut(hers + Vector3(0.75, 1.58, -1.35), hers + Vector3(0, 1.52, 0), 28.0, 5.0, hers + Vector3(0.6, 1.58, -1.15))
	await _say([&"under_you"], NO)
	_his_face(me, 26.0, 4.0, 1.45, 1.32)
	await _wait(1.2)
	await _say([&"unit07_under_dont"])
	# And they stand there with that.
	_cut(me + Vector3(-1.16, 1.92, -1.55), me + Vector3(0.16, 1.36, 2.1), 42.0, 3.0, me + Vector3(-1.08, 1.90, -1.45))
	await _wait(1.9)
	_cut(me + Vector3(0.70, 1.62, -0.45), her + Vector3(0, 1.54, 0), 26.0, 11.0, me + Vector3(0.80, 1.61, -0.05))
	_tell([&"under_none"])
	await _wait(3.4)
	# Nobody calls for hands. One goes up to her band, and then the next.
	_sound("link_tune", -4.0, 1.12)
	_cut(me + Vector3(0.9, 1.75, -2.6), me + Vector3(0.0, 1.35, 1.6), 46.0, 6.5, me + Vector3(0.3, 1.9, -4.4))
	var order: Array = range(_who.size()).filter(func(i: int) -> bool: return i != NO)
	for k in order.size():
		_who[order[k]].call(&"clip", &"idle", 0.3)
		_who[order[k]].call(&"hold", TOUCH, 0.35)
		_bright = lerpf(0.5, 1.0, float(k + 1) / float(order.size()))
		_sound("link_send", -7.0, 0.85 + 0.03 * float(k))
		await _wait(0.5 if k < 2 else 0.14)
	await _until_quiet(0.3)
	# And the one who will not wear it.
	_cut(hers + Vector3(0.62, 1.50, -1.45), hers + Vector3(-0.08, 1.70, 0), 42.0, 2.6, hers + Vector3(0.52, 1.52, -1.25))
	await _wait(0.55)
	_who[NO].call(&"clip", &"idle", 0.2)
	_who[NO].call(&"hold", RAISED, 0.5)
	_sound("link_open", 0.0, 1.0)
	await _wait(1.6)
	for h in _who:
		h.call(&"hold", {}, 0.8)
	_his_face(me, 26.0, 2.4, 1.45, 1.36)
	await _wait(1.5)
	# They make way.
	act = Act.LEAVE
	_bright = 0.30
	# Each to the side they are already on, the outside ones first, so that nobody crosses in front of him.
	for side: float in [-1.0, 1.0]:
		var mine: Array = range(_who.size()).filter(func(i: int) -> bool: return (_who[i].position.x >= me.x) == (side > 0.0))
		mine.sort_custom(func(a: int, b: int) -> bool: return _who[a].position.z < _who[b].position.z)
		for k in mine.size():
			var to := Vector2(d.x + side * (2.3 + 0.8 * float(k % 2)), me.z + 0.2 + 0.62 * float(k))
			_send(_who[mine[k]], [to], 1.3, Vector2(d.x, d.z + 1.0))
	film.finish(d + Vector3(0, 1.6, -4.0))
	_turn(PI)
	_clock = 540.0
	_music(-7.0, 1.08, 1.0)


# ---------------------------------------------------------------- shots
## All of his head, from so far off to so far off. It sits a little to one side of where he stands.
func _his_face(me: Vector3, fov: float, secs: float, from: float, to: float) -> void:
	_cut(me + Vector3(0.08, 1.63, from), me + Vector3(0.10, 1.61, 0), fov, secs, me + Vector3(0.10, 1.62, to))


## Him, and in the middle of it whoever it is landing on.
func _he_says(line: StringName, me: Vector3, them: Array) -> void:
	_tell([line])
	await _wait(3.4)
	for i: int in them:
		if not talk.busy():
			break
		var at: Vector3 = _who[i].position * Vector3(1, 0, 1) + Vector3.UP * UP
		var way: Vector3 = ((me - at) * Vector3(1, 0, 1)).normalized()
		var side: Vector3 = way.cross(Vector3.UP) * 0.42
		_cut(at + way * 1.45 + side + Vector3(0, 1.58, 0), at + Vector3(0, 1.50, 0), 30.0, 3.0, at + way * 1.34 + side + Vector3(0, 1.58, 0))
		await _wait(2.3)
		if talk.busy():
			_his_face(me, 26.0, 9.0, 1.46, 1.30)
			await _wait(3.2)
	await _until_quiet()


## Over his shoulder, on her.
func _on_maya(secs: float, near: float = 0.0) -> void:
	_cut(Vector3(-1.35, UP + 1.72, 7.9 - near), Vector3(-0.35, UP + 1.52, 4.75), 32.0 - 8.0 * near, secs, Vector3(-1.25, UP + 1.70, 7.65 - near))


func _on_hero(secs: float) -> void:
	_cut(Vector3(0.45, UP + 1.62, 4.75), H + Vector3(0, EYE, 0), 29.0, secs, Vector3(0.33, UP + 1.60, 5.0))


func _side(secs: float) -> void:
	_cut(Vector3(2.5, UP + 1.5, 6.3), Vector3(-0.42, UP + 1.42, 5.95), 40.0, secs, Vector3(2.35, UP + 1.5, 6.2))


func _cut(from: Vector3, look: Vector3, fov: float, secs: float, to: Vector3 = Vector3.INF, look_to: Vector3 = Vector3.INF) -> void:
	if not _gone and film.on:
		film.cut(from, look, fov, secs, to, look_to)


# ---------------------------------------------------------------- how a scene is told
## Every step of these goes by at once if the film is skipped, so the place ends
## up the same either way.
func _wait(secs: float) -> void:
	var left: float = secs
	while left > 0.0 and not _over_it():
		await _frame()
		left -= get_process_delta_time()


## Once this place has been left there is no next frame, and the scene stops where it is.
func _frame() -> void:
	if not is_inside_tree():
		await tree_entered
	await get_tree().process_frame


func _over_it() -> bool:
	if film.skipped and not _gone:
		_gone = true
		talk.hush()
	return _gone


func _until_quiet(after: float = 0.25) -> void:
	var most: float = 11.0 # never stuck behind a sound that will not end
	while talk.busy() and most > 0.0 and not _over_it():
		await _frame()
		most -= get_process_delta_time()
	await _wait(after)


## A line of a scene. Nobody goes on telling one that has been skipped.
func _tell(lines: Array) -> void:
	if not _over_it():
		talk.say(lines)


func _say(lines: Array, _by_whom: int = -1) -> void:
	if _over_it():
		return
	talk.say(lines)
	await _until_quiet()


## How each of them says it: [with their hands, with their face].
const HOW: Dictionary = {&"under_who": [&"", &"fear"], &"under_stop": [&"hot", &"fear"], &"under_him": [&"", &"warm"], &"under_test": [&"tense", &"worry"], &"under_kept": [&"worried", &"fear"], &"under_trains": [&"low", &"worry"], &"under_warm": [&"low", &"worry"],
	&"under_band": [&"hot", &"fear"], &"under_there": [&"", &"warm"], &"under_ray4": [&"tense", &"worry"], &"under_think": [&"tense", &"worry"], &"under_you": [&"no", &"worry"], &"under_none": [&"worried", &"warm"]}
var _line: StringName = &""
var _speaker: int = -1

## Whoever is talking, that is where people look.
func _attend() -> void:
	if talk.current == _line:
		return
	_line = talk.current
	if _speaker >= 0 and act != Act.HUNT:
		_who[_speaker].call(&"speak", false)
	_speaker = -1
	if act == Act.HUNT:
		for h in _who:
			h.set(&"gaze", keeper.body)
		return
	if _line == &"":
		return
	var s: String = String(_line)
	var at: Variant = player
	if s.begins_with("keeper"):
		at = keeper.body if keeper.visible else to_global(Vector3(2.4, UP + 4.2, -8.0))
	elif not s.begins_with("unit07"):
		_speaker = {"maya": MAYA, "ray": RAY, "bea": BEA, "none": NO}.get((Human.Face.lines().get(s, {}) as Dictionary).get("who", ""), -1)
		if _speaker < 0:
			return
		at = _who[_speaker]
	for i in _who.size():
		_who[i].set(&"gaze", at if i != _speaker else (_who[RAY] if _line == &"under_stop" else player))
	if _speaker >= 0:
		var how: Array = HOW.get(_line, [&"", &"worry"])
		_who[_speaker].call(&"feel", &"tense", how[1])
		if how[0] != &"" and _who[_speaker].get(&"_held").is_empty():
			_who[_speaker].call(&"speak", true, how[0])
	elif act == Act.DOOR:
		# It is landing, on some of them.
		for i in [RAY, BEA, 5, 8]:
			if randf() < 0.5:
				get_tree().create_timer(randf_range(0.6, 2.2)).timeout.connect(_who[i].once.bind([&"nod", &"nod2"][i % 2]))


func _face_him() -> void:
	for h in _who:
		h.set(&"face_at", Vector2(H.x, H.z))


## Whoever they were, they are where the talking is.
func _place() -> void:
	player.global_position = to_global(H)
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	_turn(PI)
	var m: Node3D = _who[MAYA]
	var at: Vector2 = CAST[MAYA][1]
	if Vector2(m.position.x, m.position.z).distance_to(at) > 0.4: # near enough already is near enough
		m.position = Vector3(at.x, 0.02, at.y)
	_send(m, [at], 1.2, Vector2(H.x, H.z))


func _walk(k: float) -> void:
	var pad: Node = player.get(&"player_input")
	pad.set(&"scripted_motion", Vector2(0, k))
	pad.set(&"lock_point", to_global(Vector3(to_local(player.global_position).x, 1.6, -20.0)))


func _turn(yaw: float) -> void:
	var o: Transform3D = player.get(&"orientation")
	o.basis = Basis(Vector3.UP, yaw)
	player.set(&"orientation", o)
	player.set(&"motion", Vector2.ZERO) # or the last of his own steps turns him away again
	(player.get(&"player_model") as Node3D).global_transform.basis = o.basis


func _put_on(i: int, kit: int) -> void:
	if i == NO or _on[i] > 0.0:
		return
	WayDown.wear(_who[i], kit)
	_on[i] = 0.01
	create_tween().tween_method(func(f: float) -> void: _on[i] = f, 0.01, 1.0, 1.4)
	_sound("link_send", -8.0, 0.9 + 0.05 * float(i % 6))


## He slows down.
func _calm(secs: float) -> void:
	create_tween().tween_method(func(f: float) -> void:
		_rush = f
		_rate = lerpf(0.5, 4.5, f), 1.0, 0.0, secs).set_trans(Tween.TRANS_SINE)


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if not is_instance_valid(player) or _left:
		return
	_t += delta
	if _clock > 0.0:
		_clock -= delta
		_hint.text = "VERSION 207 READY IN   %d:%02d" % [int(_clock) / 60, int(_clock) % 60]
		_hint.modulate.a = move_toward(_hint.modulate.a, 0.9, delta * 2.0)
	_pulse += delta * _rate
	_attend()
	var me: Vector3 = to_local(player.global_position)
	var ahead: Vector3 = (player.get(&"orientation") as Transform3D).basis.z * 0.9
	var eye: Camera3D = get_viewport().get_camera_3d()
	if act == Act.HUNT and eye != null:
		# Over his shoulder, where there is always room: in front of him it was a white disc on whatever he ran along.
		ahead = ((to_local(eye.global_position) - me) * Vector3(1, 0, 1)).limit_length(0.8) + Vector3(0, 0.5, 0)
	_near.position = _near.position.lerp(me + Vector3(0, 1.5, 0) + ahead, 1.0 if act != Act.HUNT else 1.0 - exp(-10.0 * delta))
	if act != Act.HUNT and player.get(&"_dead") == true:
		player.call(&"revive", 2.0) # it went down as he did, and it is still down
	match act:
		Act.WALK:
			if station.lead(me.z):
				_sound("lamp_on", -9.0, 0.7)
			if not film.on and me.z < 52.0 and _once(&"ahead", 0.0):
				# Somebody is keeping her company. It is him.
				talk.say([&"fake_seven2"])
			if not film.on and me.z < 17.5:
				_meet()
		Act.HUNT:
			_hunt(delta)
		Act.LEAVE:
			if not film.on and me.z < Station.DOOR.z - 7.0:
				_cross()
		Act.CROSS:
			_vault.lamp.position = me - _vault.position + Vector3(0, 3.0, 0)
			if not _all_seen and me.z < Station.DOOR.z - 9.0:
				_all_seen = true
				_sound("under_power", -4.0, 0.7)
				_sound("link_open", 0.0, 0.6)
				create_tween().tween_method(_vault.wave, 0.0, 145.0, 4.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				get_tree().create_timer(2.6, false).timeout.connect(func() -> void:
					if not _left:
						talk.say([&"maya_all"]))
			if me.z < _vault.position.z - Vault.LONG + 1.0:
				_leave()
	# Nobody stands in front of the lens.
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		for h in _who:
			h.visible = h.global_position.distance_to(cam.global_position - Vector3(0, cam.global_position.y - h.global_position.y, 0)) > (0.75 if film.on or act != Act.HUNT else 1.7)
	_draw_threads()


## Out of the door, and there is no other side to it: everybody is in here.
func _cross() -> void:
	act = Act.CROSS
	_air.create_tween().tween_property(_air, ^"volume_db", -30.0, 2.0)


func _leave() -> void:
	_left = true
	talk.hush()
	_sound("whoosh", -2.0, 0.6)
	player.set(&"_invulnerability", 5.0)
	var tw := create_tween()
	tw.tween_property(_fade, ^"color:a", 1.0, 0.6)
	tw.tween_callback(func() -> void: go_down.emit())


const WIDE: float = 3.2 ## the glow, to the wire

func _ribbon(a: Vector3, b: Vector3, side: Vector3) -> void:
	for v: Array in [[a - side, 0.0], [a + side, 1.0], [b + side, 1.0], [a - side, 0.0], [b + side, 1.0], [b - side, 0.0]]:
		_threads.surface_set_uv(Vector2(v[1], 0.0))
		_threads.surface_add_vertex(v[0])


## A thin line between two people, and something going along it.
func _draw_threads() -> void:
	_threads.clear_surfaces()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye: Vector3 = to_local(cam.global_position)
	var a: Vector3 = to_local(player.global_position) + Vector3(0, 1.32, 0)
	var any: bool = false
	for i in _who.size():
		var k: float = _on[i] * _bright
		if i == _spot:
			k = 0.9
		if k < 0.02:
			continue
		if not any:
			_threads.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			any = true
		var b: Vector3 = _deck.position + _who[i].position + Vector3(0, 1.66, 0)
		var sag: float = minf(0.05 * a.distance_to(b), 0.35)
		var hot: Color = GOLD.lerp(Color(0.16, 0.50, 1.0), _rush) if i == MAYA else GOLD
		var last: Vector3 = a
		for s in range(1, 33):
			var f: float = float(s) / 32.0
			var p: Vector3 = a.lerp(b, f) - Vector3(0, sag * 4.0 * f * (1.0 - f), 0)
			if _rush > 0.02 and i == MAYA:
				p += Vector3(sin(f * 25.0 + _t * 47.0), sin(f * 19.0 - _t * 61.0), 0) * 0.022 * _rush * sin(PI * f)
			var run: float = exp(-pow(fposmod(f - _pulse - 0.17 * float(i), 1.0) - 0.5, 2.0) * 60.0)
			var shy: float = 1.0 if i == MAYA and act < Act.DOOR else smoothstep(1.0, 0.80, f) * smoothstep(0.7, 2.2, eye.distance_to(p))
			var w: float = 0.0035 + 0.006 * run * (1.0 - 0.6 * _rush) + 0.0015 * _rush * float(i == MAYA)
			w = minf(w, 0.0022 * eye.distance_to(p))
			var side: Vector3 = (p - last).cross(eye - p).normalized() * w
			_threads.surface_set_color(Color(hot.r, hot.g, hot.b, 1.0) * (0.35 + 2.6 * run * (1.0 - 0.6 * _rush) + 0.4 * _rush * float(i == MAYA)) * k * shy)
			_ribbon(last, p, side * WIDE)
			last = p
	# From whoever hears it, to it.
	if _spot >= 0 and keeper.marked > 0.05:
		var p0: Vector3 = _deck.position + _who[_spot].position + Vector3(0, 1.6, 0)
		var last: Vector3 = p0
		for s in range(1, 25):
			var f: float = float(s) / 24.0
			var p: Vector3 = p0.lerp(keeper.at, f) + Vector3(0, sin(PI * f) * 0.35, 0)
			var run: float = exp(-pow(fposmod(f - _t * 1.4, 1.0) - 0.5, 2.0) * 50.0)
			var side: Vector3 = (p - last).cross(eye - p).normalized() * minf(0.006 + 0.010 * run, 0.003 * eye.distance_to(p))
			if not any:
				_threads.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				any = true
			_threads.surface_set_color(Color(GOLD.r, GOLD.g, GOLD.b, 1.0) * (0.5 + 2.6 * run) * keeper.marked)
			_ribbon(last, p, side * WIDE)
			last = p
	if any:
		_threads.surface_end()


# ---------------------------------------------------------------- on the glass
func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 95
	add_child(_hud)
	_hint = Label.new()
	_hint.add_theme_font_override(&"font", ThinBar.lettering())
	_hint.add_theme_font_size_override(&"font_size", 34)
	_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_hint.add_theme_constant_override(&"outline_size", 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.80
	_hint.anchor_bottom = 0.80
	_hint.modulate.a = 0.0
	_hud.add_child(_hint)
	var top := CanvasLayer.new()
	top.name = &"ScreenFinish" # a film leaves this one alone
	top.layer = 110
	add_child(top)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.add_child(_fade)


func in_fight() -> bool:
	return act == Act.HUNT


func _enter_tree() -> void:
	add_to_group(&"fights")


func _say_hint(s: String, secs: float) -> void:
	var tw := _hint.create_tween()
	if s == "":
		tw.tween_property(_hint, ^"modulate:a", 0.0, 0.3)
		return
	_hint.text = s
	tw.tween_property(_hint, ^"modulate:a", 0.9, 0.4)
	if secs > 0.0:
		tw.tween_interval(secs)
		tw.tween_property(_hint, ^"modulate:a", 0.0, 0.8)


func _sound(n: String, db: float, pitch: float) -> void:
	if _gone and film.on:
		return
	var a := AudioStreamPlayer.new()
	a.stream = load("res://audio/sfx/%s.wav" % n)
	a.volume_db = db
	a.pitch_scale = pitch
	a.bus = &"Weight" if n in ["swarm_slam", "collapse", "hit"] else &"SFX"
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()
