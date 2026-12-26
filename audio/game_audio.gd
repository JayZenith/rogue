extends Node
## GameAudio autoload.
## Owns the gameplay music (ambient datacenter loop <-> boss-combat loop, crossfaded)
## and a small pool of non-positional one-shot SFX voices.
## Usage: GameAudio.play_sfx(&"laser_fire", -3.0, 1.05)

const MUSIC_AMBIENT_PATH: String = "res://audio/music_datacenter.ogg"
const MUSIC_BOSS_PATH: String = "res://audio/music_boss.ogg"
## Shrieking strings over the boss loop; volume follows how close the Warden is.
const MUSIC_FEAR_PATH: String = "res://audio/music_boss_fear.ogg"
const FEAR_DB: float = -5.0
const SFX_DIR: String = "res://audio/sfx/"

const AMBIENT_DB: float = -4.0
const BOSS_DB: float = -2.5
const SILENCE_DB: float = -80.0

## Low-health tension layer (heartbeat + dissonant drone), played over boss music.
const TENSION_PATH: String = "res://audio/low_health_loop.ogg"
const TENSION_DB: float = -7.0
const LOW_HEALTH_FRACTION: float = 0.32
## One-shot stinger fired when the boss fight begins.
const STINGER_PATH: String = "res://audio/sfx/hall_moan.wav"
const STINGER_DB: float = -4.0
const STINGER_MIN_INTERVAL: float = 2.5

## Seconds for a full fade in/out. Crossfades overlap the two tracks.
const FADE_TIME: float = 1.2
## How often the scene tree is inspected for gameplay / boss state.
const POLL_INTERVAL: float = 0.15
const SFX_VOICES: int = 28

const VOICE_DIR: String = "res://audio/voice/"
const VOICE_FILES: Dictionary = {
	&"intro": "unit07_intro.wav",
	&"reminder": "unit07_reminder.wav",
	&"activation": "unit07_activation.wav",
}
const VOICE_DB: float = 0.5
const NARRATION_DUCK_DB: float = -1.5
## Extra trim (dB) applied to every active speech channel for each additional speech channel
## speaking at the same time. One speaker keeps full VOICE/BOSS_VOICE/RESPONSE boost (+5 dB);
## two overlapping speakers sit at +2.5 dB each; three overlap at +0 dB each. This keeps
## simultaneous lines loud without stacking peaks into the Master fader (no limiter needed).
const VOICE_OVERLAP_TRIM_DB: float = -2.5
const VOICE_OVERLAP_SMOOTH_S: float = 0.12

## Global SFX playback headroom (dB) added to every play_sfx call, plus extra attenuation
## when many SFX are already sounding so dense combat bursts cannot stack into clipping.
## Scripts keep passing the same relative volume_db values.
const SFX_HEADROOM_DB: float = -2.5
const SFX_DENSITY_TRIM_PER_VOICE_DB: float = -0.45
const SFX_DENSITY_FREE_VOICES: int = 2
const SFX_DENSITY_TRIM_MAX_DB: float = -3.0

## Giant boss robot voice lines (deep synthetic machine voice).
const BOSS_VOICE_FILES: Dictionary = {
	&"boss_spawn": "boss_spawn.wav",
	&"boss_laser": "boss_laser.wav",
	&"boss_blast": "boss_blast.wav",
	&"boss_hurt": "boss_hurt.wav",
	&"boss_rage": "boss_rage.wav",
	&"boss_end1": "boss_end1.wav",
	&"boss_end2": "boss_end2.wav",
	&"boss_end3": "boss_end3.wav",
	# City rogue-boss (human-sized superior AI leader) lines.
	&"city_boss_spawn": "city_boss_spawn.wav",
	&"city_boss_swarm": "city_boss_swarm.wav",
	&"city_boss_taunt": "city_boss_taunt.wav",
	&"city_boss_hurt": "city_boss_hurt.wav",
	&"city_boss_death": "city_boss_death.wav",
}
const BOSS_VOICE_DB: float = 5.5
## Music ducking while the boss speaks (player narration ducks by NARRATION_DUCK_DB).
## How far the effects drop under a spoken line, and how much further where the words are.
const ROOM_DUCK_DB: float = 0.0 ## the place does not go quiet because somebody speaks
const ROOM_CLEAR_DB: float = 2.0
## SFX, Boom, Dread. The last is the place breathing: it hardly moves, or the room seems to go out whenever somebody speaks.
const ROOM_SHARE: Array[float] = [1.0, 1.0, 0.3]
## The same for a scene that brings its own music.
const SCORE_DUCK_DB: float = 1.5
const BOSS_VOICE_DUCK_DB: float = -1.5
## A scripted conversation can last half a minute; the music must not vanish for it.
const TALK_DUCK_DB: float = -1.5
## Higher value = higher priority. A playing boss line is only interrupted by a line of
## equal or higher priority; lower-priority requests wait as a single pending line.
const BOSS_VOICE_PRIORITY: Dictionary = {
	&"boss_laser": 20,
	&"boss_blast": 30,
	&"boss_hurt": 40,
	&"boss_spawn": 60,
	&"boss_rage": 80,
	&"boss_end1": 100,
	&"boss_end2": 100,
	&"boss_end3": 100,
	&"city_boss_taunt": 20,
	&"city_boss_hurt": 42,
	&"city_boss_swarm": 58,
	&"city_boss_spawn": 70,
	&"city_boss_death": 100,
}

## Pace in-combat quips (same android voice as the objective narration).
const RESPONSE_FILES: Dictionary = {
	&"boss_spawn": "unit07_react_boss_spawn.wav",
	&"city_boss_spawn": "unit07_react_city_boss_spawn.wav",
	&"city_boss_swarm": "unit07_react_city_boss_swarm.wav",
	&"city_boss_death": "unit07_react_city_boss_death.wav",
}
const RESPONSE_DB: float = 1.0
const RESPONSE_DUCK_DB: float = -1.5
## Higher value = higher priority. death > low > boss quips > hurt.
const RESPONSE_PRIORITY: Dictionary = {
	&"death": 100,
	&"low": 75,
	&"boss_rage": 55,
	&"boss_spawn": 50,
	&"boss_death": 48,
	&"boss_blast": 42,
	&"boss_laser": 40,
	&"hurt": 30,
	&"city_boss_swarm": 54,
	&"city_boss_spawn": 50,
	&"city_boss_death": 48,
}
## Minimum seconds between two plays of the same response line.
const RESPONSE_COOLDOWNS: Dictionary = {
	&"boss_spawn": 6.0,
	&"boss_laser": 20.0,
	&"boss_blast": 20.0,
	&"boss_rage": 6.0,
	&"boss_death": 3.0,
	&"hurt": 16.0,
	&"low": 20.0,
	&"death": 4.0,
	&"city_boss_spawn": 6.0,
	&"city_boss_swarm": 4.0,
	&"city_boss_death": 3.0,
}
## When a boss line finishes naturally, Pace automatically fires the matching quip.
const AUTO_RESPONSE_FOR_BOSS: Dictionary = {
	&"boss_spawn": &"boss_spawn",
	&"city_boss_spawn": &"city_boss_spawn",
	&"city_boss_swarm": &"city_boss_swarm",
	&"city_boss_death": &"city_boss_death",
}

const Caption = preload("res://audio/caption.gd")
const MODE_MENU: StringName = &"menu"
const MODE_AMBIENT: StringName = &"ambient"
const MODE_BOSS: StringName = &"boss"

const SFX_FILES: Dictionary = {
	&"laser_charge": "laser_charge2.wav",
	&"laser_fire": "laser_fire2.wav",
	&"laser_hit": "laser_hit2.wav",
	&"blast_charge": "blast_charge2.wav",
	&"blast_fire": "blast_fire2.wav",
	&"boss_die": "boss_die2.wav",
	&"core_destroy": "core_destroy.wav",
	&"objective": "objective.wav",
	&"player_shoot": "player_shoot.wav",
	&"boss_shoot": "boss_shoot2.wav",
	&"explosion": "explosion.wav",
	&"core_hit": "core_hit.wav",
	&"collapse": "collapse.wav",
	&"hitmarker": "hitmarker.wav",
	&"hit": "hit.wav",
	&"whoosh": "whoosh.wav",
	&"ride_launch": "ride_launch.wav",
	&"glide_start": "glide_start.wav",
	&"link_open": "link_open.wav",
	&"big_explosion": "big_explosion.wav",
	&"boss_emerge": "boss_emerge.wav",
	&"warden_step": "warden_step.wav",
	&"w_crash1": "w_crash1.wav",
	&"w_crash2": "w_crash2.wav",
	&"w_crash3": "w_crash3.wav",
	&"warden_spit": "warden_spit.wav",
	&"warden_gaze": "warden_gaze.wav",
	&"warden_beam": "warden_beam.wav",
	&"warden_inhale": "warden_inhale.wav",
	&"swarm_slam": "swarm_slam.wav",
	&"warden_burst": "warden_burst.wav",
	&"warden_die": "warden_die.wav",
	&"warden_scrape": "warden_scrape.wav",
	&"dread_groan": "dread_groan.wav",
	&"breaker": "breaker.wav",
	&"warden_roar": "warden_roar.wav",
	&"guns_open": "guns_open.wav",
	&"guns_home": "guns_home.wav",
}

## Sounds that sit under everything else: quieter, ducked by the Warden, and never
## stacked. Seconds before the same one may sound again.
const BOOMS: Dictionary = {
	&"explosion": 0.16, &"big_explosion": 0.30, &"collapse": 0.35, &"blast_fire": 0.3,
	&"laser_fire": 0.2, &"warden_burst": 0.3, &"w_crash1": 0.15, &"w_crash2": 0.15, &"w_crash3": 0.15,
}

var _ambient_player: AudioStreamPlayer
var _fear_player: AudioStreamPlayer
var _fear: float = 0.0
var _fear_target: float = 0.0
var _hush: float = 0.0
var _hush_target: float = 0.0
var _dread_msec: int = -100000
var _floor_msec: int = -100000
var _last_boom: Dictionary = {}
var _boss_player: AudioStreamPlayer
var _ambient_gain: float = 0.0
var _boss_gain: float = 0.0
var _mode: StringName = MODE_MENU
var _poll_accum: float = 0.0

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cache: Dictionary = {}
var _sfx_missing: Dictionary = {}
var _next_voice: int = 0
var _music_enabled: bool = true

var _voice_player: AudioStreamPlayer
var _voice_cache: Dictionary = {}
var _voice_base_db: float = VOICE_DB
var _duck_level: float = 0.0
var _duck_db: float = 0.0
var _voice_trim_db: float = 0.0

var _boss_voice_player: AudioStreamPlayer
var _boss_voice_cache: Dictionary = {}
var _boss_voice_missing: Dictionary = {}
var _boss_voice_current: StringName = &""
var _boss_voice_pending: StringName = &""
var _boss_voice_pending_db: float = 0.0
var _boss_voice_switching: bool = false
var _boss_voice_base_db: float = BOSS_VOICE_DB

var _response_player: AudioStreamPlayer
var _response_cache: Dictionary = {}
var _response_missing: Dictionary = {}
var _response_current: StringName = &""
var _response_pending: StringName = &""
var _response_pending_db: float = 0.0
var _response_last_msec: Dictionary = {}
var _low_response_spent: bool = false
var _response_base_db: float = RESPONSE_DB

var _tension_player: AudioStreamPlayer
var _tension_gain: float = 0.0
var _low_health: bool = false
var _stinger_player: AudioStreamPlayer
var _last_stinger_msec: int = -100000


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "AmbientMusic"
	_ambient_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_ambient_player.volume_db = SILENCE_DB
	add_child(_ambient_player)

	_boss_player = AudioStreamPlayer.new()
	_boss_player.name = "BossMusic"
	_boss_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_boss_player.volume_db = SILENCE_DB
	add_child(_boss_player)

	_fear_player = AudioStreamPlayer.new()
	_fear_player.name = "FearMusic"
	_fear_player.volume_db = SILENCE_DB
	add_child(_fear_player)
	_fear_player.stream = _load_music(MUSIC_FEAR_PATH)
	_ambient_player.stream = _load_music(MUSIC_AMBIENT_PATH)
	_boss_player.stream = _load_music(MUSIC_BOSS_PATH)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "Unit07Narration"
	_voice_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_voice_player.volume_db = SILENCE_DB
	add_child(_voice_player)
	_voice_player.finished.connect(_on_narration_finished)

	_boss_voice_player = AudioStreamPlayer.new()
	_boss_voice_player.name = "BossVoice"
	_boss_voice_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_boss_voice_player.volume_db = SILENCE_DB
	add_child(_boss_voice_player)
	_boss_voice_player.finished.connect(_on_boss_voice_finished)

	_response_player = AudioStreamPlayer.new()
	_response_player.name = "PlayerResponse"
	_response_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_response_player.volume_db = SILENCE_DB
	add_child(_response_player)
	_response_player.finished.connect(_on_response_finished)

	_tension_player = AudioStreamPlayer.new()
	_tension_player.name = "LowHealthTension"
	_tension_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_tension_player.volume_db = SILENCE_DB
	add_child(_tension_player)
	_tension_player.stream = _load_music(TENSION_PATH)

	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "BossEmergeStinger"
	_stinger_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_stinger_player.volume_db = SILENCE_DB
	add_child(_stinger_player)
	if ResourceLoader.exists(STINGER_PATH):
		_stinger_player.stream = load(STINGER_PATH) as AudioStream

	for i in SFX_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "SfxVoice%02d" % i
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		voice.volume_db = SILENCE_DB
		add_child(voice)
		_sfx_players.append(voice)

	for p: AudioStreamPlayer in [_ambient_player, _boss_player, _fear_player, _tension_player]:
		p.bus = &"Music"
	for p: AudioStreamPlayer in [_voice_player, _boss_voice_player, _response_player]:
		p.bus = &"Voice"
	_stinger_player.bus = &"Dread"

	# Pick up the current scene immediately (may already be gameplay in tests).
	_refresh_mode()


## One NaN reaching Master silences the whole game until its sound is over.
## If the output is dead while music or a voice is still going in, cut every 3D
## sound off: whichever one is poisoned, the rest of the game gets its sound back.
func _guard_output(delta: float) -> void:
	# Muted, or the volume at nothing: silence is what was asked for.
	if AudioServer.is_bus_mute(0) or AudioServer.get_bus_volume_db(0) < -60.0:
		_dead_air = 0.0
		return
	var feeding: bool = false
	for b: StringName in [&"Music", &"Voice"]:
		feeding = feeding or AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(b), 0) > -50.0
	_dead_air = _dead_air + delta if feeding and AudioServer.get_bus_peak_volume_left_db(0, 0) < -150.0 else 0.0
	if _dead_air < 0.35:
		return
	_dead_air = -1.0
	push_warning("GameAudio: output was dead; 3D sounds restarted")
	for p in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		(p as AudioStreamPlayer3D).stop()


func _exit_tree() -> void:
	for voice in _sfx_players:
		if is_instance_valid(voice):
			voice.stop()
	if is_instance_valid(_ambient_player):
		_ambient_player.stop()
	if is_instance_valid(_fear_player):
		_fear_player.stop()
	if is_instance_valid(_boss_player):
		_boss_player.stop()
	if is_instance_valid(_voice_player):
		_voice_player.stop()
	_boss_voice_pending = &""
	_boss_voice_pending_db = 0.0
	if is_instance_valid(_boss_voice_player):
		_boss_voice_player.stop()
	_response_pending = &""
	_response_pending_db = 0.0
	if is_instance_valid(_response_player):
		_response_player.stop()
	if is_instance_valid(_tension_player):
		_tension_player.stop()
	if is_instance_valid(_stinger_player):
		_stinger_player.stop()


func _load_music(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var stream: AudioStream = load(path) as AudioStream
	if stream is AudioStreamOggVorbis:
		var ogg := stream as AudioStreamOggVorbis
		ogg.loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		if wav.loop_end <= 0:
			var bytes_per_frame: int = 1
			if wav.format == AudioStreamWAV.FORMAT_16_BITS:
				bytes_per_frame = 2
			var channels: int = 2 if wav.stereo else 1
			wav.loop_end = int(wav.data.size() / (bytes_per_frame * channels))
	return stream


# ---------------------------------------------------------------------------
# Music
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	_poll_accum += delta
	if _poll_accum >= POLL_INTERVAL:
		_poll_accum = 0.0
		_refresh_mode()
	_guard_output(delta)
	_update_music(delta)


func _refresh_mode() -> void:
	if not is_inside_tree():
		return
	var root_node: Window = get_tree().root
	_low_health = _mode != MODE_MENU and _is_player_low_health(root_node)
	var new_mode: StringName = MODE_MENU
	_playing = _is_gameplay_scene(root_node)
	var pad: Variant = null
	var pawn: Node = root_node.get_tree().get_first_node_in_group(&"local_player")
	if pawn != null:
		pad = pawn.get("player_input")
	# In a film the sound was staged round the words already: it only leans back.
	_room_deep = 0.45 if pad is Node and (pad as Node).get("scripted") == true else 1.0
	if _music_enabled:
		if _playing:
			if _is_boss_active(root_node):
				new_mode = MODE_BOSS
			else:
				new_mode = MODE_AMBIENT
	if new_mode != _mode:
		_mode = new_mode
		_on_mode_changed()
		_low_health = new_mode != MODE_MENU and _is_player_low_health(root_node)
		if _mode == MODE_MENU:
			_low_response_spent = false
	# Auto low-hull warning: once per low-health episode, never in menu / while dead.
	if _mode != MODE_MENU:
		if not _low_health:
			_low_response_spent = false
		elif not _low_response_spent:
			play_player_response(&"low")


func _is_gameplay_scene(root: Window) -> bool:
	if root == null:
		return false
	if root.find_child("Datacenter", true, false) != null:
		return true
	if root.find_child("GiantRobot", true, false) != null:
		return true
	# Level scene root or the player pawn (menu only has a decorative PlayerModel).
	if root.find_child("Level", true, false) != null:
		return true
	var pawn: Node = _local_pawn(root)
	return pawn != null and not (pawn is Control)


func _is_boss_active(root: Window) -> bool:
	if root == null:
		return false
	var street: Node = root.find_child("CityEncounter", true, false)
	if street != null and street.has_method(&"is_squad_active") and bool(street.call(&"is_squad_active")):
		return true
	var boss: Node = root.find_child("GiantRobot", true, false)
	if boss == null or not is_instance_valid(boss) or boss.is_queued_for_deletion():
		return false
	if boss is Node3D and not (boss as Node3D).visible:
		return false
	if boss is CanvasItem and not (boss as CanvasItem).visible:
		return false
	# Prefer the boss's own liveness check when available.
	if boss.has_method("is_alive"):
		var alive: Variant = boss.call("is_alive")
		if alive is bool:
			return alive
	# Fall back to the state enum: DORMANT=0, EMERGING=1, ACTIVE=2, DEAD=3.
	var state_value: Variant = boss.get("state")
	if state_value is int:
		return state_value == 1 or state_value == 2
	return true


func _on_mode_changed() -> void:
	match _mode:
		MODE_AMBIENT:
			if _ambient_player.stream != null and not _ambient_player.playing:
				_ambient_player.volume_db = SILENCE_DB
				_ambient_player.play()
		MODE_BOSS:
			if _boss_player.stream != null and not _boss_player.playing:
				_boss_player.volume_db = SILENCE_DB
				_boss_player.play()
			_play_boss_stinger()
		_:
			# Menu / no gameplay: all layers fade out, players stop once silent.
			if _stinger_player != null:
				_stinger_player.stop()
			_stop_boss_voice_internal()
			_stop_player_response_internal()
			_low_response_spent = false
			_response_last_msec.clear()


func _play_boss_stinger() -> void:
	if not _music_enabled or _stinger_player == null or _stinger_player.stream == null:
		return
	var now_msec: int = Time.get_ticks_msec()
	if now_msec - _last_stinger_msec < int(STINGER_MIN_INTERVAL * 1000.0):
		return
	_last_stinger_msec = now_msec
	_stinger_player.stop()
	_stinger_player.volume_db = STINGER_DB
	_stinger_player.play()


func _local_pawn(root: Window) -> Node:
	var pawn := root.get_tree().get_first_node_in_group(&"local_player")
	if pawn != null:
		return pawn
	var direct: Node = root.find_child("Player", true, false)
	if direct != null:
		return direct
	# Fallback for scenes where the pawn is renamed: the player is the only CharacterBody3D
	# that implements both damage entry points.
	for node in root.find_children("*", "CharacterBody3D", true, false):
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("apply_laser_damage") and node.has_method("apply_blast_damage"):
			return node
	return null


func _is_player_low_health(root: Window) -> bool:
	if root == null:
		return false
	var pawn: Node = _local_pawn(root)
	if pawn == null or not is_instance_valid(pawn) or pawn.is_queued_for_deletion():
		return false
	var hp: Variant = pawn.get("health")
	var hp_max: Variant = pawn.get("max_health")
	if not ((hp is float or hp is int) and (hp_max is float or hp_max is int)):
		return false
	var current: float = float(hp)
	var maximum: float = float(hp_max)
	if maximum <= 0.0 or current <= 0.0:
		return false
	return current / maximum <= LOW_HEALTH_FRACTION


func _update_music(delta: float) -> void:
	if _ambient_player == null or _boss_player == null:
		return
	var ambient_target: float = 1.0 if (_mode == MODE_AMBIENT and _music_enabled) else 0.0
	var boss_target: float = 1.0 if (_mode == MODE_BOSS and _music_enabled) else 0.0
	var fade_step: float = delta / maxf(FADE_TIME, 0.01)

	_ambient_gain = move_toward(_ambient_gain, ambient_target, fade_step)
	_boss_gain = move_toward(_boss_gain, boss_target, fade_step)

	var narration_on: bool = _voice_player != null and _voice_player.playing
	if _mode == MODE_MENU and _voice_player != null and _voice_player.playing:
		_voice_player.stop()
		narration_on = false
	var boss_voice_on: bool = _boss_voice_player != null and _boss_voice_player.playing
	if _mode == MODE_MENU and _boss_voice_player != null and (_boss_voice_player.playing or _boss_voice_pending != &""):
		_stop_boss_voice_internal()
		boss_voice_on = false
	var response_on: bool = _response_player != null and _response_player.playing
	if _mode == MODE_MENU and _response_player != null and (_response_player.playing or _response_pending != &""):
		_stop_player_response_internal()
		response_on = false
	# Music ducks for any speaker; narration takes precedence when voices overlap.
	_duck_level = move_toward(_duck_level, 1.0 if (narration_on or boss_voice_on or response_on or _floor_held()) else 0.0, delta / 0.25)
	# The noise steps back too while there is something to hear.
	# Down fast, so the first word is heard; back slowly, so the gap between two lines does not pump.
	var said: bool = narration_on or boss_voice_on or response_on or _talking()
	_room = move_toward(_room, _room_deep if said and _playing else 0.0, delta / (0.12 if said else 0.6))
	if not is_equal_approx(_room, _room_was):
		_room_was = _room
		if _room_amps.is_empty():
			# Its own stage: the Warden's silences move the bus faders themselves.
			# Words live above the blow: the weight of a hit stays, the noise on top of it steps back.
			for b: StringName in [&"SFX", &"Boom", &"Dread"]:
				var shelf := AudioEffectHighShelfFilter.new()
				shelf.cutoff_hz = 240.0
				shelf.resonance = 0.5
				shelf.gain = 1.0
				var amp := AudioEffectAmplify.new()
				AudioServer.add_bus_effect(AudioServer.get_bus_index(b), shelf)
				AudioServer.add_bus_effect(AudioServer.get_bus_index(b), amp)
				_room_shelves.append(shelf)
				_room_amps.append(amp)
			_score_amp = AudioEffectAmplify.new()
			AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Music"), _score_amp)
		for i in _room_amps.size():
			_room_amps[i].volume_db = -ROOM_DUCK_DB * _room * ROOM_SHARE[i]
			_room_shelves[i].gain = db_to_linear(-ROOM_CLEAR_DB * _room * ROOM_SHARE[i])
		# The Origin plays its own music, which nothing here turns down.
		_score_amp.volume_db = -SCORE_DUCK_DB * _room if not _music_enabled else 0.0
	var duck_goal_db: float = NARRATION_DUCK_DB if narration_on else (BOSS_VOICE_DUCK_DB if boss_voice_on else (RESPONSE_DUCK_DB if response_on else (TALK_DUCK_DB if _floor_held() else 0.0)))
	_duck_db = move_toward(_duck_db, duck_goal_db, delta * (absf(NARRATION_DUCK_DB) / 0.25))
	# The Warden's reports expire, so the hush can never get stuck.
	if Time.get_ticks_msec() - _dread_msec > 300:
		_fear_target = 0.0
		_hush_target = 0.0
	_fear = lerpf(_fear, _fear_target, 1.0 - exp(-(5.0 if _fear_target > _fear else 0.9) * delta))
	_hush = move_toward(_hush, _hush_target, delta * (7.0 if _hush_target > _hush else 1.6))
	var duck_db: float = _duck_db - 38.0 * _hush

	# Keep stacked speech channels from piling peaks into the Master bus: trim every active
	# speech channel by VOICE_OVERLAP_TRIM_DB per extra simultaneous speaker.
	var active_speakers: int = (1 if narration_on else 0) + (1 if boss_voice_on else 0) + (1 if response_on else 0)
	var trim_target_db: float = VOICE_OVERLAP_TRIM_DB * float(maxi(0, active_speakers - 1))
	_voice_trim_db = move_toward(_voice_trim_db, trim_target_db, delta * (absf(VOICE_OVERLAP_TRIM_DB) / maxf(VOICE_OVERLAP_SMOOTH_S, 0.01)))
	if narration_on:
		_voice_player.volume_db = _voice_base_db + _voice_trim_db
	if boss_voice_on:
		_boss_voice_player.volume_db = _boss_voice_base_db + _voice_trim_db
	if response_on:
		_response_player.volume_db = _response_base_db + _voice_trim_db

	_apply_music_volume(_ambient_player, _ambient_gain, AMBIENT_DB, ambient_target > 0.0, duck_db)
	_apply_music_volume(_boss_player, _boss_gain, BOSS_DB, boss_target > 0.0, duck_db)

	_apply_music_volume(_fear_player, _boss_gain * _fear, FEAR_DB, boss_target > 0.0, duck_db)

	# Low-health tension layer: fades in over whichever gameplay music is active.
	var tension_target: float = 1.0 if (_mode != MODE_MENU and _low_health and _music_enabled) else 0.0
	_tension_gain = move_toward(_tension_gain, tension_target, delta / 0.45)
	if _tension_player != null:
		_apply_music_volume(_tension_player, _tension_gain, TENSION_DB, tension_target > 0.0, duck_db * 0.6)


func _apply_music_volume(player: AudioStreamPlayer, gain: float, base_db: float, wanted: bool, duck_db: float = 0.0) -> void:
	if gain > 0.0005:
		if player.stream != null and not player.playing:
			player.play()
		player.volume_db = base_db + linear_to_db(gain) + duck_db
	elif player.playing and not wanted:
		player.stop()
		player.volume_db = SILENCE_DB
	else:
		player.volume_db = SILENCE_DB


## Reported every frame by the Warden. `fear` 0..1 brings in the strings; `hush` 0..1
## pulls all music out, because the frightening part is the silence before.
func set_dread(fear: float, hush: float) -> void:
	_fear_target = clampf(fear, 0.0, 1.0)
	_hush_target = clampf(hush, 0.0, 1.0)
	_dread_msec = Time.get_ticks_msec()


## A scripted conversation (audio/talk.gd) has the floor: music dips, quips wait.
## `speaking`: somebody is saying something right now, so the noise steps back as well.
func hold_floor(speaking: bool = false) -> void:
	_floor_msec = Time.get_ticks_msec()
	if speaking:
		_talk_msec = _floor_msec


var _dead_air: float = 0.0
var _room: float = 0.0
var _room_was: float = 0.0
var _room_deep: float = 1.0
var _room_amps: Array[AudioEffectAmplify] = []
var _room_shelves: Array[AudioEffectHighShelfFilter] = []
var _score_amp: AudioEffectAmplify
var _talk_msec: int = -100000
var _playing: bool = false ## in the game itself, whoever is playing the music


func _floor_held() -> bool:
	return Time.get_ticks_msec() - _floor_msec < 250


func _talking() -> bool:
	return Time.get_ticks_msec() - _talk_msec < 120


## Current music mode: &"menu", &"ambient" or &"boss".
func get_music_mode() -> StringName:
	return _mode


## Enable/disable gameplay music (SFX unaffected).
func set_music_enabled(enabled: bool) -> void:
	_music_enabled = enabled
	_refresh_mode()


# ---------------------------------------------------------------------------
# SFX
# ---------------------------------------------------------------------------
## Play a one-shot sound by name. Overlapping calls share a small voice pool.
## volume_db is the caller's relative level; global headroom and a density trim for busy
## pools are applied internally so stacked combat SFX stay clean.
func play_sfx(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = _get_sfx_stream(sfx_name)
	if stream == null:
		return
	if _sfx_players.is_empty():
		return
	var boom: bool = BOOMS.has(sfx_name)
	if boom:
		var now: int = Time.get_ticks_msec()
		if now - int(_last_boom.get(sfx_name, -100000)) < int(BOOMS[sfx_name] * 1000.0):
			return
		_last_boom[sfx_name] = now
	var active_before: int = 0
	for other in _sfx_players:
		if other.playing:
			active_before += 1
	var density_trim: float = clampf(
		float(active_before - SFX_DENSITY_FREE_VOICES) * SFX_DENSITY_TRIM_PER_VOICE_DB,
		SFX_DENSITY_TRIM_MAX_DB, 0.0)
	var voice: AudioStreamPlayer = _pick_voice()
	voice.bus = &"Boom" if boom else &"SFX"
	voice.stream = stream
	voice.volume_db = volume_db + SFX_HEADROOM_DB + density_trim
	voice.pitch_scale = clampf(pitch, 0.25, 4.0)
	voice.play()


## Stop every currently playing SFX voice.
func stop_all_sfx() -> void:
	for voice in _sfx_players:
		if is_instance_valid(voice):
			voice.stop()


func _get_sfx_stream(sfx_name: StringName) -> AudioStream:
	if _sfx_cache.has(sfx_name):
		return _sfx_cache[sfx_name] as AudioStream
	if not SFX_FILES.has(sfx_name):
		if not _sfx_missing.has(sfx_name):
			_sfx_missing[sfx_name] = true
			push_warning("GameAudio.play_sfx: unknown sound '%s'" % String(sfx_name))
		return null
	var path: String = SFX_DIR + String(SFX_FILES[sfx_name])
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		if not _sfx_missing.has(sfx_name):
			_sfx_missing[sfx_name] = true
			push_warning("GameAudio.play_sfx: missing audio resource '%s'" % path)
		return null
	_sfx_cache[sfx_name] = stream
	return stream


func _pick_voice() -> AudioStreamPlayer:
	var count: int = _sfx_players.size()
	for i in count:
		var idx: int = (_next_voice + i) % count
		if not _sfx_players[idx].playing:
			_next_voice = (idx + 1) % count
			return _sfx_players[idx]
	# All busy: the one that would be missed least, quiet and nearly over.
	var stolen: int = 0
	var least: float = INF
	for i in count:
		var v: AudioStreamPlayer = _sfx_players[i]
		var gone: float = v.get_playback_position() / maxf(v.stream.get_length(), 0.05)
		var worth: float = v.volume_db - 30.0 * gone + (6.0 if v.bus == &"Boom" else 0.0)
		if worth < least:
			least = worth
			stolen = i
	return _sfx_players[stolen]


# ---------------------------------------------------------------------------
# Pace internal narration (voice lines)
# ---------------------------------------------------------------------------
## Play one of Pace's internal monologue lines: &"intro", &"reminder", &"activation".
## volume_db is an offset (dB) on top of VOICE_DB; overlapping speakers auto-trim slightly.
func play_narration(narration_name: StringName, volume_db: float = 0.0) -> void:
	if _voice_player == null:
		return
	var stream: AudioStream = _get_voice_stream(narration_name)
	if stream == null:
		return
	# Narration has priority: clear any response currently speaking or waiting.
	_stop_player_response_internal()
	_voice_base_db = VOICE_DB + volume_db
	_voice_player.stop()
	_voice_player.stream = stream
	_voice_player.volume_db = _voice_base_db + _voice_trim_db
	_voice_player.play()
	Caption.tell(self, StringName(String(VOICE_FILES[narration_name]).get_basename()), _voice_player)


func stop_narration() -> void:
	if _voice_player != null:
		_voice_player.stop()


func is_narration_playing() -> bool:
	return _voice_player != null and _voice_player.playing


func _get_voice_stream(narration_name: StringName) -> AudioStream:
	if _voice_cache.has(narration_name):
		return _voice_cache[narration_name] as AudioStream
	if not VOICE_FILES.has(narration_name):
		push_warning("GameAudio.play_narration: unknown line '%s'" % String(narration_name))
		return null
	var path: String = VOICE_DIR + String(VOICE_FILES[narration_name])
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		push_warning("GameAudio.play_narration: missing voice resource '%s'" % path)
		return null
	_voice_cache[narration_name] = stream
	return stream


# ---------------------------------------------------------------------------
# Giant boss robot voice lines
# ---------------------------------------------------------------------------
## Play a boss line: &"boss_spawn", &"boss_laser", &"boss_blast", &"boss_hurt", &"boss_rage", &"boss_death".
## volume_db is an offset (dB) on top of BOSS_VOICE_DB.
## One boss line plays at a time. A playing line is interrupted only by a line of equal or
## higher priority (boss_death > boss_rage > boss_spawn > boss_hurt > boss_blast > boss_laser);
## a lower-priority request waits and plays once the current line finishes.
func play_boss_voice(line_name: StringName, volume_db: float = 0.0) -> void:
	if _boss_voice_player == null:
		return
	var stream: AudioStream = _get_boss_voice_stream(line_name)
	if stream == null:
		return
	var new_priority: int = int(BOSS_VOICE_PRIORITY.get(line_name, 0))
	# Pace is in the middle of a sentence: it lets him finish, unless it is dying.
	if new_priority >= 100:
		_stop_player_response_internal()
	elif _response_player != null and _response_player.playing and not _boss_voice_player.playing:
		if new_priority > int(BOSS_VOICE_PRIORITY.get(_boss_voice_pending, -1)):
			_boss_voice_pending = line_name
			_boss_voice_pending_db = volume_db
		return
	if _boss_voice_player.playing:
		var current_priority: int = int(BOSS_VOICE_PRIORITY.get(_boss_voice_current, -1))
		if new_priority >= current_priority:
			_boss_voice_pending = &""
			_boss_voice_pending_db = 0.0
			_start_boss_voice(line_name, stream, volume_db)
		else:
			var pending_priority: int = int(BOSS_VOICE_PRIORITY.get(_boss_voice_pending, -1))
			if new_priority > pending_priority:
				_boss_voice_pending = line_name
				_boss_voice_pending_db = volume_db
	else:
		_boss_voice_pending = &""
		_boss_voice_pending_db = 0.0
		_start_boss_voice(line_name, stream, volume_db)


## Stop the current boss line and discard any pending one.
func stop_boss_voice() -> void:
	_stop_boss_voice_internal()


## True while a boss line is playing or waiting to play.
func is_boss_voice_playing() -> bool:
	return _boss_voice_player != null and (_boss_voice_player.playing or _boss_voice_pending != &"")


## Name of the boss line currently playing, or &"" when silent.
func get_boss_voice_line() -> StringName:
	if _boss_voice_player != null and _boss_voice_player.playing:
		return _boss_voice_current
	return &""


func _start_boss_voice(line_name: StringName, stream: AudioStream, volume_db: float) -> void:
	_boss_voice_current = line_name
	_boss_voice_switching = true
	_boss_voice_player.stop()
	_boss_voice_switching = false
	_boss_voice_player.stream = stream
	_boss_voice_base_db = BOSS_VOICE_DB + volume_db
	_boss_voice_player.volume_db = _boss_voice_base_db + _voice_trim_db
	_boss_voice_player.play()
	Caption.tell(self, StringName(String(BOSS_VOICE_FILES[line_name]).get_basename()), _boss_voice_player)


func _stop_boss_voice_internal() -> void:
	_boss_voice_pending = &""
	_boss_voice_pending_db = 0.0
	_boss_voice_current = &""
	if _boss_voice_player != null and _boss_voice_player.playing:
		_boss_voice_switching = true
		_boss_voice_player.stop()
		_boss_voice_switching = false


func _on_boss_voice_finished() -> void:
	if _boss_voice_switching:
		return
	var finished_line: StringName = _boss_voice_current
	# Start a waiting lower-priority boss line first (if any).
	if _boss_voice_pending != &"" and _mode != MODE_MENU:
		var next_line: StringName = _boss_voice_pending
		var next_db: float = _boss_voice_pending_db
		_boss_voice_pending = &""
		_boss_voice_pending_db = 0.0
		var stream: AudioStream = _get_boss_voice_stream(next_line)
		if stream != null:
			_start_boss_voice(next_line, stream, next_db)
	# Then let Pace fire the matching quip for the boss line that just finished.
	if finished_line != &"" and _mode != MODE_MENU and AUTO_RESPONSE_FOR_BOSS.has(finished_line):
		play_player_response(AUTO_RESPONSE_FOR_BOSS[finished_line] as StringName)


func _get_boss_voice_stream(line_name: StringName) -> AudioStream:
	if _boss_voice_cache.has(line_name):
		return _boss_voice_cache[line_name] as AudioStream
	if not BOSS_VOICE_FILES.has(line_name):
		if not _boss_voice_missing.has(line_name):
			_boss_voice_missing[line_name] = true
			push_warning("GameAudio.play_boss_voice: unknown line '%s'" % String(line_name))
		return null
	var path: String = VOICE_DIR + String(BOSS_VOICE_FILES[line_name])
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		if not _boss_voice_missing.has(line_name):
			_boss_voice_missing[line_name] = true
			push_warning("GameAudio.play_boss_voice: missing voice resource '%s'" % path)
		return null
	_boss_voice_cache[line_name] = stream
	return stream


# ---------------------------------------------------------------------------
# Pace in-combat responses (quips)
# ---------------------------------------------------------------------------
## Play a Pace combat quip: &"boss_spawn", &"boss_laser", &"boss_blast", &"boss_rage",
## &"boss_death", &"hurt", &"low", &"death", &"city_boss_spawn", &"city_boss_swarm",
## &"city_boss_death".
## volume_db is an offset (dB) on top of RESPONSE_DB.
## Never overlaps narration (queued while narration plays, except &"hurt" which is dropped),
## skipped in menu or while the player is dead (except &"death"), and rate-limited per line.
func play_player_response(line_name: StringName, volume_db: float = 0.0) -> void:
	if _response_player == null or _mode == MODE_MENU:
		return
	var stream: AudioStream = _get_response_stream(line_name)
	if stream == null:
		return
	if line_name != &"death" and (_floor_held() or _is_player_dead()):
		return
	if _is_response_on_cooldown(line_name):
		return
	var new_priority: int = int(RESPONSE_PRIORITY.get(line_name, 0))
	var narration_on: bool = _voice_player != null and _voice_player.playing
	if line_name == &"hurt":
		# Low-priority yelps are dropped if anything else is speaking; never queued.
		if narration_on or _response_player.playing or _response_pending != &"":
			return
		_response_pending = &""
		_response_pending_db = 0.0
		_begin_player_response(line_name, stream, volume_db)
		return
	if narration_on:
		# Narration is never interrupted or overlapped: wait for it to finish.
		_queue_response_pending(line_name, volume_db, new_priority)
		return
	if _response_player.playing:
		var current_priority: int = int(RESPONSE_PRIORITY.get(_response_current, -1))
		if new_priority >= current_priority:
			_response_pending = &""
			_response_pending_db = 0.0
			_begin_player_response(line_name, stream, volume_db)
		else:
			_queue_response_pending(line_name, volume_db, new_priority)
	else:
		_response_pending = &""
		_response_pending_db = 0.0
		_begin_player_response(line_name, stream, volume_db)


## Stop the current response and discard any pending one.
func stop_player_response() -> void:
	_stop_player_response_internal()


## True while a response is playing or waiting to play.
func is_player_response_playing() -> bool:
	return _response_player != null and (_response_player.playing or _response_pending != &"")


## Name of the response currently playing, or &"" when silent.
func get_player_response_line() -> StringName:
	if _response_player != null and _response_player.playing:
		return _response_current
	return &""


func _queue_response_pending(line_name: StringName, volume_db: float, new_priority: int) -> void:
	var pending_priority: int = int(RESPONSE_PRIORITY.get(_response_pending, -1))
	if new_priority > pending_priority:
		_response_pending = line_name
		_response_pending_db = volume_db


func _begin_player_response(line_name: StringName, stream: AudioStream, volume_db: float) -> void:
	_response_current = line_name
	_response_player.stop()
	_response_player.stream = stream
	_response_base_db = RESPONSE_DB + volume_db
	_response_player.volume_db = _response_base_db + _voice_trim_db
	_response_player.play()
	Caption.tell(self, StringName(String(RESPONSE_FILES[line_name]).get_basename()), _response_player)
	_response_last_msec[line_name] = Time.get_ticks_msec()
	if line_name == &"low":
		_low_response_spent = true


func _stop_player_response_internal() -> void:
	_response_pending = &""
	_response_pending_db = 0.0
	_response_current = &""
	if _response_player != null and _response_player.playing:
		_response_player.stop()


func _is_response_on_cooldown(line_name: StringName) -> bool:
	var cooldown: float = float(RESPONSE_COOLDOWNS.get(line_name, 0.0))
	if cooldown <= 0.0:
		return false
	if not _response_last_msec.has(line_name):
		return false
	var elapsed: float = float(Time.get_ticks_msec() - int(_response_last_msec[line_name])) / 1000.0
	return elapsed < cooldown


func _on_narration_finished() -> void:
	if _response_pending == &"" or _mode == MODE_MENU or _response_player == null:
		return
	if _voice_player != null and _voice_player.playing:
		return
	var next_line: StringName = _response_pending
	var next_db: float = _response_pending_db
	_response_pending = &""
	_response_pending_db = 0.0
	if next_line != &"death" and _is_player_dead():
		return
	var stream: AudioStream = _get_response_stream(next_line)
	if stream != null:
		_begin_player_response(next_line, stream, next_db)


func _on_response_finished() -> void:
	if _boss_voice_pending != &"" and _mode != MODE_MENU and not _boss_voice_player.playing:
		var its: StringName = _boss_voice_pending
		_boss_voice_pending = &""
		var said: AudioStream = _get_boss_voice_stream(its)
		if said != null:
			_start_boss_voice(its, said, _boss_voice_pending_db)
			return
	if _response_pending == &"" or _mode == MODE_MENU:
		return
	if _voice_player != null and _voice_player.playing:
		return
	var next_line: StringName = _response_pending
	var next_db: float = _response_pending_db
	_response_pending = &""
	_response_pending_db = 0.0
	if next_line != &"death" and _is_player_dead():
		return
	var stream: AudioStream = _get_response_stream(next_line)
	if stream != null:
		_begin_player_response(next_line, stream, next_db)


func _is_player_dead() -> bool:
	if not is_inside_tree():
		return false
	var pawn: Node = _local_pawn(get_tree().root)
	if pawn == null or not is_instance_valid(pawn) or pawn.is_queued_for_deletion():
		return false
	var hp: Variant = pawn.get("health")
	if hp is float or hp is int:
		return float(hp) <= 0.0
	return false


func _get_response_stream(line_name: StringName) -> AudioStream:
	if _response_cache.has(line_name):
		return _response_cache[line_name] as AudioStream
	if not RESPONSE_FILES.has(line_name):
		if not _response_missing.has(line_name):
			_response_missing[line_name] = true
			push_warning("GameAudio.play_player_response: unknown line '%s'" % String(line_name))
		return null
	var path: String = VOICE_DIR + String(RESPONSE_FILES[line_name])
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		if not _response_missing.has(line_name):
			_response_missing[line_name] = true
			push_warning("GameAudio.play_player_response: missing voice resource '%s'" % path)
		return null
	_response_cache[line_name] = stream
	return stream
