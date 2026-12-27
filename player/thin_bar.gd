extends RefCounted
## Health: a solid bar in a dark frame with a mark at every quarter, so that how
## much is left can be read without looking for it. What was just lost stays
## there white for a moment, and then runs out.


## `centred` bars close toward their middle.
static func draw(on: CanvasItem, r: Rect2, fill: float, ghost: float, color: Color, hurt: float, centred: bool) -> void:
	on.draw_rect(r.grow(5.0), Color(0.0, 0.0, 0.0, 0.35))
	on.draw_rect(r.grow(2.0), Color(0.02, 0.02, 0.03, 0.88))
	on.draw_rect(r, Color(color.darkened(0.82), 0.9))
	if ghost > fill:
		on.draw_rect(_part(r, ghost, centred), Color(1.0, 0.95, 0.88, 0.95))
	if fill > 0.0:
		var lit: Rect2 = _part(r, fill, centred)
		on.draw_rect(lit, color.lerp(Color.WHITE, hurt * 0.5))
		on.draw_rect(Rect2(lit.position, Vector2(lit.size.x, lit.size.y * 0.35)), Color(1.0, 1.0, 1.0, 0.22))
	for q: float in ([0.125, 0.25, 0.375, 0.625, 0.75, 0.875] if centred else [0.25, 0.5, 0.75]):
		on.draw_rect(Rect2(r.position + Vector2(r.size.x * q - 1.0, 0.0), Vector2(2.0, r.size.y)), Color(0.0, 0.0, 0.0, 0.55))
	on.draw_rect(r.grow(2.0), Color(0.85, 0.88, 0.95, 0.30 + 0.6 * hurt), false, 1.5)


static func _part(r: Rect2, k: float, centred: bool) -> Rect2:
	var w: float = r.size.x * k
	return Rect2(r.position + Vector2((r.size.x - w) * 0.5 if centred else 0.0, 0.0), Vector2(w, r.size.y))


static func lettering() -> Font:
	var spaced := FontVariation.new()
	spaced.base_font = load("res://menu/font/PT_Sans-Web-Bold.ttf")
	spaced.spacing_glyph = 9
	return spaced
