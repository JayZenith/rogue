extends RefCounted
## A bare line of light for health: no frame, no panel. What was just lost
## hangs there pale for a moment before it goes.


## `centred` lines close toward their middle, like an eye.
static func draw(on: CanvasItem, r: Rect2, fill: float, ghost: float, color: Color, hurt: float, centred: bool) -> void:
	# A soft bed of shadow keeps it legible over anything.
	for i in 4:
		_line(on, r.grow_individual(10.0, 1.0 + 2.0 * float(i), 10.0, 1.0 + 2.0 * float(i)), Color(0.0, 0.0, 0.0, 0.2), centred)
	_line(on, r, Color(color.darkened(0.6), 0.5), centred)
	if ghost > fill:
		_line(on, _part(r, ghost, centred), Color(0.95, 0.88, 0.8, 0.6), centred)
	if fill > 0.0:
		var lit: Rect2 = _part(r, fill, centred)
		_line(on, lit.grow_individual(0.0, 2.0, 0.0, 2.0), Color(color, 0.22 + 0.3 * hurt), centred)
		_line(on, lit, color.lerp(Color.WHITE, hurt * 0.6), centred)


static func _part(r: Rect2, k: float, centred: bool) -> Rect2:
	var w: float = r.size.x * k
	return Rect2(r.position + Vector2((r.size.x - w) * 0.5 if centred else 0.0, 0.0), Vector2(w, r.size.y))


## Solid, fading out at the ends (only the far end when not centred).
static func _line(on: CanvasItem, r: Rect2, c: Color, centred: bool) -> void:
	var none := Color(c, 0.0)
	var f: float = minf(r.size.x * 0.5, 60.0 if centred else 14.0)
	var x: Array[float] = [r.position.x, r.position.x + f, r.end.x - f, r.end.x]
	var tone: Array[Color] = [none if centred else c, c, c, none]
	for i in 3:
		if x[i + 1] - x[i] < 0.5:
			continue
		on.draw_polygon(PackedVector2Array([Vector2(x[i], r.position.y), Vector2(x[i + 1], r.position.y), Vector2(x[i + 1], r.end.y), Vector2(x[i], r.end.y)]), PackedColorArray([tone[i], tone[i + 1], tone[i + 1], tone[i]]))


static func lettering() -> Font:
	var spaced := FontVariation.new()
	spaced.base_font = load("res://menu/font/PT_Sans-Web-Bold.ttf")
	spaced.spacing_glyph = 9
	return spaced
