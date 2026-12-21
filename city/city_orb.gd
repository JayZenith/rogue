extends Node3D
## Free-standing orb portal that appears in the restored original research
## station (legacy sector) and whisks the player to the metropolitan downtown.
##
## Owned/positioned by level/level.gd: the node origin is the floor point the
## portal hovers over. It is only created/activated once the legacy world is
## entered after the Genesis Core boss dies; level.gd polls
## `should_play_narration()` (fires the `orb_city` voice line once) and
## `is_point_in_trigger()` (starts the fade + teleport). Purely visual +
## trigger: no collision bodies, so the player can walk/jump straight through.

const Visuals = preload("res://city/city_visuals.gd")

## Horizontal reach (metres) for the one-shot approach narration.
const NARRATION_RADIUS: float = 8.5
## Generous touch / jump-through / landing-on-pad trigger: horizontal radius
## (3.4 m around the orb axis) + vertical window from 1.2 m below the pad up to
## 7.0 m above it, covering normal jumps, charged high-jumps and rocket flight.
## Generous grab volume: any jump at the orb (tap, charged or rocket-jump over
## the gate, or approaching from a lower walkway) counts as jumping INTO it.
const TRIGGER_RADIUS: float = 4.2
const TRIGGER_UP: float = 12.0
const TRIGGER_DOWN: float = 4.0
const ORB_HEIGHT: float = 1.62

# ---------------------------------------------------------------------------
# Shaders
# ---------------------------------------------------------------------------
const ORB_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;

uniform float intensity = 1.0;
uniform float invite = 0.0;
uniform vec3 col_deep : source_color = vec3(0.04, 0.1, 0.52);
uniform vec3 col_mid : source_color = vec3(0.08, 0.52, 1.0);
uniform vec3 col_hot : source_color = vec3(0.86, 0.97, 1.0);
uniform vec3 col_violet : source_color = vec3(0.52, 0.24, 1.0);

varying vec3 lpos;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i);
	float n100 = hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z);
}

float fbm3(vec3 p) {
	// Two octaves keep the plasma swirl readable at half the per-pixel cost
	// of the old four-octave stack (the orb fills a lot of screen on arrival).
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 2; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s * 1.32;
}

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec3 p = normalize(lpos);
	vec3 q = p * 2.4 + vec3(0.0, TIME * (0.5 + 0.25 * invite), 0.0);
	float w1 = fbm3(q + vec3(0.0, 0.0, TIME * 0.3));
	float w2 = fbm3(q * 1.7 + vec3(w1 * 1.5, -TIME * 0.55, w1 * 1.1));
	float bands = sin(p.y * 8.5 + p.x * 4.5 + TIME * (2.2 + 1.2 * invite) + w1 * 6.0 + (1.0 - abs(p.y)) * 4.0);
	float ang = atan(p.z, p.x);
	float spiral = sin(ang * 3.0 + p.y * 7.0 + TIME * (1.7 + 1.3 * invite) - w2 * 5.0);
	float energy = clamp(0.46 + 0.34 * w2 + 0.2 * bands + 0.2 * spiral, 0.0, 1.0);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float core = pow(clamp(ndv * 0.55 + 0.58, 0.0, 1.0), 2.1);
	float rim = pow(1.0 - ndv, 2.3);
	vec3 col = mix(col_deep, col_violet, smoothstep(0.12, 0.52, w1));
	col = mix(col, col_mid, smoothstep(0.3, 0.76, energy));
	col = mix(col, col_hot, clamp(smoothstep(0.6, 0.94, energy) * 0.72 + core * 0.55 + rim * 0.6, 0.0, 1.0));
	col *= 0.82 + 0.62 * core + rim * (0.9 + 0.5 * invite);
	col *= 1.22 + 0.6 * invite;
	ALBEDO = col * intensity;
}
"""

const HALO_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.3, 0.62, 1.0);
uniform float intensity = 1.0;
uniform float fresnel_power = 2.4;

void fragment() {
	float f = pow(clamp(1.0 - dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
	float swirl = 0.82 + 0.18 * sin(TIME * 3.1 + f * 11.0);
	ALBEDO = tint * intensity * swirl;
	ALPHA = clamp(f * 0.95, 0.0, 1.0);
}
"""

const BEAM_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.32, 0.68, 1.0);
uniform float intensity = 1.0;

void fragment() {
	float v = abs(UV.y * 2.0 - 1.0);
	float fade = pow(clamp(1.0 - v, 0.0, 1.0), 1.35);
	float streak = 0.7 + 0.3 * sin(UV.x * 52.0 + TIME * 5.5) * sin(UV.x * 21.0 - TIME * 3.1);
	ALBEDO = tint * intensity * streak;
	ALPHA = fade * 0.82;
}
"""

const FLOOR_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color_a : source_color = vec3(0.1, 0.46, 1.0);
uniform vec3 color_b : source_color = vec3(0.6, 0.3, 1.0);
uniform vec3 color_c : source_color = vec3(0.86, 0.97, 1.0);
uniform float intensity = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float t = TIME;
	float arms = 0.5 + 0.5 * sin(ang * 3.0 + r * 8.0 - t * 3.2);
	float arms2 = 0.5 + 0.5 * sin(ang * 5.0 - t * 2.1 + r * 12.0);
	float streak = pow(arms * arms2, 2.0);
	float rim = smoothstep(0.62, 0.97, r) * (1.0 - smoothstep(0.975, 1.0, r));
	vec3 col = mix(color_a, color_b, clamp(r * 0.7 + arms * 0.3, 0.0, 1.0));
	col = mix(col, color_c, clamp(streak * 0.7 + pow(1.0 - r, 3.0) * 0.45, 0.0, 1.0));
	float alpha = (0.22 + 0.5 * streak + 0.42 * arms * (1.0 - r)) * (1.0 - smoothstep(0.82, 1.0, r)) + rim * 0.65;
	ALBEDO = col * intensity * (0.8 + 0.6 * streak);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
var _active: bool = false
var _built: bool = false
var _t: float = 0.0
var _fx_accum: float = 0.0
var _invite: float = 0.0
var _invite_target: float = 0.0
var _surge: float = 0.0
var _narration_done: bool = false

var _orb_mat: ShaderMaterial = null
var _halo_mat: ShaderMaterial = null
var _beam_mat: ShaderMaterial = null
var _floor_mat: ShaderMaterial = null
var _core: MeshInstance3D = null
var _halo: MeshInstance3D = null
var _beam: MeshInstance3D = null
var _floor_disc: MeshInstance3D = null
var _gate_facing: Node3D = null
var _orbit_root: Node3D = null
var _inner_ring: Node3D = null
var _outer_ring_mat: StandardMaterial3D = null
var _emitter_mat: StandardMaterial3D = null
var _inner_ring_mat: StandardMaterial3D = null
var _pad_ring_mat: StandardMaterial3D = null
var _main_light: OmniLight3D = null
var _violet_light: OmniLight3D = null
var _motes: CPUParticles3D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 424242
	if not _built:
		_build()
	if not _active:
		visible = false
		set_process(false)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
func activate() -> void:
	if not _built:
		_build()
	_active = true
	_invite = 0.0
	_invite_target = 0.0
	_surge = 0.0
	visible = true
	set_process(true)
	if _motes != null and is_instance_valid(_motes):
		_motes.emitting = true
		_motes.restart()
	_apply_visuals()


## Reactor mode: the portal lives INSIDE the station's reactor core (the
## sphere every emitter arm aims at). Pad / gate / floor swirl are hidden, the
## beacon shaft is dropped (the pedestal fills the column below the core); the
## reactor floor sits `floor_drop` metres below the core, and the orb's own blue lights are removed so the
## station keeps its authored warm reactor lighting.
var _reactor_mode: bool = false
var _floor_drop: float = 0.0

func use_reactor_mode(floor_drop: float) -> void:
	if not _built:
		_build()
	_reactor_mode = true
	_floor_drop = floor_drop
	for c in get_children():
		var nm: String = String(c.name)
		if nm.begins_with("OrbPad") or nm == "OrbFloorSwirl":
			(c as Node3D).visible = false
	if _gate_facing != null:
		_gate_facing.visible = false
	if _floor_disc != null:
		_floor_disc.visible = false
	if _beam != null:
		_beam.visible = false
	if _main_light != null:
		_main_light.light_color = Color(1.0, 0.62, 0.32)
		_main_light.omni_range = 9.0
	if _violet_light != null:
		_violet_light.visible = false
	if _core != null:
		_core.scale = Vector3.ONE


## Reactor trigger: walk up to the reactor pedestal on the floor below the
## core, or leap at the core itself from the surrounding walkways.
func is_point_in_reactor_trigger(world_point: Vector3) -> bool:
	if not _active:
		return false
	var core: Vector3 = get_trigger_center()
	var flat: float = Vector2(world_point.x - core.x, world_point.z - core.z).length()
	var dy: float = world_point.y - core.y
	# Touching the reactor pedestal base (radius ~4 m) or anywhere under the core.
	if flat <= 5.4 and dy >= -_floor_drop - 1.5 and dy <= 2.0:
		return true
	return world_point.distance_to(core) <= 4.2


func deactivate() -> void:
	_active = false
	visible = false
	set_process(false)
	if _motes != null and is_instance_valid(_motes):
		_motes.emitting = false


func is_active() -> bool:
	return _active


func set_invite_target(value: float) -> void:
	_invite_target = clampf(value, 0.0, 1.0)


## One-shot "the gate grabs you" flare while the fade-out runs.
func trigger_surge() -> void:
	_surge = 1.0
	_invite_target = 1.0


func get_floor_position() -> Vector3:
	return global_position


func get_trigger_center() -> Vector3:
	return global_position + Vector3(0.0, ORB_HEIGHT, 0.0)


func get_narration_radius() -> float:
	return NARRATION_RADIUS


func get_trigger_radius() -> float:
	return TRIGGER_RADIUS


func has_played_narration() -> bool:
	return _narration_done


## True exactly once: the first frame the player is close enough to notice
## the orb (level.gd then plays the `orb_city` voice line).
func should_play_narration(player_pos: Vector3) -> bool:
	if not _active or _narration_done:
		return false
	var d := Vector2(player_pos.x - global_position.x, player_pos.z - global_position.z).length()
	if d > NARRATION_RADIUS:
		return false
	if absf(player_pos.y - global_position.y) > 4.5:
		return false
	_narration_done = true
	return true


## Generous touch / jump-through test: any part of the player entering the orb
## column (horizontal radius 2.6 m, from just below the pad up to 5.2 m) fires.
func is_point_in_trigger(world_point: Vector3) -> bool:
	if not _active:
		return false
	var d := Vector2(world_point.x - global_position.x, world_point.z - global_position.z).length()
	if d > TRIGGER_RADIUS:
		return false
	var dy: float = world_point.y - global_position.y
	if dy < -TRIGGER_DOWN or dy > TRIGGER_UP:
		return false
	return true


func horizontal_distance_to(world_point: Vector3) -> float:
	return Vector2(world_point.x - global_position.x, world_point.z - global_position.z).length()


# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
func _build() -> void:
	if _built:
		return
	_built = true
	_build_materials()
	_build_pad()
	_build_core()
	_build_gate()
	_build_beam()
	_build_particles()
	_build_lights()
	_apply_visuals()


func _build_materials() -> void:
	_orb_mat = ShaderMaterial.new()
	var orb_sh := Shader.new()
	orb_sh.code = ORB_SHADER_CODE
	_orb_mat.shader = orb_sh
	_orb_mat.set_shader_parameter(&"intensity", 1.0)
	_orb_mat.set_shader_parameter(&"invite", 0.0)

	_halo_mat = ShaderMaterial.new()
	var halo_sh := Shader.new()
	halo_sh.code = HALO_SHADER_CODE
	_halo_mat.shader = halo_sh
	_halo_mat.set_shader_parameter(&"intensity", 0.9)
	_halo_mat.set_shader_parameter(&"tint", Color(0.3, 0.6, 1.0))

	_beam_mat = ShaderMaterial.new()
	var beam_sh := Shader.new()
	beam_sh.code = BEAM_SHADER_CODE
	_beam_mat.shader = beam_sh
	_beam_mat.set_shader_parameter(&"intensity", 0.7)

	_floor_mat = ShaderMaterial.new()
	var floor_sh := Shader.new()
	floor_sh.code = FLOOR_SHADER_CODE
	_floor_mat.shader = floor_sh
	_floor_mat.set_shader_parameter(&"intensity", 1.0)

	_outer_ring_mat = Visuals.glow(Color(0.3, 0.72, 1.0), 2.8)
	_emitter_mat = Visuals.glow(Color(0.62, 0.86, 1.0), 3.2)
	_inner_ring_mat = Visuals.glow(Color(0.6, 0.36, 1.0), 2.5)
	_pad_ring_mat = Visuals.glow(Color(0.26, 0.66, 1.0), 2.2)


func _add_mesh(parent: Node, node_name: String, mesh: Mesh, mat: Material, pos: Vector3, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	if mesh is PrimitiveMesh:
		(mesh as PrimitiveMesh).material = mat
	mi.mesh = mesh
	if not (mesh is PrimitiveMesh):
		mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _torus(inner_r: float, outer_r: float, rings: int = 44, ring_segments: int = 12) -> TorusMesh:
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = rings
	tm.ring_segments = ring_segments
	return tm


func _build_pad() -> void:
	# Thin dark deck plate flush with the floor + glowing socket ring.
	var plate_mesh := CylinderMesh.new()
	plate_mesh.top_radius = 1.86
	plate_mesh.bottom_radius = 1.98
	plate_mesh.height = 0.07
	plate_mesh.radial_segments = 36
	plate_mesh.rings = 1
	_add_mesh(self, "OrbPadPlate", plate_mesh, Visuals.col(Color(0.1, 0.12, 0.16), 0.55, 0.38), Vector3(0.0, 0.03, 0.0))
	_add_mesh(self, "OrbPadRing", _torus(1.84, 1.98, 48, 8), _pad_ring_mat, Vector3(0.0, 0.085, 0.0))
	_add_mesh(self, "OrbPadRingOuter", _torus(2.1, 2.16, 48, 8), Visuals.col(Color(0.2, 0.25, 0.32), 0.6, 0.35, Color(0.25, 0.55, 0.95), 1.2), Vector3(0.0, 0.05, 0.0))
	# 8 emissive tick marks around the pad ring.
	for i in 8:
		var ang: float = float(i) * TAU / 8.0 + TAU / 16.0
		var tick := MeshInstance3D.new()
		tick.name = "OrbPadTick%d" % i
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, 0.035, 0.34)
		bm.material = _emitter_mat
		tick.mesh = bm
		tick.position = Vector3(cos(ang) * 2.28, 0.03, sin(ang) * 2.28)
		tick.rotation.y = -ang + PI * 0.5
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tick)
	# Swirling additive floor vortex inside the ring.
	_floor_disc = MeshInstance3D.new()
	_floor_disc.name = "OrbFloorSwirl"
	var quad := QuadMesh.new()
	quad.size = Vector2(3.55, 3.55)
	quad.material = _floor_mat
	_floor_disc.mesh = quad
	_floor_disc.position = Vector3(0.0, 0.08, 0.0)
	_floor_disc.rotation.x = -PI * 0.5
	_floor_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor_disc)


func _build_core() -> void:
	# Roiling plasma orb hovering over the pad.
	_core = MeshInstance3D.new()
	_core.name = "OrbCore"
	var sphere := SphereMesh.new()
	sphere.radius = 1.24
	sphere.height = 2.48
	sphere.radial_segments = 40
	sphere.rings = 20
	sphere.material = _orb_mat
	_core.mesh = sphere
	_core.position = Vector3(0.0, ORB_HEIGHT, 0.0)
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)
	# Additive fresnel halo shell.
	_halo = MeshInstance3D.new()
	_halo.name = "OrbHalo"
	var halo_sphere := SphereMesh.new()
	halo_sphere.radius = 1.68
	halo_sphere.height = 3.36
	halo_sphere.radial_segments = 32
	halo_sphere.rings = 16
	halo_sphere.material = _halo_mat
	_halo.mesh = halo_sphere
	_halo.position = Vector3(0.0, ORB_HEIGHT, 0.0)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)


func _build_gate() -> void:
	# Vertical gate rings facing +X (the player approaches from the spawn deck).
	_gate_facing = Node3D.new()
	_gate_facing.name = "OrbGateFacing"
	_gate_facing.position = Vector3(0.0, ORB_HEIGHT, 0.0)
	_gate_facing.rotation.y = PI * 0.5
	add_child(_gate_facing)

	var outer: MeshInstance3D = _add_mesh(_gate_facing, "OrbOuterRing", _torus(1.86, 2.06, 56, 12), _outer_ring_mat, Vector3.ZERO)
	outer.rotation.x = PI * 0.5
	var outer_trim: MeshInstance3D = _add_mesh(_gate_facing, "OrbOuterRingTrim", _torus(2.1, 2.26, 56, 10), Visuals.col(Color(0.2, 0.25, 0.34), 0.6, 0.35), Vector3.ZERO)
	outer_trim.rotation.x = PI * 0.5
	# 4 clamp blocks around the outer trim.
	for i in 4:
		var a: float = float(i) * TAU / 4.0 + TAU / 8.0
		var clamp_mi := MeshInstance3D.new()
		clamp_mi.name = "OrbRingClamp%d" % i
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.26, 0.42)
		bm.material = Visuals.col(Color(0.24, 0.29, 0.38), 0.6, 0.35)
		clamp_mi.mesh = bm
		clamp_mi.position = Vector3(cos(a) * 2.18, sin(a) * 2.18, 0.0)
		clamp_mi.rotation.z = a + PI * 0.5
		clamp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gate_facing.add_child(clamp_mi)

	# Orbiting emitter nodes (spin around the facing axis).
	_orbit_root = Node3D.new()
	_orbit_root.name = "OrbOrbitEmitters"
	_gate_facing.add_child(_orbit_root)
	for i in 8:
		var a: float = float(i) * TAU / 8.0
		var em := MeshInstance3D.new()
		em.name = "OrbEmitter%d" % i
		var bm := BoxMesh.new()
		bm.size = Vector3(0.15, 0.36, 0.18)
		bm.material = _emitter_mat
		em.mesh = bm
		em.position = Vector3(cos(a) * 2.42, sin(a) * 2.42, 0.0)
		em.rotation.z = a + PI * 0.5
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_orbit_root.add_child(em)

	# Tilted inner gyro ring.
	_inner_ring = Node3D.new()
	_inner_ring.name = "OrbInnerRing"
	_gate_facing.add_child(_inner_ring)
	var inner: MeshInstance3D = _add_mesh(_inner_ring, "OrbInnerRingMesh", _torus(1.52, 1.62, 44, 10), _inner_ring_mat, Vector3.ZERO)
	inner.rotation.x = PI * 0.5
	for i in 3:
		var a: float = float(i) * TAU / 3.0
		var stud := MeshInstance3D.new()
		stud.name = "OrbInnerStud%d" % i
		var bm := BoxMesh.new()
		bm.size = Vector3(0.26, 0.26, 0.2)
		bm.material = _emitter_mat
		stud.mesh = bm
		stud.position = Vector3(cos(a) * 1.57, sin(a) * 1.57, 0.0)
		stud.rotation.z = a
		stud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_inner_ring.add_child(stud)


func _build_beam() -> void:
	# Inviting column of light rising from the orb (clipped by the station
	# ceiling above, so it reads as a beacon shaft at any distance).
	_beam = MeshInstance3D.new()
	_beam.name = "OrbBeaconBeam"
	var cyl := CylinderMesh.new()
	# Gently widening shaft rising from the orb.
	cyl.top_radius = 0.34
	cyl.bottom_radius = 0.66
	cyl.height = 11.0
	cyl.radial_segments = 20
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.material = _beam_mat
	_beam.mesh = cyl
	_beam.position = Vector3(0.0, ORB_HEIGHT + 5.5, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)


func _build_particles() -> void:
	_motes = CPUParticles3D.new()
	_motes.name = "OrbMotes"
	_motes.amount = 34
	_motes.lifetime = 2.6
	_motes.preprocess = 1.5
	_motes.randomness = 0.7
	_motes.local_coords = false
	_motes.position = Vector3(0.0, ORB_HEIGHT, 0.0)
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = 1.9
	_motes.direction = Vector3(0.0, 1.0, 0.0)
	_motes.spread = 180.0
	_motes.initial_velocity_min = 0.15
	_motes.initial_velocity_max = 0.95
	_motes.gravity = Vector3(0.0, 0.35, 0.0)
	_motes.tangential_accel_min = 1.6
	_motes.tangential_accel_max = 3.2
	_motes.radial_accel_min = -0.8
	_motes.radial_accel_max = -0.2
	_motes.scale_amount_min = 0.55
	_motes.scale_amount_max = 1.6
	_motes.color = Color(0.6, 0.84, 1.0, 0.9)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.8, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)])
	_motes.color_ramp = grad
	var mote_mesh := QuadMesh.new()
	mote_mesh.size = Vector2(0.2, 0.2)
	mote_mesh.material = Visuals.soft(Color(1.0, 1.0, 1.0, 1.0), true)
	_motes.mesh = mote_mesh
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.visibility_aabb = AABB(Vector3(-8.0, -2.0, -8.0), Vector3(16.0, 12.0, 16.0))
	add_child(_motes)


func _build_lights() -> void:
	_main_light = OmniLight3D.new()
	_main_light.name = "OrbMainLight"
	_main_light.position = Vector3(0.0, ORB_HEIGHT + 0.5, 0.0)
	_main_light.light_color = Color(0.34, 0.62, 1.0)
	_main_light.light_energy = 3.2
	_main_light.omni_range = 17.0
	_main_light.omni_attenuation = 1.0
	_main_light.shadow_enabled = false
	add_child(_main_light)

	_violet_light = OmniLight3D.new()
	_violet_light.name = "OrbVioletLight"
	_violet_light.position = Vector3(0.9, ORB_HEIGHT + 1.1, 0.8)
	_violet_light.light_color = Color(0.58, 0.36, 1.0)
	_violet_light.light_energy = 1.7
	_violet_light.omni_range = 11.0
	_violet_light.omni_attenuation = 1.15
	_violet_light.shadow_enabled = false
	add_child(_violet_light)


# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if not _active:
		return
	_t += delta
	_fx_accum += delta
	_invite = move_toward(_invite, _invite_target, delta * 1.5)
	_surge = maxf(0.0, _surge - delta * 0.9)
	# Shader uniforms / light energies only need ~30 Hz; the plasma is driven by
	# shader TIME anyway and the motion is slow enough to stay smooth.
	if _fx_accum >= 0.033:
		_fx_accum = 0.0
		_apply_visuals()


func _apply_visuals() -> void:
	if _core == null:
		return
	var t: float = _t
	var inv: float = _invite
	var surge: float = _surge
	var beat: float = 0.5 + 0.5 * sin(t * 3.0)
	var breathe: float = 1.0 + 0.032 * sin(t * 2.6) + 0.05 * inv + 0.09 * surge
	_core.scale = Vector3(breathe, breathe, breathe)
	_core.rotation.y = t * (0.45 + 0.35 * inv)
	if _halo != null:
		var hs: float = 1.0 + 0.04 * sin(t * 1.9 + 0.7) + 0.08 * inv + 0.12 * surge
		_halo.scale = Vector3(hs, hs, hs)
		_halo.rotation.y = -t * 0.25
	# Base intensities are tuned for the legacy station's high-exposure tone
	# mapper: the roiling colours stay readable while the portal idles, then
	# ramp up strongly as the player approaches / jumps in.
	if _orb_mat != null:
		_orb_mat.set_shader_parameter(&"intensity", 0.74 + 0.12 * sin(t * 3.1) + 0.3 * inv + 0.5 * surge)
		_orb_mat.set_shader_parameter(&"invite", clampf(inv + surge, 0.0, 1.5))
	if _halo_mat != null:
		_halo_mat.set_shader_parameter(&"intensity", 0.52 + 0.16 * sin(t * 2.4) + 0.42 * inv + 0.6 * surge)
	if _beam_mat != null:
		_beam_mat.set_shader_parameter(&"intensity", 0.42 + 0.14 * beat + 0.38 * inv + 0.6 * surge)
	if _floor_mat != null:
		_floor_mat.set_shader_parameter(&"intensity", 0.8 + 0.18 * sin(t * 2.7 + 1.0) + 0.35 * inv + 0.6 * surge)
	if _floor_disc != null:
		_floor_disc.rotation.z = t * (0.35 + 0.5 * inv)
	if _orbit_root != null:
		_orbit_root.rotation.z = t * (0.75 + 0.9 * inv + 1.6 * surge)
	if _inner_ring != null:
		_inner_ring.rotation = Vector3(sin(t * 0.95) * 0.42 + 0.3 * inv, t * (0.9 + 0.7 * inv), t * 0.55)
	if _gate_facing != null:
		_gate_facing.position = Vector3(0.0, ORB_HEIGHT + 0.05 * sin(t * 1.7), 0.0)
	if _main_light != null:
		_main_light.light_energy = (2.4 + 0.35 * sin(t * 3.0) + 0.9 * inv + 1.8 * surge) * (0.45 if _reactor_mode else 1.0)
	if _violet_light != null:
		_violet_light.light_energy = 1.2 + 0.25 * sin(t * 2.1 + 0.8) + 0.7 * inv + 1.2 * surge
