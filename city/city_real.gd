extends RefCounted
## Photoreal kit for the downtown sector: scanned materials, photographed sky,
## leaf-card foliage and lofted car bodies. Assets: Poly Haven + ambientCG (CC0,
## see city/real/CREDITS.md).

const DIR: String = "res://city/real/"

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _macro: Texture2D = null
static var _shaders: Dictionary = {}


## The same words are the same shader. Every separate one is compiled again and
## costs the driver about 5 MB for each pass it is drawn in.
static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]


static func tex(n: String) -> Texture2D:
	return load(DIR + "tex/" + n) as Texture2D


static func macro_noise() -> Texture2D:
	if _macro == null:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.012
		fn.fractal_octaves = 5
		fn.seed = 7
		_macro = ImageTexture.create_from_image(_mip(fn.get_seamless_image(256, 256)))
	return _macro


static func _mip(img: Image) -> Image:
	img.generate_mipmaps()
	return img


## World-planar scanned ground. `paint` alpha > 0 lays worn road paint on top.
static func ground(set_name: String, metres: float, tint: Color = Color.WHITE, bright: float = 1.0, wet: float = 0.0, paint: Color = Color(0, 0, 0, 0)) -> ShaderMaterial:
	var key: String = "g|%s|%.2f|%s|%.2f|%.2f|%s" % [set_name, metres, tint.to_html(), bright, wet, paint.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "ground.gdshader")
	m.set_shader_parameter(&"tex_diff", tex(set_name + "_diff.jpg"))
	m.set_shader_parameter(&"tex_nor", tex(set_name + "_nor.jpg"))
	m.set_shader_parameter(&"tex_rough", tex(set_name + "_rough.jpg"))
	m.set_shader_parameter(&"macro", macro_noise())
	m.set_shader_parameter(&"metres", metres)
	m.set_shader_parameter(&"tint", tint)
	m.set_shader_parameter(&"bright", bright)
	m.set_shader_parameter(&"wet", wet)
	m.set_shader_parameter(&"paint", paint)
	_mats[key] = m
	return m


## Triplanar scanned solid (concrete, bark) for boxes / cylinders.
static func solid(set_name: String, tint: Color, metres: float, world: bool = true) -> StandardMaterial3D:
	var key: String = "s|%s|%s|%.2f|%s" % [set_name, tint.to_html(), metres, world]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = tex(set_name + "_diff.jpg")
	m.normal_enabled = true
	m.normal_texture = tex(set_name + "_nor.jpg")
	m.roughness_texture = tex(set_name + "_rough.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE / metres
	_mats[key] = m
	return m


static func leaves(tint: Color) -> ShaderMaterial:
	var key: String = "l|" + tint.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "leaves.gdshader")
	m.set_shader_parameter(&"tex", tex("leaf_cluster.png"))
	m.set_shader_parameter(&"tint", tint)
	_mats[key] = m
	return m


## Appends one leaf card (two triangles) with an outward "puffy" normal.
static func _card(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, out: Vector3, size: float, ao: float, sway: float) -> void:
	var facing: Vector3 = (out + Vector3(rng.randfn(0.0, 0.5), rng.randfn(0.0, 0.5), rng.randfn(0.0, 0.5))).normalized()
	var u: Vector3 = facing.cross(Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized()).normalized()
	var v: Vector3 = facing.cross(u)
	var h: float = size * 0.5
	var col := Color(ao, rng.randf(), sway)
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		var k: Vector2 = corners[i]
		var off: Vector3 = (u * k.x + v * k.y) * h
		st.set_color(col)
		st.set_uv(k * 0.5 + Vector2(0.5, 0.5))
		st.set_normal((out * 1.4 + off.normalized() * 0.5).normalized())
		st.add_vertex(c + off)


## Street-tree crown, origin at the trunk base (about 6.5 m tall in total).
static func tree_crown(variant: int) -> ArrayMesh:
	var key: String = "crown%d" % variant
	if _meshes.has(key):
		return _meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 91 + variant
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := Vector3(0.0, 4.5, 0.0)
	for l in 9:
		var a: float = float(l) * 2.4 + rng.randf() * 0.6
		var lc: Vector3 = centre + Vector3(cos(a) * rng.randf_range(0.5, 1.25), rng.randf_range(-0.8, 1.2), sin(a) * rng.randf_range(0.5, 1.25))
		var lr: float = rng.randf_range(0.75, 1.1)
		for i in 46:
			var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			var p: Vector3 = lc + d * lr * rng.randf_range(0.6, 1.0)
			var out: Vector3 = (d * 0.6 + (p - centre).normalized()).normalized()
			var ao: float = clampf((p - centre).length() / 1.9, 0.1, 1.0) * clampf(0.75 + 0.35 * out.y, 0.4, 1.0)
			_card(st, rng, p, out, rng.randf_range(0.7, 1.05), ao, 1.0)
	_meshes[key] = st.commit()
	return _meshes[key]


## Clipped hedge filling size.x by size.z, `size.y` tall, origin at its base.
static func hedge(size: Vector3) -> ArrayMesh:
	var key: String = "hedge%s" % str(size)
	if _meshes.has(key):
		return _meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in int(size.x * size.z * 110.0):
		var q := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		# Push samples onto a rounded-box shell so no cards hide inside.
		var ax: int = rng.randi() % 5
		if ax < 2:
			q.y = 1.0
		elif ax < 4:
			q.z = signf(q.z)
		else:
			q.x = signf(q.x)
		var out := Vector3(q.x * absf(q.x) * 0.4, maxf(q.y, 0.0) + 0.25, q.z * absf(q.z)).normalized()
		var p := Vector3(q.x * size.x * 0.5, (q.y * 0.5 + 0.5) * size.y, q.z * size.z * 0.5) * rng.randf_range(0.88, 1.0)
		_card(st, rng, p, out, rng.randf_range(0.26, 0.42), clampf(0.35 + 0.65 * p.y / size.y, 0.0, 1.0), 0.25)
	_meshes[key] = st.commit()
	return _meshes[key]


## One box, no bonnet: nobody sits at the front. Lofted along X from a side profile. Surface 0 paint, 1 glass.
static func car_body() -> ArrayMesh:
	if _meshes.has("car"):
		return _meshes["car"]
	# x, half width, belt height, roof height
	var prof: Array[Vector4] = [
		Vector4(-2.26, 0.70, 0.62, 0.62), Vector4(-2.23, 0.83, 0.88, 0.90), Vector4(-2.06, 0.89, 0.95, 1.36), Vector4(-1.55, 0.92, 0.95, 1.57),
		Vector4(-0.70, 0.93, 0.94, 1.66), Vector4(0.30, 0.93, 0.92, 1.65), Vector4(1.00, 0.925, 0.90, 1.50), Vector4(1.55, 0.915, 0.88, 1.18),
		Vector4(1.96, 0.89, 0.84, 0.86), Vector4(2.16, 0.82, 0.70, 0.70), Vector4(2.26, 0.68, 0.52, 0.52)]
	var rows: Array = []
	var glassy: Array = []
	for s in prof.size() - 1:
		var n: int = 1 if s == 0 or s >= prof.size() - 3 else 4
		for k in n + (1 if s == prof.size() - 2 else 0):
			var e: Vector4 = prof[s].lerp(prof[s + 1], float(k) / float(n))
			var x: float = e.x
			var w: float = e.y
			var belt: float = e.z
			var h: float = maxf(e.w - belt, 0.012)
			var cab: float = clampf(h / 0.46, 0.0, 1.0)
			var cb: float = w * 0.90
			var ct: float = lerpf(cb, w * 0.70, cab)
			rows.append([Vector3(x, 0.20, 0.0), Vector3(x, 0.20, w * 0.88), Vector3(x, 0.32, w * 0.985), Vector3(x, minf(0.58, belt - 0.12), w), Vector3(x, belt - 0.05, w * 0.985),
				Vector3(x, belt, w * 0.945), Vector3(x, belt + minf(h, 0.02), cb), Vector3(x, belt + h * 0.88, ct), Vector3(x, belt + h * 0.98, ct * 0.88), Vector3(x, belt + h + 0.012, ct * 0.45), Vector3(x, belt + h + 0.016, 0.0)])
			glassy.append(Vector2(h, absf(prof[s + 1].w - prof[s].w) / (prof[s + 1].x - prof[s].x)))
	var cols: int = (rows[0] as Array).size()
	var out := ArrayMesh.new()
	var tools: Array[SurfaceTool] = [SurfaceTool.new(), SurfaceTool.new()]
	for st in tools:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nrm := func(i: int, j: int) -> Vector3:
		var dx: Vector3 = rows[mini(i + 1, rows.size() - 1)][j] - rows[maxi(i - 1, 0)][j]
		var jb: Vector3 = rows[i][maxi(j - 1, 0)]
		var ja: Vector3 = rows[i][mini(j + 1, cols - 1)]
		return dx.cross(ja - jb).normalized()
	for i in rows.size() - 1:
		for j in cols - 1:
			var is_glass: bool = (j == 6 and glassy[i].x > 0.1) or (j >= 8 and glassy[i].y > 0.3 and maxf(glassy[i].x, glassy[i + 1].x) > 0.03 and j >= 8)
			var st: SurfaceTool = tools[1 if is_glass else 0]
			for side in [1.0, -1.0]:
				var order: Array = [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]] if side > 0.0 else [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]
				for o in order:
					var v: Vector3 = rows[i + o[0]][j + o[1]]
					var n: Vector3 = nrm.call(i + o[0], j + o[1])
					st.set_normal(Vector3(n.x, n.y, n.z * side))
					st.add_vertex(Vector3(v.x, v.y, v.z * side))
	# Nose and tail caps.
	for end in [0, rows.size() - 1]:
		var dir: float = -1.0 if end == 0 else 1.0
		var r: Array = rows[end]
		for j in cols - 1:
			for side in [1.0, -1.0]:
				var a: Vector3 = r[j] * Vector3(1, 1, side)
				var b: Vector3 = r[j + 1] * Vector3(1, 1, side)
				var c := Vector3(a.x, 0.45, 0.0)
				var tri: Array = [c, b, a] if dir * side < 0.0 else [c, a, b]
				for v in tri:
					tools[0].set_normal(Vector3(dir, 0, 0))
					tools[0].add_vertex(v)
	for st in tools:
		st.commit(out)
	_meshes["car"] = out
	return out


static func car_paint(c: Color, police: bool) -> ShaderMaterial:
	var key: String = "p|%s|%s" % [c.to_html(), police]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "car_paint.gdshader")
	m.set_shader_parameter(&"paint", c)
	m.set_shader_parameter(&"band_on", 1.0 if police else 0.0)
	_mats[key] = m
	return m


static func rim() -> ShaderMaterial:
	if not _mats.has("rim"):
		var m := ShaderMaterial.new()
		m.shader = load(DIR + "rim.gdshader")
		_mats["rim"] = m
	return _mats["rim"]


## Instances a scanned prop, keeping only nodes whose name is in `keep`.
static func prop(parent: Node, model: String, keep: PackedStringArray, xf: Transform3D, recentre: Vector3 = Vector3.ZERO) -> void:
	var ps := load(DIR + "models/%s/%s.gltf" % [model, model]) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		if not keep.is_empty() and not keep.has(String(n.name)):
			n.get_parent().remove_child(n)
			n.free()
	inst.transform = xf * Transform3D(Basis.IDENTITY, -recentre)
	parent.add_child(inst)


## `sun`: which way it is, from down here.
static func sky(sun: Vector3) -> Sky:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "sky.gdshader")
	m.set_shader_parameter(&"macro", macro_noise())
	m.set_shader_parameter(&"sun", sun)
	var s := Sky.new()
	s.sky_material = m
	s.radiance_size = Sky.RADIANCE_SIZE_256
	s.process_mode = Sky.PROCESS_MODE_QUALITY
	return s
