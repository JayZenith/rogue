extends RefCounted
## Shared materials, shaders and palettes for the metropolitan downtown sector.
##
## Everything here is static + cached so the whole city (arena dressing, rogue
## data center, destructible towers, background skyline, humans, debris, FX)
## reuses a small set of StandardMaterial3D / ShaderMaterial resources and
## stays friendly to integrated GPUs (Iris Xe): batched MultiMesh backdrop,
## shared materials, few lights.

# ---------------------------------------------------------------------------
# Facade shader (procedural windows in world space, works on MeshInstance3D
# and MultiMeshInstance3D boxes alike, so background skyline batches cost a
# single draw call per palette).
# ---------------------------------------------------------------------------
const FACADE_SHADER_CODE: String = """
shader_type spatial;

uniform vec3 wall_color : source_color = vec3(0.62, 0.58, 0.52);
uniform vec3 wall_color_b : source_color = vec3(0.5, 0.46, 0.42);
uniform vec3 trim_color : source_color = vec3(0.24, 0.24, 0.27);
uniform vec3 glass_color : source_color = vec3(0.22, 0.4, 0.56);
uniform vec3 glass_warm : source_color = vec3(1.0, 0.82, 0.55);
uniform float win_w = 2.4;
uniform float floor_h = 3.4;
uniform float lit_amount = 0.14;
uniform float seed = 0.0;
uniform float storefront = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	wpos = wp.xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	if (abs(n.y) > 0.5) {
		float rn = hash21(floor(wpos.xz * 0.55));
		ALBEDO = trim_color * (0.44 + 0.14 * rn);
		ROUGHNESS = 0.94;
		METALLIC = 0.0;
		SPECULAR = 0.2;
	} else {
		bool xface = abs(n.x) > 0.5;
		float u = xface ? wpos.z : wpos.x;
		float y = wpos.y;
		float face = xface ? (n.x > 0.0 ? 1.37 : 2.71) : (n.z > 0.0 ? 4.13 : 5.57);
		vec2 g = vec2(u / win_w + face + seed, y / floor_h);
		vec2 cell = floor(g);
		vec2 f = fract(g);
		// Window opening inside each structural bay.
		float mx = smoothstep(0.10, 0.15, f.x) * (1.0 - smoothstep(0.85, 0.90, f.x));
		float my = smoothstep(0.20, 0.25, f.y) * (1.0 - smoothstep(0.80, 0.85, f.y));
		float win = mx * my;
		float mull = 1.0 - (1.0 - smoothstep(0.0, 0.03, abs(f.x - 0.5))) * 0.65;
		win *= mull;
		float rnd = hash21(cell + vec2(face * 3.1, 7.0));
		float lit = step(1.0 - lit_amount, rnd);
		// Sky reflection gradient inside the glass (bright reflective by day).
		vec3 glass = mix(glass_color * 0.6, glass_color * 1.1 + vec3(0.1, 0.12, 0.14), smoothstep(0.15, 0.9, f.y));
		glass = mix(glass, glass_warm, lit * 0.7);
		float block_v = hash21(vec2(face * 1.7, floor(cell.y / 4.0) + seed * 3.0));
		vec3 wall = mix(wall_color, wall_color_b, block_v * 0.55);
		float slab = smoothstep(0.075, 0.0, abs(f.y - 0.055));
		wall *= 1.0 + 0.16 * slab;
		vec3 col = mix(wall, glass, win);
		float rough = mix(0.88, 0.14, win);
		float metal = mix(0.02, 0.5, win);
		float emis = 0.0;
		// Street-level storefront glazing on the lowest bay(s).
		if (storefront > 0.5 && y < 4.4) {
			float sy = fract(y / 4.4);
			float sx = smoothstep(0.04, 0.07, f.x) * (1.0 - smoothstep(0.93, 0.96, f.x));
			float sz = smoothstep(0.07, 0.11, sy) * (1.0 - smoothstep(0.80, 0.88, sy));
			float shop = sx * sz;
			vec3 interior = mix(trim_color * 0.55, glass_color * 0.42, 0.55) + glass_warm * 0.16 * step(0.55, rnd);
			col = mix(trim_color * 0.80, interior, shop);
			rough = mix(0.82, 0.18, shop);
			metal = mix(0.05, 0.35, shop);
			emis = shop * 0.35;
		}
		ALBEDO = col;
		ROUGHNESS = rough;
		METALLIC = metal;
		SPECULAR = mix(0.35, 0.7, win);
		EMISSION = glass_warm * (lit * win * 0.10 + emis * 0.06) + glass_color * win * 0.03;
	}
}
"""

# ---------------------------------------------------------------------------
# Chain-link quarantine fence (alpha diamond lattice; UV 0..1 across a panel).
# ---------------------------------------------------------------------------
const FENCE_SHADER_CODE: String = """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.62, 0.68, 0.77);
uniform vec2 tile = vec2(13.0, 18.0);

void fragment() {
	vec2 p = UV * tile;
	float a = abs(fract((p.x + p.y) * 0.5) - 0.5);
	float b = abs(fract((p.x - p.y) * 0.5) - 0.5);
	float wire = 1.0 - smoothstep(0.04, 0.095, min(a, b));
	// Top / bottom rail bars baked into the panel edges.
	float rail = step(UV.y, 0.035) + step(0.965, UV.y);
	rail = clamp(rail, 0.0, 1.0);
	float m = clamp(wire + rail, 0.0, 1.0);
	ALBEDO = tint * (0.70 + 0.30 * m);
	EMISSION = tint * (wire * 0.10 + rail * 0.04);
	ROUGHNESS = 0.45;
	METALLIC = 0.55;
	ALPHA = clamp(0.10 + 0.82 * m, 0.0, 1.0);
}
"""

# ---------------------------------------------------------------------------
# Rogue data-center server rack fronts: LED bays + vent slots.
# ---------------------------------------------------------------------------
const RACK_SHADER_CODE: String = """
shader_type spatial;

uniform vec3 led_a : source_color = vec3(1.0, 0.16, 0.2);
uniform vec3 led_b : source_color = vec3(1.0, 0.62, 0.18);
uniform vec3 led_c : source_color = vec3(0.85, 0.92, 1.0);
uniform vec3 led_d : source_color = vec3(0.3, 1.0, 0.6);
uniform vec2 cells = vec2(7.0, 11.0);
uniform float body_shade = 0.06;
uniform float glow = 2.2;
uniform vec2 uv_scroll = vec2(0.0, 0.0);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 g = (UV + uv_scroll) * cells;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float tick = floor(TIME * 1.6 + hash21(cell + 3.0) * 9.0);
	float h = hash21(cell + vec2(tick * 0.37, 3.0));
	float h2 = hash21(cell * 1.7 + 11.0);
	vec2 q = f - vec2(0.5, 0.45);
	float dot_l = 1.0 - smoothstep(0.08, 0.2, abs(q.x) * 1.5 + abs(q.y) * 2.3);
	float on = step(0.36, h);
	vec3 led = h2 < 0.44 ? led_a : (h2 < 0.72 ? led_b : (h2 < 0.9 ? led_c : led_d));
	vec3 body = vec3(body_shade) * (0.75 + 0.5 * step(0.5, f.y));
	vec3 col = mix(body, led, dot_l * on);
	ALBEDO = col;
	EMISSION = led * dot_l * on * glow;
	ROUGHNESS = 0.5;
	METALLIC = 0.3;
}
"""

# ---------------------------------------------------------------------------
# Palettes caches
# ---------------------------------------------------------------------------
static var _std_mats: Dictionary = {}
static var _facade_mats: Dictionary = {}
static var _rack_mats: Dictionary = {}
static var _soft_mats: Dictionary = {}
static var _fence_mat: ShaderMaterial = null
static var _shader_cache: Dictionary = {}

const FACADE_PALETTES: Array[Dictionary] = [
	{   # 0 - warm limestone office tower
		"wall": Color(0.83, 0.77, 0.65), "wall_b": Color(0.72, 0.65, 0.54),
		"trim": Color(0.45, 0.4, 0.34), "glass": Color(0.42, 0.6, 0.8),
		"warm": Color(1.0, 0.88, 0.66), "win_w": 2.4, "floor_h": 3.4, "lit": 0.035, "seed": 0.0, "store": 1.0,
	},
	{   # 1 - blue glass curtain-wall
		"wall": Color(0.5, 0.63, 0.79), "wall_b": Color(0.41, 0.54, 0.71),
		"trim": Color(0.3, 0.38, 0.5), "glass": Color(0.44, 0.68, 0.9),
		"warm": Color(1.0, 0.9, 0.7), "win_w": 1.8, "floor_h": 3.6, "lit": 0.03, "seed": 0.37, "store": 1.0,
	},
	{   # 2 - grey concrete + dark glass
		"wall": Color(0.75, 0.75, 0.76), "wall_b": Color(0.62, 0.63, 0.67),
		"trim": Color(0.36, 0.37, 0.41), "glass": Color(0.36, 0.54, 0.74),
		"warm": Color(1.0, 0.88, 0.64), "win_w": 2.2, "floor_h": 3.3, "lit": 0.03, "seed": 0.61, "store": 1.0,
	},
	{   # 3 - red-brown brick / brownstone
		"wall": Color(0.72, 0.44, 0.34), "wall_b": Color(0.6, 0.36, 0.28),
		"trim": Color(0.46, 0.36, 0.3), "glass": Color(0.38, 0.55, 0.74),
		"warm": Color(1.0, 0.88, 0.64), "win_w": 2.0, "floor_h": 3.2, "lit": 0.035, "seed": 0.83, "store": 1.0,
	},
	{   # 4 - teal-green financial glass
		"wall": Color(0.54, 0.71, 0.7), "wall_b": Color(0.44, 0.6, 0.61),
		"trim": Color(0.32, 0.42, 0.45), "glass": Color(0.42, 0.7, 0.8),
		"warm": Color(1.0, 0.9, 0.68), "win_w": 2.0, "floor_h": 3.5, "lit": 0.028, "seed": 1.31, "store": 1.0,
	},
	{   # 5 - distant skyline haze (cool blue)
		"wall": Color(0.6, 0.71, 0.86), "wall_b": Color(0.52, 0.64, 0.81),
		"trim": Color(0.5, 0.6, 0.76), "glass": Color(0.5, 0.67, 0.87),
		"warm": Color(0.9, 0.88, 0.84), "win_w": 3.2, "floor_h": 4.2, "lit": 0.015, "seed": 1.77, "store": 0.0,
	},
	{   # 6 - distant skyline haze (warm pale)
		"wall": Color(0.77, 0.8, 0.85), "wall_b": Color(0.66, 0.7, 0.79),
		"trim": Color(0.62, 0.67, 0.76), "glass": Color(0.56, 0.7, 0.86),
		"warm": Color(0.92, 0.88, 0.82), "win_w": 3.6, "floor_h": 4.6, "lit": 0.012, "seed": 2.11, "store": 0.0,
	},
]


static func _shader(code_key: String) -> Shader:
	if _shader_cache.has(code_key):
		return _shader_cache[code_key]
	var sh := Shader.new()
	match code_key:
		"facade":
			sh.code = FACADE_SHADER_CODE
		"fence":
			sh.code = FENCE_SHADER_CODE
		"rack":
			sh.code = RACK_SHADER_CODE
	_shader_cache[code_key] = sh
	return sh


## Cached StandardMaterial3D (shared by every caller passing the same params).
static func col(albedo: Color, metallic: float = 0.0, roughness: float = 0.85, emission: Color = Color(0.0, 0.0, 0.0), energy: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	var key: String = "%s|%.2f|%.2f|%s|%.2f|%s" % [albedo.to_html(false), metallic, roughness, emission.to_html(false), energy, str(unshaded)]
	var existing: Variant = _std_mats.get(key)
	if existing != null:
		return existing as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_std_mats[key] = m
	return m


## Emissive accent material (albedo darkened, glowing emission colour).
static func glow(color: Color, energy: float = 2.2) -> StandardMaterial3D:
	return col(color.darkened(0.35), 0.1, 0.4, color, energy)


## Procedural window-grid facade material for palette index p_variant.
static func facade(p_variant: int) -> ShaderMaterial:
	var v: int = clampi(p_variant, 0, FACADE_PALETTES.size() - 1)
	if _facade_mats.has(v):
		return _facade_mats[v] as ShaderMaterial
	var p: Dictionary = FACADE_PALETTES[v]
	var m := ShaderMaterial.new()
	m.shader = _shader("facade")
	m.set_shader_parameter(&"wall_color", p["wall"])
	m.set_shader_parameter(&"wall_color_b", p["wall_b"])
	m.set_shader_parameter(&"trim_color", p["trim"])
	m.set_shader_parameter(&"glass_color", p["glass"])
	m.set_shader_parameter(&"glass_warm", p["warm"])
	m.set_shader_parameter(&"win_w", float(p["win_w"]))
	m.set_shader_parameter(&"floor_h", float(p["floor_h"]))
	m.set_shader_parameter(&"lit_amount", float(p["lit"]))
	m.set_shader_parameter(&"seed", float(p["seed"]))
	m.set_shader_parameter(&"storefront", float(p["store"]))
	_facade_mats[v] = m
	return m


## Trim/ledge material matching a facade palette.
static func facade_trim(p_variant: int) -> StandardMaterial3D:
	var p: Dictionary = FACADE_PALETTES[clampi(p_variant, 0, FACADE_PALETTES.size() - 1)]
	var c: Color = p["trim"] as Color
	return col(c.lightened(0.08), 0.15, 0.78)


## Rogue server rack front material. variant 0 = wall racks, 1 = cover pods.
static func rack_front(p_variant: int = 0) -> ShaderMaterial:
	if _rack_mats.has(p_variant):
		return _rack_mats[p_variant] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("rack")
	if p_variant == 1:
		m.set_shader_parameter(&"cells", Vector2(5.0, 8.0))
		m.set_shader_parameter(&"body_shade", 0.045)
		m.set_shader_parameter(&"glow", 2.4)
	elif p_variant == 2:
		# Rooftop vault strip: fewer, bigger status lights.
		m.set_shader_parameter(&"cells", Vector2(4.0, 6.0))
		m.set_shader_parameter(&"body_shade", 0.05)
		m.set_shader_parameter(&"glow", 2.6)
	_rack_mats[p_variant] = m
	return m


## Shared chain-link fence material.
static func fence_material() -> ShaderMaterial:
	if _fence_mat == null:
		_fence_mat = ShaderMaterial.new()
		_fence_mat.shader = _shader("fence")
	_fence_mat.shader = _shader("fence")
	return _fence_mat


## Soft radial billboard particle material (dust = additive false, sparks = true).
static func soft(tint: Color, additive: bool = false) -> StandardMaterial3D:
	var key: String = "%s|%s" % [tint.to_html(false), str(additive)]
	var existing: Variant = _soft_mats.get(key)
	if existing != null:
		return existing as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = tint
	mat.disable_receive_shadows = true
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 48
	tex.height = 48
	mat.albedo_texture = tex
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_soft_mats[key] = mat
	return mat
