extends Node
## He has no mouth. When he speaks it is the light in him that moves.

static var line: StringName = &"" ## what the scene's conversation is saying
static var voice: AudioStreamPlayer ## and where it is coming from

var _plate: ShaderMaterial
var _joint: ShaderMaterial
var _eye: StandardMaterial3D
var _base := Vector3(2.2, 3.0, 9.0)
var _level: float = 0.0
var _was: bool = false


func setup(body: MeshInstance3D) -> void:
	_plate = body.get_surface_override_material(0)
	_joint = body.get_surface_override_material(1)
	_eye = body.get_surface_override_material(2)


func _speaking() -> bool:
	if String(line).begins_with("unit07"):
		return true
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	return ga != null and (ga.call(&"is_narration_playing") or ga.call(&"is_player_response_playing"))


func _process(delta: float) -> void:
	var on: bool = _speaking()
	if on and not _was:
		var s: Variant = _plate.get_shader_parameter(&"seam_energy")
		var j: Variant = _joint.get_shader_parameter(&"seam_energy")
		_base = Vector3(s if s != null else 2.2, j if j != null else 3.0, _eye.emission_energy_multiplier)
	if not on and not _was:
		return
	var want: float = 0.0
	if on:
		want = clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(maxi(AudioServer.get_bus_index(&"Voice"), 0), 0)) * 2.6, 0.0, 1.0)
	_level = lerpf(_level, want, 1.0 - exp(-delta * (26.0 if want > _level else 9.0)))
	_was = on or _level > 0.01
	if not _was:
		_level = 0.0
	# A little dimmer while it listens to itself, much brighter on the word.
	var k: float = (0.75 if _was else 1.0) + 1.5 * _level
	_plate.set_shader_parameter(&"seam_energy", _base.x * k)
	_joint.set_shader_parameter(&"seam_energy", _base.y * k)
	_eye.emission_energy_multiplier = _base.z * (0.85 + 0.55 * _level if _was else 1.0)
