extends RefCounted
## One film stock for each place. Applied inside the tonemapper as a small 3D
## table, so it costs the integrated GPU next to nothing.
## [tint in the shadows, tint in the light, contrast, saturation, black point]

const STOCK: Dictionary = {
	&"lab": [Vector3(-0.010, 0.000, 0.022), Vector3(0.030, 0.008, -0.030), 0.25, 1.04, 0.0],
	&"hall": [Vector3(-0.012, 0.006, 0.020), Vector3(0.018, 0.006, -0.012), 0.12, 1.06, 0.0],
	&"station": [Vector3(-0.030, 0.004, 0.030), Vector3(0.060, 0.018, -0.045), 0.62, 1.16, 0.018],
	&"city": [Vector3(-0.022, 0.004, 0.030), Vector3(0.040, 0.012, -0.030), 0.40, 1.10, 0.008],
	&"under": [Vector3(-0.026, 0.008, 0.022), Vector3(0.050, 0.014, -0.040), 0.42, 1.10, 0.006],
	&"origin": [Vector3(-0.006, 0.000, 0.012), Vector3(0.010, 0.002, -0.004), 0.22, 1.08, 0.0],
}
const N: int = 17

static var _made: Dictionary = {}


static func dress(e: Environment, stock: StringName) -> void:
	if e == null or DisplayServer.get_name() == "headless":
		return
	if not _made.has(stock):
		_made[stock] = _table(STOCK[stock])
	e.adjustment_enabled = true
	if e.tonemap_mode == Environment.TONE_MAPPER_AGX: # left alone it lays a gray veil over everything dark
		e.tonemap_agx_contrast = 1.45
	e.adjustment_color_correction = _made[stock]


static func _table(s: Array) -> ImageTexture3D:
	var slices: Array[Image] = []
	for b in N:
		var im := Image.create(N, N, false, Image.FORMAT_RGB8)
		for g in N:
			for r in N:
				var c := Vector3(r, g, b) / float(N - 1)
				var y: float = c.dot(Vector3(0.2126, 0.7152, 0.0722))
				c = Vector3(y, y, y).lerp(c, s[3])
				# Tints fade out at both ends, so black is black and white is white.
				c += (s[0] as Vector3) * 4.0 * y * pow(1.0 - y, 3.0) * 2.4
				c += (s[1] as Vector3) * 4.0 * y * y * (1.0 - y) * 1.7
				for i in 3:
					var v: float = clampf((c[i] - s[4]) / (1.0 - s[4]), 0.0, 1.0)
					c[i] = lerpf(v, v * v * (3.0 - 2.0 * v), s[2])
				im.set_pixel(r, g, Color(c.x, c.y, c.z))
		slices.append(im)
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, N, N, N, false, slices)
	return t
