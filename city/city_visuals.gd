extends RefCounted
const Real = preload("res://city/city_real.gd")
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
uniform float glassy = 0.0;
uniform sampler2D wall_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_rough : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wall_m = 3.0;
uniform float own_colour = 0.0;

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
		ALBEDO = vec3(0.24, 0.23, 0.22) * (0.8 + 0.3 * rn) * (0.85 + 0.3 * vnoise(wpos.xz * 0.3));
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
		float far_fade = smoothstep(0.28, 0.7, max(fw.x, fw.y));
		vec2 aa = max(fw * 1.2, vec2(0.012));
		float ex = mix(0.14, 0.02, glassy);
		float ey = mix(0.24, 0.03, glassy);
		float et = mix(0.84, 0.97, glassy);
		// Windows sit back in the wall: slide the pane by the view parallax and
		// whatever leaves the opening is the reveal (jamb, sill or head).
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 U = xface ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		float inset = mix(0.32, 0.06, glassy) * (1.0 - far_fade);
		vec2 q = f + vec2(-dot(vw, U) / win_w, -vw.y / floor_h) * inset / max(dot(vw, n), 0.12);
		float mx = smoothstep(ex, ex + aa.x, f.x) * (1.0 - smoothstep(1.0 - ex - aa.x, 1.0 - ex, f.x));
		float my = smoothstep(ey, ey + aa.y, f.y) * (1.0 - smoothstep(et - aa.y, et, f.y));
		float win = mx * my;
		float hole = win;
		float inside = smoothstep(ex - aa.x * 0.5, ex + aa.x * 0.5, q.x) * (1.0 - smoothstep(1.0 - ex - aa.x * 0.5, 1.0 - ex + aa.x * 0.5, q.x))
			* smoothstep(ey - aa.y * 0.5, ey + aa.y * 0.5, q.y) * (1.0 - smoothstep(et - aa.y * 0.5, et + aa.y * 0.5, q.y));
		float reveal = hole * (1.0 - inside) * (1.0 - far_fade);
		win *= mix(1.0, inside, 1.0 - far_fade);
		win *= 1.0 - (1.0 - smoothstep(0.012, 0.018 + aa.x, abs(q.x - 0.5))) * 0.9 * (1.0 - far_fade);
		win = mix(win, mix(0.42, 0.88, glassy), far_fade);
		float rnd = hash21(cell + vec2(face * 3.1, 7.0));
		float lit = step(1.0 - lit_amount, rnd) * (1.0 - far_fade * 0.5);
		// Glass: dark interior + fresnel sky reflection, per-pane tint jitter and
		// a few drawn blinds so the grid stops reading as wallpaper.
		// Interior mapping: ray-march a fake room box behind each pane so the
		// glass shows floor / ceiling / side walls with parallax.
		float depth_m = 3.2;
		vec3 rdir = vec3(dot(-vw, U) / win_w, -vw.y / floor_h, max(dot(vw, n), 0.05) / (depth_m / win_w) / win_w);
		vec2 wl = vec2((q.x - ex) / (1.0 - 2.0 * ex), (q.y - ey) / (et - ey));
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
		vec2 wuv = vec2(u, -y) / wall_m;
		vec3 wt = texture(wall_diff, wuv).rgb;
		vec3 wavg = textureLod(wall_diff, vec2(0.5), 12.0).rgb;
		float block_v = hash21(vec2(face * 1.7, floor(cell.y / 4.0) + seed * 3.0));
		vec3 wall = mix(wall_color, wall_color_b, block_v * 0.55);
		wall = mix(wall * wt / max(wavg, vec3(0.02)), wt * 1.05, own_colour);
		// Sill / lintel band, soot and rain streaks.
		float slab = smoothstep(0.075, 0.0, abs(f.y - 0.055)) * (1.0 - far_fade);
		wall *= 1.0 + 0.18 * slab;
		float streak = vnoise(vec2(u * 3.0, y * 0.18)) * smoothstep(0.85, 0.2, f.y) * (1.0 - far_fade);
		wall *= 1.0 - 0.16 * streak - 0.16 * vnoise(vec2(u, y) * 0.07);
		wall *= mix(0.74, 1.0, smoothstep(0.0, 6.0, y));
		float w_rough = texture(wall_rough, wuv).g;
		vec2 tn = texture(wall_nor, wuv).xy * 2.0 - 1.0;

		float pane = win;
		float shade = 1.0;
		vec3 frame = trim_color * 0.45;
		// Frame line and the shadow the reveal throws on the top of the pane.
		float inx = min(q.x - ex, 1.0 - ex - q.x) * win_w;
		float iny = min(q.y - ey, et - q.y) * floor_h;
		float edge = min(inx, iny);
		float frame_m = (1.0 - smoothstep(0.05, 0.06 + fw.x * win_w, edge)) * step(0.0, edge) * hole * (1.0 - far_fade);
		shade = mix(1.0, 0.45 + 0.55 * smoothstep(0.0, 0.45, (et - q.y) * floor_h), 1.0 - far_fade);
		vec3 lit_col = glass_warm * lit * 0.35;
		if (storefront > 0.5 && y < 4.4) {
			float sy = fract(y / 4.4);
			float sx = smoothstep(0.03, 0.05, f.x) * (1.0 - smoothstep(0.95, 0.97, f.x));
			float sz = smoothstep(0.10, 0.12, sy) * (1.0 - smoothstep(0.74, 0.76, sy));
			pane = sx * sz;
			frame_m = 0.0;
			reveal = 0.0;
			shade = 1.0;
			wall = trim_color * 0.6 * (0.8 + 0.4 * wt.r / max(wavg.r, 0.02));
			// Stocked shelves on the back wall of each shop.
			vec2 sh = vec2(hp.x * 14.0, hp.y * 5.0);
			vec3 goods = vec3(hash21(floor(sh) + rnd), hash21(floor(sh) + rnd + 5.0), hash21(floor(sh) + rnd + 11.0));
			if (t == tz) { 
				goods = mix(vec3(dot(goods, vec3(0.33))), goods, 0.35) * vec3(1.0, 0.86, 0.68);
				float stock = step(fract(sh.y), 0.35 + 0.4 * hash21(floor(sh) + 3.0)) * step(0.12, fract(sh.x));
				interior = mix(vec3(0.045, 0.035, 0.028), goods * 0.26, stock) * (1.0 - far_fade);  }
			interior *= 1.5;
			lit_col = glass_warm * step(0.45, rnd) * 0.22 * smoothstep(0.1, 0.7, sy);
		}
		pane *= 1.0 - frame_m;
		vec3 solid = mix(wall, wall * (q.y < ey ? 0.95 : (q.y > et ? 0.32 : 0.55)), reveal);
		solid = mix(solid, frame, frame_m);
		// Glass is a dark mirror: F0 in ALBEDO with METALLIC 1, room as emission.
		vec3 f0 = mix(vec3(0.20, 0.22, 0.23), glass_color * 0.72, glassy);
		ALBEDO = mix(solid, f0, pane);
		METALLIC = pane;
		ROUGHNESS = mix(mix(w_rough, 0.4, glassy), 0.03, pane);
		SPECULAR = 0.5;
		EMISSION = (interior * 0.30 + lit_col) * pane * shade * (1.0 - glassy * 0.6);
		// Scanned wall relief; each pane sits a hair out of true, so reflections break up like real glazing.
		vec2 warp = (vec2(hash21(cell + face), hash21(cell + face + 17.0)) - 0.5) * 0.035
			+ (vec2(vnoise(vec2(u, y) * 0.9), vnoise(vec2(u, y) * 0.9 + 40.0)) - 0.5) * 0.03;
		vec2 bend = mix(tn * (1.0 - glassy), warp * (1.0 - far_fade), pane);
		NORMAL = normalize((VIEW_MATRIX * vec4(n + U * bend.x + vec3(0.0, 1.0, 0.0) * bend.y, 0.0)).xyz);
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
	{   # 0 - limestone office
		"wall": Color(0.70, 0.65, 0.57), "wall_b": Color(0.62, 0.57, 0.49), "trim": Color(0.36, 0.33, 0.29), "glass": Color(0.5, 0.58, 0.64),
		"warm": Color(1.0, 0.85, 0.62), "win_w": 2.4, "floor_h": 3.4, "lit": 0.035, "seed": 0.0, "store": 1.0,
	},
	{   # 1 - blue-grey curtain wall
		"wall": Color(0.30, 0.32, 0.35), "wall_b": Color(0.26, 0.28, 0.31), "trim": Color(0.22, 0.24, 0.27), "glass": Color(0.50, 0.62, 0.74),
		"warm": Color(1.0, 0.88, 0.7), "win_w": 1.8, "floor_h": 3.6, "lit": 0.03, "seed": 0.37, "store": 1.0, "glassy": 1.0,
	},
	{   # 2 - weathered concrete
		"wall": Color(0.60, 0.60, 0.59), "wall_b": Color(0.52, 0.52, 0.52), "trim": Color(0.28, 0.29, 0.31), "glass": Color(0.5, 0.58, 0.64),
		"warm": Color(1.0, 0.86, 0.62), "win_w": 2.2, "floor_h": 3.3, "lit": 0.03, "seed": 0.61, "store": 1.0,
	},
	{   # 3 - red brick
		"wall": Color(0.55, 0.33, 0.25), "wall_b": Color(0.48, 0.28, 0.22), "trim": Color(0.36, 0.32, 0.28), "glass": Color(0.5, 0.58, 0.64),
		"warm": Color(1.0, 0.86, 0.62), "win_w": 2.0, "floor_h": 3.2, "lit": 0.035, "seed": 0.83, "store": 1.0, "set": "brick_wall_006", "metres": 1.9, "own": 1.0,
	},
	{   # 4 - green-tinted curtain wall
		"wall": Color(0.30, 0.33, 0.33), "wall_b": Color(0.26, 0.29, 0.29), "trim": Color(0.22, 0.25, 0.25), "glass": Color(0.46, 0.62, 0.60),
		"warm": Color(1.0, 0.88, 0.68), "win_w": 2.0, "floor_h": 3.5, "lit": 0.028, "seed": 1.31, "store": 1.0, "glassy": 1.0,
	},
	{   # 5 - distant glass towers
		"wall": Color(0.38, 0.40, 0.43), "wall_b": Color(0.33, 0.35, 0.38), "trim": Color(0.3, 0.32, 0.35), "glass": Color(0.50, 0.58, 0.68),
		"warm": Color(0.9, 0.85, 0.75), "win_w": 3.2, "floor_h": 4.2, "lit": 0.015, "seed": 1.77, "store": 0.0, "glassy": 0.8,
	},
	{   # 6 - distant stone towers
		"wall": Color(0.62, 0.59, 0.54), "wall_b": Color(0.54, 0.52, 0.48), "trim": Color(0.36, 0.35, 0.33), "glass": Color(0.5, 0.58, 0.64),
		"warm": Color(0.92, 0.86, 0.76), "win_w": 3.6, "floor_h": 4.6, "lit": 0.012, "seed": 2.11, "store": 0.0,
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
	var wall_set: String = p.get("set", "concrete_wall_008")
	m.set_shader_parameter(&"wall_diff", Real.tex(wall_set + "_diff.jpg"))
	m.set_shader_parameter(&"wall_nor", Real.tex(wall_set + "_nor.jpg"))
	m.set_shader_parameter(&"wall_rough", Real.tex(wall_set + "_rough.jpg"))
	m.set_shader_parameter(&"wall_m", float(p.get("metres", 3.0)))
	m.set_shader_parameter(&"own_colour", float(p.get("own", 0.0)))
	m.set_shader_parameter(&"glassy", float(p.get("glassy", 0.0)))
	_facade_mats[v] = m
	return m


## Trim/ledge material matching a facade palette.
static func facade_trim(p_variant: int) -> StandardMaterial3D:
	var p: Dictionary = FACADE_PALETTES[clampi(p_variant, 0, FACADE_PALETTES.size() - 1)]
	var c: Color = p["trim"] as Color
	return Real.solid("concrete_wall_008", c.lightened(0.25), 2.5)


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
