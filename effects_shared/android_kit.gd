extends RefCounted
## Android anatomy kit: lofted, smooth humanoid body parts (no boxes) and a
## shader that splits every part into glossy ceramic armour plates over a dark
## woven under-suit, with glowing seam lines. Used by the player android and
## the Warden titan.
##
## A part is a loft along +Y. Each ring: [y, rx, rz, zoff, plate, glow, cover]
##   plate 1 = armour plate, 0 = under-suit (joints / flex zones)
##   glow  1 = emissive seam band
##   cover   = how far round from the front the plate wraps (1 = all round)

const SHADER: String = """
shader_type spatial;
uniform vec3 plate_color : source_color = vec3(0.86, 0.88, 0.9);
uniform vec3 suit_color : source_color = vec3(0.03, 0.035, 0.045);
uniform vec3 seam_color : source_color = vec3(0.2, 0.8, 1.0);
uniform float seam_energy = 3.0;
uniform float plate_rough = 0.24;
uniform float plate_metal = 0.15;
uniform vec3 rim_color : source_color = vec3(0.35, 0.65, 1.0);
uniform float rim_energy = 0.25;
uniform float hit_flash = 0.0;
uniform vec3 hit_color = vec3(1.0, 0.65, 0.45); // how much it did (bite.gd)
uniform float fill = 0.0; // a little light that follows the camera, so he never goes black
uniform float flash = 0.0; // his own gun, on his edges
uniform float clearcoat_amount = 0.8;
uniform float wear = 0.6;
uniform float panels = 0.0; // machined panel breakup for giant robots
uniform float copper = 0.0; // how red the ribs are
uniform float steel = 0.0; // brushed, stained by heat, warm from below
uniform vec3 glass_color : source_color = vec3(0.050, 0.105, 0.230);
uniform vec3 halo : source_color = vec3(0.0); // the eyes, seen again in their own glass
uniform float strips = 0.0; // the rows of little lights, and how full each is
uniform float load_l = 1.0;
uniform float load_r = 1.0;
uniform float hull = 1.0;
uniform vec3 strip_l : source_color = vec3(0.25, 0.60, 1.0);
uniform vec3 strip_r : source_color = vec3(0.25, 0.60, 1.0);
uniform vec3 strip_hull : source_color = vec3(0.25, 0.60, 1.0);
uniform bool baked = false; // position comes from CUSTOM0 (bone-local) on baked skins
varying vec3 op;
varying vec4 vc;
varying vec2 uvv;
float h31(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() { vc = COLOR; uvv = UV; op = baked ? CUSTOM0.xyz : VERTEX; }
void fragment() {
	float a = abs(fract(uvv.x + 0.5) - 0.5) * 2.0;
	float cov = vc.b;
	float wrap = cov > 0.995 ? 1.0 : clamp((cov - a) / max(fwidth(a) * 1.5, 1e-4) + 0.5, 0.0, 1.0);
	float pw = vc.r;
	float fpw = max(fwidth(pw), 1e-4);
	float plate = clamp((pw - 0.5) / (fpw * 1.2) + 0.5, 0.0, 1.0) * wrap;
	float e1 = 1.0 - smoothstep(0.0, fpw * 2.0, abs(pw - 0.5));
	float e2 = cov > 0.995 ? 0.0 : (1.0 - smoothstep(0.0, fwidth(a) * 2.0 + 1e-4, abs(a - cov))) * step(0.5, pw);
	float edge = max(e1, e2);
	float weave = 0.5 + 0.5 * sin(uvv.y * 260.0) * sin(uvv.x * 180.0);
	vec3 suit = suit_color * (0.7 + 0.45 * weave);
	vec3 col = mix(suit, plate_color, plate);
	col *= 1.0 - edge * 0.75;
	float inset = 0.0;
	float pvar = 0.5;
	if (panels > 0.0) {
		vec2 pg = vec2(uvv.x * 6.0, uvv.y * 3.0);
		pg.y += 0.5 * step(0.5, h31(vec3(floor(pg.x), 3.0, 1.0)));
		vec2 pc = floor(pg);
		vec2 pf = fract(pg);
		pvar = h31(vec3(pc, 7.0));
		vec2 w2 = fwidth(pg);
		vec2 dd = min(pf, 1.0 - pf);
		float seam = max(1.0 - smoothstep(0.012, 0.018 + w2.x, dd.x), 1.0 - smoothstep(0.016, 0.024 + w2.y, dd.y));
		// Corner fasteners, and louvres on some panels.
		vec2 bq = (dd - vec2(0.09, 0.12)) * vec2(1.0, 1.0);
		float bolt = 1.0 - smoothstep(0.020, 0.026 + max(w2.x, w2.y), length(bq));
		float louvre = step(0.80, pvar) * step(0.22, dd.x) * step(0.2, dd.y) * step(0.45, fract(pf.y * 9.0));
		inset = max(seam, louvre * (1.0 - smoothstep(0.03, 0.12, w2.y))) * plate * panels;
		col *= mix(1.0, 0.72 + 0.5 * pvar, plate * panels);
		col = mix(col, vec3(0.32), bolt * plate * panels * 0.8);
		col *= 1.0 - inset * 0.88;
	}
	// Used hardware: grime, chipped edges down to bare steel, hairline
	// scratches and smudged gloss. Fades out before it can shimmer.
	float px = length(fwidth(op));
	col = mix(col, col * vec3(1.05, 0.60, 0.38), smoothstep(0.35, 0.48, vc.g) * (1.0 - smoothstep(0.52, 0.65, vc.g)) * copper * plate);
	float brush = 0.0;
	if (steel > 0.0) {
		float cloud = n3(op * 5.0 + 11.0);
		brush = (n3(vec3(op.x * 9.0, op.y * 160.0, op.z * 9.0)) - 0.5) * (1.0 - smoothstep(0.002, 0.008, px));
		col *= mix(vec3(1.0), mix(vec3(0.80, 0.90, 1.06), vec3(1.10, 0.98, 0.86), cloud) * (0.90 + 0.2 * cloud + 0.04 * brush), steel * plate);
		col = mix(col, col * 1.35, step(0.55, pw) * (1.0 - step(0.72, pw)) * steel); // a worn edge
	}
	float near = 1.0 - smoothstep(0.004, 0.02, px);
	float g1 = n3(op * 9.0 + 3.0);
	float g2 = n3(op * 70.0);
	float g3 = mix(0.5, n3(op * 260.0), near);
	float grime = smoothstep(0.42, 0.85, g1 * 0.65 + g2 * 0.35) * wear;
	float rimband = 1.0 - smoothstep(0.0, 0.16, abs(pw - 0.62));
	float chip = smoothstep(0.76, 0.82, g2 * 0.42 + g3 * 0.30 + rimband * 0.20 + g1 * 0.22) * plate * wear;
	float scr = smoothstep(0.80, 0.86, n3(vec3(op.x * 14.0 + op.y * 9.0, op.y * 260.0 + op.x * 90.0, op.z * 14.0))) * smoothstep(0.5, 0.7, g1) * near * plate * wear;
	col = mix(col, col * vec3(0.46, 0.42, 0.37), grime * 0.75);
	col = mix(col, vec3(0.52, 0.51, 0.49), clamp(chip + scr * 0.6, 0.0, 1.0) * (1.0 - edge));
	float bare = clamp(chip + scr * 0.6, 0.0, 1.0);
	ALBEDO = col;
	ROUGHNESS = clamp(mix(mix(0.66, plate_rough + (g2 - 0.5) * 0.24 * wear + (pvar - 0.5) * 0.22 * panels + inset * 0.4, plate), 0.36, bare) + grime * 0.28, 0.08, 1.0);
	METALLIC = mix(mix(0.4, plate_metal, plate), 1.0, bare) * (1.0 - grime * 0.5);
	CLEARCOAT = plate * clearcoat_amount * (1.0 - inset) * (1.0 - max(bare, grime * 0.8));
	CLEARCOAT_ROUGHNESS = 0.12;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float glow = smoothstep(0.72, 0.9, vc.g);
	ROUGHNESS = clamp(ROUGHNESS + brush * 0.14 * steel, 0.08, 1.0);
	float code = pw < 0.1 ? vc.b : 1.0;
	float glass = 1.0 - smoothstep(0.05, 0.10, code);
	if (code < 0.9) {
		CLEARCOAT = glass;
		CLEARCOAT_ROUGHNESS = 0.04;
		ROUGHNESS = mix(0.5, 0.16, glass);
		METALLIC = 0.0;
		// Lighter at the top, the way a visor holds the sky.
		ALBEDO = mix(vec3(0.012), glass_color * (0.6 + 1.6 * uvv.y * uvv.y), glass);
	}
	EMISSION = seam_color * seam_energy * glow + rim_color * rim * rim_energy * (0.3 + 0.7 * plate)
		+ hit_color * hit_flash * (0.38 + 2.2 * rim);
	if (glass > 0.5) {
		vec2 g = (uvv - vec2(0.5, 0.56)) * vec2(1.62, 1.0);
		float near_eye = exp(-dot(g - vec2(0.42, 0.0), g - vec2(0.42, 0.0)) * 14.0) + exp(-dot(g + vec2(0.42, 0.0), g + vec2(0.42, 0.0)) * 14.0);
		EMISSION += halo * near_eye * seam_energy / 3.0 + glass_color * (0.35 + 0.5 * uvv.y) * fill * 6.0;
	} else if (code < 0.9 && strips > 0.0) {
		float full = code < 0.3 ? load_l : (code < 0.5 ? load_r : hull);
		vec3 tint = code < 0.3 ? strip_l : (code < 0.5 ? strip_r : strip_hull);
		float n = code < 0.5 ? 6.0 : 5.0;
		float cell = fract(uvv.y * n);
		float body = smoothstep(0.10, 0.18, cell) * (1.0 - smoothstep(0.82, 0.90, cell)) * smoothstep(0.08, 0.2, uvv.x) * (1.0 - smoothstep(0.8, 0.92, uvv.x));
		float lit = clamp((full - floor(uvv.y * n) / n) * n, 0.0, 1.0);
		EMISSION += tint * body * strips * (0.05 + lit * 1.15) * seam_energy;
	}
	if (fill > 0.0) {
		// From over the camera's left shoulder, soft; form without a lamp.
		float key = clamp(dot(NORMAL, normalize(vec3(-0.45, 0.75, 0.55))) * 0.6 + 0.4, 0.0, 1.0);
		EMISSION += (col + 0.06) * vec3(0.80, 0.90, 1.0) * key * key * fill;
		EMISSION += vec3(0.75, 0.88, 1.0) * pow(clamp(dot(NORMAL, normalize(normalize(vec3(-0.45, 0.75, 0.55)) + VIEW)), 0.0, 1.0), 26.0) * plate * steel * fill * 0.8;
		// And something warm on the ground, on whatever looks down at it.
		float under = clamp(0.25 - (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.9, 0.0, 1.0);
		EMISSION += col * vec3(1.0, 0.42, 0.18) * under * under * plate * steel * fill * 1.4;
		EMISSION += vec3(0.30, 0.62, 1.0) * flash * (rim * 0.9 + key * 0.05);
	}
}
"""

static var _shader: Shader


static func material(plate: Color, suit: Color, seam: Color, seam_energy: float = 3.0, rough: float = 0.24, metal: float = 0.15) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("plate_color", plate)
	m.set_shader_parameter("suit_color", suit)
	m.set_shader_parameter("seam_color", seam)
	m.set_shader_parameter("seam_energy", seam_energy)
	m.set_shader_parameter("plate_rough", rough)
	m.set_shader_parameter("plate_metal", metal)
	return m


## Smooth lofted mesh from rings (see header). Ends are closed with poles.
static func loft(rings: Array, segs: int = 24) -> ArrayMesh:
	var n: int = rings.size()
	var grid: Array = [] # Array[PackedVector3Array]
	for r in rings:
		var row := PackedVector3Array()
		for j in segs:
			var th: float = TAU * float(j) / float(segs)
			row.append(Vector3(sin(th) * r[1], r[0], cos(th) * r[2] + r[3]))
		grid.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for i in n:
		var r: Array = rings[i]
		var centre := Vector3(0.0, r[0], r[3])
		for j in segs + 1:
			var jj: int = j % segs
			var p: Vector3 = grid[i][jj]
			var du: Vector3 = grid[i][(jj + 1) % segs] - grid[i][(jj + segs - 1) % segs]
			var dv: Vector3 = grid[mini(i + 1, n - 1)][jj] - grid[maxi(i - 1, 0)][jj]
			var nrm: Vector3 = dv.cross(du)
			if nrm.length_squared() < 1e-10:
				nrm = Vector3(0, signf(r[0] - rings[n / 2][0]), 0)
			nrm = nrm.normalized()
			if nrm.dot(p - centre) < 0.0 and (p - centre).length_squared() > 1e-8:
				nrm = -nrm
			verts.append(p)
			norms.append(nrm)
			cols.append(Color(r[4], r[5], r[6], 1.0))
			uvs.append(Vector2(float(j) / float(segs), float(i) / float(n - 1)))
	var idx := PackedInt32Array()
	var w: int = segs + 1
	for i in n - 1:
		for j in segs:
			var a: int = i * w + j
			var b: int = a + w
			idx.append_array([a, b, a + 1, b, b + 1, a + 1])
	# Pole caps.
	for end in [0, n - 1]:
		var r: Array = rings[end]
		var pole := verts.size()
		var dir: float = -1.0 if end == 0 else 1.0
		verts.append(Vector3(0.0, r[0] + dir * minf(r[1], r[2]) * 0.35, r[3]))
		norms.append(Vector3(0, dir, 0))
		cols.append(Color(r[4], r[5], r[6], 1.0))
		uvs.append(Vector2(0.5, 0.0 if end == 0 else 1.0))
		for j in segs:
			var a: int = end * w + j
			if end == 0:
				idx.append_array([pole, a, a + 1])
			else:
				idx.append_array([pole, a + 1, a])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Our winding is clockwise-from-outside for Godot's front faces.
	return mesh


## Muscular limb from y=0 to y=len: r0 at the root, bulge rm at t=mt, r1 at
## the end. Plates cover the middle, joints stay as flexible suit.
static func limb(length: float, r0: float, rm: float, mt: float, r1: float,
		flat: float = 0.88, cover: float = 1.0, back_bulge: float = 0.0, glow_band: bool = true, rings_n: int = 12) -> Array:
	var out: Array = []
	for i in rings_n + 1:
		var t: float = float(i) / float(rings_n)
		var r: float
		if t < mt:
			r = lerpf(r0, rm, sin(t / mt * PI * 0.5))
		else:
			r = lerpf(rm, r1, 1.0 - cos((t - mt) / (1.0 - mt) * PI * 0.5))
		# Round the ends into the joints.
		var cap: float = sin(clampf(minf(t, 1.0 - t) / 0.08, 0.0, 1.0) * PI * 0.5)
		r *= lerpf(0.55, 1.0, cap)
		var plate: float = 1.0 if t > 0.14 and t < 0.86 else 0.0
		var glow: float = 1.0 if glow_band and absf(t - 0.5) < 0.02 else 0.0
		var bz: float = -back_bulge * sin(t * PI) * r
		out.append([t * length, r, r * flat, bz, plate, glow, cover])
	return out


## Orients a part so its +Y runs from a to b, with +Z toward `fwd`.
static func along(a: Vector3, b: Vector3, fwd: Vector3) -> Transform3D:
	var y: Vector3 = (b - a).normalized()
	var z: Vector3 = (fwd - y * fwd.dot(y))
	if z.length_squared() < 1e-6:
		z = Vector3.FORWARD.cross(y)
	z = z.normalized()
	var x: Vector3 = y.cross(z).normalized()
	return Transform3D(Basis(x, y, z), a)


static func part(parent: Node, mesh: Mesh, mat: Material, xform: Transform3D = Transform3D.IDENTITY, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xform
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func ring(y: float, rx: float, rz: float, zoff: float = 0.0, plate: float = 1.0, glow: float = 0.0, cover: float = 1.0) -> Array:
	return [y, rx, rz, zoff, plate, glow, cover]


## Human head: chin -> jaw -> cheekbones -> brow -> cranium, front = +Z.
static func head_rings(s: float) -> Array:
	return [
		ring(-0.02 * s, 0.035 * s, 0.03 * s, 0.03 * s, 1.0),
		ring(0.02 * s, 0.06 * s, 0.06 * s, 0.035 * s, 1.0),
		ring(0.06 * s, 0.075 * s, 0.085 * s, 0.025 * s, 1.0),
		ring(0.10 * s, 0.085 * s, 0.1 * s, 0.015 * s, 1.0),
		ring(0.13 * s, 0.088 * s, 0.105 * s, 0.01 * s, 1.0, 0.0),
		ring(0.15 * s, 0.09 * s, 0.108 * s, 0.006 * s, 1.0),
		ring(0.19 * s, 0.092 * s, 0.11 * s, 0.0, 1.0),
		ring(0.23 * s, 0.084 * s, 0.1 * s, -0.005 * s, 1.0),
		ring(0.26 * s, 0.065 * s, 0.078 * s, -0.008 * s, 1.0),
		ring(0.28 * s, 0.035 * s, 0.045 * s, -0.01 * s, 1.0),
	]


## Torso from waist (y=0) to base of neck (y=h): narrow waist, flared lats,
## pecs forward, sloped trapezius. Front = +Z.
static func torso_rings(w: float, h: float, d: float) -> Array:
	var spec := [
		# t, rx, rz, zoff, plate, glow
		[0.0, 0.62, 0.72, 0.0, 0.0, 0.0],
		[0.08, 0.6, 0.7, 0.0, 0.0, 0.0],
		[0.16, 0.62, 0.72, 0.02, 1.0, 0.0],
		[0.3, 0.7, 0.78, 0.04, 1.0, 0.0],
		[0.44, 0.84, 0.86, 0.06, 1.0, 1.0],
		[0.46, 0.85, 0.86, 0.06, 1.0, 0.0],
		[0.6, 0.97, 0.95, 0.1, 1.0, 0.0],
		[0.72, 1.0, 1.0, 0.12, 1.0, 0.0],
		[0.82, 0.96, 0.92, 0.08, 1.0, 0.0],
		[0.9, 0.78, 0.74, 0.02, 1.0, 0.0],
		[0.96, 0.46, 0.5, 0.0, 0.0, 0.0],
		[1.0, 0.3, 0.36, 0.0, 0.0, 0.0],
	]
	var out: Array = []
	for s in spec:
		out.append(ring(s[0] * h, s[1] * w, s[2] * d, s[3] * d, s[4], s[5], 0.6 if s[4] > 0.5 and s[0] < 0.4 else 1.0))
	return out


static func pelvis_rings(w: float, h: float, d: float) -> Array:
	return [
		ring(0.0, 0.3 * w, 0.4 * d, 0.0, 0.0),
		ring(0.2 * h, 0.7 * w, 0.75 * d, 0.0, 1.0),
		ring(0.5 * h, 0.95 * w, 0.95 * d, 0.0, 1.0),
		ring(0.75 * h, 1.0 * w, 1.0 * d, 0.0, 1.0, 1.0),
		ring(0.8 * h, 0.98 * w, 0.98 * d, 0.0, 0.0),
		ring(1.0 * h, 0.85 * w, 0.85 * d, 0.0, 0.0),
	]


## Foot along +Y (rotate onto the ground): heel to toe, flattened.
static func foot_rings(length: float, w: float, h: float) -> Array:
	var out: Array = []
	var spec := [[0.0, 0.5, 0.6], [0.08, 0.85, 0.95], [0.3, 0.95, 1.0], [0.55, 1.0, 0.75], [0.75, 1.0, 0.5], [0.92, 0.85, 0.35], [1.0, 0.45, 0.2]]
	for s in spec:
		out.append(ring(s[0] * length, s[1] * w, s[2] * h, -(1.0 - s[2]) * h * 0.9, 1.0 if s[0] > 0.05 else 0.0, 0.0, 1.0))
	return out


## Open armour shell over the front arc of a loft (|theta| <= arc/2 from +Z),
## with an inner face so it reads as a plate with thickness.
static func shell(rings: Array, arc: float, thickness: float = 0.008, segs: int = 18) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = rings.size()
	for side in [1.0, -1.0]:
		var g: Array = []
		for i in n:
			var r: Array = rings[i]
			var row: Array = []
			for j in segs + 1:
				var th: float = -arc * 0.5 + arc * float(j) / float(segs)
				var k: float = 1.0 if side > 0.0 else 1.0 - thickness / maxf(minf(r[1], r[2]), 0.001)
				row.append(Vector3(sin(th) * r[1] * k, r[0], cos(th) * r[2] * k + r[3]))
			g.append(row)
		for i in n - 1:
			for j in segs:
				var q: Array = [g[i][j], g[i][j + 1], g[i + 1][j], g[i + 1][j + 1]]
				var uvq: Array = []
				for c in [[i, j], [i, j + 1], [i + 1, j], [i + 1, j + 1]]:
					var th2: float = -arc * 0.5 + arc * float(c[1]) / float(segs)
					uvq.append(Vector2(th2 / TAU, float(c[0]) / float(n - 1)))
				var col := Color(1.0, 0.0, 1.0, 1.0)
				var tri: Array = [0, 2, 1, 2, 3, 1] if side > 0.0 else [0, 1, 2, 2, 1, 3]
				for t in tri:
					st.set_color(Color(rings[i + (1 if t >= 2 else 0)][4], rings[i + (1 if t >= 2 else 0)][5], 1.0, 1.0))
					st.set_uv(uvq[t])
					st.add_vertex(q[t])
	st.generate_normals()
	return st.commit()


## ---- The face, for anybody who has to draw it somewhere else ----
## Two round white lights, wide open, a little wider than they are high.

const EYE_WHITE := Color(0.90, 0.96, 1.0)
const EYE_X: float = 0.053 ## from the middle of the face, in the size he is built at
const EYE_R := Vector2(0.0190, 0.0170)
const EYE_ENERGY: float = 3.6


static func eye_material(light: Color = EYE_WHITE, energy: float = EYE_ENERGY) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(light.r * 0.1, light.g * 0.1, light.b * 0.1)
	m.emission_enabled = true
	m.emission = light
	m.emission_energy_multiplier = energy
	return m


## One eye: a shallow lens looking along +Z, middle at the origin.
static func eye_mesh(segs: int = 20, size: float = 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for j in segs:
		var a: float = TAU * float(j) / float(segs)
		var b: float = TAU * float(j + 1) / float(segs)
		for p: Vector3 in [Vector3(0, 0, 0.004), Vector3(sin(a) * EYE_R.x, cos(a) * EYE_R.y, 0.0), Vector3(sin(b) * EYE_R.x, cos(b) * EYE_R.y, 0.0)]:
			st.add_vertex(p * size)
	return st.commit()


## Both eyes under one node, looking along +Z. `size` 1 is his own.
static func eyes(parent: Node, size: float = 1.0, light: Color = EYE_WHITE, energy: float = EYE_ENERGY) -> Node3D:
	var n := Node3D.new()
	n.name = "Eyes"
	parent.add_child(n)
	var mat: StandardMaterial3D = eye_material(light, energy)
	for s: float in [-1.0, 1.0]:
		part(n, eye_mesh(20, size), mat, Transform3D(Basis.IDENTITY, Vector3(EYE_X * s * size, 0, 0)), false)
	return n
