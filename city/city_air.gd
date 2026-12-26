extends Node3D
## What the city sounds like to somebody standing in it: the street by day, the
## wind and the sirens once the grid is down, and every shot coming back off the
## buildings a moment later. Heard only while the city is there to be seen.

const DAY_DB: float = -5.0
const STORM_DB: float = -3.0
const OFF_DB: float = -80.0
## The buses things go off on. Voices do not come back: they have to be understood.
const ECHOES: Array[StringName] = [&"Player", &"Dread", &"Boom"]

## The air has its own bus. In the fight somebody is always talking, and what makes
## room for words on the others would leave him standing in a silent street.
const ROOM_DB: float = 0.8

var storm: float = 0.0 ## 0 an ordinary day, 1 it is over the city
var indoors: float = 0.0 ## 1 behind glass: none of it gets in
var hush: float = 0.0 ## 1 everything holds its breath

var _day: AudioStreamPlayer
var _storm: AudioStreamPlayer
var _in: float = 0.0
var _still: float = 0.0
var _echo: Array[AudioEffectDelay] = []


func _ready() -> void:
	_day = _bed("res://city/real/city_ambience.ogg")
	_storm = _bed("res://audio/sfx/city_storm.ogg")
	visibility_changed.connect(_heard)
	_heard()


func _bed(path: String) -> AudioStreamPlayer:
	var st := load(path) as AudioStreamOggVorbis
	st.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.bus = &"Air"
	p.volume_db = OFF_DB
	add_child(p)
	return p


func _heard() -> void:
	var on: bool = is_visible_in_tree()
	set_process(on)
	for p: AudioStreamPlayer in [_day, _storm]:
		if on != p.playing:
			if on:
				p.play()
			else:
				p.stop()
	if on:
		_walls_up()
	else:
		_walls_down()


## The near side of the street, then the far side, and less of it.
func _walls_up() -> void:
	if not _echo.is_empty():
		return
	for b: StringName in ECHOES:
		var e := AudioEffectDelay.new()
		e.dry = 1.0
		e.tap1_active = true
		e.tap1_delay_ms = 165.0
		e.tap1_level_db = OFF_DB
		e.tap1_pan = -0.55
		e.tap2_active = true
		e.tap2_delay_ms = 340.0
		e.tap2_level_db = OFF_DB
		e.tap2_pan = 0.65
		e.feedback_active = false
		AudioServer.add_bus_effect(AudioServer.get_bus_index(b), e)
		_echo.append(e)


func _walls_down() -> void:
	for i in _echo.size():
		var bus: int = AudioServer.get_bus_index(ECHOES[i])
		for k in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, k) == _echo[i]:
				AudioServer.remove_bus_effect(bus, k)
	_echo.clear()


func _process(delta: float) -> void:
	_in = move_toward(_in, indoors, delta / 0.35)
	_still = move_toward(_still, hush, delta / 0.5)
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Air"), -1.5 - ROOM_DB * float(ga.get(&"_room")) if ga != null else -1.5)
	var open: float = (1.0 - _in) * (1.0 - 0.75 * _still)
	_day.volume_db = _toward(_day.volume_db, DAY_DB, (1.0 - storm) * open, delta)
	_storm.volume_db = _toward(_storm.volume_db, STORM_DB, sqrt(storm) * open, delta)
	for e: AudioEffectDelay in _echo:
		e.tap1_level_db = linear_to_db(maxf(1.0 - _in, 0.0001)) - 13.0
		e.tap2_level_db = linear_to_db(maxf(1.0 - _in, 0.0001)) - 18.0


static func _toward(was: float, full: float, k: float, delta: float) -> float:
	return lerpf(was, full + linear_to_db(maxf(k, 0.0001)), 1.0 - exp(-4.0 * delta))


func _exit_tree() -> void:
	_walls_down()
