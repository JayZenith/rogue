extends Node3D
## The hall before the Warden wakes, and once after it dies. Things happen as the
## player walks towards the core: noises, a pair of eyes hanging over the aisle,
## the lights failing while something large goes over. `dark` is read by the hall.

const NOISES: Array = [
	[preload("res://audio/sfx/hall_knock.wav"), 6.0, false], # from the core
	[preload("res://audio/sfx/hall_moan.wav"), 6.0, false],
	[preload("res://audio/sfx/warden_scrape.wav"), -2.0, true], # from behind the player
	[preload("res://audio/sfx/whisper_here.wav"), 2.0, true],
]
const CLAWS: Array = [preload("res://audio/sfx/warden_claw1.wav"), preload("res://audio/sfx/warden_claw2.wav"), preload("res://audio/sfx/warden_claw3.wav")]

var hall: Node3D
var dark: float = 0.0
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
		if hall.boss_was_defeated and _beat < 9:
			_beat = 9
			_last_look()
		return
	var z: float = pl.global_position.z
	if _beat == 0 and z < 44.0:
		_beat = 1
		_watched()
	elif _beat == 1 and z < 14.0:
		_beat = 2
		_passes_over(pl)
	_cd -= delta
	if _cd <= 0.0 and not busy:
		_cd = randf_range(9.0, 16.0)
		var n: Array = NOISES.pick_random()
		_voice.global_position = pl.global_position + Vector3([-9.0, 9.0].pick_random(), 5.0, 8.0) if n[2] else hall.CORE_POSITION + Vector3.UP * 3.0
		_play(_voice, n[0], n[1])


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
		await _wait(randf_range(0.04, 0.11))
		dark = 0.0
		await _wait(randf_range(0.05, 0.18))


func _lights_back() -> void:
	await _flicker(2)
	dark = 0.0
	await _wait(0.1)
	busy = false


## The far lights fail. Something hanging up there is looking down the hall.
func _watched() -> void:
	busy = true
	_eyes.position = Vector3(2.6, 14.0, -4.0)
	_eyes.scale = Vector3.ONE * 1.5
	await _flicker(3)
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
		at.x = 10.0 if pl.global_position.x >= 0.0 else -10.0
		_play(_voice, preload("res://audio/sfx/warden_shriek2.wav"), 8.0, 0.95)
		_voice.global_position = at + Vector3.UP * 4.0
		hall.destroy_obstacles_in_radius(at, 3.5, at + Vector3(signf(at.x) * 4.0, 0.0, 0.0), 9.0)
		pl.call(&"add_camera_shake_trauma", 0.6)
	await _wait(0.35)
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
