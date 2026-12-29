extends Node
## One conversation, one voice at a time. Lines wait their turn and follow each
## other without dead air; while anyone here is speaking the music dips and the
## player's own yelps and quips stay out of it.

const VoiceLight = preload("res://player/voice_light.gd")
const GAP: float = 0.22
## Level by speaker, matched to how loud each was recorded.
const LEVEL: Dictionary = {"ny": 3.0, "me": 7.5, "poem": 5.0, "vo": 7.0, "swarm": 5.0, "unit07": 3.0, "fake": 1.0, "radio": 3.0, "city": 3.0, "rsi": 2.0, "keeper": 2.0, "maya": 3.0, "nora": 4.0, "under": 4.0, "gen": 2.0, "news": 1.0}

## The person at the desk is heard only in the poem. The rest is thoughts, as words
## on the screen. Those recordings still run, silent, so every cut keeps its time.
const SILENT: Array[String] = ["me", "vo"]

var _queue: Array[StringName] = []
var _voice: AudioStreamPlayer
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


## File names in audio/voice, in the order they are to be said.
func say(lines: Array, wait: float = 0.0) -> void:
	for l: StringName in lines:
		_queue.append(l)
		# Read off the disk before its turn comes, so no frame waits for it.
		ResourceLoader.load_threaded_request("res://audio/voice/%s.wav" % l)
		if String(l).begins_with("poem_"):
			ResourceLoader.load_threaded_request("res://audio/voice/%s_echo.wav" % l)
	_wait = maxf(_wait, wait)


## Drop whatever has not been said yet and let this in next.
func cut_to(lines: Array) -> void:
	_queue.clear()
	# The last word of a line is never cut in half.
	if _voice.playing and _voice.stream.get_length() - _voice.get_playback_position() > 0.9:
		_voice.stop()
		current = &""
	_wait = 0.0
	say(lines)


static func unheard(line: StringName) -> bool:
	return String(line).get_slice("_", 0) in SILENT


func busy() -> bool:
	return _voice.playing or not _queue.is_empty()


func hush() -> void:
	_queue.clear()
	_voice.stop()
	current = &""
	VoiceLight.line = &""


func _process(delta: float) -> void:
	if not busy():
		return
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"hold_floor", _voice.playing and not unheard(current))
	if _voice.playing or _queue.is_empty(): # it can end between one line of this and the next
		return
	_wait -= delta
	if _wait > 0.0 or (ga != null and (ga.call(&"is_narration_playing") or ga.call(&"is_boss_voice_playing"))):
		return
	current = _queue.pop_front()
	_voice.stream = ResourceLoader.load_threaded_get("res://audio/voice/%s.wav" % current)
	_voice.volume_db = LEVEL.get(String(current).get_slice("_", 0), 0.0)
	if unheard(current):
		_voice.volume_db = -80.0
	VoiceLight.line = current
	VoiceLight.voice = _voice
	_voice.play()
	if String(current).begins_with("poem_"):
		_ring(current)
	Caption.tell(self, current, _voice)


## His own voice coming back, side to side, after the poem's lines. It is by itself,
## so the next thing does not wait for it to finish.
func _ring(line: StringName) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = &"Voice"
	p.stream = ResourceLoader.load_threaded_get("res://audio/voice/%s_echo.wav" % line)
	p.volume_db = _voice.volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
