extends Control
## Subtle keycap-style control legend for the main menu. Only the keys of whatever
## was touched last: the keyboard's, or the pad's.
## Static custom drawing only: layout is computed once per resize and reused, so
## there is no per-frame cost. Items wrap automatically to fit the available width
## (16:9 at 1280x720 and 1920x1080 both share the same 1920x1080 logical canvas).

const Comfort = preload("res://effects_shared/comfort.gd")
const UI_FONT: Font = preload("res://menu/button_font.tres")
const KEY_FONT_SIZE: int = 14
const LABEL_FONT_SIZE: int = 15
const CHIP_PAD_X: float = 9.0
const CHIP_PAD_Y: float = 3.0
const CHIP_HEIGHT: float = 25.0
const KEY_LABEL_GAP: float = 7.0
const ITEM_GAP: float = 24.0
const ROW_GAP: float = 7.0
const OUTLINE_SIZE: int = 3

## [keycap, description, accent]
const ITEMS: Array = [
	# Keyboard + mouse/touchpad.
	["WASD", "MOVE", false],
	["SPACE", "JUMP · HOLD = HIGH JUMP", false],
	["E", "HOLD = FIRE, RIGHT ARM", false],
	["F", "HOLD = FIRE, LEFT ARM", false],
	["C / V", "HOLD = BIG SHOT, LEFT / RIGHT ARM", false],
	["X", "RELOAD", false],
	["SHIFT", "HOLD = GLIDE", true],
	["CTRL", "+ DIRECTION = QUICK STEP", true],
	["R OR C + V", "HOLD = POWER SHOT", true],
	["Q / CLICK", "LOCK-ON TOGGLE", true],
	["ARROWS / SCROLLPAD", "LOOK / AIM", false],
	["ESC", "PAUSE", false],
	["ALT+ENTER", "FULLSCREEN", false],
	# Controller (gamepad).
	["STICKS", "MOVE / LOOK / AIM", false],
	["PAD jump", "JUMP · HOLD = HIGH JUMP", false],
	["PAD right", "HOLD = FIRE, RIGHT ARM", false],
	["PAD left", "HOLD = FIRE, LEFT ARM", false],
	["PAD charge", "HOLD = BIG SHOT, LEFT / RIGHT ARM", false],
	["PAD reload", "RELOAD", false],
	["PAD glide", "HOLD = GLIDE", true],
	["PAD step", "+ STICK = QUICK STEP", true],
	["PAD power", "HOLD = POWER SHOT", true],
	["PAD lock", "LOCK-ON TOGGLE", true],
	["PAD yes / back", "CONFIRM / BACK", false],
]

const KEY_COLOR := Color(0.80, 0.80, 0.78, 0.85)
const LABEL_COLOR := Color(0.62, 0.62, 0.62, 0.75)
const OUTLINE_COLOR := Color(0, 0, 0, 0.6)
const ACCENT_KEY_COLOR := Color(0.96, 0.62, 0.44, 1.0)
const ACCENT_LABEL_COLOR := Color(0.86, 0.66, 0.55, 0.85)

const PAD_FROM: int = 13 ## where the pad's begin in ITEMS

var _pad: bool = false
var _make: int = -1
var _rows: Array = []
var _block_height: float = 0.0
var _layout_width: float = -1.0
var _chip_normal: StyleBoxFlat
var _chip_accent: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_styles()
	_rebuild_layout()
	resized.connect(_rebuild_layout)
	set_process(false)
	_pad = not Input.get_connected_joypads().is_empty()
	_make = Comfort.make
	_rebuild_layout()


func _input(event: InputEvent) -> void:
	var pad: bool = _pad
	if event is InputEventJoypadButton or event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4:
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if pad != _pad or Comfort.make != _make:
		_pad = pad
		_make = Comfort.make
		_rebuild_layout()


func _build_styles() -> void:
	_chip_normal = StyleBoxFlat.new()
	_chip_normal.bg_color = Color(0.05, 0.05, 0.055, 0.72)
	_chip_normal.border_color = Color(1, 1, 1, 0.16)
	_chip_normal.set_border_width_all(1)
	_chip_normal.set_corner_radius_all(4)
	_chip_normal.anti_aliasing = true

	_chip_accent = StyleBoxFlat.new()
	_chip_accent.bg_color = Color(0.12, 0.065, 0.04, 0.78)
	_chip_accent.border_color = Color(0.93, 0.52, 0.34, 0.55)
	_chip_accent.set_border_width_all(1)
	_chip_accent.set_corner_radius_all(4)
	_chip_accent.anti_aliasing = true


func _rebuild_layout() -> void:
	_rows.clear()
	_block_height = 0.0
	var available: float = maxf(size.x, 200.0)
	_layout_width = available
	var key_ascent: float = UI_FONT.get_ascent(KEY_FONT_SIZE)
	var key_descent: float = UI_FONT.get_descent(KEY_FONT_SIZE)
	var label_ascent: float = UI_FONT.get_ascent(LABEL_FONT_SIZE)
	var label_descent: float = UI_FONT.get_descent(LABEL_FONT_SIZE)
	var current_row: Array = []
	var cursor_x: float = 0.0

	for item in ITEMS.slice(PAD_FROM) if _pad else ITEMS.slice(0, PAD_FROM):
		var key_text: String = item[0]
		if key_text.begins_with("PAD "):
			key_text = " / ".join(Array(key_text.trim_prefix("PAD ").split(" / ")).map(Comfort.named))
		var label_text: String = item[1]
		var accent: bool = item[2]
		var key_width: float = UI_FONT.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE).x
		var label_width: float = UI_FONT.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE).x
		var chip_width: float = ceilf(key_width + CHIP_PAD_X * 2.0)
		var item_width: float = chip_width + KEY_LABEL_GAP + label_width
		if not current_row.is_empty() and cursor_x + item_width > available:
			_rows.append(current_row)
			current_row = []
			cursor_x = 0.0
		current_row.append({
			"key": key_text, "label": label_text, "accent": accent,
			"x": cursor_x, "chip_w": chip_width,
			"key_dx": (chip_width - key_width) * 0.5,
			"key_base": (CHIP_HEIGHT - (key_ascent + key_descent)) * 0.5 + key_ascent,
			"label_x": cursor_x + chip_width + KEY_LABEL_GAP,
			"label_base": (CHIP_HEIGHT - (label_ascent + label_descent)) * 0.5 + label_ascent,
		})
		cursor_x += item_width + ITEM_GAP
	if not current_row.is_empty():
		_rows.append(current_row)
	if not _rows.is_empty():
		_block_height = float(_rows.size()) * CHIP_HEIGHT + float(_rows.size() - 1) * ROW_GAP
	queue_redraw()


func _draw() -> void:
	if not _rows.is_empty() and not is_equal_approx(_layout_width, size.x):
		_rebuild_layout()
	var rows_count: int = _rows.size()
	if rows_count == 0:
		return
	# Blocks are bottom-aligned inside the control rect.
	var top_y: float = size.y - _block_height
	for row_index in rows_count:
		var row: Array = _rows[row_index]
		var chip_y: float = top_y + float(row_index) * (CHIP_HEIGHT + ROW_GAP)
		for item in row:
			var accent: bool = item.accent
			var x: float = item.x
			draw_style_box(_chip_accent if accent else _chip_normal, Rect2(x, chip_y, item.chip_w, CHIP_HEIGHT))
			draw_string(
				UI_FONT, Vector2(x + item.key_dx, chip_y + item.key_base), item.key,
				HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE,
				ACCENT_KEY_COLOR if accent else KEY_COLOR
			)
			draw_string_outline(
				UI_FONT, Vector2(item.label_x, chip_y + item.label_base), item.label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE, OUTLINE_SIZE, OUTLINE_COLOR
			)
			draw_string(
				UI_FONT, Vector2(item.label_x, chip_y + item.label_base), item.label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE,
				ACCENT_LABEL_COLOR if accent else LABEL_COLOR
			)
