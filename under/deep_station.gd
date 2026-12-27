extends Node3D
## Line four, under the bay. A running tunnel with a hand of water in it, then
## a station nobody has used for years: a train that never left, two hundred
## people, and a flood door. -Z is the way in. The platform is 1.05 up.

const Room = preload("res://effects_shared/room.gd")
const Real = preload("res://city/city_real.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Look = preload("res://effects_shared/look.gd")
const Beds = preload("res://under/beds.gd")
const UP: float = 1.05
const GOLD := Color(1.0, 0.56, 0.17)
const DOOR := Vector3(3.2, UP, -38.0)
const BANKS: Array[float] = [6.0, -4.0, -14.0, -24.0, -34.0]

## Glazed tile, or poured concrete, and the thought she sends going through it.
const WALL: String = """
shader_type spatial;
uniform float tiled = 1.0;
uniform vec3 band : source_color = vec3(0.05, 0.16, 0.20);
uniform float scan = -1.0;
uniform float above = -50.0;
uniform vec3 from = vec3(0.0);
uniform vec3 bore = vec3(0.0); // middle and radius, for the round part: cast rings, bolted
uniform sampler2D cast : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cast_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;
varying vec3 wn;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
// In whole numbers, or two squares side by side do not agree about the corner they share.
float hi(ivec2 q) { uint k = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; k = (k ^ (k >> 16u)) * 2654435769u; k ^= k >> 15u; return float(k & 0xffffffu) / 16777215.0; }
float n2(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	ivec2 q = ivec2(i);
	return mix(mix(hi(q), hi(q + ivec2(1, 0)), f.x), mix(hi(q + ivec2(0, 1)), hi(q + ivec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	if (wp.y < above) { discard; }
	vec3 a = abs(wn);
	vec2 p = a.x > a.z && a.x > a.y ? wp.zy : (a.y > a.z ? wp.xz : wp.xy);
	bool rnd = bore.z > 0.0;
	if (rnd) { p = vec2(wp.z, atan(wp.x - bore.x, wp.y - bore.y) * bore.z); }
	float grime = n2(p * 0.7) * 0.6 + n2(p * 2.9) * 0.4;
	float run = n2(vec2(p.x * 5.0, p.y * 0.35)) * smoothstep(0.3, 0.75, n2(vec2(p.x * 0.8, 3.0)));
	run *= a.y > 0.6 && !rnd ? 0.25 : 1.0; // it runs down walls, not along ceilings
	vec2 g = p / vec2(0.30, 0.15);
	g.x += 0.5 * mod(floor(g.y), 2.0);
	vec2 f = fract(g);
	vec2 e = min(f, 1.0 - f) * vec2(0.30, 0.15);
	float px = max(length(fwidth(p)), 0.0001);
	float joint = 1.0 - smoothstep(0.003, 0.004 + px, min(e.x, e.y));
	joint *= 1.0 - smoothstep(0.02, 0.07, px);
	float t = h(floor(g));
	float gone = step(0.965, h(floor(g) + 7.0));
	vec3 tile = vec3(0.50, 0.53, 0.50) * (0.80 + 0.22 * t);
	tile = mix(tile, band, smoothstep(0.01, 0.0, abs(wp.y - 2.75) - 0.30));
	tile = mix(tile, vec3(0.10, 0.095, 0.085), max(joint * 0.8, gone));
	vec3 plain = vec3(0.17, 0.175, 0.18) * (0.65 + 0.5 * grime);
	vec3 grit = texture(cast, p / 2.2).rgb;
	plain *= 0.30 + 2.1 * dot(grit, vec3(0.333));
	float cut = 0.0;
	float bolt = 0.0;
	if (rnd) {
		// Rings a metre and a third long, seven pieces each, turned against the last.
		float ring_n = floor(p.x / 1.333);
		vec2 s = vec2(fract(p.x / 1.333) * 1.333, fract(p.y / 2.603 + 0.5 * mod(ring_n, 2.0)) * 2.603);
		vec2 q = min(s, vec2(1.333, 2.603) - s);
		cut = 1.0 - smoothstep(0.008, 0.016 + px, min(q.x, q.y));
		vec2 b = vec2(q.x - 0.17, abs(fract(s.y / 0.868) - 0.5) * 0.868);
		bolt = 1.0 - smoothstep(0.026, 0.036 + px, max(abs(b.x), b.y));
		plain *= 0.86 + 0.24 * h(vec2(ring_n, floor(p.y / 2.603 + 0.5 * mod(ring_n, 2.0))));
		plain *= 1.0 - 0.78 * max(cut, bolt);
		// Where the water has been coming through.
		float leak = smoothstep(0.62, 0.9, n2(vec2(p.x * 3.0, p.y * 0.22 + 4.0))) * smoothstep(0.2, 0.7, n2(p * 0.4 + 9.0));
		plain = mix(plain, vec3(0.30, 0.29, 0.25), leak * 0.35);
	}
	vec3 c = mix(plain, tile, tiled);
	c *= mix(1.0, 0.42, smoothstep(0.42, 0.78, grime));
	c = mix(c, c * vec3(0.42, 0.33, 0.24), run * 0.75);
	float low = smoothstep(1.35 + 0.25 * n2(p * vec2(1.3, 0.2)), 0.9, wp.y);
	c *= 1.0 - 0.45 * low;
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.85, 0.20 + 0.35 * grime, tiled * (1.0 - joint) * (1.0 - gone)), 0.18, low * 0.6);
	SPECULAR = 0.5;
	if (rnd) {
		vec3 t3 = texture(cast_n, p / 2.2).xyz * 2.0 - 1.0;
		vec3 along = (VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
		vec3 over = normalize(cross(NORMAL, along));
		NORMAL = normalize(NORMAL + (along * t3.x + over * t3.y) * 0.9);
		ROUGHNESS = mix(0.72, 0.30, smoothstep(0.35, 0.8, grime));
	}
	if (tiled > 0.5) { NORMAL = normalize(NORMAL + (vec3(t, h(floor(g) + 3.0), 0.5) - 0.5) * 0.045); }
	if (scan > 0.0) {
		float d = distance(wp, from);
		float ring = exp(-pow((d - scan) * 1.5, 2.0));
		float wake = smoothstep(scan, scan - 0.5, d) * exp(-(scan - d) * 0.20);
		vec2 lg = abs(fract(p / 1.5) - 0.5) * 1.5;
		float line = smoothstep(0.012 + px, 0.0, min(lg.x, lg.y));
		EMISSION = vec3(1.0, 0.56, 0.17) * (ring * 0.5 + (ring + wake * 0.55) * line * 1.6);
	}
}
"""

const WATER: String = """
shader_type spatial;
render_mode specular_schlick_ggx;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float w(vec2 p, float t) { return sin(p.x * 3.1 + t) * sin(p.y * 2.3 - t * 0.8) + 0.5 * sin(p.x * 7.3 - t * 1.7 + p.y * 4.1) + 0.25 * sin(p.y * 13.0 + t * 2.3 + p.x * 5.0); }
void fragment() {
	float t = TIME * 1.1;
	vec2 p = wp.xz;
	float e = 0.05;
	vec3 n = normalize(vec3(w(p - vec2(e, 0), t) - w(p + vec2(e, 0), t), 5.0, w(p - vec2(0, e), t) - w(p + vec2(0, e), t)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(0.010, 0.016, 0.017);
	// The walls are in it, broken up, more the flatter you look.
	float flat_on = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float broken = 0.55 + 0.45 * sin(p.y * 1.57 + w(p, t) * 1.6) * smoothstep(40.0, 8.0, -VERTEX.z);
	EMISSION = vec3(0.034, 0.052, 0.058) * pow(1.0 - flat_on, 3.0) * broken;
	ROUGHNESS = 0.07;
	METALLIC = 0.0;
	SPECULAR = 0.9;
}
"""

## A moulded case: ribs, a lid, a catch, and the same label on every one.
const CASE: String = """
shader_type spatial;
uniform vec3 half_size = vec3(0.27, 0.17, 0.29);
varying vec3 lp;
varying vec3 ln;
varying vec3 at;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
// In whole numbers, or two squares side by side do not agree about the corner they share.
float hi(ivec2 q) { uint k = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; k = (k ^ (k >> 16u)) * 2654435769u; k ^= k >> 15u; return float(k & 0xffffffu) / 16777215.0; }
float n2(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	ivec2 q = ivec2(i);
	return mix(mix(hi(q), hi(q + ivec2(1, 0)), f.x), mix(hi(q + ivec2(0, 1)), hi(q + ivec2(1, 1)), f.x), f.y); }
void vertex() { lp = VERTEX; ln = NORMAL; at = MODEL_MATRIX[3].xyz; }
void fragment() {
	vec3 a = abs(ln);
	vec3 room = half_size - abs(lp);
	bool top = a.y > 0.5;
	float u = a.x > 0.5 ? lp.z : lp.x;
	float wide = a.x > 0.5 ? half_size.z : half_size.x;
	float e = top ? min(room.x, room.z) : min(a.x > 0.5 ? room.z : room.x, room.y);
	float px = fwidth(u) + fwidth(lp.y) + 0.0005;
	vec3 c = vec3(0.50, 0.53, 0.54);
	float dirt = n2(lp.xz * 9.0 + at.xz * 3.0) * 0.6 + n2(vec2(u, lp.y) * 23.0 + at.zy) * 0.4;
	float dark = 0.0;
	vec3 lean = vec3(0.0);
	if (top) {
		// A well in the lid, so they stack.
		float well = smoothstep(0.045 - px, 0.045 + px, e) * (1.0 - smoothstep(0.057 - px, 0.057 + px, e));
		dark = well * 0.7;
	} else {
		float lid = half_size.y - 0.085;
		dark = (1.0 - smoothstep(0.003, 0.003 + px, abs(lp.y - lid))) * 0.9;
		// Ribs below the lid, except where the label goes.
		float label = step(abs(u), wide * 0.55);
		float rib = u / 0.052;
		float on = (1.0 - label) * step(lp.y, lid - 0.02) * step(-half_size.y + 0.03, lp.y) * (1.0 - smoothstep(0.01, 0.03, px));
		lean = (a.x > 0.5 ? vec3(0, 0, 1) : vec3(1, 0, 0)) * cos(rib * TAU) * 0.55 * on;
		dark = max(dark, smoothstep(0.2, 1.0, sin(rib * TAU) * -1.0) * 0.35 * on);
		float grip = (1.0 - smoothstep(0.0, px, max(abs(u) - 0.035, abs(lp.y - lid) - 0.026)));
		c = mix(c, vec3(0.05, 0.052, 0.056), grip);
		dark *= 1.0 - grip * 0.6;
		float bars = step(0.45, h(vec2(floor(u * 220.0), 3.0))) * step(abs(u + 0.02), 0.055) * step(abs(lp.y + 0.075), 0.018);
		c = mix(c, vec3(0.03), bars * (1.0 - smoothstep(0.004, 0.012, px)));
	}
	// Edges have been knocked; the bottom has stood in water.
	float worn = (1.0 - smoothstep(0.004, 0.012 + 0.01 * dirt, e));
	c = mix(c * (0.78 + 0.3 * dirt), vec3(0.70, 0.72, 0.72), worn * 0.45);
	c *= 1.0 - dark;
	c = mix(c, vec3(0.10, 0.085, 0.06), smoothstep(0.10, 0.0, lp.y + half_size.y) * (0.35 + 0.5 * dirt));
	ALBEDO = c;
	ROUGHNESS = 0.42 + 0.3 * dirt;
	SPECULAR = 0.4;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean, 0.0)).xyz);
}
"""

## The side of a car: panels, doors, and a lit window with somebody in it.
const TRAIN: String = """
shader_type spatial;
uniform float power = 0.0;
varying vec3 lp;
varying vec3 ln;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	vec3 metal = vec3(0.30, 0.31, 0.32);
	vec3 glow = vec3(0.0);
	float rough = 0.36;
	if (abs(ln.x) > 0.5) {
		float y = lp.y + 1.45;
		float cell = floor((lp.z + 9.0) / 2.25);
		float u = fract((lp.z + 9.0) / 2.25);
		float door = step(1.5, mod(cell, 4.0)) * step(mod(cell, 4.0), 2.5);
		float wx = min(u, 1.0 - u) * 2.25;
		float open = mix(smoothstep(0.24, 0.25, wx), smoothstep(0.42, 0.43, wx) * smoothstep(0.03, 0.04, abs(u - 0.5) * 2.25), door);
		float win = open * smoothstep(1.20, 1.22, y) * smoothstep(2.22, 2.20, y);
		metal *= 0.86 + 0.14 * step(0.5, fract(y * 9.0)) * step(y, 1.05);
		metal = mix(metal, vec3(0.04, 0.17, 0.23), smoothstep(0.01, 0.0, abs(y - 1.10) - 0.05));
		metal *= 1.0 - 0.7 * door * smoothstep(0.012, 0.0, abs(abs(u - 0.5) * 2.25 - 0.80));
		// Lit, warm, and nobody in it.
		vec2 q = vec2((u - 0.5) * 2.25, y);
		vec3 warm = mix(vec3(1.0, 0.50, 0.18) * 0.32, vec3(1.0, 0.86, 0.66) * 0.95, power);
		glow = warm * win * (0.35 + 0.65 * h(vec2(cell, 1.0))) * (0.35 + 0.85 * exp(-length((q - vec2((h(vec2(cell, 5.0)) - 0.5) * 1.2, 1.95)) * vec2(0.8, 1.3)) * 1.7)) * (1.0 - 0.6 * smoothstep(0.02, 0.01, abs(y - 2.02)));
		metal = mix(metal, vec3(0.015), win);
		rough = mix(rough, 0.08, win);
	}
	ALBEDO = metal * (0.75 + 0.25 * h(floor(lp.zy * 3.0)));
	METALLIC = 0.35;
	ROUGHNESS = rough;
	EMISSION = glow;
}
"""

var environment: Environment
var _walls: Array[ShaderMaterial] = []
var _train: ShaderMaterial
var _tubes: Array = []
var _lights: Array[OmniLight3D] = []
var _bulkhead: Array[Node3D] = []
var _door_wall: StaticBody3D
var _red: OmniLight3D
var _rng := RandomNumberGenerator.new()


func build() -> void:
	_rng.seed = 4
	environment = _air()
	var tile := _shader(WALL)
	var plain := _shader(WALL)
	plain.set_shader_parameter(&"tiled", 0.0)
	var arch := _shader(WALL)
	arch.set_shader_parameter(&"tiled", 0.0)
	arch.set_shader_parameter(&"above", 4.0)
	for m: ShaderMaterial in [tile, plain, arch]:
		m.set_shader_parameter(&"cast", load("res://city/real/tex/concrete_wall_008_diff.jpg"))
		m.set_shader_parameter(&"cast_n", load("res://city/real/tex/concrete_wall_008_nor.jpg"))
	_walls = [tile, plain, arch]
	var steel := _mat(Color(0.12, 0.125, 0.135), 0.7, 0.42)
	var dark := _mat(Color(0.03, 0.032, 0.036), 0.2, 0.8)
	var yellow := _mat(Color(0.62, 0.42, 0.05), 0.0, 0.6)
	var floor_mat: Material = Real.solid("granite_tile_03", Color(0.34, 0.35, 0.36), 1.6)
	var rough: Material = Real.solid("concrete_wall_008", Color(0.34, 0.35, 0.36), 2.6)
	# ---- the tunnel
	var tube := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 2.9
	c.bottom_radius = 2.9
	c.height = 104.0
	c.radial_segments = 32
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	c.flip_faces = true
	tube.mesh = c
	var cast := _shader(WALL)
	cast.set_shader_parameter(&"tiled", 0.0)
	cast.set_shader_parameter(&"bore", Vector3(-5.0, 1.75, 2.9))
	cast.set_shader_parameter(&"cast", load("res://city/real/tex/concrete_wall_008_diff.jpg"))
	cast.set_shader_parameter(&"cast_n", load("res://city/real/tex/concrete_wall_008_nor.jpg"))
	_walls.append(cast)
	tube.material_override = cast
	# And you stay inside it, and so does the camera.
	_solid(Vector3(6.0, 1.0, 103.0), Vector3(-5.0, 1.75 + 2.76 + 0.5, 66.6))
	for s: float in [-1.0, 1.0]:
		var lean := _solid(Vector3(2.4, 1.0, 103.0), Vector3(-5.0 + s * 2.31, 1.75 + 2.31, 66.6))
		lean.rotation.z = -s * PI * 0.25
	tube.rotation.x = PI * 0.5
	tube.position = Vector3(-5.0, 1.75, 66.0)
	add_child(tube)
	for k in 26:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 2.72
		hoop.outer_radius = 2.92
		hoop.rings = 32
		hoop.ring_segments = 4
		_put(hoop, Vector3(-5.0, 1.75, 16.0 + 4.0 * float(k)), steel).rotation.x = PI * 0.5
	for x: float in [-2.55, 2.55]:
		for y: float in [2.1, 2.3, 2.45]:
			_box(Vector3(0.05, 0.05, 104.0), Vector3(-5.0 + x * (1.02 - 0.03 * (y - 2.1)), y, 66.0), dark)
	# ---- the hall
	_box(Vector3(0.4, 7.0, 54.0), Vector3(-8.6, 3.5, -13.0), tile)
	_box(Vector3(0.4, 7.0, 54.0), Vector3(9.2, 3.5, -13.0), tile)
	var vault := MeshInstance3D.new()
	var v: CylinderMesh = c.duplicate()
	v.top_radius = 9.0
	v.bottom_radius = 9.0
	v.height = 54.0
	v.radial_segments = 40
	vault.mesh = v
	vault.material_override = arch
	vault.rotation.x = PI * 0.5
	vault.scale = Vector3(1.0, 1.0, 0.42)
	vault.position = Vector3(0.3, 3.9, -13.0)
	add_child(vault)
	for k in 9:
		var rib := TorusMesh.new()
		rib.inner_radius = 8.62
		rib.outer_radius = 9.0
		rib.rings = 40
		rib.ring_segments = 4
		var r := _put(rib, Vector3(0.3, 3.9, 11.0 - 6.0 * float(k)), arch)
		r.rotation.x = PI * 0.5
		r.scale = Vector3(1.0, 1.6, 0.42)
		# And something for each end of it to stand on.
		for x: float in [-8.16, 8.76]:
			_box(Vector3(0.52, 0.30, 0.78), Vector3(x, 3.98, 11.0 - 6.0 * float(k)), dark)
			_box(Vector3(0.40, 0.18, 0.62), Vector3(x + 0.06 * signf(x), 3.76, 11.0 - 6.0 * float(k)), dark)
	# Either side of the tunnel mouth, and over it.
	_box(Vector3(0.7, 8.0, 0.6), Vector3(-8.2, 4.0, 14.2), tile)
	_box(Vector3(11.6, 8.0, 0.6), Vector3(3.5, 4.0, 14.2), tile)
	_box(Vector3(6.2, 3.4, 0.6), Vector3(-5.0, 6.2, 14.2), tile)
	# The far end: the train's tunnel is bricked up, the other side is the door.
	_box(Vector3(9.4, 8.0, 0.8), Vector3(-3.9, 4.0, -38.4), tile)
	_box(Vector3(4.0, 8.0, 0.8), Vector3(7.2, 4.0, -38.4), tile)
	_box(Vector3(4.6, 3.6, 0.8), Vector3(3.0, 6.9, -38.4), tile)
	# ---- floors
	_box(Vector3(6.4, 0.4, 156.0), Vector3(-5.4, -0.2, 40.0), rough)
	_box(Vector3(11.8, UP, 50.0), Vector3(3.3, UP * 0.5, -13.0), floor_mat)
	_box(Vector3(11.8, 0.4, 2.4), Vector3(3.3, -0.2, 13.0), rough)
	_box(Vector3(0.42, 0.02, 50.0), Vector3(-2.25, UP + 0.008, -13.0), yellow)
	_box(Vector3(0.14, 0.10, 50.0), Vector3(-2.60, UP - 0.05, -13.0), _mat(Color(0.5, 0.5, 0.5), 0.0, 0.7))
	var pool := PlaneMesh.new()
	pool.size = Vector2(17.6, 156.0)
	var water := _shader(WATER)
	_put(pool, Vector3(0.3, 0.11, 40.0), water)
	for x: float in [-5.75, -4.25]:
		_box(Vector3(0.08, 0.17, 156.0), Vector3(x, 0.07, 40.0), _mat(Color(0.35, 0.30, 0.26), 0.8, 0.3))
	# Steps up out of the track.
	for k in 5:
		_box(Vector3(0.36, 0.21 * float(k + 1), 3.2), Vector3(-4.22 + 0.34 * float(k), 0.105 * float(k + 1), 9.6), rough)
	# ---- columns
	for k in 7:
		var z: float = 8.0 - 6.0 * float(k)
		_box(Vector3(0.62, 6.6, 0.62), Vector3(1.3, 4.3, z), tile)
		_box(Vector3(0.78, 0.30, 0.78), Vector3(1.3, UP + 0.15, z), dark)
		_solid(Vector3(0.7, 6.0, 0.7), Vector3(1.3, 3.0, z))
	# ---- the train
	_train = _shader(TRAIN)
	for k in 2:
		var car := BoxMesh.new()
		car.size = Vector3(2.8, 2.9, 18.0)
		_put(car, Vector3(-5.15, 2.35, -5.2 - 18.7 * float(k)), _train)
		_box(Vector3(2.3, 0.35, 17.4), Vector3(-5.15, 3.95, -5.2 - 18.7 * float(k)), steel)
		_box(Vector3(2.4, 0.6, 17.0), Vector3(-5.15, 0.6, -5.2 - 18.7 * float(k)), dark)
	_box(Vector3(2.5, 1.0, 0.06), Vector3(-5.15, 2.75, 3.84), _mat(Color(0.01, 0.012, 0.015), 0.1, 0.06))
	_sign("4   BAY", Vector3(-5.15, 3.52, 3.84), 0.0, 0.0034, Color(1.0, 0.62, 0.2))
	# ---- signs
	for z: float in [2.0, -16.0, -31.0]:
		_box(Vector3(0.05, 0.42, 2.7), Vector3(9.0, 3.55, z), _mat(Color(0.02, 0.05, 0.10), 0.2, 0.3))
		_sign("UNDER THE BAY", Vector3(8.96, 3.55, z), -PI * 0.5, 0.0042, Color(0.85, 0.9, 0.95))
	_sign("FLOOD DOOR   KEEP CLEAR", DOOR + Vector3(-0.1, 4.35, 0.46), 0.0, 0.0034, Color(0.9, 0.62, 0.2))
	# ---- lamps, all of them out
	for b in BANKS.size():
		var m := _mat(Color(0.75, 0.80, 0.78), 0.0, 0.4)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.90, 0.74)
		m.emission_energy_multiplier = 0.0
		for x: float in [-1.4, 4.9]:
			for dz: float in [-2.6, 1.6]:
				_box(Vector3(0.34, 0.10, 2.5), Vector3(x, 5.6, BANKS[b] + dz), steel)
				_box(Vector3(0.20, 0.05, 2.4), Vector3(x, 5.53, BANKS[b] + dz), m)
		_tubes.append(m)
		_lights.append(_lamp(Vector3(2.2, 5.0, BANKS[b]), Color(1.0, 0.88, 0.70), 0.0, 13.0))
	# What there is until then: work lights in the tunnel, a red one over the door.
	for k in WAY.size():
		var z: float = WAY[k]
		var m := _glow(Color(0.45, 0.85, 1.0), 0.0)
		_box(Vector3(0.10, 0.16, 0.26), Vector3(-7.62, 2.6, z), m)
		_way.append([m, _lamp(Vector3(-7.0, 2.6, z), Color(0.45, 0.80, 1.0), 0.0, 9.5), false])
	# Everybody else. Both sides of the running tunnel, and on into the station.
	var beds := Beds.new()
	add_child(beds)
	for x: float in [-7.0, -3.0]:
		beds.racks(x, 90.0, 20.0)
		_solid(Vector3(0.86, 2.4, 70.0), Vector3(x, 1.2, 55.0))
	beds.racks(8.52, -12.4, -35.4, UP)
	_solid(Vector3(0.86, 2.4, 23.0), Vector3(8.52, UP + 1.2, -23.9))
	_box(Vector3(0.5, 0.10, 0.10), DOOR + Vector3(0, 4.02, 0.50), _glow(Color(1.0, 0.08, 0.03), 4.0))
	_red = _lamp(DOOR + Vector3(0, 3.6, 1.2), Color(1.0, 0.12, 0.05), 1.3, 7.0)
	_build_camp()
	_build_door(steel, dark, yellow)
	# ---- what you can stand on and what you cannot walk through
	_solid(Vector3(20.0, 1.0, 160.0), Vector3(0, -0.5, 40.0))
	_solid(Vector3(11.8, UP, 50.0), Vector3(3.3, UP * 0.5, -13.0))
	var ramp := _solid(Vector3(2.15, 0.2, 3.2), Vector3(-3.56, 0.44, 9.6))
	ramp.rotation.z = atan2(UP, 1.8)
	_solid(Vector3(1.0, 9.0, 110.0), Vector3(-8.1 - 0.5, 4.5, 65.0))
	_solid(Vector3(1.0, 9.0, 105.0), Vector3(-2.35 + 0.5, 4.5, 66.8))
	_solid(Vector3(8.0, 9.0, 1.0), Vector3(-5.0, 4.5, 116.0))
	_solid(Vector3(1.0, 9.0, 60.0), Vector3(-8.9, 4.5, -13.0))
	_solid(Vector3(1.0, 9.0, 60.0), Vector3(9.5, 4.5, -13.0))
	_solid(Vector3(11.6, 9.0, 1.0), Vector3(3.6, 4.5, 14.6))
	_solid(Vector3(9.4, 9.0, 1.0), Vector3(-3.9, 4.5, -38.5))
	_solid(Vector3(4.0, 9.0, 1.0), Vector3(7.4, 4.5, -38.5))
	_solid(Vector3(3.0, 4.15, 37.0), Vector3(-5.15, 2.075, -14.5)) # as high as it looks: what is on the roof can be shot at
	_solid(Vector3(20.0, 1.0, 60.0), Vector3(0, 8.0, -13.0))
	_door_wall = _solid(Vector3(4.8, 6.0, 0.8), DOOR + Vector3(0, 3.0, -0.2))
	_dust()


func _air() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.003, 0.005, 0.006)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.36, 0.52, 0.60)
	e.ambient_light_energy = 1.05
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.75
	e.glow_enabled = true
	e.glow_intensity = 0.26
	e.glow_hdr_threshold = 1.1
	e.ssao_enabled = true
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.0
	e.fog_enabled = true
	e.fog_light_color = Color(0.016, 0.028, 0.032)
	e.fog_density = 0.0055
	# Damp air, not smoke: at the usual thickness every lamp in here was a wall of sand.
	e.volumetric_fog_density = 0.0035
	e.volumetric_fog_albedo = Color(0.75, 0.86, 0.92)
	e.volumetric_fog_ambient_inject = 0.0
	e.volumetric_fog_length = 48.0
	Look.dress(e, &"under")
	Room.light(e, [[Vector3(0, 1, 0), Vector2(0.10, 2.4), Color(0.70, 0.88, 1.0), 1.4], [Vector3(-1, 0.2, 0.2), Vector2(1.4, 0.10), Color(0.45, 0.78, 1.0), 1.0],
		[Vector3(0.0, 0.16, 1), Vector2(0.16, 0.05), Color(0.62, 0.86, 1.0), 0.36], [Vector3(0.0, 0.16, -1), Vector2(0.16, 0.05), Color(0.62, 0.86, 1.0), 0.36]], 0.22)
	return e


## Hers, from when she was six: squares, wool, and washed too often.
const HERS: String = """
shader_type spatial;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 g = lp.xz / 0.115;
	float k = mod(floor(g.x) * 2.0 + floor(g.y) * 3.0, 5.0);
	vec3 c = k < 1.0 ? vec3(0.55, 0.12, 0.10) : k < 2.0 ? vec3(0.62, 0.45, 0.14) : k < 3.0 ? vec3(0.12, 0.28, 0.42) : k < 4.0 ? vec3(0.55, 0.50, 0.42) : vec3(0.16, 0.34, 0.20);
	vec2 e = abs(fract(g) - 0.5);
	c = mix(c, vec3(0.62, 0.58, 0.50), smoothstep(0.44, 0.48, max(e.x, e.y)));
	ALBEDO = c * (0.82 + 0.18 * sin(lp.x * 900.0) * sin(lp.z * 900.0));
	ROUGHNESS = 1.0; SPECULAR = 0.1;
}"""

## Boxes, blankets, and a few lanterns to sit round.
func _build_camp() -> void:
	const M: String = "res://city/real/models/"
	for s: Array in [["trashbag", Vector3(8.2, UP, 4.6), 0.0], ["trashbag", Vector3(7.7, UP, 5.2), 1.7], ["metal_trash_can", Vector3(8.3, UP, 7.2), 0.0],
			["utility_box_02", Vector3(8.6, UP, -11.0), -PI * 0.5]]:
		var dir: String = M + s[0]
		for f in DirAccess.get_files_at(dir):
			var n: String = f.trim_suffix(".import").trim_suffix(".remap")
			if n.get_extension() in ["gltf", "glb"]:
				var p := (load(dir + "/" + n) as PackedScene).instantiate() as Node3D
				p.position = s[1]
				p.rotation.y = s[2]
				add_child(p)
				break
	# Somebody has been looking after them. Every blanket the same, every case
	# the same, and the same distance between them.
	var cloth := _mat(Color(0.40, 0.42, 0.42), 0.0, 1.0)
	var fold := _mat(Color(0.52, 0.54, 0.54), 0.0, 1.0)
	for k in 12:
		var at := Vector3(5.4 + 1.5 * float(k % 2), UP + 0.03, -9.0 - 2.4 * float(k / 2))
		_box(Vector3(0.80, 0.06, 1.8), at, cloth)
		_box(Vector3(0.62, 0.09, 0.36), at + Vector3(0, 0.07, -0.62), fold)
		if k == 0:
			# One of them has something old on it.
			_box(Vector3(0.70, 0.05, 0.62), at + Vector3(0.02, 0.055, 0.30), _shader(HERS), Vector3(0, 0.12, 0))
		# The ones who got up left these behind.
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.086
		hoop.outer_radius = 0.094
		hoop.ring_segments = 6
		_put(hoop, at + Vector3(0.0, 0.125, -0.62), _glow(GOLD, 1.5)).scale = Vector3(0.95, 2.4, 1.2)
	var pack := _shader(CASE)
	pack.set_shader_parameter(&"half_size", Vector3(0.31, 0.17, 0.27))
	var tape := _glow(Color(1.0, 0.12, 0.05), 0.9)
	for k in 24:
		var at := Vector3(8.45, UP + 0.18 + 0.38 * float(k / 8), -6.2 + 0.62 * float(k % 8) + 0.0)
		_box(Vector3(0.62, 0.34, 0.54), at, pack)
		_box(Vector3(0.01, 0.03, 0.30), at + Vector3(-0.315, 0.05, 0), tape)
	# One hung on the first column, so there are faces.
	_box(Vector3(0.05, 0.05, 0.42), Vector3(1.3, UP + 2.35, 7.5), _mat(Color(0.05, 0.05, 0.05), 0.5, 0.5))
	_box(Vector3(0.14, 0.24, 0.14), Vector3(1.3, UP + 2.16, 7.34), _glow(Color(1.0, 0.66, 0.32), 3.4))
	_lamp(Vector3(1.1, UP + 2.0, 7.0), Color(1.0, 0.72, 0.44), 3.6, 9.5)
	_lamp(Vector3(-2.0, UP + 1.6, 1.2), Color(1.0, 0.62, 0.30), 1.6, 6.0)
	for at: Vector3 in [Vector3(4.6, UP, -3.4), Vector3(6.2, UP, -13.5), Vector3(5.4, UP, -25.0)]:
		_box(Vector3(0.20, 0.05, 0.20), at + Vector3(0, 0.03, 0), _mat(Color(0.05, 0.05, 0.05), 0.5, 0.5))
		_box(Vector3(0.13, 0.22, 0.13), at + Vector3(0, 0.17, 0), _glow(Color(1.0, 0.62, 0.28), 3.2))
		_box(Vector3(0.18, 0.04, 0.18), at + Vector3(0, 0.30, 0), _mat(Color(0.05, 0.05, 0.05), 0.5, 0.5))
		_lamp(at + Vector3(0, 0.9, 0), Color(1.0, 0.66, 0.36), 3.4, 8.5)


func _build_door(steel: Material, dark: Material, yellow: Material) -> void:
	# Cast, painted once, and shut by the bay's side of things.
	var plate := Real.solid("concrete_wall_008", Color(0.46, 0.50, 0.52), 1.7, false).duplicate() as StandardMaterial3D
	plate.metallic = 0.55
	plate.roughness = 0.62
	plate.normal_scale = 0.6
	var warn := _shader("""
shader_type spatial;
varying vec3 lp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
// In whole numbers, or two squares side by side do not agree about the corner they share.
float hi(ivec2 q) { uint k = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; k = (k ^ (k >> 16u)) * 2654435769u; k ^= k >> 15u; return float(k & 0xffffffu) / 16777215.0; }
float n2(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	ivec2 q = ivec2(i);
	return mix(mix(hi(q), hi(q + ivec2(1, 0)), f.x), mix(hi(q + ivec2(0, 1)), hi(q + ivec2(1, 1)), f.x), f.y); }
void vertex() { lp = VERTEX; }
void fragment() {
	float s = step(0.5, fract((lp.x + lp.y) * 3.2));
	float chip = smoothstep(0.62, 0.70, n2(lp.xy * 21.0) * 0.6 + n2(lp.xy * 6.0) * 0.4);
	vec3 c = mix(vec3(0.045), vec3(0.60, 0.38, 0.04), s) * (0.65 + 0.5 * n2(lp.xy * 5.0));
	ALBEDO = mix(c, vec3(0.13, 0.12, 0.11), chip);
	ROUGHNESS = 0.6; METALLIC = 0.2;
}""")
	for x: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.position = DOOR + Vector3(x * 1.06, 0, 0.28)
		add_child(leaf)
		_box(Vector3(2.1, 3.9, 0.30), Vector3(0, 1.95, 0), plate, Vector3.ZERO, leaf)
		for y: float in [0.35, 1.35, 2.35, 3.35]:
			_box(Vector3(1.9, 0.16, 0.12), Vector3(0, y, 0.20), steel, Vector3.ZERO, leaf)
		for y: float in [0.85, 2.85]:
			for q: float in [-0.75, 0.0, 0.75]:
				_box(Vector3(0.10, 0.10, 0.06), Vector3(q, y, 0.17), dark, Vector3.ZERO, leaf)
		_box(Vector3(0.24, 3.8, 0.05), Vector3(-x * 0.92, 1.95, 0.17), warn, Vector3.ZERO, leaf)
		_box(Vector3(0.10, 0.9, 0.10), Vector3(-x * 0.62, 1.35, 0.30), yellow, Vector3.ZERO, leaf)
		_bulkhead.append(leaf)
	_box(Vector3(9.0, 0.14, 0.22), DOOR + Vector3(0, 4.0, 0.36), steel)
	# Behind it.
	for x: float in [-1.0, 1.0]:
		_box(Vector3(0.4, 4.6, 9.0), DOOR + Vector3(x * 2.3, 2.0, -5.0), dark)
	_box(Vector3(5.0, 0.4, 9.0), DOOR + Vector3(0, 4.2, -5.0), dark)
	_box(Vector3(4.6, 0.4, 9.0), DOOR + Vector3(0, -0.2, -5.0), dark)
	_solid(Vector3(4.6, 1.0, 10.0), DOOR + Vector3(0, -0.5, -5.0))
	for x: float in [-1.0, 1.0]:
		_solid(Vector3(0.6, 5.0, 10.0), DOOR + Vector3(x * 2.4, 2.5, -5.0))
	var hot := _glow(Color(1.0, 0.09, 0.03), 3.6)
	for k in 3:
		var z: float = -2.6 - 3.2 * float(k)
		for x: float in [-2.06, 2.06]:
			_box(Vector3(0.05, 3.9, 0.07), DOOR + Vector3(x, 1.98, z), hot)
		_box(Vector3(4.1, 0.05, 0.07), DOOR + Vector3(0, 3.95, z), hot)
	# And then there are no walls. under/vault.gd


## One bank after another, away from you, with a catch in each.
const WAY: Array[float] = [108.0, 95.0, 82.0, 69.0, 56.0, 43.0, 30.0, 19.0]
var _way: Array = [] ## [lens, lamp, is it on]

## The next lamp along comes on when he is near enough to want it.
func lead(z: float) -> bool:
	for k in WAY.size():
		if not _way[k][2] and z - WAY[k] < 21.0:
			_way[k][2] = true
			var tw := create_tween()
			for v: float in [1.0, 0.1, 0.8, 0.3, 1.0]:
				tw.tween_callback(func() -> void:
					(_way[k][0] as StandardMaterial3D).emission_energy_multiplier = 3.0 * v
					(_way[k][1] as OmniLight3D).light_energy = 3.6 * v)
				tw.tween_interval(0.06)
			return true
	return false


var _power: Array[Tween] = []

func _surge() -> Tween:
	var tw := create_tween()
	_power.append(tw)
	return tw


func _cut_power() -> void:
	for tw in _power:
		tw.kill()
	_power.clear()


func light_banks(from: int, to: int) -> void:
	_cut_power()
	for b in range(from, to):
		var tw := _surge()
		tw.tween_interval(0.34 * float(b - from))
		for s: Array in [[0.7, 0.05], [0.1, 0.09], [1.0, 0.06], [0.35, 0.12], [1.0, 0.5]]:
			tw.tween_method(func(f: float) -> void:
				(_tubes[b] as StandardMaterial3D).emission_energy_multiplier = 3.4 * f
				_lights[b].light_energy = 3.0 * f, _lights[b].light_energy / 3.0, s[0], s[1])
	var lit: float = float(to) / float(BANKS.size())
	_surge().tween_property(environment, ^"ambient_light_energy", 1.05 + 0.25 * lit, 2.0)
	_surge().tween_property(environment, ^"ambient_light_color", Color(0.36, 0.52, 0.60).lerp(Color(0.72, 0.68, 0.60), lit), 2.0)
	_surge().tween_method(func(f: float) -> void: _train.set_shader_parameter(&"power", f), 0.0 if from == 0 else lit * 0.5, lit, 1.6)


## And off again, from the far end towards you.
func dark(secs: float = 1.6) -> void:
	_cut_power()
	for b in BANKS.size():
		var tw := _surge()
		tw.tween_interval(secs * (1.0 - float(b + 1) / float(BANKS.size())))
		for v: float in [0.0, 0.5, 0.0]:
			tw.tween_callback(func() -> void:
				(_tubes[b] as StandardMaterial3D).emission_energy_multiplier = 3.4 * v if _lights[b].light_energy > 0.0 or v == 0.0 else 0.0
				_lights[b].light_energy = 3.0 * v if _lights[b].light_energy > 0.0 or v == 0.0 else 0.0)
			tw.tween_interval(0.05)
	var t2 := _surge().set_parallel()
	t2.tween_property(environment, ^"ambient_light_energy", 0.80, secs)
	t2.tween_property(environment, ^"ambient_light_color", Color(0.30, 0.48, 0.62), secs)
	t2.tween_method(func(f: float) -> void: _train.set_shader_parameter(&"power", f), 0.4, 0.0, secs)


## The shape of the place, as she carries it.
func think(at: Vector3, secs: float = 4.6) -> void:
	for m in _walls:
		m.set_shader_parameter(&"from", to_global(at))
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		for m in _walls:
			m.set_shader_parameter(&"scan", f), 0.3, 58.0, secs).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		for m in _walls:
			m.set_shader_parameter(&"scan", -1.0))


## 0 shut, 1 all the way.
func part(f: float) -> void:
	_bulkhead[0].position.x = DOOR.x - 1.06 - 2.0 * f
	_bulkhead[1].position.x = DOOR.x + 1.06 + 2.0 * f
	_red.light_energy = 1.3 + 4.0 * f
	_red.position = DOOR + Vector3(0, 2.4, 1.2 - 3.0 * f)


func leaf(k: int) -> Node3D:
	return _bulkhead[k]


func unblock() -> void:
	_door_wall.position.y = -40.0


func _dust() -> void:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.visibility_aabb = AABB(Vector3(-12, -6, -34), Vector3(24, 12, 68))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8, 2.4, 26)
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.03
	pm.initial_velocity_max = 0.12
	pm.spread = 180.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.012)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.9, 0.85, 0.75, 0.35)
	q.material = m
	p.draw_pass_1 = q
	p.position = Vector3(0, 3.2, -12)
	add_child(p)


# ---------------------------------------------------------------- bits
func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Real.shader(code)
	return m


func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if rough > 0.1 and rough < 0.9:
		Room.wear(m, 0.8)
	return m


func _glow(c: Color, e: float) -> StandardMaterial3D:
	var m := _mat(c, 0.0, 0.5)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


func _lamp(at: Vector3, c: Color, e: float, far: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = far
	l.position = at
	add_child(l)
	return l


func _put(m: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	add_child(mi)
	return mi


func _box(size: Vector3, at: Vector3, mat: Material, turn: Vector3 = Vector3.ZERO, to: Node3D = self) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	mi.rotation = turn
	to.add_child(mi)
	return mi


func _solid(size: Vector3, at: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	b.position = at
	add_child(b)
	return b


func _sign(t: String, at: Vector3, yaw: float, px: float, c: Color) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = ThinBar.lettering()
	l.font_size = 72
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = c
	l.position = at
	l.rotation.y = yaw
	add_child(l)
