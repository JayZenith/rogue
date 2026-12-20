extends RefCounted
## Shared soft radial particle texture for player/bullet effects.
## Converts default solid quad particles into soft edge-faded puffs/sparks.

static var _texture: GradientTexture2D


static func get_texture() -> GradientTexture2D:
	if _texture == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 1.0, 1.0, 0.55),
			Color(1.0, 1.0, 1.0, 0.0),
		])
		_texture = GradientTexture2D.new()
		_texture.gradient = grad
		_texture.fill = GradientTexture2D.FILL_RADIAL
		_texture.fill_from = Vector2(0.5, 0.5)
		_texture.fill_to = Vector2(1.0, 0.5)
		_texture.width = 64
		_texture.height = 64
	return _texture
