extends Node3D
## Sealed far-wall door + portal antechamber that opens after the Genesis Core
## boss dies, leading back into the original research-station sector.
##
## Mounted by level/level.gd at datacenter local (0, 0, -HALL_HALF_LENGTH), i.e.
## on the inner face line of the far wall, with the chamber extending toward -Z.
## The datacenter shell leaves a matching 8 m x 10 m opening in the far wall.

signal opened()

const DOOR_HALF_WIDTH: float = 4.0
const DOOR_HEIGHT: float = 10.0
const CHAMBER_DEPTH: float = 11.6
const OPEN_DURATION: float = 1.9
const PASSABLE_RATIO: float = 0.86
## Collision drops once the panels have cleared enough of the opening.
const BLOCKER_RELEASE_RATIO: float = 0.68
## Trigger volume inside the chamber (local Z is negative behind the far wall).
const TRIGGER_NEAR_Z: float = -2.0
const TRIGGER_FAR_Z: float = -11.35
const TRIGGER_HALF_X: float = 3.95
const TRIGGER_MIN_Y: float = -1.0
const TRIGGER_MAX_Y: float = 10.5
const PANEL_TRAVEL: float = 4.85

const LOCKED_COLOR: Color = Color(1.0, 0.42, 0.1)
const OPEN_COLOR: Color = Color(0.12, 0.72, 1.0)
const STRIP_OPEN_COLOR: Color = Color(0.3, 0.76, 1.0)

const PORTAL_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float open_amount = 0.0;
uniform float pulse = 1.0;
uniform vec3 color_locked : source_color = vec3(1.0, 0.42, 0.1);
uniform vec3 color_open_a : source_color = vec3(0.08, 0.62, 1.0);
uniform vec3 color_open_b : source_color = vec3(0.45, 0.3, 1.0);
uniform vec3 color_open_c : source_color = vec3(0.8, 0.97, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float t = TIME;
	// Locked: dark armored glass with slow amber scan rings and sweep bar.
	float ring = pow(0.5 + 0.5 * sin(r * 26.0 - t * 2.2), 8.0);
	float sweep = smoothstep(0.88, 1.0, sin(p.y * 9.0 - t * 1.7) * 0.5 + 0.5);
	float hex = step(0.42, fract((p.x + p.y) * 6.0)) * 0.04;
	vec3 locked = vec3(0.018, 0.024, 0.036);
	locked += color_locked * (0.25 * ring * (1.0 - r * 0.6) + 0.35 * sweep * (1.0 - r) + hex);
	locked += vec3(0.035, 0.05, 0.075) * pow(1.0 - r, 2.0);
	// Open: swirling cyan/violet vortex with bright core and pulsing rim.
	float swirl = ang * 3.0 + r * 9.0 - t * (1.4 + (1.0 - r) * 2.2);
	float arms = 0.5 + 0.5 * sin(swirl * 2.0);
	float arms2 = 0.5 + 0.5 * sin(ang * 5.0 - t * 1.3 + r * 15.0);
	float core = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	vec3 vortex = mix(color_open_a, color_open_b, clamp(r * 0.65 + arms * 0.25, 0.0, 1.0));
	float streak = pow(arms * arms2, 3.0);
	vortex = mix(vortex, color_open_c, clamp(core * 0.85 + streak * 0.55, 0.0, 1.0));
	vortex *= 0.42 + 0.62 * core + 0.45 * streak;
	float rim = smoothstep(0.62, 1.0, r);
	vortex += color_open_a * rim * (0.85 + 0.45 * sin(t * 3.5 + ang * 4.0));
	vortex *= 1.15 + 0.18 * (pulse - 1.0);
	// Energy grows from the centre outward as the gate unlocks.
	float reveal = smoothstep(1.02, 0.55, r + (1.0 - clamp(open_amount, 0.0, 1.0)) * 1.35);
	float mix_open = clamp(open_amount * 1.3, 0.0, 1.0) * reveal;
	vec3 col = mix(locked, vortex, mix_open);
	// Soft dark glass rim so the disc sits cleanly inside the gate ring.
	col *= 1.0 - 0.35 * smoothstep(0.9, 1.0, r);
	ALBEDO = col;
}
"""

const HAZARD_SHADER_CODE: String = """
shader_type spatial;
uniform vec3 stripe_a : source_color = vec3(0.95, 0.55, 0.1);
uniform vec3 stripe_b : source_color = vec3(0.04, 0.05, 0.07);
uniform float stripe_freq = 3.2;
uniform float glow = 0.12;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float coord = wp.x * 0.95 + wp.z * 0.95 + wp.y * 0.45;
	float s = smoothstep(0.42, 0.5, fract(coord * stripe_freq)) - smoothstep(0.92, 1.0, fract(coord * stripe_freq));
	ALBEDO = mix(stripe_b, stripe_a, s);
	EMISSION = stripe_a * glow * s;
	ROUGHNESS = 0.45;
	METALLIC = 0.25;
}
"""

var door_open: bool = false
var open_progress: float = 0.0
var opened_emitted: bool = false

var _panel_left: Node3D = null
var _panel_right: Node3D = null
var _blocker_body: StaticBody3D = null
var _blocker_shape: CollisionShape3D = null
var _blocker_released: bool = false
var _glow_mat: StandardMaterial3D = null
var _chevron_mat: StandardMaterial3D = null
var _seal_mat: StandardMaterial3D = null
var _strip_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null
var _portal_mat: ShaderMaterial = null
var _hazard_mat: ShaderMaterial = null
var _portal_screen: MeshInstance3D = null
var _seal_root: Node3D = null
var _title_label: Label3D = null
var _status_label: Label3D = null
var _gate_label: Label3D = null
var _door_light: OmniLight3D = null
var _chamber_light: OmniLight3D = null
var _portal_light: OmniLight3D = null
var _dust: CPUParticles3D = null
var _motes: CPUParticles3D = null
var _frame_mat: StandardMaterial3D = null
var _pulse_time: float = 0.0
var _open_tween: Tween = null


func _ready() -> void:
	_make_materials()
	_build_frame()
	_build_chamber()
	_build_gate()
	_build_door_panels()
	_build_seal()
	_build_controls_and_fx()
	_apply_open_visuals(0.0)
	_update_labels()
	set_process(true)


func is_open() -> bool:
	return door_open


func is_locked() -> bool:
	return not door_open


func is_passable() -> bool:
	return door_open and _blocker_released and open_progress >= PASSABLE_RATIO


func get_open_progress() -> float:
	return open_progress


func get_panel_left_x() -> float:
	return _panel_left.position.x if _panel_left != null and is_instance_valid(_panel_left) else 0.0


func get_panel_right_x() -> float:
	return _panel_right.position.x if _panel_right != null and is_instance_valid(_panel_right) else 0.0


func get_trigger_world_center() -> Vector3:
	return to_global(Vector3(0.0, 1.0, -4.0))


func is_point_in_trigger(world_point: Vector3) -> bool:
	if not is_passable():
		return false
	var local: Vector3 = to_local(world_point)
	if absf(local.x) > TRIGGER_HALF_X:
		return false
	if local.z > TRIGGER_NEAR_Z or local.z < TRIGGER_FAR_Z:
		return false
	if local.y < TRIGGER_MIN_Y or local.y > TRIGGER_MAX_Y:
		return false
	return true


## Unlocks and opens the door with a dramatic slide, glow surge and dust burst.
## Idempotent: safe to call from multiple defeat hooks.
func open_door() -> void:
	if door_open:
		return
	door_open = true
	_update_labels()
	if _dust != null and is_instance_valid(_dust):
		_dust.restart()
		_dust.emitting = true
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = create_tween()
	_open_tween.tween_method(_set_open_progress, 0.0, 1.0, OPEN_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _set_open_progress(value: float) -> void:
	open_progress = clampf(value, 0.0, 1.0)
	_apply_open_visuals(open_progress)
	if not _blocker_released and open_progress >= BLOCKER_RELEASE_RATIO:
		_release_blocker()
	if not opened_emitted and open_progress >= 0.999:
		opened_emitted = true
		opened.emit()


func _release_blocker() -> void:
	_blocker_released = true
	if _blocker_body != null and is_instance_valid(_blocker_body):
		_blocker_body.collision_layer = 0
		_blocker_body.collision_mask = 0
	if _blocker_shape != null and is_instance_valid(_blocker_shape):
		_blocker_shape.set_deferred(&"disabled", true)


func _apply_open_visuals(progress: float) -> void:
	if _panel_left != null and is_instance_valid(_panel_left):
		_panel_left.position.x = -(DOOR_HALF_WIDTH * 0.5) - PANEL_TRAVEL * progress
	if _panel_right != null and is_instance_valid(_panel_right):
		_panel_right.position.x = (DOOR_HALF_WIDTH * 0.5) + PANEL_TRAVEL * progress
	if _portal_screen != null and is_instance_valid(_portal_screen):
		_portal_screen.visible = true
	if _portal_mat != null:
		_portal_mat.set_shader_parameter(&"open_amount", progress)
	if _hazard_mat != null:
		_hazard_mat.set_shader_parameter(&"glow", lerpf(0.1, 0.4, clampf(progress * 2.0, 0.0, 1.0)))


func _process(delta: float) -> void:
	_pulse_time += delta
	var t: float = _pulse_time
	var p: float = clampf(open_progress, 0.0, 1.0)
	var color: Color = LOCKED_COLOR.lerp(OPEN_COLOR, clampf(p * 2.2, 0.0, 1.0))
	var idle: float = 0.5 + 0.5 * sin(t * 2.0)
	var surge: float = sin(PI * p) if door_open else 0.0

	# --- Frame rails, panel seams, floor guides, seal emblem -----------------
	var rail_energy: float = lerpf(1.05, 1.55, p) + 0.2 * idle + surge * 1.7
	if _glow_mat != null:
		_glow_mat.emission = color
		_glow_mat.albedo_color = color.darkened(0.55)
		_glow_mat.emission_energy_multiplier = rail_energy
	if _chevron_mat != null:
		_chevron_mat.emission = color
		_chevron_mat.albedo_color = color.darkened(0.55)
		_chevron_mat.emission_energy_multiplier = lerpf(0.95, 1.45, p) + 0.2 * idle + surge * 0.8
	if _seal_mat != null:
		_seal_mat.emission = color
		_seal_mat.albedo_color = color.darkened(0.5)
		_seal_mat.emission_energy_multiplier = lerpf(1.45, 2.1, p) + 0.4 * idle + surge * 2.6
	if _strip_mat != null:
		var strip_color: Color = Color(1.0, 0.5, 0.16).lerp(STRIP_OPEN_COLOR, clampf(p * 2.0, 0.0, 1.0))
		_strip_mat.emission = strip_color
		_strip_mat.albedo_color = strip_color.darkened(0.6)
		_strip_mat.emission_energy_multiplier = lerpf(0.5, 1.25, p) + 0.12 * sin(t * 2.4 - 0.6) + surge * 0.6
	if _ring_mat != null:
		_ring_mat.emission = color
		_ring_mat.albedo_color = color.darkened(0.55)
		_ring_mat.emission_energy_multiplier = lerpf(0.85, 1.45, p) + 0.18 * sin(t * 2.1) + surge * 1.3
	if _portal_mat != null:
		_portal_mat.set_shader_parameter(&"pulse", 1.0 + 0.35 * sin(t * 3.1) + surge * 1.4)
	if _hazard_mat != null:
		_hazard_mat.set_shader_parameter(&"stripe_a", LOCKED_COLOR.lerp(STRIP_OPEN_COLOR, clampf(p * 2.0, 0.0, 1.0)).lightened(0.05))

	# --- Seal emblem: wobbles while locked, spins open and shrinks away ------
	if _seal_root != null and is_instance_valid(_seal_root):
		var dissolve: float = clampf(p / 0.5, 0.0, 1.0)
		var pop: float = 1.0 + 0.14 * sin(dissolve * PI)
		var s: float = maxf(0.001, (1.0 - smoothstep(0.0, 1.0, dissolve)) * pop)
		_seal_root.scale = Vector3(s, s, s)
		_seal_root.visible = dissolve < 0.995
		_seal_root.rotation.z = sin(t * 0.85) * 0.045 * (1.0 - dissolve) + dissolve * 0.85

	# --- Dynamic lights ------------------------------------------------------
	if _door_light != null and is_instance_valid(_door_light):
		_door_light.light_color = color
		_door_light.light_energy = lerpf(2.7, 4.0, p) + 0.35 * idle + surge * 0.9
	if _chamber_light != null and is_instance_valid(_chamber_light):
		_chamber_light.light_color = color.lerp(STRIP_OPEN_COLOR, 0.45 * p)
		_chamber_light.light_energy = lerpf(1.45, 3.6, p) + 0.18 * sin(t * 2.1) + surge * 0.5
	if _portal_light != null and is_instance_valid(_portal_light):
		_portal_light.light_color = color
		_portal_light.light_energy = lerpf(1.3, 4.4, p) + 0.3 * sin(t * 2.7) + surge * 0.9

	# --- Status typography pulse while locked; steady bright once unlocked ---
	if _status_label != null and is_instance_valid(_status_label):
		if door_open:
			_status_label.modulate = Color(0.58, 1.0, 0.88, 1.0).lerp(Color(0.55, 0.92, 1.0, 1.0), 0.5)
		else:
			_status_label.modulate = Color(1.0, 0.56, 0.24, 1.0).lerp(Color(1.0, 0.82, 0.52, 1.0), 0.5 + 0.5 * sin(t * 2.6))
	if _title_label != null and is_instance_valid(_title_label):
		_title_label.modulate = Color(0.62, 0.72, 0.84, 0.95).lerp(Color(0.7, 0.93, 1.0, 1.0), clampf(p * 2.0, 0.0, 1.0))
	if _gate_label != null and is_instance_valid(_gate_label):
		_gate_label.modulate = Color(0.62, 0.72, 0.84, 0.9) if not door_open else Color(0.66, 0.92, 1.0, 1.0)


func _make_materials() -> void:
	_frame_mat = _standard_mat(Color(0.15, 0.185, 0.24), 0.42, 0.42)
	_glow_mat = _glow_mat_new(LOCKED_COLOR, 1.5)
	_chevron_mat = _glow_mat_new(LOCKED_COLOR, 1.1)
	_seal_mat = _glow_mat_new(LOCKED_COLOR, 1.8)
	_strip_mat = _glow_mat_new(Color(1.0, 0.55, 0.2), 0.6)
	_ring_mat = _glow_mat_new(LOCKED_COLOR, 1.2)
	_portal_mat = ShaderMaterial.new()
	var portal_shader := Shader.new()
	portal_shader.code = PORTAL_SHADER_CODE
	_portal_mat.shader = portal_shader
	_portal_mat.set_shader_parameter(&"open_amount", 0.0)
	_portal_mat.set_shader_parameter(&"pulse", 1.0)
	_hazard_mat = ShaderMaterial.new()
	var hazard_shader := Shader.new()
	hazard_shader.code = HAZARD_SHADER_CODE
	_hazard_mat.shader = hazard_shader
	_hazard_mat.set_shader_parameter(&"stripe_freq", 1.6)


func _standard_mat(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


func _glow_mat_new(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.5)
	mat.metallic = 0.1
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _add_box_node(node_name: String, size: Vector3, pos: Vector3, mat: Material, parent: Node = null, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if parent == null:
		parent = self
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_torus_node(node_name: String, inner_r: float, outer_r: float, pos: Vector3, mat: Material, rot: Vector3, parent: Node = null) -> MeshInstance3D:
	if parent == null:
		parent = self
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_r
	mesh.outer_radius = outer_r
	mesh.rings = 40
	mesh.ring_segments = 14
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_static_box(node_name: String, size: Vector3, pos: Vector3, layer: int = 1, parent: Node = null) -> StaticBody3D:
	if parent == null:
		parent = self
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = pos
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _build_frame() -> void:
	# Heavy doorway frame sitting on the hall face of the far wall. Local +Z
	# points back into the datacenter hall, local -Z goes through the doorway.
	var trim_mat: StandardMaterial3D = _standard_mat(Color(0.2, 0.24, 0.31), 0.45, 0.38)
	var inset_mat: StandardMaterial3D = _standard_mat(Color(0.09, 0.115, 0.155), 0.4, 0.46)
	var pillar_w: float = 0.78
	for side in [-1.0, 1.0]:
		var px: float = side * (DOOR_HALF_WIDTH + pillar_w * 0.5)
		_add_box_node("LegacyDoorPillar", Vector3(pillar_w, DOOR_HEIGHT + 0.75, 1.05), Vector3(px, (DOOR_HEIGHT + 0.75) * 0.5, 0.18), _frame_mat)
		# Armored foot + cap blocks break up the silhouette.
		_add_box_node("LegacyDoorPillarFoot", Vector3(pillar_w + 0.28, 0.7, 1.26), Vector3(px, 0.35, 0.24), trim_mat)
		_add_box_node("LegacyDoorPillarCap", Vector3(pillar_w + 0.22, 0.42, 1.2), Vector3(px, DOOR_HEIGHT - 0.19, 0.22), trim_mat)
		# Recessed armor plates on the pillar face.
		_add_box_node("LegacyDoorPillarPlateLow", Vector3(pillar_w - 0.26, 3.1, 0.1), Vector3(px, 3.0, 0.72), inset_mat)
		_add_box_node("LegacyDoorPillarPlateHigh", Vector3(pillar_w - 0.26, 2.3, 0.1), Vector3(px, 8.1, 0.72), inset_mat)
		_add_box_node("LegacyDoorPillarBand", Vector3(pillar_w + 0.04, 0.2, 1.1), Vector3(px, 5.0, 0.2), trim_mat)
		# Vertical glow rail on the hall face.
		_add_box_node("LegacyDoorGlowRail", Vector3(0.11, DOOR_HEIGHT - 1.9, 0.07), Vector3(px, DOOR_HEIGHT * 0.5 + 0.06, 0.75), _glow_mat)
		# Hazard chevron bars on the pillar face between jamb and glow rail.
		for i in 5:
			var cy: float = 1.55 + float(i) * 1.55
			_add_box_node("LegacyDoorChevron", Vector3(0.3, 0.14, 0.05), Vector3(side * (DOOR_HALF_WIDTH + 0.19), cy, 0.74), _chevron_mat)
		# Small outer warning strips on the hall wall flanking the frame.
		_add_box_node("LegacyDoorSideMarker", Vector3(0.1, 3.4, 0.08), Vector3(side * (DOOR_HALF_WIDTH + pillar_w + 0.42), 5.4, 0.68), _chevron_mat)
	# Lintel spans the 8 m opening with its underside at y = DOOR_HEIGHT.
	_add_box_node("LegacyDoorLintel", Vector3(DOOR_HALF_WIDTH * 2.0 + pillar_w * 2.0 + 0.4, 0.78, 1.05), Vector3(0.0, DOOR_HEIGHT + 0.39, 0.18), _frame_mat)
	_add_box_node("LegacyDoorHeaderTrim", Vector3(DOOR_HALF_WIDTH * 2.0 + pillar_w * 2.0 + 1.1, 0.3, 1.22), Vector3(0.0, DOOR_HEIGHT + 0.9, 0.22), trim_mat)
	_add_box_node("LegacyDoorHeaderGlow", Vector3(DOOR_HALF_WIDTH * 2.0 - 0.5, 0.09, 0.07), Vector3(0.0, DOOR_HEIGHT + 0.22, 0.74), _glow_mat)
	# Threshold plate flush on the floor + hazard apron spreading into the hall.
	_add_box_node("LegacyDoorThreshold", Vector3(DOOR_HALF_WIDTH * 2.0, 0.03, 0.5), Vector3(0.0, 0.015, 0.24), trim_mat)
	_add_box_node("LegacyDoorHazardApron", Vector3(DOOR_HALF_WIDTH * 2.0 + 0.9, 0.024, 1.15), Vector3(0.0, 0.012, 1.11), _hazard_mat)
	# Signage board above the lintel: gives the labels a physical home and keeps
	# them inside the doorway's width so nothing clips at the hall ceiling.
	# The datacenter far-wall face sits at local z = 0.6, so the board projects
	# toward the hall (z 0.6 .. 1.03) with the labels floating just in front.
	_add_box_node("LegacyDoorSignBoard", Vector3(10.6, 2.3, 0.36), Vector3(0.0, 12.32, 0.78), trim_mat)
	_add_box_node("LegacyDoorSignInset", Vector3(10.24, 1.95, 0.07), Vector3(0.0, 12.32, 0.955), inset_mat)
	_add_box_node("LegacyDoorSignCapTop", Vector3(10.92, 0.12, 0.48), Vector3(0.0, 13.53, 0.8), _frame_mat)
	_add_box_node("LegacyDoorSignCapBottom", Vector3(10.92, 0.12, 0.48), Vector3(0.0, 11.11, 0.8), _frame_mat)
	_add_box_node("LegacyDoorSignGlowTop", Vector3(10.1, 0.05, 0.06), Vector3(0.0, 13.38, 1.0), _glow_mat)
	_add_box_node("LegacyDoorSignGlowBottom", Vector3(10.1, 0.05, 0.06), Vector3(0.0, 11.26, 1.0), _glow_mat)
	# Corner indicator lamps on the board frame.
	for side in [-1.0, 1.0]:
		_add_box_node("LegacyDoorSignLamp", Vector3(0.3, 0.1, 0.07), Vector3(side * 4.7, 13.45, 0.79), _chevron_mat)
	# Mounting brackets tying the sign board back to the lintel / wall.
	for side in [-1.0, 1.0]:
		_add_box_node("LegacyDoorSignBracket", Vector3(0.34, 0.62, 0.62), Vector3(side * 4.3, 10.94, 0.5), _frame_mat)


func _build_chamber() -> void:
	# Corridor behind the far wall: 8 m wide, 10 m tall, ~11.6 m deep.
	var wall_mat: StandardMaterial3D = _standard_mat(Color(0.17, 0.21, 0.275), 0.32, 0.5)
	var floor_mat: StandardMaterial3D = _standard_mat(Color(0.17, 0.2, 0.26), 0.38, 0.34)
	var ceil_mat: StandardMaterial3D = _standard_mat(Color(0.13, 0.16, 0.21), 0.3, 0.55)
	var trim_mat: StandardMaterial3D = _standard_mat(Color(0.23, 0.28, 0.35), 0.45, 0.38)
	var panel_mat: StandardMaterial3D = _standard_mat(Color(0.1, 0.13, 0.175), 0.35, 0.46)
	var runner_mat: StandardMaterial3D = _standard_mat(Color(0.24, 0.28, 0.34), 0.5, 0.24)
	var depth: float = CHAMBER_DEPTH
	var zc: float = -depth * 0.5
	# Visual shell.
	_add_box_node("LegacyPortalFloor", Vector3(DOOR_HALF_WIDTH * 2.0 + 1.2, 0.4, depth), Vector3(0.0, -0.2, zc), floor_mat)
	_add_box_node("LegacyPortalCeiling", Vector3(DOOR_HALF_WIDTH * 2.0 + 1.2, 0.5, depth), Vector3(0.0, DOOR_HEIGHT + 0.25, zc), ceil_mat)
	for side in [-1.0, 1.0]:
		_add_box_node("LegacyPortalWall", Vector3(0.55, DOOR_HEIGHT, depth), Vector3(side * (DOOR_HALF_WIDTH + 0.275), DOOR_HEIGHT * 0.5, zc), wall_mat)
		_add_box_node("LegacyPortalWallTrim", Vector3(0.14, 0.3, depth - 0.5), Vector3(side * (DOOR_HALF_WIDTH - 0.07), 0.36, zc), _frame_mat)
		_add_box_node("LegacyPortalWallTrimTop", Vector3(0.14, 0.3, depth - 0.5), Vector3(side * (DOOR_HALF_WIDTH - 0.07), DOOR_HEIGHT - 0.36, zc), _frame_mat)
		# Floor guide strips running toward the portal screen.
		_add_box_node("LegacyPortalFloorGuide", Vector3(0.09, 0.025, depth - 1.4), Vector3(side * 2.75, 0.018, zc), _glow_mat)
		# Wall bay ribs + inset panels + vertical light conduits.
		for i in 4:
			var rib_z: float = -1.75 - float(i) * 2.72
			_add_box_node("LegacyPortalWallRib", Vector3(0.2, DOOR_HEIGHT - 0.9, 0.42), Vector3(side * (DOOR_HALF_WIDTH - 0.1), DOOR_HEIGHT * 0.5, rib_z), trim_mat)
		for i in 3:
			var bay_z: float = -3.11 - float(i) * 2.72
			_add_box_node("LegacyPortalWallPanel", Vector3(0.07, 2.5, 2.05), Vector3(side * (DOOR_HALF_WIDTH - 0.035), 2.5, bay_z), panel_mat)
			_add_box_node("LegacyPortalWallPanelHigh", Vector3(0.07, 2.5, 2.05), Vector3(side * (DOOR_HALF_WIDTH - 0.035), 7.25, bay_z), panel_mat)
			_add_box_node("LegacyPortalWallRail", Vector3(0.16, 0.16, 2.3), Vector3(side * (DOOR_HALF_WIDTH - 0.08), 5.05, bay_z), trim_mat)
			_add_box_node("LegacyPortalWallLight", Vector3(0.07, 3.6, 0.13), Vector3(side * (DOOR_HALF_WIDTH - 0.095), 5.05, bay_z), _strip_mat)
			# Ceiling lamp housings + light bars per bay (hung from the ceiling).
			_add_box_node("LegacyPortalCeilingLampHousing", Vector3(0.68, 0.12, 1.72), Vector3(side * 1.85, DOOR_HEIGHT - 0.07, bay_z), trim_mat)
			_add_box_node("LegacyPortalCeilingLamp", Vector3(0.48, 0.07, 1.5), Vector3(side * 1.85, DOOR_HEIGHT - 0.145, bay_z), _strip_mat)
		# Ceiling ribs add depth / speed cue at the doorway.
		for i in 4:
			var rib_z: float = -1.7 - float(i) * 2.75
			_add_box_node("LegacyPortalRib", Vector3(DOOR_HALF_WIDTH * 2.0, 0.42, 0.45), Vector3(0.0, DOOR_HEIGHT - 0.21, rib_z), _frame_mat)
		# Floor chevron arrows pointing down the corridor toward the gate.
		for i in 3:
			var arrow_z: float = -3.1 - float(i) * 2.72
			_add_box_node("LegacyPortalFloorArrow", Vector3(0.62, 0.014, 0.1), Vector3(-0.2, 0.024, arrow_z), _strip_mat, null, Vector3(0.0, -0.62, 0.0))
			_add_box_node("LegacyPortalFloorArrow", Vector3(0.62, 0.014, 0.1), Vector3(0.2, 0.024, arrow_z), _strip_mat, null, Vector3(0.0, 0.62, 0.0))
	_add_box_node("LegacyPortalBackWall", Vector3(DOOR_HALF_WIDTH * 2.0 + 1.2, DOOR_HEIGHT + 0.5, 0.6), Vector3(0.0, DOOR_HEIGHT * 0.5, -depth - 0.05), ceil_mat)
	# Central glossy walkway runner + expansion joints + hazard mat at the gate.
	_add_box_node("LegacyPortalFloorRunner", Vector3(4.6, 0.02, depth - 0.75), Vector3(0.0, 0.01, zc - 0.1), runner_mat)
	for i in 4:
		var joint_z: float = -2.6 - float(i) * 2.4
		_add_box_node("LegacyPortalFloorJoint", Vector3(DOOR_HALF_WIDTH * 2.0 - 0.5, 0.024, 0.07), Vector3(0.0, 0.016, joint_z), panel_mat)
	_add_box_node("LegacyPortalGateHazardStrip", Vector3(6.4, 0.026, 0.42), Vector3(0.0, 0.028, -10.62), _hazard_mat)
	# Collision shell (layer 1 = world solid, same as the datacenter shell).
	_add_static_box("LegacyPortalFloorBody", Vector3(DOOR_HALF_WIDTH * 2.0, 1.0, depth), Vector3(0.0, -0.5, zc))
	_add_static_box("LegacyPortalCeilingBody", Vector3(DOOR_HALF_WIDTH * 2.0, 0.8, depth), Vector3(0.0, DOOR_HEIGHT + 0.4, zc))
	for side in [-1.0, 1.0]:
		_add_static_box("LegacyPortalSideWallBody", Vector3(0.8, DOOR_HEIGHT + 2.0, depth), Vector3(side * (DOOR_HALF_WIDTH + 0.4), DOOR_HEIGHT * 0.5, zc))
	_add_static_box("LegacyPortalBackWallBody", Vector3(DOOR_HALF_WIDTH * 2.0 + 1.6, DOOR_HEIGHT + 2.0, 0.9), Vector3(0.0, DOOR_HEIGHT * 0.5, -depth - 0.35))


func _build_gate() -> void:
	# Sector gate set into the chamber's end wall: armored frame, glowing lock
	# ring with clamp blocks, and an animated vortex surface behind it.
	var depth: float = CHAMBER_DEPTH
	var trim_mat: StandardMaterial3D = _standard_mat(Color(0.22, 0.27, 0.34), 0.45, 0.38)
	var inset_mat: StandardMaterial3D = _standard_mat(Color(0.085, 0.11, 0.15), 0.35, 0.46)
	var gate_z: float = -depth + 0.52
	var gate_y: float = 4.55
	for side in [-1.0, 1.0]:
		_add_box_node("LegacyGatePillar", Vector3(0.46, 7.9, 0.36), Vector3(side * 3.22, 4.6, gate_z - 0.05), trim_mat)
		_add_box_node("LegacyGatePillarFoot", Vector3(0.66, 0.62, 0.5), Vector3(side * 3.22, 0.31, gate_z - 0.02), _frame_mat)
		_add_box_node("LegacyGatePillarGlow", Vector3(0.07, 6.1, 0.06), Vector3(side * 3.22, 4.55, gate_z + 0.17), _strip_mat)
		# Angled corner armor giving the frame an octagonal silhouette.
		_add_box_node("LegacyGateCornerArmor", Vector3(0.62, 0.3, 0.42), Vector3(side * 2.55, 8.28, gate_z - 0.02), _frame_mat, null, Vector3(0.0, 0.0, side * 0.72))
		_add_box_node("LegacyGateCornerArmorLow", Vector3(0.62, 0.3, 0.42), Vector3(side * 2.55, 0.82, gate_z - 0.02), _frame_mat, null, Vector3(0.0, 0.0, -side * 0.72))
	_add_box_node("LegacyGateBeam", Vector3(6.92, 0.44, 0.36), Vector3(0.0, 8.6, gate_z - 0.05), trim_mat)
	_add_box_node("LegacyGateBeamGlow", Vector3(5.4, 0.07, 0.06), Vector3(0.0, 8.6, gate_z + 0.15), _strip_mat)
	_add_box_node("LegacyGateRecess", Vector3(6.4, 8.3, 0.1), Vector3(0.0, 4.55, gate_z - 0.24), inset_mat)
	# Lock ring + clamp blocks around the vortex.
	_add_torus_node("LegacyGateRing", 2.42, 2.92, Vector3(0.0, gate_y, gate_z + 0.14), _ring_mat, Vector3(PI * 0.5, 0.0, 0.0))
	_add_torus_node("LegacyGateRingOuter", 3.16, 3.3, Vector3(0.0, gate_y, gate_z + 0.06), trim_mat, Vector3(PI * 0.5, 0.0, 0.0))
	for i in 8:
		var ang: float = float(i) * TAU / 8.0 + TAU / 16.0
		var bx: float = cos(ang) * 2.94
		var by: float = gate_y + sin(ang) * 2.94
		_add_box_node("LegacyGateClamp", Vector3(0.42, 0.24, 0.34), Vector3(bx, by, gate_z + 0.16), trim_mat, null, Vector3(0.0, 0.0, ang + PI * 0.5))
		if i % 2 == 0:
			_add_box_node("LegacyGateClampLight", Vector3(0.2, 0.07, 0.06), Vector3(bx, by, gate_z + 0.34), _chevron_mat, null, Vector3(0.0, 0.0, ang + PI * 0.5))
	# Vortex surface (disc clipped inside the ring).
	_portal_screen = MeshInstance3D.new()
	_portal_screen.name = "LegacyPortalScreen"
	var quad := QuadMesh.new()
	quad.size = Vector2(5.9, 5.9)
	quad.material = _portal_mat
	_portal_screen.mesh = quad
	_portal_screen.position = Vector3(0.0, gate_y, gate_z + 0.18)
	_portal_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_portal_screen)


func _build_door_panels() -> void:
	var panel_mat: StandardMaterial3D = _standard_mat(Color(0.22, 0.26, 0.33), 0.28, 0.42)
	var inset_mat: StandardMaterial3D = _standard_mat(Color(0.105, 0.13, 0.175), 0.28, 0.48)
	var panel_w: float = DOOR_HALF_WIDTH - 0.02
	var panel_h: float = DOOR_HEIGHT - 0.02
	for side in [-1.0, 1.0]:
		var panel := Node3D.new()
		panel.name = "LegacyDoorPanelLeft" if side < 0.0 else "LegacyDoorPanelRight"
		panel.position = Vector3(side * (panel_w * 0.5 + 0.01), 0.0, -0.05)
		add_child(panel)
		# Main armored slab, bottom at y = 0.01, top just under the lintel.
		_add_box_node("Slab", Vector3(panel_w, panel_h, 0.34), Vector3(0.0, panel_h * 0.5 + 0.01, 0.0), panel_mat, panel)
		# Recessed face plates give the door a heavy blast-door read.
		for i in 3:
			_add_box_node("Plate", Vector3(panel_w - 0.7, 2.25, 0.08), Vector3(0.0, 1.75 + float(i) * 3.05, 0.2), inset_mat, panel)
		# Raised outer edge frame + horizontal reinforcing ribs.
		_add_box_node("EdgeFrameInner", Vector3(0.16, panel_h - 0.3, 0.09), Vector3(-side * (panel_w * 0.5 - 0.1), panel_h * 0.5, 0.185), _frame_mat, panel)
		_add_box_node("EdgeFrameSeam", Vector3(0.2, panel_h - 0.12, 0.1), Vector3(side * (panel_w * 0.5 - 0.1), panel_h * 0.5, 0.19), _frame_mat, panel)
		for i in 2:
			_add_box_node("CrossRib", Vector3(panel_w - 0.46, 0.16, 0.1), Vector3(0.0, 3.27 + float(i) * 3.05, 0.2), _frame_mat, panel)
		# Hazard stripe band along the bottom of each leaf.
		_add_box_node("HazardBand", Vector3(panel_w - 0.5, 0.5, 0.07), Vector3(0.0, 0.42, 0.215), _hazard_mat, panel)
		# Glowing seam rails and a center lock bar per panel.
		_add_box_node("SeamRailOuter", Vector3(0.1, panel_h - 1.8, 0.06), Vector3(side * (panel_w * 0.5 - 0.48), panel_h * 0.5, 0.225), _glow_mat, panel)
		_add_box_node("SeamRailInner", Vector3(0.08, panel_h - 2.6, 0.06), Vector3(-side * (panel_w * 0.5 - 0.32), panel_h * 0.5, 0.225), _glow_mat, panel)
		_add_box_node("LockBar", Vector3(panel_w - 1.15, 0.13, 0.07), Vector3(0.0, 6.62, 0.245), _glow_mat, panel)
		_add_box_node("LockBarTop", Vector3(panel_w - 1.15, 0.11, 0.07), Vector3(0.0, 9.12, 0.245), _glow_mat, panel)
		_add_box_node("LockBarBottom", Vector3(panel_w - 1.15, 0.11, 0.07), Vector3(0.0, 1.42, 0.245), _glow_mat, panel)
		if side < 0.0:
			_panel_left = panel
		else:
			_panel_right = panel
	# Shared blocker body keeps the whole doorway solid while sealed.
	_blocker_body = _add_static_box("LegacyDoorBlocker", Vector3(DOOR_HALF_WIDTH * 2.0 + 0.4, DOOR_HEIGHT + 0.4, 0.5), Vector3(0.0, DOOR_HEIGHT * 0.5, -0.4))
	_blocker_shape = _blocker_body.get_node(^"CollisionShape3D") as CollisionShape3D


func _build_seal() -> void:
	# Central vault-seal emblem spanning both leaves: clearly reads "locked"
	# while sealed, then spins apart and shrinks away as the door unlocks.
	var trim_mat: StandardMaterial3D = _standard_mat(Color(0.22, 0.27, 0.34), 0.45, 0.38)
	_seal_root = Node3D.new()
	_seal_root.name = "LegacyDoorSeal"
	_seal_root.position = Vector3(0.0, 5.35, 0.34)
	add_child(_seal_root)
	_add_torus_node("SealRing", 1.02, 1.3, Vector3.ZERO, _seal_mat, Vector3(PI * 0.5, 0.0, 0.0), _seal_root)
	_add_torus_node("SealRingInner", 0.64, 0.74, Vector3(0.0, 0.0, 0.03), trim_mat, Vector3(PI * 0.5, 0.0, 0.0), _seal_root)
	_add_box_node("SealGlyphVLeft", Vector3(0.15, 0.92, 0.1), Vector3(-0.3, 0.0, 0.04), _seal_mat, _seal_root)
	_add_box_node("SealGlyphVRight", Vector3(0.15, 0.92, 0.1), Vector3(0.3, 0.0, 0.04), _seal_mat, _seal_root)
	_add_box_node("SealGlyphBar", Vector3(0.74, 0.15, 0.1), Vector3(0.0, 0.0, 0.04), _seal_mat, _seal_root)
	_add_box_node("SealGlyphDiamond", Vector3(0.3, 0.3, 0.09), Vector3(0.0, 0.0, 0.05), trim_mat, _seal_root, Vector3(0.0, 0.0, PI * 0.25))
	for i in 6:
		var ang: float = float(i) * TAU / 6.0
		var bx: float = cos(ang) * 1.62
		var by: float = sin(ang) * 1.62
		_add_box_node("SealClamp", Vector3(0.42, 0.2, 0.2), Vector3(bx, by, 0.0), trim_mat, _seal_root, Vector3(0.0, 0.0, ang))
		_add_box_node("SealClampLight", Vector3(0.22, 0.06, 0.05), Vector3(bx, by, 0.13), _seal_mat, _seal_root, Vector3(0.0, 0.0, ang))


func _update_labels() -> void:
	if _status_label != null and is_instance_valid(_status_label):
		_status_label.visible = false
	if _title_label != null and is_instance_valid(_title_label):
		_title_label.text = "ORIGINAL SECTOR // RESEARCH STATION"
	if _status_label != null and is_instance_valid(_status_label):
		if door_open:
			_status_label.text = "ACCESS GRANTED // SECTOR GATE ONLINE"
		else:
			_status_label.text = "SEALED // DEFEAT THE GENESIS GUARDIAN"


func _make_label(label_name: String, text: String, pos: Vector3, pixel_size: float, color: Color, font_size: int = 72) -> Label3D:
	var label := Label3D.new()
	label.name = label_name
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.modulate = color
	label.outline_size = 8
	label.outline_modulate = Color(0.01, 0.02, 0.04, 0.92)
	label.shaded = false
	label.double_sided = false
	label.position = pos
	label.rotation.y = 0.0
	label.no_depth_test = false
	add_child(label)
	return label


func _build_controls_and_fx() -> void:
	# Labels float just in front of the sign board inset face (z = 0.99).
	_title_label = _make_label("LegacyDoorTitle", "ORIGINAL SECTOR // RESEARCH STATION", Vector3(0.0, 12.72, 1.02), 0.0058, Color(0.62, 0.72, 0.84, 0.95))
	_status_label = _make_label("LegacyDoorStatus", "", Vector3(0.0, 11.86, 1.02), 0.0043, Color(1.0, 0.6, 0.28, 1.0), 64)
	_status_label.visible = false
	# Gate title above the vortex frame in the chamber.
	var gate_lbl := _make_label("LegacyGateTitle", "SECTOR GATE // RESEARCH STATION", Vector3(0.0, 9.28, -CHAMBER_DEPTH + 0.42), 0.0036, Color(0.62, 0.72, 0.84, 0.9), 64)
	gate_lbl.name = "LegacyGateTitle"
	_gate_label = gate_lbl
	# Warm locked / cyan open omnis: the hall-side one makes the door readable
	# from the core bay, the chamber one lights the portal corridor.
	_door_light = OmniLight3D.new()
	_door_light.name = "LegacyDoorLight"
	_door_light.position = Vector3(0.0, 5.8, 2.8)
	_door_light.light_color = LOCKED_COLOR
	_door_light.light_energy = 2.2
	_door_light.omni_range = 26.0
	_door_light.omni_attenuation = 1.0
	_door_light.shadow_enabled = false
	add_child(_door_light)
	_chamber_light = OmniLight3D.new()
	_chamber_light.name = "LegacyChamberLight"
	_chamber_light.position = Vector3(0.0, 6.6, -5.6)
	_chamber_light.light_color = LOCKED_COLOR
	_chamber_light.light_energy = 1.5
	_chamber_light.omni_range = 20.0
	_chamber_light.omni_attenuation = 1.05
	_chamber_light.shadow_enabled = false
	add_child(_chamber_light)
	_portal_light = OmniLight3D.new()
	_portal_light.name = "LegacyPortalLight"
	_portal_light.position = Vector3(0.0, 4.8, -8.7)
	_portal_light.light_color = LOCKED_COLOR
	_portal_light.light_energy = 1.4
	_portal_light.omni_range = 19.0
	_portal_light.omni_attenuation = 1.05
	_portal_light.shadow_enabled = false
	add_child(_portal_light)
	# One-shot dust burst rolling out of the doorway when the seals release.
	_dust = CPUParticles3D.new()
	_dust.name = "LegacyDoorDust"
	_dust.position = Vector3(0.0, 1.1, 0.9)
	_dust.amount = 72
	_dust.lifetime = 1.8
	_dust.one_shot = true
	_dust.explosiveness = 0.9
	_dust.randomness = 0.55
	_dust.local_coords = false
	_dust.emitting = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(3.6, 4.6, 0.25)
	_dust.direction = Vector3(0.0, 0.3, 1.0)
	_dust.spread = 68.0
	_dust.initial_velocity_min = 1.4
	_dust.initial_velocity_max = 5.2
	_dust.gravity = Vector3(0.0, -2.4, 0.0)
	_dust.scale_amount_min = 0.07
	_dust.scale_amount_max = 0.3
	_dust.color = Color(0.45, 0.62, 0.72, 0.55)
	var dust_mat := _soft_particle_mat(Color(0.65, 0.82, 0.95, 0.55))
	var dust_mesh := QuadMesh.new()
	dust_mesh.size = Vector2(0.34, 0.34)
	dust_mesh.material = dust_mat
	_dust.mesh = dust_mesh
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.visibility_aabb = AABB(Vector3(-7.0, -1.0, -4.0), Vector3(14.0, 12.0, 10.0))
	add_child(_dust)
	# Slow drifting energy motes inside the chamber give the corridor depth.
	_motes = CPUParticles3D.new()
	_motes.name = "LegacyPortalMotes"
	_motes.position = Vector3(0.0, 4.8, -6.4)
	_motes.amount = 26
	_motes.lifetime = 6.0
	_motes.preprocess = 4.0
	_motes.randomness = 0.7
	_motes.local_coords = false
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(3.1, 3.8, 4.6)
	_motes.direction = Vector3(0.0, 1.0, 0.0)
	_motes.spread = 180.0
	_motes.initial_velocity_min = 0.05
	_motes.initial_velocity_max = 0.28
	_motes.gravity = Vector3(0.0, 0.06, 0.0)
	_motes.scale_amount_min = 0.05
	_motes.scale_amount_max = 0.14
	_motes.color = Color(0.6, 0.85, 1.0, 0.5)
	var mote_mesh := QuadMesh.new()
	mote_mesh.size = Vector2(0.22, 0.22)
	mote_mesh.material = _soft_particle_mat(Color(0.7, 0.9, 1.0, 0.6))
	_motes.mesh = mote_mesh
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.visibility_aabb = AABB(Vector3(-5.0, -1.0, -6.0), Vector3(10.0, 12.0, 12.0))
	add_child(_motes)


func _soft_particle_mat(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = tint
	var soft := Gradient.new()
	soft.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 32
	tex.height = 32
	mat.albedo_texture = tex
	return mat
