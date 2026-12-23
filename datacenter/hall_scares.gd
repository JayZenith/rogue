extends Node3D
## The hall before the Warden wakes, and once after it dies. Things happen as the
## player walks towards the core: noises, a pair of eyes hanging over the aisle,
## the lights failing while something large goes over. From halfway in, the roof
## lamps die behind the player bank by bank, and follow them to the core.
## `dark`, `cut` and `lamp` are read by the hall.

const NOISES: Array = [
	[preload("res://audio/sfx/hall_knock.wav"), 6.0, false], # from the core
	[preload("res://audio/sfx/hall_moan.wav"), 6.0, false],
	[preload("res://audio/sfx/warden_scrape.wav"), -2.0, true], # from behind the player
	[preload("res://audio/sfx/whisper_here.wav"), 2.0, true],
]
const CLAWS: Array = [preload("res://audio/sfx/warden_claw1.wav"), preload("res://audio/sfx/warden_claw2.wav"), preload("res://audio/sfx/warden_claw3.wav")]

var hall: Node3D
var dark: float = 0.0
var cut: float = 1000.0 # roof lamps beyond this z are dead
var lamp: float = 0.0 # the player's own lamp
var _breaker: AudioStreamPlayer3D
var busy: bool = false # the hall must keep updating its lights

var _voice: AudioStreamPlayer3D
var _runner: AudioStreamPlayer3D
var _eyes: Node3D
var _cd: float = 10.0
var _beat: int = 0


func _ready() -> void:
	_voice = _speaker()
	_runner = _speaker()
	_runner.max_polyphony = 6
	_breaker = _speaker()
	_breaker.stream = preload("res://audio/sfx/breaker.wav")
	_breaker.max_polyphony = 4
	_eyes = Node3D.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(9.0, 0.7, 0.2)
	glow.disable_fog = true
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.42
		ball.height = 0.4
		ball.material = glow
		eye.mesh = ball
		eye.position.x = 0.85 * side
		eye.rotation.z = 0.5 * side
		eye.scale = Vector3(1.0, 0.55, 0.6)
		_eyes.add_child(eye)
	_eyes.visible = false
	add_child(_eyes)


func _speaker() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = 26.0
	p.max_distance = 200.0
	p.bus = &"Dread"
	add_child(p)
	return p


func _process(delta: float) -> void:
	if not hall.is_visible_in_tree() or busy:
		return
	var pl: Node3D = hall.director.player if hall.director != null else null
	if pl == null or not is_instance_valid(pl):
		return
	if hall.core_was_activated:
		if hall.boss_was_defeated and _beat < 9 and hall._end != null and not hall._end.active:
			_beat = 9
			_last_look()
		return
	var z: float = pl.global_position.z
	_chase(z)
	if _beat == 0 and z < 50.0:
		_beat = 1
		_watched()
	elif _beat == 1 and z < 14.0:
		_beat = 2
		_passes_over(pl)
	elif _beat == 2 and z < -12.0:
		_beat = 3
		_behind_you(pl)
	_cd -= delta
	if _cd <= 0.0 and not busy:
		_cd = randf_range(9.0, 16.0)
		var n: Array = NOISES.pick_random()
		_voice.global_position = pl.global_position + Vector3([-9.0, 9.0].pick_random(), 5.0, 8.0) if n[2] else hall.CORE_POSITION + Vector3.UP * 3.0
		_play(_voice, n[0], n[1])


## Only ever forward: there is no walking back into the light.
func _chase(z: float) -> void:
	if z > 27.0:
		return
	var edge: float = -58.0 + 13.0 * ceilf((z + 13.0 + 58.0) / 13.0) + 6.0
	edge = maxf(edge, -14.0)
	if edge < cut - 1.0:
		if cut < 900.0 or lamp == 0.0:
			drop(edge)
		if lamp == 0.0 and z < 20.0:
			lamp = 1.0
			_play(_voice, preload("res://audio/sfx/lamp_on.wav"), 0.0)


func drop(edge: float) -> void:
	cut = edge
	if edge < 900.0:
		_breaker.global_position = Vector3(0.0, 40.0, clampf(edge, -60.0, 70.0))
		_breaker.volume_db = 5.0
		_breaker.pitch_scale = randf_range(0.85, 1.05)
		_breaker.play()


func _play(p: AudioStreamPlayer3D, stream: AudioStream, db: float, pitch: float = 1.0) -> void:
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _flicker(times: int) -> void:
	for i in times:
		dark = randf_range(0.6, 1.0)
		await _wait(randf_range(0.15, 0.20))
		dark = 0.0
		await _wait(randf_range(0.24, 0.34))


func _lights_back() -> void:
	await _flicker(1)
	dark = 0.0
	await _wait(0.1)
	busy = false


## The far lights fail. Something hanging up there is looking down the hall.
func _watched() -> void:
	# Round the end of the first rack wall.
	busy = true
	_eyes.position = Vector3(4.3, 6.6, 31.0)
	_eyes.scale = Vector3.ONE * 0.9
	await _flicker(2)
	dark = 1.0
	await _wait(0.7)
	_eyes.visible = true
	_play(_voice, preload("res://audio/sfx/warden_croak2.wav"), 10.0, 0.85)
	_voice.global_position = _eyes.global_position
	await _wait(1.5)
	# It tilts its head, and is gone before the lights are.
	_eyes.rotation.z = 0.9
	await _wait(0.7)
	_eyes.visible = false
	await _wait(0.5)
	await _lights_back()


## Pitch dark; claws cross the ceiling from behind you, very fast; a rack goes over.
func _passes_over(pl: Node3D) -> void:
	busy = true
	dark = 1.0
	await _wait(0.8)
	for i in 14:
		if not is_instance_valid(pl):
			break
		_runner.global_position = pl.global_position + Vector3(6.0 * sin(float(i) * 0.6), 9.0, 22.0 - 3.6 * float(i))
		_play(_runner, CLAWS.pick_random(), 7.0, randf_range(0.8, 1.05))
		await _wait(randf_range(0.06, 0.12))
	if is_instance_valid(pl):
		var at: Vector3 = pl.global_position + Vector3(0.0, 0.0, -13.0)
		at.x = 20.0 if pl.global_position.x >= 0.0 else -20.0
		_play(_voice, preload("res://audio/sfx/warden_shriek2.wav"), 8.0, 0.95)
		_voice.global_position = at + Vector3.UP * 4.0
		hall.destroy_obstacles_in_radius(at, 3.5, at + Vector3(signf(at.x) * 4.0, 0.0, 0.0), 9.0)
		pl.call(&"add_camera_shake_trauma", 0.45)
	await _wait(0.35)
	await _lights_back()


## The lamp dies. A whisper at the player's back, and eyes there, until looked at.
func _behind_you(pl: Node3D) -> void:
	busy = true
	dark = 0.85
	lamp = 0.0
	_play(_voice, preload("res://audio/sfx/lamp_buzz.wav"), 2.0)
	_voice.global_position = pl.global_position
	await _wait(0.9)
	if not is_instance_valid(pl):
		busy = false
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	var back: Vector3 = (cam.global_basis.z * Vector3(1, 0, 1)).normalized() if cam != null else Vector3(0, 0, 1)
	_eyes.global_position = pl.global_position + back * 15.0 + Vector3.UP * 7.0
	_eyes.global_position.x = clampf(_eyes.global_position.x, -18.0, 18.0)
	_eyes.rotation = Vector3(0.0, atan2(back.x, back.z), 0.0)
	_eyes.scale = Vector3.ONE * 1.2
	_eyes.visible = true
	_voice.global_position = _eyes.global_position
	_play(_voice, preload("res://audio/sfx/whisper_behind.wav"), 9.0, 0.9)
	var waited: float = 0.0
	var met: float = 0.0
	while waited < 5.0 and met < 0.28:
		await get_tree().process_frame
		var dt: float = get_process_delta_time()
		waited += dt
		cam = get_viewport().get_camera_3d()
		if cam == null or not is_inside_tree():
			break
		if (_eyes.global_position - cam.global_position).normalized().dot(-cam.global_basis.z) > 0.80:
			met += dt
	_eyes.visible = false
	if met > 0.0:
		_play(_voice, preload("res://audio/sfx/dread_sting.wav"), 6.0)
		if is_instance_valid(pl):
			pl.call(&"add_camera_shake_trauma", 0.4)
	await _wait(0.7)
	lamp = 1.0
	_play(_runner, preload("res://audio/sfx/lamp_on.wav"), 0.0)
	await _lights_back()


## It is dead. The lights came back. One more time.
func _last_look() -> void:
	busy = true
	await _wait(9.0)
	dark = 1.0
	await _wait(0.9)
	_voice.unit_size = 60.0
	_play(_voice, preload("res://audio/sfx/whisper_see.wav"), 8.0, 0.85)
	await _wait(1.3)
	await _lights_back()
