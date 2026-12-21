extends Node
## What makes the Warden frightening to fight. It decides *how* the boss moves;
## the boss reads the outputs below. The rule throughout: total stillness, then
## movement that is too fast and slightly wrong.
##
##  STARE     stops dead mid-step, only the head ratchets round to you
##  LUNGE     breaks out of the stare at a scuttle, jerking like bad film
##  STALK     drops low, arms out, and creeps in looking up from under its brow
##  SPASM     joints fire at random for half a second
##  BLACKOUT  the lights go. The eyes move. The lights come back.
##  LOOM      ...and it is standing beside you, perfectly still
##
## It never attacks during STARE, LUNGE, BLACKOUT or LOOM, and holds fire for a
## moment afterwards, so the scares cost nerve rather than health.

enum Mode { NONE, STARE, LUNGE, STALK, SPASM, BLACKOUT, LOOM }

const LUNGE_SPEED: float = 13.0
const DARK_SPEED: float = 15.0
const CLOSE: float = 11.0

var mode: Mode = Mode.NONE
var frozen: bool = false
var stutter: bool = false
var crouch: float = 0.0
var dark: float = 0.0
var eye: float = 1.0
var holds_fire: bool = false
## Speed cap and stand-off distance; 0 = the boss's own.
var speed: float = 0.0
var min_dist: float = 0.0
var goal := Vector3.INF
var kick: bool = false # one-frame request for a random joint to fire

var _t: float = 0.0
var _dur: float = 0.0
var _cd: float = 4.0
var _dark_cd: float = 14.0
var _kick_cd: float = 3.0
var _breath_cd: float = 5.0
var _heart_cd: float = 0.0
var _last: Mode = Mode.NONE
var _voice: AudioStreamPlayer3D
var _near: AudioStreamPlayer
var _heart: AudioStreamPlayer


func _ready() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 34.0
	_voice.max_distance = 160.0
	_voice.max_polyphony = 4
	_voice.position = Vector3(0, 21, 2)
	add_child(_voice)
	_near = AudioStreamPlayer.new()
	add_child(_near)
	_heart = AudioStreamPlayer.new()
	_heart.stream = preload("res://audio/sfx/dread_heart.wav")
	add_child(_heart)


func reset() -> void:
	_enter(Mode.NONE)
	crouch = 0.0
	dark = 0.0
	_dark_cd = 14.0


## `busy` = mid laser or blast. `seen` = the player is looking its way.
func tick(delta: float, boss: Node3D, player: Node3D, busy: bool, seen: bool, enraged: bool) -> void:
	kick = false
	if player == null:
		if mode != Mode.NONE:
			_enter(Mode.NONE)
		dark = move_toward(dark, 0.0, delta * 4.0)
		return
	var dist: float = ((player.global_position - boss.global_position) * Vector3(1, 0, 1)).length()
	_t += delta
	_dark_cd -= delta
	_ambient(delta, dist, enraged)
	match mode:
		Mode.NONE:
			crouch = 0.25 if enraged else 0.0
			# Unwatched, it closes in quicker.
			speed = 0.0 if seen else 9.0
			stutter = not seen
			_cd -= delta * (1.6 if enraged else 1.0)
			_kick_cd -= delta
			if _kick_cd <= 0.0:
				kick = true
				# Twitches come in clusters.
				_kick_cd = 0.07 if randf() < 0.62 else randf_range(1.4, 4.0)
				if _kick_cd < 0.1 and randf() < 0.4:
					_say(preload("res://audio/sfx/dread_click.wav"), -6.0)
			if _cd <= 0.0 and not busy:
				_pick(dist)
		Mode.STARE:
			eye = 0.12 if _t < 0.35 else 1.7
			if _t >= _dur:
				_enter(Mode.LUNGE if dist > CLOSE + 3.0 else Mode.SPASM)
		Mode.LUNGE:
			if _t >= _dur or dist < CLOSE + 0.5:
				_enter(Mode.NONE)
		Mode.STALK:
			if _t >= _dur or busy:
				_enter(Mode.NONE)
		Mode.SPASM:
			kick = Engine.get_physics_frames() % 4 == 0
			if _t >= _dur:
				_enter(Mode.NONE)
		Mode.BLACKOUT:
			# Two dips, then gone.
			dark = 0.85 if _t < 0.10 or (_t > 0.22 and _t < 0.34) or _t > 0.48 else 0.0
			if _t > 0.48:
				dark = 1.0
				speed = DARK_SPEED
			if _t >= _dur or (_t > 1.0 and boss.global_position.distance_to(goal) < 2.0):
				_enter(Mode.LOOM)
		Mode.LOOM:
			if _t >= _dur:
				_enter(Mode.NONE)
	if mode != Mode.BLACKOUT:
		dark = move_toward(dark, 0.0, delta * 9.0)


## Shooting it while it stares sets it off.
func on_hit() -> void:
	if mode == Mode.STARE and _t > 0.3:
		_t = _dur


func _pick(dist: float) -> void:
	var options: Array = [Mode.STARE, Mode.STARE, Mode.STALK, Mode.SPASM]
	if _dark_cd <= 0.0 and dist > 12.0:
		_enter(Mode.BLACKOUT)
		return
	options = options.filter(func(m: Mode) -> bool: return m != _last)
	_enter(options.pick_random())


func _enter(m: Mode) -> void:
	if mode != Mode.NONE:
		_last = mode
	mode = m
	_t = 0.0
	frozen = false
	stutter = false
	holds_fire = false
	speed = 0.0
	min_dist = 0.0
	goal = Vector3.INF
	eye = 1.0
	crouch = 0.0
	match m:
		Mode.NONE:
			_cd = randf_range(1.6, 3.4)
		Mode.STARE:
			_dur = randf_range(1.1, 1.8)
			frozen = true
			holds_fire = true
			_say(preload("res://audio/sfx/dread_neck.wav"), 2.0, 0.85)
		Mode.LUNGE:
			_dur = 1.5
			stutter = true
			holds_fire = true
			crouch = 0.65
			speed = LUNGE_SPEED
			min_dist = CLOSE
			_say(preload("res://audio/sfx/dread_groan.wav"), 6.0, 1.35)
		Mode.STALK:
			_dur = randf_range(3.0, 4.5)
			crouch = 1.0
			speed = 6.5
			min_dist = 13.0
			_say(preload("res://audio/sfx/dread_groan.wav"), 4.0, 0.75)
		Mode.SPASM:
			_dur = 0.55
			_say(preload("res://audio/sfx/dread_neck.wav"), 3.0, 1.2)
		Mode.BLACKOUT:
			_dur = 2.6
			holds_fire = true
			stutter = true
			crouch = 0.5
			_dark_cd = randf_range(18.0, 26.0)
			_play(preload("res://audio/sfx/dread_dark.wav"), 2.0)
		Mode.LOOM:
			_dur = 0.9
			frozen = true
			holds_fire = true
			eye = 2.0
			_play(preload("res://audio/sfx/dread_sting.wav"), 0.0)


## Breathing, and a heartbeat that quickens as it gets near.
func _ambient(delta: float, dist: float, enraged: bool) -> void:
	_breath_cd -= delta
	if _breath_cd <= 0.0 and not frozen:
		_breath_cd = randf_range(4.0, 7.0)
		if not _voice.playing:
			_say(preload("res://audio/sfx/dread_breath.wav"), 1.0, 0.7)
	var fear: float = 1.0 - smoothstep(12.0, 34.0, dist)
	if dark > 0.5 or mode == Mode.STARE:
		fear = 1.0
	_heart_cd -= delta
	if fear > 0.05 and _heart_cd <= 0.0:
		_heart_cd = lerpf(1.25, 0.62 if enraged else 0.72, fear)
		_heart.volume_db = lerpf(-24.0, -5.0, fear)
		_heart.pitch_scale = lerpf(0.95, 1.12, fear)
		_heart.play()


func _say(stream: AudioStream, db: float, pitch: float = 1.0) -> void:
	_voice.stream = stream
	_voice.volume_db = db
	_voice.pitch_scale = pitch * randf_range(0.94, 1.06)
	_voice.play()


func _play(stream: AudioStream, db: float) -> void:
	_near.stream = stream
	_near.volume_db = db
	_near.play()
