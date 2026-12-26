extends Node3D
## The hall before the Warden wakes, and once after it dies. A long quiet walk.
## They stand along it with their backs to him (still_ones.gd). A voice that is
## not hers calls from the far end. Then, bank by bank, the roof lamps die behind
## him, and each time the light comes back they have turned a little more.
## `dark`, `cut` and `lamp` are read by the hall.

const StillOnes = preload("res://datacenter/still_ones.gd")
const Talk = preload("res://audio/talk.gd")
const Caption = preload("res://audio/caption.gd")
const Thought = preload("res://player/thought.gd")
const VOICE: String = "res://audio/voice/%s.wav"
## How far along the walk each thing happens. The banks fail at 7, -6, -19, -32.
const CALL_Z: float = 47.0
const LONG_Z: float = 7.0 ## round the last baffle, and there is the core
const HEADS_Z: float = -6.0
const ALL_Z: float = -19.0
const NEARER_Z: float = -25.0
const GAP: float = 3.0 ## seconds between one thing and the next, however fast he runs
const STOP_Z: float = -33.0 ## as far as he gets if he never does stop
const REACH_Z: float = -37.0 ## in front of the machine

var hall: Node3D
var dark: float = 0.0
var cut: float = 1000.0 # roof lamps beyond this z are dead
var lamp: float = 0.0 # the player's own lamp
var busy: bool = false # the hall must keep updating its lights
var speaking: bool = false # nobody reminds him of anything over this
var still: StillOnes

var _breaker: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var _there: AudioStreamPlayer3D # a voice with a place in the hall
var _timer: AudioStreamPlayer # the same words, unheard, for the caption
var _talk: Talk
var _beat: int = 0
var _called: bool = false
var _thought: bool = false
var _mind: Thought
var _free: float = 0.0 # since he was left to walk by himself
var _stood: float = 0.0
var _since: float = 0.0 # the last thing that happened
var _knocked: bool = false
var _hush: float = 0.0 # since anybody last spoke
var _gone: bool = false


func _ready() -> void:
	_voice = _speaker()
	_breaker = _speaker()
	_breaker.stream = preload("res://audio/sfx/breaker.wav")
	_breaker.max_polyphony = 4
	_there = _speaker()
	_there.bus = &"Voice"
	_there.unit_size = 34.0
	_timer = AudioStreamPlayer.new()
	_timer.volume_db = -80.0
	_timer.bus = &"Voice"
	add_child(_timer)
	_talk = Talk.new()
	add_child(_talk)
	_fill.call_deferred()


func _fill() -> void:
	if hall.is_visible_in_tree() and not hall.core_was_activated:
		still = StillOnes.new()
		add_child(still)


func _speaker() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = 26.0
	p.max_distance = 200.0
	p.bus = &"Dread"
	add_child(p)
	return p


func _process(delta: float) -> void:
	if not hall.is_visible_in_tree():
		return
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if speaking and ga != null:
		ga.call(&"hold_floor")
	_hush = 0.0 if speaking or (ga != null and ga.call(&"is_narration_playing")) else _hush + delta
	if hall.core_was_activated:
		_woken()
		return
	var pl: Node3D = hall.director.player if hall.director != null else null
	if pl == null or not is_instance_valid(pl) or busy:
		return
	var z: float = pl.global_position.z
	_since += delta
	if not pl.player_input.scripted:
		_free += delta
	if not _thought and _free > 0.6 and _hush > 0.6 and z > 20.0:
		_think()
	if not _called and z < CALL_Z and hall.objective_hud.has_intro_narration_played() and _hush > 1.4 and _free > 7.4:
		_called = true
		_call()
	if still != null and z < 43.0:
		# Whoever he has already looked at, once he looks away.
		still.turning = maxf(still.turning, lerpf(0.22, 0.45, smoothstep(43.0, 0.0, z)))
	if not _knocked and z < 27.0 and z > 9.0 and _hush > 2.5 and _free > 4.0:
		# Between the baffles, where nothing can be seen: something at the core.
		_knocked = true
		_play(_voice, preload("res://audio/sfx/hall_knock.wav"), hall.CORE_POSITION + Vector3.UP * 3.0, 6.0)
	if z < LONG_Z:
		drop_behind(z)
	if _beat == 0 and z < LONG_Z:
		# Six of them down there against the light, and none has noticed him.
		_beat = 1
		_since = 0.0
		lamp = 1.0
		_play(_voice, preload("res://audio/sfx/lamp_on.wav"), pl.global_position, 0.0)
	elif _beat == 1 and z < HEADS_Z and _since > 1.5:
		_beat = 2
		_dip(0.5, func() -> void:
			still.turning = 0.6
			still.face_all(pl.global_position, 0.45))
	elif _beat == 2 and z < ALL_Z and _since > GAP:
		_beat = 3
		_dip(0.8, func() -> void:
			still.turning = 1.0
			still.face_all(pl.global_position, 1.0))
	elif _beat == 3 and z < NEARER_Z and z > STOP_Z and _since > GAP:
		_beat = 4
		_dip(0.45, func() -> void:
			still.face_all(pl.global_position, 1.0)
			still.one_nearer(pl.global_position))
	elif _beat >= 3 and _beat < 5:
		_stood = _stood + delta if Vector2(pl.velocity.x, pl.velocity.z).length() < 0.6 else 0.0
		if (_stood > 1.6 or z < STOP_Z) and _hush > 2.0 and _since > GAP:
			_beat = 5
			_why_did_you_stop(pl)
	elif _beat == 5 and z < REACH_Z and not speaking:
		_beat = 6
		_nobody_in_it()


## Only ever forward: there is no walking back into the light.
func drop_behind(z: float) -> void:
	var edge: float = maxf(-58.0 + 13.0 * ceilf((z + 71.0) / 13.0) + 6.0, -14.0)
	if edge < cut - 1.0:
		drop(edge)


func drop(edge: float) -> void:
	cut = edge
	if edge < 900.0:
		_breaker.pitch_scale = randf_range(0.85, 1.05)
		_play(_breaker, _breaker.stream, Vector3(0.0, 40.0, clampf(edge, -60.0, 70.0)), 5.0, _breaker.pitch_scale)


func _play(p: AudioStreamPlayer3D, stream: AudioStream, at: Vector3, db: float, pitch: float = 1.0) -> void:
	p.global_position = at
	if p.stream != stream: # given the same one again it would cut itself off
		p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


## Every light out, his own as well, and back once. What changes, changes then.
func _dip(secs: float, change: Callable) -> void:
	busy = true
	_since = 0.0
	dark = 1.0
	lamp = 0.0
	await _wait(0.12)
	if still != null and not hall.core_was_activated:
		change.call()
	await _wait(secs)
	if hall.core_was_activated:
		return
	dark = 0.0
	await _wait(0.12)
	lamp = 1.0
	busy = false


## Words from somewhere in the hall. Back when they are over.
func _say_there(line: String, at: Vector3, db: float) -> void:
	var words: AudioStream = load(VOICE % line)
	_play(_there, words, at, db)
	_timer.stream = words
	_timer.play()
	Caption.tell(self, StringName(line), _timer)
	await _wait(words.get_length())


## What this lettering is: him, thinking.
func _think() -> void:
	_thought = true
	_mind = Thought.new()
	add_child(_mind)
	_mind.think("Six months to find this place.\nThe copy runs at the end of\nthe hall. Turn it off.", 4.4)
	await _wait(8.0)
	if is_instance_valid(_mind):
		_mind.queue_free()


## Her voice, from the far end. Then her.
func _call() -> void:
	for line: String in ["fake_maya1", "maya_hall1", "unit07_hall1"]:
		if not ResourceLoader.exists(VOICE % line):
			return
	speaking = true
	await _say_there("fake_maya1", hall.CORE_POSITION + Vector3(0.0, 3.0, 8.0), 6.0)
	await _wait(1.1)
	if not hall.core_was_activated:
		_talk.say([&"maya_hall1", &"unit07_hall1"])
		while _talk.busy():
			await get_tree().process_frame
	speaking = false


## The hall goes out. Nothing. Then that voice, right behind him; and when he
## turns round, that is where they all are.
func _why_did_you_stop(pl: Node3D) -> void:
	busy = true
	speaking = true
	dark = 1.0
	lamp = 0.0
	_play(_voice, preload("res://audio/sfx/lamp_buzz.wav"), pl.global_position, -2.0)
	await _wait(1.0)
	if hall.core_was_activated or not is_instance_valid(pl):
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	var back: Vector3 = (cam.global_basis.z * Vector3(1, 0, 1)).normalized() if cam != null else Vector3(0, 0, 1)
	var mouth: Vector3 = pl.global_position + back * 3.0 + Vector3.UP * 1.7
	if still != null:
		still.gather(pl.global_position, back)
	# One servo.
	_play(_voice, preload("res://audio/sfx/dread_click.wav"), mouth, -12.0, 1.3)
	await _wait(0.9)
	# The way on is lit again, and there is nobody on it.
	dark = 0.0
	await _wait(0.5)
	if hall.core_was_activated or not is_instance_valid(pl):
		return
	if ResourceLoader.exists(VOICE % "fake_maya2"):
		_say_there("fake_maya2", mouth, -2.0)
	else:
		_play(_there, preload("res://audio/sfx/whisper_behind.wav"), mouth, 4.0, 0.9)
	await _wait(0.6)
	if hall.core_was_activated:
		return
	lamp = 1.0
	busy = false
	await _wait(4.0)
	speaking = false


## He came to turn it off. It is already off.
func _nobody_in_it() -> void:
	speaking = true
	hall.core_goes_dark()
	_play(_voice, _breaker.stream, hall.CORE_POSITION + Vector3.UP * 4.0, 6.0, 0.55)
	await _wait(1.7)
	if hall.core_was_activated:
		return
	_talk.say([&"unit07_activation"])
	while _talk.busy():
		await get_tree().process_frame
	await _wait(0.9)
	speaking = false
	if not hall.core_was_activated:
		hall.core.call(&"_activate")


## They have seen what they were waiting for. When the last lamp goes, so do they.
func _woken() -> void:
	if _beat < 8:
		_beat = 8
		busy = false
		speaking = false
		dark = 0.0
		_there.stop()
		_timer.stop()
		_talk.hush()
		if is_instance_valid(_mind):
			_mind.queue_free()
		if still != null:
			var pl: Node3D = hall._find_player()
			still.behold(hall.CORE_POSITION, pl.global_position if pl != null else Vector3.INF)
	if not _gone and (hall._intro == null or not is_instance_valid(hall._intro) or not hall._intro.active or hall._intro._t > 2.12):
		_gone = true
		if still != null:
			still.gone()
	if hall.boss_was_defeated and _beat < 9 and hall._end != null and not hall._end.active:
		_beat = 9
		_last_look()


## It is dead. The lights came back. One more time.
func _last_look() -> void:
	busy = true
	await _wait(9.0)
	dark = 1.0
	await _wait(0.9)
	_voice.unit_size = 60.0
	_play(_voice, preload("res://audio/sfx/whisper_see.wav"), hall.CORE_POSITION + Vector3.UP * 3.0, 8.0, 0.85)
	await _wait(1.3)
	dark = randf_range(0.6, 1.0)
	await _wait(0.18)
	dark = 0.0
	await _wait(0.4)
	busy = false
