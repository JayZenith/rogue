extends Node3D
## Legacy-sector presentation helper owned by level/level.gd.
##
## Adds the arrival landing FX (expanding ring, teleport beam, cyan flash) on
## the original station's spawn overlook, a soft persistent transport-pad ring
## and a few cheap shadowless fill lights for the darkest corners around the
## arrival deck. Parked with energy 0 during the datacenter phase and restored
## (offset with the legacy roots) once the player enters the original world.

const SPAWN_LOCAL: Vector3 = Vector3(64.8183, -1.0765, 78.7639)

const GLOW_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.35, 0.78, 1.0);
uniform float intensity = 1.0;

void fragment() {
	ALBEDO = tint * intensity;
	ALPHA = 1.0;
}
"""

const BEAM_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.4, 0.8, 1.0);
uniform float intensity = 1.0;

void fragment() {
	float v = abs(UV.y * 2.0 - 1.0);
	float fade = pow(clamp(1.0 - v, 0.0, 1.0), 1.6);
	float streak = 0.72 + 0.28 * sin(UV.x * 62.0 + TIME * 5.0) * sin(UV.x * 23.0 - TIME * 3.0);
	ALBEDO = tint * intensity * streak;
	ALPHA = fade * clamp(1.0 - v * 0.35, 0.0, 1.0);
}
"""

## Fill lights (legacy-local coordinates, energy 0 while parked).
const FILL_DEFS: Array[Dictionary] = [
	{"pos": Vector3(71.5, 0.9, 82.5), "color": Color(1.0, 0.8, 0.58), "energy": 2.0, "range": 13.0},
	{"pos": Vector3(67.6, 1.0, 73.2), "color": Color(0.5, 0.78, 1.0), "energy": 1.5, "range": 11.0},
	{"pos": Vector3(60.2, 1.3, 72.0), "color": Color(1.0, 0.72, 0.48), "energy": 1.2, "range": 10.0},
]

const ARRIVAL_DURATION: float = 1.7

var _active: bool = false
var _arrival_t: float = -1.0
var _t: float = 0.0

var _fill_lights: Array[OmniLight3D] = []
var _flash_light: OmniLight3D = null
var _pad_ring: MeshInstance3D = null
var _pad_mat: ShaderMaterial = null
var _pulse_ring: MeshInstance3D = null
var _pulse_mat: ShaderMaterial = null
var _beam: MeshInstance3D = null
var _beam_mat: ShaderMaterial = null


func _ready() -> void:
	_build_fill_lights()
	_build_arrival_fx()
	visible = true
	_set_fx_visible(false)
	set_process(false)


func _make_glow_material(tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GLOW_SHADER_CODE
	mat.shader = sh
	mat.set_shader_parameter(&"tint", tint)
	mat.set_shader_parameter(&"intensity", 0.0)
	return mat


func _build_fill_lights() -> void:
	for def in FILL_DEFS:
		var light := OmniLight3D.new()
		light.name = "LegacyFillLight"
		light.position = def["pos"]
		light.light_color = def["color"]
		light.light_energy = 0.0
		light.omni_range = float(def["range"])
		light.omni_attenuation = 1.25
		light.shadow_enabled = false
		add_child(light)
		_fill_lights.append(light)


func _build_arrival_fx() -> void:
	# Persistent soft transport-pad ring marking the arrival point.
	_pad_mat = _make_glow_material(Color(0.32, 0.74, 1.0))
	_pad_ring = _make_torus("LegacyArrivalPad", 0.98, 1.05, 8, _pad_mat)
	_pad_ring.position = SPAWN_LOCAL + Vector3(0.0, 0.05, 0.0)
	add_child(_pad_ring)
	# Expanding shockwave ring (one-shot on arrival).
	_pulse_mat = _make_glow_material(Color(0.5, 0.86, 1.0))
	_pulse_ring = _make_torus("LegacyArrivalPulse", 0.88, 1.02, 10, _pulse_mat)
	_pulse_ring.position = SPAWN_LOCAL + Vector3(0.0, 0.08, 0.0)
	add_child(_pulse_ring)
	# Teleport beam column.
	_beam = MeshInstance3D.new()
	_beam.name = "LegacyArrivalBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.05
	cyl.bottom_radius = 0.55
	cyl.height = 7.5
	cyl.radial_segments = 24
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beam_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BEAM_SHADER_CODE
	_beam_mat.shader = sh
	_beam_mat.set_shader_parameter(&"intensity", 0.0)
	cyl.material = _beam_mat
	_beam.mesh = cyl
	_beam.position = SPAWN_LOCAL + Vector3(0.0, 3.3, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	# Arrival flash light.
	_flash_light = OmniLight3D.new()
	_flash_light.name = "LegacyArrivalFlash"
	_flash_light.position = SPAWN_LOCAL + Vector3(0.0, 1.8, 0.0)
	_flash_light.light_color = Color(0.62, 0.88, 1.0)
	_flash_light.light_energy = 0.0
	_flash_light.omni_range = 17.0
	_flash_light.omni_attenuation = 1.1
	_flash_light.shadow_enabled = false
	add_child(_flash_light)


func _make_torus(node_name: String, inner_r: float, outer_r: float, segments: int, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_r
	mesh.outer_radius = outer_r
	mesh.rings = 56
	mesh.ring_segments = segments
	mesh.material = mat
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _set_fx_visible(on: bool) -> void:
	if _pulse_ring != null:
		_pulse_ring.visible = on
	if _beam != null:
		_beam.visible = on


## Restores lights and the pad ring when the legacy world becomes active.
func activate() -> void:
	if _active:
		return
	_active = true
	visible = true
	for i in _fill_lights.size():
		var light: OmniLight3D = _fill_lights[i]
		if is_instance_valid(light):
			light.light_energy = float(FILL_DEFS[i]["energy"])
	if _pad_ring != null:
		_pad_ring.visible = true
	set_process(true)


## Parks everything again (unused in normal flow, kept symmetrical).
func deactivate() -> void:
	_active = false
	for light in _fill_lights:
		if is_instance_valid(light):
			light.light_energy = 0.0
	if _flash_light != null:
		_flash_light.light_energy = 0.0
	if _pulse_ring != null:
		_pulse_ring.visible = false
	if _beam != null:
		_beam.visible = false
	set_process(false)


## Fires the one-shot landing FX at the player's arrival point.
func trigger_arrival(exclude_rids: Array = []) -> void:
	if not _active:
		activate()
	var floor_pos: Vector3 = _find_spawn_floor(exclude_rids)
	for ring in [_pad_ring, _pulse_ring]:
		if ring != null:
			(ring as Node3D).position = floor_pos + Vector3(0.0, 0.06, 0.0)
	if _beam != null:
		_beam.position = floor_pos + Vector3(0.0, 3.3, 0.0)
	if _flash_light != null:
		_flash_light.position = floor_pos + Vector3(0.0, 1.8, 0.0)
	_arrival_t = 0.0
	set_process(true)
	_set_fx_visible(true)
	if _pulse_ring != null:
		_pulse_ring.scale = Vector3(0.4, 1.0, 0.4)


func _find_spawn_floor(exclude_rids: Array) -> Vector3:
	var space: PhysicsDirectSpaceState3D = null
	if is_inside_tree() and get_world_3d() != null:
		space = get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(
			SPAWN_LOCAL + Vector3(0.0, 2.2, 0.0),
			SPAWN_LOCAL + Vector3(0.0, -6.0, 0.0),
			1
		)
		query.exclude = exclude_rids
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var p: Vector3 = hit["position"]
			return Vector3(SPAWN_LOCAL.x, p.y, SPAWN_LOCAL.z)
	return SPAWN_LOCAL + Vector3(0.0, -0.85, 0.0)


func _process(delta: float) -> void:
	if not _active:
		return
	_t += delta
	# Persistent pad ring breathes gently.
	if _pad_mat != null:
		var pad_i: float = 0.32 + 0.1 * sin(_t * 1.9)
		if _arrival_t >= 0.0 and _arrival_t < 1.2:
			pad_i += (1.0 - _arrival_t / 1.2) * 1.2
		_pad_mat.set_shader_parameter(&"intensity", pad_i)
	if _arrival_t >= 0.0:
		_arrival_t += delta
		var k: float = clampf(_arrival_t / ARRIVAL_DURATION, 0.0, 1.0)
		var inv: float = 1.0 - k
		if _pulse_ring != null:
			var s: float = lerpf(0.45, 3.4, 1.0 - inv * inv)
			_pulse_ring.scale = Vector3(s, 1.0, s)
		if _pulse_mat != null:
			_pulse_mat.set_shader_parameter(&"intensity", inv * inv * 1.9)
		if _beam_mat != null:
			_beam_mat.set_shader_parameter(&"intensity", pow(inv, 1.5) * 0.85)
		if _flash_light != null:
			_flash_light.light_energy = pow(inv, 2.6) * 3.4
		if k >= 1.0:
			_arrival_t = -1.0
			_set_fx_visible(false)
			if _flash_light != null:
				_flash_light.light_energy = 0.0
			# Arrival flourish done: settle the pad ring at its resting glow and
			# stop per-frame shader updates (nothing else animates here).
			if _pad_mat != null:
				_pad_mat.set_shader_parameter(&"intensity", 0.32)
			set_process(false)
