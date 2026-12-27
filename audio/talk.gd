extends Node
## One conversation, one voice at a time. Lines wait their turn and follow each
## other without dead air; while anyone here is speaking the music dips and the
## player's own yelps and quips stay out of it.

const VoiceLight = preload("res://player/voice_light.gd")
const GAP: float = 0.22
const WET: String = "res://audio/voice_wet/%s.ogg"
## Level by speaker, matched to how loud each was recorded.
const LEVEL: Dictionary = {"ny": 3.0, "me": 5.5, "poem": 4.5, "vo": 5.0, "swarm": 5.0, "unit07": 3.0, "fake": 1.0, "radio": 3.0, "city": 3.0, "rsi": 2.0, "keeper": 2.0, "maya": 3.0, "under": 4.0, "gen": 2.0, "news": 1.0}

var _queue: Array[StringName] = []
var _voice: AudioStreamPlayer
var _wet: AudioStreamPlayer ## the room around the man at the desk, beside his line: it may ring on, and nothing waits for it
var _wait: float = 0.0
var current: StringName = &""

const Caption = preload("res://audio/caption.gd")


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"Voice"
	_voice.finished.connect(func() -> void:
		current = &""
		VoiceLight.line = &""
		_wait = GAP)
	add_child(_voice)
	_wet = AudioStreamPlayer.new()
	_wet.bus = &"Voice"
	add_child(_wet)


## File names in audio/voice, in the order they are to be said.
func say(lines: Array, wait: float = 0.0) -> void:
	for l: StringName in lines:
		_queue.append(l)
		# Read off the disk before its turn comes, so no frame waits for it.
		ResourceLoader.load_threaded_request("res://audio/voice/%s.wav" % l)
		if ResourceLoader.exists(WET % l):
			ResourceLoader.load_threaded_request(WET % l)
	_wait = maxf(_wait, wait)


## Drop whatever has not been said yet and let this in next.
func cut_to(lines: Array) -> void:
	_queue.clear()
	# The last word of a line is never cut in half.
	if _voice.playing and _voice.stream.get_length() - _voice.get_playback_position() > 0.9:
		_voice.stop()
		_wet.stop()
		current = &""
	_wait = 0.0
	say(lines)


func busy() -> bool:
	return _voice.playing or not _queue.is_empty()


func hush() -> void:
	_queue.clear()
	_voice.stop()
	_wet.stop()
	current = &""
	VoiceLight.line = &""


func _process(delta: float) -> void:
	if not busy():
		return
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"hold_floor", _voice.playing)
	if _voice.playing:
		return
	_wait -= delta
	if _wait > 0.0 or (ga != null and (ga.call(&"is_narration_playing") or ga.call(&"is_boss_voice_playing"))):
		return
	current = _queue.pop_front()
	_voice.stream = ResourceLoader.load_threaded_get("res://audio/voice/%s.wav" % current)
	_voice.volume_db = LEVEL.get(String(current).get_slice("_", 0), 0.0)
	VoiceLight.line = current
	VoiceLight.voice = _voice
	if ResourceLoader.exists(WET % current):
		_wet.stream = ResourceLoader.load_threaded_get(WET % current)
		_voice.volume_db -= 3.6 # the two of them together are as loud as he was alone
		_wet.volume_db = _voice.volume_db
		_wet.play()
	_voice.play()
	Caption.tell(self, current, _voice)
