extends Node

enum GIType {
	SDFGI = 0,
	VOXEL_GI = 1,
	LIGHTMAP_GI = 2,
}

enum GIQuality {
	DISABLED = 0,
	LOW = 1,
	HIGH = 2,
}

const Difficulty = preload("res://player/difficulty.gd")
const CONFIG_FILE_PATH = "user://settings.ini"
## Bump when DEFAULTS change so existing configs can pick up new defaults
## without overwriting values the player has explicitly chosen.
const DEFAULTS_REVISION: int = 3
const META_SECTION: String = "meta"
const META_REVISION_KEY: String = "defaults_revision"

# MetalFX is only supported when using the Metal rendering driver.
var metalfx_supported: bool = RenderingServer.get_current_rendering_driver_name() == "metal"

# Defaults tuned for smooth 1080p frame pacing on modest GPUs (e.g. Intel Iris Xe)
# with the Forward+ renderer. Every value can be changed in the Settings menu.
var DEFAULTS := {
	video = {
		display_mode = Window.MODE_FULLSCREEN,
		vsync = DisplayServer.VSYNC_ENABLED,
		max_fps = 0,
		resolution_scale = 1.0 / 1.3,
		scale_filter = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if metalfx_supported else Viewport.SCALING_3D_MODE_FSR2,
	},
	rendering = {
		taa = false,
		msaa = Viewport.MSAA_DISABLED,
		screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED,
		shadow_mapping = true,
		gi_type = GIType.VOXEL_GI,
		gi_quality = GIQuality.LOW,
		ssao_quality = RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		ssil_quality = -1,  # Disabled
		bloom = true,
		volumetric_fog = true,
	},
}

var config_file := ConfigFile.new()

# Last window mode applied through this autoload (used for safe windowed fallback).
var _last_window_mode: int = -1
# Serial for pending deferred windowed-fit operations (invalidates stale ones).
var _windowed_fit_serial: int = 0


func _ready() -> void:
	if "Iris(R) Xe" in RenderingServer.get_video_adapter_name():
		DEFAULTS.video.resolution_scale = 0.5
		DEFAULTS.video.scale_filter = Viewport.SCALING_3D_MODE_FSR
		DEFAULTS.rendering.ssao_quality = -1
		DEFAULTS.rendering.volumetric_fog = false
	load_settings()


func _input(input_event: InputEvent) -> void:
	if input_event.is_action_pressed(&"toggle_fullscreen"):
		var window: Window = get_window()
		# Use both the live window mode and the last requested mode: on some
		# window managers (Wayland) Window.mode can lag behind a pending request
		# or be changed by the built-in fullscreen shortcut before _input runs.
		var fullscreen_now: bool = is_fullscreen_mode(window.mode) or is_fullscreen_mode(_last_window_mode)
		if fullscreen_now:
			apply_display_mode(window, Window.MODE_WINDOWED)
		else:
			apply_display_mode(window, Window.MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()


func load_settings() -> void:
	config_file.load(CONFIG_FILE_PATH)
	# Headless runs (tests / servers) cannot see the real GPU, so DEFAULTS still
	# holds the generic values: never migrate or stamp the revision there, or an
	# Iris Xe machine's config would be frozen on the heavier generic defaults
	# before the first real launch gets a chance to apply the tuned ones.
	var headless: bool = DisplayServer.get_name() == "headless"
	var saved_revision: int = int(config_file.get_value(META_SECTION, META_REVISION_KEY, 0))
	if not headless and saved_revision < DEFAULTS_REVISION and config_file.has_section("video"):
		_migrate_legacy_defaults(saved_revision)
	# Initialize defaults for values not found in the existing configuration file,
	# so we don't have to specify them every time we use `ConfigFile.get_value()`.
	for section in DEFAULTS:
		for key in DEFAULTS[section]:
			if not config_file.has_section_key(section, key):
				config_file.set_value(section, key, DEFAULTS[section][key])
	# Persist the revision (and any first-run/migrated defaults) once.
	if not headless and saved_revision < DEFAULTS_REVISION:
		config_file.set_value(META_SECTION, META_REVISION_KEY, DEFAULTS_REVISION)
		save_settings()
	_last_window_mode = int(config_file.get_value("video", "display_mode"))
	Difficulty.easy = config_file.get_value("game", "easy", false) == true
	# `-- --easy` or `-- --medium` picks one, and it stays picked.
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--easy") or args.has("--medium"):
		set_easy(args.has("--easy"))


func set_easy(on: bool) -> void:
	Difficulty.easy = on
	config_file.set_value("game", "easy", on)
	save_settings()


func _migrate_legacy_defaults(saved_revision: int) -> void:
	# Revision 0/1 configs were created with the old defaults. Only replace values
	# that still equal those old defaults; player-chosen values are preserved.
	if saved_revision < 2:
		if int(config_file.get_value("video", "display_mode", -1)) == Window.MODE_EXCLUSIVE_FULLSCREEN:
			config_file.set_value("video", "display_mode", DEFAULTS.video.display_mode)
		if is_equal_approx(float(config_file.get_value("video", "resolution_scale", 0.0)), 1.0):
			config_file.set_value("video", "resolution_scale", DEFAULTS.video.resolution_scale)
	if saved_revision < 3:
		# Revision 2 files were written before the Iris Xe tuning existed, so the
		# old heavier defaults (0.77 render scale + FSR2, SSAO medium, volumetric
		# fog on) stayed stuck in settings.ini. Rewrite only values that still
		# equal those old defaults; DEFAULTS already reflects the current GPU.
		var old_res_scale: float = 1.0 / 1.3
		if is_equal_approx(float(config_file.get_value("video", "resolution_scale", 0.0)), old_res_scale):
			config_file.set_value("video", "resolution_scale", DEFAULTS.video.resolution_scale)
		var old_filter: int = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if metalfx_supported else Viewport.SCALING_3D_MODE_FSR2
		if int(config_file.get_value("video", "scale_filter", -1)) == old_filter:
			config_file.set_value("video", "scale_filter", DEFAULTS.video.scale_filter)
		if int(config_file.get_value("rendering", "ssao_quality", -99)) == RenderingServer.ENV_SSAO_QUALITY_MEDIUM:
			config_file.set_value("rendering", "ssao_quality", DEFAULTS.rendering.ssao_quality)
		if bool(config_file.get_value("rendering", "volumetric_fog", false)):
			config_file.set_value("rendering", "volumetric_fog", DEFAULTS.rendering.volumetric_fog)


func save_settings() -> void:
	var err: Error = config_file.save(CONFIG_FILE_PATH)
	if err != OK:
		push_warning("Rogue: could not save settings to '%s' (error %d)." % [CONFIG_FILE_PATH, err])


func is_fullscreen_mode(mode: int) -> bool:
	return mode == Window.MODE_FULLSCREEN or mode == Window.MODE_EXCLUSIVE_FULLSCREEN


## Safe display-mode switch. Borderless fullscreen is used for Alt+Tab friendly,
## well-paced fullscreen; switching back to windowed fits/centers a 1280x720 window.
func apply_display_mode(window: Window, mode: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if mode != Window.MODE_WINDOWED and mode != Window.MODE_FULLSCREEN and mode != Window.MODE_EXCLUSIVE_FULLSCREEN and mode != Window.MODE_MAXIMIZED:
		mode = Window.MODE_FULLSCREEN
	if _last_window_mode == mode and window.mode == mode:
		return
	_last_window_mode = mode
	_windowed_fit_serial += 1
	if mode == Window.MODE_WINDOWED:
		if window.mode != Window.MODE_WINDOWED:
			window.mode = Window.MODE_WINDOWED
		# Wayland/X11 window managers process the un-fullscreen request
		# asynchronously and may restore a previous maximized state or ignore
		# immediate resize requests. Fit the window after the mode settles.
		_finish_windowed_transition(window, _windowed_fit_serial)
	else:
		if window.mode != mode:
			window.mode = mode


func _finish_windowed_transition(window: Window, serial: int) -> void:
	if not is_inside_tree():
		return
	for i in 2:
		await get_tree().process_frame
	if serial != _windowed_fit_serial or not is_instance_valid(window):
		return
	if window.mode == Window.MODE_MAXIMIZED:
		window.mode = Window.MODE_WINDOWED
		await get_tree().process_frame
		if serial != _windowed_fit_serial or not is_instance_valid(window):
			return
	_fit_windowed(window)
	# One verification pass in case the compositor applied its own geometry late.
	for i in 3:
		await get_tree().process_frame
	if serial != _windowed_fit_serial or not is_instance_valid(window):
		return
	var target: Vector2i = _windowed_target_size(window)
	if window.mode != Window.MODE_WINDOWED or window.size != target:
		if window.mode != Window.MODE_WINDOWED:
			window.mode = Window.MODE_WINDOWED
			await get_tree().process_frame
			if serial != _windowed_fit_serial or not is_instance_valid(window):
				return
		_fit_windowed(window)


func _windowed_target_size(window: Window) -> Vector2i:
	var screen: int = DisplayServer.window_get_current_screen(window.get_window_id())
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var target := Vector2i(1280, 720)
	if usable.size.x > 0 and usable.size.y > 0:
		target.x = mini(target.x, usable.size.x)
		target.y = mini(target.y, usable.size.y)
	return target


func _fit_windowed(window: Window) -> void:
	var screen: int = DisplayServer.window_get_current_screen(window.get_window_id())
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var target: Vector2i = _windowed_target_size(window)
	window.size = target
	if usable.size.x > 0 and usable.size.y > 0:
		window.position = usable.position + (usable.size - target) / 2


func apply_graphics_settings(window: Window, environment: Environment, scene_root: Node) -> void:
	var headless: bool = DisplayServer.get_name() == "headless"
	var rendering_method: String = RenderingServer.get_current_rendering_method()
	var forward_plus: bool = rendering_method == "forward_plus"

	if not headless:
		apply_display_mode(window, int(config_file.get_value("video", "display_mode")))
		DisplayServer.window_set_vsync_mode(int(config_file.get_value("video", "vsync")))
	Engine.max_fps = maxi(0, int(config_file.get_value("video", "max_fps")))

	var resolution_scale: float = clampf(float(config_file.get_value("video", "resolution_scale")), 0.25, 2.0)
	window.scaling_3d_scale = resolution_scale
	var scale_filter: int = int(config_file.get_value("video", "scale_filter"))
	if not forward_plus:
		# FSR2/MetalFX are Forward+ only; fall back gracefully on other backends.
		scale_filter = Viewport.SCALING_3D_MODE_BILINEAR if resolution_scale < 0.999 else Viewport.SCALING_3D_MODE_NEAREST
	window.scaling_3d_mode = scale_filter

	window.use_taa = bool(config_file.get_value("rendering", "taa")) and forward_plus
	window.msaa_3d = int(config_file.get_value("rendering", "msaa"))
	window.screen_space_aa = int(config_file.get_value("rendering", "screen_space_aa"))

	if not bool(config_file.get_value("rendering", "shadow_mapping")):
		# Disable shadows for all lights present during level load,
		# reducing the number of draw calls significantly.
		if scene_root != null:
			scene_root.propagate_call("set", ["shadow_enabled", false])

	apply_environment_graphics_settings(environment)


## Environment-only pass of the rendering settings (SSAO, SSIL, glow,
## volumetric fog). Safe to call when swapping the active WorldEnvironment at
## runtime (e.g. entering the restored original station or the city) without
## re-applying window/display state.
func apply_environment_graphics_settings(environment: Environment) -> void:
	if environment == null:
		return
	var rendering_method: String = RenderingServer.get_current_rendering_method()
	var forward_plus: bool = rendering_method == "forward_plus"
	# SSAO
	var ssao_quality: int = int(config_file.get_value("rendering", "ssao_quality"))
	environment.ssao_enabled = ssao_quality != -1 and (forward_plus or rendering_method == "mobile")
	if environment.ssao_enabled and forward_plus:
		if ssao_quality >= RenderingServer.ENV_SSAO_QUALITY_HIGH:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 0.5, 2, 50, 300)
		else:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50, 300)

	# SSIL
	var ssil_quality: int = int(config_file.get_value("rendering", "ssil_quality"))
	environment.ssil_enabled = ssil_quality != -1 and forward_plus
	if environment.ssil_enabled:
		if ssil_quality >= RenderingServer.ENV_SSIL_QUALITY_HIGH:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_HIGH, false, 0.5, 2, 50, 300)
		else:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 2, 50, 300)

	environment.glow_enabled = bool(config_file.get_value("rendering", "bloom"))
	environment.volumetric_fog_enabled = bool(config_file.get_value("rendering", "volumetric_fog")) and forward_plus
