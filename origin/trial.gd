extends Node3D
## What the world does back. Blocks of the same white as the floor: up out of
## it, down out of nothing, in from the sides. Every one is a question the last
## agent could not answer.

const GRAIN = preload("res://city/real/tex/concrete_wall_008_diff.jpg")
const CODE: String = """
shader_type spatial;
uniform vec3 size = vec3(1.0);
uniform float heat = 0.0;
uniform float night = 0.0;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 lp; varying vec3 ln;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() { lp = VERTEX * size; ln = abs(NORMAL); }
void fragment() {
	vec2 uv = ln.y > 0.5 ? lp.xz : (ln.x > 0.5 ? lp.zy : lp.xy);
	float g = texture(grain, uv / 2.6 + size.xy).g;
	float up = lp.y + 0.5 * size.y;
	float wall = 1.0 - step(0.5, ln.y);
	vec3 e = 0.5 * size - abs(lp) + step(vec3(0.5), ln) * 9.0;
	float rim = min(e.x, min(e.y, e.z));
	float px = fwidth(uv.x) + fwidth(uv.y);
	// Cast, not drawn: board joints, a worn corner, and the red only while it is moving.
	vec2 j = abs(fract(uv / 1.2 + 0.5) - 0.5) * 1.2;
	float seam = (1.0 - smoothstep(0.008, 0.012 + px, min(j.x, j.y))) * (0.02 / (0.02 + px));
	float corner = 1.0 - smoothstep(0.02, 0.05 + px, rim);
	vec3 day = vec3(0.40, 0.405, 0.42) * mix(0.62, 1.30, g) * (1.0 - 0.45 * seam) * mix(0.72, 1.0, smoothstep(0.0, 1.4, up)) + corner * 0.10;
	// At night they are racks: bays, shelves, and lights that keep to their rows.
	vec2 bay = uv / vec2(1.1, 0.34);
	vec2 bc = floor(bay); vec2 bf = fract(bay);
	vec2 bw = fwidth(bay);
	float near = 1.0 - smoothstep(0.3, 0.9, bw.y);
	float post = 1.0 - smoothstep(0.05, 0.07 + bw.x, min(bf.x, 1.0 - bf.x));
	float shelf = 1.0 - smoothstep(0.12, 0.16 + bw.y, bf.y);
	float led = step(0.55, h21(bc + size.zx)) * step(abs(bf.y - 0.55), 0.16) * step(0.10, bf.x) * step(bf.x, 0.10 + 0.5 * h21(bc + 3.7)) * step(0.45, fract(bf.x * 14.0));
	vec3 dim = mix(vec3(0.035), vec3(0.012), max(post, shelf)) * mix(0.6, 1.4, g);
	float glow = (1.0 - smoothstep(0.012, 0.026 + px, rim)) * heat;
	ALBEDO = mix(day, dim, night) * (1.0 - 0.9 * glow);
	ROUGHNESS = mix(mix(0.9, 0.55, g), mix(0.22, 0.5, g), night);
	EMISSION = vec3(1.0, 0.06, 0.03) * (glow * mix(0.9, 2.2, night) + heat * mix(0.02, 0.10, night) * exp(-up * 0.5) + night * wall * (led * 0.9 * near + 0.03 * exp(-up * 0.35)));
}
"""

static var _shader: Shader
var night: float = 0.0


## One block of this size, moved from one place to another. `ease_in` for things
## that fall. Returns it so that somebody can break it.
func slab(size: Vector3, from: Vector3, to: Vector3, secs: float, wait: float = 0.0, ease_in: bool = false, on_done: Callable = Callable()) -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.scale = size
	mi.position = from
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter(&"size", size)
	m.set_shader_parameter(&"night", night)
	m.set_shader_parameter(&"grain", GRAIN)
	mi.material_override = m
	mi.visible = false
	add_child(mi)
	var tw := mi.create_tween()
	tw.tween_interval(wait + 0.001)
	tw.tween_callback(func() -> void:
		mi.visible = true
		m.set_shader_parameter(&"heat", 1.0))
	tw.tween_property(mi, ^"position", to, secs).set_trans(Tween.TRANS_QUAD if ease_in else Tween.TRANS_QUINT).set_ease(Tween.EASE_IN if ease_in else Tween.EASE_OUT)
	if on_done.is_valid():
		tw.tween_callback(on_done)
	tw.tween_method(func(h: float) -> void: m.set_shader_parameter(&"heat", h), 1.0, 0.0, 0.7)
	return mi


## Up out of the floor.
func rise(size: Vector3, x: float, z: float, secs: float = 0.22, wait: float = 0.0) -> MeshInstance3D:
	return slab(size, Vector3(x, -size.y * 0.5 - 0.1, z), Vector3(x, size.y * 0.5 - 0.02, z), secs, wait)


## Knocked over, away from `by`.
func topple(mi: MeshInstance3D, by: Vector3, hard: float = 1.0) -> void:
	if not is_instance_valid(mi):
		return
	var away: Vector3 = mi.position - by
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3.RIGHT
	var from: Transform3D = Transform3D(mi.basis.orthonormalized(), mi.position)
	var size: Vector3 = mi.scale
	var spin := Vector3(away.z, randf_range(-0.4, 0.4), -away.x).normalized()
	mi.create_tween().tween_method(func(f: float) -> void:
		var at: Vector3 = from.origin + away * (5.0 * f * hard) + Vector3.UP * (3.4 * f * hard - 6.5 * f * f)
		at.y = maxf(at.y, 0.3)
		mi.transform = Transform3D((Basis(spin, 3.0 * f * hard) * from.basis).scaled_local(size), at), 0.0, 1.4, 1.1)
	(mi.material_override as ShaderMaterial).set_shader_parameter(&"heat", 0.8)


## Back into the floor.
func sink(secs: float = 0.6) -> void:
	for c in get_children():
		var mi := c as MeshInstance3D
		var tw := mi.create_tween()
		tw.tween_property(mi, ^"position:y", -mi.scale.y - 1.0, secs).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)


func clear() -> void:
	for c in get_children():
		c.queue_free()
