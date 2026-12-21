extends Control
## Lightweight immediate-mode backdrop for the main menu.
## Draws a subtle datacenter scanline/grid overlay, drifting data motes, a slow
## scan sweep and corner HUD accents. All layout, gradient polygons, scanline
## tiling texture and per-mote tables are cached on resize/ready so the per-frame
## path only issues draw calls and does no array allocations.

const CYAN := Color(0.38, 0.86, 1.0)
const AMBER := Color(1.0, 0.64, 0.22)
const DEEP := Color(0.01, 0.025, 0.05)
const STATUS_FONT: Font = preload("res://menu/button_font.tres")
const STATUS_TEXT: String = "SYS.MON // DATACENTER-07 // UPLINK STABLE"

const MOTE_COUNT: int = 32
const SCANLINE_PERIOD: int = 6
const GRID_SPACING: int = 96
const MAX_DELTA: float = 0.05

var _time: float = 0.0
var _has_layout: bool = false

# Cached view metrics.
var _view: Vector2 = Vector2.ZERO
var _grid_cols: int = 0
var _grid_rows: int = 0

# Cached gradient geometry.
var _left_pts := PackedVector2Array()
var _left_cols := PackedColorArray()
var _bottom_pts := PackedVector2Array()
var _bottom_cols := PackedColorArray()

# Cached scanline tile (repeats every SCANLINE_PERIOD pixels vertically).
var _scanline_tex: ImageTexture = null
var _scanline_rect := Rect2()

# Soft cyan halo behind the ROGUE title (fixed logical rect, anchored top-left).
var _title_glow_tex: GradientTexture2D = null
var _title_glow_rect := Rect2(-60.0, -110.0, 1120.0, 480.0)

# Per-mote tables (deterministic, built once).
var _mote_x := PackedFloat32Array()
var _mote_y := PackedFloat32Array()
var _mote_speed := PackedFloat32Array()
var _mote_size := PackedFloat32Array()
var _mote_phase := PackedFloat32Array()
var _mote_is_cross := PackedByteArray()
var _mote_is_amber := PackedByteArray()

# Cached static colors (avoids constructing them each frame).
var _tint_color: Color = Color(DEEP, 0.16)
var _grid_row_color := Color(CYAN, 0.018)
var _grid_col_color := Color(CYAN)
var _rail_color := Color(CYAN, 0.10)
var _rail_tick_color := Color(CYAN, 0.28)
var _rail_marker_color := Color(CYAN, 0.5)
var _rail_marker_amber := Color(AMBER, 0.35)
var _bracket_color := Color(CYAN, 0.30)
var _status_color := Color(CYAN, 0.55)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_build_motes()
	_build_scanline_texture()
	_build_title_glow()
	resized.connect(_on_resized)
	_rebuild_layout()
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _build_motes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x524F4755  # "ROGU"
	for i in MOTE_COUNT:
		_mote_x.append(rng.randf_range(0.02, 0.98))
		_mote_y.append(rng.randf())
		_mote_speed.append(rng.randf_range(0.008, 0.035))
		_mote_size.append(rng.randf_range(1.0, 2.5))
		_mote_phase.append(rng.randf() * TAU)
		_mote_is_cross.append(1 if rng.randi_range(0, 3) == 0 else 0)
		_mote_is_amber.append(1 if rng.randi_range(0, 9) == 0 else 0)


func _build_scanline_texture() -> void:
	# One-pixel wide, SCANLINE_PERIOD tall tile: faint bright edge + soft dark line.
	var img := Image.create(1, SCANLINE_PERIOD, false, Image.FORMAT_RGBA8)
	for y in SCANLINE_PERIOD:
		var c := Color(0.0, 0.0, 0.0, 0.0)
		if y == 0:
			c = Color(0.45, 0.78, 1.0, 0.035)
		elif y == 1:
			c = Color(0.0, 0.0, 0.0, 0.075)
		elif y == 2:
			c = Color(0.0, 0.0, 0.0, 0.055)
		elif y == 3:
			c = Color(0.0, 0.0, 0.0, 0.025)
		img.set_pixel(0, y, c)
	_scanline_tex = ImageTexture.create_from_image(img)


func _build_title_glow() -> void:
	# Tiny radial gradient texture drawn once per frame as a soft cyan bloom
	# behind the title; no blur shader or extra viewport required.
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	grad.colors = PackedColorArray([
		Color(0.34, 0.8, 1.0, 0.17),
		Color(0.26, 0.64, 1.0, 0.075),
		Color(0.2, 0.5, 1.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	_title_glow_tex = tex


func _on_resized() -> void:
	_rebuild_layout()
	queue_redraw()


func _rebuild_layout() -> void:
	var view: Vector2 = size
	if view.x < 8.0 or view.y < 8.0:
		_has_layout = false
		return
	_view = view
	_grid_cols = int(view.x / float(GRID_SPACING)) + 1
	_grid_rows = int(view.y / float(GRID_SPACING)) + 1
	_scanline_rect = Rect2(Vector2.ZERO, view)

	# Left readability gradient behind the title and buttons.
	_left_pts = PackedVector2Array([
		Vector2.ZERO, Vector2(view.x * 0.66, 0.0), Vector2(view.x * 0.58, view.y), Vector2(0.0, view.y)
	])
	_left_cols = PackedColorArray([Color(DEEP, 0.68), Color(DEEP, 0.0), Color(DEEP, 0.0), Color(DEEP, 0.6)])

	# Bottom fade so footer/hint controls stay legible.
	_bottom_pts = PackedVector2Array([
		Vector2(0.0, view.y * 0.76), Vector2(view.x, view.y * 0.8), Vector2(view.x, view.y), Vector2(0.0, view.y)
	])
	_bottom_cols = PackedColorArray([Color(DEEP, 0.0), Color(DEEP, 0.0), Color(DEEP, 0.5), Color(DEEP, 0.46)])
	_has_layout = true


func _process(delta: float) -> void:
	# Clamp big delta spikes (window drag/alt-tab) so animation stays fluid and
	# never visually jumps when the menu regains focus.
	_time = fmod(_time + minf(delta, MAX_DELTA), 3600.0)
	queue_redraw()


func _draw() -> void:
	if not _has_layout or _view != size:
		_rebuild_layout()
	if not _has_layout:
		return
	_draw_static_tint()
	_draw_grid()
	_draw_scanlines()
	_draw_motes()
	_draw_sweep()
	_draw_rail()
	_draw_hud()


func _draw_static_tint() -> void:
	draw_rect(_scanline_rect, _tint_color, true)
	draw_polygon(_left_pts, _left_cols)
	draw_polygon(_bottom_pts, _bottom_cols)
	if _title_glow_tex != null:
		draw_texture_rect(_title_glow_tex, _title_glow_rect, false)


func _draw_grid() -> void:
	var h: float = _view.y
	var w: float = _view.x
	for i in _grid_cols:
		var x: float = float(i * GRID_SPACING)
		var wave: float = 0.5 + 0.5 * sin(_time * 0.35 + float(i) * 0.45)
		_grid_col_color.a = lerpf(0.012, 0.055, wave)
		draw_line(Vector2(x, 0.0), Vector2(x, h), _grid_col_color, 1.0)
	for j in _grid_rows:
		var y: float = float(j * GRID_SPACING)
		draw_line(Vector2(0.0, y), Vector2(w, y), _grid_row_color, 1.0)


func _draw_scanlines() -> void:
	if _scanline_tex != null:
		# One tiled draw command instead of ~180 draw_line calls per frame.
		draw_texture_rect(_scanline_tex, _scanline_rect, true)


func _draw_motes() -> void:
	var view: Vector2 = _view
	var t: float = _time
	for i in MOTE_COUNT:
		var phase: float = _mote_phase[i]
		var travel: float = fposmod(_mote_y[i] - t * _mote_speed[i], 1.16) - 0.08
		var px: float = (_mote_x[i] + sin(t * 0.22 + phase) * 0.01) * view.x
		var py: float = travel * view.y
		if py < 246.0 and px < view.x * 0.4:
			continue  # Keep the title area clean.
		var pulse: float = 0.35 + 0.35 * sin(t * 1.4 + phase)
		var amber: bool = _mote_is_amber[i] != 0
		var tint: Color = AMBER if amber else CYAN
		tint.a = clampf(pulse * (0.55 if amber else 0.42), 0.0, 0.5)
		var s: float = _mote_size[i]
		if _mote_is_cross[i] != 0:
			var arm: float = s * 2.0
			draw_line(Vector2(px - arm, py), Vector2(px + arm, py), tint, 1.0)
			draw_line(Vector2(px, py - arm), Vector2(px, py + arm), tint, 1.0)
		else:
			var d: float = s * 2.0
			draw_rect(Rect2(px - s, py - s, d, d), tint, true)


func _draw_sweep() -> void:
	var view: Vector2 = _view
	var sweep_y: float = fposmod(_time * 0.052, 1.12) * view.y - 0.06 * view.y
	# Trailing glow above the sweep line (stacked translucent bands).
	for i in 4:
		var t: float = float(i) * 0.25
		var band_h: float = 74.0 * (1.0 - t)
		draw_rect(Rect2(0.0, sweep_y - band_h, view.x, band_h), Color(CYAN, 0.011 * (1.0 - t * 0.6)), true)
	draw_line(Vector2(0.0, sweep_y), Vector2(view.x, sweep_y), Color(CYAN, 0.11), 1.0)
	# Bright leading segment that drifts horizontally.
	var dash_x: float = fposmod(_time * 130.0, view.x + 520.0) - 520.0
	draw_line(Vector2(maxf(0.0, dash_x), sweep_y), Vector2(minf(view.x, dash_x + 520.0), sweep_y), Color(CYAN, 0.16), 2.0)


func _draw_rail() -> void:
	var view: Vector2 = _view
	var rail_x: float = view.x - 46.0
	draw_line(Vector2(rail_x, 40.0), Vector2(rail_x, view.y - 40.0), _rail_color, 1.0)
	var marker_y: float = lerpf(70.0, view.y - 70.0, 0.5 + 0.5 * sin(_time * 0.4))
	draw_rect(Rect2(rail_x - 9.0, marker_y - 2.0, 18.0, 4.0), _rail_marker_color, true)
	draw_rect(Rect2(rail_x - 5.0, marker_y - 14.0, 10.0, 4.0), _rail_marker_amber, true)
	var step: float = (view.y - 120.0) / 15.0
	var ty: float = 60.0
	for i in 16:
		var active: float = 1.0 if absf(ty - marker_y) < 26.0 else 0.35
		_rail_tick_color.a = 0.28 * active
		draw_line(Vector2(rail_x - 6.0 * active, ty), Vector2(rail_x, ty), _rail_tick_color, 1.0)
		ty += step


func _draw_hud() -> void:
	var view: Vector2 = _view
	# Corner brackets.
	var margin: float = 26.0
	var arm: float = 42.0
	draw_line(Vector2(margin, margin), Vector2(margin + arm, margin), _bracket_color, 2.0)
	draw_line(Vector2(margin, margin), Vector2(margin, margin + arm), _bracket_color, 2.0)
	draw_line(Vector2(view.x - margin, margin), Vector2(view.x - margin - arm, margin), _bracket_color, 2.0)
	draw_line(Vector2(view.x - margin, margin), Vector2(view.x - margin, margin + arm), _bracket_color, 2.0)
	draw_line(Vector2(margin, view.y - margin), Vector2(margin + arm, view.y - margin), _bracket_color, 2.0)
	draw_line(Vector2(margin, view.y - margin), Vector2(margin, view.y - margin - arm), _bracket_color, 2.0)
	draw_line(Vector2(view.x - margin, view.y - margin), Vector2(view.x - margin - arm, view.y - margin), _bracket_color, 2.0)
	draw_line(Vector2(view.x - margin, view.y - margin), Vector2(view.x - margin, view.y - margin - arm), _bracket_color, 2.0)

	# Top-right telemetry readout.
	var pulse: float = 0.5 + 0.5 * sin(_time * 3.0)
	var dot_color: Color = AMBER if pulse > 0.72 else CYAN
	dot_color.a = 0.75
	draw_circle(Vector2(view.x - 436.0, 52.0), 4.5, dot_color)
	draw_string(
		STATUS_FONT, Vector2(view.x - 422.0, 58.0), STATUS_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, _status_color
	)

	# Occasional faint glitch slices on the far right.
	if fmod(_time, 7.3) < 0.09:
		var slice_seed: float = floor(_time * 90.0)
		for k in 3:
			var gy: float = fposmod(sin(slice_seed * (float(k) + 1.7) * 12.9898) * 43758.5453, 1.0)
			gy = lerpf(300.0, view.y - 220.0, gy)
			var gx: float = view.x * (0.55 + 0.18 * float(k))
			draw_rect(Rect2(gx, gy, view.x * 0.24, 3.0), Color(CYAN, 0.055), true)
