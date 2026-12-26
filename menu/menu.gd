extends Node


signal replace_main_scene

const Difficulty = preload("res://player/difficulty.gd")
const LEVEL_PATH: String = "res://level/level.tscn"

var peer: MultiplayerPeer = OfflineMultiplayerPeer.new()

var metalfx_supported: bool = RenderingServer.get_current_rendering_driver_name() == "metal"

@onready var world_environment: WorldEnvironment = $WorldEnvironment

@onready var ui: Control = $UI
@onready var main: Control = ui.get_node(^"Main")
@onready var play_button: Button = main.get_node(^"Play")
@onready var settings_button: Button = main.get_node(^"Settings")
@onready var quit_button: Button = main.get_node(^"Quit")

@onready var online: Control = ui.get_node(^"Online")
@onready var online_port: SpinBox = online.get_node(^"Port")
@onready var online_address: LineEdit = online.get_node(^"Address")

@onready var settings_menu: VBoxContainer = ui.get_node(^"Settings")
@onready var settings_actions: HBoxContainer = settings_menu.get_node(^"Actions")
@onready var settings_action_apply: Button = settings_actions.get_node(^"Apply")
@onready var settings_action_cancel: Button = settings_actions.get_node(^"Cancel")

@onready var display_mode_menu: HBoxContainer = settings_menu.get_node(^"DisplayMode")
@onready var display_mode_windowed: Button = display_mode_menu.get_node(^"Windowed")
@onready var display_mode_fullscreen: Button = display_mode_menu.get_node(^"Fullscreen")
@onready var display_mode_exclusive_fullscreen: Button = display_mode_menu.get_node(^"ExclusiveFullscreen")

@onready var vsync_menu: HBoxContainer = settings_menu.get_node(^"VSync")
@onready var vsync_disabled: Button = vsync_menu.get_node(^"Disabled")
@onready var vsync_enabled: Button = vsync_menu.get_node(^"Enabled")
@onready var vsync_adaptive: Button = vsync_menu.get_node(^"Adaptive")
@onready var vsync_mailbox: Button = vsync_menu.get_node(^"Mailbox")

@onready var max_fps_menu: HBoxContainer = settings_menu.get_node(^"MaxFPS")
@onready var max_fps_30: Button = max_fps_menu.get_node(^"30")
@onready var max_fps_40: Button = max_fps_menu.get_node(^"40")
@onready var max_fps_60: Button = max_fps_menu.get_node(^"60")
@onready var max_fps_72: Button = max_fps_menu.get_node(^"72")
@onready var max_fps_90: Button = max_fps_menu.get_node(^"90")
@onready var max_fps_120: Button = max_fps_menu.get_node(^"120")
@onready var max_fps_144: Button = max_fps_menu.get_node(^"144")
@onready var max_fps_unlimited: Button = max_fps_menu.get_node(^"Unlimited")

@onready var resolution_scale_menu: HBoxContainer = settings_menu.get_node(^"ResolutionScale")
@onready var resolution_scale_ultra_performance: Button = resolution_scale_menu.get_node(^"UltraPerformance")
@onready var resolution_scale_performance: Button = resolution_scale_menu.get_node(^"Performance")
@onready var resolution_scale_balanced: Button = resolution_scale_menu.get_node(^"Balanced")
@onready var resolution_scale_quality: Button = resolution_scale_menu.get_node(^"Quality")
@onready var resolution_scale_ultra_quality: Button = resolution_scale_menu.get_node(^"UltraQuality")
@onready var resolution_scale_native: Button = resolution_scale_menu.get_node(^"Native")

@onready var scale_filter_menu: HBoxContainer = settings_menu.get_node(^"ScaleFilter")
@onready var scale_filter_nearest: Button = scale_filter_menu.get_node(^"Nearest")
@onready var scale_filter_bilinear: Button = scale_filter_menu.get_node(^"Bilinear")
@onready var scale_filter_fsr1: Button = scale_filter_menu.get_node(^"FSR1")
@onready var scale_filter_metalfx_spatial: Button = scale_filter_menu.get_node(^"MetalFXSpatial")
@onready var scale_filter_fsr2: Button = scale_filter_menu.get_node(^"FSR2")
@onready var scale_filter_metalfx_temporal: Button = scale_filter_menu.get_node(^"MetalFXTemporal")

@onready var taa_menu: HBoxContainer = settings_menu.get_node(^"TAA")
@onready var taa_disabled: Button = taa_menu.get_node(^"Disabled")
@onready var taa_enabled: Button = taa_menu.get_node(^"Enabled")

@onready var msaa_menu: HBoxContainer = settings_menu.get_node(^"MSAA")
@onready var msaa_disabled: Button = msaa_menu.get_node(^"Disabled")
@onready var msaa_2x: Button = msaa_menu.get_node(^"2X")
@onready var msaa_4x: Button = msaa_menu.get_node(^"4X")
@onready var msaa_8x: Button = msaa_menu.get_node(^"8X")

@onready var screen_space_aa_menu: HBoxContainer = settings_menu.get_node(^"ScreenSpaceAA")
@onready var screen_space_aa_disabled: Button = screen_space_aa_menu.get_node(^"Disabled")
@onready var screen_space_aa_fxaa: Button = screen_space_aa_menu.get_node(^"FXAA")
@onready var screen_space_aa_smaa: Button = screen_space_aa_menu.get_node(^"SMAA")

@onready var shadow_mapping_menu: HBoxContainer = settings_menu.get_node(^"ShadowMapping")
@onready var shadow_mapping_disabled: Button = shadow_mapping_menu.get_node(^"Disabled")
@onready var shadow_mapping_enabled: Button = shadow_mapping_menu.get_node(^"Enabled")

@onready var gi_type_menu: HBoxContainer = settings_menu.get_node(^"GIType")
@onready var gi_lightmapgi: Button = gi_type_menu.get_node(^"LightmapGI")
@onready var gi_voxelgi: Button = gi_type_menu.get_node(^"VoxelGI")
@onready var gi_sdfgi: Button = gi_type_menu.get_node(^"SDFGI")

@onready var gi_quality_menu: HBoxContainer = settings_menu.get_node(^"GIQuality")
@onready var gi_disabled: Button = gi_quality_menu.get_node(^"Disabled")
@onready var gi_low: Button = gi_quality_menu.get_node(^"Low")
@onready var gi_high: Button = gi_quality_menu.get_node(^"High")

@onready var ssao_menu: HBoxContainer = settings_menu.get_node(^"SSAO")
@onready var ssao_disabled: Button = ssao_menu.get_node(^"Disabled")
@onready var ssao_medium: Button = ssao_menu.get_node(^"Medium")
@onready var ssao_high: Button = ssao_menu.get_node(^"High")

@onready var ssil_menu: HBoxContainer = settings_menu.get_node(^"SSIL")
@onready var ssil_disabled: Button = ssil_menu.get_node(^"Disabled")
@onready var ssil_medium: Button = ssil_menu.get_node(^"Medium")
@onready var ssil_high: Button = ssil_menu.get_node(^"High")

@onready var bloom_menu: HBoxContainer = settings_menu.get_node(^"Bloom")
@onready var bloom_disabled: Button = bloom_menu.get_node(^"Disabled")
@onready var bloom_enabled: Button = bloom_menu.get_node(^"Enabled")

@onready var volumetric_fog_menu: HBoxContainer = settings_menu.get_node(^"VolumetricFog")
@onready var volumetric_fog_disabled: Button = volumetric_fog_menu.get_node(^"Disabled")
@onready var volumetric_fog_enabled: Button = volumetric_fog_menu.get_node(^"Enabled")

@onready var loading: HBoxContainer = ui.get_node(^"Loading")
@onready var loading_progress: ProgressBar = loading.get_node(^"Progress")
@onready var loading_done_timer: Timer = loading.get_node(^"DoneTimer")
@onready var loading_dim: ColorRect = ui.get_node_or_null(^"LoadingDim")

# Optional polish nodes (looked up defensively so the menu still runs without them).
@onready var title_rect: TextureRect = get_node_or_null(^"TextureRect")
@onready var tagline: Label = main.get_node_or_null(^"Tagline")
@onready var menu_spotlight: SpotLight3D = get_node_or_null(^"SpotLight3D")
@onready var settings_backdrop: Control = ui.get_node_or_null(^"SettingsBackdrop")
@onready var settings_header: Label = ui.get_node_or_null(^"SettingsHeader")
@onready var online_backdrop: Control = ui.get_node_or_null(^"OnlineBackdrop")
@onready var online_header: Label = ui.get_node_or_null(^"OnlineHeader")

const COMPACT_HOVER_SCALE: float = 1.0
const MAIN_HOVER_SCALE: float = 1.0
const BUTTON_ANIM_TIME: float = 0.16
const BUTTON_PRESS_TIME: float = 0.09
const PANEL_SHOW_TIME: float = 0.22
const PANEL_HIDE_TIME: float = 0.14
const PANEL_SLIDE: float = 22.0
const MAIN_SLIDE: float = 26.0
const ANIM_MAX_DELTA: float = 0.05

var _is_headless: bool = false
var _title_base_y: float = 0.0
var _anim_time: float = 0.0
var _button_tweens: Dictionary = {}
var _panel_tweens: Dictionary = {}
var _panel_base_offsets: Dictionary = {}
var _loading_tween: Tween = null
var _transitioning: bool = false
var _level_loaded: bool = false
var _displayed_progress: float = 0.0


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"
	# Cache base anchor offsets so screen transitions can slide without layout drift.
	_cache_panel_base(main)
	_cache_panel_base(settings_menu)
	_cache_panel_base(online)
	_cache_panel_base(settings_backdrop)
	_cache_panel_base(settings_header)
	_cache_panel_base(online_backdrop)
	_cache_panel_base(online_header)

	# Apply relevant settings directly.
	Settings.apply_graphics_settings(get_window(), world_environment.environment, self)
	# The menu has a single shadow-casting light; restore it if shadows were
	# re-enabled after a previous run disabled them (level lights are untouched).
	if bool(Settings.config_file.get_value("rendering", "shadow_mapping")) and menu_spotlight != null:
		menu_spotlight.shadow_enabled = true

	if title_rect != null:
		_title_base_y = title_rect.position.y
	if not _is_headless:
		_put_him_there()
		_dress()
	_name_it()
	_add_difficulty()
	_add_continue()
	_add_scenes()
	_set_out()
	_wire_button_feedback(ui)

	# Keep the menu preview's head proportions consistent with the in-game player.
	var menu_skeleton: Skeleton3D = $PlayerModel/Robot_Skeleton/Skeleton3D
	var menu_head_bone: int = menu_skeleton.find_bone("head.001")
	if menu_head_bone >= 0:
		menu_skeleton.set_bone_pose_scale(menu_head_bone, Vector3(0.5, 1.0, 1.0))

	if _is_headless:
		_on_host_pressed.call_deferred()

	play_button.grab_focus()
	if not _is_headless:
		get_tree().create_timer(3.0).timeout.connect(_fetch)

	if not metalfx_supported:
		scale_filter_metalfx_spatial.hide()
		scale_filter_metalfx_temporal.hide()

	for menu in [
		display_mode_menu, vsync_menu, max_fps_menu, resolution_scale_menu, scale_filter_menu,
		taa_menu, msaa_menu, screen_space_aa_menu, shadow_mapping_menu, gi_type_menu, gi_quality_menu,
		ssao_menu, ssil_menu, bloom_menu, volumetric_fog_menu,
	]:
		_make_button_group(menu)


func _process(delta: float) -> void:
	_update_menu_animation(delta)
	if not loading.visible or not _transitioning:
		return
	if _level_loaded:
		_dived += delta
		# Ease the bar to 100% while the short "done" timer finishes.
		_displayed_progress = lerpf(_displayed_progress, 100.0, 1.0 - exp(-18.0 * delta))
		loading_progress.value = _displayed_progress
		return
	_dived += delta
	if _word != null and _dived >= DIVE:
		loading.modulate.a = minf(loading.modulate.a + delta * 3.0, 1.0)
	var progress: Array = []
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(LEVEL_PATH, progress)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var target: float = clampf(float(progress[0]) * 100.0, 0.0, 100.0) if progress.size() > 0 else 0.0
		_displayed_progress = lerpf(_displayed_progress, target, 1.0 - exp(-14.0 * delta))
		loading_progress.value = _displayed_progress
	elif status == ResourceLoader.THREAD_LOAD_LOADED:
		_level_loaded = true
		loading_done_timer.start(maxf(0.15, DIVE - _dived) if _word != null else 0.35)
	else:
		print("Error while loading level: " + str(status))
		_fail_loading()


func _update_menu_animation(delta: float) -> void:
	if _is_headless:
		return
	# Clamp large frame deltas (alt-tab / window drag) so motion never jumps.
	_anim_time = fmod(_anim_time + minf(delta, ANIM_MAX_DELTA), 3600.0)
	_show_him()
	if _caret != null:
		var on: Control = get_viewport().gui_get_focus_owner()
		_caret.visible = on is Button and (on.get_parent() == main or on.get_parent() == _scenes) and on.is_visible_in_tree()
		if _caret.visible:
			_caret.global_position = on.global_position + Vector2(-34, 0)
			_caret.size.y = on.size.y
			_caret.add_theme_font_size_override(&"font_size", on.get_theme_font_size(&"font_size"))
			_caret.modulate.a = 0.6 + 0.4 * cos(_anim_time * 5.0)


func _wire_button_feedback(root: Node) -> void:
	if root is BaseButton:
		var btn: BaseButton = root as BaseButton
		btn.resized.connect(_update_button_pivot.bind(btn))
		btn.mouse_entered.connect(_on_button_mouse_entered.bind(btn))
		btn.mouse_exited.connect(_on_button_mouse_exited.bind(btn))
		btn.focus_entered.connect(_on_button_focus_entered.bind(btn))
		btn.focus_exited.connect(_on_button_focus_exited.bind(btn))
		btn.button_down.connect(_on_button_down.bind(btn))
		btn.button_up.connect(_on_button_up.bind(btn))
	for child in root.get_children():
		_wire_button_feedback(child)


func _update_button_pivot(btn: BaseButton) -> void:
	btn.pivot_offset = btn.size * 0.5


func _on_button_mouse_entered(btn: BaseButton) -> void:
	btn.set_meta(&"menu_hovered", true)
	if btn.get_parent() == main or btn.get_parent() == _scenes:
		btn.grab_focus()
	_animate_button(btn, true, false)


func _on_button_mouse_exited(btn: BaseButton) -> void:
	btn.set_meta(&"menu_hovered", false)
	_animate_button(btn, btn.has_focus(), false)


func _on_button_focus_entered(btn: BaseButton) -> void:
	_tap(-13.0)
	_animate_button(btn, true, false)


func _on_button_focus_exited(btn: BaseButton) -> void:
	_animate_button(btn, bool(btn.get_meta(&"menu_hovered", false)), false)


func _on_button_down(btn: BaseButton) -> void:
	_tap(-6.0, 0.78)
	_animate_button(btn, true, true)


func _on_button_up(btn: BaseButton) -> void:
	_animate_button(btn, bool(btn.get_meta(&"menu_hovered", false)) or btn.has_focus(), false)


func _animate_button(btn: BaseButton, active: bool, pressed_down: bool) -> void:
	if _is_headless or not is_instance_valid(btn):
		return
	# Skip redundant tweens when the target state is already active (e.g. a
	# button that is both hovered and focused), avoiding restart jitter.
	var state_key: int = 2 if pressed_down else (1 if active else 0)
	if int(btn.get_meta(&"menu_anim_state", -1)) == state_key:
		return
	btn.set_meta(&"menu_anim_state", state_key)
	if btn.pivot_offset == Vector2.ZERO:
		btn.pivot_offset = btn.size * 0.5
	var is_main_button: bool = btn.get_parent() == main
	var target_scale := Vector2.ONE
	var target_modulate := Color.WHITE
	if pressed_down:
		var down_scale: float = 0.97 if is_main_button else 0.98
		target_scale = Vector2(down_scale, down_scale)
		target_modulate = Color(0.8, 0.8, 0.8)
	elif active:
		var up_scale: float = MAIN_HOVER_SCALE if is_main_button else COMPACT_HOVER_SCALE
		target_scale = Vector2(up_scale, up_scale)
		target_modulate = Color.WHITE
	var previous: Tween = _button_tweens.get(btn)
	if previous != null and previous.is_valid():
		previous.kill()
	var duration: float = BUTTON_PRESS_TIME if pressed_down else BUTTON_ANIM_TIME
	var tween: Tween = btn.create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", target_scale, duration)
	tween.tween_property(btn, "self_modulate", target_modulate, duration)
	_button_tweens[btn] = tween


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		if _transitioning:
			_hurry()
			return  # Loading/game start is in progress; don't reopen the menu underneath.
		if _scenes != null and _scenes.visible:
			_show_scenes(false)
			get_viewport().set_input_as_handled()
		elif settings_menu.visible or online.visible:
			_on_cancel_pressed()
			get_viewport().set_input_as_handled()


func _cache_panel_base(panel: Control) -> void:
	if panel != null and not _panel_base_offsets.has(panel):
		_panel_base_offsets[panel] = Vector2(panel.offset_left, panel.offset_right)


## Fade + short horizontal slide for a screen (Main / Settings / Online).
func _slide_panel(panel: Control, show_panel: bool, slide_dx: float, duration: float) -> void:
	if panel == null:
		return
	_cache_panel_base(panel)
	var base: Vector2 = _panel_base_offsets[panel]
	var previous: Tween = _panel_tweens.get(panel)
	if previous != null and previous.is_valid():
		previous.kill()
	if _is_headless:
		panel.visible = show_panel
		panel.modulate.a = 1.0
		panel.offset_left = base.x
		panel.offset_right = base.y
		return
	if show_panel:
		var faded_out: bool = not panel.visible or panel.modulate.a <= 0.001
		panel.visible = true
		if faded_out:
			panel.modulate.a = 0.0
			panel.offset_left = base.x + slide_dx
			panel.offset_right = base.y + slide_dx
		# Reversals mid-tween continue smoothly from the current alpha/offset.
		var tween: Tween = panel.create_tween().set_parallel(true)
		tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(panel, "modulate:a", 1.0, duration)
		tween.tween_property(panel, "offset_left", base.x, duration)
		tween.tween_property(panel, "offset_right", base.y, duration)
		_panel_tweens[panel] = tween
	else:
		if not panel.visible:
			return
		var tween: Tween = panel.create_tween().set_parallel(true)
		tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tween.tween_property(panel, "modulate:a", 0.0, duration)
		tween.tween_property(panel, "offset_left", base.x - slide_dx * 0.55, duration)
		tween.tween_property(panel, "offset_right", base.y - slide_dx * 0.55, duration)
		tween.finished.connect(_finish_panel_hide.bind(panel), CONNECT_ONE_SHOT)
		_panel_tweens[panel] = tween


func _finish_panel_hide(panel: Control) -> void:
	if is_instance_valid(panel):
		panel.visible = false


## Fade-only helper for backdrops/headers that accompany a sliding screen.
func _fade_panel(panel: Control, show_panel: bool, duration: float) -> void:
	if panel == null:
		return
	var previous: Tween = _panel_tweens.get(panel)
	if previous != null and previous.is_valid():
		previous.kill()
	if _is_headless:
		panel.visible = show_panel
		panel.modulate.a = 1.0
		return
	if show_panel:
		if not panel.visible or panel.modulate.a <= 0.001:
			panel.modulate.a = 0.0
		panel.visible = true
		var tween: Tween = panel.create_tween()
		tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(panel, "modulate:a", 1.0, duration)
		_panel_tweens[panel] = tween
	else:
		if not panel.visible:
			return
		var tween: Tween = panel.create_tween()
		tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tween.tween_property(panel, "modulate:a", 0.0, duration)
		tween.finished.connect(_finish_panel_hide.bind(panel), CONNECT_ONE_SHOT)
		_panel_tweens[panel] = tween


func _set_main_visible(show_main: bool) -> void:
	if show_main:
		_go(&"main")
		_slide_panel(main, true, -MAIN_SLIDE, PANEL_SHOW_TIME)
	else:
		_slide_panel(main, false, -MAIN_SLIDE, PANEL_HIDE_TIME)


func _set_settings_visible(show_settings: bool) -> void:
	if show_settings:
		_go(&"settings")
		_fade_panel(settings_backdrop, true, PANEL_SHOW_TIME)
		_fade_panel(settings_header, true, PANEL_SHOW_TIME)
		_slide_panel(settings_menu, true, PANEL_SLIDE, PANEL_SHOW_TIME)
	else:
		_fade_panel(settings_backdrop, false, PANEL_HIDE_TIME)
		_fade_panel(settings_header, false, PANEL_HIDE_TIME)
		_slide_panel(settings_menu, false, PANEL_SLIDE, PANEL_HIDE_TIME)


func _set_online_visible(show_online: bool) -> void:
	if show_online:
		_go(&"online")
		_fade_panel(online_backdrop, true, PANEL_SHOW_TIME)
		_fade_panel(online_header, true, PANEL_SHOW_TIME)
		_slide_panel(online, true, -PANEL_SLIDE, PANEL_SHOW_TIME)
	else:
		_fade_panel(online_backdrop, false, PANEL_HIDE_TIME)
		_fade_panel(online_header, false, PANEL_HIDE_TIME)
		_slide_panel(online, false, -PANEL_SLIDE, PANEL_HIDE_TIME)


func _set_loading_visible(show_loading: bool) -> void:
	if _loading_tween != null and _loading_tween.is_valid():
		_loading_tween.kill()
	if _is_headless:
		_reset_loading_nodes()
		return
	if not show_loading:
		_reset_loading_nodes()
		return
	loading.visible = true
	loading.modulate.a = 0.0
	if loading_dim != null:
		loading_dim.visible = true
		loading_dim.modulate.a = 0.0
	var tween: Tween = create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(loading, "modulate:a", 1.0, 0.2)
	if loading_dim != null:
		tween.tween_property(loading_dim, "modulate:a", 1.0, 0.24)
	_loading_tween = tween


func _reset_loading_nodes() -> void:
	loading.visible = false
	loading.modulate.a = 1.0
	if loading_dim != null:
		loading_dim.visible = false
		loading_dim.modulate.a = 1.0


func _make_button_group(common_parent: Node) -> void:
	var group = ButtonGroup.new()
	for btn in common_parent.get_children():
		if not btn is BaseButton:
			continue
		btn.button_group = group


func _on_loading_done_timer_timeout() -> void:
	if not _transitioning:
		return
	multiplayer.multiplayer_peer = peer
	var level: PackedScene = ResourceLoader.load_threaded_get(LEVEL_PATH)
	if level == null:
		_fail_loading()
		return
	if peer is OfflineMultiplayerPeer:
		var lv := load("res://level/level.gd") as Script
		Cue.now = ""
		Cue.visiting = not _pick.is_empty()
		lv.set(&"start_at", "")
		lv.set(&"from_the_top", false)
		if not _pick.is_empty() and _pick[2] != "prologue" and _pick[2] != "desk":
			lv.set(&"start_at", _pick[2])
			Cue.now = _pick[3]
			emit_signal("replace_main_scene", level)
			return
		if _go_on:
			(load("res://level/level.gd") as Script).set(&"start_at", ["", "--orb", "--city", "--under", "--origin"][_chapter()])
			emit_signal("replace_main_scene", level)
			return
		# Alone, it starts where it started.
		const Prologue = preload("res://prologue/prologue.gd")
		Prologue.next = level
		Prologue.coda = not _pick.is_empty() and _pick[3] == "coda"
		if _pick.is_empty() or _pick[2] == "desk":
			const Desk = preload("res://desk/desk.gd")
			Desk.next = level
			Desk.part = 0
			Desk.ending = not _pick.is_empty() and _pick[3] == "midnight"
			emit_signal("replace_main_scene", load("res://desk/desk.tscn"))
			return
		emit_signal("replace_main_scene", load("res://prologue/prologue.tscn"))
		return
	emit_signal("replace_main_scene", level)


var _go_on: bool = false
const Cue = preload("res://level/cue.gd")
var _pick: Array = [] ## the scene asked for, if one was
var _scenes: Control
var _scenes_button: Button
var _leant: bool = false ## the stick is over


const MONO := preload("res://desk/mono.ttf")
const INK := Color(0.88, 0.88, 0.86)
const DIM := Color(0.80, 0.80, 0.80)
const HOT := Color(0.93, 0.52, 0.34)
const Word = preload("res://menu/word.gd")
var _word: Word
var _was_on: Control
var _since: float = 0.0
var _caret: Label
var _shade: TextureRect
var _dived: float = 0.0
const DIVE: float = 2.3 ## until it is dark
var _tap_n: int = 0


## The menu is the word itself, and him under it.
func _put_him_there() -> void:
	for n: Node in [$PlayerModel, $Floor, $SpotLight3D, $SpotLightBounce, $WorldEnvironment/FogVolume, $MenuFX, $AnimationTree]:
		n.queue_free()
	menu_spotlight = null
	($Music as AudioStreamPlayer).stop()
	var bed := $Music as AudioStreamPlayer
	bed.stream = load("res://audio/music_window.ogg")
	(bed.stream as AudioStreamOggVorbis).loop = true
	bed.bus = &"Music"
	bed.volume_db = -14.0
	bed.play()
	_word = Word.new()
	_word.name = "Word"
	_word.day = _chapter()
	add_child(_word)
	move_child(_word, 0)
	# One sky between them, so that SETTINGS still changes what is on the screen.
	var e: Environment = _word.get(&"_env")
	world_environment.environment = e
	Settings.apply_environment_graphics_settings(e)
	e.volumetric_fog_enabled = false


## What is chosen is somewhere: he looks there.
func _show_him() -> void:
	if _word == null or _word.falling:
		return
	var on: Control = get_viewport().gui_get_focus_owner()
	if on != _was_on:
		_was_on = on
		_since = _anim_time
	var open: bool = not main.visible or settings_menu.visible or online.visible or _scenes.visible
	# On the first screen it is a glance: there is the word to look at.
	_word.on_word = on == null or not open and absf(_anim_time - _since) > 1.8 or _anim_time < 3.0
	if on != null:
		var at: Vector2 = on.get_global_rect().position + Vector2(minf(on.size.x, 260.0), on.size.y) * 0.5
		var far: float = _word.cam.global_position.distance_to(_word.seven.global_position) * (0.45 if open else 0.8)
		_word.look_at_this = _word.cam.project_position(at, far)


## A key while it is coming down: straight there.
func _hurry() -> void:
	if _word != null and _dived < DIVE:
		_dived = DIVE
		_word.skip()
		if _level_loaded:
			loading_done_timer.start(0.15)


func _flat(c: Color, edge: Color, w: int = 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.border_color = edge
	b.set_border_width_all(w)
	b.set_corner_radius_all(3)
	b.content_margin_left = 12
	b.content_margin_right = 12
	b.content_margin_top = 3
	b.content_margin_bottom = 3
	return b


## Everything the colour of the terminal.
func _dress() -> void:
	var th: Theme = ui.theme
	th.set_stylebox(&"normal", &"Button", _flat(Color(1, 1, 1, 0.035), HOT))
	th.set_stylebox(&"hover", &"Button", _flat(Color(1, 1, 1, 0.10), HOT))
	th.set_stylebox(&"pressed", &"Button", _flat(Color(HOT, 0.26), Color(HOT, 0.9), 1))
	th.set_stylebox(&"focus", &"Button", _flat(Color(0, 0, 0, 0), HOT, 1))
	th.set_color(&"font_color", &"Button", INK)
	th.set_color(&"font_focus_color", &"Button", INK)
	th.set_color(&"font_color", &"Label", INK)
	var back := _flat(Color(0.010, 0.014, 0.022, 0.74), Color(1, 1, 1, 0.0))
	for p: Control in [settings_backdrop, online_backdrop]:
		p.add_theme_stylebox_override(&"panel", back)
	for q: Array in [[settings_header, "SETTINGS"], [online_header, "PLAY ONLINE"]]:
		(q[0] as Label).text = q[1]
		(q[0] as Label).add_theme_font_override(&"font", _type())
		(q[0] as Label).add_theme_color_override(&"font_color", INK)
	settings_header.offset_left = 0.0
	# The keys are in here, where somebody would look for them.
	var keys: Control = main.get_node(^"ControlsHint")
	keys.reparent(settings_backdrop, false)
	keys.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	keys.grow_horizontal = Control.GROW_DIRECTION_END
	keys.grow_vertical = Control.GROW_DIRECTION_END
	keys.position = Vector2(474, 28)
	keys.size = Vector2(765, 158)
	# Room on the right for what it is about.
	settings_backdrop.anchor_right = 0.70
	settings_menu.anchor_right = 0.68
	for b: Node in settings_menu.find_children("*", "Button", true, false):
		for c: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
			(b as Button).add_theme_color_override(c, DIM)
		for c: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
			(b as Button).add_theme_color_override(c, Color.WHITE)
		(b as Button).modulate = Color.WHITE
		(b as Button).add_theme_stylebox_override(&"normal", _flat(Color(1, 1, 1, 0.035), HOT))
		(b as Button).add_theme_stylebox_override(&"hover", _flat(Color(1, 1, 1, 0.10), HOT))
		(b as Button).add_theme_stylebox_override(&"pressed", _flat(Color(HOT, 0.26), Color(HOT, 0.9), 1))
	for b: Node in main.get_children():
		if b is Button:
			_plain(b)
	_caret = Label.new()
	_caret.text = "\u276f"
	_caret.add_theme_font_override(&"font", MONO)
	_caret.add_theme_color_override(&"font_color", HOT)
	_caret.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(_caret)
	# The name and the choices, and nothing else.
	for n: Control in [main.get_node(^"Build"), tagline]:
		n.visible = false
	# Something dark in the corner for the words to be on.
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.008, 0.012, 0.02, 0.86), Color(0.008, 0.012, 0.02, 0.60), Color(0.008, 0.012, 0.02, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.0, 0.85)
	gt.fill_to = Vector2(0.82, 0.85)
	_shade = TextureRect.new()
	_shade.texture = gt
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.anchor_right = 0.42
	_shade.anchor_top = 0.28
	add_child(_shade)
	move_child(_shade, title_rect.get_index())
	# Loading: one thin line along the bottom.
	loading_dim.color = Color(0, 0, 0, 0)
	(loading.get_node(^"Label") as Label).visible = false
	loading.anchor_left = 0.0
	loading.anchor_right = 1.0
	loading.offset_left = 0.0
	loading.offset_right = 0.0
	loading.offset_top = -6.0
	loading.offset_bottom = 0.0
	loading_progress.custom_minimum_size = Vector2(0, 4)
	loading_progress.add_theme_stylebox_override(&"background", _line(Color(1, 1, 1, 0.05)))
	loading_progress.add_theme_stylebox_override(&"fill", _line(HOT))


func _line(c: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	return b


static var _face: FontVariation

func _type() -> Font:
	if _face == null:
		_face = FontVariation.new()
		_face.base_font = preload("res://menu/font/PT_Sans-Web-Bold.ttf")
		_face.spacing_glyph = 3
	return _face


## Words, and nothing round them.
func _plain(b: Button) -> void:
	for st: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_font_override(&"font", _type())
	b.add_theme_color_override(&"font_color", DIM)
	for c: StringName in [&"font_focus_color", &"font_hover_color", &"font_pressed_color"]:
		b.add_theme_color_override(c, INK)


func _tap(db: float, pitch: float = 1.0) -> void:
	if _is_headless or _anim_time < 0.2:
		return
	_tap_n = (_tap_n + randi_range(1, 3)) % 4
	var a := AudioStreamPlayer.new()
	a.stream = load("res://audio/sfx/key_%d.wav" % (1 + _tap_n))
	a.bus = &"SFX"
	a.volume_db = db
	a.pitch_scale = pitch * randf_range(0.93, 1.05)
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


## It is out there, nine metres high. Nothing is printed over it.
func _name_it() -> void:
	title_rect.texture = null
	tagline.visible = false


## Down the left, from the bottom up.
func _set_out() -> void:
	var y: float = 956.0
	for n: String in ["Quit", "Settings", "Scenes", "PlayOnline", "Difficulty", "Play", "Continue"]:
		var b := main.get_node_or_null(NodePath(n)) as Button
		if b == null:
			continue
		b.position = Vector2(100, y)
		y -= {"PlayOnline": 40.0, "Difficulty": 54.0}.get(n, 60.0)


## Any part of it, in any order. Two columns, in the order they happen.
func _add_scenes() -> void:
	_scenes_button = play_button.duplicate(0) as Button
	_scenes_button.name = "Scenes"
	_scenes_button.text = "SCENES"
	# Between PLAY ONLINE and SETTINGS.
	var online_button: Button = main.get_node(^"PlayOnline")
	_scenes_button.position = Vector2(100, online_button.position.y + 66.0)
	for k in 2:
		var b: Button = [settings_button, quit_button][k]
		b.position.y = _scenes_button.position.y + 66.0 * float(k + 1)
	_scenes_button.pressed.connect(_show_scenes.bind(true))
	main.add_child(_scenes_button)
	main.move_child(_scenes_button, online_button.get_index() + 1)
	_scenes = Control.new()
	_scenes.name = "ScenePicker"
	_scenes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scenes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scenes.visible = false
	ui.add_child(_scenes)
	var back := Panel.new()
	back.add_theme_stylebox_override(&"panel", (online_backdrop as Panel).get_theme_stylebox(&"panel"))
	back.position = Vector2(64, 286)
	back.size = Vector2(1130, 726)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scenes.add_child(back)
	var rows: int = ceili(Cue.SCENES.size() / 2.0)
	for i in Cue.SCENES.size():
		var s: Array = Cue.SCENES[i]
		var at := Vector2(100.0 + 540.0 * float(i / rows), 308.0 + 64.0 * float(i % rows))
		var b := Button.new()
		b.name = "Scene%02d" % i
		b.text = s[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override(&"font_size", 22)
		b.position = at
		b.size = Vector2(384, 38)
		_plain(b)
		# Or sit back, and he does it.
		var see := Button.new()
		see.name = "Watch%02d" % i
		see.text = "WATCH"
		see.add_theme_font_size_override(&"font_size", 18)
		see.position = at + Vector2(396, 2)
		see.size = Vector2(96, 34)
		_plain(see)
		see.pressed.connect(func() -> void: get_parent().call(&"watch", s))
		b.pressed.connect(func() -> void:
			_pick = s
			_go_on = false
			peer = OfflineMultiplayerPeer.new()
			_scenes.visible = false
			_on_play_pressed())
		_scenes.add_child(b)
		_scenes.add_child(see)
		var l := Label.new()
		l.text = s[1]
		l.position = at + Vector2(0, 36)
		l.add_theme_font_size_override(&"font_size", 15)
		l.add_theme_color_override(&"font_color", DIM)
		_scenes.add_child(l)
	var home := Button.new()
	home.name = "Back"
	home.text = "BACK"
	home.alignment = HORIZONTAL_ALIGNMENT_LEFT
	home.add_theme_font_size_override(&"font_size", 22)
	home.position = Vector2(100, 308.0 + 64.0 * float(rows) + 12.0)
	home.size = Vector2(200, 38)
	_plain(home)
	home.pressed.connect(_show_scenes.bind(false))
	_scenes.add_child(home)


func _go(place: StringName) -> void:
	if _word != null:
		_word.go(place)


func _show_scenes(on: bool) -> void:
	_go(&"scenes" if on else &"main")
	_scenes.visible = on
	_set_main_visible(not on)
	if on:
		(_scenes.get_node(^"Scene00") as Button).grab_focus()
	else:
		_scenes_button.grab_focus()


func _chapter() -> int:
	return clampi(int(Settings.config_file.get_value("game", "chapter", 0)), 0, 4)


## Over PLAY, once there is somewhere to go back to.
func _add_continue() -> void:
	if _chapter() == 0:
		return
	var b := play_button.duplicate(0) as Button
	b.name = "Continue"
	b.text = "CONTINUE   " + ["", "THE STATION", "THE CITY", "UNDER THE BAY", "THE ORIGIN"][_chapter()]
	# Make room for it: everything down to PLAY ONLINE moves over a little.
	for n: Button in [play_button, main.get_node(^"Difficulty"), main.get_node(^"PlayOnline")]:
		n.position.y += 42.0
	b.position = play_button.position - Vector2(0, play_button.size.y + 16.0)
	b.pressed.connect(func() -> void:
		_go_on = true
		_on_play_pressed())
	main.add_child(b)
	main.move_child(b, play_button.get_index())
	b.grab_focus.call_deferred()


## Under PLAY: all three, and the one it is. Left and right go along them, a
## press goes to the next.
func _add_difficulty() -> void:
	var b := Button.new()
	b.name = "Difficulty"
	b.size = Vector2(480, 40)
	b.add_theme_font_size_override(&"font_size", 24)
	_plain(b)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 20)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(row)
	var names: Array[Label] = []
	for n: String in Difficulty.NAMES:
		var l := Label.new()
		l.text = n
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.add_theme_font_override(&"font", _type())
		l.add_theme_font_size_override(&"font_size", 24)
		# The last one stands in front of the light.
		l.add_theme_constant_override(&"outline_size", 6)
		l.add_theme_color_override(&"font_outline_color", Color(0.03, 0.03, 0.04, 0.36))
		row.add_child(l)
		names.append(l)
	var show_it := func() -> void:
		for i in names.size():
			names[i].add_theme_color_override(&"font_color", HOT if i == Difficulty.level else Color(DIM, 0.72))
	show_it.call()
	b.pressed.connect(func() -> void:
		for i in names.size():
			# With a mouse, the one that was pointed at.
			if Input.is_action_just_released(&"ui_accept") or Input.is_action_just_pressed(&"ui_accept"):
				break
			if names[i].get_global_rect().has_point(b.get_global_mouse_position()):
				Settings.set_difficulty(i)
				show_it.call()
				return
		Settings.next_difficulty()
		show_it.call())
	b.gui_input.connect(func(e: InputEvent) -> void:
		if not (e.is_action(&"ui_right") or e.is_action(&"ui_left")):
			return
		b.accept_event()
		# A stick says so many times over: once is enough.
		var way: int = int(e.is_action_pressed(&"ui_right")) - int(e.is_action_pressed(&"ui_left"))
		if way != 0 and not _leant:
			Settings.set_difficulty(posmod(Difficulty.level + way, names.size()))
			_tap(-9.0)
			show_it.call()
		_leant = way != 0 and e is InputEventJoypadMotion)
	main.add_child(b)
	main.move_child(b, play_button.get_index() + 1)
	var at: int = 0
	for o: Array in Settings.comforts():
		var s := Button.new()
		s.alignment = HORIZONTAL_ALIGNMENT_LEFT
		s.add_theme_font_size_override(&"font_size", 17)
		s.text = (o[0] as Callable).call()
		_plain(s)
		s.add_theme_font_override(&"font", MONO) # the numbers line up
		s.pressed.connect(func() -> void:
			(o[1] as Callable).call()
			s.text = (o[0] as Callable).call())
		settings_menu.add_child(s)
		settings_menu.move_child(s, at)
		at += 1


func _on_play_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	_level_loaded = false
	_displayed_progress = 0.0
	loading_progress.value = 0.0

	if _is_headless:
		# Deterministic immediate path for headless runs/tests.
		var level: PackedScene = ResourceLoader.load(LEVEL_PATH, "", ResourceLoader.CACHE_MODE_REUSE)
		if level == null:
			print("Error while loading level")
			_transitioning = false
			_set_online_visible(false)
			_set_main_visible(true)
			return
		emit_signal("replace_main_scene", level)
		return

	_set_loading_visible(true)
	_set_main_visible(false)
	_set_online_visible(false)
	for c: Control in [title_rect, _shade]:
		if c != null:
			c.create_tween().tween_property(c, ^"modulate:a", 0.0, 0.7)
	if _word != null:
		_word.fall()
		if _loading_tween != null:
			_loading_tween.kill()
		loading.modulate.a = 0.0
		_dived = 0.0
	# Single worker thread (use_sub_threads=false) avoids cyclic-resource races on
	# the large GLB imports and keeps the main thread's frame pacing stable.
	var err: Error = _fetch()
	if err != OK:
		# Threaded loading unavailable; fall back to a direct load.
		var level: PackedScene = ResourceLoader.load(LEVEL_PATH, "", ResourceLoader.CACHE_MODE_REUSE)
		if level == null:
			print("Error while loading level")
			_fail_loading()
			return
		emit_signal("replace_main_scene", level)


## The game is fetched while the menu is being looked at, so that nothing has to
## be waited for in the dark. Asked twice, it goes on with the first.
func _fetch() -> Error:
	if ResourceLoader.load_threaded_get_status(LEVEL_PATH) in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]:
		return OK
	return ResourceLoader.load_threaded_request(LEVEL_PATH, "", false, ResourceLoader.CACHE_MODE_REUSE)


func _fail_loading() -> void:
	_pick = []
	for c: Control in [title_rect, _shade]:
		if c != null:
			c.modulate.a = 1.0
	if _word != null:
		_word.rise()
	_transitioning = false
	_level_loaded = false
	_displayed_progress = 0.0
	loading_progress.value = 0.0
	_set_loading_visible(false)
	_set_online_visible(false)
	_set_main_visible(true)


func _on_settings_pressed() -> void:
	_set_main_visible(false)
	_set_online_visible(false)
	_set_settings_visible(true)
	settings_action_cancel.grab_focus()

	if (
			Settings.config_file.get_value("video", "display_mode") == Window.MODE_WINDOWED
			or Settings.config_file.get_value("video", "display_mode") == Window.MODE_MAXIMIZED
	):
		display_mode_windowed.button_pressed = true
	elif Settings.config_file.get_value("video", "display_mode") == Window.MODE_FULLSCREEN:
		display_mode_fullscreen.button_pressed = true
	else:
		display_mode_exclusive_fullscreen.button_pressed = true

	if Settings.config_file.get_value("video", "vsync") == DisplayServer.VSYNC_DISABLED:
		vsync_disabled.button_pressed = true
	elif Settings.config_file.get_value("video", "vsync") == DisplayServer.VSYNC_ENABLED:
		vsync_enabled.button_pressed = true
	elif Settings.config_file.get_value("video", "vsync") == DisplayServer.VSYNC_ADAPTIVE:
		vsync_adaptive.button_pressed = true
	else:
		vsync_mailbox.button_pressed = true

	if Settings.config_file.get_value("video", "max_fps") == 30:
		max_fps_30.button_pressed = true
	elif Settings.config_file.get_value("video", "max_fps") == 40:
		max_fps_40.button_pressed = true
	elif Settings.config_file.get_value("video", "max_fps") == 60:
		max_fps_60.button_pressed = true
	elif Settings.config_file.get_value("video", "max_fps") == 72:
		max_fps_72.button_pressed = true
	elif Settings.config_file.get_value("video", "max_fps") == 90:
		max_fps_90.button_pressed = true
	elif Settings.config_file.get_value("video", "max_fps") == 120:
		max_fps_120.button_pressed = true
	elif Settings.config_file.get_value("video", "max_fps") == 144:
		max_fps_144.button_pressed = true
	else:
		max_fps_unlimited.button_pressed = true

	if is_equal_approx(Settings.config_file.get_value("video", "resolution_scale"), 1.0 / 3.0):
		resolution_scale_ultra_performance.button_pressed = true
	elif is_equal_approx(Settings.config_file.get_value("video", "resolution_scale"), 1.0 / 2.0):
		resolution_scale_performance.button_pressed = true
	elif is_equal_approx(Settings.config_file.get_value("video", "resolution_scale"), 1.0 / 1.7):
		resolution_scale_balanced.button_pressed = true
	elif is_equal_approx(Settings.config_file.get_value("video", "resolution_scale"), 1.0 / 1.5):
		resolution_scale_quality.button_pressed = true
	elif is_equal_approx(Settings.config_file.get_value("video", "resolution_scale"), 1.0 / 1.3):
		resolution_scale_ultra_quality.button_pressed = true
	else:
		resolution_scale_native.button_pressed = true

	if Settings.config_file.get_value("video", "scale_filter") == Viewport.SCALING_3D_MODE_NEAREST:
		scale_filter_nearest.button_pressed = true
	elif Settings.config_file.get_value("video", "scale_filter") == Viewport.SCALING_3D_MODE_BILINEAR:
		scale_filter_bilinear.button_pressed = true
	elif Settings.config_file.get_value("video", "scale_filter") == Viewport.SCALING_3D_MODE_FSR:
		scale_filter_fsr1.button_pressed = true
	elif Settings.config_file.get_value("video", "scale_filter") == Viewport.SCALING_3D_MODE_FSR2:
		scale_filter_fsr2.button_pressed = true
	elif Settings.config_file.get_value("video", "scale_filter") == Viewport.SCALING_3D_MODE_METALFX_SPATIAL:
		scale_filter_metalfx_spatial.button_pressed = true
	elif Settings.config_file.get_value("video", "scale_filter") == Viewport.SCALING_3D_MODE_METALFX_TEMPORAL:
		scale_filter_metalfx_temporal.button_pressed = true
	else:
		if metalfx_supported:
			scale_filter_metalfx_temporal.button_pressed = true
		else:
			scale_filter_fsr2.button_pressed = true

	if Settings.config_file.get_value("rendering", "gi_type") == Settings.GIType.LIGHTMAP_GI:
		gi_lightmapgi.button_pressed = true
	elif Settings.config_file.get_value("rendering", "gi_type") == Settings.GIType.VOXEL_GI:
		gi_voxelgi.button_pressed = true
	elif Settings.config_file.get_value("rendering", "gi_type") == Settings.GIType.SDFGI:
		gi_sdfgi.button_pressed = true

	if Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.DISABLED:
		gi_disabled.button_pressed = true
	elif Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.LOW:
		gi_low.button_pressed = true
	elif Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.HIGH:
		gi_high.button_pressed = true

	if not Settings.config_file.get_value("rendering", "taa"):
		taa_disabled.button_pressed = true
	else:
		taa_enabled.button_pressed = true

	if Settings.config_file.get_value("rendering", "msaa") == Viewport.MSAA_DISABLED:
		msaa_disabled.button_pressed = true
	elif Settings.config_file.get_value("rendering", "msaa") == Viewport.MSAA_2X:
		msaa_2x.button_pressed = true
	elif Settings.config_file.get_value("rendering", "msaa") == Viewport.MSAA_4X:
		msaa_4x.button_pressed = true
	elif Settings.config_file.get_value("rendering", "msaa") == Viewport.MSAA_8X:
		msaa_8x.button_pressed = true

	if Settings.config_file.get_value("rendering", "screen_space_aa") == Viewport.SCREEN_SPACE_AA_DISABLED:
		screen_space_aa_disabled.button_pressed = true
	elif Settings.config_file.get_value("rendering", "screen_space_aa") == Viewport.SCREEN_SPACE_AA_FXAA:
		screen_space_aa_fxaa.button_pressed = true
	elif Settings.config_file.get_value("rendering", "screen_space_aa") == Viewport.SCREEN_SPACE_AA_SMAA:
		screen_space_aa_smaa.button_pressed = true

	if not Settings.config_file.get_value("rendering", "shadow_mapping"):
		shadow_mapping_disabled.button_pressed = true
	else:
		shadow_mapping_enabled.button_pressed = true

	if Settings.config_file.get_value("rendering", "ssao_quality") == -1:
		ssao_disabled.button_pressed = true
	elif Settings.config_file.get_value("rendering", "ssao_quality") == RenderingServer.ENV_SSAO_QUALITY_MEDIUM:
		ssao_medium.button_pressed = true
	elif Settings.config_file.get_value("rendering", "ssao_quality") == RenderingServer.ENV_SSAO_QUALITY_HIGH:
		ssao_high.button_pressed = true

	if Settings.config_file.get_value("rendering", "ssil_quality") == -1:
		ssil_disabled.button_pressed = true
	elif Settings.config_file.get_value("rendering", "ssil_quality") == RenderingServer.ENV_SSIL_QUALITY_MEDIUM:
		ssil_medium.button_pressed = true
	elif Settings.config_file.get_value("rendering", "ssil_quality") == RenderingServer.ENV_SSIL_QUALITY_HIGH:
		ssil_high.button_pressed = true

	if not Settings.config_file.get_value("rendering", "bloom"):
		bloom_disabled.button_pressed = true
	else:
		bloom_enabled.button_pressed = true

	if not Settings.config_file.get_value("rendering", "volumetric_fog"):
		volumetric_fog_disabled.button_pressed = true
	else:
		volumetric_fog_enabled.button_pressed = true


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_apply_pressed() -> void:
	# Commit and apply first so any window/resolution change happens while the
	# settings panel is still fully opaque, then transition back to the main menu.
	if display_mode_windowed.button_pressed:
		Settings.config_file.set_value("video", "display_mode", Window.MODE_WINDOWED)
	elif display_mode_fullscreen.button_pressed:
		Settings.config_file.set_value("video", "display_mode", Window.MODE_FULLSCREEN)
	elif display_mode_exclusive_fullscreen.button_pressed:
		Settings.config_file.set_value("video", "display_mode", Window.MODE_EXCLUSIVE_FULLSCREEN)

	if vsync_disabled.button_pressed:
		Settings.config_file.set_value("video", "vsync", DisplayServer.VSYNC_DISABLED)
	elif vsync_enabled.button_pressed:
		Settings.config_file.set_value("video", "vsync", DisplayServer.VSYNC_ENABLED)
	elif vsync_adaptive.button_pressed:
		Settings.config_file.set_value("video", "vsync", DisplayServer.VSYNC_ADAPTIVE)
	elif vsync_mailbox.button_pressed:
		Settings.config_file.set_value("video", "vsync", DisplayServer.VSYNC_MAILBOX)

	if max_fps_30.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 30)
	elif max_fps_40.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 40)
	elif max_fps_60.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 60)
	elif max_fps_72.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 72)
	elif max_fps_90.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 90)
	elif max_fps_120.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 120)
	elif max_fps_144.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 144)
	elif max_fps_unlimited.button_pressed:
		Settings.config_file.set_value("video", "max_fps", 0)

	if resolution_scale_ultra_performance.button_pressed:
		Settings.config_file.set_value("video", "resolution_scale", 1.0 / 3.0)
	elif resolution_scale_performance.button_pressed:
		Settings.config_file.set_value("video", "resolution_scale", 1.0 / 2.0)
	elif resolution_scale_balanced.button_pressed:
		Settings.config_file.set_value("video", "resolution_scale", 1.0 / 1.7)
	elif resolution_scale_quality.button_pressed:
		Settings.config_file.set_value("video", "resolution_scale", 1.0 / 1.5)
	elif resolution_scale_ultra_quality.button_pressed:
		Settings.config_file.set_value("video", "resolution_scale", 1.0 / 1.3)
	elif resolution_scale_native.button_pressed:
		Settings.config_file.set_value("video", "resolution_scale", 1.0)

	if scale_filter_nearest.button_pressed:
		Settings.config_file.set_value("video", "scale_filter", Viewport.SCALING_3D_MODE_NEAREST)
	elif scale_filter_bilinear.button_pressed:
		Settings.config_file.set_value("video", "scale_filter", Viewport.SCALING_3D_MODE_BILINEAR)
	elif scale_filter_fsr1.button_pressed:
		Settings.config_file.set_value("video", "scale_filter", Viewport.SCALING_3D_MODE_FSR)
	elif scale_filter_fsr2.button_pressed:
		Settings.config_file.set_value("video", "scale_filter", Viewport.SCALING_3D_MODE_FSR2)
	elif scale_filter_metalfx_spatial.button_pressed:
		Settings.config_file.set_value("video", "scale_filter", Viewport.SCALING_3D_MODE_METALFX_SPATIAL)
	elif scale_filter_metalfx_temporal.button_pressed:
		Settings.config_file.set_value("video", "scale_filter", Viewport.SCALING_3D_MODE_METALFX_TEMPORAL)

	if gi_lightmapgi.button_pressed:
		Settings.config_file.set_value("rendering", "gi_type", Settings.GIType.LIGHTMAP_GI)
	elif gi_voxelgi.button_pressed:
		Settings.config_file.set_value("rendering", "gi_type", Settings.GIType.VOXEL_GI)
	elif gi_sdfgi.button_pressed:
		Settings.config_file.set_value("rendering", "gi_type", Settings.GIType.SDFGI)

	if gi_low.button_pressed:
		Settings.config_file.set_value("rendering", "gi_quality", Settings.GIQuality.LOW)
	elif gi_high.button_pressed:
		Settings.config_file.set_value("rendering", "gi_quality", Settings.GIQuality.HIGH)
	elif gi_disabled.button_pressed:
		Settings.config_file.set_value("rendering", "gi_quality", Settings.GIQuality.DISABLED)

	Settings.config_file.set_value("rendering", "taa", taa_enabled.button_pressed)

	if msaa_disabled.button_pressed:
		Settings.config_file.set_value("rendering", "msaa", Viewport.MSAA_DISABLED)
	elif msaa_2x.button_pressed:
		Settings.config_file.set_value("rendering", "msaa", Viewport.MSAA_2X)
	elif msaa_4x.button_pressed:
		Settings.config_file.set_value("rendering", "msaa", Viewport.MSAA_4X)
	elif msaa_8x.button_pressed:
		Settings.config_file.set_value("rendering", "msaa", Viewport.MSAA_8X)

	if screen_space_aa_disabled.button_pressed:
		Settings.config_file.set_value("rendering", "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED)
	elif screen_space_aa_fxaa.button_pressed:
		Settings.config_file.set_value("rendering", "screen_space_aa", Viewport.SCREEN_SPACE_AA_FXAA)
	elif screen_space_aa_smaa.button_pressed:
		Settings.config_file.set_value("rendering", "screen_space_aa", Viewport.SCREEN_SPACE_AA_SMAA)

	Settings.config_file.set_value("rendering", "shadow_mapping", shadow_mapping_enabled.button_pressed)


	if ssao_disabled.button_pressed:
		Settings.config_file.set_value("rendering", "ssao_quality", -1)
	elif ssao_medium.button_pressed:
		Settings.config_file.set_value("rendering", "ssao_quality", RenderingServer.ENV_SSAO_QUALITY_MEDIUM)
	elif ssao_high.button_pressed:
		Settings.config_file.set_value("rendering", "ssao_quality", RenderingServer.ENV_SSAO_QUALITY_HIGH)

	if ssil_disabled.button_pressed:
		Settings.config_file.set_value("rendering", "ssil_quality", -1)
	elif ssil_medium.button_pressed:
		Settings.config_file.set_value("rendering", "ssil_quality", RenderingServer.ENV_SSIL_QUALITY_MEDIUM)
	elif ssil_high.button_pressed:
		Settings.config_file.set_value("rendering", "ssil_quality", RenderingServer.ENV_SSIL_QUALITY_HIGH)

	Settings.config_file.set_value("rendering", "bloom", bloom_enabled.button_pressed)
	Settings.config_file.set_value("rendering", "volumetric_fog", volumetric_fog_enabled.button_pressed)

	# Apply relevant settings directly.
	Settings.apply_graphics_settings(get_window(), world_environment.environment, self)
	if bool(Settings.config_file.get_value("rendering", "shadow_mapping")) and menu_spotlight != null:
		menu_spotlight.shadow_enabled = true

	Settings.save_settings()

	_set_settings_visible(false)
	_set_main_visible(true)
	settings_button.grab_focus()


func _on_cancel_pressed() -> void:
	var from: Button = main.get_node(^"PlayOnline") if online.visible else settings_button
	_set_settings_visible(false)
	_set_online_visible(false)
	_set_main_visible(true)
	from.grab_focus() # back on what was pressed


func _on_play_online_pressed() -> void:
	_set_online_visible(true)
	_set_main_visible(false)
	var host_button: Button = online.get_node_or_null(^"Host") as Button
	if host_button != null:
		host_button.grab_focus()


func _on_host_pressed() -> void:
	peer = ENetMultiplayerPeer.new()
	peer.create_server(int(online_port.value))
	_on_play_pressed()
	_set_online_visible(false)


func _on_connect_pressed() -> void:
	peer = ENetMultiplayerPeer.new()
	peer.create_client(online_address.text, int(online_port.value))
	_on_play_pressed()
	_set_online_visible(false)
