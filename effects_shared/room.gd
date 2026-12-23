extends RefCounted
## What a room gives back. Indoors there is no sky to be lit by, so each place
## gets one of its own that nobody sees: its walls, its floor, and its lamps in
## the right places. Metal, glass and wet floors have something to reflect, and
## the undersides of things go dark. Drawn once, then it is only a lookup.

const WEAR_NOR: String = "res://effects_shared/wear_nor.png"
const WEAR_ROUGH: String = "res://effects_shared/wear_rough.png"
const WEAR_MEAN: float = 0.84
const LAMPS: int = 4
const SKY: String = """
shader_type sky;
uniform vec3 up; uniform vec3 side; uniform vec3 down;
uniform vec3 lamp_at[4]; uniform vec3 lamp_c[4]; uniform vec3 lamp_size[4];
void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 c = mix(side, d.y > 0.0 ? up : down, smoothstep(0.0, 0.7, abs(d.y)));
	for (int i = 0; i < 4; i++) {
		vec3 z = normalize(lamp_at[i] + vec3(0.0, 0.0, 0.0001));
		vec3 x = normalize(cross(abs(z.y) > 0.95 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0), z));
		float f = dot(d, z);
		vec2 q = abs(vec2(dot(d, x), dot(d, cross(z, x)))) / max(f, 0.001) - lamp_size[i].xy;
		c += lamp_c[i] * step(0.0, f) * (1.0 - smoothstep(0.0, 0.16, max(q.x, q.y)));
	}
	COLOR = c;
}
"""


## Lamps are [toward, half width and height at one metre, colour, strength].
## Walls take their colour from the ambient light already set on `e`.
static func light(e: Environment, lamps: Array, walls: float = 0.30, share: float = 0.30) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("OLD_LOOK") != "":
		return
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SKY
	var at := PackedVector3Array()
	var c := PackedVector3Array()
	var s := PackedVector3Array()
	for i in LAMPS:
		var l: Array = lamps[i] if i < lamps.size() else [Vector3.UP, Vector2.ZERO, Color.BLACK, 0.0]
		var k: Color = (l[2] as Color).srgb_to_linear()
		at.append((l[0] as Vector3).normalized())
		c.append(Vector3(k.r, k.g, k.b) * float(l[3]))
		s.append(Vector3((l[1] as Vector2).x, (l[1] as Vector2).y, 0.0))
	m.set_shader_parameter(&"lamp_at", at)
	m.set_shader_parameter(&"lamp_c", c)
	m.set_shader_parameter(&"lamp_size", s)
	e.sky = Sky.new()
	e.sky.sky_material = m
	e.sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.fog_sky_affect = 0.0 # or fog is all there is to reflect
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = share
	tone(e, walls)


## The walls again, after the light in the place has changed.
static func tone(e: Environment, walls: float = 0.30) -> void:
	if e.sky == null:
		return
	var a: Color = e.ambient_light_color.srgb_to_linear()
	var w := Vector3(a.r, a.g, a.b) * e.ambient_light_energy * walls
	var m := e.sky.sky_material as ShaderMaterial
	m.set_shader_parameter(&"up", w * 1.5)
	m.set_shader_parameter(&"side", w)
	m.set_shader_parameter(&"down", w * 0.35)


## Handled: faint scratches, smears where hands go. For anything made in code
## that would otherwise be one perfect smooth colour.
static func wear(m: StandardMaterial3D, metres: float = 0.7, bump: float = 0.35) -> StandardMaterial3D:
	if OS.get_environment("OLD_LOOK") != "":
		return m
	m.normal_enabled = true
	m.normal_texture = load(WEAR_NOR)
	m.normal_scale = bump
	m.roughness_texture = load(WEAR_ROUGH)
	m.roughness = minf(m.roughness / WEAR_MEAN, 1.0)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	return m
