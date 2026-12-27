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
##  LOOM      ...and its face is in yours
##  LURK      ...or there is nothing there, because it is behind you
##  WALL      up the side of the hall, along it, and off it at you
##  HUSH      every light and every sound goes, its eyes last. You hear it, barely,
##            moving about. Then it is in your face, or behind you, or the lights
##            come back on an empty hall and it is up on the wall.
##  HUNT      no light but the player's own lamp. It is behind one of the rack walls and
##            all there is to go on is what it leaves: marks still hot in the steel, its
##            breath. An eye at the edge, now and then, and gone. Get the lamp on it and it
##            screams and jumps at you. That is the only thing that sets it off: never find it, and
##            the lights just come back.
##  PEEK      the lights on, and it gets behind a rack and watches you round the end of
##            it, or over the top. Shoot its face and it pulls it in. Leave it, and it
##            comes from there.
##  WITHDRAW  it has had its turn: it goes off a long way and walks up and down out
##            there, watching. Shoot it. Then it comes back all at once, over the top.
##  FLASHES   the lamp strobes, and every time it is lit the thing is nearer
##
## The laser and the blast wait while any of the fast or still modes play out, so
## apart from the landing off the wall the scares cost nerve rather than health.

const Difficulty = preload("res://player/difficulty.gd")

enum Mode { NONE, STARE, LUNGE, STALK, SPASM, BLACKOUT, LOOM, DASH, CIRCLE, SLUMP, WALL, LURK, HUSH, HUNT, FLASHES, SWIPE, WITHDRAW, PEEK }

const LUNGE_SPEED: float = 13.0
const DARK_SPEED: float = 26.0
const DASH_SPEED: float = 22.0
const CIRCLE_SPEED: float = 15.0
const CLOSE: float = 9.0
## How far the hall lights drop in each mode; the fast crawls happen in near dark.
const DIM: Dictionary = {
	Mode.NONE: 0.10, Mode.STARE: 0.30, Mode.LUNGE: 0.42, Mode.STALK: 0.36, Mode.SPASM: 0.2,
	Mode.LOOM: 0.0, Mode.DASH: 0.46, Mode.CIRCLE: 0.42, Mode.SLUMP: 0.3, Mode.WALL: 0.48, Mode.LURK: 0.40, Mode.HUSH: 1.0, Mode.HUNT: 1.0, Mode.FLASHES: 1.0, Mode.SWIPE: 0.30, Mode.WITHDRAW: 0.0, Mode.PEEK: 0.26,
}

const CROAKS: Array = [preload("res://audio/sfx/warden_croak1.wav"), preload("res://audio/sfx/warden_croak2.wav"), preload("res://audio/sfx/warden_croak3.wav")]
const SHRIEKS: Array = [preload("res://audio/sfx/warden_scream1.wav"), preload("res://audio/sfx/warden_scream2.wav"), preload("res://audio/sfx/warden_scream3.wav")]
const MOANS: Array = [preload("res://audio/sfx/warden_moan1.wav"), preload("res://audio/sfx/warden_moan2.wav"), preload("res://audio/sfx/warden_moan3.wav")]
const EYES: float = 0.80 ## how much of `show` is its eyes over the edge, and no more of it
const NEAR: float = 24.0 ## HUNT: it keeps right in until he is this close, and only this close is it found
const SLIVER: float = 0.70 ## and in the black: one eye, if that
const GROWLS: Array = [preload("res://audio/sfx/warden_growl1.wav"), preload("res://audio/sfx/warden_growl2.wav")]
const PAINS: Array = [preload("res://audio/sfx/warden_pain1.wav"), preload("res://audio/sfx/warden_pain2.wav")]
## It repeats things you said.
const MIMICS: Array = [preload("res://audio/sfx/warden_mimic_quiet.wav"), preload("res://audio/sfx/warden_mimic_help.wav")]
const WHISPERS: Array = [preload("res://audio/sfx/whisper_behind.wav"), preload("res://audio/sfx/whisper_see.wav"), preload("res://audio/sfx/whisper_run.wav"),
	preload("res://audio/sfx/whisper_here.wav"), preload("res://audio/sfx/whisper_shh.wav"), preload("res://audio/sfx/whisper_up.wav")]

var mode: Mode = Mode.NONE
var mouth := Vector3.ZERO # world position its sounds come from
var frozen: bool = false
var open: bool = false ## no hall round it: it does not play hide and seek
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
var wall: bool = false
var perch_time: float = 1.0
var lean: bool = false # face thrust forward and down
var behind: bool = false # the dark run ends at the player's back
var scare: bool = false # one-frame request: jolt the player, and make them look
var gloom: float = 0.0 # set by the boss: how hurt it is; the hall dies with it
var still: float = 0.0 # 0..1: how completely everything has gone dead
var closing: bool = false # HUSH: it is coming now
var in_beam: bool = false # set by the boss: the player's lamp is on it
var lamp: float = 1.0 # what the player's lamp may do, in HUNT and FLASHES
var blink: float = 0.0 # one-frame request: be this far in front of the player
var swipe: bool = false # one-frame request: bring a hand down on the player
var arm: bool = false # the same: an arm all the way round, along the floor
var jump: bool = false # the same: at the player, off the floor
var ambush: bool = false # the same, out of the dark
var coming: bool = false # HUNT: it has been found, and here it is
var hunts: int = 0
var _close: float = 0.0 # HUNT: how near he has got to it. Only his heart knows.
var from_there: bool = false # it comes from the wall it was behind
var over: bool = false # and over the top of it
var hop: bool = false # one-frame request: PEEK, over to `goal`
var leap: bool = false # one-frame request: PEEK, at him, from there
enum Beat { GOING, STANDS, WAITING, SEEN, IN, QUIET, STALKS, WATCHING }
var beat: Beat = Beat.GOING
var false_find: bool = false # it will not be there
var _first: bool = true # HUNT: the first place it gets behind
var far_look: bool = false # HUNT: first it lets you see it, a long way off
var found: int = 0 # HUNTs that ended with its face in the lamp
var peeks: int = 0
var _bt: float = 0.0 # in this beat
var _limit: float = 14.0
var _still_t: float = 0.0
var _stood := Vector3.ZERO
var _trail: Array = [] # from, to: something going along there, by the sound of it
var _trail_t: float = 0.0
var _trail_s: float = 1.0
var _moves: int = 0
var _peek_last: bool = true
var silent: bool = false # this hunt it gives you nothing to go on
var _shy_cd: float = 0.0
var _there: bool = false # it has come down behind it
var placed: bool = false # HUNT: in front of you, and you cannot see it yet
var showing: bool = false # HUNT: its eyes are open and it is in front of you
var spent: int = 0 # blows since it last backed off
var _enough: int = 3
var _off: bool = false # WITHDRAW: it has got there
var _claw_cd: float = 0.0
var _turns: int = 0
var _again: int = 0
var big: bool = false # this scare gets everything
## Its face in yours is rare, or it stops working: never twice inside SCARE_GAP.
const SCARE_GAP: float = 65.0
var _scare_cd: float = 25.0
var _hush_cd: float = 75.0
var _hunt_cd: float = 32.0
var _seen: float = 0.0
var _step: int = 0
var _lit: bool = false
var _hit: AudioStreamPlayer
const GAPS: Array[float] = [34.0, 25.0, 18.0, 12.5]
const GAP_DARK: Array[float] = [0.75, 0.48, 0.34, 0.24]
var _peek: float = 0.0
var _tick_cd: float = 0.0
var _bus_db: Dictionary = {}
var _dim: float = 0.0
var _flick: float = 0.0
var _flick_cd: float = 3.0
var _hitch: float = 0.6
var hold: bool = false # stand where it is, but keep animating
var twist: bool = false # legs one way, torso the other
var spin: bool = false # one full turn of the head
var kick: bool = false # one-frame request for a random joint to fire

var _t: float = 0.0
var _dur: float = 0.0
var _cd: float = 4.0
var _dark_cd: float = 16.0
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
var _prowl: bool = true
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
	_hit = AudioStreamPlayer.new()
	_hit.stream = preload("res://audio/sfx/scare_hit.wav")
	_hit.bus = &"Dread"
	add_child(_hit)
	_heart = AudioStreamPlayer.new()
	_heart.stream = preload("res://audio/sfx/dread_heart.wav")
	_heart.bus = &"Dread"
	add_child(_heart)
	for b: StringName in [&"Reactor", &"SFX", &"Boom", &"Outside", &"Voice", &"Air"]:
		var at: int = AudioServer.get_bus_index(b)
		if at >= 0:
			_bus_db[b] = AudioServer.get_bus_volume_db(at)


func _exit_tree() -> void:
	still = 0.0
	_quieten()


## The hum of the hall steps back with `still`. Nothing that hits anything does: a blow out of the quiet is the point of it.
func _quieten() -> void:
	if _moaner != null:
		_moaner.stop()
	for b: StringName in _bus_db:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(b), _bus_db[b] - (6.0 if b in [&"Reactor", &"Outside", &"Air"] else 0.0) * still)


func reset() -> void:
	_enter(Mode.NONE)
	crouch = 0.0
	dark = 0.0
	_dim = 0.0
	_dark_cd = 16.0
	_hush_cd = 75.0
	_hunt_cd = 32.0
	_scare_cd = 25.0
	still = 0.0
	_quieten()


## Everything loose on it goes still: it is about to.
func taut() -> bool:
	return frozen or coming or mode in [Mode.SWIPE, Mode.LOOM] or mode == Mode.HUNT and beat in [Beat.SEEN, Beat.IN, Beat.QUIET] or mode == Mode.PEEK and beat == Beat.WATCHING and _bt > _dur - 0.9


## Something else has taken over: the sound comes back whatever this was in the middle of.
func let_sound_back(delta: float) -> void:
	if still > 0.0:
		still = move_toward(still, 0.0, delta * 5.0)
		_quieten()


## The fight starts over, with a moment before the first of it.
func begin_again() -> void:
	reset()
	_last = Mode.NONE
	_again = 0
	swipe = false
	arm = false
	jump = false
	ambush = false
	hunts = 0
	spent = 0
	scare = false
	blink = 0.0
	gloom = 0.0
	_cd = 2.6 * Difficulty.warn()


## `busy` = mid laser or blast. `seen` = the player is looking its way.
func tick(delta: float, boss: Node3D, player: Node3D, busy: bool, seen: bool, enraged: bool) -> void:
	kick = false
	if player == null:
		if mode != Mode.NONE:
			_enter(Mode.NONE)
		dark = move_toward(dark, 0.0, delta * 4.0)
		if still > 0.0:
			still = move_toward(still, 0.0, delta * 2.0)
			_quieten()
		return
	var dist: float = ((player.global_position - boss.global_position) * Vector3(1, 0, 1)).length()
	_t += delta
	_dark_cd -= delta
	_scare_cd -= delta
	_hush_cd -= delta
	_hunt_cd -= delta
	var was: float = still
	still = move_toward(still, _quiet_now(), delta * (1.6 if mode in ALONE else 8.0))
	if still != was:
		_quieten()
	_crack_cd -= delta
	_spin_cd -= delta
	if _spin_cd <= 0.0 and not busy and mode not in [Mode.SLUMP, Mode.LOOM, Mode.LURK, Mode.HUSH, Mode.HUNT, Mode.FLASHES, Mode.PEEK]:
		_spin_cd = randf_range(3.0, 8.0)
		spin = true
		_say(preload("res://audio/sfx/dread_neck.wav"), 4.0, 1.5)
	_run_trail(delta, boss)
	_ambient(delta, dist, enraged)
	match mode:
		Mode.NONE:
			crouch = 0.3
			# Mostly it stays down on all fours. Badly hurt, always.
			crawl = (_prowl or enraged) and not busy
			min_dist = 10.0 if crawl else 0.0
			if spent >= _enough and not busy and not open and not boss._walled:
				# Out there where you can shoot it, or behind something where you nearly can.
				_peek_last = not _peek_last
				_enter(Mode.PEEK if _peek_last else Mode.WITHDRAW)
				return
			_stop_start(delta, busy)
			_in_reach(delta, dist, busy)
			if busy:
				twist = false
			# Unwatched, it closes in quicker.
			# Far off, it comes for you, seen or not.
			speed = (9.0 if crawl else 0.0) if seen and dist < FAR else 12.0
			# It never just stands there: once it has its breath back it goes round you, slowly.
			if crawl and not busy and _t > 1.1 and dist < 15.0:
				speed = 5.5
				if _t - delta <= 1.1 or fmod(_t, 0.5) < delta:
					side = side if _t - delta > 1.1 else (1.0 if randf() < 0.5 else -1.0)
					wants_goal = true
			else:
				goal = Vector3.INF
			stutter = not seen
			_cd -= delta * (1.6 if enraged or dist > FAR else 1.0)
			_kick_cd -= delta
			if _kick_cd <= 0.0:
				kick = true
				# Twitches come in clusters.
				_kick_cd = 0.06 if randf() < 0.68 else randf_range(0.4, 1.6)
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
				_strike(dist)
		Mode.DASH:
			if _t >= _dur:
				_t = 0.0
				_go = not _go
				if _go and _bursts <= 0:
					_strike(dist)
					return
				frozen = not _go
				speed = DASH_SPEED if _go else 0.0
				_dur = randf_range(0.20, 0.32) if _go else randf_range(0.16, 0.55)
				if _go:
					_bursts -= 1
					wants_goal = true
					_cry(SHRIEKS, 1.0, 1.25)
		Mode.CIRCLE:
			_in_reach(delta, dist, busy)
			_stop_start(delta, busy)
			if fmod(_t, 0.3) < delta:
				wants_goal = true
			if busy:
				_enter(Mode.NONE)
			elif _t >= _dur:
				_strike(dist)
		Mode.SLUMP:
			if _t >= _dur:
				_enter(Mode.DASH)
		Mode.STALK:
			_in_reach(delta, dist, busy)
			_stop_start(delta, busy)
			if busy:
				_enter(Mode.NONE)
			elif _t >= _dur or dist < CLOSE + 1.0 and _t > 1.2:
				_strike(dist)
		Mode.SWIPE:
			if _t >= _dur:
				# One hand, then the other, and more of them the worse it is hurt.
				_again -= 1
				if _again > 0 and dist < REACH:
					_t = 0.0
					swipe = true
					_cry(GROWLS, 2.0, 1.2)
				else:
					_enter(Mode.NONE)
		Mode.SPASM:
			kick = Engine.get_physics_frames() % 4 == 0
			if _t >= _dur:
				_enter(Mode.NONE)
		Mode.BLACKOUT:
			# One dip, then gone.
			dark = 0.85 if _t < 0.16 or _t > 0.48 else 0.0
			if _t > 0.48:
				dark = 1.0
				speed = DARK_SPEED
			if fmod(_t, 0.25) < delta:
				wants_goal = true
			if _t >= _dur or (_t > 0.9 and goal != Vector3.INF and boss.global_position.distance_to(goal) < 2.0):
				if _scare_cd > 0.0:
					# Mostly the lights just come back on it somewhere else, still coming.
					_enter([Mode.STALK, Mode.CIRCLE].pick_random())
				else:
					_enter(Mode.LURK if behind else Mode.LOOM)
		Mode.WITHDRAW:
			_withdraw(boss, dist)
		Mode.PEEK:
			_peeking(delta, boss, player)
		Mode.HUSH:
			_hush(delta, boss)
		Mode.HUNT:
			_hunt(delta, boss, player)
		Mode.FLASHES:
			_flashes()
		Mode.LURK:
			# It waits to be found.
			if (_t > 0.8 and seen) or _t >= _dur:
				_enter(Mode.LOOM if dist < 20.0 and _scare_cd <= 0.0 else Mode.LUNGE)
		Mode.WALL:
			if _t > 14.0:
				wall = false
		Mode.LOOM:
			if _t >= _dur:
				# It did not come all that way to look at you: the hand goes up from there. One, and you can see it coming.
				_strike(dist)
				_again = mini(_again, 1)
	# The lamps go down whenever it is about to move, and stay down while it does.
	var want: float = DIM.get(mode, 0.1)
	_flick_cd -= delta
	if _flick_cd <= 0.0:
		# One sag at a time, seconds apart.
		_flick = 0.0 if _flick > 0.0 else randf_range(0.35, 0.65)
		_flick_cd = 0.18 if _flick > 0.0 else randf_range(1.6, 4.5)
	_dim = move_toward(_dim, want, delta * (3.5 if want > _dim else 0.9))
	if mode != Mode.BLACKOUT and mode not in ALONE:
		dark = move_toward(dark, maxf(_dim, _flick), delta * 6.0)


const REACH: float = 17.0
const TOUCHING: float = 12.5 ## near enough that anything alive would have hit you
var swat: bool = false ## asks for the short one
var _reach_t: float = 0.0

## It never just stands there next to you.
func _in_reach(delta: float, dist: float, busy: bool) -> void:
	if busy or dist > TOUCHING:
		_reach_t = 0.0 if busy else maxf(0.0, _reach_t - delta)
		return
	_reach_t += delta
	if _reach_t > float(Difficulty.pick(1.6, 1.1, 0.8)):
		_reach_t = 0.0
		_enter(Mode.NONE)
		_cd = maxf(_cd, 0.5)
		swat = true


## It did not come all that way to look at you.
func _strike(dist: float) -> void:
	if dist > REACH:
		_enter(Mode.NONE)
		return
	# Down, round, down, round: never the same one three times.
	_turns += 1 if randf() < 0.75 else 2
	if _turns % 2 == 1:
		_enter(Mode.NONE)
		_cd = float(Difficulty.pick(2.2, 1.3, 0.7))
		arm = true
		return
	_enter(Mode.SWIPE)
	# One blow, or two, or a string of them.
	var more: int = int(randf() < 0.35) + int(gloom > 0.5 and randf() < 0.5)
	_again = Difficulty.pick(1, 1 + more, 2 + more)


## Shooting it while it stares sets it off.
func on_hit() -> void:
	if mode == Mode.STARE and _t > 0.3:
		_t = _dur
	# Shooting into the dark tells it where you are.
	elif mode == Mode.HUSH and not closing and _t > 2.0:
		_t = _dur
	elif mode == Mode.HUNT and beat in [Beat.WAITING, Beat.SEEN] and not coming:
		_seen = 9.0
	elif mode == Mode.PEEK and beat == Beat.WATCHING:
		_seen = 9.0


func _pick(dist: float) -> void:
	var options: Array = [Mode.WALL, Mode.WALL, Mode.STALK, Mode.STALK, Mode.STALK, Mode.DASH, Mode.DASH, Mode.CIRCLE, Mode.CIRCLE, Mode.STARE, Mode.SPASM, Mode.SLUMP]
	if _hunt_cd <= 0.0 and not open:
		_enter(Mode.HUNT)
		return
	if dist > 14.0 and _last != Mode.WALL and randf() < 0.45:
		jump = true
		_last = Mode.WALL
		_cd = 0.6
		return
	if dist > FAR:
		# Out there only what closes the distance is any use: over the walls, or straight at you.
		options = [Mode.WALL, Mode.WALL, Mode.LUNGE, Mode.DASH]
	options = options.filter(func(m: Mode) -> bool: return m != _last)
	_enter(options.pick_random())


func _enter(m: Mode) -> void:
	if mode != Mode.NONE:
		_last = mode
	big = m == Mode.LOOM and mode in [Mode.HUSH, Mode.FLASHES, Mode.LURK]
	mode = m
	lamp = 1.0
	blink = 0.0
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
	wall = false
	lean = false
	coming = false
	showing = false
	placed = false
	ambush = false
	leap = false
	hop = false
	from_there = false
	_trail.clear()
	_bt = 0.0
	_seen = 0.0
	beat = Beat.GOING
	match m:
		Mode.PEEK:
			_dur = randf_range(5.0, 7.5) * Difficulty.rest()
			spent = 0
			peeks += 1
			_enough = int(Difficulty.pick(2, 3, 4)) + randi_range(0, 1)
			_moves = randi_range(0, 2)
			crawl = true
			holds_fire = true
			speed = 19.0
			_cry(GROWLS, 1.0, 0.8)
		Mode.WITHDRAW:
			_dur = randf_range(4.5, 6.5) * Difficulty.rest()
			_off = false
			spent = 0
			_enough = int(Difficulty.pick(2, 3, 4)) + randi_range(0, 1)
			crawl = true
			holds_fire = true
			speed = 17.0
			wants_goal = true
			_cry(GROWLS, 2.0, 0.85)
		Mode.NONE:
			_cd = randf_range(1.0, 1.9) * Difficulty.rest()
			if _last == Mode.SWIPE and Difficulty.level != Difficulty.MEDIUM:
				# It has to get its hands back. That is when.
				_cd = Difficulty.pick(2.8, 0.0, 1.7)
			_prowl = randf() < 0.85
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
			speed = 9.0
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
			_dur = 3.2
			behind = randf() < 0.35
			holds_fire = true
			stutter = true
			crawl = true
			wants_goal = true
			_dark_cd = randf_range(24.0, 38.0)
			_play(preload("res://audio/sfx/dread_dark.wav"), 2.0)
		Mode.LOOM:
			_dur = 1.0
			crawl = true
			lean = true
			hold = true
			holds_fire = true
			eye = 2.4
			scare = true
			_scare_cd = SCARE_GAP
			_hunt_cd = maxf(_hunt_cd, 40.0)
			if big:
				_dur = 1.25
				_shock(10.0)
			else:
				_shock(7.0)
		Mode.HUSH:
			_dur = randf_range(6.5, 10.0)
			closing = false
			behind = false
			frozen = true
			holds_fire = true
			crawl = true
			_peek = randf_range(3.6, 4.8)
			_tick_cd = 2.6
			_hush_cd = randf_range(80.0, 110.0)
			_hunt_cd = maxf(_hunt_cd, 35.0)
			_dark_cd = randf_range(28.0, 40.0)
			_play(preload("res://audio/sfx/dread_dark.wav"), 0.0)
		Mode.HUNT:
			hunts += 1
			coming = false
			false_find = randf() < 0.7
			far_look = false # it is hiding: it does not stand out there first
			_dur = 1.0
			_first = true
			# The first time you hear where it is. After that, mostly, you do not.
			silent = hunts > 1 and randf() < 0.7
			_limit = 65.0
			_still_t = 0.0
			_tick_cd = 1.0
			holds_fire = true
			crawl = true
			_close = 0.0
			_hunt_cd = randf_range(60.0, 80.0)
			_hush_cd = maxf(_hush_cd, 45.0)
			_dark_cd = randf_range(28.0, 40.0)
			_play(preload("res://audio/sfx/breaker.wav"), 3.0)
		Mode.FLASHES:
			_step = 0
			_lit = false
			lamp = 0.0
			dark = 1.0
			eye = 0.0
			crawl = true
			hold = true
			holds_fire = true
			blink = GAPS[0]
			_play(preload("res://audio/sfx/breaker.wav"), 2.0)
		Mode.LURK:
			_dur = 3.2
			crawl = true
			frozen = true
			holds_fire = true
			eye = 0.4
			_play(WHISPERS[0], 3.0)
			_whisper_cd = 9.0
		Mode.SWIPE:
			_dur = 1.2
			crawl = true
			hold = true
			holds_fire = true
			eye = 2.0
			swipe = true
			_cry(GROWLS, 4.0, 1.1)
		Mode.WALL:
			crawl = true
			wall = true
			holds_fire = true
			perch_time = randf_range(0.9, 1.9)
			_cry(GROWLS, 4.0, 1.1)
			_say(preload("res://audio/sfx/warden_scrape.wav"), 4.0)


## It has made its room. It walks up and down in it, and you get your shots in.
func _withdraw(boss: Node3D, dist: float) -> void:
	if not _off:
		if goal != Vector3.INF and boss.global_position.distance_to(goal) < 3.0 or _t > 3.0:
			_off = true
			_t = 0.0
			speed = 4.5
			wants_goal = true
		return
	if _t > 1.0 and goal != Vector3.INF and boss.global_position.distance_to(goal) < 1.5:
		wants_goal = true
	# Go in after it and it does not wait to be reached.
	if _t >= _dur or _t > 1.0 and dist < 13.0:
		_enter(Mode.NONE)
		jump = true


const FAR: float = 26.0 # past this it stops prowling and comes
const ALONE: Array = [Mode.HUSH, Mode.HUNT, Mode.FLASHES]


## How far everything else sinks away.
func _quiet_now() -> float:
	# Nobody talks into a silence: it waits until they are done.
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null and (ga.call(&"is_boss_voice_playing") or ga.call(&"is_narration_playing") or ga.call(&"is_player_response_playing")):
		return 0.0
	match mode:
		Mode.HUSH:
			return 1.0 if _t > 0.5 else 0.0
		Mode.HUNT, Mode.FLASHES:
			return 1.0 if silent and mode == Mode.HUNT else 0.75
	return 0.0


const Hide = preload("res://datacenter/boss_hide.gd")
const CLAWS: Array = [preload("res://audio/sfx/warden_claw1.wav"), preload("res://audio/sfx/warden_claw2.wav"), preload("res://audio/sfx/warden_claw3.wav")]


## It has been found, and it comes: a scream, and off the floor at you from wherever it was.
## A real leap, that can be got out of the way of and hurts if it is not.
func _come(boss: Node3D) -> void:
	boss._hide.let_go() # nothing holds it there any more
	coming = true
	placed = true
	showing = true
	hold = false
	frozen = false
	goal = Vector3.INF
	wants_goal = false
	speed = 0.0
	_trail.clear()
	_t = 0.0
	ambush = true
	_shock(8.0)


func _turn_to(what: Beat) -> void:
	beat = what
	_bt = 0.0


## Claws, going from here to there. Nothing to see. The marks are where it went.
func _go_along(from: Vector3, to: Vector3, secs: float) -> void:
	_trail = [from, to]
	_trail_t = 0.0
	_trail_s = secs
	_claw_cd = 0.0


func _run_trail(delta: float, boss: Node3D) -> void:
	if _trail.is_empty():
		return
	_trail_t += delta
	var k: float = clampf(_trail_t / _trail_s, 0.0, 1.0)
	mouth = (_trail[0] as Vector3).lerp(_trail[1], k)
	_claw_cd -= delta
	if silent and mode == Mode.HUNT and k > 0.4:
		_claw_cd = 1.0 # and there it stops, half way to wherever it was going
	if _claw_cd <= 0.0 and k < 1.0:
		_claw_cd = randf_range(0.15, 0.27)
		_say(CLAWS.pick_random(), 6.0, 0.8)
		boss.thump(&"claw", mouth, 2.0)
		if mode == Mode.HUNT and k > 0.3 and k < 0.92 and boss._room.surf(mouth) <= 0.0:
			boss.gouge_on(Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(mouth.x, 0.0, mouth.z)), 5.0)
	if k >= 1.0:
		_trail.clear()


func _hunt(delta: float, boss: Node3D, player: Node3D) -> void:
	var hide: Hide = boss._hide
	if hide.on and not coming and beat != Beat.STANDS and _t > 2.0:
		_moan(delta, (player.global_position * Vector3(1, 0, 1)).distance_to(hide.edge(hide.spot)))
	dark = 1.0
	_bt += delta
	if coming:
		eye = 3.2
		lamp = 1.0
		if _t > 5.3:
			_enter(Mode.NONE) # something stopped it
		return
	if _t < 0.5:
		dark = 1.0 if _t < 0.16 else 0.1
	eye = 0.0
	if _t < 1.6:
		# Eyes in the black, going. Then the lamp catches.
		lamp = 1.0 if _t < 0.5 else 0.0
		eye = 1.7 if _t < 1.0 else 0.0
	else:
		if _t - delta < 1.6:
			_play(preload("res://audio/sfx/lamp_on.wav"), 0.0)
		lamp = 1.0
	hold = true
	# Standing about in the dark is a choice too.
	var at: Vector3 = player.global_position * Vector3(1, 0, 1)
	if at.distance_to(_stood) > 2.5:
		_stood = at
		_still_t = 0.0
	_still_t += delta
	var gap: float = at.distance_to(hide.edge(hide.spot)) if hide.on else 99.0
	if beat in [Beat.GOING, Beat.WAITING] and _t > _limit and hide.show < 0.1:
		_lights_up()
		return
	_close = move_toward(_close, 1.0 - smoothstep(13.0, 46.0, gap) if hide.on else 0.0, delta * 0.6)
	match beat:
		Beat.GOING:
			if not hide.on:
				if _t < 1.15 or boss._walled:
					return
				if far_look:
					far_look = false
					var end: Dictionary = hide.far_off()
					if not end.is_empty():
						hide.take(end, true)
						mouth = boss.global_position + Vector3.UP * 15.0
						_turn_to(Beat.STANDS)
						return
				var s: Dictionary = _somewhere(hide, 34.0, 80.0)
				if s.is_empty():
					if _t > 4.0:
						_lights_up()
					return
				_go_along(boss.global_position + Vector3.UP * 3.0, hide.edge(s) - s.across * 5.0 + Vector3.UP * 3.0, 3.4)
				hide.take(s, true)
				return
			if _trail.is_empty():
				_turn_to(Beat.WAITING)
				_tick_cd = 0.7
				if not silent:
					hide.leave_marks(hide.spot, 9.0, false)
				_first = false
				hide.sly = true
				_shy_cd = randf_range(2.5, 5.0) if silent else 0.4
		Beat.WAITING:
			_clues(delta, boss, gap)
			if not hide.covered(hide.spot, hide.eye()) and _in_the_open(hide, player) and in_beam:
				# You walked round, and there is all of it in your lamp.
				_come(boss)
				return
			if false_find:
				# It hears you come. When you get there it has gone, and only just.
				if gap < 15.0:
					var s: Dictionary = _somewhere(hide, 20.0, 40.0)
					false_find = false
					if s.is_empty():
						return
					hide.leave_marks(hide.spot, 9.0, false)
					_go_along(mouth, hide.edge(s) - s.across * 5.0 + Vector3.UP * 3.0, 1.9)
					hide.take(s, true)
					_limit = maxf(_limit, _t + 35.0)
					_still_t = 0.0
					_turn_to(Beat.GOING)
				return
			# Its eyes, over the edge, for as long as it takes to see where you are. Then not.
			_shy_cd -= delta
			if gap > NEAR:
				hide.want = 0.0
				_shy_cd = maxf(_shy_cd, 1.2)
			if _shy_cd <= 0.0:
				if hide.want > 0.0:
					hide.want = 0.0
					hide.quick = 1.6
					_shy_cd = randf_range(2.2, 4.5)
				else:
					hide.want = SLIVER if hide.spot.how == Hide.How.CORNER else 0.9 # over the top there is more of it to get past the edge
					hide.quick = 0.6
					_shy_cd = randf_range(3.2, 5.0)
			if hide.show > 0.55 and gap < NEAR + 4.0 and boss.lamp_on_face() or _seen > 5.0:
				_seen += delta
				if _seen > 0.12:
					found += 1
					_turn_to(Beat.SEEN)
					_dur = 0.35
		Beat.STANDS:
			# Away down there, turned to you, and that is all. Then the lamp dips, and it is not.
			_limit += delta
			if boss.lamp_on_face() or _seen > 5.0:
				_seen += delta
			if _dur > 0.0 and (_seen > 2.1 or _bt > 5.0 or at.distance_to(boss.global_position) < 19.0):
				_dur = -0.55
				_play(preload("res://audio/sfx/lamp_buzz.wav"), 0.0)
			if _dur < 0.0:
				_dur += delta
				lamp = 0.0
				if _dur >= -0.15:
					hide.let_go()
					_dur = 1.0
					_seen = 0.0
					_still_t = 0.0
					_turn_to(Beat.GOING)
		Beat.SEEN:
			# Long enough to know what you are looking at.
			hide.want = 1.0
			hide.quick = 1.6
			if _bt > _dur or _seen > 5.0:
				_come(boss)


## You never found it. The lights come back, and it comes out from wherever that was.
func _lights_up() -> void:
	_enter(Mode.NONE)
	_cd = 1.8 * Difficulty.rest()
	_play(preload("res://audio/sfx/breaker.wav"), 2.0)


## Round a corner: over the top it cannot be found with a lamp. Another wall than the last one, if there is one.
func _somewhere(hide: Hide, near: float, far: float) -> Dictionary:
	var last: Rect2 = hide.spot.wall if not hide.spot.is_empty() else Rect2()
	var any: Dictionary = {}
	for kinds: Array in [[Hide.How.CORNER], [Hide.How.TOP]]:
		for reach: float in [0.0, 10.0, 40.0]:
			var s: Dictionary = hide.find(near - 0.3 * reach, far + reach, false, kinds, last)
			if not s.is_empty():
				if s.fair or near >= 26.0:
					return s
				any = s
	return any


func _in_the_open(hide: Hide, player: Node3D) -> bool:
	return (player.global_position - hide.spot.c).dot(hide.spot.across) < Hide.HALF + 0.5 and lamp > 0.5


var _moaner: AudioStreamPlayer3D
var _moan_now: bool = false
var _moan_rest: float = 0.6
var _moan_i: int = 0
const FAR_OFF: float = 55.0

## Behind whatever it is behind, it cannot keep quiet. Across the hall you can hardly
## tell; every step nearer there is more of it, with less and less in between.
func _moan(delta: float, gap: float) -> void:
	if _moaner == null:
		_moaner = AudioStreamPlayer3D.new()
		_moaner.unit_size = 60.0 # how loud it is is decided here, which side it is on is not
		_moaner.max_distance = 170.0
		_moaner.bus = _throats[0].bus
		_moaner.volume_db = -40.0
		add_child(_moaner)
	_moan_now = true
	_moaner.global_position = mouth
	var near: float = 1.0 - clampf((gap - 6.0) / (FAR_OFF - 6.0), 0.0, 1.0)
	_moaner.volume_db = lerpf(_moaner.volume_db, lerpf(-26.0, 9.0, pow(near, 0.8)), 1.0 - exp(-4.0 * delta))
	if _moaner.playing and _moaner.get_playback_position() < 5.0: # the rest of them is only quiet
		return
	_moan_rest -= delta
	if _moan_rest <= 0.0:
		_moan_rest = lerpf(4.0, 0.25, near)
		_moan_i = (_moan_i + randi_range(1, 2)) % MOANS.size()
		_moaner.stream = MOANS[_moan_i]
		_moaner.pitch_scale = randf_range(0.88, 1.0)
		_moaner.play()


## It is out, or it has gone: that stops, quickly.
func _moan_out(delta: float) -> void:
	if _moaner != null and not _moan_now and _moaner.playing:
		_moaner.volume_db -= 90.0 * delta
		if _moaner.volume_db < -45.0:
			_moaner.stop()
			_moan_rest = 0.6
	_moan_now = false


## What there is to go on: its breath, more of it the nearer you are, and nails on steel.
func _clues(delta: float, boss: Node3D, gap: float) -> void:
	_tick_cd -= delta
	if _tick_cd > 0.0:
		return
	if silent and mode == Mode.HUNT:
		# One breath, when you are nearly on top of it, and then nothing again.
		_tick_cd = randf_range(6.0, 9.0)
		if gap < 13.0:
			_say(preload("res://audio/sfx/warden_breath.wav"), 0.0, 0.8)
		return
	var near: float = 1.0 - smoothstep(9.0, 34.0, gap)
	_tick_cd = randf_range(0.9, 1.5) + 0.6 * (1.0 - near)
	var which: float = randf()
	if which < 0.6:
		_say(preload("res://audio/sfx/warden_breath.wav"), lerpf(-3.0, 9.0, near), 0.85)
	elif which < 0.85:
		_say(preload("res://audio/sfx/dread_click.wav"), lerpf(-1.0, 7.0, near), 0.8)
	else:
		_say(preload("res://audio/sfx/warden_scrape.wav"), lerpf(-8.0, 2.0, near), 0.8)


## With the lights on. It gets itself behind something, and then there is a face.
func _peeking(delta: float, boss: Node3D, player: Node3D) -> void:
	var hide: Hide = boss._hide
	if hide.on and beat != Beat.GOING:
		_moan(delta, (player.global_position * Vector3(1, 0, 1)).distance_to(hide.edge(hide.spot)))
	_bt += delta
	match beat:
		Beat.GOING:
			if goal == Vector3.INF:
				var s: Dictionary = {}
				if _bt < 0.3:
					s = hide.find(12.0, 34.0, true, [Hide.How.CORNER, Hide.How.TOP] if _moves != 1 else [Hide.How.TOP if randf() < 0.5 else Hide.How.CORNER])
				if s.is_empty():
					if _bt > 0.1:
						_enter(Mode.WITHDRAW)
					return
				hide.spot = s
				goal = hide.stand(s)
				_there = false
			if boss._walled:
				_bt = 0.4
				return
			var left: float = (boss.global_position * Vector3(1, 0, 1)).distance_to(goal)
			if left > 9.0 and _bt < 0.4 or left >= 5.0 and _bt > 1.2 and not _there:
				# Over everything between here and there, and down out of sight.
				hop = true
			elif left < 5.0 or _there:
				hide.take(hide.spot, false)
				_dur = randf_range(0.5, 1.1)
				_turn_to(Beat.QUIET)
			elif _bt > 6.0:
				_enter(Mode.NONE)
		Beat.QUIET:
			hold = true
			if _bt > _dur:
				_turn_to(Beat.WATCHING)
				_seen = 0.0
				_dur = randf_range(5.0, 7.5) * Difficulty.rest()
				_tick_cd = 1.4
				hide.sly = randf() < 0.65
				hide.want = EYES if hide.sly else 1.0
				hide.quick = 0.6
				if not hide.sly:
					_say(preload("res://audio/sfx/warden_scrape.wav"), 0.0, 0.8)
		Beat.WATCHING:
			_clues(delta, boss, 20.0)
			if (player.global_position - hide.spot.c).dot(hide.spot.across) < Hide.HALF + 0.5 or hide.edge(hide.spot).distance_to(player.global_position * Vector3(1, 0, 1)) < 7.0:
				# You came round to where it is.
				_enter(Mode.NONE)
				_cd = 0.4
				return
			if _seen > 5.0:
				# That hurt.
				hide.want = 0.0
				hide.quick = 5.0
				_cry_cd = 0.0
				pain()
				_dur = randf_range(0.7, 1.1)
				_turn_to(Beat.IN)
			elif _bt > _dur:
				_leap_out()
		Beat.IN:
			if _bt > _dur:
				_moves -= 1
				var s: Dictionary = {}
				if _moves >= 0:
					# Somewhere else along there, or the one next to it.
					var was: Vector3 = hide.edge(hide.spot)
					for i in 6:
						s = hide.find(12.0, 34.0, true, [Hide.How.CORNER, Hide.How.TOP])
						if not s.is_empty() and hide.edge(s).distance_to(was) > 7.0:
							break
						s = {}
				if s.is_empty() or not hide.covered(hide.spot, hide.eye()):
					_leap_out()
					return
				_go_along(mouth, hide.stand(s) + Vector3.UP * 3.0, 0.9)
				hide.take(s, true)
				_dur = randf_range(0.9, 1.6)
				_turn_to(Beat.QUIET)


func _leap_out() -> void:
	_enter(Mode.NONE)
	_cd = 1.6
	leap = true
	_shock(5.0)


func _flashes() -> void:
	dark = 1.0
	if _lit:
		lamp = 1.6
		eye = 2.2
		if _t > 0.19:
			_t = 0.0
			_lit = false
			frozen = false
			lamp = 0.0
			eye = 0.0
			_step += 1
			if _step < GAPS.size():
				blink = GAPS[_step]
				_say([preload("res://audio/sfx/warden_claw1.wav"), preload("res://audio/sfx/warden_claw2.wav"), preload("res://audio/sfx/warden_claw3.wav")].pick_random(), 3.0 + 1.5 * float(_step), 1.0)
		return
	lamp = 0.0
	eye = 0.0
	if _step >= GAPS.size():
		# One breath too long. Then its face.
		if _t > 0.62:
			_enter(Mode.LOOM)
	elif _t > GAP_DARK[_step]:
		_t = 0.0
		_lit = true
		frozen = true
		_play(preload("res://audio/sfx/lamp_buzz.wav"), 4.0)


func _hush(delta: float, boss: Node3D) -> void:
	# The lamps stutter out. Its eyes stay, looking at you. Then they close.
	dark = 0.8 if _t < 0.16 else 0.15
	if _t > 0.55:
		dark = 1.0
	eye = 1.8 if _t < 1.7 else 0.0
	if closing:
		eye = 0.0
		if (_t > 0.35 and goal != Vector3.INF and boss.global_position.distance_to(goal) < 2.5) or _t > 1.6:
			_enter(Mode.LOOM)
		return
	if _t < 2.3:
		return
	# Once, somewhere, they open.
	if _t > _peek and _t < _peek + 0.45:
		eye = 2.2
		frozen = true
		return
	_stop_start(delta, false)
	speed = 11.0
	if fmod(_t, 2.2) < delta or goal == Vector3.INF:
		wants_goal = true
	_tick_cd -= delta
	if _tick_cd <= 0.0:
		_tick_cd = randf_range(0.9, 2.3)
		_say([preload("res://audio/sfx/dread_click.wav"), preload("res://audio/sfx/warden_breath.wav"), preload("res://audio/sfx/warden_scrape.wav")].pick_random(), -11.0, 0.9)
	if _t >= _dur:
		var r: float = randf()
		if r < 0.6 and _scare_cd <= 0.0:
			closing = true
			frozen = false
			speed = DARK_SPEED
			goal = Vector3.INF
			wants_goal = true
			_t = 0.0
		else:
			# Lights up: nothing there. It is behind you, or above you.
			_enter(Mode.LURK if r < 0.8 else Mode.WALL)


## Crawling, it moves like something that keeps forgetting how: go, stop dead, go.
func _stop_start(delta: float, busy: bool) -> void:
	if not crawl or busy:
		frozen = false
		return
	_hitch -= delta
	if _hitch <= 0.0:
		frozen = not frozen
		_hitch = randf_range(0.06, 0.24) if frozen else randf_range(0.25, 1.1)


# ---- called by the boss as the wall run plays out
func perched() -> void:
	_cry_cd = 0.0
	_cry(CROAKS, 7.0, 0.9)


func leaping() -> void:
	dark = 1.0


func landed() -> void:
	if mode == Mode.PEEK:
		_there = true
		return
	if mode == Mode.HUNT and not coming:
		return # it was still in the air when the lights went
	if mode == Mode.HUNT:
		# The lights come back on it, on top of where you were.
		coming = false
		dark = 0.0
		_play(preload("res://audio/sfx/breaker.wav"), 2.0)
		_enter(Mode.NONE)
		_cd = 1.8 * Difficulty.rest()
		return
	# Sometimes there is more behind it. Mostly it has to gather itself, and that is yours.
	if randf() < float(Difficulty.pick(0.15, 0.35, 0.6)):
		_strike(12.0)
	else:
		_enter(Mode.NONE)
		_cd = 1.5 * Difficulty.rest()


## Shot off the wall.
func fell() -> void:
	_enter(Mode.SLUMP)
	pain()


## The neck snapping round.
func crack() -> void:
	if _crack_cd <= 0.0:
		_crack_cd = 0.25
		_say(preload("res://audio/sfx/dread_click.wav"), 4.0, 0.8)


## Breathing, and a heartbeat that quickens as it gets near.
func _ambient(delta: float, dist: float, enraged: bool) -> void:
	_moan_out(delta)
	for v in _throats:
		v.global_position = mouth
	if mode in ALONE:
		var quiet: Node = get_node_or_null(^"/root/GameAudio")
		if quiet != null:
			quiet.call(&"set_dread", 0.0, still)
		# Your own heart, a long way down.
		_heart_cd -= delta
		if _heart_cd <= 0.0:
			# Slow, and a long way down. It is quicker the nearer he gets, and that is all he is told.
			_heart_cd = lerpf(1.45, 0.50, _close)
			_heart.volume_db = lerpf(-20.0, -4.0, _close)
			_heart.pitch_scale = lerpf(0.86, 1.05, _close)
			_heart.play()
		return
	_breath_cd -= delta
	if _breath_cd <= 0.0 and not frozen:
		_breath_cd = randf_range(4.0, 7.0)
		if randf() < 0.45:
			_cry(CROAKS, 2.0)
		else:
			_say(preload("res://audio/sfx/warden_breath.wav"), -4.0)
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
		var rush: float = 1.0 if mode in [Mode.LUNGE, Mode.DASH, Mode.CIRCLE, Mode.LOOM, Mode.WALL] else 0.55
		ga.call(&"set_dread", (0.25 + 0.75 * fear) * rush, 0.3 if mode in [Mode.STARE, Mode.BLACKOUT, Mode.SLUMP, Mode.LURK] else 0.0)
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


## The scream, all of it on the frame you see it, and in your ears, not over there.
func _shock(db: float) -> void:
	_hit.stream = SHRIEKS.pick_random()
	_hit.volume_db = db
	_hit.pitch_scale = randf_range(0.92, 1.05)
	_hit.play()
	_play(preload("res://audio/sfx/scare_hit.wav"), db - 1.0)
	_cry_cd = 1.6


## It has landed. Nothing is louder than that, its own voice least of all.
func cut_short() -> void:
	if _hit.playing:
		_hit.create_tween().tween_property(_hit, ^"volume_db", -50.0, 0.07)


func pain() -> void:
	if _pain_cd <= 0.0:
		_pain_cd = randf_range(1.6, 3.2)
		_say(PAINS.pick_random(), 2.0)


func _play(stream: AudioStream, db: float) -> void:
	_near.stream = stream
	_near.volume_db = db
	_near.play()
