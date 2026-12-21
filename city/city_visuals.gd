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

float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 n = normalize(wnrm);
	if (abs(n.y) > 0.5) {
		float rn = hash21(floor(wpos.xz * 0.55));
		ALBEDO = trim_color * (0.44 + 0.14 * rn) * (0.85 + 0.3 * vnoise(wpos.xz * 0.3));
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
		// Pixel footprint of one bay: fade the grid to its average when it gets
		// smaller than a few pixels (kills distant moire / shimmer).
		vec2 fw = fwidth(g);
		float far_fade = smoothstep(0.06, 0.25, max(fw.x, fw.y));
		vec2 aa = max(fw * 1.2, vec2(0.012));
		float mx = smoothstep(0.10, 0.10 + aa.x, f.x) * (1.0 - smoothstep(0.90 - aa.x, 0.90, f.x));
		float my = smoothstep(0.20, 0.20 + aa.y, f.y) * (1.0 - smoothstep(0.85 - aa.y, 0.85, f.y));
		float win = mx * my;
		float mull = 1.0 - (1.0 - smoothstep(0.0, 0.02 + aa.x, abs(f.x - 0.5))) * 0.7;
		win *= mull;
		win = mix(win, 0.5, far_fade);
		float rnd = hash21(cell + vec2(face * 3.1, 7.0));
		float lit = step(1.0 - lit_amount, rnd) * (1.0 - far_fade * 0.5);
		// Glass: dark interior + fresnel sky reflection, per-pane tint jitter and
		// a few drawn blinds so the grid stops reading as wallpaper.
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec3 sky_r = mix(vec3(0.62, 0.72, 0.84), vec3(0.34, 0.5, 0.74), smoothstep(0.0, 1.0, f.y));
		// Interior mapping: ray-march a fake room box behind each pane so the
		// glass shows floor / ceiling / side walls with parallax.
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 U = xface ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		float depth_m = 3.2;
		vec3 rdir = vec3(dot(-vw, U) / win_w, -vw.y / floor_h, max(dot(vw, n), 0.05) / (depth_m / win_w) / win_w);
		vec2 wl = vec2((f.x - 0.1) / 0.8, (f.y - 0.2) / 0.65);
		vec3 rp = vec3(clamp(wl, 0.0, 1.0), 0.0);
		float tx = (rdir.x > 0.0 ? (1.0 - rp.x) : -rp.x) / (abs(rdir.x) > 1e-4 ? rdir.x : 1e-4);
		float ty = (rdir.y > 0.0 ? (1.0 - rp.y) : -rp.y) / (abs(rdir.y) > 1e-4 ? rdir.y : 1e-4);
		float tz = 1.0 / rdir.z;
		float t = min(min(abs(tx), abs(ty)), tz);
		vec3 hp = rp + rdir * t;
		float rh = hash21(cell * 1.3 + 4.0);
		vec3 room_wall = mix(vec3(0.62, 0.6, 0.56), vec3(0.45, 0.5, 0.56), rh);
		vec3 interior;
		if (t == tz) {
			interior = room_wall * 0.75;
			// Furniture silhouettes / desks on the back wall.
			interior *= 1.0 - 0.45 * step(hp.y, 0.35) * step(0.15, fract(hp.x * 2.0 + rh));
		} else if (t == abs(ty)) {
			interior = rdir.y < 0.0 ? vec3(0.22, 0.2, 0.19) * (0.8 + 0.4 * rh) : vec3(0.85, 0.85, 0.82) * (0.6 + 0.4 * step(0.5, fract(hp.z * 2.0)));
		} else {
			interior = room_wall * 0.55;
		}
		// Rooms darken with depth (no interior light by day) and some are lit.
		interior *= mix(0.55, 0.22, clamp(hp.z, 0.0, 1.0));
		interior = mix(interior, interior * 3.0 * glass_warm, step(1.0 - lit_amount * 2.5, rh));
		float blind = step(0.72, hash21(cell + vec2(2.0, face))) * step(1.0 - 0.45 * hash21(cell + 9.0), f.y);
		interior = mix(interior, vec3(0.78, 0.76, 0.7) * 0.55, blind);
		interior = mix(interior, glass_color * 0.2, far_fade);
		vec3 glass = mix(interior, sky_r * mix(glass_color, vec3(1.0), 0.55), 0.18 + 0.65 * fres);
		glass = mix(glass, glass_warm, lit * 0.75);
		float block_v = hash21(vec2(face * 1.7, floor(cell.y / 4.0) + seed * 3.0));
		vec3 wall = mix(wall_color, wall_color_b, block_v * 0.55);
		float slab = smoothstep(0.075, 0.0, abs(f.y - 0.055));
		wall *= 1.0 + 0.16 * slab;
		// Weathering: rain streaks under the sills, grime near the street, soot at the top edge of each bay.
		float streak = vnoise(vec2(u * 3.0, y * 0.18)) * smoothstep(0.85, 0.2, f.y) * (1.0 - far_fade);
		wall *= 1.0 - 0.08 * streak - 0.05 * vnoise(vec2(u, y) * 0.07);
		wall *= mix(0.82, 1.0, smoothstep(0.0, 6.0, y));
		// Recess shadow around each opening.
		float rim = (1.0 - mx * my) * smoothstep(0.06, 0.0, min(abs(f.x - 0.1), abs(f.x - 0.9)) * (1.0 - far_fade));
		wall *= 1.0 - 0.35 * rim * step(0.18, f.y) * step(f.y, 0.88);
		vec3 col = mix(wall, glass, win);
		float rough = mix(0.88, 0.06, win);
		float metal = mix(0.02, 0.15, win);
		float emis = 0.0;
		if (storefront > 0.5 && y < 4.4) {
			float sy = fract(y / 4.4);
			float sx = smoothstep(0.04, 0.07, f.x) * (1.0 - smoothstep(0.93, 0.96, f.x));
			float sz = smoothstep(0.07, 0.11, sy) * (1.0 - smoothstep(0.80, 0.88, sy));
			float shop = sx * sz;
			vec3 shop_in = mix(trim_color * 0.4, glass_color * 0.3, 0.55) + glass_warm * 0.22 * step(0.45, rnd);
			shop_in = mix(shop_in, sky_r * 0.8, 0.2 + 0.5 * fres);
			col = mix(trim_color * 0.6, shop_in, shop);
			rough = mix(0.82, 0.08, shop);
			metal = mix(0.05, 0.2, shop);
			emis = shop * step(0.45, rnd);
		}
		ALBEDO = col;
		ROUGHNESS = rough;
		METALLIC = metal;
		SPECULAR = mix(0.35, 0.85, win);
		EMISSION = glass_warm * (lit * win * 0.25 + emis * 0.25);
	}
}
"""

# ---------------------------------------------------------------------------
# Ground: world-space asphalt / concrete with grain, stains, cracks, puddles
# and optional paving joints. One shader, a few cached variants.
# ---------------------------------------------------------------------------
const GROUND_SHADER_CODE: String = """
shader_type spatial;

uniform vec3 base : source_color = vec3(0.2, 0.21, 0.24);
uniform float rough = 0.9;
uniform float tile = 0.0;
uniform float grain = 0.18;
uniform float puddles = 0.0;
uniform float cracks = 0.0;

varying vec3 wpos;

float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; } return s; }

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wpos.xz -= vec2(2400.0, 0.0); }

void fragment() {
	vec2 p = wpos.xz;
	float px = length(fwidth(p));
	float detail = 1.0 - smoothstep(0.05, 0.3, px);
	float big = fbm(p * 0.045);
	float mid = fbm(p * 0.33 + 7.0);
	float fine = mix(0.5, hash21(floor(p * 28.0)), detail);
	vec3 c = base * (0.82 + 0.34 * big) * (1.0 - grain * 0.5 + grain * mid) * (0.94 + 0.12 * fine);
	float r = rough * (0.92 + 0.12 * mid);
	// Oil / tyre stains.
	float stain = smoothstep(0.62, 0.8, fbm(p * 0.12 + 31.0));
	c *= 1.0 - 0.28 * stain;
	// Hairline cracks from a warped cell edge field.
	if (cracks > 0.0) {
		vec2 q = p * 0.18 + vec2(fbm(p * 0.4), fbm(p * 0.4 + 5.0)) * 1.4;
		vec2 fq = abs(fract(q) - 0.5);
		float edge = 1.0 - smoothstep(0.0, 0.02 + px * 0.2, min(fq.x, fq.y));
		edge *= smoothstep(0.55, 0.75, fbm(p * 0.09 + 13.0)) * detail;
		c *= 1.0 - 0.45 * edge * cracks;
	}
	// Paving joints.
	if (tile > 0.0) {
		vec2 t = abs(fract(p / tile) - 0.5);
		float jw = 0.012 + px * 0.25 / tile;
		float joint = 1.0 - smoothstep(0.5 - jw * 2.0, 0.5 - jw, max(t.x, t.y));
		joint = 1.0 - joint;
		c *= 1.0 - 0.3 * joint * detail;
		c *= 0.94 + 0.12 * hash21(floor(p / tile));
	}
	// Puddles: darker, glossy, slight sky tint.
	float wet = smoothstep(0.58, 0.66, fbm(p * 0.06 + 3.0)) * puddles;
	c = mix(c, c * 0.6 + vec3(0.03, 0.04, 0.06), wet);
	r = mix(r, 0.04, wet);
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = mix(0.35, 0.6, wet);
}
"""

# ---------------------------------------------------------------------------
# Foliage: lumpy leaf clumps, wind sway, translucency, colour variation.
# ---------------------------------------------------------------------------
const FOLIAGE_SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back;

uniform vec3 leaf : source_color = vec3(0.2, 0.45, 0.18);

varying vec3 wpos;
varying vec3 lpos;

float hash31(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float vn3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1,0,0)), f.x), mix(hash31(i + vec3(0,1,0)), hash31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0,0,1)), hash31(i + vec3(1,0,1)), f.x), mix(hash31(i + vec3(0,1,1)), hash31(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 w = mod((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, 61.0);
	float lump = vn3(w * 2.2) * 0.7 + vn3(w * 5.0) * 0.3;
	VERTEX += NORMAL * (lump - 0.45) * 0.14;
	float sway = sin(TIME * 1.3 + w.x * 0.4 + w.z * 0.3) * 0.04 + sin(TIME * 3.1 + w.y * 2.0) * 0.012;
	VERTEX.x += sway * max(VERTEX.y + 0.5, 0.0);
	wpos = mod((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, 61.0);
	lpos = VERTEX;
}

void fragment() {
	float n1 = vn3(wpos * 6.0);
	float n2 = vn3(wpos * 17.0);
	float clump = smoothstep(0.3, 0.7, vn3(wpos * 2.2));
	vec3 c = leaf * (0.75 + 0.5 * clump) * (0.85 + 0.35 * n2) * 1.15;
	c = mix(c, c * vec3(1.15, 1.1, 0.6), smoothstep(0.6, 0.9, n1) * 0.5);
	// Self-shadowed underside.
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	c *= mix(0.6, 1.0, smoothstep(-0.6, 0.5, wn.y));
	ALBEDO = c;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = leaf * 0.55;
	// Leaf-cluster normal breakup.
	vec3 jit = vec3(vn3(wpos * 9.0), vn3(wpos * 9.0 + 7.0), vn3(wpos * 9.0 + 13.0)) - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(jit, 0.0)).xyz * 1.2);
	AO = mix(0.5, 1.0, clump);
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
		"wall": Color(0.56, 0.63, 0.72), "wall_b": Color(0.48, 0.55, 0.65),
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
		"ground":
			sh.code = GROUND_SHADER_CODE
		"foliage":
			sh.code = FOLIAGE_SHADER_CODE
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


static var _ground_mats: Dictionary = {}
static var _foliage_mats: Dictionary = {}


static func foliage(c: Color) -> ShaderMaterial:
	var key: String = c.to_html(false)
	if _foliage_mats.has(key):
		return _foliage_mats[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("foliage")
	m.set_shader_parameter(&"leaf", c)
	_foliage_mats[key] = m
	return m


## Cached world-space ground material (asphalt / paving).
static func ground(albedo: Color, roughness: float = 0.9, tile: float = 0.0, puddles: float = 0.0, cracks: float = 0.0, grain: float = 0.18) -> ShaderMaterial:
	var key: String = "%s|%.2f|%.2f|%.2f|%.2f" % [albedo.to_html(false), roughness, tile, puddles, cracks]
	if _ground_mats.has(key):
		return _ground_mats[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("ground")
	m.set_shader_parameter(&"base", albedo)
	m.set_shader_parameter(&"rough", roughness)
	m.set_shader_parameter(&"tile", tile)
	m.set_shader_parameter(&"puddles", puddles)
	m.set_shader_parameter(&"cracks", cracks)
	m.set_shader_parameter(&"grain", grain)
	_ground_mats[key] = m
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
