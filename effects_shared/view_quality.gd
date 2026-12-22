extends RefCounted
## Scene-scoped image quality. The game defaults to half resolution with no
## anti-aliasing, which turns fine texture into crawling pixels. TAA resolves
## it for well under a millisecond (FSR2 looks similar but costs about 4 ms on
## integrated GPUs). `end()` puts the player's own settings back.

static var _saved: Dictionary = {}
static var _owner_id: int = 0
static var _pace: Node


static func begin(w: Window, scale: float, who: Node) -> void:
	if not _saved.is_empty():
		_restore(w)
	if w == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	_saved = {"scaling_3d_scale": w.scaling_3d_scale, "use_taa": w.use_taa, "fsr_sharpness": w.fsr_sharpness}
	_owner_id = who.get_instance_id()
	w.use_taa = true
	w.fsr_sharpness = 0.0
	w.scaling_3d_scale = maxf(w.scaling_3d_scale, scale)
	_pace = (load("res://effects_shared/pace.gd") as Script).new()
	_pace.set(&"base", scale)
	w.add_child.call_deferred(_pace)
	# Half-resolution, lowest sample count: 5 ms down to about 1 on an iGPU.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50.0, 300.0)


## Only the world that set the quality may undo it: the old world is often
## freed after the next one has already started.
static func end(w: Window, who: Node) -> void:
	if not _saved.is_empty() and w != null and who.get_instance_id() == _owner_id:
		_restore(w)


static func _restore(w: Window) -> void:
	if is_instance_valid(_pace):
		_pace.queue_free()
	_pace = null
	for k in _saved:
		w.set(k, _saved[k])
	_saved = {}
	var q: String = "rendering/environment/ssao/"
	RenderingServer.environment_set_ssao_quality(ProjectSettings.get_setting(q + "quality"), ProjectSettings.get_setting(q + "half_size"),
		ProjectSettings.get_setting(q + "adaptive_target"), ProjectSettings.get_setting(q + "blur_passes"),
		ProjectSettings.get_setting(q + "fadeout_from"), ProjectSettings.get_setting(q + "fadeout_to"))
