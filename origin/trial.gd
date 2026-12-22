extends Node3D
## What the world does back. Blocks of the same white as the floor: up out of
## it, down out of nothing, in from the sides. Every one is a question the last
## agent could not answer.

const CODE: String = """
shader_type spatial;
uniform vec3 size = vec3(1.0);
uniform float heat = 0.0;
uniform float night = 0.0;
varying vec3 lp; varying vec3 ln;
void vertex() { lp = VERTEX * size; ln = abs(NORMAL); }
void fragment() {
	ALBEDO = mix(vec3(0.50, 0.51, 0.54), vec3(0.02), night);
	ROUGHNESS = mix(0.6, 0.25, night);
	vec3 e = 0.5 * size - abs(lp) + step(vec3(0.5), ln) * 9.0;
	float edge = smoothstep(0.09, 0.03, min(e.x, min(e.y, e.z)));
	float led = night * step(0.86, fract(sin(dot(floor(lp * 5.0), vec3(12.9, 78.2, 37.7))) * 43758.5)) * step(0.3, fract(lp.y * 5.0));
	EMISSION = vec3(1.0, 0.06, 0.03) * (edge * (0.25 + 4.0 * heat) + heat * 0.25 + led * 1.4);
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
