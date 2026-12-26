extends AudioStreamPlayer
## What a place sounds like with nobody in it. It goes on the Air bus, which no
## voice, shot or blow ever turns down: whatever happens in the room, the room is still there.
## It comes up when the place is up, and goes when the place is put away.

var _place: Node3D
var _full: float = 0.0
var _k: float = 0.0


static func add(to: Node3D, path: String, db: float) -> AudioStreamPlayer:
	var st: AudioStream = load(path)
	if st is AudioStreamWAV:
		(st as AudioStreamWAV).loop_end = int(st.get_length() * (st as AudioStreamWAV).mix_rate)
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	else:
		(st as AudioStreamOggVorbis).loop = true
	var p := new()
	p.name = "RoomAir"
	p.stream = st
	p.bus = &"Air"
	p._place = to
	p._full = db
	p.volume_db = -60.0
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	to.add_child(p)
	return p


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var here: bool = _place.is_visible_in_tree() and _place.can_process()
	_k = move_toward(_k, 1.0 if here else 0.0, delta / (2.0 if here else 0.8))
	if _k <= 0.0:
		if playing:
			stop()
		return
	volume_db = _full + linear_to_db(_k)
	if not playing:
		play()
