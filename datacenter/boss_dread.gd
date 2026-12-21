extends Node
## What makes the Warden frightening to fight. It decides *how* the boss moves;
## the boss reads the outputs below. The rule throughout: total stillness, then
## movement that is too fast and slightly wrong.
##
##  STARE     stops dead mid-step, only the head ratchets round to you
##  LUNGE     breaks out of the stare at a scuttle, jerking like bad film
##  STALK     drops onto all fours and crawls in
##  DASH      a few short zigzag rushes with dead stops between them
##  CIRCLE    scuttles sideways round you on all fours, face locked on yours
##  SLUMP     dies on its feet for a second, then comes at you
##  SPASM     joints fire at random for half a second
##  BLACKOUT  the lights go. The eyes move. The lights come back.
##  LOOM      ...and it is standing beside you, perfectly still
##
## It never attacks during STARE, LUNGE, DASH, CIRCLE, SLUMP, BLACKOUT or LOOM, and holds fire for a
## moment afterwards, so the scares cost nerve rather than health.

enum Mode { NONE, STARE, LUNGE, STALK, SPASM, BLACKOUT, LOOM, DASH, CIRCLE, SLUMP }

const LUNGE_SPEED: float = 13.0
const DARK_SPEED: float = 16.0
const DASH_SPEED: float = 25.0
const CIRCLE_SPEED: float = 13.0
const CLOSE: float = 11.0

const CROAKS: Array = [preload("res://audio/sfx/warden_croak1.wav"), preload("res://audio/sfx/warden_croak2.wav"), preload("res://audio/sfx/warden_croak3.wav")]
const SHRIEKS: Array = [preload("res://audio/sfx/warden_shriek1.wav"), preload("res://audio/sfx/warden_shriek2.wav")]
const GROWLS: Array = [preload("res://audio/sfx/warden_growl1.wav"), preload("res://audio/sfx/warden_growl2.wav")]
const PAINS: Array = [preload("res://audio/sfx/warden_pain1.wav"), preload("res://audio/sfx/warden_pain2.wav")]
## It repeats things you said.
const MIMICS: Array = [preload("res://audio/sfx/warden_mimic_quiet.wav"), preload("res://audio/sfx/warden_mimic_help.wav")]
const WHISPERS: Array = [preload("res://audio/sfx/whisper_behind.wav"), preload("res://audio/sfx/whisper_see.wav"), preload("res://audio/sfx/whisper_run.wav"),
	preload("res://audio/sfx/whisper_here.wav"), preload("res://audio/sfx/whisper_shh.wav"), preload("res://audio/sfx/whisper_up.wav")]

var mode: Mode = Mode.NONE
var mouth := Vector3.ZERO # world position its sounds come from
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
var wants_goal: bool = false # the boss fills in `goal`
var side: float = 1.0
var crawl: bool = false
var limp: bool = false
var hold: bool = false # stand where it is, but keep animating
var twist: bool = false # legs one way, torso the other
var spin: bool = false # one full turn of the head
var kick: bool = false # one-frame request for a random joint to fire

var _t: float = 0.0
var _dur: float = 0.0
var _cd: float = 4.0
var _dark_cd: float = 14.0
var _kick_cd: float = 3.0
var _breath_cd: float = 5.0
var _heart_cd: float = 0.0
var _spin_cd: float = 5.0
var _go: bool = false
var _bursts: int = 0
var _crack_cd: float = 0.0
var _last: Mode = Mode.NONE
var _throats: Array[AudioStreamPlayer3D] = [] # a small pool, so sounds never cut each other off
var _next: int = 0
var _cry_cd: float = 0.0
var _pain_cd: float = 0.0
var _whisper_cd: float = 7.0
var _whisper_i: int = 0
var _near: AudioStreamPlayer
var _heart: AudioStreamPlayer


func _ready() -> void:
	for i in 6:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 30.0
		v.max_distance = 170.0
		v.bus = &"Dread"
		add_child(v)
		_throats.append(v)
	_near = AudioStreamPlayer.new()
	_near.bus = &"Dread"
	_near.max_polyphony = 3
	add_child(_near)
	_heart = AudioStreamPlayer.new()
	_heart.stream = preload("res://audio/sfx/dread_heart.wav")
	_heart.bus = &"Dread"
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
	_crack_cd -= delta
	_spin_cd -= delta
	if _spin_cd <= 0.0 and not busy and mode != Mode.SLUMP:
		_spin_cd = randf_range(5.0, 11.0)
		spin = true
		_say(preload("res://audio/sfx/dread_neck.wav"), 4.0, 1.5)
	_ambient(delta, dist, enraged)
	match mode:
		Mode.NONE:
			crouch = 0.3
			# Badly hurt, it stays down on all fours between attacks.
			crawl = enraged and not busy
			if busy:
				twist = false
			# Unwatched, it closes in quicker.
			speed = 0.0 if seen else 9.0
			stutter = not seen
			_cd -= delta * (1.6 if enraged else 1.0)
			_kick_cd -= delta
			if _kick_cd <= 0.0:
				kick = true
				# Twitches come in clusters.
				_kick_cd = 0.07 if randf() < 0.62 else randf_range(0.7, 2.4)
				if _kick_cd < 0.1 and randf() < 0.4:
					_say(preload("res://audio/sfx/dread_click.wav"), -6.0)
			if _cd <= 0.0 and not busy:
				_pick(dist)
		Mode.STARE:
			eye = 0.12 if _t < 0.35 else 1.7
			if _t >= _dur:
				_enter([Mode.LUNGE, Mode.DASH].pick_random() if dist > CLOSE + 3.0 else Mode.CIRCLE)
		Mode.LUNGE:
			if _t >= _dur or dist < CLOSE + 0.5:
				_enter(Mode.NONE)
		Mode.DASH:
			if _t >= _dur:
				_t = 0.0
				_go = not _go
				if _go and _bursts <= 0:
					_enter(Mode.NONE)
					return
				frozen = not _go
				speed = DASH_SPEED if _go else 0.0
				_dur = randf_range(0.20, 0.32) if _go else randf_range(0.16, 0.55)
				if _go:
					_bursts -= 1
					wants_goal = true
					_cry(SHRIEKS, 1.0, 1.25)
		Mode.CIRCLE:
			if fmod(_t, 0.3) < delta:
				wants_goal = true
			if _t >= _dur or busy:
				_enter(Mode.NONE)
		Mode.SLUMP:
			if _t >= _dur:
				_enter(Mode.DASH)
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
			if _t >= _dur or (_t > 1.0 and goal != Vector3.INF and boss.global_position.distance_to(goal) < 2.0):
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
	var options: Array = [Mode.STALK, Mode.STALK, Mode.STALK, Mode.DASH, Mode.DASH, Mode.CIRCLE, Mode.CIRCLE, Mode.STARE, Mode.STARE, Mode.SPASM, Mode.SLUMP]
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
	wants_goal = false
	eye = 1.0
	crouch = 0.0
	crawl = false
	limp = false
	hold = false
	twist = false
	match m:
		Mode.NONE:
			_cd = randf_range(0.8, 2.0)
			twist = randf() < 0.3
		Mode.STARE:
			_dur = randf_range(1.1, 1.8)
			frozen = true
			holds_fire = true
			_say(preload("res://audio/sfx/dread_neck.wav"), 2.0, 0.85)
			_cry(CROAKS, 5.0)
		Mode.LUNGE:
			_dur = 1.5
			stutter = true
			holds_fire = true
			crouch = 0.65
			speed = LUNGE_SPEED
			min_dist = CLOSE
			_cry(SHRIEKS, 4.0, 1.0)
		Mode.STALK:
			_dur = randf_range(4.0, 6.5)
			crawl = true
			speed = 7.5
			min_dist = CLOSE
			_cry(GROWLS, 4.0)
			_say(preload("res://audio/sfx/warden_scrape.wav"), 2.0)
		Mode.DASH:
			_go = false
			_bursts = randi_range(2, 4)
			_dur = 0.25
			frozen = true
			holds_fire = true
			crawl = randf() < 0.65
			crouch = 0.0 if crawl else 0.6
		Mode.CIRCLE:
			_dur = randf_range(1.6, 2.8)
			crawl = true
			holds_fire = true
			stutter = true
			side = 1.0 if randf() < 0.5 else -1.0
			speed = CIRCLE_SPEED
			wants_goal = true
			_cry(GROWLS, 3.0, 1.2)
		Mode.SLUMP:
			_dur = randf_range(1.0, 1.5)
			limp = true
			hold = true
			holds_fire = true
			eye = 0.0
			_say(preload("res://audio/sfx/dread_dark.wav"), 0.0, 1.1)
		Mode.SPASM:
			_dur = 0.55
			_say(preload("res://audio/sfx/dread_neck.wav"), 3.0, 1.2)
		Mode.BLACKOUT:
			_dur = 2.6
			holds_fire = true
			stutter = true
			crawl = true
			wants_goal = true
			_dark_cd = randf_range(18.0, 26.0)
			_play(preload("res://audio/sfx/dread_dark.wav"), 2.0)
		Mode.LOOM:
			_dur = 0.9
			frozen = true
			holds_fire = true
			eye = 2.0
			_play(preload("res://audio/sfx/dread_sting.wav"), 0.0)


## The neck snapping round.
func crack() -> void:
	if _crack_cd <= 0.0:
		_crack_cd = 0.25
		_say(preload("res://audio/sfx/dread_click.wav"), 4.0, 0.8)


## Breathing, and a heartbeat that quickens as it gets near.
func _ambient(delta: float, dist: float, enraged: bool) -> void:
	_breath_cd -= delta
	if _breath_cd <= 0.0 and not frozen:
		_breath_cd = randf_range(4.0, 7.0)
		if randf() < 0.45:
			_cry(CROAKS, 2.0)
		else:
			_say(preload("res://audio/sfx/warden_breath.wav"), 3.0)
	for v in _throats:
		v.global_position = mouth
	_cry_cd -= delta
	_pain_cd -= delta
	# Something in one ear, or your own voice coming out of it.
	_whisper_cd -= delta
	if _whisper_cd <= 0.0 and mode in [Mode.NONE, Mode.STALK, Mode.STARE]:
		_whisper_cd = randf_range(10.0, 17.0)
		if randf() < 0.35:
			_say(MIMICS.pick_random(), 5.0)
		else:
			_whisper_i = (_whisper_i + randi_range(1, WHISPERS.size() - 1)) % WHISPERS.size()
			_play(WHISPERS[_whisper_i], 1.0)
	var fear: float = 1.0 - smoothstep(12.0, 34.0, dist)
	if dark > 0.5 or mode == Mode.STARE:
		fear = 1.0
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		# Music drops out for the stillness and the dark, and shrieks when it moves.
		var rush: float = 1.0 if mode in [Mode.LUNGE, Mode.DASH, Mode.CIRCLE, Mode.LOOM] else 0.55
		ga.call(&"set_dread", (0.25 + 0.75 * fear) * rush, 1.0 if mode in [Mode.STARE, Mode.BLACKOUT, Mode.SLUMP] else 0.0)
	_heart_cd -= delta
	if fear > 0.05 and _heart_cd <= 0.0:
		_heart_cd = lerpf(1.25, 0.62 if enraged else 0.72, fear)
		_heart.volume_db = lerpf(-24.0, -5.0, fear)
		_heart.pitch_scale = lerpf(0.95, 1.12, fear)
		_heart.play()


func _say(stream: AudioStream, db: float, pitch: float = 1.0) -> void:
	var v: AudioStreamPlayer3D = _throats[_next]
	_next = (_next + 1) % _throats.size()
	v.stream = stream
	v.volume_db = db
	v.pitch_scale = pitch * randf_range(0.94, 1.06)
	v.play()


## The big vocal sounds, one at a time.
func _cry(set_: Array, db: float, pitch: float = 1.0) -> void:
	if _cry_cd > 0.0:
		return
	_cry_cd = 1.4
	_say(set_.pick_random(), db, pitch)


func pain() -> void:
	if _pain_cd <= 0.0:
		_pain_cd = randf_range(1.6, 3.2)
		_say(PAINS.pick_random(), 2.0)


func _play(stream: AudioStream, db: float) -> void:
	_near.stream = stream
	_near.volume_db = db
	_near.play()
