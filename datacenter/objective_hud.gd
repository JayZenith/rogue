extends CanvasLayer
## In-game objective panel for the datacenter hall plus UNIT-07 narration
## triggers. Only the top-left objective panel is drawn (no subtitles / no
## bottom text); the robot's internal monologue is delivered by the voice lines
## through GameAudio.play_narration("intro" / "reminder" / "activation").
## Built in code so the datacenter can add it as a child without touching
## player/menu scenes. Cleans up with its parent node.

const FONT_PATH: String = "res://menu/font/PT_Sans-Web-Bold.ttf"

const INTRO_DELAY: float = 1.8
const INTRO_Z: float = 56.0
const REMINDER_DISTANCE: float = 30.0
const REMINDER_INTERVAL: float = 40.0 # only for somebody who has lost his way
const WARNING_HOLD: float = 8.0

enum ObjMode { CORE, WARNING, SURVIVE }

const ACTIVATION_TEXT: String = "Oh, perfect. The core's opening. Because a giant killer robot is exactly what I needed today. Everything I've got — right now!"

var narration_history: Array[StringName] = []
var sfx_history: Array[StringName] = []

var _core: Node3D = null
var _required: int = 10
var _hits: int = 0

var _mode: int = ObjMode.CORE
var _activated: bool = false
var _warning_t: float = 0.0
var _hit_flash: float = 0.0
var _progress_flash: float = 0.0
var _progress_shown: float = 0.0
var _t: float = 0.0

var _intro_played: bool = false
var _intro_done: bool = false

var _last_reminder_t: float = 0.0
var _player_cache: Node3D = null
var _player_scan_timer: float = 0.0

var _font: Font = null
var _objective_root: Control
var _objective_bg: ColorRect
var _objective_accent: ColorRect
var _objective_label: Label
var _progress_track: Control
var _progress_fill: ColorRect


func _ready() -> void:
	layer = 5
	_load_font()
	_build_objective_ui()
	_refresh_objective()
	set_process(true)


## Called by the datacenter once the core exists.
func configure(core_node: Node3D, hits_required: int) -> void:
	_core = core_node
	_required = maxi(hits_required, 1)
	_refresh_objective()


## Called on every core hit.
func update_core_hits(hits: int, hits_required: int) -> void:
	_hits = clampi(hits, 0, maxi(hits_required, 1))
	_required = maxi(hits_required, 1)
	_hit_flash = 1.0
	_progress_flash = 1.0
	if not _activated:
		_mode = ObjMode.CORE
		_refresh_objective()


## Called once the core opens / the giant robot wakes up.
func on_core_activated() -> void:
	if _activated:
		return
	_activated = true
	_intro_played = true
	_intro_done = true
	_mode = ObjMode.WARNING
	_warning_t = 0.0
	_progress_shown = 1.0
	_progress_flash = 1.0
	_refresh_objective()
	_play_sfx(&"core_destroy")
	_play_narration(&"activation")


# ---------------------------------------------------------------------------
# Public read-only helpers (useful for tests / debugging).
# ---------------------------------------------------------------------------

func get_objective_text() -> String:
	return _objective_label.text if _objective_label != null else ""


func get_objective_mode() -> int:
	return _mode


func has_intro_narration_played() -> bool:
	return _intro_played


# Legacy subtitle getters kept only so older callers/tests do not crash; the
# subtitle UI no longer exists.
func is_subtitle_visible() -> bool:
	return false


func get_subtitle_alpha() -> float:
	return 0.0


func get_subtitle_text() -> String:
	return ""


func get_subtitle_speaker() -> String:
	return ""


func get_visible_subtitle_chars() -> int:
	return 0


# ---------------------------------------------------------------------------
# Per-frame state: intro narration, reminders, objective warning timer.
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	_update_intro_narration()
	_update_reminders(delta)
	_update_objective(delta)


func _update_intro_narration() -> void:
	if _intro_played or _activated:
		return
	# It is about the ones standing there: once he can see the first of them.
	var by: Variant = get_parent().get(&"director")
	var who: Node3D = by.player if by != null and is_instance_valid(by.player) else null
	if _t >= INTRO_DELAY and (_t > 45.0 or who != null and who.global_position.z < INTRO_Z):
		_intro_played = true
		_intro_done = true
		_last_reminder_t = _t
		_play_sfx(&"objective")
		_play_narration(&"intro")


func _update_reminders(delta: float) -> void:
	if not _intro_done or _activated:
		return
	# Not over anything else that is being said in there, nor straight after it.
	var scares: Node = get_parent().get(&"_scares")
	if scares != null and (scares.speaking or scares.busy):
		_last_reminder_t = _t
	if _t - _last_reminder_t < REMINDER_INTERVAL:
		return
	_player_scan_timer -= delta
	if _player_scan_timer <= 0.0 or _player_cache == null or not is_instance_valid(_player_cache):
		_player_scan_timer = 0.5
		_player_cache = _find_player()
	_last_reminder_t = _t
	if _player_cache != null and is_instance_valid(_player_cache) and _player_cache.global_position.distance_to(_core_position()) <= REMINDER_DISTANCE:
		return # it is right in front of him
	_play_sfx(&"objective")
	_play_narration(&"reminder")


func _update_objective(delta: float) -> void:
	if _mode == ObjMode.WARNING and _activated:
		_warning_t += delta
		if _objective_root != null:
			var a: float = 0.8 + 0.2 * (0.5 + 0.5 * sin(_warning_t * 8.0))
			_objective_root.modulate = Color(1.0, 1.0, 1.0, a)
		if _warning_t >= WARNING_HOLD:
			_mode = ObjMode.SURVIVE
			_refresh_objective()
	_hit_flash *= exp(-delta * 5.2)
	if _hit_flash < 0.002:
		_hit_flash = 0.0
	_progress_flash *= exp(-delta * 5.8)
	if _progress_flash < 0.002:
		_progress_flash = 0.0
	if _objective_label == null:
		return
	if _mode == ObjMode.CORE:
		# Smooth slide-in at game start + animated progress fill + hit pulse.
		var intro_k: float = clampf(_t / 0.45, 0.0, 1.0)
		intro_k = intro_k * intro_k * (3.0 - 2.0 * intro_k)
		if _objective_root != null:
			_objective_root.modulate = Color(1.0, 1.0, 1.0, intro_k)
		var target: float = clampf(float(_hits) / float(maxi(_required, 1)), 0.0, 1.0)
		# Critically-smooth exponential ease toward the target fill ratio.
		_progress_shown = lerpf(_progress_shown, target, 1.0 - exp(-delta * 14.0))
		if absf(target - _progress_shown) < 0.0005:
			_progress_shown = target
		if _progress_fill != null:
			_progress_fill.anchor_right = _progress_shown
			_progress_fill.modulate = Color(1.0, 1.0, 1.0, 1.0).lerp(Color(1.75, 1.7, 1.55, 1.0), _progress_flash)
		if _objective_accent != null:
			_objective_accent.color = Color(0.16, 0.78, 1.0).lerp(Color(1.0, 0.92, 0.72), _hit_flash * 0.85)
		_objective_label.modulate = Color(1.0, 1.0, 1.0, 1.0).lerp(Color(1.0, 0.86, 0.5, 1.0), _hit_flash)
	else:
		_objective_label.modulate = Color(1.0, 1.0, 1.0, 1.0)


# ---------------------------------------------------------------------------
# Objective state
# ---------------------------------------------------------------------------

func _refresh_objective() -> void:
	if _objective_label == null:
		return
	match _mode:
		ObjMode.WARNING:
			_objective_label.text = "WARNING // IT IS AWAKE"
			_objective_label.add_theme_color_override(&"font_color", Color(1.0, 0.46, 0.32))
			_objective_accent.color = Color(1.0, 0.24, 0.14)
			_objective_bg.color = Color(0.085, 0.024, 0.02, 0.8)
			_progress_track.visible = true
			_progress_fill.anchor_right = 1.0
			_progress_fill.color = Color(1.0, 0.25, 0.16)
			_progress_fill.modulate = Color(1.0, 1.0, 1.0, 1.0)
			_progress_shown = 1.0
		ObjMode.SURVIVE:
			_objective_label.text = "OBJECTIVE // SURVIVE"
			_objective_label.add_theme_color_override(&"font_color", Color(1.0, 0.76, 0.38))
			_objective_accent.color = Color(1.0, 0.58, 0.18)
			_objective_bg.color = Color(0.03, 0.055, 0.09, 0.72)
			_progress_track.visible = false
			_objective_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_:
			_objective_label.text = "THE COPY RUNS HERE // DESTROY THE CORE (%d / %d)" % [mini(_hits, _required), _required]
			_objective_label.add_theme_color_override(&"font_color", Color(0.75, 0.92, 1.0))
			_objective_accent.color = Color(0.16, 0.78, 1.0)
			_objective_bg.color = Color(0.03, 0.055, 0.09, 0.72)
			_progress_track.visible = true
			var ratio: float = clampf(float(_hits) / float(maxi(_required, 1)), 0.0, 1.0)
			var fill_col: Color = Color(0.2, 0.82, 1.0)
			if ratio > 0.5:
				fill_col = Color(1.0, 0.62, 0.16).lerp(Color(1.0, 0.26, 0.16), (ratio - 0.5) * 2.0)
			else:
				fill_col = Color(0.2, 0.82, 1.0).lerp(Color(1.0, 0.62, 0.16), ratio * 2.0)
			_progress_fill.color = fill_col


# ---------------------------------------------------------------------------
# UI construction (top-left objective panel only)
# ---------------------------------------------------------------------------

func _load_font() -> void:
	if ResourceLoader.exists(FONT_PATH):
		var res: Resource = load(FONT_PATH)
		if res is Font:
			_font = res as Font


func _style_label(label: Label, font_size: int, color: Color, outline: int = 4) -> void:
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color(0.01, 0.02, 0.04, 0.85))
	label.add_theme_constant_override(&"outline_size", outline)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		label.add_theme_font_override(&"font", _font)


func _build_objective_ui() -> void:
	# Root container so modulate can pulse the whole panel (top-left corner).
	_objective_root = Control.new()
	_objective_root.name = "ObjectiveRoot"
	_objective_root.anchor_left = 0.0
	_objective_root.anchor_top = 0.0
	_objective_root.anchor_right = 0.0
	_objective_root.anchor_bottom = 0.0
	_objective_root.offset_left = 28.0
	_objective_root.offset_top = 24.0
	_objective_root.offset_right = 628.0
	_objective_root.offset_bottom = 116.0
	_objective_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_root.visible = false
	add_child(_objective_root)

	_objective_bg = ColorRect.new()
	_objective_bg.name = "ObjectiveBackground"
	_objective_bg.color = Color(0.03, 0.055, 0.09, 0.72)
	_objective_bg.anchor_left = 0.0
	_objective_bg.anchor_top = 0.0
	_objective_bg.anchor_right = 1.0
	_objective_bg.anchor_bottom = 1.0
	_objective_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_root.add_child(_objective_bg)

	_objective_accent = ColorRect.new()
	_objective_accent.name = "ObjectiveAccent"
	_objective_accent.color = Color(0.16, 0.78, 1.0)
	_objective_accent.anchor_left = 0.0
	_objective_accent.anchor_top = 0.0
	_objective_accent.anchor_right = 0.0
	_objective_accent.anchor_bottom = 1.0
	_objective_accent.offset_left = 0.0
	_objective_accent.offset_top = 0.0
	_objective_accent.offset_right = 4.0
	_objective_accent.offset_bottom = 0.0
	_objective_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_root.add_child(_objective_accent)

	var margin := MarginContainer.new()
	margin.name = "ObjectiveMargin"
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override(&"margin_left", 18)
	margin.add_theme_constant_override(&"margin_right", 16)
	margin.add_theme_constant_override(&"margin_top", 9)
	margin.add_theme_constant_override(&"margin_bottom", 9)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "ObjectiveVBox"
	vbox.add_theme_constant_override(&"separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	var header := Label.new()
	header.name = "ObjectiveHeader"
	header.text = "DIRECTIVE // UNIT-07"
	_style_label(header, 12, Color(0.42, 0.64, 0.8), 2)
	vbox.add_child(header)

	_objective_label = Label.new()
	_objective_label.name = "ObjectiveLabel"
	_objective_label.text = "THE COPY RUNS HERE // DESTROY THE CORE (0 / 10)"
	_style_label(_objective_label, 19, Color(0.75, 0.92, 1.0), 4)
	vbox.add_child(_objective_label)

	_progress_track = Control.new()
	_progress_track.name = "ObjectiveProgressTrack"
	_progress_track.custom_minimum_size = Vector2(0.0, 6.0)
	_progress_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_progress_track)

	var track_bg := ColorRect.new()
	track_bg.name = "ObjectiveProgressBackground"
	track_bg.color = Color(0.08, 0.12, 0.18, 0.95)
	track_bg.anchor_left = 0.0
	track_bg.anchor_top = 0.0
	track_bg.anchor_right = 1.0
	track_bg.anchor_bottom = 1.0
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_track.add_child(track_bg)

	_progress_fill = ColorRect.new()
	_progress_fill.name = "ObjectiveProgressFill"
	_progress_fill.color = Color(0.2, 0.82, 1.0)
	_progress_fill.anchor_left = 0.0
	_progress_fill.anchor_top = 0.0
	_progress_fill.anchor_right = 0.0
	_progress_fill.anchor_bottom = 1.0
	_progress_fill.offset_left = 0.0
	_progress_fill.offset_top = 0.0
	_progress_fill.offset_right = 0.0
	_progress_fill.offset_bottom = 0.0
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_track.add_child(_progress_fill)

	# Segment divider ticks: one per required hit (10) for instant readability.
	for i in range(1, 10):
		var tick := ColorRect.new()
		tick.name = "ObjectiveTick%d" % i
		tick.color = Color(0.02, 0.035, 0.06, 0.95)
		tick.anchor_left = float(i) / 10.0
		tick.anchor_top = 0.0
		tick.anchor_right = float(i) / 10.0
		tick.anchor_bottom = 1.0
		tick.offset_left = -1.0
		tick.offset_right = 1.0
		tick.offset_top = 0.0
		tick.offset_bottom = 0.0
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_progress_track.add_child(tick)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _core_position() -> Vector3:
	if _core != null and is_instance_valid(_core):
		return _core.global_position
	var p: Node = get_parent()
	if p != null and p.has_method(&"get_core_position"):
		return p.call(&"get_core_position")
	return Vector3.ZERO


func _find_player() -> Node3D:
	if not is_inside_tree():
		return null
	return _find_player_recursive(get_tree().root)


func _find_player_recursive(node: Node) -> Node3D:
	if node is Player:
		return node
	for child in node.get_children():
		var found: Node3D = _find_player_recursive(child)
		if found != null:
			return found
	return null


func _play_narration(narration_name: StringName) -> void:
	narration_history.append(narration_name)
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var audio: Node = tree.root.get_node_or_null(^"GameAudio")
	if audio != null and audio.has_method(&"play_narration"):
		audio.call(&"play_narration", narration_name)


func _play_sfx(sfx: StringName) -> void:
	sfx_history.append(sfx)
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var audio: Node = tree.root.get_node_or_null(^"GameAudio")
	if audio != null and audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", sfx)
