extends RefCounted
## Scene-scoped image quality. The game defaults to half resolution with no
## anti-aliasing, which turns fine texture into crawling pixels. TAA resolves
## it for well under a millisecond (FSR2 looks similar but costs about 4 ms on
## integrated GPUs). `end()` puts the player's own settings back.

static var _saved: Dictionary = {}
static var _owner_id: int = 0
static var _pace: Node
static var _base: float = 0.5
static var _top: float = 0.77
static var _who: Node
static var high: bool = false ## a machine that can take all of it: every pixel, better shadows, reflections


static func begin(w: Window, scale: float, who: Node, top: float = 0.77) -> void:
	if not _saved.is_empty():
		_restore(w)
	if w == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	_saved = {"scaling_3d_scale": w.scaling_3d_scale, "scaling_3d_mode": w.scaling_3d_mode, "use_taa": w.use_taa, "fsr_sharpness": w.fsr_sharpness}
	_owner_id = who.get_instance_id()
	_base = scale
	_top = top
	_who = who
	_put(w)


static func _put(w: Window) -> void:
	w.use_taa = true
	w.fsr_sharpness = 0.0
	if high:
		w.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		w.scaling_3d_scale = 1.0
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 0.5, 2, 50.0, 300.0)
		_shine(_who)
		return
	w.scaling_3d_scale = maxf(w.scaling_3d_scale, _base)
	_pace = (load("res://effects_shared/pace.gd") as Script).new()
	_pace.set(&"base", _base)
	_pace.set(&"top", _top)
	w.add_child.call_deferred(_pace)
	# Half-resolution, lowest sample count: 5 ms down to about 1 on an iGPU.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50.0, 300.0)


## What shadows cost, wherever he is. `plain` is the scale when it is not high.
static func set_high(w: Window, on: bool, plain: float, filter: int) -> void:
	high = on
	if w == null or DisplayServer.get_name() == "headless":
		return
	var size: int = 8192 if on else int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size"))
	RenderingServer.directional_shadow_atlas_set_size(size, true)
	w.positional_shadow_atlas_size = 8192 if on else int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/atlas_size"))
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if on else int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")))
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if on else int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality")))
	if is_instance_valid(_pace):
		_pace.queue_free()
	_pace = null
	if is_instance_valid(_shone) and not on:
		_shone.ssr_enabled = false
		_shone.ssil_enabled = false
	_shone = null
	RenderingServer.environment_glow_set_use_bicubic_upscale(true)
	RenderingServer.sub_surface_scattering_set_quality(RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH if on else RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM)
	w.anisotropic_filtering_level = Viewport.ANISOTROPY_16X if on else Viewport.ANISOTROPY_4X
	w.mesh_lod_threshold = 0.5 if on else 1.0
	w.scaling_3d_mode = (Viewport.SCALING_3D_MODE_BILINEAR if on else filter) as Viewport.Scaling3DMode
	w.scaling_3d_scale = 1.0 if on else plain
	if not _saved.is_empty():
		_saved["scaling_3d_scale"] = w.scaling_3d_scale
		_saved["scaling_3d_mode"] = w.scaling_3d_mode
		_put(w)


static var _shone: Environment ## the one that was given reflections here


## Floors hold on to what stands on them.
static func _shine(who: Node) -> void:
	for k in 3:
		if not is_instance_valid(who) or not who.is_inside_tree():
			return
		await who.get_tree().process_frame
	if not high or not is_instance_valid(who) or not who.is_inside_tree():
		return
	var e: Environment = who.get_viewport().find_world_3d().environment
	if e != null and not e.ssr_enabled:
		e.ssr_enabled = true
		e.ssr_max_steps = 96
		# Light off one thing onto the next.
		RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_HIGH, false, 0.5, 4, 50.0, 300.0)
		e.ssil_enabled = true
		_shone = e


## How soon far things get simple. The station has enough in it to want them simple early.
static func detail(w: Window, early: bool) -> void:
	if w != null:
		w.mesh_lod_threshold = 0.5 if high else (6.0 if early else 1.0)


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
