extends Node3D
## Metropolitan downtown arena — "Rogue DC" sector.
##
## Built and owned by level/level.gd (as child "CityWorld", parked hidden and
## unbuilt while the player is in the datacenter / original station). Once the
## player jumps into the orb portal in the legacy world, level.gd calls
## `activate(player)`: the city is built lazily, the daytime environment is
## exposed via `get_environment()`, the SAME player is teleported to the city
## spawn and an optional street encounter (`res://city/city_encounter.gd`) is
## attached dynamically.
##
## CONTRACT (combat agent):
##   get_player() -> Node3D                       local player (same Player node)
##   get_arena_center() -> Vector3                world-space arena centre (y = ground)
##   get_arena_radius() -> float                  horizontal radius covering the playable block
##   get_ground_y() -> float                      ground plane height (world-space y)
##   get_datacenter_center() -> Vector3           world-space AABB centre of the rogue DC body
##   get_datacenter_size() -> Vector3             full extents (x, y, z) of that body
##   get_boss_spawn_transform() -> Transform3D    south plaza point, +Z facing the player spawn
##   get_agent_spawn_transforms() -> Array[Transform3D]  4 distinct guard posts around the DC (facing +Z / player side)
##   get_city_spawn_transform() -> Transform3D    player arrival point, +Z facing the data center (-Z world)
##   (Facing convention throughout: a node's local +Z points where it looks — the same
##    convention as the player camera rig and encounter._xf_facing().)
##   notify_squad_defeated() -> void              records the mop-up hook
##   is_in_city_world() -> bool                   true once the city is active/entered
##
## Extra helpers: get_datacenter_ground_center(), get_buildings(), get_humans(),
## get_encounter(), has_encounter(), is_encounter_started(),
## is_squad_defeated(), get_sun(), get_environment(), teleport_player(p).
##
## Coordinates: everything is authored in city-local metres with the world at
## CITY_ORIGIN = (2400, 0, 0) — far from the datacenter/legacy sector (x 0).
##   +X = east, -Z = north (data center), +Z = south (player arrival / checkpoint).
## Playable quarantined block: x in [-42, 42], z in [-34, 42], ground y = 0.
## Rogue data center: x in [-11, 11], z in [-20, -4], y in [0, 9.5] (+ rooftop vault).
## Destructible towers occupy the corners / flanks; backdrop skyline sits at
## |x| > 70 or |z| > 70 (non-destructible, no colliders).

signal go_down() ## the way under the street has been taken

const CityAir = preload("res://city/city_air.gd")
const Visuals = preload("res://city/city_visuals.gd")
const Real = preload("res://city/city_real.gd")
const ViewQuality = preload("res://effects_shared/view_quality.gd")
const Details = preload("res://city/city_details.gd")
const Ahead = preload("res://city/city_ahead.gd")
const BuildingScript = preload("res://city/city_building.gd")
const HumanScript = preload("res://city/city_human.gd")
const WayDown = preload("res://city/way_down.gd")
const SF = preload("res://city/sf.gd")
var _sf: SF

const ENCOUNTER_PATH: String = "res://city/swarm_encounter.gd"
## Delay between arrival (player lands, sees people + arena) and encounter start.
const ARRIVAL_DELAY: float = 3.4

const CITY_ORIGIN: Vector3 = Vector3(2400.0, 0.0, 0.0)
const GROUND_Y: float = 0.0
const ARENA_CENTER_LOCAL: Vector3 = Vector3(0.0, 0.0, 4.0)
const ARENA_RADIUS: float = 46.0
## Inner faces of the invisible boundary shell (flush with barriers / towers).
const BOUND_X: float = 42.0
const BOUND_S: float = 41.95
const BOUND_N: float = -34.0
const BOUND_HEIGHT: float = 14.0

const DC_CENTER_LOCAL: Vector3 = Vector3(0.0, 0.0, -12.0)
const DC_SIZE: Vector3 = Vector3(22.0, 9.5, 16.0)
const DC_VAULT_SIZE: Vector3 = Vector3(9.0, 7.0, 9.0)
const DC_VAULT_LOCAL: Vector3 = Vector3(0.0, 13.0, -12.5)
const SPAWN_LOCAL: Vector3 = Vector3(0.0, 0.12, 33.0)
const BOSS_SPAWN_LOCAL: Vector3 = Vector3(0.0, 0.0, 20.0)
const AGENT_SPAWNS_LOCAL: Array[Vector3] = [
	Vector3(-19.0, 0.0, -12.0),
	Vector3(19.0, 0.0, -12.0),
	Vector3(0.0, 0.0, -27.5),
	Vector3(0.0, 0.0, 0.0),
]
const HUMAN_COUNT: int = 18
## Late in the day: the sun is in the gap over the north-west corner, low, and in your eyes.
const SUN_AZIMUTH: float = 40.0 ## degrees west of north
const SUN_HIGH: float = 21.0
const CITY_RENDER_SCALE: float = 0.56

# --- Runtime state -----------------------------------------------------------
var air: CityAir ## what it sounds like out there
var _built: bool = false
var _active: bool = false
var _player_ref: Node3D = null
var _environment: Environment = null
var _sun: DirectionalLight3D = null
var _encounter: Node = null
var _encounter_started: bool = false
var _encounter_countdown: float = -1.0
var _squad_defeated: bool = false
var _humans: Array[Node3D] = []
var _buildings: Array[Node3D] = []
var _datacenter: Node3D = null
var _debris_root: Node3D = null
var _fx_root: Node3D = null
var _dc_beacon_light: OmniLight3D = null
var _dc_glow: StandardMaterial3D
var _dc_fill: OmniLight3D
var _mood: float = 0.0
var _dusk: float = 0.0 ## it goes down once, and does not come back up
var _sky_dusk: float = 0.0
var _anim_t: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _box_cache: Dictionary = {}
var _mesh_cache: Dictionary = {}


var _ahead: Ahead

func _enter_tree() -> void:
	# Always anchored at the far-away city origin, even before activation.
	position = CITY_ORIGIN


func _ready() -> void:
	position = CITY_ORIGIN
	if not _active:
		visible = false
		set_process(false)


# ===========================================================================
# CONTRACT + PUBLIC API
# ===========================================================================

func build_if_needed() -> void:
	if not _built:
		_build()


## Builds (first call), shows the city, teleports `player` to the city spawn
## and hooks the encounter. Idempotent for world building.
func activate(player: Node3D = null) -> void:
	position = CITY_ORIGIN
	build_if_needed()
	_active = true
	visible = true
	set_process(true)
	if player != null and is_instance_valid(player):
		_player_ref = player
		teleport_player(player)
		# As far as the bridges.
		(player.get(&"player_input").get(&"camera_camera") as Camera3D).far = 1500.0
	elif _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_player()
	_apply_world_environment()
	ViewQuality.begin(get_window(), CITY_RENDER_SCALE, self)
	_start_ambience()
	_setup_encounter(player if (player != null and is_instance_valid(player)) else get_player())
	_encounter_countdown = ARRIVAL_DELAY
	_anim_t = 0.0


## An ordinary afternoon, for as long as it lasts.
func first_look(player: Node3D, arrival: Script) -> void:
	var a: Node3D = arrival.new()
	add_child(a)
	_encounter_countdown = 99.0
	_talk = Talk.new()
	add_child(_talk)
	a.connect(&"ended", func() -> void:
		# And one more, on the way past.
		_talk.call(&"cut_to", [&"street_cook1", &"street_cook2", &"street_cook3"])
		_encounter_countdown = 1.6 + _secs(&"street_cook1") + _secs(&"street_cook2") + _secs(&"street_cook3")
		get_tree().create_timer(2.0).timeout.connect(a.queue_free))
	var her := Vector3(DATE.x - 0.42, 1.53, DATE.y)
	var him := Vector3(DATE.x + 0.42, 1.60, DATE.y)
	a.call(&"play", player, [
		# The two bridges, and the street between them.
		[Vector3(-14.0, 52.0, 30.0), Vector3(-78.0, 60.0, -66.0), 46.0, 3.2, Vector3(-11.0, 52.0, 31.0), Vector3(-72.0, 59.0, -66.0), 0.0],
		[Vector3(8.0, 52.0, 34.0), Vector3(84.0, 60.0, -56.0), 46.0, 3.2, Vector3(5.0, 51.0, 36.0), Vector3(79.0, 58.0, -56.0), 0.0],
		[Vector3(-6.0, 34.0, 62.0), Vector3(4.0, 22.0, -30.0), 52.0, 4.2, Vector3(-3.0, 17.0, 55.0), Vector3(2.0, 5.0, 0.0), 0.0],
		[Vector3(DATE.x + 0.5, 1.55, DATE.y + 3.6), Vector3(DATE.x, 1.40, DATE.y), 34.0, 0.4 + _secs(&"street_date1"), Vector3(DATE.x + 0.85, 1.58, DATE.y + 1.75), her - Vector3(-0.15, 0.03, 0), 0.0,
			func() -> void: _talk.call(&"say", [&"street_date1", &"street_date2", &"street_date3"], 0.2)],
		[her + Vector3(-0.55, 0.12, 0.75), him, 30.0, 0.35 + _secs(&"street_date2"), her + Vector3(-0.42, 0.12, 0.70), him, 0.0],
		[him + Vector3(0.50, 0.06, 0.80), her, 28.0, 1.1 + _secs(&"street_date3"), him + Vector3(0.34, 0.04, 0.70), her, 0.0]],
		Vector3(0.0, 4.0, 0.0), "THE CITY", "MAY 2028.   A TUESDAY", 0.0)


const Talk = preload("res://audio/talk.gd")
const DATE := Vector2(-5.0, 25.0) ## where two of them are talking about Dave
var _talk: Node
var _heard: StringName = &""
var _groups: Array = []


func _secs(line: StringName) -> float:
	return (load("res://audio/voice/%s.wav" % line) as AudioStream).get_length()


## Whoever's line it is has the floor, and the others look at them.
func _overhear() -> void:
	var now: StringName = _talk.get(&"current")
	if now == _heard:
		return
	_heard = now
	for g: Array in [[&"street_date", 0, [1, 0, 1]], [&"street_cook", 1, [0, 1, 0]]]:
		if String(now).begins_with(g[0]):
			var them: Array = _groups[g[1]]
			for h: Variant in them:
				if is_instance_valid(h):
					h.set(&"mates", [])
			HumanScript.say_to(them, g[2][int(String(now).right(1)) - 1])


## Swaps the parent Level's WorldEnvironment to the daytime city Environment
## (sky + ambient + fog). Safe no-op when used standalone without a parent
## WorldEnvironment; get_environment() is still available to callers.
func _apply_world_environment() -> void:
	if _environment == null:
		return
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var we: Variant = parent_node.get(&"world_environment")
	if we is WorldEnvironment and is_instance_valid(we):
		(we as WorldEnvironment).environment = _environment
		_environment.sdfgi_enabled = false


func is_active() -> bool:
	return _active


func is_in_city_world() -> bool:
	return _active


func get_player() -> Node3D:
	if _player_ref != null and is_instance_valid(_player_ref) and _player_ref.is_inside_tree():
		return _player_ref
	if is_inside_tree():
		var grouped: Node = get_tree().get_first_node_in_group(&"local_player")
		if grouped is Node3D and is_instance_valid(grouped):
			_player_ref = grouped as Node3D
			return _player_ref
		var parent_node: Node = get_parent()
		if parent_node != null and parent_node.has_method(&"_get_local_player"):
			var found: Variant = parent_node.call(&"_get_local_player")
			if found is Node3D and is_instance_valid(found):
				_player_ref = found as Node3D
				return _player_ref
	return null


## Moves the existing Player node to the city spawn, resets motion and points
## the fall-respawn tracker at the new sector.
func teleport_player(player: Node3D) -> void:
	if player == null or not is_instance_valid(player):
		return
	var spawn_xf: Transform3D = get_city_spawn_transform()
	player.global_transform = spawn_xf
	if player.has_method(&"set_respawn_position"):
		player.call(&"set_respawn_position", spawn_xf.origin)
	elif player.get(&"initial_position") != null:
		player.set(&"initial_position", spawn_xf.origin)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	var knock: Variant = player.get(&"_knockback_velocity")
	if knock is Vector3:
		player.set(&"_knockback_velocity", Vector3.ZERO)
	player.set(&"motion", Vector2.ZERO)
	if player.has_method(&"reset_physics_interpolation"):
		player.call(&"reset_physics_interpolation")
	# Reset the orbit-camera's local yaw so the arrival view looks along the
	# spawn's +Z (north, straight at the plaza / data center) even if the player
	# was looking sideways when they jumped into the orb.
	var cam_base: Node = player.get_node_or_null(^"CameraBase")
	if cam_base is Node3D:
		(cam_base as Node3D).rotation.y = 0.0
	if player.has_method(&"add_camera_shake_trauma"):
		player.call(&"add_camera_shake_trauma", 0.22)


func get_environment() -> Environment:
	return _environment


func get_sun() -> DirectionalLight3D:
	return _sun


func get_arena_center() -> Vector3:
	return CITY_ORIGIN + ARENA_CENTER_LOCAL


func get_arena_radius() -> float:
	return ARENA_RADIUS


func get_ground_y() -> float:
	return GROUND_Y


func get_datacenter_center() -> Vector3:
	return CITY_ORIGIN + DC_CENTER_LOCAL + Vector3(0.0, DC_SIZE.y * 0.5, 0.0)


func get_datacenter_size() -> Vector3:
	return DC_SIZE


## Ground-level point at the middle of the data center footprint.
func get_datacenter_ground_center() -> Vector3:
	return CITY_ORIGIN + DC_CENTER_LOCAL


func get_datacenter() -> Node3D:
	return _datacenter


## Player arrival: local +Z faces north (-Z world) straight toward the plaza,
## boss spawn and the rogue data center. Camera rigs look along +Z, so the
## player lands already looking at the arena.
func get_city_spawn_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), CITY_ORIGIN + SPAWN_LOCAL)


## Boss arrival on the south plaza: local +Z faces world +Z (south), toward the
## player spawn at (2400, 33).
func get_boss_spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, CITY_ORIGIN + BOSS_SPAWN_LOCAL)


## Four guard posts around the data center; local +Z faces south / the player side.
func get_agent_spawn_transforms() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for pt in AGENT_SPAWNS_LOCAL:
		out.append(Transform3D(Basis.IDENTITY, CITY_ORIGIN + pt))
	return out


## 0 = an ordinary day. 1 = the grid is theirs: the sun has gone down on it, and what is
## left is blue, so that whatever is red is them. Never so dark that the street is lost.
func set_mood(k: float) -> void:
	if _environment == null:
		return
	# Dim and smoky needs half the shadow passes.
	var dim: bool = k > 0.3
	if dim != (_sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS):
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if dim else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun.directional_shadow_split_1 = 0.22 if dim else 0.06
		_sun.directional_shadow_max_distance = 90.0 if dim else 150.0
	_mood = k
	_dusk = maxf(_dusk, lerpf(EVENING, 1.0, k))
	var night: float = _dusk
	# Every change to the sky is a new radiance map: a few of them, not one a frame.
	if absf(night - _sky_dusk) > 0.06 or (night != _sky_dusk and (night >= 1.0 or night <= 0.0)):
		_sky_dusk = night
		(_environment.sky.sky_material as ShaderMaterial).set_shader_parameter(&"dusk", night)
	if air != null:
		air.storm = k
	_environment.ssao_enabled = dim
	_environment.background_energy_multiplier = lerpf(1.0, 0.82, night)
	_environment.ambient_light_energy = lerpf(2.4, 4.2 if ViewQuality.high else 5.1, night)
	if _probe != null:
		_probe.intensity = lerpf(1.1, 0.22, night) # it remembers the sky as it was
	_environment.ambient_light_sky_contribution = lerpf(0.62, 0.30, night)
	_environment.ambient_light_color = Color(0.62, 0.64, 0.74).lerp(Color(0.36, 0.47, 0.68), night)
	_environment.fog_light_color = HAZE.lerp(Color(0.155, 0.215, 0.34), night)
	_environment.fog_light_energy = lerpf(0.75, 0.60 if ViewQuality.high else 1.0, k)
	_environment.fog_density = lerpf(0.0017, 0.0032 if ViewQuality.high else 0.0052, k) # where there is no volume to it, more of the flat kind
	if ViewQuality.high:
		_environment.volumetric_fog_density = lerpf(0.0035, 0.007, k)
		_environment.volumetric_fog_albedo = Color(0.95, 0.93, 0.90).lerp(Color(0.58, 0.66, 0.82), night)
	_environment.fog_sky_affect = 0.22 * night
	_environment.fog_sun_scatter = lerpf(0.20, 0.08, k)
	if _sf != null:
		_sf.dusk(night)
	_environment.glow_intensity = lerpf(0.18, 0.42, k)
	_environment.glow_hdr_threshold = lerpf(1.3, 1.0, k)
	_sun.light_energy = lerpf(4.4, 0.55, night)
	_sun.light_specular = lerpf(1.0, 0.25, night)
	_sun.light_color = Color(1.0, 0.83, 0.64).lerp(Color(0.64, 0.76, 1.0), night)
	_dc_glow.emission = Color(0.55, 0.80, 1.0).lerp(Color(1.0, 0.045, 0.025), k)
	_dc_glow.emission_energy_multiplier = lerpf(1.1, 2.6, k)
	_dc_glow.albedo_color = Color(0.5, 0.6, 0.7).lerp(Color(0.9, 0.1, 0.1), k)
	_dc_fill.light_color = Color(0.75, 0.88, 1.0).lerp(Color(1.0, 0.16, 0.10), k)
	_dc_fill.light_energy = lerpf(0.8, 5.0, k)
	_dc_fill.omni_range = lerpf(13.0, 26.0, k)


## Where the day has got to when he walks in: the lights are on, and there is a little of the sun left.
const EVENING: float = 0.62
const HAZE := Color(0.80, 0.70, 0.64)
var _probe: ReflectionProbe


## Every window in the block, out or on.
func set_power(on: bool) -> void:
	_sf.set_power(on)
	_ahead.set_power(on)
	for m: ShaderMaterial in _wet:
		m.set_shader_parameter(&"power", 1.0 if on else 0.0)
	for v in 5:
		var m: ShaderMaterial = Visuals.facade(v)
		if not m.has_meta(&"lit"):
			m.set_meta(&"lit", m.get_shader_parameter(&"lit_amount"))
		m.set_shader_parameter(&"lit_amount", m.get_meta(&"lit") if on else 0.0)
		m.set_shader_parameter(&"power", 1.0 if on else 0.0)
	# The signs over the doors and the lamps are on the same grid.
	for n: String in ["EntranceSign", "EntranceDoor", "LampLens", "KioskRoofTrim", "BoothRoofLip"]:
		for mi: MeshInstance3D in find_children(n, "MeshInstance3D", true, false):
			var m := (mi.mesh as BoxMesh).material as StandardMaterial3D
			if not m.has_meta(&"e"):
				m.set_meta(&"e", m.emission_energy_multiplier)
			m.emission_energy_multiplier = float(m.get_meta(&"e")) if on else 0.0
	var amb := get_node_or_null(^"Ambience") as AudioStreamPlayer
	if amb != null:
		create_tween().tween_property(amb, ^"volume_db", -15.0 if on else -50.0, 0.25)


## The windows, the way people light them. 1 is all of it.
## Nobody waits for a barrier to go up.
func open_gate() -> void:
	for n in find_children("BoomArm*", "", true, false) + find_children("PoliceTapeGate*", "", true, false):
		if n is Node3D:
			(n as Node3D).visible = false
	# And a way through to the stairs.
	var wall := find_child("BoundarySouth", true, false) as Node3D
	if wall == null:
		return
	var h: float = wall.position.y
	wall.position.y = -200.0
	for x: float in [-1.0, 1.0]:
		_static_box_body(self, "GateSide", Vector3(40.0, BOUND_HEIGHT, 1.2), Vector3(x * 23.4, h, BOUND_S + 0.6))
		_static_box_body(self, "GateLane", Vector3(0.6, BOUND_HEIGHT, 14.0), Vector3(x * 2.95, h, BOUND_S + 7.6))
	_static_box_body(self, "GateFloor", Vector3(8.0, 1.0, WayDown.STAIRS_Z - BOUND_S + 1.0), Vector3(0, -0.45, (WayDown.STAIRS_Z + BOUND_S - 1.0) * 0.5))
	# One slope under the steps, along their edges.
	var long: float = float(WayDown.STEPS) * WayDown.RUN
	var deep: float = float(WayDown.STEPS) * WayDown.RISE
	var slope := _static_box_body(self, "GateStairs", Vector3(8.0, 0.4, Vector2(long, deep).length()), Vector3.ZERO)
	slope.rotation.x = atan2(deep, long)
	slope.position = Vector3(0, 0.05 - deep * 0.5, WayDown.STAIRS_Z + long * 0.5) - slope.basis.y * 0.2
	_static_box_body(self, "GateBack", Vector3(8.0, BOUND_HEIGHT, 0.6), Vector3(0, h, 55.2))


var subway_light: OmniLight3D

## Outside the gate: the way down that is made for people.
func _build_subway() -> void:
	var root := Node3D.new()
	root.name = "Subway"
	add_child(root)
	root.position = Vector3(0, 0, 49.0)
	var wall: Material = Real.solid("concrete_wall_008", Color(0.62, 0.64, 0.68), 2.0)
	var steel: Material = Visuals.col(Color(0.10, 0.11, 0.13), 0.6, 0.4)
	var dark: Material = Visuals.col(Color(0.012, 0.012, 0.015), 0.0, 1.0)
	var tube: Material = Visuals.col(Color(0.9, 0.92, 1.0), 0.0, 0.5, Color(0.95, 0.93, 0.85), 1.6)
	for x: float in [-2.75, 2.75]:
		_box(root, "Side", Vector3(0.35, 3.3, 6.0), Vector3(x, 1.65, 3.0), wall)
		_box(root, "Post", Vector3(0.28, 3.5, 0.28), Vector3(x, 1.75, -0.05), steel)
	_box(root, "Roof", Vector3(6.4, 0.28, 6.8), Vector3(0, 3.42, 2.8), steel)
	_box(root, "Back", Vector3(5.2, 3.3, 0.2), Vector3(0, 1.65, 5.9), dark)
	# Real ones, going down through a real hole in the street.
	var step: Material = Real.solid("concrete_wall_008", Color(0.44, 0.43, 0.41), 1.4)
	var edge: Material = Visuals.col(Color(0.62, 0.43, 0.06), 0.0, 0.8)
	var z0: float = WayDown.STAIRS_Z - 49.0
	var under: float = float(WayDown.STEPS) * WayDown.RISE
	_box(root, "Landing", Vector3(5.2, 0.12, z0 + 0.1), Vector3(0, 0.0, z0 * 0.5 - 0.05), step)
	for k in WayDown.STEPS:
		var y: float = 0.05 - float(k + 1) * WayDown.RISE
		_box(root, "Step", Vector3(5.2, 0.30, WayDown.RUN + 0.02), Vector3(0, y - 0.15, z0 + (float(k) + 0.5) * WayDown.RUN), step)
		_box(root, "Lip", Vector3(5.2, 0.012, 0.05), Vector3(0, y + 0.004, z0 + (float(k) + 1.0) * WayDown.RUN - 0.03), edge, Vector3.ZERO, false)
	_box(root, "FirstLip", Vector3(5.2, 0.012, 0.07), Vector3(0, 0.064, z0 - 0.04), edge, Vector3.ZERO, false)
	for x: float in [-2.64, 2.64]:
		_box(root, "Under", Vector3(0.2, under + 0.6, 6.0), Vector3(x, -0.5 * (under + 0.6) + 0.02, 3.2), wall)
	_box(root, "UnderBack", Vector3(5.4, under + 0.6, 0.2), Vector3(0, -0.5 * (under + 0.6) + 0.02, 5.9), dark)
	# Handrails and lamps, going down and away.
	for x: float in [-2.45, 2.45]:
		_box(root, "Rail", Vector3(0.05, 0.05, 6.4), Vector3(x, 0.95 - 0.5 * under, 0.3 + 2.85), steel, Vector3(atan2(WayDown.RISE, WayDown.RUN), 0, 0), false)
	_box(root, "Tube", Vector3(0.10, 0.05, 1.5), Vector3(-1.3, 3.22, 1.4), tube, Vector3.ZERO, false)
	_box(root, "Tube", Vector3(0.10, 0.05, 1.5), Vector3(1.3, 3.22, 1.4), tube, Vector3.ZERO, false)
	_box(root, "SignBoard", Vector3(5.8, 0.72, 0.14), Vector3(0, 3.95, -0.35), Visuals.col(Color(0.03, 0.06, 0.14), 0.2, 0.4))
	_box(root, "SignLine", Vector3(5.8, 0.05, 0.16), Vector3(0, 3.62, -0.35), Visuals.col(Color(1, 1, 1), 0.0, 0.5, Color(0.9, 0.95, 1.0), 0.8), Vector3.ZERO, false)
	_label(root, "SignText", "POWELL ST STATION", Vector3(0, 3.97, -0.43), PI, 0.0068, Color(0.95, 0.97, 1.0), 64)
	subway_light = OmniLight3D.new()
	subway_light.light_color = Color(1.0, 0.92, 0.78)
	subway_light.light_energy = 1.2
	subway_light.omni_range = 7.0
	subway_light.position = Vector3(0, 2.4, 1.8)
	root.add_child(subway_light)
	# And one at the bottom, or he runs down into nothing.
	var low := OmniLight3D.new()
	low.light_color = Color(0.86, 0.95, 1.0)
	low.light_energy = 2.6
	low.omni_range = 6.5
	low.position = Vector3(0, 0.4 - under * 0.5, 4.6)
	root.add_child(low)


func set_sign(top: String, under: String) -> void:
	(_datacenter.find_child("RogueDCLabel", true, false) as Label3D).text = top
	(_datacenter.find_child("RogueDCSubLabel", true, false) as Label3D).text = under


## Rogue squad wiped out: remember the state for querying / future hooks.
func notify_squad_defeated() -> void:
	if _squad_defeated:
		return
	_squad_defeated = true


func is_squad_defeated() -> bool:
	return _squad_defeated


func get_buildings() -> Array[Node3D]:
	return _buildings.duplicate()


func get_humans() -> Array[Node3D]:
	return _humans.duplicate()


func get_human_count() -> int:
	var n: int = 0
	for h in _humans:
		if h != null and is_instance_valid(h):
			n += 1
	return n


func get_encounter() -> Node:
	return _encounter


func has_encounter() -> bool:
	return _encounter != null and is_instance_valid(_encounter)


func is_encounter_started() -> bool:
	return _encounter_started


func get_arrival_delay() -> float:
	return ARRIVAL_DELAY


func _process(delta: float) -> void:
	if not _active:
		return
	_anim_t += delta
	if _talk != null:
		_overhear()
	if _encounter_countdown > 0.0:
		_encounter_countdown -= delta
		if _encounter_countdown <= 0.0:
			_encounter_countdown = -1.0
			_start_encounter()
	if _dc_beacon_light != null and is_instance_valid(_dc_beacon_light):
		_dc_beacon_light.light_energy = 1.1 + 0.8 * (0.5 + 0.5 * sin(_anim_t * 3.2))


# ===========================================================================
# Encounter hookup (combat files are owned by the combat agent)
# ===========================================================================

func _setup_encounter(player: Node3D) -> void:
	_encounter = null
	_encounter_started = false
	_encounter_countdown = -1.0
	if not ResourceLoader.exists(ENCOUNTER_PATH):
		return
	var res: Resource = ResourceLoader.load(ENCOUNTER_PATH)
	if not (res is Script):
		push_warning("CityWorld: %s did not load as a Script; encounter skipped." % ENCOUNTER_PATH)
		return
	var scr := res as Script
	if not scr.can_instantiate():
		push_warning("CityWorld: %s cannot be instantiated; encounter skipped." % ENCOUNTER_PATH)
		return
	var inst: Variant = scr.new()
	if not (inst is Node):
		push_warning("CityWorld: %s did not create a Node; encounter skipped." % ENCOUNTER_PATH)
		return
	_encounter = inst as Node
	_encounter.name = "CityEncounter"
	add_child(_encounter)
	if _encounter.has_method(&"setup"):
		_encounter.call(&"setup", self, player)


func _start_encounter() -> void:
	if _encounter_started:
		return
	if _encounter == null or not is_instance_valid(_encounter) or not _encounter.is_inside_tree():
		return
	if not _encounter.has_method(&"start"):
		return
	_encounter_started = true
	_encounter.call(&"start")


# ===========================================================================
# Build entry
# ===========================================================================

func _build() -> void:
	if _built:
		return
	_built = true
	position = CITY_ORIGIN
	_rng.seed = 20261220
	_environment = _create_environment()
	_sun = _create_sun()
	_debris_root = Node3D.new()
	_debris_root.name = "CityDebris"
	add_child(_debris_root)
	_fx_root = Node3D.new()
	_fx_root.name = "CityCollapseFX"
	add_child(_fx_root)
	_build_ground_and_roads()
	_build_background_skyline()
	_sf = SF.new()
	add_child(_sf)
	_sf.build()
	_build_datacenter()
	_build_destructible_buildings()
	_build_plaza_props()
	Details.build_street(self, [Vector3(-18.6, 0, 27.4), Vector3(18.6, 0, 27.4), Vector3(-10.5, 0, 46.2), Vector3(34, 0, 46), Vector3(-34, 0, 46)])
	_build_quarantine_perimeter()
	_build_subway()
	_ahead = Ahead.new()
	add_child(_ahead)
	_ahead.build(self)
	for part: Node in [get_node(^"PlazaProps"), get_node(^"StreetLife"), _ahead]:
		_firm(part)
	_build_humans()
	set_mood(0.0)
	set_power(true) # the last time anybody was here it went out
	_add_reflections()


# ===========================================================================
# Daytime sky / sun / environment
# ===========================================================================

func _create_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Real.sky(_sun_way())
	# The sky drives ambient and reflections, and the sun in it is the one below.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 2.4
	env.ambient_light_sky_contribution = 0.62
	env.ambient_light_color = Color(0.62, 0.64, 0.74)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.5
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	env.ssao_enabled = false # only once the sun has gone: by day it is 2.5 ms of nothing
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.ssao_power = 1.4
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_light_color = HAZE
	env.fog_light_energy = 0.55
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.5
	env.fog_sun_scatter = 0.1
	(load("res://effects_shared/look.gd") as Script).call(&"dress", env, &"city")
	if ViewQuality.high:
		# Air you can see the light in.
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0035
		env.volumetric_fog_anisotropy = 0.45
		env.volumetric_fog_length = 130.0
		env.volumetric_fog_detail_spread = 1.6
		env.volumetric_fog_ambient_inject = 0.25
		env.volumetric_fog_sky_affect = 0.25
	return env


static func _sun_way() -> Vector3:
	var a: float = deg_to_rad(SUN_AZIMUTH)
	var h: float = deg_to_rad(SUN_HIGH)
	return Vector3(-sin(a) * cos(h), sin(h), -cos(a) * cos(h))


## One-shot reflection capture of the plaza so cars, glass and robots mirror the
## surrounding buildings instead of only sky.
func _add_reflections() -> void:
	var probe := ReflectionProbe.new()
	probe.name = "PlazaReflections"
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.size = Vector3(130.0, 60.0, 130.0)
	probe.position = Vector3(0.0, 28.0, 8.0)
	probe.origin_offset = Vector3(0.0, -24.0, 8.0)
	probe.max_distance = 400.0
	probe.blend_distance = 6.0
	probe.intensity = 1.1
	_probe = probe
	add_child(probe)


func _start_ambience() -> void:
	if air != null:
		return
	air = CityAir.new()
	air.name = "Air"
	add_child(air)


func _exit_tree() -> void:
	ViewQuality.end(get_window(), self)


func _create_sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "CitySun"
	# Low, from behind the data center on the left: long shadows down the plaza, an
	# edge of light on everybody, and the wet street on fire.
	sun.basis = Basis.looking_at(-_sun_way(), Vector3.UP)
	sun.light_color = Color(1.0, 0.83, 0.64)
	sun.light_energy = 4.4
	sun.light_specular = 1.0
	# A soft edge of fixed width: a sun with a size costs more and cuts teeth in
	# every shadow a roof throws down a wall.
	sun.light_angular_distance = 0.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = false # it reads the map twice for a seam nobody sees
	sun.directional_shadow_fade_start = 0.85
	sun.directional_shadow_max_distance = 150.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 2.2
	sun.shadow_blur = 1.5
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)
	return sun


# ===========================================================================
# Generic node helpers (shared/cached meshes + multimesh batching)
# ===========================================================================

func _box(parent: Node, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var key: String = "%0.3f_%0.3f_%0.3f_%d" % [size.x, size.y, size.z, mat.get_instance_id()]
	var mesh: BoxMesh = _box_cache.get(key) as BoxMesh
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		mesh.material = mat
		_box_cache[key] = mesh
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(parent: Node, node_name: String, r_top: float, r_bottom: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, segs: int = 12, shadow: bool = false) -> MeshInstance3D:
	var key: String = "cyl|%0.3f_%0.3f_%0.3f_%d_%d" % [r_top, r_bottom, height, segs, mat.get_instance_id()]
	var mesh: CylinderMesh = _box_cache.get(key) as CylinderMesh
	if mesh == null:
		mesh = CylinderMesh.new()
		mesh.top_radius = r_top
		mesh.bottom_radius = r_bottom
		mesh.height = height
		mesh.radial_segments = segs
		mesh.rings = 1
		mesh.material = mat
		_box_cache[key] = mesh
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _sphere(parent: Node, node_name: String, radius: float, pos: Vector3, mat: Material, scale: Vector3 = Vector3.ONE, shadow: bool = true) -> MeshInstance3D:
	var key: String = "sph|%0.3f_%d" % [radius, mat.get_instance_id()]
	var mesh: SphereMesh = _box_cache.get(key) as SphereMesh
	if mesh == null:
		mesh = SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 24
		mesh.rings = 12
		mesh.material = mat
		_box_cache[key] = mesh
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scale
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _beam_between(parent: Node, node_name: String, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.01:
		return null
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 1
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir / length)), (a + b) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## StaticBody3D on collision layer 1 (world solid for player + bullets).
## `shape_offset` lets the collider sit away from the node origin when visual
## children are authored in world-local coordinates (e.g. the data center).
## Whatever stands on the street and is big enough to walk into can be walked into:
## lamp posts, tables, boxes, charging posts. Not the litter, and nothing overhead.
func _firm(part: Node) -> void:
	for mi: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() and visible:
			continue
		var held: Node = mi
		while held != part and not (held is CollisionObject3D) and not String(held.name).begins_with("Driverless"):
			held = held.get_parent()
		if held != part:
			continue
		var here: Transform3D = global_transform.affine_inverse() * mi.global_transform
		var box: AABB = mi.mesh.get_aabb()
		var out: AABB = here * box
		var wide: float = maxf(out.size.x, out.size.z)
		if out.position.y > 0.6 or out.end.y < 0.55 or out.size.y < 0.3 or wide > 1.6 or wide < 0.12:
			continue
		var by: Vector3 = here.basis.get_scale()
		var size: Vector3 = box.size * by
		var body := _static_box_body(self, "Firm", size * Vector3(0.9, 1.0, 0.9), Vector3.ZERO)
		body.transform = Transform3D(here.basis.orthonormalized(), here * box.get_center())


func _static_box_body(parent: Node, node_name: String, size: Vector3, pos: Vector3, rot_y: float = 0.0, shape_offset: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = shape_offset
	body.add_child(cs)
	parent.add_child(body)
	return body


func _multimesh(parent: Node, node_name: String, mesh: Mesh, xforms: Array, cast_shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i] as Transform3D)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


func _label(parent: Node, node_name: String, text: String, pos: Vector3, rot_y: float, pixel: float, color: Color, font_size: int = 64) -> Label3D:
	var lbl := Label3D.new()
	lbl.name = node_name
	lbl.text = text
	lbl.font_size = font_size
	lbl.pixel_size = pixel
	lbl.modulate = color
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.03, 0.03, 0.04, 0.95)
	lbl.shaded = false
	lbl.double_sided = false
	lbl.position = pos
	lbl.rotation.y = rot_y
	lbl.no_depth_test = false
	parent.add_child(lbl)
	return lbl


## Flat visual slab on the ground: x0..x1, z0..z1, top surface at `top_y`.
func _slab(parent: Node, node_name: String, x0: float, x1: float, z0: float, z1: float, top_y: float, mat: Material, thickness: float = 0.06) -> MeshInstance3D:
	var size := Vector3(x1 - x0, thickness, z1 - z0)
	var pos := Vector3((x0 + x1) * 0.5, top_y - thickness * 0.5, (z0 + z1) * 0.5)
	return _box(parent, node_name, size, pos, mat, Vector3.ZERO, false)


func _flat(parent: Node, node_name: String, sx: float, sz: float, x: float, z: float, top_y: float, mat: Material, thickness: float = 0.024) -> MeshInstance3D:
	return _box(parent, node_name, Vector3(sx, thickness, sz), Vector3(x, top_y - thickness * 0.5, z), mat, Vector3.ZERO, false)


# ===========================================================================
# Ground, streets, markings, external sidewalks
# ===========================================================================

var _wet: Array[ShaderMaterial] = [] ## whatever the shops shine on

func _build_ground_and_roads() -> void:
	var root := Node3D.new()
	root.name = "Ground"
	add_child(root)
	var asphalt: Material = Real.ground("asphalt_02", 4.0, Color.WHITE, 1.0, 0.8)
	var asphalt_lane: Material = Real.ground("asphalt_02", 4.0, Color.WHITE, 1.15, 0.6)
	var sidewalk: Material = Real.ground("concrete_pavement_02", 3.0, Color(0.86, 0.92, 1.0), 1.0, 0.3)
	var plaza: Material = Real.ground("concrete_pavement_02", 3.0, Color(0.86, 0.92, 1.0), 1.12, 0.4)
	var slate: Material = Real.ground("granite_tile_03", 2.4, Color(0.8, 0.85, 0.95), 0.75, 0.4)
	var plaza_dark: Material = Real.ground("granite_tile_03", 1.6, Color(0.7, 0.75, 0.85), 0.55, 0.3)
	var plaza_disc: Material = Real.ground("granite_tile_03", 2.4, Color(0.85, 0.9, 1.0), 0.95, 0.4)
	var curb: Material = Real.ground("concrete_wall_008", 2.0, Color(0.95, 0.96, 1.0), 1.1)
	var white: Material = Real.ground("asphalt_02", 4.0, Color.WHITE, 1.0, 0.0, Color(0.72, 0.72, 0.69, 1.0))
	var yellow: Material = Real.ground("asphalt_02", 4.0, Color.WHITE, 1.0, 0.0, Color(0.78, 0.52, 0.10, 1.0))
	var hazard_y: Material = Real.ground("asphalt_02", 4.0, Color.WHITE, 1.0, 0.0, Color(0.80, 0.55, 0.08, 1.0))
	var seam: Material = Visuals.col(Color(0.2, 0.19, 0.18), 0.0, 0.95)
	for m: ShaderMaterial in [asphalt, asphalt_lane, sidewalk, plaza, slate, plaza_disc, white, yellow]:
		m.set_shader_parameter(&"power", 1.0)
		_wet.append(m)

	# Base asphalt plate (visual top at y = 0, collider below).
	# In four pieces, round the way down to the subway.
	var hz: float = WayDown.STAIRS_Z + float(WayDown.STEPS) * WayDown.RUN
	for g: Array in [[420.0, 1.0, asphalt], [320.0, 2.0, null]]:
		var half: float = float(g[0]) * 0.5
		var wide: float = half - WayDown.STAIRS_X
		for r: Array in [[Vector2(-half, half), Vector2(-half, WayDown.STAIRS_Z)], [Vector2(-half, half), Vector2(hz, half)], [Vector2(-half, -half + wide), Vector2(WayDown.STAIRS_Z, hz)], [Vector2(half - wide, half), Vector2(WayDown.STAIRS_Z, hz)]]:
			var size := Vector3(r[0].y - r[0].x, g[1], r[1].y - r[1].x)
			var mid := Vector3((r[0].x + r[0].y) * 0.5, -0.5 * float(g[1]), (r[1].x + r[1].y) * 0.5)
			if g[2] != null:
				_box(root, "BaseAsphalt", size, mid, asphalt, Vector3.ZERO, false)
			else:
				_static_box_body(root, "CityGroundCollider", size, mid).set_meta(&"kind", &"city_ground")

	# --- Inside the quarantined block -------------------------------------
	var inner := Node3D.new()
	inner.name = "BlockSurfaces"
	root.add_child(inner)
	# South pedestrian plaza (player lands here, facing north).
	_slab(inner, "SouthPlaza", -23.0, 23.0, 14.0, 42.0, 0.04, plaza)
	_box(inner, "CurbPlazaW", Vector3(0.36, 0.1, 28.2), Vector3(-22.84, 0.03, 28.0), curb, Vector3.ZERO, false)
	_box(inner, "CurbPlazaE", Vector3(0.36, 0.1, 28.2), Vector3(22.84, 0.03, 28.0), curb, Vector3.ZERO, false)
	_box(inner, "CurbPlazaN", Vector3(46.0, 0.1, 0.36), Vector3(0.0, 0.03, 14.14), curb, Vector3.ZERO, false)
	# Plaza tile seams (thin darker grooves) + circular arrival inlay.
	for i in 5:
		var sx: float = -18.4 + float(i) * 9.2
		_box(inner, "PlazaSeamX%d" % i, Vector3(0.08, 0.02, 27.6), Vector3(sx, 0.035, 28.0), seam, Vector3.ZERO, false)
	for j in 4:
		var sz: float = 17.5 + float(j) * 6.9
		_box(inner, "PlazaSeamZ%d" % j, Vector3(45.6, 0.02, 0.08), Vector3(0.0, 0.035, sz), seam, Vector3.ZERO, false)
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 6.6
	disc_mesh.bottom_radius = 6.6
	disc_mesh.height = 0.03
	disc_mesh.radial_segments = 48
	disc_mesh.rings = 1
	disc_mesh.material = plaza_disc
	var disc := MeshInstance3D.new()
	disc.name = "PlazaArrivalDisc"
	disc.mesh = disc_mesh
	disc.position = Vector3(0.0, 0.045, 31.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner.add_child(disc)
	# Concentric inlay rings built from thin flat boxes around the disc.
	for k in 20:
		var ang: float = float(k) * TAU / 20.0
		var seg := MeshInstance3D.new()
		seg.name = "PlazaRingSeg%d" % k
		var bm := BoxMesh.new()
		bm.size = Vector3(2.05, 0.02, 0.14)
		bm.material = yellow if (k % 2 == 0) else curb
		seg.mesh = bm
		seg.position = Vector3(cos(ang) * 6.9, 0.05, 31.0 + sin(ang) * 6.9)
		seg.rotation.y = -ang - PI * 0.5
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inner.add_child(seg)

	# Rogue data-center forecourt (dark tech concrete + hazard frame + conduits).
	_slab(inner, "Forecourt", -14.8, 14.8, -4.4, 2.4, 0.045, slate)
	_flat(inner, "ForecourtHazardFront", 29.6, 0.24, 0.0, 2.32, 0.06, hazard_y, 0.02)
	_flat(inner, "ForecourtHazardBackW", 14.5, 0.22, -7.55, -4.34, 0.06, hazard_y, 0.02)
	_flat(inner, "ForecourtHazardBackE", 14.5, 0.22, 7.55, -4.34, 0.06, hazard_y, 0.02)
	_box(inner, "ForecourtHazardSideW", Vector3(0.24, 0.02, 6.86), Vector3(-14.72, 0.05, -1.0), hazard_y, Vector3.ZERO, false)
	_box(inner, "ForecourtHazardSideE", Vector3(0.24, 0.02, 6.86), Vector3(14.72, 0.05, -1.0), hazard_y, Vector3.ZERO, false)
	var conduit_red: Material = Visuals.col(Color(0.95, 0.2, 0.26), 0.2, 0.4, Color(1.0, 0.2, 0.28), 2.2)
	var conduit_amber: Material = Visuals.col(Color(0.95, 0.56, 0.14), 0.2, 0.4, Color(1.0, 0.55, 0.14), 2.0)
	_flat(inner, "ForecourtConduitW", 0.14, 1.95, -8.0, -3.15, 0.068, conduit_red, 0.018)
	_flat(inner, "ForecourtConduitE", 0.14, 1.95, 8.0, -3.15, 0.068, conduit_red, 0.018)
	_flat(inner, "ForecourtConduitC1", 0.12, 5.8, -0.36, -1.25, 0.068, conduit_amber, 0.018)
	_flat(inner, "ForecourtConduitC2", 0.12, 5.8, 0.36, -1.25, 0.068, conduit_amber, 0.018)
	# Rooftop-style floor hatch grille tiles.
	for q in 4:
		_flat(inner, "ForecourtHatch%d" % q, 1.6, 1.6, -6.0 + float(q % 2) * 12.0, 1.25 - float(q / 2) * 0.0, 0.066, plaza_dark, 0.016)

	# North service lane behind the data center.
	_slab(inner, "NorthServiceLane", -23.0, 23.0, -34.0, -20.4, 0.03, asphalt_lane)
	_flat(inner, "NorthLaneDash0", 2.2, 0.16, -14.0, -27.2, 0.05, white, 0.018)
	_flat(inner, "NorthLaneDash1", 2.2, 0.16, -6.0, -27.2, 0.05, white, 0.018)
	_flat(inner, "NorthLaneDash2", 2.2, 0.16, 6.0, -27.2, 0.05, white, 0.018)
	_flat(inner, "NorthLaneDash3", 2.2, 0.16, 14.0, -27.2, 0.05, white, 0.018)
	_flat(inner, "NorthLaneCrosswalk", 5.4, 0.62, 0.0, -22.0, 0.052, white, 0.018)
	for w in 3:
		_flat(inner, "NorthLaneCrossBar%d" % w, 0.6, 1.5 + float(w) * 0.0, -1.5 + float(w) * 1.5, -22.0, 0.058, white, 0.016)

	# Sidewalk aprons hugging the destructible buildings.
	_slab(inner, "ApronNW", -42.0, -23.0, -15.0, -12.3, 0.055, sidewalk)
	_slab(inner, "ApronNE", 23.0, 42.0, -15.0, -12.3, 0.055, sidewalk)
	_slab(inner, "ApronMidW", -42.0, -31.0, 15.0, 17.4, 0.055, sidewalk)
	_slab(inner, "ApronMidE", 31.0, 42.0, 15.0, 17.4, 0.055, sidewalk)
	_slab(inner, "ApronTowerSW", -23.0, -21.4, 22.0, 42.0, 0.05, sidewalk)
	_slab(inner, "ApronTowerSE", 21.4, 23.0, 22.0, 42.0, 0.05, sidewalk)
	_slab(inner, "ApronTowerNW", -23.0, -21.4, -34.0, -15.0, 0.05, sidewalk)
	_slab(inner, "ApronTowerNE", 21.4, 23.0, -34.0, -15.0, 0.05, sidewalk)

	# --- Central downtown road (z 2..14): lines, dashes, crosswalks --------
	var marks := Node3D.new()
	marks.name = "RoadMarkings"
	root.add_child(marks)
	# Double yellow centre line, broken at the crosswalks.
	var yellow_segments: Array = [[-42.2, -21.2], [-14.8, 14.8], [21.2, 42.2]]
	for si in yellow_segments.size():
		var xa: float = yellow_segments[si][0]
		var xb: float = yellow_segments[si][1]
		for side in [-1.0, 1.0]:
			_flat(marks, "RoadCenterYellow%d_%s" % [si, "N" if side < 0.0 else "S"], xb - xa, 0.15, (xa + xb) * 0.5, 8.0 + side * 0.19, 0.016, yellow, 0.02)
	# Dashed white lane lines (multimesh).
	var dash_mm := BoxMesh.new()
	dash_mm.size = Vector3(2.5, 0.02, 0.15)
	dash_mm.material = white
	var dash_xf: Array = []
	for k in 19:
		var dx: float = -40.5 + float(k) * 4.5
		if (dx > -21.4 and dx < -14.6) or (dx > 14.6 and dx < 21.4):
			continue
		for dz in [5.0, 11.0]:
			dash_xf.append(Transform3D(Basis.IDENTITY, Vector3(dx, 0.011, dz)))
	_multimesh(marks, "RoadLaneDashes", dash_mm, dash_xf, false)
	# Crosswalks (zebra bars spanning the road).
	var zebra_mesh := BoxMesh.new()
	zebra_mesh.size = Vector3(0.68, 0.024, 10.9)
	zebra_mesh.material = white
	var zebra_xf: Array = []
	for cx in [-18.0, 18.0]:
		for b in 6:
			zebra_xf.append(Transform3D(Basis.IDENTITY, Vector3(float(cx) - 3.25 + float(b) * 1.3, 0.013, 8.0)))
	_multimesh(marks, "Crosswalks", zebra_mesh, zebra_xf, false)
	# Stop bars before each crosswalk.
	_flat(marks, "StopBarW1", 0.36, 5.0, -22.0, 11.0, 0.016, white, 0.02)
	_flat(marks, "StopBarW2", 0.36, 5.0, -14.0, 5.0, 0.016, white, 0.02)
	_flat(marks, "StopBarE1", 0.36, 5.0, 22.0, 5.0, 0.016, white, 0.02)
	_flat(marks, "StopBarE2", 0.36, 5.0, 14.0, 11.0, 0.016, white, 0.02)
	# Curb line along the road edges.
	_box(marks, "RoadCurbSouth", Vector3(46.0, 0.12, 0.34), Vector3(0.0, 0.04, 14.2), curb, Vector3.ZERO, false)
	_box(marks, "RoadCurbNorthW", Vector3(14.6, 0.12, 0.34), Vector3(-20.8, 0.04, 1.8), curb, Vector3.ZERO, false)
	_box(marks, "RoadCurbNorthE", Vector3(14.6, 0.12, 0.34), Vector3(20.8, 0.04, 1.8), curb, Vector3.ZERO, false)

	# --- Perimeter streets + outer sidewalks (backdrop ring) ---------------
	var outer := Node3D.new()
	outer.name = "PerimeterStreets"
	root.add_child(outer)
	# Inner sidewalk ring just outside the checkpoint line.
	_slab(outer, "SidewalkRingS", -104.0, 104.0, 43.4, 48.6, 0.08, sidewalk, 0.16)
	_slab(outer, "SidewalkRingN", -104.0, 104.0, -40.8, -35.4, 0.08, sidewalk, 0.16)
	_slab(outer, "SidewalkRingW", -48.8, -43.4, -104.0, 104.0, 0.08, sidewalk, 0.16)
	_slab(outer, "SidewalkRingE", 43.4, 48.8, -104.0, 104.0, 0.08, sidewalk, 0.16)
	# Outer sidewalk bands in front of the background skyline.
	_slab(outer, "SidewalkOuterS", -134.0, 134.0, 68.0, 74.6, 0.12, sidewalk, 0.24)
	_slab(outer, "SidewalkOuterN", -134.0, 134.0, -74.6, -68.0, 0.12, sidewalk, 0.24)
	_slab(outer, "SidewalkOuterW", -74.6, -68.0, -134.0, 134.0, 0.12, sidewalk, 0.24)
	_slab(outer, "SidewalkOuterE", 68.0, 74.6, -134.0, 134.0, 0.12, sidewalk, 0.24)
	# Curb edges outside the block line (visual separation between block & street).
	_box(outer, "OuterCurbS", Vector3(88.0, 0.2, 0.3), Vector3(0.0, 0.09, 43.35), curb, Vector3.ZERO, false)
	_box(outer, "OuterCurbN", Vector3(88.0, 0.2, 0.3), Vector3(0.0, 0.09, -35.35), curb, Vector3.ZERO, false)
	_box(outer, "OuterCurbW", Vector3(0.3, 0.2, 78.0), Vector3(-43.35, 0.09, 3.5), curb, Vector3.ZERO, false)
	_box(outer, "OuterCurbE", Vector3(0.3, 0.2, 78.0), Vector3(43.35, 0.09, 3.5), curb, Vector3.ZERO, false)
	# Perimeter lane dashes (south/north roads run along X, east/west along Z).
	var pl_mesh := BoxMesh.new()
	pl_mesh.size = Vector3(2.9, 0.024, 0.16)
	pl_mesh.material = white
	var pl_xf: Array = []
	for k in 21:
		var along: float = -80.0 + float(k) * 8.0
		pl_xf.append(Transform3D(Basis.IDENTITY, Vector3(along, 0.012, 58.3)))
		pl_xf.append(Transform3D(Basis.IDENTITY, Vector3(along, 0.012, -51.7)))
	for k in 18:
		var along_z: float = -68.0 + float(k) * 8.0
		pl_xf.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(58.3, 0.012, along_z)))
		pl_xf.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-51.7, 0.012, along_z)))
	_multimesh(outer, "PerimeterLaneDashes", pl_mesh, pl_xf, false)
	# Centre double-yellow lines on the four perimeter streets (long strips).
	for zc in [58.15, 58.45, -51.85, -51.55]:
		_flat(outer, "PerimeterYellow", 132.0, 0.14, 0.0, zc, 0.014, yellow, 0.018)
	for xc in [58.15, 58.45, -51.85, -51.55]:
		_flat(outer, "PerimeterYellowV", 0.14, 96.0, xc, 8.0, 0.014, yellow, 0.018)


# ===========================================================================
# Background skyline (non-destructible, batched MultiMesh, outside playable)
# ===========================================================================

func _append_sky_tower(buckets: Dictionary, variant: int, cx: float, cz: float, w: float, d: float, height: float, rng: RandomNumberGenerator) -> void:
	if not buckets.has(variant):
		buckets[variant] = []
	var arr: Array = buckets[variant]
	if absf(rad_to_deg(atan2(-cx, -cz)) + 47.0) < 16.0:
		return # the bay, and Oakland
	if Vector2(cx, cz).normalized().dot(Vector2(_sun_way().x, _sun_way().z).normalized()) > 0.90:
		if absf(rad_to_deg(atan2(-cx, -cz)) - 47.0) < 17.0:
			return # and there is nothing in front of the water
		height = minf(height, 21.0) # that is where the sun is
	# One to three stepped tiers for a classic downtown silhouette.
	var tiers: int = 1
	var hr: float = rng.randf()
	if height > 46.0 and hr < 0.6:
		tiers = 3
	elif height > 24.0 and hr < 0.72:
		tiers = 2
	var remain: float = height
	for t in tiers:
		var frac: float = 0.58 if t == 0 else (0.28 if t == 1 else 0.14)
		if t == tiers - 1:
			frac = 1.0
		var th: float = maxf(remain * frac, 4.0) if t < tiers - 1 else maxf(remain, 4.0)
		remain -= th
		var shrink: float = 1.0 - 0.2 * float(t)
		var tw: float = w * shrink
		var td: float = d * shrink
		var ty: float = height - remain - th * 0.5
		arr.append(Transform3D(Basis.IDENTITY.scaled(Vector3(tw, th, td)), Vector3(cx, ty, cz)))
		if t == tiers - 1 and tiers > 1 and height > 60.0 and rng.randf() < 0.55:
			# Crown setback on the tallest towers.
			var cw: float = tw * 0.52
			var ch: float = clampf(height * 0.09, 3.0, 9.0)
			arr.append(Transform3D(Basis.IDENTITY.scaled(Vector3(cw, ch, cw)), Vector3(cx, height + ch * 0.5, cz)))
		if t == tiers - 1:
			break


func _in_front_of_sf(p: Vector2) -> bool:
	for q: Array in [[Vector2(34, -176), 0.985], [Vector2(-196, -226), 0.93], [Vector2(-292, -70), 0.965], [Vector2(214, -204), 0.93]]:
		if p.normalized().dot((q[0] as Vector2).normalized()) > float(q[1]):
			return true
	return false


func _build_background_skyline() -> void:
	var root := Node3D.new()
	root.name = "BackgroundSkyline"
	add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	var buckets: Dictionary = {}
	var near_count: int = 0

	# --- Near ring: street walls on all four sides, 75 m+ from the arena ----
	# South side (behind the player spawn; kept low/mid so its shadow never
	# reaches the playable block).
	var cursor: float = -72.0
	while cursor < 70.0:
		var w: float = rng.randf_range(21.0, 30.0)
		if cursor + w > 73.0:
			w = 73.0 - cursor
			if w < 14.0:
				break
		var d: float = rng.randf_range(20.0, 27.0)
		var h: float = rng.randf_range(18.0, 34.0)
		var var_i: int = [0, 1, 2, 3, 4][rng.randi() % 5]
		if rng.randf() < 0.25:
			var_i = 3
		_append_sky_tower(buckets, var_i, cursor + w * 0.5 + 2.4, 75.0 + d * 0.5, w, d, h, rng)
		cursor += w + rng.randf_range(4.0, 7.5)
		near_count += 1
	# North side (tallest wall, sunlit face framing the data center).
	cursor = -72.0
	while cursor < 70.0:
		var w: float = rng.randf_range(21.0, 31.0)
		if cursor + w > 73.0:
			w = 73.0 - cursor
			if w < 14.0:
				break
		var d: float = rng.randf_range(21.0, 28.0)
		var h: float = rng.randf_range(42.0, 86.0)
		var var_i: int = [0, 1, 2, 4, 1][rng.randi() % 5]
		_append_sky_tower(buckets, var_i, cursor + w * 0.5 + 2.0, -75.0 - d * 0.5, w, d, h, rng)
		cursor += w + rng.randf_range(4.0, 8.0)
		near_count += 1
	# West side.
	cursor = -72.0
	while cursor < 70.0:
		var d2: float = rng.randf_range(21.0, 28.0)
		if cursor + d2 > 73.0:
			d2 = 73.0 - cursor
			if d2 < 14.0:
				break
		var w2: float = rng.randf_range(21.0, 30.0)
		var h2: float = rng.randf_range(30.0, 62.0)
		var var_i: int = [1, 2, 4, 0, 1][rng.randi() % 5]
		_append_sky_tower(buckets, var_i, -75.0 - w2 * 0.5, cursor + d2 * 0.5 + 2.0, w2, d2, h2, rng)
		cursor += d2 + rng.randf_range(4.0, 8.0)
		near_count += 1
	# East side.
	cursor = -72.0
	while cursor < 70.0:
		var d3: float = rng.randf_range(21.0, 28.0)
		if cursor + d3 > 73.0:
			d3 = 73.0 - cursor
			if d3 < 14.0:
				break
		var w3: float = rng.randf_range(21.0, 30.0)
		var h3: float = rng.randf_range(32.0, 68.0)
		var var_i: int = [0, 2, 1, 4, 3][rng.randi() % 5]
		_append_sky_tower(buckets, var_i, 75.0 + w3 * 0.5, cursor + d3 * 0.5 + 2.0, w3, d3, h3, rng)
		cursor += d3 + rng.randf_range(4.0, 8.0)
		near_count += 1
	# Diagonal corner towers (keep the cross-street sightlines open).
	var corners: Array = [Vector2(-91.0, 91.0), Vector2(91.0, 91.0), Vector2(-91.0, -91.0), Vector2(91.0, -91.0)]
	for ci in corners.size():
		var c: Vector2 = corners[ci]
		var hc: float = [36.0, 54.0, 74.0, 66.0][ci]
		_append_sky_tower(buckets, [3, 1, 0, 2][ci], c.x, c.y, 30.0, 30.0, hc, rng)
		near_count += 1

	for variant in buckets.keys():
		var unit := BoxMesh.new()
		unit.size = Vector3.ONE
		unit.material = Visuals.facade(int(variant))
		_multimesh(root, "SkylineNear_%d" % int(variant), unit, buckets[variant] as Array, false)

	# --- Distant haze skyline ring (far depth, cheap, no shadows) ----------
	var far_a: Array = []
	var far_b: Array = []
	var ring_count: int = 46
	for i in ring_count:
		var ang: float = float(i) * TAU / float(ring_count) + rng.randf_range(-0.045, 0.045)
		var radius: float = rng.randf_range(165.0, 330.0)
		var fx: float = cos(ang) * radius
		var fz: float = sin(ang) * radius
		# Keep clear of the near street wall block.
		if absf(fx) < 132.0 and absf(fz) < 132.0:
			radius += 115.0
			fx = cos(ang) * radius
			fz = sin(ang) * radius
		var fw: float = rng.randf_range(24.0, 42.0)
		if _in_front_of_sf(Vector2(fx, fz)):
			continue
		var fh: float = rng.randf_range(64.0, 150.0)
		if rng.randf() < 0.28:
			fh = rng.randf_range(150.0, 215.0)
		if Vector2(fx, fz).normalized().dot(Vector2(_sun_way().x, _sun_way().z).normalized()) > 0.965:
			fh = minf(fh, 58.0)
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(fw, fh, fw * rng.randf_range(0.8, 1.15))), Vector3(fx, fh * 0.5 - 1.0, fz))
		if i % 2 == 0:
			far_a.append(xf)
		else:
			far_b.append(xf)
		# Occasional stepped crown for silhouette variety.
		if rng.randf() < 0.4:
			var cw2: float = fw * rng.randf_range(0.4, 0.62)
			var ch2: float = rng.randf_range(8.0, 26.0)
			var xf2 := Transform3D(Basis.IDENTITY.scaled(Vector3(cw2, ch2, cw2)), Vector3(fx, fh - 1.0 + ch2 * 0.5, fz))
			if i % 2 == 0:
				far_a.append(xf2)
			else:
				far_b.append(xf2)
	var far_a_mesh := BoxMesh.new()
	far_a_mesh.size = Vector3.ONE
	far_a_mesh.material = Visuals.facade(5)
	_multimesh(root, "SkylineFarA", far_a_mesh, far_a, false)
	var far_b_mesh := BoxMesh.new()
	far_b_mesh.size = Vector3.ONE
	far_b_mesh.material = Visuals.facade(6)
	_multimesh(root, "SkylineFarB", far_b_mesh, far_b, false)


# ===========================================================================
# Rogue data center fortress + forecourt cover pods
# ===========================================================================

func _build_datacenter() -> void:
	var dc := Node3D.new()
	dc.name = "DataCenter"
	dc.position = DC_CENTER_LOCAL
	add_child(dc)
	_datacenter = dc

	var body_mat: Material = Real.solid("concrete_wall_008", Color(0.5, 0.56, 0.68), 3.0)
	var body_mat_b: Material = Real.solid("concrete_wall_008", Color(0.34, 0.39, 0.5), 3.0)
	var trim_mat: Material = Visuals.col(Color(0.2, 0.23, 0.29), 0.42, 0.45)
	var metal_mat: Material = Visuals.col(Color(0.56, 0.6, 0.66), 0.6, 0.38)
	var glass_mat: Material = Visuals.col(Color(0.12, 0.18, 0.28), 0.6, 0.16)
	_dc_glow = Visuals.col(Color(0.9, 0.1, 0.16), 0.1, 0.4, Color(1.0, 0.16, 0.24), 3.0).duplicate()
	var glow_red: Material = _dc_glow
	var glow_amber: Material = Visuals.col(Color(0.9, 0.5, 0.1), 0.1, 0.4, Color(1.0, 0.56, 0.16), 2.6)
	var dish_mat: Material = Visuals.col(Color(0.62, 0.65, 0.69), 0.45, 0.42)
	var rack_wall: Material = Visuals.rack_front(0)
	var rack_vault: Material = Visuals.rack_front(2)
	var rack_pod: Material = Visuals.rack_front(1)

	# --- Main fortress body (solid, 22 x 9.5 x 16, local x -11..11, z -8..8) ---
	# Node origin stays at the ground centre so every child below is authored
	# directly in data-center-local coordinates; the shape sits at y = 4.75.
	var main_body := _static_box_body(dc, "DC_MainBody", DC_SIZE, Vector3.ZERO, 0.0, Vector3(0.0, DC_SIZE.y * 0.5, 0.0))
	main_body.set_meta(&"kind", &"datacenter")
	_box(main_body, "BodyMesh", DC_SIZE, Vector3(0.0, DC_SIZE.y * 0.5, 0.0), body_mat, Vector3.ZERO, true)
	# Corner pilasters + horizontal armour bands (visual, stay inside footprint).
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(main_body, "Pilaster", Vector3(1.6, DC_SIZE.y, 1.0), Vector3(sx * 10.2, DC_SIZE.y * 0.5, sz * 7.52), body_mat_b)
			_box(main_body, "PilasterGlow", Vector3(0.2, 8.0, 0.12), Vector3(sx * 10.2, 5.2, sz * 8.04), glow_red, Vector3.ZERO, false)
	_box(main_body, "CorniceTop", Vector3(22.75, 0.6, 16.75), Vector3(0.0, 9.24, 0.0), trim_mat)
	_box(main_body, "CorniceGlow", Vector3(20.9, 0.1, 0.1), Vector3(0.0, 8.9, 8.42), glow_red, Vector3.ZERO, false)
	_box(main_body, "MidBand", Vector3(22.35, 0.34, 16.35), Vector3(0.0, 4.95, 0.0), trim_mat)
	_box(main_body, "BaseBand", Vector3(22.3, 0.8, 16.3), Vector3(0.0, 0.4, 0.0), body_mat_b)
	# Side face strips (east / west).
	for sx in [-1.0, 1.0]:
		_box(main_body, "SideStripAmber", Vector3(0.12, 0.34, 12.8), Vector3(sx * 11.05, 6.35, 0.0), glow_amber, Vector3.ZERO, false)
		_box(main_body, "SideStripRed", Vector3(0.12, 0.22, 12.8), Vector3(sx * 11.05, 7.0, 0.0), glow_red, Vector3.ZERO, false)
		_box(main_body, "SideRackBand", Vector3(0.1, 1.7, 6.0), Vector3(sx * 11.03, 2.6, -1.0), rack_wall, Vector3.ZERO, false)

	# Front face (+Z): rack array, sign band, LED logo strip.
	for i in 6:
		var rx: float = -8.25 + float(i) * 3.3
		_box(main_body, "FrontRack%d" % i, Vector3(1.9, 3.0, 0.14), Vector3(rx, 2.75, 8.03), rack_wall, Vector3.ZERO, false)
		_box(main_body, "FrontRackFrame%d" % i, Vector3(2.06, 0.16, 0.18), Vector3(rx, 4.33, 8.04), trim_mat, Vector3.ZERO, false)
		_box(main_body, "FrontRackFrameLow%d" % i, Vector3(2.06, 0.16, 0.18), Vector3(rx, 1.17, 8.04), trim_mat, Vector3.ZERO, false)
	_box(main_body, "FrontSignBand", Vector3(19.6, 1.5, 0.1), Vector3(0.0, 7.35, 8.04), body_mat_b, Vector3.ZERO, false)
	_box(main_body, "FrontSignGlass", Vector3(18.6, 0.86, 0.06), Vector3(0.0, 7.35, 8.095), glass_mat, Vector3.ZERO, false)
	_box(main_body, "FrontSignGlowTop", Vector3(19.6, 0.09, 0.1), Vector3(0.0, 8.14, 8.1), glow_red, Vector3.ZERO, false)
	_box(main_body, "FrontSignGlowBot", Vector3(19.6, 0.09, 0.1), Vector3(0.0, 6.56, 8.1), glow_red, Vector3.ZERO, false)
	_label(main_body, "RogueDCLabel", "CITY POWER + COMPUTE", Vector3(0.0, 7.52, 8.16), 0.0, 0.0128, Color(1.0, 0.9, 0.88, 1.0), 64)
	_label(main_body, "RogueDCSubLabel", "SERVING 2 MILLION PEOPLE", Vector3(0.0, 6.98, 8.16), 0.0, 0.0052, Color(1.0, 0.55, 0.42, 0.95), 48)
	# Front canopy over the rack row.
	_box(main_body, "FrontCanopy", Vector3(21.2, 0.34, 1.5), Vector3(0.0, 4.62, 8.42), trim_mat)
	_box(main_body, "FrontCanopyGlow", Vector3(20.2, 0.08, 0.12), Vector3(0.0, 4.44, 9.12), glow_amber, Vector3.ZERO, false)
	for cx in [-10.2, -5.1, 0.0, 5.1, 10.2]:
		_box(main_body, "CanopyStrut", Vector3(0.24, 3.85, 1.2), Vector3(cx, 2.72, 8.5), trim_mat)
		_static_box_body(main_body, "StrutBody", Vector3(0.34, 4.6, 1.25), Vector3(cx, 2.3, 8.5))

	# --- Rooftop server vault (solid, 9 x 7 x 9; local y 9.5..16.5) ---------
	# Origin at the vault base centre; children are vault-local (y 0..~7.8).
	var vault_base := Vector3(DC_VAULT_LOCAL.x, DC_SIZE.y, DC_VAULT_LOCAL.z - DC_CENTER_LOCAL.z)
	var vault_body := _static_box_body(dc, "DC_RoofVault", DC_VAULT_SIZE, vault_base, 0.0, Vector3(0.0, DC_VAULT_SIZE.y * 0.5, 0.0))
	vault_body.set_meta(&"kind", &"datacenter")
	_box(vault_body, "VaultMesh", DC_VAULT_SIZE, Vector3(0.0, DC_VAULT_SIZE.y * 0.5, 0.0), body_mat_b, Vector3.ZERO, true)
	_box(vault_body, "VaultCap", Vector3(9.9, 0.56, 9.9), Vector3(0.0, DC_VAULT_SIZE.y + 0.24, 0.0), trim_mat)
	_box(vault_body, "VaultCapGlow", Vector3(8.9, 0.1, 0.12), Vector3(0.0, DC_VAULT_SIZE.y + 0.02, 4.96), glow_red, Vector3.ZERO, false)
	_box(vault_body, "VaultRackW", Vector3(2.5, 4.7, 0.14), Vector3(-2.55, 3.5, 4.52), rack_vault, Vector3.ZERO, false)
	_box(vault_body, "VaultRackE", Vector3(2.5, 4.7, 0.14), Vector3(2.55, 3.5, 4.52), rack_vault, Vector3.ZERO, false)
	_box(vault_body, "VaultCoreSlit", Vector3(0.62, 5.3, 0.16), Vector3(0.0, 3.55, 4.54), glow_red, Vector3.ZERO, false)
	_box(vault_body, "VaultCoreFrame", Vector3(1.1, 5.9, 0.1), Vector3(0.0, 3.55, 4.5), trim_mat, Vector3.ZERO, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(vault_body, "VaultCornerGlow", Vector3(0.18, 5.9, 0.18), Vector3(sx * 4.46, 3.5, sz * 4.46), glow_red, Vector3.ZERO, false)
	for sx in [-1.0, 1.0]:
		_box(vault_body, "VaultSideStrip", Vector3(0.12, 0.3, 7.2), Vector3(sx * 4.53, 4.6, 0.0), glow_amber, Vector3.ZERO, false)

	# --- Roof clutter (non-colliding, on the main roof around the vault) ----
	var roof_root := Node3D.new()
	roof_root.name = "RoofGear"
	roof_root.position = Vector3(0.0, DC_SIZE.y, 0.0)
	dc.add_child(roof_root)
	for i in 4:
		var ux: float = [-7.4, 7.4, 7.4, -7.4][i]
		var uz: float = [5.6, 5.6, -5.9, -5.9][i]
		_box(roof_root, "RoofAC%d" % i, Vector3(2.5, 1.25, 2.1), Vector3(ux, 0.625, uz), metal_mat)
		_box(roof_root, "RoofACVent%d" % i, Vector3(1.9, 0.12, 1.5), Vector3(ux, 1.31, uz), trim_mat, Vector3.ZERO, false)
		_cyl(roof_root, "RoofACFan%d" % i, 0.62, 0.62, 0.14, Vector3(ux, 1.38, uz), trim_mat, Vector3.ZERO, 12, false)
	for pz in [-7.0, -4.6]:
		_box(roof_root, "RoofPipe", Vector3(15.4, 0.3, 0.3), Vector3(0.0, 0.28, pz), metal_mat, Vector3.ZERO, false)
	_box(roof_root, "RoofPipeCross", Vector3(0.3, 0.3, 6.2), Vector3(-6.2, 0.42, -5.2), metal_mat, Vector3.ZERO, false)

	# --- Antennas, dishes, beacons ------------------------------------------
	var antenna_root := Node3D.new()
	antenna_root.name = "Antennas"
	dc.add_child(antenna_root)
	var roof_top: float = DC_SIZE.y + DC_VAULT_SIZE.y + 0.5  # 17.0 local
	# Main broadcast mast (stepped).
	_cyl(antenna_root, "MainMastBase", 0.2, 0.32, 3.0, Vector3(2.7, roof_top + 1.5, 0.0), metal_mat, Vector3.ZERO, 10, true)
	_cyl(antenna_root, "MainMast", 0.07, 0.17, 7.6, Vector3(2.7, roof_top + 3.0 + 3.8, 0.0), metal_mat, Vector3.ZERO, 8, false)
	_box(antenna_root, "MainMastBar0", Vector3(2.3, 0.08, 0.08), Vector3(2.7, roof_top + 7.4, 0.0), metal_mat, Vector3.ZERO, false)
	_box(antenna_root, "MainMastBar1", Vector3(1.5, 0.08, 0.08), Vector3(2.7, roof_top + 8.9, 0.0), metal_mat, Vector3.ZERO, false)
	_box(antenna_root, "MainMastPanelA", Vector3(0.34, 1.7, 0.16), Vector3(1.55, roof_top + 8.0, 0.0), dish_mat, Vector3.ZERO, false)
	_box(antenna_root, "MainMastPanelB", Vector3(0.34, 1.7, 0.16), Vector3(3.85, roof_top + 8.0, 0.0), dish_mat, Vector3.ZERO, false)
	_box(antenna_root, "MainMastPanelC", Vector3(0.16, 1.7, 0.34), Vector3(2.7, roof_top + 8.0, 1.15), dish_mat, Vector3.ZERO, false)
	_box(antenna_root, "MainMastPanelD", Vector3(0.16, 1.7, 0.34), Vector3(2.7, roof_top + 8.0, -1.15), dish_mat, Vector3.ZERO, false)
	var main_top := Vector3(2.7, roof_top + 11.2, 0.0)
	_sphere(antenna_root, "MainMastBeacon", 0.24, main_top, glow_red, Vector3.ONE, false)
	_dc_beacon_light = OmniLight3D.new()
	_dc_beacon_light.name = "DCBeaconLight"
	_dc_beacon_light.position = main_top + Vector3(0.0, -1.2, 1.2)
	_dc_beacon_light.light_color = Color(1.0, 0.24, 0.22)
	_dc_beacon_light.light_energy = 1.4
	_dc_beacon_light.omni_range = 20.0
	_dc_beacon_light.omni_attenuation = 1.3
	_dc_beacon_light.shadow_enabled = false
	antenna_root.add_child(_dc_beacon_light)
	# Secondary masts.
	_cyl(antenna_root, "SecondMast", 0.06, 0.16, 7.4, Vector3(-3.0, roof_top + 3.7, 2.4), metal_mat, Vector3.ZERO, 8, false)
	_box(antenna_root, "SecondMastBar", Vector3(1.6, 0.07, 0.07), Vector3(-3.0, roof_top + 6.2, 2.4), metal_mat, Vector3.ZERO, false)
	_sphere(antenna_root, "SecondMastBeacon", 0.15, Vector3(-3.0, roof_top + 7.5, 2.4), glow_amber, Vector3.ONE, false)
	_cyl(antenna_root, "ThirdMast", 0.05, 0.13, 5.6, Vector3(0.4, roof_top + 2.8, -2.6), metal_mat, Vector3.ZERO, 8, false)
	_sphere(antenna_root, "ThirdMastBeacon", 0.12, Vector3(0.4, roof_top + 5.7, -2.6), glow_red, Vector3.ONE, false)
	# Satellite dishes (hemisphere bowls on poles, tilted at the sky).
	_add_dish(antenna_root, "DishWest", Vector3(-3.4, roof_top, 0.4), 1.65, 3.2, Vector3(deg_to_rad(-46.0), deg_to_rad(34.0), 0.0), dish_mat, metal_mat)
	_add_dish(antenna_root, "DishEast", Vector3(4.0, roof_top - 0.2, -1.6), 1.15, 2.3, Vector3(deg_to_rad(-58.0), deg_to_rad(-42.0), 0.0), dish_mat, metal_mat)

	# --- Thick power cables draped from the roof / vault to the forecourt ---
	var cable_root := Node3D.new()
	cable_root.name = "PowerCables"
	dc.add_child(cable_root)
	var cable_mat: Material = Visuals.col(Color(0.045, 0.05, 0.06), 0.15, 0.72)
	_beam_between(cable_root, "CablePodW", Vector3(-8.4, 9.42, 8.25), Vector3(-8.0, 3.22, 10.6), 0.11, cable_mat)
	_beam_between(cable_root, "CablePodE", Vector3(8.4, 9.42, 8.25), Vector3(8.0, 3.22, 10.6), 0.11, cable_mat)
	_beam_between(cable_root, "CableGroundW", Vector3(-5.8, 9.42, 8.2), Vector3(-10.9, 0.35, 8.75), 0.085, cable_mat)
	_beam_between(cable_root, "CableGroundE", Vector3(5.8, 9.42, 8.2), Vector3(10.9, 0.35, 8.75), 0.085, cable_mat)
	_beam_between(cable_root, "CableCoreW", Vector3(-1.1, 15.6, 4.2), Vector3(-4.6, 10.1, 8.2), 0.1, cable_mat)
	_beam_between(cable_root, "CableCoreE", Vector3(1.1, 15.6, 4.2), Vector3(4.6, 10.1, 8.2), 0.1, cable_mat)
	_beam_between(cable_root, "CableCoreDrop", Vector3(0.0, 16.3, 4.6), Vector3(0.0, 10.05, 8.5), 0.08, cable_mat)

	# --- Forecourt cover pods (server cabinets; solid, usable as cover) -----
	var pods_root := Node3D.new()
	pods_root.name = "ForecourtPods"
	dc.add_child(pods_root)
	_add_cover_pod(pods_root, "CoverPodW", Vector3(-8.0, 0.0, 10.6), rack_pod, body_mat_b, trim_mat, metal_mat, glow_amber)
	_add_cover_pod(pods_root, "CoverPodE", Vector3(8.0, 0.0, 10.6), rack_pod, body_mat_b, trim_mat, metal_mat, glow_amber)

	# --- Warm/cool interior facade accents (shadowless fill, subtle) --------
	var fill := OmniLight3D.new()
	fill.name = "DCFacadeGlow"
	fill.position = Vector3(0.0, 5.5, 10.8)
	fill.light_color = Color(1.0, 0.34, 0.3)
	fill.light_energy = 1.1
	fill.omni_range = 13.0
	fill.omni_attenuation = 1.4
	fill.shadow_enabled = false
	dc.add_child(fill)
	_dc_fill = fill


func _add_dish(parent: Node3D, node_name: String, base: Vector3, radius: float, pole_h: float, tilt: Vector3, dish_mat: Material, metal_mat: Material) -> void:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = base
	parent.add_child(holder)
	_cyl(holder, "Pole", 0.11, 0.17, pole_h, Vector3(0.0, pole_h * 0.5, 0.0), metal_mat, Vector3.ZERO, 8, false)
	var head := Node3D.new()
	head.name = "DishHead"
	head.position = Vector3(0.0, pole_h, 0.0)
	head.rotation = tilt
	holder.add_child(head)
	var bowl := SphereMesh.new()
	bowl.radius = radius
	bowl.height = radius * 0.86
	bowl.is_hemisphere = true
	bowl.radial_segments = 18
	bowl.rings = 8
	bowl.material = dish_mat
	var mi := MeshInstance3D.new()
	mi.name = "Bowl"
	mi.mesh = bowl
	mi.position = Vector3(0.0, radius * 0.1, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	head.add_child(mi)
	var feed_mesh := CylinderMesh.new()
	feed_mesh.top_radius = 0.035
	feed_mesh.bottom_radius = 0.035
	feed_mesh.height = radius * 0.95
	feed_mesh.radial_segments = 6
	feed_mesh.rings = 1
	feed_mesh.material = metal_mat
	var feed := MeshInstance3D.new()
	feed.name = "Feed"
	feed.mesh = feed_mesh
	feed.position = Vector3(0.0, radius * 0.56, 0.0)
	feed.rotation.x = 0.0
	feed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(feed)
	var tip_mesh := SphereMesh.new()
	tip_mesh.radius = 0.1
	tip_mesh.height = 0.2
	tip_mesh.radial_segments = 8
	tip_mesh.rings = 4
	tip_mesh.material = dish_mat
	var tip := MeshInstance3D.new()
	tip.name = "FeedTip"
	tip.mesh = tip_mesh
	tip.position = Vector3(0.0, radius * 1.02, 0.0)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(tip)


func _add_cover_pod(parent: Node3D, node_name: String, pos: Vector3, rack_mat: Material, body_mat: Material, trim_mat: Material, metal_mat: Material, glow_mat: Material) -> void:
	var size := Vector3(2.3, 3.1, 1.6)
	var pod := _static_box_body(parent, node_name, size, pos)
	pod.set_meta(&"kind", &"datacenter_cover")
	_box(pod, "PodBody", size, Vector3(0.0, 1.55, 0.0), body_mat)
	_box(pod, "PodFrontRack", Vector3(2.04, 2.66, 0.1), Vector3(0.0, 1.62, 0.82), rack_mat, Vector3.ZERO, false)
	_box(pod, "PodCap", Vector3(2.52, 0.2, 1.82), Vector3(0.0, 3.2, 0.0), trim_mat)
	_box(pod, "PodBase", Vector3(2.44, 0.34, 1.74), Vector3(0.0, 0.17, 0.0), trim_mat, Vector3.ZERO, false)
	_box(pod, "PodGlowW", Vector3(0.08, 2.5, 0.14), Vector3(-1.18, 1.62, 0.82), glow_mat, Vector3.ZERO, false)
	_box(pod, "PodGlowE", Vector3(0.08, 2.5, 0.14), Vector3(1.18, 1.62, 0.82), glow_mat, Vector3.ZERO, false)
	_box(pod, "PodTopLamp", Vector3(1.5, 0.08, 0.12), Vector3(0.0, 3.08, 0.84), glow_mat, Vector3.ZERO, false)
	_box(pod, "PodVent", Vector3(1.6, 0.12, 1.2), Vector3(0.0, 3.34, -0.05), metal_mat, Vector3.ZERO, false)


# ===========================================================================
# Destructible skyscrapers / mid-rises (evacuated buildings = terrain)
# ===========================================================================

func _make_tower_tiers(w: float, d: float, heights: Array, shrink: float) -> Array:
	var tiers: Array = []
	var y: float = 0.0
	for i in heights.size():
		var h: float = float(heights[i])
		var tw: float = w - shrink * float(i) * 2.0
		var td: float = d - shrink * float(i) * 2.0
		tiers.append({
			"size": Vector3(maxf(tw, w * 0.5), h, maxf(td, d * 0.5)),
			"y": y,
			"roof": i == heights.size() - 1,
			"name": "tier%d" % i,
		})
		y += h
	return tiers


func _build_destructible_buildings() -> void:
	var root := Node3D.new()
	root.name = "DestructibleBuildings"
	add_child(root)
	var specs: Array[Dictionary] = [
		{"name": "TowerSW", "pos": Vector3(-32.5, 0.0, 32.0), "w": 19.0, "d": 20.0, "heights": [10.2, 10.2, 10.2, 8.4], "shrink": 1.3, "variant": 0, "seed": 11},
		{"name": "TowerSE", "pos": Vector3(32.5, 0.0, 32.0), "w": 19.0, "d": 20.0, "heights": [10.2, 10.2, 8.4], "shrink": 1.25, "variant": 1, "seed": 23},
		{"name": "TowerNW", "pos": Vector3(-32.5, 0.0, -24.5), "w": 19.0, "d": 19.0, "heights": [10.2, 10.2, 10.2, 8.4], "shrink": 1.0, "variant": 3, "seed": 37},
		{"name": "TowerNE", "pos": Vector3(32.5, 0.0, -24.5), "w": 19.0, "d": 19.0, "heights": [10.2, 10.2, 8.4, 7.8], "shrink": 1.35, "variant": 2, "seed": 41},
		{"name": "MidriseW", "pos": Vector3(-36.5, 0.0, 8.0), "w": 11.0, "d": 14.0, "heights": [9.0, 9.0, 7.0], "shrink": 0.8, "variant": 4, "seed": 53},
		{"name": "MidriseE", "pos": Vector3(36.5, 0.0, 8.0), "w": 11.0, "d": 14.0, "heights": [9.0, 9.0, 7.0], "shrink": 0.8, "variant": 0, "seed": 67},
	]
	for spec in specs:
		var b: Node3D = BuildingScript.new() as Node3D
		b.name = StringName(spec["name"])
		b.position = spec["pos"] as Vector3
		root.add_child(b)
		var pos: Vector3 = spec["pos"] as Vector3
		var to_arena := Vector3(ARENA_CENTER_LOCAL.x - pos.x, 0.0, ARENA_CENTER_LOCAL.z - pos.z)
		var tiers: Array = _make_tower_tiers(float(spec["w"]), float(spec["d"]), spec["heights"] as Array, float(spec["shrink"]))
		b.call(&"build", _debris_root, _fx_root, tiers, int(spec["variant"]), to_arena, int(spec["seed"]), to_arena, String(spec["name"]))
		_buildings.append(b)


# ===========================================================================
# Plaza / street props: planters, trees, lamps, benches, tent, kiosk, cars
# ===========================================================================

func _build_plaza_props() -> void:
	var root := Node3D.new()
	root.name = "PlazaProps"
	add_child(root)

	# --- Solid cover planters (low concrete boxes with shrubs) -------------
	var planter_mat: Material = Real.solid("concrete_wall_008", Color(0.86, 0.93, 1.0), 2.0)
	var soil_mat: Material = Visuals.col(Color(0.16, 0.12, 0.09), 0.0, 0.96)
	var leaf_a: Material = Real.leaves(Color(1.0, 0.86, 0.95))
	var leaf_b: Material = Real.leaves(Color(1.15, 0.92, 0.95))
	var leaf_c: Material = Real.leaves(Color(0.88, 0.76, 0.9))
	var trunk_mat: Material = Real.solid("bark_platanus", Color(0.8, 0.8, 0.8), 1.1)
	for def in [
		[Vector3(-9.0, 0.0, 24.2), Vector3(3.2, 1.0, 1.3)],
		[Vector3(9.0, 0.0, 24.2), Vector3(3.2, 1.0, 1.3)],
		[Vector3(-17.0, 0.0, 32.6), Vector3(3.2, 1.0, 1.3)],
		[Vector3(17.0, 0.0, 32.6), Vector3(3.2, 1.0, 1.3)],
	]:
		_add_planter(root, def[0] as Vector3, def[1] as Vector3, planter_mat, soil_mat, leaf_a, leaf_b, leaf_c, true)

	# --- Square tree planters (cover, with full street trees) ---------------
	var tree_planter := Vector3(1.9, 0.85, 1.9)
	for tp in [Vector3(-18.6, 0.0, 27.4), Vector3(18.6, 0.0, 27.4)]:
		var body := _static_box_body(root, "TreePlanterBody", Vector3(1.9, 1.0, 1.9), tp + Vector3(0.0, 0.5, 0.0))
		_box(body, "PlanterBox", tree_planter, Vector3(0.0, 0.02, 0.0), planter_mat)
		_box(body, "PlanterRim", Vector3(2.04, 0.14, 2.04), Vector3(0.0, 0.41, 0.0), Real.solid("concrete_wall_008", Color(0.72, 0.72, 0.72), 1.5), Vector3.ZERO, false)
		_box(body, "PlanterSoil", Vector3(1.64, 0.06, 1.64), Vector3(0.0, 0.42, 0.0), soil_mat, Vector3.ZERO, false)
		_add_tree_at(body, Vector3(0.0, 0.42, 0.0), 1.0, trunk_mat, leaf_a, leaf_b, leaf_c)

	# --- Street trees on the outer sidewalks (decor, out of reach) ---------
	var tree_spots: Array = [
		[Vector3(-34.0, 0.1, 46.0), 1.15], [Vector3(34.0, 0.1, 46.0), 1.05],
		[Vector3(-52.0, 0.1, -26.0), 1.2], [Vector3(-52.0, 0.1, 34.0), 1.1],
		[Vector3(52.0, 0.1, -24.0), 1.15], [Vector3(52.0, 0.1, 36.0), 1.05],
		[Vector3(-28.0, 0.1, -42.6), 1.1], [Vector3(28.0, 0.1, -42.6), 1.2],
		[Vector3(-10.5, 0.1, 46.2), 1.0],
		[Vector3(-76.0, 0.12, -46.0), 1.25], [Vector3(78.0, 0.12, 42.0), 1.2],
	]
	for ts in tree_spots:
		_add_tree_at(root, ts[0] as Vector3, float(ts[1]), trunk_mat, leaf_a, leaf_b, leaf_c, false)

	# --- Street lamps (shadowless decorative; daytime lenses unlit-warm) ----
	var lamp_pole: Material = Visuals.col(Color(0.34, 0.38, 0.44), 0.5, 0.45)
	var lamp_lens: Material = Visuals.col(Color(0.98, 0.9, 0.72), 0.1, 0.4, Color(1.0, 0.86, 0.6), 1.1)
	var lamp_spots: Array = [
		[Vector3(-13.2, 0.0, 14.8), Vector3(0.0, 0.0, -1.0)], [Vector3(13.2, 0.0, 14.8), Vector3(0.0, 0.0, -1.0)],
		[Vector3(-22.0, 0.0, 36.6), Vector3(1.0, 0.0, 0.0)], [Vector3(22.0, 0.0, 36.6), Vector3(-1.0, 0.0, 0.0)],
		[Vector3(-18.9, 0.0, 1.6), Vector3(0.0, 0.0, 1.0)], [Vector3(18.9, 0.0, 1.6), Vector3(0.0, 0.0, 1.0)],
		[Vector3(-40.0, 0.08, 46.0), Vector3(0.0, 0.0, 1.0)], [Vector3(40.0, 0.08, 46.0), Vector3(0.0, 0.0, 1.0)],
		[Vector3(-50.6, 0.08, 16.0), Vector3(-1.0, 0.0, 0.0)], [Vector3(50.6, 0.08, -4.0), Vector3(1.0, 0.0, 0.0)],
		[Vector3(-10.0, 0.08, -41.2), Vector3(0.0, 0.0, -1.0)], [Vector3(10.0, 0.08, -41.2), Vector3(0.0, 0.0, -1.0)],
	]
	for ls in lamp_spots:
		_add_streetlamp(root, ls[0] as Vector3, ls[1] as Vector3, lamp_pole, lamp_lens)

	# --- Benches facing the plaza trees (decor, non-colliding) -------------
	var wood: Material = Visuals.col(Color(0.45, 0.3, 0.18), 0.05, 0.82)
	var bench_metal: Material = Visuals.col(Color(0.17, 0.19, 0.22), 0.6, 0.4)
	_add_bench(root, "BenchW", Vector3(-15.55, 0.04, 27.4), -PI * 0.5, wood, bench_metal)
	_add_bench(root, "BenchE", Vector3(15.55, 0.04, 27.4), PI * 0.5, wood, bench_metal)
	_add_bench(root, "BenchCheckpoint", Vector3(-3.4, 0.04, 40.9), PI, wood, bench_metal)

	# --- Quarantine triage tent (solid cover, SW plaza corner) --------------
	_add_tent(root, "QuarantineTent", Vector3(-18.2, 0.04, 38.4))
	# Backdrop tents outside the checkpoint line.
	_add_tent(root, "TentStreetS", Vector3(11.8, 0.08, 46.4), true)
	_add_tent(root, "TentStreetW", Vector3(-46.2, 0.08, -6.0), true)

	# --- News kiosk (solid cover, SE plaza corner) --------------------------
	_add_kiosk(root, "NewsKiosk", Vector3(19.0, 0.04, 39.4))

	# --- Parked police cruisers (solid cover) + abandoned street cars ------
	_add_car(root, "PoliceCruiserW", Vector3(-25.0, 0.0, 12.65), 0.05, &"police", true)
	_add_car(root, "PoliceCruiserE", Vector3(24.5, 0.0, 3.45), PI + 0.04, &"police", true)
	_add_car(root, "PoliceSUVGate", Vector3(12.0, 0.0, 53.6), 0.34, &"police", true)
	_add_car(root, "AbandonedSedanS1", Vector3(-15.5, 0.0, 52.8), 0.3, &"red", true)
	_add_car(root, "AbandonedSedanS2", Vector3(27.0, 0.0, 55.2), PI - 0.2, &"silver", true)
	_add_car(root, "AbandonedTaxiW", Vector3(-53.4, 0.0, 27.0), PI * 0.5, &"taxi", false)
	_add_car(root, "AbandonedSedanE", Vector3(53.4, 0.0, -10.0), -PI * 0.5, &"blue", false)
	_add_car(root, "AbandonedSedanN1", Vector3(21.0, 0.0, -47.2), PI - 0.08, &"dark", false)
	_add_car(root, "AbandonedSedanN2", Vector3(-31.0, 0.0, -46.8), 0.1, &"white", false)
	_add_car(root, "AbandonedSedanW2", Vector3(-53.0, 0.0, -28.0), PI * 0.5 + 0.06, &"green", false)
	_add_car(root, "AbandonedSedanE2", Vector3(53.2, 0.0, 36.0), -PI * 0.5 - 0.05, &"red", false)

	# --- Scanned kerbside clutter (decor, non-colliding) --------------------
	var hydrant: PackedStringArray = ["fire_hydrant", "fire_hydrant_cap_01", "fire_hydrant_cap_02", "fire_hydrant_cap_03", "fire_hydrant_chain"]
	for h in [[Vector3(-14.6, 0.04, 14.9), 0.4], [Vector3(22.2, 0.05, 30.0), 1.9]]:
		Real.prop(root, "fire_hydrant", hydrant, Transform3D(Basis(Vector3.UP, h[1]), h[0]), Vector3(-0.3, 0.0, 0.0))
	var can: PackedStringArray = ["metal_trash_can", "metal_trash_can_handle_left", "metal_trash_can_handle_right", "metal_trash_can_lid"]
	for c in [[Vector3(-22.2, 0.05, 26.0), 0.3], [Vector3(-22.1, 0.05, 27.0), 2.0], [Vector3(14.7, 0.04, 14.9), 1.2], [Vector3(22.2, 0.05, 24.0), 4.0]]:
		Real.prop(root, "metal_trash_can", can, Transform3D(Basis(Vector3.UP, c[1]), c[0]), Vector3(0.5, 0.0, 0.0))

	# --- Forecourt cover: low concrete blast barriers by the road edge ------
	for bb in [[Vector3(-5.2, 0.0, 3.4), 0.0], [Vector3(5.2, 0.0, 3.4), 0.0]]:
		var bb_pos: Vector3 = bb[0] as Vector3
		var body := _static_box_body(root, "ForecourtBarrier", Vector3(2.4, 0.95, 0.55), bb_pos + Vector3(0.0, 0.475, 0.0))
		for hx in [-0.6, 0.6]:
			Real.prop(body, "concrete_road_barrier_02", [], Transform3D(Basis.IDENTITY.scaled(Vector3(0.765, 0.86, 1.2)), Vector3(hx, -0.475, 0.0)))


func _add_planter(parent: Node3D, pos: Vector3, size: Vector3, planter_mat: Material, soil_mat: Material, leaf_a: Material, leaf_b: Material, leaf_c: Material, collider: bool) -> void:
	var holder: Node3D
	if collider:
		var body := _static_box_body(parent, "Planter", Vector3(size.x, size.y, size.z), pos + Vector3(0.0, size.y * 0.5, 0.0))
		holder = body
	else:
		holder = Node3D.new()
		holder.name = "PlanterDecor"
		holder.position = pos
		parent.add_child(holder)
	_box(holder, "PlanterBox", Vector3(size.x, size.y - 0.12, size.z), Vector3(0.0, -0.06, 0.0), planter_mat)
	_box(holder, "PlanterRim", Vector3(size.x + 0.14, 0.12, size.z + 0.14), Vector3(0.0, size.y * 0.5 - 0.1, 0.0), Real.solid("concrete_wall_008", Color(0.72, 0.72, 0.72), 1.5), Vector3.ZERO, false)
	_box(holder, "PlanterSoil", Vector3(size.x - 0.28, 0.05, size.z - 0.28), Vector3(0.0, size.y * 0.5 - 0.02, 0.0), soil_mat, Vector3.ZERO, false)
	# Clipped leaf-card hedge along the top.
	var hedge := MeshInstance3D.new()
	hedge.name = "Hedge"
	hedge.mesh = Real.hedge(Vector3(size.x - 0.3, 0.62, size.z - 0.25))
	hedge.material_override = leaf_c
	hedge.position = Vector3(0.0, size.y * 0.5 - 0.06, 0.0)
	holder.add_child(hedge)
	if collider:
		# Clipped that hard, it holds him up. He used to wade through it.
		var top := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x - 0.2, 0.52, size.z - 0.2)
		top.shape = box
		top.position = Vector3(0.0, size.y * 0.5 + 0.26, 0.0)
		holder.add_child(top)


func _add_tree_at(parent: Node3D, base: Vector3, scale_k: float, trunk_mat: Material, leaf_a: Material, leaf_b: Material, leaf_c: Material, shadow: bool = true) -> void:
	var k: float = scale_k
	# Tapered trunk with a root flare and two limbs reaching into the crown.
	_cyl(parent, "TreeTrunk", 0.13 * k, 0.21 * k, 3.1 * k, base + Vector3(0.0, 1.55 * k, 0.0), trunk_mat, Vector3.ZERO, 10, shadow)
	_cyl(parent, "TreeFlare", 0.21 * k, 0.34 * k, 0.32 * k, base + Vector3(0.0, 0.16 * k, 0.0), trunk_mat, Vector3.ZERO, 10, false)
	_cyl(parent, "TreeLimbA", 0.05 * k, 0.1 * k, 1.5 * k, base + Vector3(0.38 * k, 3.25 * k, 0.12 * k), trunk_mat, Vector3(0.2, 0.0, -0.62), 6, false)
	_cyl(parent, "TreeLimbB", 0.05 * k, 0.09 * k, 1.3 * k, base + Vector3(-0.34 * k, 3.35 * k, -0.18 * k), trunk_mat, Vector3(-0.25, 0.0, 0.58), 6, false)
	# Leaf-card crown; only trees inside the arena cast its dappled shadow.
	var v: int = int(absf(base.x * 3.0 + base.z)) % 3
	var crown := MeshInstance3D.new()
	crown.name = "TreeCrown"
	crown.mesh = Real.tree_crown(v)
	crown.material_override = [leaf_a, leaf_b, leaf_c][v] as Material
	crown.transform = Transform3D(Basis(Vector3.UP, base.x + base.z).scaled(Vector3.ONE * k), base)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(crown)
	# Cast-iron tree grate around the trunk.
	_cyl(parent, "TreeGrate", 0.62 * k, 0.62 * k, 0.03, base + Vector3(0.0, 0.015, 0.0), Visuals.col(Color(0.09, 0.09, 0.1), 0.7, 0.45), Vector3.ZERO, 16, false)


func _add_streetlamp(parent: Node3D, pos: Vector3, arm_dir: Vector3, pole_mat: Material, lens_mat: Material) -> void:
	var holder := Node3D.new()
	holder.name = "StreetLamp"
	holder.position = pos
	var yaw: float = atan2(arm_dir.x, arm_dir.z)
	holder.rotation.y = yaw
	parent.add_child(holder)
	# Local +Z is the arm direction.
	_cyl(holder, "LampBase", 0.17, 0.23, 0.55, Vector3(0.0, 0.275, 0.0), pole_mat, Vector3.ZERO, 10, true)
	_cyl(holder, "LampPole", 0.07, 0.11, 5.5, Vector3(0.0, 3.2, 0.0), pole_mat, Vector3.ZERO, 8, true)
	_box(holder, "LampArm", Vector3(0.1, 0.1, 1.7), Vector3(0.0, 5.95, 0.78), pole_mat, Vector3(deg_to_rad(-8.0), 0.0, 0.0), false)
	_box(holder, "LampHead", Vector3(0.34, 0.16, 0.78), Vector3(0.0, 6.03, 1.62), pole_mat, Vector3.ZERO, false)
	_box(holder, "LampLens", Vector3(0.26, 0.05, 0.62), Vector3(0.0, 5.93, 1.62), lens_mat, Vector3.ZERO, false)


func _add_bench(parent: Node3D, node_name: String, pos: Vector3, rot_y: float, wood: Material, metal: Material) -> void:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.rotation.y = rot_y
	parent.add_child(holder)
	# Scanned street bench (local +Z is the sitting direction).
	Real.prop(holder, "modular_street_seating", ["crossbar", "legs_double", "legs_single", "suspended_support_01", "back_support_r",
		"back_support_l", "arm_rest_01", "arm_rest_02", "seat", "seat_back"], Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.85), Vector3.ZERO), Vector3(-1.16, 0.0, 0.0))


func _add_tent(parent: Node3D, node_name: String, pos: Vector3, backdrop: bool = false) -> void:
	# Node origin = centre of the 2.3 m tall canopy volume (ground + 1.175 m);
	# all children are authored relative to that origin so the colliding triage
	# tent and the non-colliding street tents share one builder.
	var tent: Node3D
	if backdrop:
		tent = Node3D.new()
		tent.position = pos + Vector3(0.0, 1.175, 0.0)
		parent.add_child(tent)
	else:
		var body := _static_box_body(parent, node_name, Vector3(3.4, 2.35, 2.6), pos + Vector3(0.0, 1.175, 0.0))
		body.set_meta(&"kind", &"tent")
		tent = body
	tent.name = node_name
	var canvas: Material = Visuals.col(Color(0.9, 0.9, 0.87), 0.0, 0.82)
	var orange: Material = Visuals.col(Color(0.95, 0.42, 0.1), 0.0, 0.78)
	var leg_mat: Material = Visuals.col(Color(0.3, 0.33, 0.37), 0.6, 0.42)
	var mat_floor: Material = Visuals.col(Color(0.2, 0.32, 0.27), 0.0, 0.92)
	var table_mat: Material = Visuals.col(Color(0.74, 0.75, 0.76), 0.25, 0.5)
	_box(tent, "TentMat", Vector3(3.7, 0.05, 2.9), Vector3(0.0, -1.15, 0.0), mat_floor, Vector3.ZERO, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(tent, "TentLeg", Vector3(0.07, 2.3, 0.07), Vector3(sx * 1.65, 0.0, sz * 1.25), leg_mat, Vector3.ZERO, false)
	# Pyramid canopy (4-sided cone rotated 45°) + orange valance.
	var canopy_mesh := CylinderMesh.new()
	canopy_mesh.top_radius = 0.04
	canopy_mesh.bottom_radius = 2.72
	canopy_mesh.height = 1.05
	canopy_mesh.radial_segments = 4
	canopy_mesh.rings = 1
	canopy_mesh.material = canvas
	var canopy := MeshInstance3D.new()
	canopy.name = "TentCanopy"
	canopy.mesh = canopy_mesh
	canopy.position = Vector3(0.0, 1.15 + 0.53, 0.0)
	canopy.rotation.y = PI * 0.25
	canopy.scale = Vector3(1.02, 1.0, 0.74)
	canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	tent.add_child(canopy)
	_box(tent, "TentValanceA", Vector3(3.62, 0.24, 0.05), Vector3(0.0, 1.14, -1.31), orange, Vector3.ZERO, false)
	_box(tent, "TentValanceB", Vector3(3.62, 0.24, 0.05), Vector3(0.0, 1.14, 1.31), orange, Vector3.ZERO, false)
	_box(tent, "TentValanceC", Vector3(0.05, 0.24, 2.62), Vector3(-1.81, 1.14, 0.0), orange, Vector3.ZERO, false)
	_box(tent, "TentValanceD", Vector3(0.05, 0.24, 2.62), Vector3(1.81, 1.14, 0.0), orange, Vector3.ZERO, false)
	# Folding table + supplies inside.
	_box(tent, "TentTable", Vector3(1.7, 0.07, 0.65), Vector3(-0.45, -0.32, 0.3), table_mat, Vector3.ZERO, false)
	_box(tent, "TentTableLegA", Vector3(0.07, 0.72, 0.55), Vector3(-1.15, -0.72, 0.3), leg_mat, Vector3.ZERO, false)
	_box(tent, "TentTableLegB", Vector3(0.07, 0.72, 0.55), Vector3(0.25, -0.72, 0.3), leg_mat, Vector3.ZERO, false)
	_box(tent, "TentCrateA", Vector3(0.4, 0.3, 0.34), Vector3(-0.85, -0.14, 0.25), Visuals.col(Color(0.84, 0.82, 0.78), 0.0, 0.85), Vector3(0.0, 0.2, 0.0), false)
	_box(tent, "TentCrateB", Vector3(0.34, 0.26, 0.3), Vector3(-0.38, -0.16, 0.32), Visuals.col(Color(0.86, 0.3, 0.2), 0.0, 0.8), Vector3(0.0, -0.15, 0.0), false)
	_box(tent, "TentCooler", Vector3(0.55, 0.38, 0.36), Vector3(0.95, -0.95, 0.55), Visuals.col(Color(0.2, 0.42, 0.68), 0.0, 0.7), Vector3.ZERO, false)
	_box(tent, "TentSign", Vector3(0.9, 0.34, 0.05), Vector3(0.0, 1.42, -1.335), Visuals.col(Color(0.92, 0.9, 0.84), 0.0, 0.7), Vector3.ZERO, false)
	_box(tent, "TentSignCrossA", Vector3(0.26, 0.09, 0.06), Vector3(0.0, 1.42, -1.32), Visuals.col(Color(0.86, 0.16, 0.14), 0.0, 0.6), Vector3.ZERO, false)


func _add_kiosk(parent: Node3D, node_name: String, pos: Vector3) -> void:
	var body := _static_box_body(parent, node_name, Vector3(2.6, 2.65, 2.3), pos + Vector3(0.0, 2.65 * 0.5, 0.0))
	body.set_meta(&"kind", &"kiosk")
	var kiosk_mat: Material = Visuals.col(Color(0.33, 0.4, 0.46), 0.15, 0.72)
	var trim: Material = Visuals.col(Color(0.17, 0.2, 0.25), 0.35, 0.55)
	var glass: Material = Visuals.col(Color(0.07, 0.09, 0.13), 0.65, 0.16)
	var orange: Material = Visuals.col(Color(0.92, 0.44, 0.12), 0.05, 0.7)
	var cream: Material = Visuals.col(Color(0.92, 0.9, 0.84), 0.0, 0.78)
	var glow: Material = Visuals.col(Color(1.0, 0.86, 0.6), 0.1, 0.4, Color(1.0, 0.8, 0.5), 1.6)
	# Heights are local around the collider centre (y = 1.325).
	var base_y: float = -1.325
	_box(body, "KioskBody", Vector3(2.6, 2.25, 2.1), Vector3(0.0, base_y + 1.14, 0.05), kiosk_mat)
	_box(body, "KioskRoof", Vector3(3.25, 0.18, 2.85), Vector3(0.0, base_y + 2.52, -0.05), trim)
	_box(body, "KioskRoofTrim", Vector3(2.9, 0.1, 0.14), Vector3(0.0, base_y + 2.64, -1.42), glow, Vector3.ZERO, false)
	# Service window + counter on the plaza-facing (-Z) side.
	_box(body, "KioskWindow", Vector3(2.05, 1.0, 0.08), Vector3(0.0, base_y + 1.5, -1.03), glass, Vector3.ZERO, false)
	_box(body, "KioskCounter", Vector3(2.2, 0.09, 0.4), Vector3(0.0, base_y + 0.98, -1.18), trim, Vector3.ZERO, false)
	# Striped awning.
	_box(body, "KioskAwning", Vector3(2.95, 0.07, 0.95), Vector3(0.0, base_y + 2.12, -1.5), orange, Vector3(deg_to_rad(24.0), 0.0, 0.0), false)
	for i in 3:
		_box(body, "KioskAwningStripe%d" % i, Vector3(0.32, 0.075, 0.96), Vector3(-0.85 + float(i) * 0.85, base_y + 2.125, -1.5), cream, Vector3(deg_to_rad(24.0), 0.0, 0.0), false)
	# Magazines / posters on the side walls.
	_box(body, "KioskPosterA", Vector3(0.06, 0.8, 0.7), Vector3(1.32, base_y + 1.5, 0.2), orange, Vector3.ZERO, false)
	_box(body, "KioskPosterB", Vector3(0.06, 0.7, 0.55), Vector3(-1.32, base_y + 1.45, 0.1), cream, Vector3.ZERO, false)
	_box(body, "KioskPosterC", Vector3(0.06, 0.55, 0.5), Vector3(-1.32, base_y + 1.5, -0.65), orange, Vector3.ZERO, false)


## Procedural low-poly car (police cruiser / sedan / taxi). Length along local X.
## `collider` true adds a solid StaticBody3D shell (layer 1) for cover.
func _add_car(parent: Node3D, node_name: String, pos: Vector3, rot_y: float, kind: StringName, collider: bool) -> void:
	var holder: Node3D
	if collider:
		var body := _static_box_body(parent, node_name, Vector3(4.5, 1.55, 1.92), pos + Vector3(0.0, 0.78, 0.0), rot_y)
		body.set_meta(&"kind", &"car_cover")
		holder = body
		# Children are authored around the car's ground origin -> offset down.
		holder.set_meta(&"ground_offset", -0.78)
	else:
		holder = Node3D.new()
		holder.name = node_name
		holder.position = pos
		holder.rotation.y = rot_y
		parent.add_child(holder)
	var oy: float = -0.78 if collider else 0.0
	var paint_col: Color = Color(0.86, 0.87, 0.9)
	match kind:
		&"police":
			paint_col = Color(0.9, 0.91, 0.94)
		&"red":
			paint_col = Color(0.72, 0.14, 0.14)
		&"blue":
			paint_col = Color(0.14, 0.3, 0.62)
		&"silver":
			paint_col = Color(0.64, 0.67, 0.7)
		&"taxi":
			paint_col = Color(0.94, 0.74, 0.12)
		&"dark":
			paint_col = Color(0.16, 0.17, 0.2)
		&"white":
			paint_col = Color(0.86, 0.86, 0.84)
		&"green":
			paint_col = Color(0.2, 0.42, 0.3)
	var paint: Material = Real.car_paint(paint_col * Color(0.8, 0.8, 0.8), kind == &"police")
	var dark_trim: Material = Visuals.col(Color(0.07, 0.075, 0.085), 0.25, 0.6)
	var glass: Material = Visuals.col(Color(0.10, 0.12, 0.13), 1.0, 0.04)
	var tire: Material = Visuals.col(Color(0.035, 0.035, 0.04), 0.0, 0.9)
	var hub: Material = Real.rim()
	var headl: Material = Visuals.col(Color(1.0, 0.95, 0.82), 0.1, 0.3, Color(1.0, 0.92, 0.75), 1.4)
	var taill: Material = Visuals.col(Color(0.8, 0.1, 0.1), 0.1, 0.3, Color(1.0, 0.12, 0.12), 1.6)
	var A := Vector3(0.0, oy, 0.0)
	var shell := MeshInstance3D.new()
	shell.name = "CarBody"
	shell.mesh = Real.car_body()
	shell.set_surface_override_material(0, paint)
	shell.set_surface_override_material(1, glass)
	shell.position = A
	holder.add_child(shell)
	# Bumpers, wheels, lights, mirrors.
	for wx in [-1.42, 1.42]:
		for wz in [-0.84, 0.84]:
			_cyl(holder, "CarWheel", 0.34, 0.34, 0.22, A + Vector3(wx, 0.34, wz), tire, Vector3(PI * 0.5, 0.0, 0.0), 24, false)
			_cyl(holder, "CarHub", 0.21, 0.21, 0.235, A + Vector3(wx, 0.34, wz), hub, Vector3(PI * 0.5, 0.0, 0.0), 16, false)
	_box(holder, "CarHeadlight", Vector3(0.10, 0.045, 1.44), A + Vector3(2.15, 0.76, 0.0), headl, Vector3.ZERO, false)
	_box(holder, "CarTaillight", Vector3(0.07, 0.045, 1.50), A + Vector3(-2.215, 0.88, 0.0), taill, Vector3.ZERO, false)
	_cyl(holder, "CarEye", 0.13, 0.16, 0.13, A + Vector3(0.55, 1.71, 0.0), dark_trim, Vector3.ZERO, 16, false)
	if kind == &"police":
		var red_l: Material = Visuals.col(Color(0.9, 0.12, 0.12), 0.1, 0.3, Color(1.0, 0.14, 0.14), 3.2)
		var blue_l: Material = Visuals.col(Color(0.12, 0.3, 0.95), 0.1, 0.3, Color(0.2, 0.4, 1.0), 3.2)
		_box(holder, "PoliceLightBarBase", Vector3(0.28, 0.07, 1.05), A + Vector3(-0.32, 1.72, 0.0), dark_trim, Vector3.ZERO, false)
		_box(holder, "PoliceLightBarRed", Vector3(0.24, 0.13, 0.44), A + Vector3(-0.32, 1.80, -0.25), red_l, Vector3.ZERO, false)
		_box(holder, "PoliceLightBarBlue", Vector3(0.24, 0.13, 0.44), A + Vector3(-0.32, 1.80, 0.25), blue_l, Vector3.ZERO, false)
		for by in [0.42, 0.62]:
			_cyl(holder, "PolicePushBar", 0.025, 0.025, 0.9, A + Vector3(2.34, by, 0.0), dark_trim, Vector3(PI * 0.5, 0.0, 0.0), 8, false)
		for bz in [-0.3, 0.3]:
			_box(holder, "PolicePushPost", Vector3(0.05, 0.36, 0.05), A + Vector3(2.31, 0.5, bz), dark_trim, Vector3.ZERO, false)
	elif kind == &"taxi":
		_box(holder, "TaxiSign", Vector3(0.34, 0.16, 0.62), A + Vector3(-0.25, 1.76, 0.0), Visuals.col(Color(1.0, 0.92, 0.6), 0.1, 0.4, Color(1.0, 0.88, 0.5), 1.2), Vector3.ZERO, false)


# ===========================================================================
# Quarantine perimeter: barriers, chain-link fences, checkpoint gate, tape
# ===========================================================================

func _build_quarantine_perimeter() -> void:
	var root := Node3D.new()
	root.name = "QuarantinePerimeter"
	add_child(root)

	var barrier_body_xf: Array = []
	var barrier_stripe_xf: Array = []
	var fence_xf: Array = []
	var post_xf: Array = []
	var tape_xf: Array = []
	var cone_xf: Array = []
	var cone_base_xf: Array = []

	# --- Collision shell (flush with barrier / fence inner faces) -----------
	_static_box_body(root, "BoundarySouth", Vector3(86.0, BOUND_HEIGHT, 1.2), Vector3(0.0, BOUND_HEIGHT * 0.5, BOUND_S + 0.6))
	_static_box_body(root, "BoundaryNorth", Vector3(86.0, BOUND_HEIGHT, 1.2), Vector3(0.0, BOUND_HEIGHT * 0.5, BOUND_N - 0.6))
	_static_box_body(root, "BoundaryWest", Vector3(1.2, BOUND_HEIGHT, 78.0), Vector3(-BOUND_X - 0.6, BOUND_HEIGHT * 0.5, 3.75))
	_static_box_body(root, "BoundaryEast", Vector3(1.2, BOUND_HEIGHT, 78.0), Vector3(BOUND_X + 0.6, BOUND_HEIGHT * 0.5, 3.75))

	# --- Barrier + fence runs (exact-fit panels) ---------------------------
	# South line at z = 42.2, gate gap x in [-4.25, 4.25].
	var z_s: float = 42.2
	var z_n: float = -34.2
	var x_w: float = -42.2
	var x_e: float = 42.2
	_collect_barrier_run(barrier_body_xf, barrier_stripe_xf, fence_xf, post_xf, Vector3(-23.0, 0.0, z_s), Vector3(-4.35, 0.0, z_s), true)
	_collect_barrier_run(barrier_body_xf, barrier_stripe_xf, fence_xf, post_xf, Vector3(4.35, 0.0, z_s), Vector3(23.0, 0.0, z_s), true)
	_collect_barrier_run(barrier_body_xf, barrier_stripe_xf, fence_xf, post_xf, Vector3(-23.0, 0.0, z_n), Vector3(23.0, 0.0, z_n), true)
	_collect_barrier_run(barrier_body_xf, barrier_stripe_xf, fence_xf, post_xf, Vector3(x_w, 0.0, -15.0), Vector3(x_w, 0.0, 1.0), true)
	_collect_barrier_run(barrier_body_xf, barrier_stripe_xf, fence_xf, post_xf, Vector3(x_w, 0.0, 15.0), Vector3(x_w, 0.0, 22.0), true)
	_collect_barrier_run(barrier_body_xf, barrier_stripe_xf, fence_xf, post_xf, Vector3(x_e, 0.0, -15.0), Vector3(x_e, 0.0, 1.0), true)
	_collect_barrier_run(barrier_body_xf, barrier_stripe_xf, fence_xf, post_xf, Vector3(x_e, 0.0, 15.0), Vector3(x_e, 0.0, 22.0), true)

	# Barrier multimeshes.
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(2.4, 0.95, 0.5)
	b_mesh.material = Real.solid("concrete_wall_008", Color(0.86, 0.93, 1.0), 2.0)
	_multimesh(root, "JerseyBarriers", b_mesh, barrier_body_xf, true)
	var s_mesh := BoxMesh.new()
	s_mesh.size = Vector3(2.4, 0.17, 0.535)
	s_mesh.material = Visuals.col(Color(0.96, 0.42, 0.07), 0.05, 0.62, Color(0.96, 0.42, 0.07), 0.12)
	_multimesh(root, "JerseyBarrierStripes", s_mesh, barrier_stripe_xf, false)
	# Chain-link fence panels + steel posts.
	var f_mesh := BoxMesh.new()
	f_mesh.size = Vector3(2.4, 3.3, 0.05)
	f_mesh.material = Visuals.fence_material()
	_multimesh(root, "ChainLinkFence", f_mesh, fence_xf, false)
	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3(0.09, 3.55, 0.09)
	p_mesh.material = Visuals.col(Color(0.5, 0.54, 0.6), 0.55, 0.42)
	_multimesh(root, "ChainLinkPosts", p_mesh, post_xf, false)

	# --- Checkpoint gate frame, sign, lowered striped boom arm --------------
	var gate_mat: Material = Visuals.col(Color(0.24, 0.28, 0.34), 0.55, 0.4)
	var gate_dark: Material = Visuals.col(Color(0.1, 0.12, 0.15), 0.5, 0.42)
	var hy: Material = Visuals.col(Color(0.98, 0.76, 0.1), 0.05, 0.58, Color(0.98, 0.76, 0.1), 0.2)
	var hb: Material = Visuals.col(Color(0.055, 0.055, 0.065), 0.3, 0.6)
	for gx in [-4.42, 4.42]:
		_box(root, "GatePost", Vector3(0.5, 5.6, 0.5), Vector3(gx, 2.8, z_s), gate_mat)
		_box(root, "GatePostFoot", Vector3(0.72, 0.5, 0.72), Vector3(gx, 0.25, z_s), gate_dark, Vector3.ZERO, false)
		_box(root, "GatePostCap", Vector3(0.62, 0.22, 0.62), Vector3(gx, 5.68, z_s), gate_dark, Vector3.ZERO, false)
		_box(root, "GatePostGlow", Vector3(0.08, 4.4, 0.08), Vector3(gx - signf(gx) * 0.27, 2.85, z_s + 0.2), hy, Vector3.ZERO, false)
	_box(root, "GateBeam", Vector3(9.4, 0.5, 0.5), Vector3(0.0, 5.3, z_s), gate_mat)
	_box(root, "GateBeamGlow", Vector3(8.4, 0.08, 0.08), Vector3(0.0, 5.08, z_s + 0.24), hy, Vector3.ZERO, false)
	# Sign board + lettering facing into the block (-Z).
	_box(root, "GateSignBoard", Vector3(6.6, 1.0, 0.16), Vector3(0.0, 5.96, z_s), gate_dark)
	_box(root, "GateSignTrimTop", Vector3(6.6, 0.07, 0.18), Vector3(0.0, 6.46, z_s + 0.01), hy, Vector3.ZERO, false)
	_box(root, "GateSignTrimBottom", Vector3(6.6, 0.07, 0.18), Vector3(0.0, 5.46, z_s + 0.01), hy, Vector3.ZERO, false)
	_label(root, "GateSignText", "CITY EXIT  //  GATE 04", Vector3(0.0, 5.96, z_s - 0.1), PI, 0.0064, Color(1.0, 0.82, 0.36, 1.0), 64)
	# Boom arm lowered across the gate (segmented hazard stripes).
	_box(root, "BoomPivotHousing", Vector3(0.5, 0.72, 0.46), Vector3(4.42, 1.12, z_s - 0.18), gate_dark)
	for seg in 6:
		var seg_w: float = 8.1 / 6.0
		var seg_x: float = -4.05 + (float(seg) + 0.5) * seg_w
		_box(root, "BoomArm%d" % seg, Vector3(seg_w + 0.01, 0.17, 0.15), Vector3(seg_x, 1.14, z_s - 0.18), hy if seg % 2 == 0 else hb, Vector3.ZERO, true)
	_box(root, "BoomRest", Vector3(0.4, 0.95, 0.36), Vector3(-4.42, 0.48, z_s - 0.18), gate_dark, Vector3.ZERO, false)

	# --- Police tape strips in front of the south / north / flank fences ---
	var tape_mesh_pts: Array = []
	tape_mesh_pts.append([Vector3(-22.6, 1.07, z_s - 0.3), Vector3(-4.6, 1.07, z_s - 0.3), 18.0])
	tape_mesh_pts.append([Vector3(-22.6, 1.24, z_s - 0.3), Vector3(-4.6, 1.24, z_s - 0.3), 18.0])
	tape_mesh_pts.append([Vector3(4.6, 1.07, z_s - 0.3), Vector3(22.6, 1.07, z_s - 0.3), 18.0])
	tape_mesh_pts.append([Vector3(4.6, 1.24, z_s - 0.3), Vector3(22.6, 1.24, z_s - 0.3), 18.0])
	tape_mesh_pts.append([Vector3(-22.6, 1.09, z_n + 0.3), Vector3(22.6, 1.09, z_n + 0.3), 45.2])
	tape_mesh_pts.append([Vector3(x_w + 0.3, 1.09, -14.6), Vector3(x_w + 0.3, 1.09, 0.6), 15.2])
	tape_mesh_pts.append([Vector3(x_e - 0.3, 1.09, -14.6), Vector3(x_e - 0.3, 1.09, 0.6), 15.2])
	for tp in tape_mesh_pts:
		var a: Vector3 = tp[0] as Vector3
		var b: Vector3 = tp[1] as Vector3
		var ln: float = float(tp[2])
		var mid: Vector3 = (a + b) * 0.5
		var yaw: float = PI * 0.5 if absf(b.x - a.x) < 0.01 else 0.0
		_box(root, "PoliceTape", Vector3(ln, 0.085, 0.022), mid, Visuals.col(Color(0.98, 0.82, 0.12), 0.05, 0.55, Color(0.98, 0.82, 0.12), 0.3), Vector3(0.0, yaw, 0.0), false)
	# Tape ribbons around the checkpoint gate posts / tent corner.
	_box(root, "PoliceTapeGateA", Vector3(8.2, 0.08, 0.02), Vector3(0.0, 2.25, z_s + 0.3), Visuals.col(Color(0.98, 0.82, 0.12), 0.05, 0.55, Color(0.98, 0.82, 0.12), 0.3), Vector3.ZERO, false)
	_box(root, "PoliceTapeGateB", Vector3(8.2, 0.08, 0.02), Vector3(0.0, 2.45, z_s + 0.3), Visuals.col(Color(0.98, 0.82, 0.12), 0.05, 0.55, Color(0.98, 0.82, 0.12), 0.3), Vector3.ZERO, false)

	# --- Signage on the north fence + flank fences --------------------------
	_box(root, "NorthSignBoard", Vector3(6.8, 1.05, 0.14), Vector3(0.0, 4.9, z_n + 0.05), gate_dark)
	_label(root, "NorthSignText", "SUBSTATION  //  NO ENTRY", Vector3(0.0, 4.9, z_n + 0.14), 0.0, 0.0067, Color(1.0, 0.8, 0.34, 1.0), 64)
	_box(root, "WestSignBoard", Vector3(0.14, 1.0, 5.6), Vector3(x_w + 0.05, 4.9, -7.0), gate_dark)
	_label(root, "WestSignText", "ROAD CLOSED", Vector3(x_w + 0.14, 4.9, -7.0), PI * 0.5, 0.0082, Color(1.0, 0.8, 0.34, 1.0), 64)
	_box(root, "EastSignBoard", Vector3(0.14, 1.0, 5.6), Vector3(x_e - 0.05, 4.9, -7.0), gate_dark)
	_label(root, "EastSignText", "NO ENTRY", Vector3(x_e - 0.14, 4.9, -7.0), -PI * 0.5, 0.0082, Color(1.0, 0.8, 0.34, 1.0), 64)

	# --- Checkpoint guard booth (solid cover) -------------------------------
	_add_booth(root, "CheckpointBooth", Vector3(8.4, 0.02, 40.3))

	# --- Traffic cones (non-colliding dressing) -----------------------------
	var cone_positions: Array = [
		Vector3(-27.7, 0.0, 12.2), Vector3(-26.7, 0.0, 13.7), Vector3(-23.6, 0.0, 13.9), Vector3(-22.6, 0.0, 12.1), Vector3(-27.9, 0.0, 14.6), Vector3(-22.0, 0.0, 14.5),
		Vector3(22.1, 0.0, 2.2), Vector3(26.9, 0.0, 2.3), Vector3(26.7, 0.0, 4.9), Vector3(22.2, 0.0, 4.9), Vector3(21.4, 0.0, 3.4), Vector3(27.6, 0.0, 3.6),
		Vector3(-5.9, 0.0, 41.1), Vector3(5.9, 0.0, 41.1), Vector3(-6.4, 0.0, 0.2), Vector3(6.4, 0.0, 0.2),
		Vector3(-46.0, 0.0, 46.0), Vector3(46.0, 0.0, -36.5), Vector3(-20.0, 0.0, 44.4), Vector3(20.0, 0.0, 44.4),
	]
	for cp in cone_positions:
		var p: Vector3 = cp as Vector3
		cone_xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.33, 0.0)))
		cone_base_xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.035, 0.0)))
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.035
	cone_mesh.bottom_radius = 0.23
	cone_mesh.height = 0.62
	cone_mesh.radial_segments = 10
	cone_mesh.rings = 1
	cone_mesh.material = Visuals.col(Color(1.0, 0.38, 0.06), 0.05, 0.6, Color(1.0, 0.38, 0.06), 0.14)
	_multimesh(root, "TrafficCones", cone_mesh, cone_xf, false)
	var cone_base_mesh := BoxMesh.new()
	cone_base_mesh.size = Vector3(0.38, 0.05, 0.38)
	cone_base_mesh.material = Visuals.col(Color(0.07, 0.07, 0.08), 0.1, 0.8)
	_multimesh(root, "TrafficConeBases", cone_base_mesh, cone_base_xf, false)


## Lays out a barrier row from a to b (ground points): concrete jersey
## barriers + orange top stripe + (optionally) chain-link fence panels with
## steel posts on top of them. Panels are scaled along the run to fit exactly.
func _collect_barrier_run(barrier_body_xf: Array, barrier_stripe_xf: Array, fence_xf: Array, post_xf: Array, a: Vector3, b: Vector3, with_fence: bool) -> void:
	var flat_a := Vector3(a.x, 0.0, a.z)
	var flat_b := Vector3(b.x, 0.0, b.z)
	var delta: Vector3 = flat_b - flat_a
	var length: float = delta.length()
	if length < 0.5:
		return
	var dir: Vector3 = delta / length
	var n: int = maxi(1, int(round(length / 2.45)))
	var step: float = length / float(n)
	var yaw: float = atan2(-dir.z, dir.x)
	var basis_rot := Basis(Vector3.UP, yaw)
	for i in n:
		var c: Vector3 = flat_a + dir * ((float(i) + 0.5) * step)
		var sx: float = (step / 2.4) * 0.975
		barrier_body_xf.append(Transform3D(basis_rot.scaled(Vector3(sx, 1.0, 1.0)), c + Vector3(0.0, 0.475, 0.0)))
		barrier_stripe_xf.append(Transform3D(basis_rot.scaled(Vector3(sx, 1.0, 1.0)), c + Vector3(0.0, 0.855, 0.0)))
		if with_fence:
			fence_xf.append(Transform3D(basis_rot.scaled(Vector3(sx, 1.0, 1.0)), c + Vector3(0.0, 2.6, 0.0)))
		post_xf.append(Transform3D(Basis.IDENTITY, c + dir * (step * 0.5) + Vector3(0.0, 2.72, 0.0)))


func _add_booth(parent: Node3D, node_name: String, pos: Vector3) -> void:
	var body := _static_box_body(parent, node_name, Vector3(2.3, 2.7, 2.0), pos + Vector3(0.0, 2.7 * 0.5, 0.0))
	body.set_meta(&"kind", &"booth")
	var wall: Material = Visuals.col(Color(0.82, 0.86, 0.9), 0.2, 0.55)
	var trim: Material = Visuals.col(Color(0.14, 0.2, 0.32), 0.4, 0.45)
	var glass: Material = Visuals.col(Color(0.08, 0.12, 0.18), 0.7, 0.14)
	var glow: Material = Visuals.col(Color(1.0, 0.86, 0.6), 0.1, 0.4, Color(1.0, 0.82, 0.52), 1.4)
	var y0: float = -1.35
	_box(body, "BoothBody", Vector3(2.25, 2.6, 1.95), Vector3(0.0, y0 + 1.32, 0.0), wall)
	_box(body, "BoothBaseBand", Vector3(2.32, 0.55, 2.02), Vector3(0.0, y0 + 0.3, 0.0), trim, Vector3.ZERO, false)
	_box(body, "BoothRoof", Vector3(2.75, 0.2, 2.45), Vector3(0.0, y0 + 2.72, 0.0), trim)
	_box(body, "BoothRoofLip", Vector3(2.3, 0.1, 0.1), Vector3(0.0, y0 + 2.58, -1.26), glow, Vector3.ZERO, false)
	# Windows on the plaza-facing side (-Z) and both flanks.
	_box(body, "BoothWindowFront", Vector3(1.72, 0.95, 0.06), Vector3(0.0, y0 + 1.72, -1.0), glass, Vector3.ZERO, false)
	_box(body, "BoothWindowSideW", Vector3(0.06, 0.95, 1.25), Vector3(-1.15, y0 + 1.72, 0.0), glass, Vector3.ZERO, false)
	_box(body, "BoothWindowSideE", Vector3(0.06, 0.95, 1.25), Vector3(1.15, y0 + 1.72, 0.0), glass, Vector3.ZERO, false)
	_box(body, "BoothSillFront", Vector3(1.9, 0.08, 0.16), Vector3(0.0, y0 + 1.22, -1.06), trim, Vector3.ZERO, false)
	_box(body, "BoothDoor", Vector3(0.82, 1.85, 0.07), Vector3(0.45, y0 + 0.92, 1.0), trim, Vector3.ZERO, false)
	_box(body, "BoothDoorGlass", Vector3(0.56, 0.8, 0.05), Vector3(0.45, y0 + 1.45, 1.035), glass, Vector3.ZERO, false)
	_box(body, "BoothAC", Vector3(0.9, 0.5, 0.7), Vector3(-0.55, y0 + 3.05, 0.35), Visuals.col(Color(0.55, 0.58, 0.62), 0.4, 0.5), Vector3.ZERO, false)
	_label(body, "BoothLabel", "CHECKPOINT 04", Vector3(0.0, y0 + 2.37, -1.005), PI, 0.0052, Color(0.92, 0.96, 1.0, 1.0), 48)


# ===========================================================================
# Pedestrians + looping downtown routes + panic plan
# ===========================================================================

func _build_humans() -> void:
	var root := Node3D.new()
	root.name = "Pedestrians"
	add_child(root)
	# Nobody is here for nothing: they are talking, or they are on their way somewhere.
	var idx: int = 0
	for g: Array in [[Vector2(-5.0, 25.0), 2], [Vector2(4.6, 28.6), 3], [Vector2(-12.3, 33.0), 2], [Vector2(5.4, 0.2), 2], [Vector2(-6.2, 0.0), 2]]:
		var c: Vector2 = g[0]
		var them: Array = []
		for k in int(g[1]):
			var a: float = TAU * float(k) / float(g[1]) + c.x
			var at: Vector2 = c + Vector2(sin(a), cos(a)) * (0.52 if int(g[1]) == 2 else 0.68)
			if c == DATE:
				at = c + Vector2(0.42 - 0.84 * float(k), 0.0) # him, her
			them.append(_person(root, idx, PackedVector2Array([at]), 1.2, 0))
			idx += 1
		for h: Node3D in them:
			h.call(&"chat", them, c)
			h.call(&"feel", &"calm", &"warm" if int(h.get(&"human_index")) % 3 else &"")
		_groups.append(them)
	for k in 2:
		for i in 2:
			(_groups[k][i] as Node3D).call(&"face", [&"cm", &"cw"][i])
	# And some are on their own, which these days means on the phone.
	for w: Array in [[Vector2(8.4, 32.6), Vector2(8.0, 40.0), &"text"], [Vector2(-9.2, 28.4), Vector2(-4.0, 24.0), &"phone"], [Vector2(11.0, 2.4), Vector2(0.0, 6.0), &"text"], [Vector2(-13.6, 5.6), Vector2(-6.0, 9.0), &"wait"]]:
		var h: Node3D = _person(root, idx, PackedVector2Array([w[0]]), 1.2, 0)
		h.call(&"chat", [], w[1])
		h.call(&"clip", w[2], 0.0)
		if w[2] != &"wait":
			h.call(&"carry")
		idx += 1
	# In at one end of the street and out at the other, at the pace of people who do it every day.
	for w: Array in [
			[_corner(16.4, 16.4), 1.42, 0.10], [_corner(17.0, 16.9), 1.30, 0.55], # on the pavement, not down the middle of a lane
			[_corner(4.7, -4.6, -1.0), 1.46, 0.30], [_corner(5.2, -5.1, -1.0), 1.34, 0.75],
			[[Vector2(-17.4, -30.0), Vector2(-17.4, 1.6), Vector2(-20.6, 17.0), Vector2(-20.6, 39.0)], 1.38, 0.2],
			[[Vector2(20.6, 39.0), Vector2(20.6, 17.0), Vector2(17.4, 1.6), Vector2(17.4, -30.0)], 1.36, 0.45]]:
		var pts := PackedVector2Array(w[0])
		var h: Node3D = _person(root, idx, pts, w[1], 0)
		h.set(&"round_trip", true)
		h.set(&"route_index", 1)
		var leg: int = 2 if pts.size() == 6 else 0
		h.set(&"route_index", leg + 1)
		var at: Vector2 = pts[leg].lerp(pts[leg + 1], w[2])
		h.position = Vector3(at.x, h.position.y, at.y)
		idx += 1


## Along the street at `z`, and round the corner of the block at both ends, by way of `side`.
func _corner(z: float, side: float, way: float = 1.0) -> Array:
	var pts: Array = [Vector2(-38.5, side), Vector2(-29.4, side), Vector2(-29.0, z), Vector2(29.0, z), Vector2(29.4, side), Vector2(38.5, side)]
	if way < 0.0:
		pts.reverse()
	return pts


func _person(root: Node3D, idx: int, pts: PackedVector2Array, speed: float, from: int) -> Node3D:
	var human: Node3D = HumanScript.new() as Node3D
	human.name = "Pedestrian%02d" % idx
	root.add_child(human)
	human.set(&"fine", true)
	human.set(&"upright", true)
	# Nobody up here has the face of anybody he knows, and nobody has anybody else's.
	human.call(&"build", idx + 6, pts, speed, from)
	human.set(&"world_origin", CITY_ORIGIN)
	_humans.append(human)
	return human
