extends RefCounted
## Shared visual helpers for the giant boss: chamfered hard-surface meshes and
## a procedural mech-armor shader (panel seams, edge wear, grime, rim light,
## glowing circuitry). Everything is generated in code, no textures needed.

const ARMOR_SHADER: String = """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform vec3 albedo : source_color = vec3(0.2);
uniform float metallic_base = 0.55;
uniform float roughness_base = 0.42;
uniform float panel_scale = 0.9;
uniform float seam_width = 0.012;
uniform vec3 seam_color : source_color = vec3(1.0, 0.25, 0.08);
uniform float seam_energy = 0.0;
uniform vec3 edge_color : source_color = vec3(0.62, 0.64, 0.68);
uniform float edge_wear = 0.85;
uniform float grime = 0.55;
uniform vec3 rim_color : source_color = vec3(0.35, 0.6, 1.0);
uniform float rim_energy = 0.35;
uniform float hit_flash = 0.0;
uniform vec3 hit_color = vec3(1.0, 0.62, 0.42);
uniform float stripe_amount = 0.0;
uniform float scan_speed = 0.6;

varying vec3 obj_pos;
varying vec3 obj_nrm;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
			mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
			mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13) * 0.28 + vnoise(p * 4.7) * 0.17;
}

// Rectangular panel seams on the plane perpendicular to the dominant axis.
float panel_lines(vec2 uv) {
	vec2 cell = uv * panel_scale;
	// Offset every other row so panels look riveted/staggered, not a grid.
	cell.x += step(1.0, mod(floor(cell.y), 2.0)) * 0.5;
	vec2 g = abs(fract(cell) - 0.5);
	float w = seam_width * panel_scale * 2.5;
	// 1 inside a panel, 0 in the seam groove.
	return 1.0 - smoothstep(0.5 - w, 0.5 - w * 0.35, max(g.x, g.y));
}

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
}

void fragment() {
	vec3 an = abs(normalize(obj_nrm));
	float axis = max(an.x, max(an.y, an.z));
	// Chamfer faces of the bevelled boxes have diagonal normals: treat them
	// as worn, polished edges.
	float bevel = smoothstep(0.93, 0.80, axis);

	vec2 uv;
	if (an.x >= an.y && an.x >= an.z) uv = obj_pos.zy;
	else if (an.y >= an.z) uv = obj_pos.xz;
	else uv = obj_pos.xy;
	float seam = panel_lines(uv) * (1.0 - bevel);

	float n = fbm(obj_pos * 1.7);
	float scratches = smoothstep(0.62, 0.9, vnoise(vec3(uv.x * 9.0, uv.y * 0.8, obj_pos.z * 3.0)));
	float dirt = smoothstep(0.35, 0.9, fbm(obj_pos * 0.6 + 4.0)) * grime;

	vec3 col = albedo * (0.82 + 0.36 * n);
	// Hazard stripes (armor accents).
	float stripe = step(0.5, fract((uv.x + uv.y) * 1.4)) * stripe_amount;
	col = mix(col, col * 0.18, stripe * 0.75);
	col *= 1.0 - dirt * 0.45;
	col = mix(col, edge_color, clamp(bevel * edge_wear + scratches * 0.25 * edge_wear, 0.0, 1.0));
	col *= mix(0.25, 1.0, seam);

	ALBEDO = col;
	METALLIC = clamp(metallic_base + bevel * 0.35 + scratches * 0.2, 0.0, 1.0);
	ROUGHNESS = clamp(roughness_base + dirt * 0.35 - bevel * 0.2 + (n - 0.5) * 0.18 + (1.0 - seam) * 0.3, 0.05, 1.0);
	SPECULAR = 0.55;

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// Glowing circuitry in the seams with a slow upward scan pulse.
	float scan = 0.55 + 0.45 * sin(obj_pos.y * 1.6 - TIME * scan_speed * 6.0);
	vec3 emit = seam_color * (1.0 - seam) * seam_energy * scan;
	emit += rim_color * fres * rim_energy;
	// A shot lights its edges and the cracks. All over, it went the colour of plastic.
	emit += hit_color * hit_flash * (0.05 + fres * 1.3 + (1.0 - seam) * 0.8);
	EMISSION = emit;
}
"""

static var _shader: Shader


static func armor_material(albedo: Color, metallic: float, roughness: float, opts: Dictionary = {}) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ARMOR_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter(&"albedo", albedo)
	mat.set_shader_parameter(&"metallic_base", metallic)
	mat.set_shader_parameter(&"roughness_base", roughness)
	for k in opts:
		mat.set_shader_parameter(StringName(k), opts[k])
	return mat


## Chamfered box: 6 inset faces, 12 bevel strips and 8 corner triangles.
## Flat shaded so the bevels catch light like machined metal.
static func bevel_box(size: Vector3, bevel: float = -1.0) -> ArrayMesh:
	var h := size * 0.5
	if bevel < 0.0:
		bevel = clampf(minf(size.x, minf(size.y, size.z)) * 0.14, 0.02, 0.32)
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ix := h.x - b
	var iy := h.y - b
	var iz := h.z - b
	# Main faces.
	for s in [-1.0, 1.0]:
		_quad(st, Vector3(s * h.x, -iy, -iz), Vector3(s * h.x, iy, -iz), Vector3(s * h.x, iy, iz), Vector3(s * h.x, -iy, iz))
		_quad(st, Vector3(-ix, s * h.y, -iz), Vector3(ix, s * h.y, -iz), Vector3(ix, s * h.y, iz), Vector3(-ix, s * h.y, iz))
		_quad(st, Vector3(-ix, -iy, s * h.z), Vector3(ix, -iy, s * h.z), Vector3(ix, iy, s * h.z), Vector3(-ix, iy, s * h.z))
	# Edge strips + corners.
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			# Edges parallel to Z.
			_quad(st, Vector3(sx * h.x, sy * iy, -iz), Vector3(sx * ix, sy * h.y, -iz), Vector3(sx * ix, sy * h.y, iz), Vector3(sx * h.x, sy * iy, iz))
			for sz in [-1.0, 1.0]:
				_tri(st, Vector3(sx * h.x, sy * iy, sz * iz), Vector3(sx * ix, sy * h.y, sz * iz), Vector3(sx * ix, sy * iy, sz * h.z))
		for sz in [-1.0, 1.0]:
			# Edges parallel to Y.
			_quad(st, Vector3(sx * h.x, -iy, sz * iz), Vector3(sx * ix, -iy, sz * h.z), Vector3(sx * ix, iy, sz * h.z), Vector3(sx * h.x, iy, sz * iz))
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			# Edges parallel to X.
			_quad(st, Vector3(-ix, sy * h.y, sz * iz), Vector3(-ix, sy * iy, sz * h.z), Vector3(ix, sy * iy, sz * h.z), Vector3(ix, sy * h.y, sz * iz))
	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	# Force outward winding (Godot front faces are clockwise).
	var n := (b - a).cross(c - a)
	var centroid := (a + b + c) / 3.0
	if n.dot(centroid) > 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)
