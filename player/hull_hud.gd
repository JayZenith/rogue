extends Control
## Sleek player HUD hull panel (bottom-left). One health bar only.
## Custom-drawn chamfered sci-fi frame, 28 slanted energy cells, health
## gradient, shimmer sweep, damage flash and low-health pulse. Reads the
## owning Player's health each frame; local authority only.

const PANEL_W := 430.0
const PANEL_H := 118.0
const SEGMENTS := 28
const SEG_GAP := 2.0
const SEG_SKEW := 5.0

var _player: Node = null
var _hidden_for_peer: bool = false
var _font: Font = null
var _small_font_size: int = 15
var _big_font_size: int = 22
var _ratio: float = 1.0
var _shown_ratio: float = 1.0
var _last_health: float = 100.0
var _hit_flash: float = 0.0
var _t: float = 0.0
var _text_cache: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_right = 0.0
	anchor_bottom = 1.0
	offset_left = 26.0
	offset_top = -144.0
	offset_right = 26.0 + PANEL_W
	offset_bottom = -26.0
	var res: Resource = load("res://menu/font/PT_Sans-Web-Bold.ttf")
	if res is Font:
		_font = res as Font
	else:
		_font = ThemeDB.fallback_font
	var hp := get_parent()
	if hp != null and hp.get_parent() != null:
		_player = hp.get_parent()
	if _player != null:
		var inp: Node = _player.get_node_or_null(^"InputSynchronizer")
		if inp != null and inp.get_multiplayer_authority() != multiplayer.get_unique_id():
			_hidden_for_peer = true
			visible = false
			set_process(false)


func _process(delta: float) -> void:
	if _hidden_for_peer:
		return
	if _player == null or not is_instance_valid(_player):
		return
	var hp_val: Variant = _player.get("health")
	var max_val: Variant = _player.get("max_health")
	if hp_val is int or hp_val is float:
		var hp: float = float(hp_val)
		var mx: float = float(max_val) if (max_val is int or max_val is float) else 100.0
		_ratio = clampf(hp / maxf(mx, 1.0), 0.0, 1.0)
		if hp < _last_health - 0.01:
			_hit_flash = 1.0
		_last_health = hp
		var hp_i: int = int(ceil(maxf(hp, 0.0)))
		var mx_i: int = int(round(mx))
		_text_cache = "%d / %d" % [hp_i, mx_i]
	_shown_ratio = lerpf(_shown_ratio, _ratio, 1.0 - exp(-12.0 * delta))
	if absf(_shown_ratio - _ratio) < 0.001:
		_shown_ratio = _ratio
	_hit_flash = maxf(0.0, _hit_flash - delta * 4.8)
	_t += delta
	queue_redraw()


func _health_color(r: float) -> Color:
	if r > 0.55:
		return Color(0.22, 0.92, 0.95).lerp(Color(0.24, 0.98, 0.66), (r - 0.55) / 0.45)
	elif r > 0.28:
		return Color(1.0, 0.72, 0.2).lerp(Color(0.24, 0.96, 0.86), (r - 0.28) / 0.27)
	return Color(1.0, 0.16, 0.12).lerp(Color(1.0, 0.72, 0.2), r / 0.28)


func _chamfer(rect: Rect2, cut: float = 14.0) -> PackedVector2Array:
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	return PackedVector2Array([
		Vector2(x, y),
		Vector2(x + w - cut, y),
		Vector2(x + w, y + cut),
		Vector2(x + w, y + h),
		Vector2(x + cut, y + h),
		Vector2(x, y + h - cut),
	])


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out


func _draw_text_shadow(font: Font, pos: Vector2, text: String, align: int, width: float, fs: int, col: Color) -> void:
	draw_string(font, pos + Vector2(1.5, 1.8), text, align, width, fs, Color(0.0, 0.01, 0.02, 0.85))
	draw_string(font, pos, text, align, width, fs, col)


func _draw() -> void:
	if _hidden_for_peer or _font == null:
		return
	var w: float = PANEL_W
	var h: float = PANEL_H
	var low: bool = _ratio <= 0.32
	var pulse: float = 0.5 + 0.5 * sin(_t * 8.5)
	var flash: float = clampf(_hit_flash, 0.0, 1.0)
	var frame_col: Color = (Color(0.2, 0.85, 1.0, 0.9)).lerp(Color(1.0, 0.22, 0.14, 0.95), clampf(1.0 - _ratio, 0.0, 1.0) * 0.75)
	if low:
		frame_col = frame_col.lerp(Color(1.0, 0.2, 0.15, 1.0), 0.55 + 0.35 * pulse)
	frame_col = frame_col.lerp(Color(1.0, 1.0, 1.0, 1.0), flash * 0.6)

	# Chamfered dark glass backing with subtle layered depth.
	var panel := _chamfer(Rect2(0, 0, w, h), 16.0)
	draw_colored_polygon(panel, Color(0.018, 0.032, 0.055, 0.88))
	var inner := _chamfer(Rect2(2.5, 2.5, w - 5.0, h - 5.0), 14.0)
	draw_polyline(_closed(inner), Color(0.25, 0.55, 0.72, 0.25), 1.0, true)
	# Outer frame stroke.
	draw_polyline(_closed(panel), frame_col, 2.2, true)
	# Top floating accent rail.
	draw_line(Vector2(18, 1.2), Vector2(w * 0.42, 1.2), frame_col.lightened(0.25), 2.4, true)
	draw_line(Vector2(w * 0.42, 1.2), Vector2(w * 0.47, 3.8), Color(frame_col.r, frame_col.g, frame_col.b, 0.6), 1.4, true)
	# Corner cut accents.
	draw_line(Vector2(w - 28, 0.8), Vector2(w - 14, 0.8), frame_col, 2.0, true)
	draw_line(Vector2(w - 14, 0.8), Vector2(w - 1.4, 13.4), frame_col, 2.0, true)
	draw_line(Vector2(0.8, h - 14), Vector2(0.8, h - 2.0), frame_col * Color(1, 1, 1, 0.85), 2.0, true)

	# Left-side emblem: layered hexagon/diamond energy pip.
	var ec := Vector2(27.0, 25.0)
	draw_colored_polygon(PackedVector2Array([
		ec + Vector2(0, -8), ec + Vector2(8, 0), ec + Vector2(0, 8), ec + Vector2(-8, 0)
	]), Color(frame_col.r, frame_col.g, frame_col.b, 0.22))
	draw_polyline(_closed(PackedVector2Array([
		ec + Vector2(0, -8), ec + Vector2(8, 0), ec + Vector2(0, 8), ec + Vector2(-8, 0)
	])), frame_col, 1.8, true)
	draw_circle(ec, 2.4, frame_col.lightened(0.3))

	# Header text + numeric readout.
	_draw_text_shadow(_font, Vector2(43.0, 27.0), "UNIT-07 // HULL", HORIZONTAL_ALIGNMENT_LEFT, -1.0, _small_font_size, Color(0.55, 0.84, 0.98, 0.95))
	var num_col: Color = Color(0.9, 0.98, 1.0, 1.0).lerp(_health_color(_ratio), 0.55)
	num_col = num_col.lerp(Color(1, 1, 1, 1), flash * 0.5)
	_draw_text_shadow(_font, Vector2(w - 158.0, 33.0), _text_cache, HORIZONTAL_ALIGNMENT_RIGHT, 140.0, _big_font_size, num_col)

	# Bar geometry.
	var bx: float = 20.0
	var by: float = 50.0
	var bw: float = w - 40.0
	var bh: float = 32.0
	var track := _chamfer(Rect2(bx - 3.0, by - 3.0, bw + 6.0, bh + 6.0), 8.0)
	draw_colored_polygon(track, Color(0.02, 0.035, 0.06, 0.96))
	draw_polyline(_closed(track), Color(frame_col.r, frame_col.g, frame_col.b, 0.5), 1.3, true)

	var seg_w: float = (bw - SEG_GAP * float(SEGMENTS - 1) - SEG_SKEW) / float(SEGMENTS)
	var base_col: Color = _health_color(_ratio)
	var filled_cells: float = _shown_ratio * float(SEGMENTS)
	for i in SEGMENTS:
		var sx: float = bx + float(i) * (seg_w + SEG_GAP)
		var pts := PackedVector2Array([
			Vector2(sx + SEG_SKEW, by),
			Vector2(sx + SEG_SKEW + seg_w, by),
			Vector2(sx + seg_w, by + bh),
			Vector2(sx, by + bh),
		])
		# Unlit cell.
		draw_colored_polygon(pts, Color(0.055, 0.085, 0.125, 0.92))
		var lit: float = clampf(filled_cells - float(i), 0.0, 1.0)
		if lit > 0.001:
			var cell_col: Color = base_col.lerp(Color(1.0, 0.85, 0.55), float(i) / float(SEGMENTS) * 0.22)
			cell_col.a = 0.96
			if lit < 1.0:
				cell_col.a = 0.35 + 0.65 * lit
			if low:
				cell_col = cell_col.lerp(Color(1.0, 0.25, 0.18, 1.0), 0.25 * pulse)
			if flash > 0.005:
				cell_col = cell_col.lerp(Color(1.0, 1.0, 1.0, 1.0), flash * 0.7)
			if lit < 1.0:
				var lw: float = seg_w * lit
				pts = PackedVector2Array([
					Vector2(sx + SEG_SKEW, by),
					Vector2(sx + SEG_SKEW + lw, by),
					Vector2(sx + lw, by + bh),
					Vector2(sx, by + bh),
				])
			draw_colored_polygon(pts, cell_col)
			# Top glass highlight.
			draw_line(Vector2(sx + SEG_SKEW + 1.0, by + 2.4), Vector2(sx + SEG_SKEW + maxf(seg_w * lit, 1.0) - 1.0, by + 2.4), Color(1.0, 1.0, 1.0, 0.24 + 0.22 * flash), 2.0)
	# Energy shimmer sweep clipped to the filled region.
	if _shown_ratio > 0.02:
		var sweep_w: float = 70.0
		var sweep_x: float = bx + fposmod(_t * 135.0, bw + sweep_w) - sweep_w
		var fill_right: float = bx + _shown_ratio * bw
		var x0: float = maxf(sweep_x, bx)
		var x1: float = minf(sweep_x + sweep_w, fill_right)
		if x1 > x0:
			var sweep_alpha: float = 0.16 * (1.0 - flash * 0.5)
			draw_colored_polygon(PackedVector2Array([
				Vector2(x0 + SEG_SKEW, by),
				Vector2(x1 + SEG_SKEW, by),
				Vector2(x1, by + bh),
				Vector2(x0, by + bh),
			]), Color(0.9, 0.98, 1.0, sweep_alpha))
	# Leading edge indicator.
	if _shown_ratio > 0.005 and _shown_ratio < 0.995:
		var lead_x: float = bx + _shown_ratio * bw
		draw_line(Vector2(lead_x + SEG_SKEW * 0.5, by - 2.0), Vector2(lead_x - SEG_SKEW * 0.5, by + bh + 2.0), Color(1.0, 1.0, 1.0, 0.78), 2.2, true)
	# Bottom micro-ticks for a technical feel.
	for i in 9:
		var tx: float = bx + bw * float(i) / 8.0
		draw_line(Vector2(tx, h - 12.0), Vector2(tx, h - 8.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.35), 1.2)
