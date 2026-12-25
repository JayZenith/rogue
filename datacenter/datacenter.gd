extends Node3D
## Huge procedural datacenter hall that replaces the default level when added.
## Built by level/level.gd: spawns the player at the entrance (+Z), the hall
## runs 140 m along -Z to a shootable circular core, the "Genesis Core", at
## (0, 0, -52). Once the core takes 10 hits it opens and a giant robot rises
## out and attacks.

signal core_activated()
signal boss_spawned(boss: Node3D)
## Emitted once when the spawned giant robot is genuinely killed (boss.died
## while the boss is actually dead). The level uses this to unlock the sealed
## far-wall door into the original research-station sector.
signal boss_defeated()

const Real = preload("res://city/city_real.gd")
const Vaults = preload("res://datacenter/vaults.gd")
const HallScares = preload("res://datacenter/hall_scares.gd")
const IntroScript = preload("res://datacenter/boss_intro.gd")
const EndScript = preload("res://datacenter/boss_end.gd")
const ViewQuality = preload("res://effects_shared/view_quality.gd")
const CoreScript = preload("res://datacenter/datacenter_core.gd")
const BossScript = preload("res://datacenter/datacenter_boss.gd")
const ObstacleScript = preload("res://datacenter/destructible_obstacle.gd")
const DebrisFieldScript = preload("res://datacenter/debris_field.gd")
const ObjectiveHudScript = preload("res://datacenter/objective_hud.gd")
const DirectorScript = preload("res://datacenter/overclock_director.gd")

var director: Node = null
const OBSTACLE_GROUP: StringName = &"destructible_obstacles"

const PROBE_SHARE: float = 0.6 # how much of the ambient light reaches the floor
const HALL_LIGHT: float = 23.0 ## a working day: it has to have something to lose
const HALL_ALERT: float = 1.70
const AMBIENT_CALM: float = 0.60
const AMBIENT_ALERT: float = 0.85 # a cold emergency level: dark, and still a room
const FILL := Color(0.78, 0.87, 1.0) # cold on the side facing the player, against the warm key behind it
const HALL_HALF_WIDTH: float = 42.0
const HALL_HALF_LENGTH: float = 70.0
const CEILING_HEIGHT: float = 46.0
const CORE_HITS_REQUIRED: int = 10
const CORE_POSITION: Vector3 = Vector3(0.0, 0.0, -52.0)
const PLAYER_SPAWN_POSITION: Vector3 = Vector3(0.0, 0.1, 62.0)
## Sealed far-wall doorway (behind the core / boss arena) leading to the
## original-sector portal chamber. Datacenter shell leaves this hole open so
## level/legacy_portal.gd can mount its door + corridor behind it.
const LEGACY_DOOR_HALF_WIDTH: float = 4.0
const LEGACY_DOOR_HEIGHT: float = 10.0

const RACK_ROWS_X: Array[float] = [-34.5, -20.25, 20.25, 34.5]
const RACK_BAYS: Array[float] = [15.0, 15.0, 25.0] # bays per block (1.5 m each)
const RACK_BLOCK_STARTS_Z: Array[float] = [-39.0, -11.0, 16.0]
const RACK_BAY_SPACING: float = 1.5
const RACK_HEIGHT: float = 3.1
const RACK_WIDTH: float = 1.5
## Runnable top ledger: a visually wider cable-tray/walkway cap on every unit.
## Collision top = RACK_HEIGHT + RACK_TOP_THICKNESS and matches the visual cap
## exactly, giving a flat, forgiving 2 m parkour surface along each rack row.
const RACK_TOP_WIDTH: float = 2.0
const RACK_TOP_THICKNESS: float = 0.28
const RACK_COL_HEIGHT: float = RACK_HEIGHT + RACK_TOP_THICKNESS
const GRID_CELL: float = 4.0

const PILLAR_X: float = 7.4
const PILLAR_Z: Array[float] = [-38.0, -24.0, -10.0, 4.0, 18.0, 32.0, 46.0, 58.0]
const WALL_RIBBON_Z: Array[float] = [-63.0, -49.0, -35.0, -21.0, -7.0, 7.0, 21.0, 35.0, 49.0, 63.0]

const COVER_CRATES: Array = [
	[Vector3(-9.8, 0.0, -36.5), Vector3(2.4, 2.2, 2.4), 0.1],
	[Vector3(9.8, 0.0, -36.5), Vector3(2.4, 2.2, 2.4), -0.08],
	[Vector3(-9.6, 0.0, -43.2), Vector3(2.2, 3.0, 2.6), 0.2],
	[Vector3(9.6, 0.0, -43.2), Vector3(2.2, 3.0, 2.6), -0.15],
	[Vector3(-5.2, 0.0, -31.0), Vector3(2.2, 1.6, 2.2), 0.05],
	[Vector3(5.2, 0.0, -31.0), Vector3(2.2, 1.6, 2.2), -0.05],
	[Vector3(-4.6, 0.0, -14.0), Vector3(2.0, 1.8, 2.0), 0.12],
	[Vector3(4.6, 0.0, -14.0), Vector3(2.0, 1.8, 2.0), -0.1],
	[Vector3(-4.8, 0.0, 14.0), Vector3(2.2, 2.4, 2.2), 0.0],
	[Vector3(33.0, 0.0, -30.0), Vector3(2.6, 2.4, 2.2), 0.4],
	[Vector3(-24.0, 0.0, 0.5), Vector3(2.4, 2.0, 2.4), 0.2],
	[Vector3(-6.5, 0.0, 40.0), Vector3(2.0, 1.5, 2.0), 0.1],
	[Vector3(6.5, 0.0, 40.0), Vector3(2.0, 1.5, 2.0), -0.1],
	[Vector3(-7.0, 0.0, 55.5), Vector3(2.2, 2.0, 2.2), 0.0],
	[Vector3(7.0, 0.0, 55.5), Vector3(2.2, 2.0, 2.2), 0.0],
	[Vector3(-13.0, 0.0, -14.0), Vector3(2.6, 2.4, 2.2), 0.3],
	[Vector3(13.0, 0.0, 14.0), Vector3(2.6, 2.4, 2.2), -0.3],
]

const RACK_SHADER: String = """
shader_type spatial;
uniform vec3 body_color : source_color = vec3(0.065, 0.085, 0.125);
uniform vec3 panel_color : source_color = vec3(0.12, 0.155, 0.22);
uniform vec3 gap_color : source_color = vec3(0.014, 0.02, 0.032);
uniform vec3 led_a : source_color = vec3(0.1, 0.85, 1.0);
uniform vec3 led_b : source_color = vec3(1.0, 0.55, 0.1);
uniform float led_energy = 3.8;
uniform float time_scale = 1.0;
varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(world_normal);
	float is_top = step(0.5, an.y);
	float along = an.x > 0.5 ? world_pos.z : world_pos.x;
	float row_f = world_pos.y / 0.42;
	float row = floor(row_f);
	float fy = fract(row_f);
	float gap = 1.0 - smoothstep(0.015, 0.07, min(fy, 1.0 - fy));
	float bay = hash21(vec2(floor(along / 1.5), row * 0.13));
	vec3 col = mix(body_color, panel_color, hash21(vec2(row, floor(along * 2.0))) * 0.85 + bay * 0.15);
	float led = 0.0;
	vec3 ledcol = led_a;
	if (is_top < 0.5) {
		vec2 cell = vec2(floor(along / 0.115), row);
		vec2 cf = fract(vec2(along / 0.115, row_f));
		float h = hash21(cell + vec2(7.0));
		vec2 footprint = max(fwidth(vec2(along / 0.115, row_f)), vec2(0.001));
		vec2 coverage = clamp((vec2(0.28, 0.20) - abs(cf - 0.5)) / footprint + 0.5, 0.0, 1.0);
		float dotm = coverage.x * coverage.y;
		if (h > 0.78) {
			// Most LEDs are steady; a few breathe smoothly at data-dependent rates
			// (soft sine pulse avoids harsh on/off flicker and temporal aliasing).
			float rate = 1.2 + fract(h * 7.3) * 2.6;
			float phase = fract(h * 19.7) * 6.2831;
			float breathe = 0.5 + 0.5 * sin(TIME * rate * time_scale + phase);
			float blink = mix(1.0, mix(0.5, 1.0, smoothstep(0.15, 0.85, breathe)), step(0.62, fract(h * 5.1)));
			float dim = 0.9 + 0.1 * sin(TIME * 2.4 * time_scale + h * 40.0);
			led = dotm * blink * dim;
			ledcol = mix(led_a, led_b, step(0.93, h));
		}
		// Vertical rails at bay edges and a thin status rail on the top row.
		float rail = 1.0 - smoothstep(0.04, 0.09, min(fract(along / 1.5) * 1.5, (1.0 - fract(along / 1.5)) * 1.5));
		col = mix(col, gap_color, gap * 0.9);
		col = mix(col, gap_color * 1.6, rail * 0.6);
		float top_rail = step(0.86, fract(world_pos.y / 9.3)) * (0.55 + 0.45 * step(0.5, bay));
		col += ledcol * top_rail * 0.10;
		// Side face vents: dark horizontal slots.
		float vent = step(0.5, an.x) * step(0.62, fract(world_pos.y * 6.0)) * step(fract(world_pos.y * 6.0), 0.78) * step(0.0, 1.0 - abs(an.x));
		col *= 1.0 - vent * 0.25 * step(0.5, fract(along * 3.0));
	} else {
		col = body_color * 0.68;
	}
	ALBEDO = col;
	METALLIC = 0.28;
	ROUGHNESS = 0.48;
	EMISSION = ledcol * led * led_energy;
}
"""

## Core energy beam: tall additive volumetric-style column rising from the
## Genesis Core machine to the ceiling, tinted by the telegraph halo colour.
## Cheap single mesh + fragment math; fades smoothly at both ends.
const CORE_BEAM_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(0.2, 0.75, 1.0);
uniform float intensity = 0.0;
uniform float flow_speed = 0.6;
void fragment() {
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft = pow(clamp(ndv, 0.0, 1.0), 2.4);
	float h = clamp(UV.y * 2.0, 0.0, 1.0);
	float vfade = smoothstep(0.0, 0.14, h) * (1.0 - smoothstep(0.84, 1.0, h));
	float bands = 0.74 + 0.26 * sin(h * 24.0 - TIME * flow_speed * 5.0 + UV.x * 12.566);
	float spine = 0.62 + 0.38 * pow(clamp(ndv, 0.0, 1.0), 5.0);
	ALBEDO = color * intensity * soft * vfade * bands * spine;
}
"""

var environment: Environment
var core: StaticBody3D
var objective_hud: CanvasLayer
var debris_field: Node3D
var boss: CharacterBody3D
var core_was_activated: bool = false
var boss_was_spawned: bool = false
var boss_was_defeated: bool = false
var _end: Node3D = null
var pillars_retracting: bool = false
var pillars_retracted: bool = false

var _pylons: Array[Node3D] = []
var _pylon_top_ring: Node3D = null
var _pylon_conduits: Array[Node3D] = []
var _obstacles: Array[StaticBody3D] = []
var _static_batches: Dictionary = {}
var _alive_list: Array[StaticBody3D] = []
var _alive_index: Dictionary = {}
var _grid: Dictionary = {}
var _grid_min_cx: int = 0
var _grid_max_cx: int = 0
var _grid_min_cz: int = 0
var _grid_max_cz: int = 0
var _grid_bounds_valid: bool = false
var _grid_query_id: int = 0
var _grid_candidates: Array = []

var _core_halo: MeshInstance3D
var _core_halo_mat: StandardMaterial3D
var _activation_wave: MeshInstance3D
var _activation_wave_mat: StandardMaterial3D
var _core_rim_light: OmniLight3D
var _core_beam: MeshInstance3D
var _core_beam_mat: ShaderMaterial
var _beam_intensity: float = 0.0
var _core_hit_pulse: float = 0.0
var _fx_time: float = 0.0
var _halo_ratio: float = 0.0
var _halo_color: Color = Color(0.1, 0.75, 1.0)
var _halo_energy: float = 0.2

var _floor_mat: ShaderMaterial
var _lamp_mat: ShaderMaterial
var _concrete: StandardMaterial3D
var _yellow: StandardMaterial3D
var _hazard: ShaderMaterial
var _worn: Dictionary = {} # plain material -> the same thing as a worn, bevelled box
var _galv: StandardMaterial3D
var _alert: float = 0.0
var _intro: Node3D = null
var _hall_lights: Array[OmniLight3D] = []
var _beacons: Array[OmniLight3D] = []
var _probes: Array[ReflectionProbe] = []
var _key_light: SpotLight3D = null
var _alarm_labels: Array = []
var _boss_fill: OmniLight3D = null
var _torch: SpotLight3D = null
var _mist: FogMaterial = null
var vault: StaticBody3D
var _signs: Array[Label3D] = []
var _hud_hidden: bool = false
var _focus: float = 0.0 # the lamp, narrowed by aiming
var _dust_mat: ShaderMaterial
var _shaft_mat: ShaderMaterial
var _near_dust: GPUParticles3D
var _cables: MultiMeshInstance3D
var _mist_box: FogVolume = null
var _scares: HallScares = null
var _wall_mat: ShaderMaterial
var _rack_mat: ShaderMaterial
var _packet_mat: ShaderMaterial
var _dark_metal: StandardMaterial3D
var _trim_metal: StandardMaterial3D
var _ceiling_mat: StandardMaterial3D
var _armor_metal: StandardMaterial3D
var _crate_mat: StandardMaterial3D
var _cyan_glow: StandardMaterial3D
var _cyan_soft: StandardMaterial3D
var _white_glow: StandardMaterial3D
var _amber_glow: StandardMaterial3D
var _red_glow: StandardMaterial3D


func _ready() -> void:
	environment = _create_environment()
	_make_materials()
	_build_debris_field()
	_build_shell()
	_build_wall_details()
	_build_way_in()
	_build_racks()
	vault = Vaults.build(self, _rack_mat, _dark_metal, _trim_metal, _hazard, _cyan_soft)
	_build_ceiling_lights()
	_build_floor_guides()
	_build_pillars()
	_build_crates()
	_build_core_bay()
	_build_core_fx()
	_flush_static_batches()
	_build_signs()
	_build_lights()
	_build_atmosphere()
	_spawn_core()
	director = DirectorScript.new()
	director.name = "OverclockDirector"
	add_child(director)
	_spawn_boss()
	director.attach_boss(boss)
	_build_objective_hud()
	set_process(true)
	# Deferred: the level applies the player's settings right after this.
	ViewQuality.begin.call_deferred(get_window(), 0.53, self)


func get_spawn_transform() -> Transform3D:
	# The player's third-person camera looks along the root's +Z axis, so yaw
	# the spawn 180 degrees to look down the hall (-Z) toward the core.
	return Transform3D(Basis(Vector3.UP, PI), PLAYER_SPAWN_POSITION)


func get_core_position() -> Vector3:
	return CORE_POSITION


func _create_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.006, 0.01, 0.018)
	env.background_energy_multiplier = 0.6
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.91, 1.0)
	env.ambient_light_energy = AMBIENT_CALM
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.12
	# Glow: slightly tighter threshold so LEDs / core / muzzle flashes bloom cleanly.
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.glow_hdr_scale = 2.0
	# SSAO kept moderate for laptop GPUs; no SSIL/SSR/SDFGI in this hall.
	env.ssao_enabled = true
	env.ssao_radius = 1.3
	env.ssao_intensity = 1.7
	env.ssao_power = 1.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.16, 0.18, 0.21)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.0
	# Volumetric fog is the main atmosphere cost: lighter density, shorter
	# froxel range and temporal reprojection keep halos smooth on Iris Xe.
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0016
	env.volumetric_fog_albedo = Color(0.5, 0.65, 0.85)
	env.volumetric_fog_emission = Color(0.015, 0.03, 0.055)
	env.volumetric_fog_emission_energy = 1.0
	env.volumetric_fog_length = 72.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_anisotropy = 0.3
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.9
	(load("res://effects_shared/look.gd") as Script).call(&"dress", env, &"hall")
	return env


func _make_standard_mat(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


func _make_glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.65)
	mat.metallic = 0.2
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _shader_material(code: String, params: Dictionary) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for key in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _make_materials() -> void:
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = preload("res://datacenter/floor.gdshader")
	_wall_mat = ShaderMaterial.new()
	_wall_mat.shader = preload("res://datacenter/wall.gdshader")
	_wall_mat.set_shader_parameter("diff", Real.tex("concrete_wall_008_diff.jpg"))
	_wall_mat.set_shader_parameter("nor", Real.tex("concrete_wall_008_nor.jpg"))
	_lamp_mat = ShaderMaterial.new()
	_lamp_mat.shader = preload("res://datacenter/ceiling_light.gdshader")
	_concrete = Real.solid("concrete_wall_008", Color(0.62, 0.70, 0.84), 3.0)
	_yellow = _make_standard_mat(Color(0.62, 0.40, 0.03), 0.1, 0.5)
	_galv = _make_standard_mat(Color(0.46, 0.48, 0.50), 0.75, 0.42)
	DirectorScript.ensure_globals()
	_rack_mat = ShaderMaterial.new()
	_rack_mat.shader = preload("res://datacenter/rack_shader.gdshader")
	if OS.get_environment("ROGUE_OLD_RACKS") != "":
		_rack_mat = _shader_material(RACK_SHADER, {"led_energy": 3.8, "time_scale": 1.0})
	_rack_mat.set_shader_parameter("led_energy", 2.6)
	_packet_mat = ShaderMaterial.new()
	_packet_mat.shader = preload("res://datacenter/packet_shader.gdshader")
	_dark_metal = _make_standard_mat(Color(0.10, 0.105, 0.115), 0.5, 0.45)
	_trim_metal = _make_standard_mat(Color(0.27, 0.28, 0.30), 0.5, 0.42)
	_ceiling_mat = _make_standard_mat(Color(0.14, 0.145, 0.155), 0.1, 0.8)
	_armor_metal = _make_standard_mat(Color(0.20, 0.21, 0.225), 0.6, 0.38)
	_crate_mat = _make_standard_mat(Color(0.34, 0.28, 0.2), 0.25, 0.55)
	# Boxes made of these get edges, dirt and scratches.
	_worn = {
		_dark_metal: _box_mat(Color(0.215, 0.225, 0.245), 0.15, 0.44),
		_trim_metal: _box_mat(Color(0.36, 0.37, 0.39), 0.25, 0.40),
		_armor_metal: _box_mat(Color(0.29, 0.305, 0.33), 0.2, 0.42, {"bevel": 0.05}),
		_yellow: _box_mat(Color(0.60, 0.38, 0.03), 0.1, 0.5),
		_crate_mat: _box_mat(Color(0.36, 0.38, 0.39), 0.15, 0.55, {"kind": 1, "bevel": 0.045, "wear": 0.9}),
		_concrete: _box_mat(Color(0.30, 0.325, 0.37), 0.0, 0.8, {"kind": 2, "bevel": 0.07, "wear": 0.35, "metres": 3.0, "mean": 0.236, "diff": Real.tex("concrete_wall_008_diff.jpg")}),
	}
	_hazard = _box_mat(Color(0.66, 0.40, 0.03), 0.1, 0.5, {"kind": 3, "wear": 0.8})
	_cyan_glow = _make_glow_mat(Color(0.35, 0.8, 1.0), 2.4)
	_cyan_soft = _make_glow_mat(Color(0.2, 0.65, 0.95), 1.2)
	_white_glow = _make_glow_mat(Color(0.72, 0.88, 1.0), 6.0)
	_amber_glow = _make_glow_mat(Color(1.0, 0.55, 0.12), 2.6)
	_red_glow = _make_glow_mat(Color(1.0, 0.15, 0.08), 3.2)


func _box_mat(tint: Color, metal: float, rough: float, more: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://datacenter/box.gdshader")
	m.set_shader_parameter(&"diff", load("res://datacenter/tex/painted_steel_diff.jpg"))
	m.set_shader_parameter(&"tint", tint)
	m.set_shader_parameter(&"metal", metal)
	m.set_shader_parameter(&"rough", rough)
	for k: String in more:
		m.set_shader_parameter(k, more[k])
	return m


## A unit box is there to be scaled, which is what the worn materials need.
func _make_box_mesh(size: Vector3, mat: Material) -> BoxMesh:
	if size == Vector3.ONE:
		mat = _worn.get(mat, mat)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return mesh


func _add_box(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var worn: bool = _worn.has(mat)
	mi.mesh = _make_box_mesh(Vector3.ONE if worn else size, mat)
	mi.position = pos
	mi.rotation = rot
	if worn:
		mi.scale = size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent == null:
		parent = self
	parent.add_child(mi)
	return mi


func _add_static_box(size: Vector3, pos: Vector3, rot_y: float = 0.0, layer: int = 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = rot_y
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body


func _disable_collision_recursive(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	for child in node.get_children():
		_disable_collision_recursive(child)


func _add_multimesh(mesh: Mesh, transforms: Array, cast_shadow: bool = false, cull_aabb: AABB = AABB(), node_name: String = "") -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	if node_name != "":
		mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if cull_aabb.size.x > 0.0:
		mmi.custom_aabb = cull_aabb
	add_child(mmi)
	return mmi


## Hall-wide conservative cull box for batched world geometry (avoids Godot
## recomputing MultiMesh bounds and keeps batched geometry from popping).
func _hall_cull_aabb() -> AABB:
	return AABB(Vector3(-HALL_HALF_WIDTH - 1.0, -1.0, -HALL_HALF_LENGTH - 1.0), Vector3(HALL_HALF_WIDTH * 2.0 + 2.0, CEILING_HEIGHT + 4.0, HALL_HALF_LENGTH * 2.0 + 2.0))


## Queues a static decorative box into a per-material MultiMesh batch. All boxes
## sharing a material become one draw call. Call `_flush_static_batches()` after
## the build step that queued them.
func _queue_static_box(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var key: int = mat.get_instance_id()
	if not _static_batches.has(key):
		_static_batches[key] = {"mat": mat, "xforms": []}
	var xf := Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos)
	(_static_batches[key]["xforms"] as Array).append(xf)


func _flush_static_batches() -> void:
	for key in _static_batches.keys():
		var entry: Dictionary = _static_batches[key]
		var xforms: Array = entry["xforms"]
		if xforms.is_empty():
			continue
		var mesh := _make_box_mesh(Vector3.ONE, entry["mat"])
		var mmi := _add_multimesh(mesh, xforms, false, _hall_cull_aabb(), "StaticBatch_%d" % int(key))
		mmi.extra_cull_margin = 0.0
	_static_batches.clear()


func _build_shell() -> void:
	# ---- Floor (visual + collision top at y = 0) ----
	var floor_mi := MeshInstance3D.new()
	var floor_plane := PlaneMesh.new()
	floor_plane.size = Vector2(HALL_HALF_WIDTH * 2.0, HALL_HALF_LENGTH * 2.0)
	floor_plane.material = _floor_mat
	floor_mi.mesh = floor_plane
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)
	_add_static_box(Vector3(HALL_HALF_WIDTH * 2.0, 1.0, HALL_HALF_LENGTH * 2.0), Vector3(0.0, -0.5, 0.0))

	# ---- Walls (visual panels inside, collision flush at x = +-24 / z = +-70) ----
	var wall_len: float = HALL_HALF_LENGTH * 2.0
	for side in [-1.0, 1.0]:
		var wall := _add_box(Vector3(0.6, CEILING_HEIGHT, wall_len + 0.6), Vector3(side * (HALL_HALF_WIDTH - 0.3), CEILING_HEIGHT * 0.5, 0.0), _wall_mat)
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Side wall collision spans floor to above the ceiling (tall hall).
		_add_static_box(Vector3(0.8, CEILING_HEIGHT + 2.0, wall_len), Vector3(side * (HALL_HALF_WIDTH + 0.4), CEILING_HEIGHT * 0.5, 0.0))
	# Entrance (+Z) end wall stays solid.
	var near_z: float = HALL_HALF_LENGTH - 0.3
	var entry_wall := _add_box(Vector3(HALL_HALF_WIDTH * 2.0 + 0.6, CEILING_HEIGHT, 0.6), Vector3(0.0, CEILING_HEIGHT * 0.5, near_z), _wall_mat)
	entry_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_static_box(Vector3(HALL_HALF_WIDTH * 2.0 + 0.8, CEILING_HEIGHT + 2.0, 0.8), Vector3(0.0, CEILING_HEIGHT * 0.5, HALL_HALF_LENGTH + 0.4))
	# Far (-Z) end wall is split around the sealed legacy-sector doorway
	# (opening x +-LEGACY_DOOR_HALF_WIDTH, y 0..LEGACY_DOOR_HEIGHT).
	var far_vis_z: float = -(HALL_HALF_LENGTH - 0.3)
	var far_col_z: float = -(HALL_HALF_LENGTH + 0.4)
	var side_vis_w: float = (HALL_HALF_WIDTH - LEGACY_DOOR_HALF_WIDTH) + 0.3
	var side_vis_cx: float = LEGACY_DOOR_HALF_WIDTH + side_vis_w * 0.5
	var side_col_w: float = (HALL_HALF_WIDTH + 0.4) - LEGACY_DOOR_HALF_WIDTH
	var side_col_cx: float = LEGACY_DOOR_HALF_WIDTH + side_col_w * 0.5
	var top_vis_h: float = CEILING_HEIGHT - LEGACY_DOOR_HEIGHT
	var top_col_h: float = (CEILING_HEIGHT + 2.0) - LEGACY_DOOR_HEIGHT
	for side in [-1.0, 1.0]:
		var side_wall := _add_box(Vector3(side_vis_w, CEILING_HEIGHT, 0.6), Vector3(side * side_vis_cx, CEILING_HEIGHT * 0.5, far_vis_z), _wall_mat)
		side_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_add_static_box(Vector3(side_col_w, CEILING_HEIGHT + 2.0, 0.8), Vector3(side * side_col_cx, CEILING_HEIGHT * 0.5, far_col_z))
	var top_wall := _add_box(Vector3(LEGACY_DOOR_HALF_WIDTH * 2.0, top_vis_h, 0.6), Vector3(0.0, LEGACY_DOOR_HEIGHT + top_vis_h * 0.5, far_vis_z), _wall_mat)
	top_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_static_box(Vector3(LEGACY_DOOR_HALF_WIDTH * 2.0, top_col_h, 0.8), Vector3(0.0, LEGACY_DOOR_HEIGHT + top_col_h * 0.5, far_col_z))

	# ---- Ceiling (visual + collision so debris / future traversal stay inside) ----
	_add_box(Vector3(HALL_HALF_WIDTH * 2.0 + 0.6, 0.5, wall_len + 0.6), Vector3(0.0, CEILING_HEIGHT + 0.15, 0.0), _ceiling_mat)
	_add_static_box(Vector3(HALL_HALF_WIDTH * 2.0 + 0.6, 0.5, wall_len + 0.6), Vector3(0.0, CEILING_HEIGHT + 0.15, 0.0))


func _build_wall_details() -> void:
	var wall_len: float = HALL_HALF_LENGTH * 2.0
	# Vertical structural ribs with emissive strips (batched per material).
	for z in WALL_RIBBON_Z:
		for side in [-1.0, 1.0]:
			_queue_static_box(Vector3(1.0, CEILING_HEIGHT, 1.6), Vector3(side * (HALL_HALF_WIDTH - 0.8), CEILING_HEIGHT * 0.5, z), _concrete)
			_queue_static_box(Vector3(0.08, 3.0, 0.12), Vector3(side * (HALL_HALF_WIDTH - 1.36), 5.0, z), _cyan_glow)
			_queue_static_box(Vector3(1.6, 0.5, 2.2), Vector3(side * (HALL_HALF_WIDTH - 0.8), 0.25, z), _armor_metal)
		# Ceiling cross beams: top embedded in the ceiling slab, no floating gap.
		_queue_static_box(Vector3(HALL_HALF_WIDTH * 2.0, 0.8, 1.0), Vector3(0.0, CEILING_HEIGHT - 0.4, z), _dark_metal)

	# Long horizontal conduits on the side walls.
	for side in [-1.0, 1.0]:
		_queue_static_box(Vector3(0.10, 0.10, wall_len - 1.5), Vector3(side * (HALL_HALF_WIDTH - 0.38), 6.0, 0.0), _cyan_soft)
		_queue_static_box(Vector3(0.22, 0.5, wall_len - 1.5), Vector3(side * (HALL_HALF_WIDTH - 0.42), 6.45, 0.0), _trim_metal)

	# Far-wall conduits framing the core bay.
	for x in [-19.0, -13.5, 13.5, 19.0]:
		_queue_static_box(Vector3(0.24, 17.0, 0.16), Vector3(x, 9.5, -HALL_HALF_LENGTH + 0.4), _cyan_soft)
	# Warning strips around the core bay floor.
	for side in [-1.0, 1.0]:
		_queue_static_box(Vector3(3.5, 0.04, 0.22), Vector3(side * 16.8, 0.03, -40.5), _amber_glow)
		_queue_static_box(Vector3(0.22, 0.04, 3.5), Vector3(side * 14.9, 0.03, -42.3), _amber_glow)


## The door he came in by, shut behind him: two leaves that meet in teeth, in a
## frame deep enough to have been meant.
func _build_way_in() -> void:
	var z: float = HALL_HALF_LENGTH - 0.6
	for side: float in [-1.0, 1.0]:
		_queue_static_box(Vector3(6.0, 10.4, 0.30), Vector3(side * 3.04, 5.2, z - 0.10), _armor_metal)
		for k in 4:
			# Ribs across each leaf, and the bolts that hold it.
			_queue_static_box(Vector3(5.2, 0.55, 0.34), Vector3(side * 3.2, 1.5 + 2.4 * float(k), z - 0.36), _dark_metal)
			_queue_static_box(Vector3(1.1, 0.9, 0.42), Vector3(side * 5.7, 1.5 + 2.4 * float(k), z - 0.42), _trim_metal)
			_queue_static_box(Vector3(0.62, 1.15, 0.26), Vector3(side * 0.31, 2.7 + 2.4 * float(k) - (1.2 if side > 0.0 else 0.0), z - 0.34), _trim_metal)
		_queue_static_box(Vector3(1.7, 12.4, 1.1), Vector3(side * 7.0, 6.2, z - 0.35), _dark_metal)
		_queue_static_box(Vector3(0.62, 7.6, 0.12), Vector3(side * 7.0, 5.0, z - 0.94), _hazard)
		_queue_static_box(Vector3(0.05, 8.4, 0.06), Vector3(side * 6.08, 5.2, z - 0.62), _amber_glow)
		# Pipes and a cabinet, so the wall either side is somebody's workplace.
		for k in 3:
			_queue_static_box(Vector3(0.26, 26.0, 0.26), Vector3(side * (9.6 + 0.55 * float(k)), 13.0, z - 0.05), _trim_metal if k != 1 else _yellow)
		_queue_static_box(Vector3(2.6, 3.4, 0.6), Vector3(side * 13.2, 2.6, z - 0.15), _armor_metal)
		_queue_static_box(Vector3(1.1, 0.10, 0.05), Vector3(side * 13.2, 3.7, z - 0.48), _cyan_glow)
		_queue_static_box(Vector3(24.0, 0.9, 0.5), Vector3(side * 21.0, 8.0, z - 0.1), _dark_metal)
	_queue_static_box(Vector3(15.7, 1.7, 1.3), Vector3(0.0, 11.4, z - 0.4), _dark_metal)
	_queue_static_box(Vector3(12.4, 0.5, 0.12), Vector3(0.0, 11.3, z - 1.08), _hazard)
	_queue_static_box(Vector3(12.0, 0.10, 1.0), Vector3(0.0, 0.05, z - 0.7), _hazard)
	_add_static_box(Vector3(15.7, 13.0, 1.4), Vector3(0.0, 6.5, z - 0.2))


## Creates a destructible structure (rack unit, pillar or crate) whose origin
## sits at the base center on the floor. `shape_defs` is an Array of
## [size: Vector3, local_center: Vector3] collision boxes on layer 1.
func _build_debris_field() -> void:
	debris_field = DebrisFieldScript.new()
	debris_field.name = "DebrisField"
	(load("res://effects_shared/warm_fx.gd") as Script).call(&"draw", self, true)
	add_child(debris_field)


## Physics debris container owned by this hall (RigidBody3D chunks live here).
func get_debris_field() -> Node3D:
	return debris_field


func _spawn_obstacle(kind: StringName, max_hp: float, ground_pos: Vector3, rot_y: float, shape_defs: Array, topple_dir: Vector3, node_name: String) -> StaticBody3D:
	var obs: StaticBody3D = ObstacleScript.new()
	obs.name = node_name
	obs.configure(kind, max_hp, ground_pos, rot_y, shape_defs, topple_dir)
	add_child(obs)
	_obstacles.append(obs)
	# O(1) alive list (swap-remove on destroy) + spatial grid bucket for fast
	# bounds queries (laser sweep ticks, blasts) without scanning all 206 units.
	_alive_index[obs.get_instance_id()] = _alive_list.size()
	_alive_list.append(obs)
	obs.destroyed.connect(_on_obstacle_destroyed)
	obs.tree_exiting.connect(_on_obstacle_exiting.bind(obs))
	_grid_insert(obs)
	return obs


func _grid_insert(obs: StaticBody3D) -> void:
	var wb: AABB = obs.get_aabb_world()
	var cx0: int = floori((wb.position.x - 0.01) / GRID_CELL)
	var cx1: int = floori((wb.end.x + 0.01) / GRID_CELL)
	var cz0: int = floori((wb.position.z - 0.01) / GRID_CELL)
	var cz1: int = floori((wb.end.z + 0.01) / GRID_CELL)
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var key := Vector2i(cx, cz)
			if _grid.has(key):
				(_grid[key] as Array).append(obs)
			else:
				_grid[key] = [obs]
	if not _grid_bounds_valid:
		_grid_min_cx = cx0
		_grid_max_cx = cx1
		_grid_min_cz = cz0
		_grid_max_cz = cz1
		_grid_bounds_valid = true
	else:
		_grid_min_cx = mini(_grid_min_cx, cx0)
		_grid_max_cx = maxi(_grid_max_cx, cx1)
		_grid_min_cz = mini(_grid_min_cz, cz0)
		_grid_max_cz = maxi(_grid_max_cz, cz1)


func _on_obstacle_destroyed(obstacle: Node3D) -> void:
	_remove_alive_obstacle(obstacle)


## The fight starts over: everything that was broken in it stands again.
func put_back() -> void:
	debris_field.call(&"clear_all")
	for n in get_tree().get_nodes_in_group(&"warden_plate"):
		n.queue_free()
	for obs in _obstacles:
		if not is_instance_valid(obs) or not obs.is_destroyed():
			continue
		obs.stand_up()
		_alive_index[obs.get_instance_id()] = _alive_list.size()
		_alive_list.append(obs)


## Also cleans the alive list if an obstacle is freed externally without going
## through destroy() (prevents dangling entries in get_destructible_obstacles).
func _on_obstacle_exiting(obstacle: Node3D) -> void:
	_remove_alive_obstacle(obstacle)


func _remove_alive_obstacle(obstacle: Node3D) -> void:
	if obstacle == null or not is_instance_valid(obstacle):
		return
	var id: int = obstacle.get_instance_id()
	if not _alive_index.has(id):
		return
	var idx: int = int(_alive_index[id])
	var last_idx: int = _alive_list.size() - 1
	if idx != last_idx:
		var moved: StaticBody3D = _alive_list[last_idx]
		_alive_list[idx] = moved
		_alive_index[moved.get_instance_id()] = idx
	_alive_list.pop_back()
	_alive_index.erase(id)


## Collects unique alive obstacles from grid cells cx0..cx1 x cz0..cz1 into a
## reusable buffer (stamp-deduped, destroyed/freed entries skipped).
func _grid_collect(x0: int, x1: int, z0: int, z1: int) -> Array:
	_grid_query_id += 1
	var qid: int = _grid_query_id
	_grid_candidates.clear()
	if not _grid_bounds_valid:
		return _grid_candidates
	var cx0: int = maxi(x0, _grid_min_cx)
	var cx1: int = mini(x1, _grid_max_cx)
	var cz0: int = maxi(z0, _grid_min_cz)
	var cz1: int = mini(z1, _grid_max_cz)
	var cz: int = cz0
	while cz <= cz1:
		var cx: int = cx0
		while cx <= cx1:
			var bucket: Variant = _grid.get(Vector2i(cx, cz))
			if bucket != null:
				var arr: Array = bucket
				for k in arr.size():
					var o: Variant = arr[k]
					if not is_instance_valid(o) or not (o is StaticBody3D):
						continue
					var obs: StaticBody3D = o
					if obs._last_query_id == qid:
						continue
					obs._last_query_id = qid
					if obs.is_destroyed() or not obs.is_inside_tree():
						continue
					_grid_candidates.append(obs)
			cx += 1
		cz += 1
	return _grid_candidates


func _add_mesh_instance(mesh: Mesh, pos: Vector3, parent: Node, rot: Vector3 = Vector3.ZERO, cast_shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Returns all still-standing destructible structures owned by this hall.
func get_destructible_obstacles() -> Array:
	if not is_inside_tree():
		return []
	return _alive_list.duplicate()


func _closest_point_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var l2: float = ab.length_squared()
	if l2 <= 1e-8:
		return a
	var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return a + ab * t


## Fully destroys every standing destructible structure whose collision bounds
## intersect the sphere (center, radius). Unlike a center-only check, obstacles
## whose box merely overlaps the sphere near the edge are included too. Each
## structure is blown away from `impulse_origin` with a radial physics impulse
## scaled by `force` (0 = automatic blast strength derived from the radius).
## Returns the number of obstacles destroyed.
func destroy_obstacles_in_radius(center: Vector3, radius: float, impulse_origin: Vector3 = center, force: float = 0.0) -> int:
	if radius <= 0.0 or not is_inside_tree():
		return 0
	var effective_force: float = force if force > 0.0 else clampf(radius * 0.45, 2.5, 10.0)
	var destroyed_count: int = 0
	var r2: float = radius * radius
	# Snapshot the shared grid buffer so signal listeners calling back into the
	# datacenter during destroy() cannot corrupt this iteration.
	var candidates: Array = _grid_collect(
		floori((center.x - radius) / GRID_CELL), floori((center.x + radius) / GRID_CELL),
		floori((center.z - radius) / GRID_CELL), floori((center.z + radius) / GRID_CELL)).duplicate()
	for i in candidates.size():
		var node: StaticBody3D = candidates[i]
		if not is_instance_valid(node) or node.is_destroyed() or not node.is_inside_tree():
			continue
		var wb: AABB = node.get_aabb_world()
		if wb.size.x > 0.0:
			# Cheap squared distance from sphere center to the world AABB first.
			var qx: float = clampf(center.x, wb.position.x, wb.end.x)
			var qy: float = clampf(center.y, wb.position.y, wb.end.y)
			var qz: float = clampf(center.z, wb.position.z, wb.end.z)
			var dx: float = center.x - qx
			var dy: float = center.y - qy
			var dz: float = center.z - qz
			if dx * dx + dy * dy + dz * dz > r2:
				continue
		var dist: float = node.distance_to_point(center)
		if dist > radius:
			continue
		var c: Vector3 = node.get_center_world()
		var dir: Vector3 = c - impulse_origin
		dir.y = 0.0
		if dir.length_squared() < 0.01:
			dir = c - center
			dir.y = 0.0
		if dir.length_squared() < 0.0001:
			dir = Vector3.RIGHT
		dir = dir.normalized()
		# Impulse origin is passed as the impact point so individual chunks get
		# physically sensible radial velocities away from the blast.
		node.destroy(impulse_origin, dir, effective_force)
		destroyed_count += 1
	if destroyed_count > 0 and debris_field != null and is_instance_valid(debris_field) and debris_field.has_method(&"spawn_scorch"):
		debris_field.call(&"spawn_scorch", Vector3(center.x, 0.0, center.z), clampf(radius * 0.22, 1.1, 2.8))
	return destroyed_count


## Fully destroys every standing destructible structure whose bounds intersect
## the capsule around segment a-b with the given half width (boss jump-rope
## laser sweep). Chunks get a directional cut/sweep impulse along `impulse_dir`
## (or along the segment when zero), with a small lateral falloff. Cheap enough
## to call every physics tick. Returns the number of obstacles destroyed.
func destroy_obstacles_along_segment(a: Vector3, b: Vector3, half_width: float = 1.2, impulse_dir: Vector3 = Vector3.ZERO) -> int:
	if half_width < 0.0 or not is_inside_tree():
		return 0
	var sweep: Vector3 = impulse_dir
	if sweep.length_squared() < 0.0001:
		sweep = b - a
	sweep.y = 0.0
	if sweep.length_squared() < 0.0001:
		sweep = Vector3.FORWARD
	sweep = sweep.normalized()
	var destroyed_count: int = 0
	var hw: float = half_width
	# Only visit grid cells overlapping the capsule's XZ bounding box; snapshot
	# the shared buffer so re-entrant calls during destroy() stay safe.
	var candidates: Array = _grid_collect(
		floori((minf(a.x, b.x) - hw) / GRID_CELL), floori((maxf(a.x, b.x) + hw) / GRID_CELL),
		floori((minf(a.z, b.z) - hw) / GRID_CELL), floori((maxf(a.z, b.z) + hw) / GRID_CELL)).duplicate()
	var seg_min := Vector3(minf(a.x, b.x) - hw, minf(a.y, b.y) - hw, minf(a.z, b.z) - hw)
	var seg_max := Vector3(maxf(a.x, b.x) + hw, maxf(a.y, b.y) + hw, maxf(a.z, b.z) + hw)
	var n_candidates: int = candidates.size()
	var i: int = 0
	while i < n_candidates:
		var node: StaticBody3D = candidates[i]
		i += 1
		if not is_instance_valid(node) or node.is_destroyed() or not node.is_inside_tree():
			continue
		# Cheap world-AABB vs expanded segment bounding box reject first.
		var wb: AABB = node.get_aabb_world()
		if wb.size.x > 0.0:
			if wb.end.x < seg_min.x or wb.position.x > seg_max.x:
				continue
			if wb.end.y < seg_min.y or wb.position.y > seg_max.y:
				continue
			if wb.end.z < seg_min.z or wb.position.z > seg_max.z:
				continue
		if not node.intersects_segment(a, b, half_width):
			continue
		var c: Vector3 = node.get_center_world()
		var cut_point: Vector3 = _closest_point_on_segment(c, a, b)
		# Small perpendicular scatter so the beam cuts a wide swath through the
		# structure rather than pushing every chunk along one line.
		var lateral: Vector3 = c - cut_point
		lateral.y = 0.0
		var push: Vector3 = sweep
		if lateral.length_squared() > 0.04:
			push = (sweep * 1.0 + lateral.normalized() * 0.35).normalized()
		node.destroy(cut_point, push, 6.0)
		if debris_field != null and is_instance_valid(debris_field) and debris_field.has_method(&"spawn_scorch"):
			debris_field.call(&"spawn_scorch", Vector3(cut_point.x, 0.0, cut_point.z), 1.2)
		destroyed_count += 1
	return destroyed_count


## Boss blast helper: fully destroys every standing destructible structure whose
## collision bounds intersect the sphere (center, radius). Kept for compatibility
## with boss code/tests; `damage` scales the blast force (>= 8 is a full boss blast).
## Returns the number of obstacles destroyed.
func damage_obstacles_in_radius(center: Vector3, radius: float, damage: float) -> int:
	if radius <= 0.0 or damage <= 0.0 or not is_inside_tree():
		return 0
	var force: float
	if damage >= 8.0:
		force = clampf(damage * 0.8, 5.0, 12.0)
	else:
		force = clampf(damage * 0.6, 1.5, 5.0)
	return destroy_obstacles_in_radius(center, radius, center, force)


func _build_racks() -> void:
	# Individual rack units: 2-bay segments (3 m) that the boss can shoot open
	# one by one to carve a passage through a rack row (last unit of an odd
	# block is a single bay). Each unit is its own layer-1 StaticBody3D.
	# Parkour: every unit has a flat, continuous top ledger (visible cable-tray
	# walkway cap 2.0 m wide x 0.28 m thick) whose collision box matches the
	# cap exactly (top at y = RACK_COL_HEIGHT = 3.38). Adjacent units abut at the
	# same height/width, so running along a row has no gaps, lips or snags while
	# the lower cabinet stays 1.5 m wide for normal ground movement.
	# Visuals are batched into 3 hall-wide MultiMeshes (bay cabinets, top
	# ledgers, ledger glow strips); destroying a unit blanks just its instances.
	var rack_mesh := _make_box_mesh(Vector3(RACK_WIDTH, RACK_HEIGHT, 1.08), _rack_mat)
	var cap_unit := _make_box_mesh(Vector3.ONE, _armor_metal)
	var glow_unit := _make_box_mesh(Vector3.ONE, _packet_mat)
	var bay_xforms: Array = []
	var cap_xforms: Array = []
	var strip_xforms: Array = []
	var pending: Array = []
	var top_y: float = RACK_HEIGHT + RACK_TOP_THICKNESS * 0.5
	var unit_index: int = 0
	for row_x in RACK_ROWS_X:
		var fall_dir_x: float = -signf(row_x) if absf(row_x) > 0.001 else 1.0
		for b in RACK_BAYS.size():
			var bays: int = int(RACK_BAYS[b])
			var start_z: float = RACK_BLOCK_STARTS_Z[b]
			var bay_i: int = 0
			while bay_i < bays:
				var unit_bays: int = mini(2, bays - bay_i)
				var unit_len: float = float(unit_bays) * RACK_BAY_SPACING
				var unit_z: float = start_z + (float(bay_i) + float(unit_bays) * 0.5) * RACK_BAY_SPACING
				var shapes: Array = [
					[Vector3(RACK_WIDTH, RACK_HEIGHT, unit_len), Vector3(0.0, RACK_HEIGHT * 0.5, 0.0)],
					[Vector3(RACK_TOP_WIDTH, RACK_TOP_THICKNESS, unit_len), Vector3(0.0, top_y, 0.0)],
				]
				var unit_hp: float = 2.0 + 1.5 * float(unit_bays) # 3.5 (1 bay) / 5.0 (2 bays) bullets
				var obs := _spawn_obstacle(ObstacleScript.KIND_RACK, unit_hp, Vector3(row_x, 0.0, unit_z), 0.0, shapes, Vector3(fall_dir_x, 0.0, 0.0), "RackUnit%03d" % unit_index)
				unit_index += 1
				var bay_indices: Array = []
				for j in unit_bays:
					var bay_local_z: float = (float(j) + 0.5) * RACK_BAY_SPACING - unit_len * 0.5
					bay_indices.append(bay_xforms.size())
					bay_xforms.append(Transform3D(Basis.IDENTITY, Vector3(row_x, RACK_HEIGHT * 0.5, unit_z + bay_local_z)))
				var cap_idx: int = cap_xforms.size()
				cap_xforms.append(Transform3D(Basis.from_scale(Vector3(RACK_TOP_WIDTH, RACK_TOP_THICKNESS, unit_len)), Vector3(row_x, top_y, unit_z)))
				var strip_idx: int = strip_xforms.size()
				var strip_x: float = row_x + fall_dir_x * (RACK_TOP_WIDTH * 0.5 - 0.015)
				strip_xforms.append(Transform3D(Basis.from_scale(Vector3(0.03, 0.09, unit_len * 0.94)), Vector3(strip_x, top_y, unit_z)))
				pending.append({"obs": obs, "bays": bay_indices, "cap": cap_idx, "strip": strip_idx})
				bay_i += unit_bays
	var cull: AABB = _hall_cull_aabb()
	var bay_mmi := _add_multimesh(rack_mesh, bay_xforms, false, cull, "RackBays")
	var cap_mmi := _add_multimesh(cap_unit, cap_xforms, false, cull, "RackTrays")
	var strip_mmi := _add_multimesh(glow_unit, strip_xforms, false, cull, "RackTrayGlow")
	for item in pending:
		var obs: StaticBody3D = item["obs"]
		obs.register_multimesh_visual(bay_mmi, item["bays"])
		obs.register_multimesh_visual(cap_mmi, [item["cap"]])
		obs.register_multimesh_visual(strip_mmi, [item["strip"]])


func _build_ceiling_lights() -> void:
	var strip_mesh := _make_box_mesh(Vector3(0.62, 0.08, 9.8), _lamp_mat)
	var fixture_mesh := _make_box_mesh(Vector3(1.05, 0.28, 10.3), _dark_metal)
	var strip_xforms: Array = []
	var fixture_xforms: Array = []
	var rows: Array[float] = [-34.0, -27.0, -18.0, -9.0, 0.0, 9.0, 18.0, 27.0, 34.0]
	for x in rows:
		for i in 10:
			var z: float = -58.0 + float(i) * 13.0
			strip_xforms.append(Transform3D(Basis.IDENTITY, Vector3(x, CEILING_HEIGHT - 0.42, z)))
			fixture_xforms.append(Transform3D(Basis.IDENTITY, Vector3(x, CEILING_HEIGHT - 0.24, z)))
	_add_multimesh(fixture_mesh, fixture_xforms, false)
	_add_multimesh(strip_mesh, strip_xforms, false)
	_build_overhead_services()


func _build_floor_guides() -> void:
	# Low LED studs along the painted walkway lead the player to the core.
	var guide_mesh := _make_box_mesh(Vector3(0.10, 0.025, 0.5), _cyan_soft)
	var xforms: Array = []
	for side in [-1.0, 1.0]:
		for i in 25:
			xforms.append(Transform3D(Basis.IDENTITY, Vector3(side * 5.45, 0.012, -38.0 + float(i) * 4.0)))
	_add_multimesh(guide_mesh, xforms, false)


## Air ducts, fibre trays and roof trusses. Everything stays above the boss
## (y > 26) or tight against the walls, outside its path.
func _build_overhead_services() -> void:
	var duct := CylinderMesh.new()
	duct.top_radius = 0.95
	duct.bottom_radius = 0.95
	duct.height = 1.0
	duct.radial_segments = 20
	duct.rings = 1
	duct.material = _galv
	var ducts: Array = []
	var along := Basis(Vector3.RIGHT, PI * 0.5)
	for x in [-32.0, -22.0, -9.0, 9.0, 22.0, 32.0]:
		ducts.append(Transform3D(along.scaled_local(Vector3(1, 136, 1)), Vector3(x, CEILING_HEIGHT - 2.8, 0)))
		for i in 34:
			ducts.append(Transform3D(along.scaled_local(Vector3(1.05, 0.12, 1.05)), Vector3(x, CEILING_HEIGHT - 2.8, -66.0 + float(i) * 4.0)))
	_add_multimesh(duct, ducts, false)
	for side in [-1.0, 1.0]:
		# Maintenance gantry high on the wall.
		_queue_static_box(Vector3(2.6, 0.18, 138.0), Vector3(side * (HALL_HALF_WIDTH - 2.1), 27.0, 0.0), _dark_metal)
		for ry in [27.6, 28.2]:
			_queue_static_box(Vector3(0.08, 0.08, 138.0), Vector3(side * (HALL_HALF_WIDTH - 3.35), ry, 0.0), _yellow)
		# Yellow fibre raceway plus a ladder tray packed with cable.
		_queue_static_box(Vector3(0.5, 0.22, 137.0), Vector3(side * (HALL_HALF_WIDTH - 2.0), 8.6, 0.0), _yellow)
		_queue_static_box(Vector3(0.9, 0.06, 137.0), Vector3(side * (HALL_HALF_WIDTH - 2.1), 9.6, 0.0), _galv)
		for k in 5:
			var cable: Material = [_dark_metal, _dark_metal, _make_standard_mat(Color(0.03, 0.10, 0.26), 0.0, 0.6), _dark_metal, _make_standard_mat(Color(0.35, 0.05, 0.03), 0.0, 0.6)][k]
			_queue_static_box(Vector3(0.12, 0.12, 137.0), Vector3(side * (HALL_HALF_WIDTH - 2.4 + float(k) * 0.15), 9.70 + 0.05 * float(k % 2), 0.0), cable)
	for i in 14:
		_queue_static_box(Vector3(HALL_HALF_WIDTH * 2.0 - 1.0, 0.22, 0.22), Vector3(0, CEILING_HEIGHT - 4.6, -65.0 + float(i) * 10.0), _dark_metal)
func _build_pillars() -> void:
	# 16 pillars batched into 5 hall-wide MultiMeshes (shafts, bases, capitals,
	# cyan strips, amber strips) instead of 80 individual MeshInstances.
	var trim_unit := _make_box_mesh(Vector3.ONE, _concrete)
	var armor_unit := _make_box_mesh(Vector3.ONE, _armor_metal)
	var cyan_unit := _make_box_mesh(Vector3.ONE, _cyan_glow)
	var amber_unit := _make_box_mesh(Vector3.ONE, _hazard)
	var shaft_x: Array = []
	var base_x: Array = []
	var cap_x: Array = []
	var cyan_x: Array = []
	var amber_x: Array = []
	var pending: Array = []
	var pillar_index: int = 0
	for z in PILLAR_Z:
		for side in [-1.0, 1.0]:
			var x: float = side * PILLAR_X
			# Main shaft collision plus the wider base plinth, both on layer 1
			# (shaft spans floor to above-ceiling; decorative capital sits flush at the top).
			var shapes: Array = [
				[Vector3(1.3, CEILING_HEIGHT, 1.3), Vector3(0.0, CEILING_HEIGHT * 0.5, 0.0)],
				[Vector3(1.95, 1.1, 1.95), Vector3(0.0, 0.55, 0.0)],
			]
			var obs := _spawn_obstacle(ObstacleScript.KIND_PILLAR, 10.0, Vector3(x, 0.0, z), 0.0, shapes, Vector3(-side, 0.0, 0.0), "Pillar%02d" % pillar_index)
			pillar_index += 1
			var idxs: Array = []
			idxs.append(shaft_x.size())
			shaft_x.append(Transform3D(Basis.from_scale(Vector3(1.3, CEILING_HEIGHT, 1.3)), Vector3(x, CEILING_HEIGHT * 0.5, z)))
			idxs.append(base_x.size())
			base_x.append(Transform3D(Basis.from_scale(Vector3(1.95, 1.1, 1.95)), Vector3(x, 0.55, z)))
			idxs.append(cap_x.size())
			cap_x.append(Transform3D(Basis.from_scale(Vector3(1.8, 0.8, 1.8)), Vector3(x, CEILING_HEIGHT - 0.5, z)))
			# Emissive strip facing the central aisle + low amber marker.
			idxs.append(cyan_x.size())
			cyan_x.append(Transform3D(Basis.from_scale(Vector3(0.06, 5.0, 0.10)), Vector3(x - side * 0.67, 6.0, z)))
			idxs.append(amber_x.size())
			amber_x.append(Transform3D(Basis.from_scale(Vector3(1.4, 0.45, 1.36)), Vector3(x, 1.9, z)))
			pending.append({"obs": obs, "indices": idxs})
	var cull: AABB = _hall_cull_aabb()
	var mmis: Array = [
		_add_multimesh(trim_unit, shaft_x, false, cull, "PillarShafts"),
		_add_multimesh(armor_unit, base_x, false, cull, "PillarBases"),
		_add_multimesh(armor_unit, cap_x, false, cull, "PillarCapitals"),
		_add_multimesh(cyan_unit, cyan_x, false, cull, "PillarCyanStrips"),
		_add_multimesh(amber_unit, amber_x, false, cull, "PillarAmberStrips"),
	]
	for item in pending:
		var obs: StaticBody3D = item["obs"]
		var idxs: Array = item["indices"]
		for k in 5:
			obs.register_multimesh_visual(mmis[k], [idxs[k]])


func _build_crates() -> void:
	# 16 crates batched into 3 hall-wide MultiMeshes (bodies, frame trims,
	# amber status lights) using a shared unit box scaled per instance.
	var body_unit := _make_box_mesh(Vector3.ONE, _crate_mat)
	var trim_unit := _make_box_mesh(Vector3.ONE, _dark_metal)
	var glow_unit := _make_box_mesh(Vector3.ONE, _amber_glow)
	var body_x: Array = []
	var trim_x: Array = []
	var light_x: Array = []
	var pending: Array = []
	var crate_index: int = 0
	for entry in COVER_CRATES:
		var base_pos: Vector3 = entry[0]
		var size: Vector3 = entry[1]
		var rot_y: float = entry[2]
		var shapes: Array = [[size, Vector3(0.0, size.y * 0.5, 0.0)]]
		var crate_fall_x: float = -signf(base_pos.x) if absf(base_pos.x) > 0.1 else 1.0
		var obs := _spawn_obstacle(ObstacleScript.KIND_CRATE, 3.0, Vector3(base_pos.x, 0.0, base_pos.z), rot_y, shapes, Vector3(crate_fall_x, 0.0, 0.18), "CoverCrate%02d" % crate_index)
		crate_index += 1
		var yaw := Basis(Vector3.UP, rot_y)
		var ground := Vector3(base_pos.x, 0.0, base_pos.z)
		var body_xf := Transform3D(yaw * Basis.from_scale(size * 0.98), ground + yaw * Vector3(0.0, size.y * 0.5, 0.0))
		var trim_xf := Transform3D(yaw * Basis.from_scale(Vector3(size.x * 1.02, 0.16, size.z * 1.02)), ground + yaw * Vector3(0.0, size.y - 0.12, 0.0))
		var light_xf := Transform3D(yaw * Basis.from_scale(Vector3(size.x * 0.5, 0.07, 0.14)), ground + yaw * Vector3(0.0, size.y + 0.02, size.z * 0.28))
		var bi: int = body_x.size()
		body_x.append(body_xf)
		var ti: int = trim_x.size()
		trim_x.append(trim_xf)
		var li: int = light_x.size()
		light_x.append(light_xf)
		pending.append({"obs": obs, "body": bi, "trim": ti, "light": li})
	var cull: AABB = _hall_cull_aabb()
	var body_mmi := _add_multimesh(body_unit, body_x, true, cull, "CrateBodies")
	var trim_mmi := _add_multimesh(trim_unit, trim_x, false, cull, "CrateTrims")
	var glow_mmi := _add_multimesh(glow_unit, light_x, false, cull, "CrateStatusLights")
	for item in pending:
		var obs: StaticBody3D = item["obs"]
		obs.register_multimesh_visual(body_mmi, [item["body"]])
		obs.register_multimesh_visual(trim_mmi, [item["trim"]])
		obs.register_multimesh_visual(glow_mmi, [item["light"]])


func _build_core_bay() -> void:
	var cz: float = CORE_POSITION.z
	# Circular platform (flush enough to walk over).
	var glow_disc := MeshInstance3D.new()
	var glow_mesh := CylinderMesh.new()
	glow_mesh.top_radius = 12.9
	glow_mesh.bottom_radius = 12.9
	glow_mesh.height = 0.05
	glow_mesh.radial_segments = 64
	glow_mesh.material = _cyan_soft
	glow_disc.mesh = glow_mesh
	glow_disc.position = Vector3(0.0, 0.025, cz)
	glow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow_disc)

	var disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 12.55
	disc_mesh.bottom_radius = 12.55
	disc_mesh.height = 0.14
	disc_mesh.radial_segments = 64
	disc_mesh.material = _trim_metal
	disc.mesh = disc_mesh
	disc.position = Vector3(0.0, 0.08, cz)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

	# Flush glow rings on the platform.
	for ring_def in [[8.5, 8.78, _cyan_glow], [7.2, 7.34, _amber_glow], [11.6, 11.9, _cyan_soft]]:
		var ring_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = ring_def[0]
		torus.outer_radius = ring_def[1]
		torus.rings = 72
		torus.ring_segments = 8
		torus.material = ring_def[2]
		ring_mi.mesh = torus
		ring_mi.position = Vector3(0.0, 0.165, cz)
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring_mi)

	# Radial floor markings (batched with the other amber static boxes).
	for i in 12:
		var a: float = TAU * float(i) / 12.0 + TAU / 24.0
		var pos := Vector3(sin(a) * 9.8, 0.17, cz + cos(a) * 9.8)
		_queue_static_box(Vector3(0.16, 0.03, 2.0), pos, _amber_glow, Vector3(0.0, a, 0.0))

	# Ring of retractable pylons around the core. Each pylon is a single Node3D
	# (meshes + collision body as children) so it can sink straight down into
	# the floor when the core activates, clearing the boss exit path.
	# Collision is on layer 3 ("Player Only") so the player is blocked by the
	# pylons while bullets (mask 3) pass through.
	var pylon_radius: float = 10.4
	for i in 12:
		var a: float = TAU * (float(i) + 0.5) / 12.0
		var pylon := Node3D.new()
		pylon.name = "CorePylon%02d" % i
		pylon.position = Vector3(sin(a) * pylon_radius, 0.0, cz + cos(a) * pylon_radius)
		pylon.rotation.y = a
		add_child(pylon)
		_add_box(Vector3(1.6, 13.0, 2.0), Vector3(0.0, 6.5, 0.0), _trim_metal, Vector3.ZERO, pylon)
		_add_box(Vector3(2.3, 0.7, 2.6), Vector3(0.0, 13.2, 0.0), _armor_metal, Vector3.ZERO, pylon)
		_add_box(Vector3(1.9, 0.9, 2.3), Vector3(0.0, 0.5, 0.0), _armor_metal, Vector3.ZERO, pylon)
		# Glow strips on the inner face (local -Z points toward the core center).
		_add_box(Vector3(0.24, 10.5, 0.1), Vector3(0.0, 6.6, -1.03), _cyan_glow, Vector3.ZERO, pylon)
		_add_box(Vector3(0.9, 0.18, 0.1), Vector3(0.0, 12.0, -1.03), _red_glow, Vector3.ZERO, pylon)
		var body := StaticBody3D.new()
		body.name = "PylonBody"
		body.collision_layer = 4
		body.collision_mask = 0
		body.position = Vector3(0.0, 6.5, 0.0)
		var pcol := CollisionShape3D.new()
		var pshape := BoxShape3D.new()
		pshape.size = Vector3(1.6, 13.0, 2.0)
		pcol.shape = pshape
		body.add_child(pcol)
		pylon.add_child(body)
		_pylons.append(pylon)

	# Top ring tying the pylons together (also sinks with them).
	var top_ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = pylon_radius - 0.65
	torus.outer_radius = pylon_radius + 0.65
	torus.rings = 72
	torus.ring_segments = 12
	torus.material = _dark_metal
	top_ring.mesh = torus
	top_ring.position = Vector3(0.0, 13.65, cz)
	top_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(top_ring)
	_pylon_top_ring = top_ring

	# Hanging power conduits from the ceiling to the core halo (retract into
	# the ceiling on activation).
	for i in 4:
		var a: float = TAU * (float(i) + 0.5) / 4.0
		var conduit := Node3D.new()
		conduit.name = "CoreConduit%d" % i
		conduit.position = Vector3(sin(a) * pylon_radius, CEILING_HEIGHT - 4.1, cz + cos(a) * pylon_radius)
		conduit.rotation.y = a
		add_child(conduit)
		_add_box(Vector3(0.6, 8.6, 0.6), Vector3.ZERO, _dark_metal, Vector3.ZERO, conduit)
		_add_box(Vector3(0.16, 8.0, 0.16), Vector3(0.0, 0.0, -0.36), _cyan_soft, Vector3.ZERO, conduit)
		_pylon_conduits.append(conduit)


## Core-bay telegraph FX: pulsing outer halo ring that heats up cyan -> amber ->
## red as the Genesis Core takes hits, plus an expanding activation wave ring.
func _build_core_fx() -> void:
	var cz: float = CORE_POSITION.z
	_core_halo_mat = _make_glow_mat(Color(0.1, 0.75, 1.0), 1.1)
	_core_halo = MeshInstance3D.new()
	_core_halo.name = "CoreTelegraphHalo"
	var halo_torus := TorusMesh.new()
	halo_torus.inner_radius = 13.15
	halo_torus.outer_radius = 13.42
	halo_torus.rings = 96
	halo_torus.ring_segments = 6
	halo_torus.material = _core_halo_mat
	_core_halo.mesh = halo_torus
	_core_halo.position = Vector3(0.0, 0.17, cz)
	_core_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core_halo.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_core_halo)

	_activation_wave_mat = _make_glow_mat(Color(0.55, 0.86, 1.0), 7.5)
	_activation_wave = MeshInstance3D.new()
	_activation_wave.name = "CoreActivationWave"
	var wave_torus := TorusMesh.new()
	wave_torus.inner_radius = 0.92
	wave_torus.outer_radius = 1.0
	wave_torus.rings = 96
	wave_torus.ring_segments = 6
	wave_torus.material = _activation_wave_mat
	_activation_wave.mesh = wave_torus
	_activation_wave.position = Vector3(0.0, 0.21, cz)
	_activation_wave.scale = Vector3(11.2, 1.0, 11.2)
	_activation_wave.visible = false
	_activation_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_activation_wave.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_activation_wave)


	# Tall core energy beam rising from the machine toward the ceiling: makes the
	# Genesis Core read as the hall's focal beacon from spawn and telegraphs hits.
	_core_beam_mat = _shader_material(CORE_BEAM_SHADER, {"color": Color(0.2, 0.75, 1.0), "intensity": 0.0, "flow_speed": 0.6})
	_core_beam = MeshInstance3D.new()
	_core_beam.name = "CoreEnergyBeam"
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.55
	beam_mesh.bottom_radius = 1.75
	beam_mesh.height = 18.4
	beam_mesh.radial_segments = 24
	beam_mesh.rings = 1
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	beam_mesh.material = _core_beam_mat
	_core_beam.mesh = beam_mesh
	_core_beam.position = Vector3(0.0, 12.8 + 9.2, cz)
	_core_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core_beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_core_beam)


func _add_label(text: String, pos: Vector3, rot_y: float, pixel_size: float, color: Color, font_size: int = 72) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.modulate = color
	label.outline_size = 8
	label.outline_modulate = Color(0.01, 0.02, 0.04, 0.9)
	label.shaded = false
	label.double_sided = false
	label.position = pos
	label.rotation.y = rot_y
	add_child(label)
	_signs.append(label)
	return label


func _build_signs() -> void:
	# Far-wall core signage sized to fit the unobstructed centre corridor view
	# (between the far pillar pair) from both spawn and core-bay approaches, and
	# to sit well above the 25 m boss silhouette.
	_add_label("GENESIS CORE // CONTAINMENT SECTOR 07", Vector3(0.0, 33.5, -HALL_HALF_LENGTH + 0.65), 0.0, 0.022, Color(0.35, 0.82, 1.0))
	_add_label("GENESIS CORE", Vector3(0.0, 39.0, -HALL_HALF_LENGTH + 0.65), 0.0, 0.0235, Color(0.5, 0.88, 1.0), 96)
	# Side-wall signs float 0.25 m in front of the structural ribs so no glyphs
	# are clipped by the protruding ribs.
	_alarm_labels.append([_add_label("HYPERION DATACENTER // HALL A", Vector3(-HALL_HALF_WIDTH + 1.5, 11.2, -24.0), PI * 0.5, 0.026, Color(0.35, 0.78, 1.0)), "HYPERION DATACENTER // HALL A", "EVACUATE // HALL A", Color(0.35, 0.78, 1.0)])
	_alarm_labels.append([_add_label("NODE CLUSTER // 1,024 RACKS ONLINE", Vector3(HALL_HALF_WIDTH - 1.5, 11.2, 12.0), -PI * 0.5, 0.026, Color(0.35, 0.78, 1.0)), "NODE CLUSTER // 1,024 RACKS ONLINE", "CONTAINMENT BREACH", Color(0.35, 0.78, 1.0)])
	_add_label("EMERGENCY EXIT SEALED", Vector3(0.0, 13.5, HALL_HALF_LENGTH - 0.65), PI, 0.028, Color(1.0, 0.5, 0.18))
	# Shifted off-centre so the sealed legacy-sector doorway (and its own
	# labels mounted by level/legacy_portal.gd) sits cleanly in the centre bay.
	_add_label("CAUTION // GENESIS CORE BAY", Vector3(-15.4, 9.2, -HALL_HALF_LENGTH + 0.65), 0.0, 0.022, Color(1.0, 0.55, 0.15))


func _add_omni(pos: Vector3, color: Color, energy: float, light_range: float, attenuation: float = 1.2) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = attenuation
	light.shadow_enabled = false
	add_child(light)
	return light


func _build_lights() -> void:
	# Even white working light down the nave and over the rack aisles.
	for z in [-58.0, -38.0, -18.0, 2.0, 22.0, 42.0, 60.0]:
		_hall_lights.append(_add_omni(Vector3(0.0, 14.0, z), Color(0.93, 0.96, 1.0), HALL_LIGHT, 31.0, 1.25))
	# Cool rim light over the core bay (pulsed by the core telegraph FX in _process).
	_core_rim_light = _add_omni(Vector3(0.0, 15.0, -44.0), Color(0.4, 0.76, 1.0), 6.5, 42.0, 0.95)
	# Emergency beacons: dark until the breach.
	for v in [Vector3(-17, 10, -34), Vector3(17, 10, -8), Vector3(-17, 10, 18)]:
		var b := _add_omni(v, Color(1.0, 0.07, 0.03), 0.0, 28.0, 1.0)
		b.visible = false
		_beacons.append(b)
	# Hard backlight that throws the Warden's shadow down the hall at the player.
	_key_light = SpotLight3D.new()
	_key_light.name = "BreachKey"
	_key_light.light_color = Color(1.0, 0.80, 0.62)
	_key_light.spot_range = 95.0
	_key_light.spot_angle = 32.0
	_key_light.spot_attenuation = 0.45
	_key_light.spot_angle_attenuation = 0.6
	_key_light.light_energy = 0.0
	_key_light.shadow_enabled = true
	_key_light.shadow_blur = 1.4
	_key_light.visible = false
	add_child(_key_light)
	_boss_fill = _add_omni(Vector3.ZERO, FILL, 0.0, 28.0, 0.8)
	_boss_fill.visible = false
	# UNIT-07's shoulder lamp, once the hall is dark. Its shadows do the work.
	_torch = SpotLight3D.new()
	_torch.name = "ShoulderLamp"
	_torch.light_color = Color(0.86, 0.93, 1.0)
	_torch.spot_range = 52.0
	_torch.spot_angle = 24.0
	_torch.spot_attenuation = 0.55
	_torch.spot_angle_attenuation = 0.8
	_torch.light_volumetric_fog_energy = 0.7 # it lights what is there, not the air in front of his face
	_torch.shadow_enabled = true
	_torch.light_projector = _lamp_cookie()
	_torch.visible = false
	add_child(_torch)
	# Cold vapour lying on the floor; it crawls out of this.
	_mist = FogMaterial.new()
	_mist.density = 0.0
	_mist.albedo = Color(0.55, 0.5, 0.55)
	_mist.height_falloff = 0.9
	_mist.edge_fade = 0.2
	_mist_box = FogVolume.new()
	_mist_box.size = Vector3(HALL_HALF_WIDTH * 2.0, 6.0, 136.0)
	_mist_box.position.y = 2.6
	_mist_box.material = _mist
	_mist_box.visible = false
	add_child(_mist_box)
	_scares = HallScares.new()
	_scares.name = "HallScares"
	_scares.hall = self
	add_child(_scares)
	# One-shot captures so floor, racks and robots mirror the real hall.
	for z in [-46.0, 0.0, 46.0]:
		var pr := ReflectionProbe.new()
		pr.update_mode = ReflectionProbe.UPDATE_ONCE
		pr.box_projection = true
		pr.interior = true
		# Inside its box a probe replaces the hall's ambient light, so it has to carry it.
		pr.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		pr.ambient_color = Color(0.86, 0.91, 1.0)
		pr.ambient_color_energy = AMBIENT_CALM * PROBE_SHARE
		pr.size = Vector3(HALL_HALF_WIDTH * 2.0, CEILING_HEIGHT, 50.0)
		pr.origin_offset = Vector3(0.0, 5.0 - CEILING_HEIGHT * 0.5, 0.0)
		pr.position = Vector3(0.0, CEILING_HEIGHT * 0.5, z)
		pr.max_distance = 90.0
		pr.blend_distance = 3.0
		add_child(pr)
		_probes.append(pr)
	_build_failure_sparks()


## Arcing fixtures: bursts of sparks raining from dead ceiling lights.
func _build_failure_sparks() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 40.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 7.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(6.0, 3.0, 1.1)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.045)
	q.material = mat
	for v in [Vector3(-6, CEILING_HEIGHT - 1.0, -20), Vector3(6, CEILING_HEIGHT - 1.0, 6), Vector3(-12, CEILING_HEIGHT - 1.0, 19), Vector3(12, CEILING_HEIGHT - 1.0, -33)]:
		var ps := GPUParticles3D.new()
		ps.name = "FixtureSparks"
		ps.amount = 90
		ps.lifetime = 2.4
		ps.explosiveness = 0.86
		ps.randomness = 0.4
		ps.process_material = pm
		ps.draw_pass_1 = q
		ps.position = v
		ps.emitting = false
		ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ps.visibility_aabb = AABB(Vector3(-14, -32, -14), Vector3(28, 34, 28))
		ps.add_to_group(&"dc_failure_sparks")
		add_child(ps)


## 0 = working hall, 1 = containment breach. Rolls in when the core opens and
## eases back once the Warden is dead.
func _update_alert(delta: float) -> void:
	var ending: bool = _end != null and _end.active
	var target: float = 1.0 if core_was_activated and (ending or not boss_was_defeated) else 0.0
	if is_equal_approx(_alert, target) and target == 0.0 and not _scares.busy and _scares.cut > 900.0:
		return
	var was: float = _alert
	# Blackout while the Warden climbs out; `flare` is the roar.
	var lit: float = 1.0 - _scares.dark
	var flare: float = 0.0
	if _intro != null and is_instance_valid(_intro):
		lit = 1.0 - _intro.dark
		flare = _intro.flare * lit
	if boss != null and is_instance_valid(boss) and boss._dread != null:
		# Dark, never blind: you are fighting. Only the hunt with the lamp gets all of it.
		var d: Node = boss._dread
		lit *= (1.0 - (0.70 if d.mode in d.ALONE else 0.55) * d.dark) * (1.0 - 0.18 * d.gloom)
	if ending:
		lit *= 1.0 - _end.dark
	if _end != null:
		_rack_mat.set_shader_parameter(&"turned", _end.turned)
	_alert = move_toward(_alert, target, delta / 2.6)
	# How much of the hall still has lamps burning over it.
	var room: float = lerpf(0.16, 1.0, smoothstep(-45.0, 45.0, _scares.cut)) if _scares.cut < 900.0 else 1.0
	for m: ShaderMaterial in [_lamp_mat, _shaft_mat]:
		m.set_shader_parameter(&"cut", _scares.cut)
	_shaft_mat.set_shader_parameter(&"power", lit * (1.0 - 0.8 * _alert))
	_wall_mat.set_shader_parameter(&"wet", smoothstep(0.0, 1.0, _alert))
	_rack_mat.set_shader_parameter(&"led_energy", 2.6 * lerpf(0.18, 1.0, lit))
	_cyan_soft.emission_energy_multiplier = 1.2 * lit * lerpf(1.0, 0.35, _alert)
	_cyan_glow.emission_energy_multiplier = 2.4 * lit * lerpf(1.0, 0.45, _alert)
	_amber_glow.emission_energy_multiplier = 2.6 * lerpf(0.03, 1.0, lit) * lerpf(1.0, 0.5, _alert)
	for l in _signs:
		l.transparency = 1.0 - lerpf(0.05, 1.0, lit)
	_cables.visible = core_was_activated
	_lamp_mat.set_shader_parameter(&"alert", _alert)
	_lamp_mat.set_shader_parameter(&"power", lit)
	_floor_mat.set_shader_parameter(&"wet", smoothstep(0.0, 1.0, _alert))
	var waking: bool = _intro != null and is_instance_valid(_intro) and _intro.active
	_mist.density = (0.045 if waking else 0.11) * _alert
	_torch.light_volumetric_fog_energy = 0.22 if waking else 0.7 # it has to land on the thing, not in front of it
	_mist_box.visible = _alert > 0.0
	if (was == 0.0) != (_alert == 0.0):
		var on: bool = target > 0.5
		for b in _beacons:
			b.visible = on
		_key_light.visible = on
		_boss_fill.visible = on
		for ps in get_tree().get_nodes_in_group(&"dc_failure_sparks"):
			(ps as GPUParticles3D).emitting = on
		for i in _alarm_labels.size():
			var a: Array = _alarm_labels[i]
			(a[0] as Label3D).text = a[2] if on else a[1]
			(a[0] as Label3D).modulate = Color(1.0, 0.16, 0.08) if on else a[3]
	for i in _hall_lights.size():
		var gone: float = smoothstep(0.0, 0.14, _alert * 1.3 - float(i) / 7.0)
		_hall_lights[i].light_energy = lerpf(HALL_LIGHT, HALL_ALERT, gone) * lerpf(0.05, 1.0, lit) * (1.0 - smoothstep(_scares.cut - 2.0, _scares.cut + 2.0, _hall_lights[i].position.z))
		_hall_lights[i].light_color = Color(0.93, 0.96, 1.0).lerp(Color(0.62, 0.76, 1.0), gone)
	for i in _beacons.size():
		# Sweeping-beacon rhythm, staggered along the hall.
		var s: float = maxf(sin(_fx_time * 4.4 - float(i) * 1.05), 0.0)
		_beacons[i].light_energy = _alert * lit * (0.5 + 14.0 * s * s * s + 26.0 * flare)
	for p in _probes:
		p.intensity = lerpf(1.0, 0.20, _alert) * lerpf(0.12, 1.0, lit) * room
	environment.ambient_light_energy = lerpf(AMBIENT_CALM, AMBIENT_ALERT, _alert) * lerpf(0.07 if ending else 0.22, 1.0, lit) * room
	for p in _probes:
		p.ambient_color = Color(0.86, 0.91, 1.0).lerp(Color(0.56, 0.64, 0.82), _alert)
		p.ambient_color_energy = environment.ambient_light_energy * PROBE_SHARE
	# Smoke thickens until the far end of the hall is gone.
	environment.fog_density = lerpf(0.0022, 0.0125, _alert)
	environment.fog_light_color = Color(0.16, 0.18, 0.21).lerp(Color(0.115, 0.046, 0.050) * lerpf(0.35, 1.0, lit), _alert)
	environment.ambient_light_color = Color(0.86, 0.91, 1.0).lerp(Color(0.56, 0.64, 0.82), _alert)
	if _key_light.visible and boss != null and is_instance_valid(boss):
		var pl: Node3D = _find_player()
		var away := Vector3(0, 0, -1)
		if pl != null:
			away = (boss.global_position - pl.global_position) * Vector3(1, 0, 1)
			away = away.normalized() if away.length() > 1.0 else Vector3(0, 0, -1)
		var at: Vector3 = boss.global_position + away * 27.0
		at = Vector3(clampf(at.x, -36.0, 36.0), CEILING_HEIGHT - 9.0, clampf(at.z, -66.0, 66.0))
		_key_light.global_position = _key_light.global_position.lerp(at, 1.0 - exp(-delta * 1.6)) if was > 0.0 else at
		var look: Vector3 = boss.global_position - away * 14.0 + Vector3.UP * 2.0
		if _key_light.global_position.distance_to(look) > 1.0:
			_key_light.look_at(look, Vector3.UP)
		var key: float = lit
		if boss._walled and not boss._airborne and boss.state == 2:
			# On the wall a failing lamp rakes down it, so it is all edges.
			var out: float = signf(boss._flat.x)
			_key_light.global_position = Vector3(out * 24.0, minf(boss.global_position.y + 15.0, 43.0), boss.global_position.z - 12.0)
			_key_light.look_at(boss.global_position, Vector3.UP)
			key = 3.6 + 1.6 * sin(_fx_time * 6.0)
		_key_light.light_energy = _alert * key * (17.0 + 34.0 * flare)
		# Low fill on the side facing the player so the armour never goes black.
		_boss_fill.global_position = boss.global_position - away * 13.0 + Vector3.UP * 9.0
		_boss_fill.light_energy = _alert * lit * 24.0
		if boss._club.on:
			# On its feet it is thirty metres of it.
			_boss_fill.global_position.y = 17.0
			_boss_fill.light_energy *= 1.8
		if boss._dread.mode == 14 and boss._dread._lit:
			# The strobe has to show all of it, once, from below.
			_boss_fill.global_position = boss.global_position - away * 11.0 + Vector3.UP * 5.0
			_boss_fill.light_color = Color(0.80, 0.90, 1.0)
			_boss_fill.light_energy = 26.0
		else:
			_boss_fill.light_color = FILL
		if boss._walled and not boss._airborne and boss.state == 2:
			_boss_fill.global_position = Vector3(signf(boss._flat.x) * 27.0, boss.global_position.y + 1.0, boss.global_position.z)
			_boss_fill.light_energy = _alert * (3.0 + 7.0 * lit)


func _update_torch(delta: float) -> void:
	var pl: Node3D = director.player if director != null else null
	var on: bool = (_alert > 0.0 or _scares.lamp > 0.0) and pl != null and is_instance_valid(pl)
	_torch.visible = on
	if not on:
		_dust_mat.set_shader_parameter(&"lamp_pow", 0.0)
		return
	var cam: Camera3D = pl.player_input.camera_camera
	var fwd: Vector3 = -cam.global_basis.z
	_torch.global_position = pl.global_position + Vector3.UP * 1.75 + cam.global_basis.x * 0.45 + fwd * 0.7
	var want := Basis.looking_at(fwd, Vector3.UP if absf(fwd.y) < 0.98 else Vector3.FORWARD)
	# Lags the head a touch, like something strapped on, and rides the walk.
	var walk: float = clampf(Vector2(pl.velocity.x, pl.velocity.z).length() / 6.0, 0.0, 1.0)
	want = want * Basis.from_euler(Vector3(0.011 * sin(_fx_time * 11.0), 0.014 * sin(_fx_time * 5.5), 0.0) * walk + Vector3(0.004 * sin(_fx_time * 1.7), 0.005 * sin(_fx_time * 1.1), 0.0))
	_torch.global_basis = _torch.global_basis.orthonormalized().slerp(want, 1.0 - exp(-14.0 * delta))
	# Aiming narrows it to a long hard beam.
	var tight: float = 1.0 if pl.player_input.aiming else 0.0
	var power: float = maxf(_alert, _scares.lamp)
	# It falters when the thing gets close.
	var near: float = 0.0
	if boss != null and is_instance_valid(boss) and not boss_was_defeated and boss.state == 2:
		near = 1.0 - smoothstep(9.0, 20.0, boss.global_position.distance_to(pl.global_position))
		var d: Node = boss._dread
		if d.mode in d.ALONE:
			# The hall is out and this is all there is, when there is this.
			power = d.lamp * 2.3
			near = 0.0
		else:
			power *= 1.0 - 0.97 * smoothstep(0.88, 1.0, d.dark)
	if _intro != null and is_instance_valid(_intro) and _intro.active:
		power = _intro.lamp * 2.6
		tight = 0.0
		near = -1.0
	_focus = lerpf(_focus, tight, 1.0 - exp(-10.0 * delta))
	# A slow sag now and then, never a flicker.
	var cut: float = 1.0 - 0.6 * maxf(near, 0.0) * smoothstep(0.5, 1.0, sin(_fx_time * 5.0) * sin(_fx_time * 1.3))
	_torch.spot_angle = lerpf(34.0, 15.0, _focus)
	_torch.spot_range = lerpf(54.0, 85.0, _focus)
	_torch.light_energy = lerpf(75.0, 150.0, _focus) * power * cut
	_near_dust.global_position = pl.global_position + Vector3.UP * 4.0 + fwd * 9.0
	_dust_mat.set_shader_parameter(&"lamp_pos", _torch.global_position)
	_dust_mat.set_shader_parameter(&"lamp_dir", -_torch.global_basis.z)
	_dust_mat.set_shader_parameter(&"lamp_cos", cos(deg_to_rad(_torch.spot_angle)))
	_dust_mat.set_shader_parameter(&"lamp_pow", power * cut * lerpf(1.0, 1.6, _focus))


## Is the player's lamp on something `size` metres across at `at`?
func lamp_sees(at: Vector3, size: float) -> bool:
	if not _torch.visible or _torch.light_energy < 20.0:
		return false
	var to: Vector3 = at - _torch.global_position
	var d: float = to.length()
	if Vaults.blocked(_torch.global_position, at):
		return false
	return d < _torch.spot_range * 0.8 and (-_torch.global_basis.z).angle_to(to) < deg_to_rad(_torch.spot_angle) * 0.75 + atan(size * 0.5 / maxf(d, 1.0))


## With only the lamp left there are no readouts, and nothing at all over its face.
func _update_hud_quiet() -> void:
	var pl: Node3D = director.player if director != null else null
	if pl == null or not is_instance_valid(pl) or (_intro != null and is_instance_valid(_intro) and _intro.active):
		return
	var out: bool = false
	var face: bool = false
	if boss != null and is_instance_valid(boss) and boss.state == 2:
		out = boss._dread.mode in boss._dread.ALONE
		face = boss._face_t > 0.0
	pl._boss_health_hud.quiet = out
	if face != _hud_hidden:
		_hud_hidden = face
		pl._hud_layer.visible = not face


func drop_lamps(z: float) -> void:
	_scares.drop(z)


## What the beam looks like on a wall: a hot middle, the reflector's rings, dirt.
func _lamp_cookie() -> ImageTexture:
	var n: int = 192
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var dirt := FastNoiseLite.new()
	dirt.frequency = 0.035
	for y in n:
		for x in n:
			var p := Vector2(float(x) - n * 0.5, float(y) - n * 0.5) / (n * 0.5)
			var d: float = p.length()
			var v: float = 0.34 + 0.66 * exp(-d * d * 9.0)
			v += 0.16 * exp(-pow((d - 0.62) / 0.035, 2.0)) + 0.09 * exp(-pow((d - 0.40) / 0.05, 2.0)) - 0.06 * exp(-pow((d - 0.52) / 0.04, 2.0))
			v *= 0.90 + 0.10 * sin(atan2(p.y, p.x) * 7.0 + d * 5.0)
			v *= 1.0 - 0.45 * smoothstep(0.12, 0.5, dirt.get_noise_2d(x, y))
			v *= 1.0 - smoothstep(0.80, 0.97, d)
			img.set_pixel(x, y, Color(v, v * lerpf(1.0, 0.95, d), v * lerpf(1.0, 0.86, d)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Conduit and cable torn out of the roof when the core goes. It never hangs still.
func _build_cables() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
varying float hot;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float down = 0.5 - VERTEX.y;
	float s = o.x * 1.7 + o.z;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w.x += (sin(TIME * 0.7 + s) * 0.55 + sin(TIME * 1.9 + s * 2.0) * 0.12) * down * down * 1.8 + sin(down * 7.0 + s) * 0.35 * down;
	w.z += (cos(TIME * 0.55 + s * 1.3) * 0.5) * down * down * 1.8 + cos(down * 5.0 + s) * 0.45 * down;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	hot = step(0.985, down) * step(0.75, fract(s * 3.71));
}
void fragment() {
	ALBEDO = vec3(0.022, 0.020, 0.022);
	ROUGHNESS = 0.32;
	METALLIC = 0.1;
	EMISSION = vec3(6.0, 1.6, 0.4) * hot * step(0.55, fract(sin(floor(TIME * 3.0) * 12.9) * 4375.5));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var c := CylinderMesh.new()
	c.top_radius = 0.09
	c.bottom_radius = 0.07
	c.height = 1.0
	c.radial_segments = 5
	c.rings = 14
	c.cap_top = false
	c.material = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var xf: Array = []
	for i in 40:
		var at := Vector3(rng.randf_range(-36.0, 36.0), CEILING_HEIGHT - 4.5, rng.randf_range(-58.0, 40.0))
		# Clumps, a few strands off the same break.
		for k in rng.randi_range(2, 4):
			var len: float = rng.randf_range(12.0, 33.0)
			var w: float = rng.randf_range(0.6, 1.7)
			xf.append(Transform3D(Basis.from_scale(Vector3(w, len, w)), at + Vector3(rng.randf_range(-0.9, 0.9), -len * 0.5, rng.randf_range(-0.9, 0.9))))
	_cables = _add_multimesh(c, xf, true, AABB(), "TornCables")
	_cables.visible = false


## Floating dust/data motes drifting through the whole hall plus soft
## volumetric light shafts under the central ceiling strips.
func _build_atmosphere() -> void:
	var motes := GPUParticles3D.new()
	motes.name = "AirMotes"
	motes.amount = 900
	motes.lifetime = 14.0
	motes.preprocess = 14.0
	motes.local_coords = false
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.visibility_aabb = AABB(Vector3(-HALL_HALF_WIDTH, -2.0, -HALL_HALF_LENGTH), Vector3(HALL_HALF_WIDTH * 2.0, 26.0, HALL_HALF_LENGTH * 2.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(HALL_HALF_WIDTH - 1.0, 11.0, HALL_HALF_LENGTH - 1.0)
	pm.direction = Vector3(0.3, 0.2, -0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0.0, 0.015, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.scale_min = 0.4
	pm.scale_max = 1.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	motes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	# Dust is only there when light is on it.
	var dust := Shader.new()
	dust.code = """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
uniform vec3 lamp_pos;
uniform vec3 lamp_dir = vec3(0.0, 0.0, -1.0);
uniform float lamp_cos = 0.9;
uniform float lamp_pow = 0.0;
uniform float base = 0.25;
varying float lum;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float k = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * k, INV_VIEW_MATRIX[1] * k, INV_VIEW_MATRIX[2] * k, MODEL_MATRIX[3]);
	vec3 d = o - lamp_pos;
	float l = length(d);
	float cone = smoothstep(lamp_cos, mix(lamp_cos, 1.0, 0.5), dot(d / max(l, 0.01), lamp_dir));
	lum = (base + lamp_pow * cone * 5.0 / (1.0 + l * l * 0.02)) * smoothstep(0.5, 2.5, -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z);
}
void fragment() {
	ALBEDO = vec3(0.75, 0.86, 1.0) * lum * COLOR.a * max(1.0 - 2.0 * length(UV - 0.5), 0.0);
}
"""
	_dust_mat = ShaderMaterial.new()
	_dust_mat.shader = dust
	quad.material = _dust_mat
	motes.draw_pass_1 = quad
	# A thicker handful that stays round the player, for the beam to find.
	_near_dust = motes.duplicate() as GPUParticles3D
	_near_dust.name = "NearDust"
	_near_dust.amount = 420
	_near_dust.lifetime = 6.0
	_near_dust.preprocess = 0.0
	_near_dust.visibility_aabb = AABB(Vector3(-20, -12, -20), Vector3(40, 24, 40))
	var npm := pm.duplicate() as ParticleProcessMaterial
	npm.emission_box_extents = Vector3(11.0, 5.0, 11.0)
	_near_dust.process_material = npm
	add_child(_near_dust)
	motes.position = Vector3(0.0, 11.5, 0.0)
	add_child(motes)

	# Fake light shafts: soft additive gradient prisms under ceiling strips.
	var shaft_shader := Shader.new()
	shaft_shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(0.45, 0.7, 1.0);
uniform float intensity = 0.014;
uniform float power = 1.0;
uniform float cut = 1000.0;
varying float on;
void vertex() { on = step(MODEL_MATRIX[3].z, cut); }
void fragment() {
	float ndv = abs(dot(NORMAL, VIEW));
	float down = clamp(UV.y * 2.0, 0.0, 1.0); // the side of a cylinder is only given half of it
	float v = smoothstep(0.0, 1.0, down); // fade toward the floor
	float edge = pow(ndv, 2.5);
	ALBEDO = color * intensity * power * on * (1.0 - v) * edge;
}
"""
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = shaft_shader
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.6
	shaft_mesh.bottom_radius = 3.2
	shaft_mesh.height = 22.0
	shaft_mesh.radial_segments = 20
	shaft_mesh.rings = 1
	shaft_mesh.cap_top = false
	shaft_mesh.cap_bottom = false
	shaft_mesh.material = _shaft_mat
	# Single central nave row (10 additive prisms) keeps the cathedral depth cue
	# while limiting transparent overdraw on integrated GPUs.
	var xforms: Array = []
	for i in 10:
		var z: float = -58.0 + float(i) * 13.0
		var b := Basis.IDENTITY.scaled(Vector3(1.0, 1.0, 3.2))
		xforms.append(Transform3D(b, Vector3(0.0, CEILING_HEIGHT - 0.5 - 11.0, z)))
	_add_multimesh(shaft_mesh, xforms, false, AABB(), "LightShafts")
	_build_cables()


func _spawn_core() -> void:
	core = CoreScript.new()
	core.name = "GenesisCore"
	core.hits_required = CORE_HITS_REQUIRED
	core.position = CORE_POSITION
	add_child(core)
	core.hit_taken.connect(_on_core_hit_taken)
	core.activated.connect(_on_core_activated)


## Adds the objective panel HUD (top-left only) + narration triggers.
func _build_objective_hud() -> void:
	objective_hud = ObjectiveHudScript.new()
	objective_hud.name = "ObjectiveHUD"
	add_child(objective_hud)
	objective_hud.configure(core, CORE_HITS_REQUIRED)


func get_objective_hud() -> CanvasLayer:
	return objective_hud


## Parks the whole hall once the player has left for the restored original
## station or the city: stops all processing (including the always-processing
## overclock director), hides its full-screen post/HUD CanvasLayers and stops
## the 1400 hall air motes. Nothing is freed, so the hall stays intact.
func _exit_tree() -> void:
	ViewQuality.end(get_window(), self)


func park_for_transition() -> void:
	# Parked mid-hush, the Warden would leave every bus turned down for good.
	if is_instance_valid(boss) and is_instance_valid(boss._dread):
		boss._dread.still = 0.0
		boss._dread._quieten()
	ViewQuality.end(get_window(), self)
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)
	set_physics_process(false)
	if director != null and is_instance_valid(director):
		director.process_mode = Node.PROCESS_MODE_DISABLED
		director.set_process(false)
		director.set_physics_process(false)
		var fx: Node = director.get_node_or_null(^"OverclockFX")
		if fx is CanvasLayer:
			(fx as CanvasLayer).visible = false
		var oc_hud: Node = director.get_node_or_null(^"OverclockHUD")
		if oc_hud is CanvasLayer:
			(oc_hud as CanvasLayer).visible = false
	if objective_hud != null and is_instance_valid(objective_hud):
		objective_hud.visible = false
	var motes: Node = get_node_or_null(^"AirMotes")
	if motes is GPUParticles3D:
		(motes as GPUParticles3D).emitting = false
		(motes as GPUParticles3D).visible = false


func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "GiantRobot"
	boss.set("projectile_parent", self)
	boss.position = CORE_POSITION + Vector3(0.0, -18.0, 0.0)
	add_child(boss)
	if boss.has_signal(&"died"):
		boss.connect(&"died", _on_boss_died)


## True only after the giant robot has genuinely died (not while dormant,
## emerging, or merely because a raw signal was poked).
func _on_boss_died() -> void:
	if boss_was_defeated:
		return
	if boss != null and is_instance_valid(boss):
		var dead_flag: Variant = boss.get(&"_dead")
		var state_value: Variant = boss.get(&"state")
		var actually_dead: bool = dead_flag == true
		if not actually_dead and typeof(state_value) == TYPE_INT:
			# datacenter_boss.gd State.DEAD == 3
			actually_dead = int(state_value) == 3
		if not actually_dead:
			return
	boss_was_defeated = true
	# The door waits for what it has to say.
	_end = EndScript.new()
	_end.name = "BossEnd"
	add_child(_end)
	_end.door_wanted.connect(func() -> void: boss_defeated.emit())
	_end.start(boss, _find_player())


func is_boss_defeated() -> bool:
	return boss_was_defeated


func is_boss_alive() -> bool:
	if boss == null or not is_instance_valid(boss):
		return false
	if boss.has_method(&"is_alive"):
		return bool(boss.call(&"is_alive"))
	return not boss_was_defeated


func _on_core_hit_taken(hits_taken: int, hits_required: int) -> void:
	# Core handles its own visuals; flash the telegraph halo and update the HUD.
	_core_hit_pulse = 1.0
	if objective_hud != null and is_instance_valid(objective_hud):
		objective_hud.update_core_hits(hits_taken, hits_required)


func _on_core_activated() -> void:
	if core_was_activated:
		return
	core_was_activated = true
	core_activated.emit()
	if objective_hud != null and is_instance_valid(objective_hud):
		objective_hud.on_core_activated()
	# Sink the pylon cage into the floor right as the core opens so the boss
	# has a completely clear exit.
	_play_core_activation_fx()
	_retract_core_pillars()
	# The opened machine drops down the shaft so nothing stands in the way.
	var drop := create_tween()
	drop.tween_property(core, ^"position:y", CORE_POSITION.y - 15.0, 1.5).set_delay(0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	drop.tween_callback(core.hide)
	if boss == null or not is_instance_valid(boss):
		return
	var target := _find_player()
	boss.begin_emergence(CORE_POSITION, target)
	_intro = IntroScript.new()
	_intro.name = "BossIntro"
	add_child(_intro)
	_intro.start(boss, target, CORE_POSITION, debris_field)
	boss_was_spawned = true
	boss_spawned.emit(boss)


## Activation spectacle: expanding floor wave, big cyan flash, a ring of dust
## and a short camera shake (all pooled / single tween).
func _play_core_activation_fx() -> void:
	if _activation_wave != null and is_instance_valid(_activation_wave) and _activation_wave_mat != null:
		_activation_wave.visible = true
		_activation_wave.scale = Vector3(11.2, 1.0, 11.2)
		_activation_wave_mat.emission_energy_multiplier = 7.5
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_activation_wave, ^"scale", Vector3(30.0, 1.0, 30.0), 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_activation_wave_mat, ^"emission_energy_multiplier", 0.0, 1.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(_hide_activation_wave)
	if debris_field != null and is_instance_valid(debris_field):
		if debris_field.has_method(&"spawn_flash"):
			debris_field.call(&"spawn_flash", CORE_POSITION + Vector3(0.0, 6.0, 0.0), Color(0.55, 0.86, 1.0), 18.0, 46.0, 0.9)
		if debris_field.has_method(&"spawn_dust"):
			debris_field.call(&"spawn_dust", CORE_POSITION + Vector3(0.0, 1.2, 0.0), 4.8, Color(0.33, 0.42, 0.54, 0.42))
			debris_field.call(&"spawn_dust", CORE_POSITION + Vector3(0.0, 2.0, 0.0), 3.8, Color(0.3, 0.38, 0.5, 0.36))
		if debris_field.has_method(&"spawn_scorch"):
			debris_field.call(&"spawn_scorch", CORE_POSITION, 5.5)
	_shake_player(0.5)


func _hide_activation_wave() -> void:
	if _activation_wave != null and is_instance_valid(_activation_wave):
		_activation_wave.visible = false


func _shake_player(amount: float) -> void:
	var p: Node3D = _find_player()
	if p != null and p.has_method(&"add_camera_shake_trauma"):
		p.call(&"add_camera_shake_trauma", clampf(amount, 0.0, 1.0))


## Core telegraph halo + core-bay rim light pulse (cheap per-frame material/light
## updates). Heats from cyan to red with core damage and flashes on every hit.
func _process(delta: float) -> void:
	_fx_time += delta
	_update_alert(delta)
	_update_torch(delta)
	_update_hud_quiet()
	if director != null and (director.player == null or not is_instance_valid(director.player)):
		director.attach_player(_find_player())
	# Exponential decays/lerps keep every telegraph transition smooth (no pops).
	_core_hit_pulse *= exp(-delta * 4.2)
	if _core_hit_pulse < 0.002:
		_core_hit_pulse = 0.0
	if _core_halo == null or _core_halo_mat == null or not is_instance_valid(_core_halo):
		return
	var ratio_target: float = 0.0
	if core != null and is_instance_valid(core) and core.has_method(&"get_damage_ratio"):
		ratio_target = clampf(float(core.call(&"get_damage_ratio")), 0.0, 1.0)
	_halo_ratio = lerpf(_halo_ratio, ratio_target, 1.0 - exp(-delta * 5.5))
	var col_target := Color(0.1, 0.75, 1.0)
	if _halo_ratio <= 0.5:
		col_target = col_target.lerp(Color(1.0, 0.6, 0.14), _halo_ratio * 2.0)
	else:
		col_target = Color(1.0, 0.6, 0.14).lerp(Color(1.0, 0.16, 0.08), (_halo_ratio - 0.5) * 2.0)
	var pulse_speed: float = 2.0 + _halo_ratio * 5.5
	var energy_target: float = 1.0 + 0.45 * sin(_fx_time * pulse_speed)
	if core_was_activated:
		col_target = Color(1.0, 0.3, 0.14)
		pulse_speed = 5.0
		energy_target = 1.1 + 0.5 * sin(_fx_time * pulse_speed) + _core_hit_pulse * 2.2
	else:
		energy_target += _halo_ratio * 2.2 + _core_hit_pulse * 2.8
	_halo_color = _halo_color.lerp(col_target, 1.0 - exp(-delta * 7.0))
	_halo_energy = lerpf(_halo_energy, energy_target, 1.0 - exp(-delta * 12.0))
	_core_halo_mat.emission = _halo_color
	_core_halo_mat.albedo_color = _halo_color.darkened(0.6)
	# Nothing glows through a true blackout.
	var live: float = 1.0
	if core_was_activated:
		if _intro != null and is_instance_valid(_intro):
			live = 1.0 - _intro.dark
		if boss != null and is_instance_valid(boss) and boss._dread != null:
			live *= 1.0 - boss._dread.dark
		if _end != null and _end.active:
			live *= 1.0 - _end.dark
	else:
		live = 1.0 - _scares.dark
	_core_halo_mat.emission_energy_multiplier = maxf(_halo_energy, 0.15) * lerpf(0.04, 1.0, live)
	if _core_beam_mat != null:
		var beam_target: float = 0.0
		if core != null and is_instance_valid(core):
			if core_was_activated:
				# Faint red backlight behind the risen boss, flaring on death/impacts.
				beam_target = _core_hit_pulse * 1.1 * (0.0 if boss != null and boss.state >= 2 else 1.0)
			else:
				beam_target = 0.2 + _halo_ratio * 0.62 + _core_hit_pulse * 0.7
		beam_target *= 0.9 + 0.1 * sin(_fx_time * (2.2 + _halo_ratio * 4.2))
		_beam_intensity = lerpf(_beam_intensity, beam_target, 1.0 - exp(-delta * 9.0))
		_core_beam_mat.set_shader_parameter(&"color", _halo_color.lerp(Color(0.78, 0.93, 1.0), 0.16))
		_core_beam_mat.set_shader_parameter(&"intensity", _beam_intensity * live)
	if _core_rim_light != null and is_instance_valid(_core_rim_light):
		_core_rim_light.light_color = _halo_color.lerp(Color(0.55, 0.8, 1.0), 0.22)
		_core_rim_light.light_energy = 6.5 + _halo_ratio * 1.6 + _core_hit_pulse * 2.6 + 0.4 * sin(_fx_time * pulse_speed)
		_core_rim_light.light_energy *= live


## Sinks the 12 pylons (and their top ring) into the floor with a small
## staggered wave, retracts the ceiling conduits, and disables pylon
## collisions immediately so the giant robot can walk straight out.
func _retract_core_pillars() -> void:
	if pillars_retracting:
		return
	pillars_retracting = true
	var longest_time: float = 0.0
	var sink_depth: float = 17.8
	var sink_duration: float = 1.2
	for i in _pylons.size():
		var pylon: Node3D = _pylons[i]
		_disable_collision_recursive(pylon)
		# Small stagger around the ring keeps the motion readable and smooth.
		var delay: float = minf(float(i) * 0.045, 0.5)
		var tween := create_tween()
		tween.tween_interval(delay)
		tween.tween_property(pylon, ^"position:y", -sink_depth, sink_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_callback(_finish_retracted_node.bind(pylon))
		longest_time = maxf(longest_time, delay + sink_duration)
	if _pylon_top_ring != null:
		var ring_node: Node3D = _pylon_top_ring
		var ring_tween := create_tween()
		ring_tween.tween_interval(0.1)
		ring_tween.tween_property(ring_node, ^"position:y", -sink_depth - 1.5, sink_duration + 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		ring_tween.tween_callback(_finish_retracted_node.bind(ring_node))
		longest_time = maxf(longest_time, 0.1 + sink_duration + 0.15)
	for conduit in _pylon_conduits:
		var c: Node3D = conduit
		var top_y: float = c.position.y
		var c_tween := create_tween()
		c_tween.tween_property(c, ^"position:y", top_y + 9.4, 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		c_tween.tween_callback(_finish_retracted_node.bind(c))
	var done_tween := create_tween()
	done_tween.tween_interval(longest_time + 0.08)
	done_tween.tween_callback(_on_pillars_retracted)


func _finish_retracted_node(node: Node3D) -> void:
	if is_instance_valid(node):
		node.visible = false


func _on_pillars_retracted() -> void:
	pillars_retracted = true


func _find_player() -> Node3D:
	return _find_player_recursive(get_tree().root)


func _find_player_recursive(node: Node) -> Node3D:
	if node is Player:
		return node
	for child in node.get_children():
		var found: Node3D = _find_player_recursive(child)
		if found != null:
			return found
	return null
