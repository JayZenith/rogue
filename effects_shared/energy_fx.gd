extends RefCounted
## Procedural energy / fire shaders shared by boss attacks and player FX.
## All additive + unshaded, cheap enough for integrated GPUs.

const SHOCK_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.5, 0.15);
uniform float intensity = 4.0;
uniform float fade = 1.0;
uniform float edge_power = 2.6;
uniform float noise_scale = 3.0;
uniform float scroll = 1.5;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

varying vec3 lp;
void vertex() { lp = VERTEX; }

void fragment() {
	float ndv = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - ndv, edge_power);
	vec3 q = lp * noise_scale + vec3(0.0, -TIME * scroll, TIME * 0.4);
	float n = noise(q) * 0.6 + noise(q * 2.3) * 0.4;
	float streak = smoothstep(0.35, 0.85, n);
	float a = (rim * (0.45 + 0.9 * streak) + streak * 0.08) * fade;
	vec3 c = mix(color, vec3(1.0, 0.95, 0.85), rim * rim * 0.6);
	ALBEDO = c * intensity * a;
}
"""

const FIREBALL_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.8);
uniform vec3 mid : source_color = vec3(1.0, 0.5, 0.12);
uniform vec3 cool : source_color = vec3(0.6, 0.06, 0.02);
uniform float intensity = 5.0;
uniform float fade = 1.0;
uniform float turbulence = 2.2;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

varying vec3 lp;
void vertex() { lp = VERTEX; }

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 q = lp * turbulence + vec3(0.0, -TIME * 2.2, 0.0);
	float n = noise(q) * 0.5 + noise(q * 2.1 + 3.1) * 0.3 + noise(q * 4.3) * 0.2;
	float heat = clamp(ndv * 1.1 + (n - 0.5) * 0.9, 0.0, 1.0);
	vec3 c = mix(cool, mid, smoothstep(0.1, 0.55, heat));
	c = mix(c, hot, smoothstep(0.55, 0.95, heat));
	float a = smoothstep(0.05, 0.4, heat) * fade;
	ALBEDO = c * intensity * a;
}
"""

const GROUND_RING_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.5, 0.15);
uniform float intensity = 4.0;
uniform float fade = 1.0;
uniform float ring_pos = 0.5; // 0..1 radius fraction of the quad
uniform float ring_width = 0.06;
uniform float fill = 0.25; // inner wash behind the front

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float n = noise(vec2(ang * 6.0, r * 8.0 - TIME * 3.0));
	float d = abs(r - ring_pos) / ring_width;
	float ring = exp(-d * d) * (0.7 + 0.6 * n);
	float wash = smoothstep(ring_pos, 0.0, r) * fill * (0.5 + n * 0.5) * step(r, ring_pos);
	float a = (ring + wash) * fade * step(r, 1.0);
	vec3 c = mix(color, vec3(1.0, 0.95, 0.85), clamp(ring * 0.5, 0.0, 1.0));
	ALBEDO = c * intensity * a;
}
"""

const BEAM_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.15, 0.05);
uniform float intensity = 6.0;
uniform float fade = 1.0;
uniform float flow = 8.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float ndv = abs(dot(NORMAL, VIEW));
	// Bright white core where the cylinder faces the camera, coloured falloff at the edges.
	float core = pow(ndv, 4.0);
	float body = pow(ndv, 1.2);
	float n = noise(vec2(UV.x * 6.0, UV.y * 40.0 - TIME * flow));
	vec3 c = color * body * (0.7 + 0.6 * n) + vec3(1.0, 0.92, 0.85) * core * 1.4;
	ALBEDO = c * intensity * fade;
}
"""

## Swirling plasma orb (charge shot): fresnel shell + spiralling bands.
const ORB_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color_a : source_color = vec3(0.3, 0.8, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.6, 0.18);
uniform float charge = 0.0; // 0..1 shifts colour + speed
uniform float intensity = 4.0;
uniform float fade = 1.0;

varying vec3 lp;
void vertex() { lp = VERTEX; }

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.0);
	vec3 p = normalize(lp);
	float ang = atan(p.z, p.x);
	float speed = 3.0 + charge * 9.0;
	float bands = 0.5 + 0.5 * sin(ang * 3.0 + p.y * 7.0 - TIME * speed);
	bands = pow(bands, 3.0);
	vec3 col = mix(color_a, color_b, charge);
	vec3 c = col * (rim * 1.2 + bands * 0.6) + vec3(1.0) * pow(ndv, 8.0) * (0.25 + 0.35 * charge);
	ALBEDO = c * intensity * fade;
}
"""

## A hard star of light that always faces you: muzzles and impacts.
const FLARE_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.3, 0.62, 1.0);
uniform float intensity = 3.0;
uniform float fade = 1.0;
uniform float seed = 0.0;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001) + seed;
	// Uneven points, never the same twice.
	float spike = pow(abs(cos(a * 2.5 + sin(a * 2.0 + seed))), 14.0) * (0.55 + 0.45 * sin(a * 3.0 + seed * 7.0));
	float edge = clamp(1.0 - r, 0.0, 1.0);
	float core = exp(-r * r * 34.0);
	float rays = exp(-r * 6.0) * spike * edge * 1.6;
	float glow = exp(-r * 5.0) * edge * edge * 0.30;
	ALBEDO = (color * (rays + glow + core) + vec3(1.0) * core * 0.9) * intensity * fade;
}
"""

## A tongue of light along +V.
const JET_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.3, 0.62, 1.0);
uniform float intensity = 3.0;
uniform float fade = 1.0;
uniform float seed = 0.0;

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float across = abs(UV.x * 2.0 - 1.0);
	float wide = mix(0.75, 0.10, along) * (0.85 + 0.15 * sin(along * 23.0 + seed));
	float body = clamp(1.0 - across / wide, 0.0, 1.0);
	float a = body * body * (1.0 - along) * smoothstep(0.0, 0.06, along);
	ALBEDO = (color + vec3(1.0) * body * body * (1.0 - along) * 0.7) * a * intensity * fade;
}
"""

static var _cache: Dictionary = {}


static func material(code_name: StringName, params: Dictionary = {}) -> ShaderMaterial:
	var sh: Shader = _cache.get(code_name)
	if sh == null:
		sh = Shader.new()
		match code_name:
			&"shock": sh.code = SHOCK_SHADER
			&"fireball": sh.code = FIREBALL_SHADER
			&"ground_ring": sh.code = GROUND_RING_SHADER
			&"beam": sh.code = BEAM_SHADER
			&"orb": sh.code = ORB_SHADER
			&"flare": sh.code = FLARE_SHADER
			&"jet": sh.code = JET_SHADER
		_cache[code_name] = sh
	var mat := ShaderMaterial.new()
	mat.shader = sh
	for k in params:
		mat.set_shader_parameter(StringName(k), params[k])
	return mat


## Radial scorch texture for floor decals (generated once).
static func scorch_texture() -> Texture2D:
	var tex: Texture2D = _cache.get(&"scorch_tex")
	if tex != null:
		return tex
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	for y in size:
		for x in size:
			var p := Vector2(x, y) / float(size) * 2.0 - Vector2.ONE
			var r := p.length()
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - r) * 1.6 + (n - 0.5) * 0.9, 0.0, 1.0)
			a = a * a
			# Radial cracks/streaks.
			var ang := atan2(p.y, p.x)
			var streak := pow(absf(sin(ang * 13.0 + n * 4.0)), 18.0) * clampf(1.2 - r, 0.0, 1.0)
			a = clampf(a + streak * 0.6, 0.0, 0.95)
			var c := 0.02 + 0.05 * n
			img.set_pixel(x, y, Color(c, c * 0.9, c * 0.85, a))
	tex = ImageTexture.create_from_image(img)
	_cache[&"scorch_tex"] = tex
	return tex
