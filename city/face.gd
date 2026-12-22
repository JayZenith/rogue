extends SkeletonModifier3D
## A mouth that says what the voice is saying. Every line was read ahead of time
## (tools/sound/mouths.py): when each sound happens, and the shape that makes it.

const VoiceLight = preload("res://player/voice_light.gd")
const NEAR: float = 14.0 ## metres; further than this nobody can see a lip
const BONES: Array[StringName] = [&"MJaw", &"MBottomLip", &"LMouthBottom", &"RMouthBottom", &"MTongue", &"MUpperLip", &"LUpperlip", &"RUpperlip", &"LMouthCorner", &"RMouthCorner", &"LEyeBlinkTop", &"REyeBlinkTop"]

static var _lines: Dictionary = {}
static var _fps: float = 40.0

var part: StringName = &"" ## whose lines these are
var shouting: bool = false
var shape := Vector4.ZERO ## open, wide or round, pressed, tucked
var _ids: PackedInt32Array
var _head: int = -1
var _un: Transform3D
var _rest: Array[Transform3D] = []
var _heard: float = 0.0 ## where in the line we are, without the mixer's steps
var _line: StringName = &""
var _blink: float = 0.0
var _next: float = 1.0
var _t: float = 0.0
var _seed: float = randf() * 50.0


static func lines() -> Dictionary:
	if _lines.is_empty():
		var j: Dictionary = (load("res://audio/voice/mouths.json") as JSON).data
		_fps = j["fps"]
		_lines = j["lines"]
	return _lines


func _find(s: Skeleton3D) -> void:
	_head = s.find_bone("Bip01 Head")
	_un = s.get_bone_global_rest(_head).affine_inverse()
	for b in BONES:
		var i: int = s.find_bone("Bip01 " + b)
		_ids.append(i)
		_rest.append(s.get_bone_global_rest(i))


func _listen(delta: float) -> Vector4:
	if shouting:
		var k: float = 0.5 + 0.5 * sin(_t * 5.1 + _seed) * sin(_t * 2.3 + _seed * 3.0)
		return Vector4(0.25 + 0.95 * k, 0.25, 0.0, 0.0)
	var v: AudioStreamPlayer = VoiceLight.voice
	if part == &"" or VoiceLight.line == &"" or not is_instance_valid(v) or not v.playing:
		_line = &""
		return Vector4.ZERO
	var l: Dictionary = lines().get(String(VoiceLight.line), {})
	if l.is_empty() or (l["who"] != String(part) and l["who"] != "all"):
		return Vector4.ZERO
	var at: float = v.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	if _line != VoiceLight.line or absf(at - _heard) > 0.12:
		_line = VoiceLight.line
		_heard = at
	else:
		_heard = lerpf(_heard + delta, at, 0.1)
	var m: Array = l["m"]
	var f: float = clampf(_heard * _fps, 0.0, float(m.size() / 4 - 1))
	var i: int = int(f) * 4
	var j: int = mini(i + 4, m.size() - 4)
	return Vector4(m[i], m[i + 1], m[i + 2], m[i + 3]).lerp(Vector4(m[j], m[j + 1], m[j + 2], m[j + 3]), f - floorf(f)) * 0.01


func _process_modification_with_delta(delta: float) -> void:
	var s: Skeleton3D = get_skeleton()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or not s.is_visible_in_tree() or cam.global_position.distance_squared_to(s.global_position) > NEAR * NEAR:
		return
	if _head < 0:
		_find(s)
	_t += delta
	shape = shape.lerp(_listen(delta), 1.0 - exp(-delta * 45.0))
	_next -= delta
	if _next < 0.0:
		_next = randf_range(1.8, 5.2)
		_blink = 1.0
	_blink = maxf(_blink - delta / 0.17, 0.0)
	var lid: float = sin(_blink * PI)
	# Everything below is in the space of the head at rest: +Z is out of the face.
	var h: Transform3D = s.get_bone_global_pose(_head) * _un
	var wide: float = maxf(shape.y, 0.0)
	var pout: float = maxf(-shape.y, 0.0)
	var drop: float = shape.x * (0.155 if shouting else 0.118)
	var pivot: Vector3 = _rest[0].origin
	var jaw := Transform3D(Basis(Vector3.RIGHT, drop), pivot) * Transform3D(Basis(), -pivot)
	var some := Transform3D(Basis(Vector3.RIGHT, drop * 0.42), pivot) * Transform3D(Basis(), -pivot)
	for i in _ids.size():
		var r: Transform3D = _rest[i]
		var side: float = signf(r.origin.x) if absf(r.origin.x) > 0.004 else 0.0
		var by := Vector3.ZERO
		var on := Transform3D.IDENTITY
		if i <= 4:
			on = jaw
		if i >= 1 and i <= 3:
			by = Vector3(side * (0.0025 * wide - 0.0040 * pout), 0.0022 * shape.z + 0.0045 * shape.w - 0.0012 * wide * shape.x, 0.0055 * pout - 0.0012 * shape.z - 0.0050 * shape.w)
		elif i == 4:
			by = Vector3(0, 0.003 * (1.0 - shape.x), 0)
		elif i >= 5 and i <= 7:
			by = Vector3(side * (0.0025 * wide - 0.0040 * pout), 0.0020 * shape.x + 0.0010 * wide - 0.0018 * shape.z, 0.0050 * pout - 0.0012 * shape.z)
		elif i == 8 or i == 9:
			on = some
			by = Vector3(side * (0.0050 * wide - 0.0085 * pout), 0.0015 * wide, 0.0045 * pout - 0.0020 * wide)
		elif i >= 10:
			by = Vector3(0, -0.0105 * lid, 0.0015 * lid)
		var to: Transform3D = on * r
		to.origin += by
		s.set_bone_global_pose(_ids[i], h * to)
