extends Node3D


signal replace_main_scene(resource: PackedScene)
signal quit

const PlayerScene: PackedScene = preload("res://player/player.tscn")
const DatacenterScript: Script = preload("res://datacenter/datacenter.gd")
const LegacyPortalScript: Script = preload("res://level/legacy_portal.gd")
const LegacyAtmosphereScript: Script = preload("res://level/legacy_atmosphere.gd")
const StationKeeper = preload("res://level/station_keeper.gd")
## Orb portal in the original station (legacy sector) + the metropolitan
## downtown city world it teleports the SAME player into (see city/city_world.gd).
const LegacyOrbScript: Script = preload("res://city/city_orb.gd")
const CityWorldScript: Script = preload("res://city/city_world.gd")
const RedRobotPath: String = "res://enemies/red_robot/red_robot.tscn"
const HUD_FONT_PATH: String = "res://menu/font/PT_Sans-Web-Bold.ttf"

# Legacy research-station roots. They stay parked (hidden, non-colliding,
# non-processing) in place for the datacenter, then get re-enabled at
# LEGACY_WORLD_OFFSET once the player steps through the unlocked far-wall door.
const LEGACY_STATION_ROOTS: Array[StringName] = [
	&"Lights", &"Core", &"FlyingForklifts", &"LightmapProbes", &"Props", &"Structure",
]
# Auxiliary legacy nodes: also parked instead of freed so the original world
# can be restored intact (VoxelGI, probes, old camera, music/ambience rigs).
const LEGACY_IMMEDIATE_NODES: Array[StringName] = [
	&"Music", &"SoundOutside", &"SoundReactorRoom",
	&"VoxelGI", &"ReflectionProbes", &"GPUParticlesCollisionSDF3D", &"Camera3D",
]
## Relocated far behind the datacenter (hall spans x +-24, z +-70; original
## station spans ~250 m around its center), so nothing overlaps the arena.
const LEGACY_WORLD_OFFSET: Vector3 = Vector3(0.0, 0.0, -420.0)
## Matches datacenter HALL_HALF_LENGTH (far wall interior line z = -70).
const LEGACY_PORTAL_LOCAL_Z: float = -70.0
const LEGACY_TRANSITION_FADE_OUT: float = 0.45
const LEGACY_TRANSITION_FADE_IN: float = 0.55
const LEGACY_TRANSITION_HOLD: float = 0.16
## Orb portal floor point in the original station's coordinates (on the open
## arrival deck next to the legacy spawn overlook, floor y = -1.2, ~6.5 m west
## of the player spawn, verified reachable on foot). LEGACY_WORLD_OFFSET is
## added so it travels with the relocated station.
## The portal sits inside the original reactor core sphere (CoreModel
## Sphere_001, centre local (0, -2.34, 0)); the orb script places its core
## ORB_HEIGHT (1.62 m) above this point. The reactor floor is ~10 m below.
const LEGACY_ORB_LOCAL_FLOOR: Vector3 = Vector3(0.0, -3.96, 0.0)
const LEGACY_REACTOR_FLOOR_DROP: float = 8.45
## Within this horizontal distance the orb "notices" the player: the one-shot
## `orb_city` narration fires and the portal visual surges invitingly.
const LEGACY_ORB_INVITE_RADIUS: float = 18.0
const CITY_TRANSITION_FADE_OUT: float = 0.6
const CITY_TRANSITION_HOLD: float = 0.3
const CITY_TRANSITION_FADE_IN: float = 0.9
## Daylight white-out while jumping into the orb.
const CITY_FADE_COLOR: Color = Color(0.93, 0.96, 1.0, 1.0)

var lightmap_gi: LightmapGI = null
var datacenter: Node3D = null
## Reference to the restored original research-station world root (the Level
## itself owns the relocated legacy roots; see get_legacy_roots()).
var original_world: Node3D = null
var legacy_portal: Node3D = null

var _red_robot_scene: PackedScene = null
var _legacy_cleaned: bool = false
var _datacenter_parked: bool = false
var _legacy_world_active: bool = false
var _legacy_environment: Environment = null
var _legacy_roots: Array[Node3D] = []
var _legacy_immediate_nodes: Array[Node] = []
var _legacy_visibility: Array[Dictionary] = []
var _legacy_collision_state: Array[Dictionary] = []
var _legacy_shape_state: Array[Dictionary] = []
var _legacy_emitter_state: Array[Dictionary] = []
var _legacy_animators: Array[AnimationPlayer] = []
var _legacy_audio_nodes: Array[Node] = []
var _legacy_door_open: bool = false
var _in_legacy_world: bool = false
var _legacy_transitioning: bool = false
var _legacy_fade_tween: Tween = null
var _legacy_transition_deadline_msec: int = 0
var _city_transition_deadline_msec: int = 0
var _ticked_msec: int = 0
var _legacy_exit_queued: bool = false
var _legacy_robots_spawned: bool = false
## Orb portal (legacy sector) + metropolitan city sector state.
var city_world: Node3D = null
var origin: Node3D = null
var legacy_orb: Node3D = null
var _orb_active: bool = false
var _in_city_world: bool = false
var _city_transitioning: bool = false
var _city_fade_tween: Tween = null
var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _legacy_atmosphere: Node3D = null
var _station: StationKeeper = null
var _legacy_robots: Array[Node3D] = []
var _legacy_ui_built: bool = false
var _legacy_hud_layer: CanvasLayer = null
var _legacy_hud_label: Label = null
var _legacy_hud_pips: Array[ColorRect] = []
var _legacy_hud_font: Font = null
var _legacy_hud_refresh: float = 0.0
var _arrival_layer: CanvasLayer = null
var _arrival_root: Control = null
var _arrival_tween: Tween = null

@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var robot_spawn_points: Node3D = $RobotSpawnpoints
@onready var player_spawn_points: Node3D = $PlayerSpawnpoints
@onready var spawned_nodes: Node3D = $SpawnedNodes


const ViewQuality = preload("res://effects_shared/view_quality.gd")
const Cue = preload("res://level/cue.gd")
const Arrival = preload("res://effects_shared/arrival.gd")
static var start_at: String = "" ## from CONTINUE on the menu
static var from_the_top: bool = false ## straight out of the prologue


## Where CONTINUE goes. Nothing else is kept.
func _reached(chapter: int) -> void:
	# A run that only films or tests is nobody's progress.
	if OS.get_environment("ROGUE_BOSS_TEST") != "" or DisplayServer.get_name() == "headless" or OS.get_cmdline_args().has("-s"):
		return
	if Cue.visiting:
		# Looking around, until it is played on into the next place. Never backwards.
		if chapter <= _from or chapter <= int(Settings.config_file.get_value("game", "chapter", 0)):
			return
		Cue.visiting = false
	Settings.config_file.set_value("game", "chapter", chapter)
	Settings.save_settings()


## Out of the game, to whoever is making it, and back in at that chapter. False when there is nobody to go to.
func _december(chapter: int) -> bool:
	if replace_main_scene.get_connections().is_empty() or OS.get_environment("ROGUE_BOSS_TEST") != "":
		return false
	_reached(chapter)
	Engine.time_scale = 1.0
	ViewQuality.detail(get_window(), false)
	var d := load("res://desk/desk.gd") as Script
	d.set(&"part", chapter)
	d.set(&"ending", false)
	d.set(&"next", load("res://level/level.tscn"))
	replace_main_scene.emit(load("res://desk/desk.tscn"))
	return true


func _arrive(host: Node3D, player: Node3D, plan: Array, face: Vector3, title: String, sub: String, black: float) -> void:
	var a: Node3D = Arrival.new()
	host.add_child(a)
	a.connect(&"ended", func() -> void: get_tree().create_timer(2.0).timeout.connect(a.queue_free))
	a.call(&"play", player, plan, face, title, sub, black)


func _walk_in() -> void:
	if not from_the_top:
		return
	from_the_top = false
	var p: Node3D = _get_local_player()
	if p == null:
		return
	# Somebody very small, walking into somewhere very big.
	_arrive(datacenter, p, [
		[Vector3(1.5, 0.5, 53.4), Vector3(0.0, 1.05, 61.5), 40.0, 4.2, Vector3(1.3, 0.6, 52.0), Vector3(0.0, 1.15, 57.0), -0.30],
		[Vector3(0.0, 13.5, 68.5), Vector3(0.0, 2.0, 30.0), 50.0, 4.6, Vector3(0.0, 8.5, 67.0), Vector3(0.0, 5.0, -20.0), -0.30],
		[Vector3(-1.7, 1.2, 54.9), Vector3(0.4, 1.7, 34.4), 50.0, 2.8, Vector3(-1.1, 1.8, 54.4), Vector3(0.0, 2.2, 0.0), 0.0]],
		Vector3(0, 3.0, -52.0), "", "", 1.6)


func _ready() -> void:
	original_world = self
	_create_legacy_atmosphere()
	_prepare_legacy_station()

	# Play the level inside the huge procedural datacenter arena instead of the
	# original research station. The original station stays parked in memory.
	datacenter = DatacenterScript.new()
	datacenter.name = "Datacenter"
	add_child(datacenter)
	_setup_legacy_portal()
	if datacenter.has_signal(&"boss_defeated"):
		datacenter.connect(&"boss_defeated", _on_datacenter_boss_defeated)
	setup_datacenter_scene()
	# Apply render settings to the environment that is actually active (the
	# datacenter's), not the parked research-station environment.
	Settings.apply_graphics_settings(get_window(), world_environment.environment, self)

	if multiplayer.is_server():
		# Server will spawn the red robots (not in the datacenter arena: it has
		# its own giant robot boss that activates when the core is shot).
		if datacenter == null:
			for child in robot_spawn_points.get_children():
				spawn_robot(child)

		# Then spawn already connected players.
		randomize()
		if datacenter != null:
			var spawn_xf: Transform3D = datacenter.get_spawn_transform()
			add_player(1, spawn_xf)
			for id in multiplayer.get_peers():
				add_player(id, spawn_xf)
		else:
			var spawn_points = player_spawn_points.get_children()
			spawn_points.shuffle()
			add_player(1, spawn_points.pop_front())
			for id in multiplayer.get_peers():
				add_player(id, spawn_points.pop_front())

		# Then spawn/despawn players as they connect/disconnect
		multiplayer.peer_connected.connect(add_player)
		multiplayer.peer_disconnected.connect(del_player)

	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			for s: Array in Cue.SCENES:
				if s[3] != "" and s[3] == a.trim_prefix("--scene="):
					start_at = s[2]
					Cue.now = s[3]
	_cue = Cue.now
	Cue.now = ""
	if _cue == "top":
		from_the_top = true
		_cue = ""
	call_deferred(&"_dev_jump_to_city")
	call_deferred(&"_walk_in")
	if _cue != "":
		call_deferred(&"_play_cue")


var _cue: String = ""
var _from: int = 0 ## the chapter it was started in


func _play_cue() -> void:
	var p: Node3D = _get_local_player()
	if p == null:
		return
	var c: Node = Cue.new()
	c.set(&"level", self)
	c.set(&"player", p)
	add_child(c)
	c.call(&"play", _cue)


## Dev launch shortcut: `godot --path . -- --city` skips straight to downtown;
## `-- --orb` (or `--legacy`) skips the datacenter and door and restores the
## original station with the player on the arrival deck facing the orb portal.
func _dev_jump_to_city() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if start_at != "":
		args = PackedStringArray([start_at])
		_from = maxi(["", "--orb", "--city", "--under", "--origin"].find(start_at), 0)
		start_at = ""
	if args.has("--orb") or args.has("--legacy"):
		_dev_jump_to_legacy_orb()
		return
	if args.has("--origin") or args.has("--under"):
		var who: Node3D = _get_local_player()
		if who != null:
			_set_legacy_world_mode(false)
			_park_previous_worlds_for_city()
			_in_city_world = true
			_show_legacy_hud(false)
			_set_datacenter_hud_visible(false)
			_drop_old_worlds.call_deferred()
			if args.has("--under"):
				_enter_under(who)
			else:
				_enter_origin(who)
		return
	if not args.has("--city"):
		return
	if _in_city_world or _city_transitioning:
		return
	var player: Node3D = _get_local_player()
	if player == null:
		return
	_perform_city_teleport(player)


func _dev_jump_to_legacy_orb() -> void:
	if _in_legacy_world or _in_city_world or _legacy_transitioning:
		return
	var player: Node3D = _get_local_player()
	if player == null:
		return
	# Restores the station (parks the datacenter hall, spawns the patrol robots,
	# activates the orb) and places the player on the deck facing the orb.
	_perform_legacy_teleport(player)


func _physics_process(delta: float) -> void:
	# Watchdogs: a killed/stalled fade tween must never leave a transition (or
	# the orb trigger) locked forever.
	var now_msec: int = Time.get_ticks_msec()
	if _legacy_transitioning and _legacy_transition_deadline_msec > 0 and now_msec > _legacy_transition_deadline_msec:
		var stuck_a: Node3D = _get_local_player()
		if not _in_legacy_world:
			_perform_legacy_teleport(stuck_a)
		_finish_legacy_transition()
	if _city_transition_deadline_msec > 0 and now_msec - _ticked_msec > 250:
		_city_transition_deadline_msec += now_msec - _ticked_msec # paused, or loading: that does not count
	_ticked_msec = now_msec
	if _city_transitioning and _city_transition_deadline_msec > 0 and now_msec > _city_transition_deadline_msec:
		var stuck_b: Node3D = _get_local_player()
		if not _in_city_world:
			if _ride != null:
				_ride.call(&"leave")
				_ride = null
				stuck_b.visible = true
			_perform_city_teleport(stuck_b)
		_finish_city_transition()
	if _legacy_transitioning or _city_transitioning:
		return
	if _in_city_world:
		# Downtown is self-contained: the city world (and its encounter) runs
		# itself and the player's own respawn tracker points at the last safe
		# city ground, so falling out never returns to the datacenter.
		return
	if _in_legacy_world:
		# Stay in the original-world sector: falling out respawns at the last
		# safe ground there (or the legacy spawn), never back in the datacenter.
		_legacy_hud_refresh -= delta
		if _legacy_hud_refresh <= 0.0:
			_legacy_hud_refresh = 0.2
			_update_legacy_hud()
		_update_legacy_orb()
		return
	if not is_legacy_door_open():
		return
	if datacenter == null or not datacenter.has_method(&"is_boss_defeated") or not bool(datacenter.call(&"is_boss_defeated")):
		return
	if legacy_portal == null or not is_instance_valid(legacy_portal):
		return
	if not bool(legacy_portal.call(&"is_passable")):
		return
	var player: Node3D = _get_local_player()
	if player == null or _is_player_dead(player):
		return
	if bool(legacy_portal.call(&"is_point_in_trigger", player.global_position)):
		_begin_legacy_transition(player)


# ---------------------------------------------------------------------------
# Legacy original-world parking / restoration
# ---------------------------------------------------------------------------

## Cheap, synchronous neutralization of the original research station. Nothing
## is freed: every node's authored visibility/collision/particle/animation state
## is snapshotted, the roots are shifted to LEGACY_WORLD_OFFSET and parked
## hidden, non-colliding and non-processing for the datacenter phase.
func _prepare_legacy_station() -> void:
	if _legacy_cleaned:
		return
	_legacy_cleaned = true
	_legacy_environment = world_environment.environment

	for node_name in LEGACY_STATION_ROOTS:
		var node: Node = get_node_or_null(NodePath(String(node_name)))
		if node == null:
			continue
		_snapshot_legacy_tree(node)
		if node is Node3D:
			_legacy_roots.append(node as Node3D)
			(node as Node3D).position += LEGACY_WORLD_OFFSET

	for node_name in LEGACY_IMMEDIATE_NODES:
		var node: Node = get_node_or_null(NodePath(String(node_name)))
		if node == null:
			continue
		_snapshot_legacy_tree(node)
		_legacy_immediate_nodes.append(node)
		if node is Node3D:
			(node as Node3D).position += LEGACY_WORLD_OFFSET

	# Arrival FX / fill-light helper travels and parks with the legacy roots.
	if _legacy_atmosphere != null and is_instance_valid(_legacy_atmosphere):
		_snapshot_legacy_tree(_legacy_atmosphere)
		_legacy_roots.append(_legacy_atmosphere)
		_legacy_atmosphere.position += LEGACY_WORLD_OFFSET

	_thin_legacy_lights()
	_apply_legacy_visibility_ranges()
	_apply_legacy_parked_state()


## Performance: the authored original station carries ~14 real-time shadowed
## positional lights (with projectors and volumetric-fog energy), which is very
## expensive on integrated GPUs. Bake-free thinning: drop real-time shadow maps
## and froxel light energy on the legacy light rigs once; VoxelGI + ambient
## carry the look. The player, robots and city keep their own lights.
func _thin_legacy_lights() -> void:
	for root in _legacy_roots:
		if root == null or not is_instance_valid(root) or root == _legacy_atmosphere:
			continue
		for node in root.find_children("*", "Light3D", true, false):
			var light: Light3D = node as Light3D
			if light != null:
				light.shadow_enabled = false
				light.light_volumetric_fog_energy = 0.0
				light.distance_fade_enabled = true
				light.distance_fade_begin = 48.0
				light.distance_fade_length = 18.0


## Performance: the authored station is ~2-3k mesh instances, most of them
## small props. Size-scaled visibility ranges cull clutter that is only a few
## pixels tall (with hysteresis to avoid flicker); large structure is untouched.
func _apply_legacy_visibility_ranges() -> void:
	if OS.get_environment("ROGUE_NO_VR") != "":
		return
	var culled: int = 0
	for root in _legacy_roots:
		if root == null or not is_instance_valid(root) or root == _legacy_atmosphere:
			continue
		for node in root.find_children("*", "GeometryInstance3D", true, false):
			var gi := node as GeometryInstance3D
			if gi == null or gi.visibility_range_end > 0.0:
				continue
			var sz: float = (gi.global_transform.basis * gi.get_aabb().size).length()
			var end: float = 0.0
			if sz < 0.6:
				end = 22.0
			elif sz < 1.5:
				end = 38.0
			elif sz < 3.5:
				end = 60.0
			elif sz < 8.0:
				end = 95.0
			if end > 0.0:
				gi.visibility_range_end = end
				gi.visibility_range_end_margin = end * 0.12
				culled += 1
	print("Level: legacy visibility ranges on %d meshes" % culled)


func _snapshot_legacy_tree(node: Node) -> void:
	if node is Node3D:
		_legacy_visibility.append({"node": node, "visible": (node as Node3D).visible})
	if node is CollisionObject3D:
		var body := node as CollisionObject3D
		_legacy_collision_state.append({"node": body, "layer": body.collision_layer, "mask": body.collision_mask})
	if node is CollisionShape3D:
		_legacy_shape_state.append({"node": node, "disabled": (node as CollisionShape3D).disabled})
	elif node is CollisionPolygon3D:
		_legacy_shape_state.append({"node": node, "disabled": (node as CollisionPolygon3D).disabled})
	if node is CPUParticles3D:
		_legacy_emitter_state.append({"node": node, "emitting": (node as CPUParticles3D).emitting})
	elif node is GPUParticles3D:
		_legacy_emitter_state.append({"node": node, "emitting": (node as GPUParticles3D).emitting})
	if node is AnimationPlayer:
		_legacy_animators.append(node as AnimationPlayer)
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		_legacy_audio_nodes.append(node)
	for child in node.get_children():
		_snapshot_legacy_tree(child)


func _stop_legacy_audio(node: Node) -> void:
	if node is AudioStreamPlayer:
		(node as AudioStreamPlayer).stop()
	elif node is AudioStreamPlayer3D:
		(node as AudioStreamPlayer3D).stop()


func _apply_legacy_parked_state() -> void:
	for node in _legacy_roots:
		if not is_instance_valid(node):
			continue
		node.process_mode = Node.PROCESS_MODE_DISABLED
		node.visible = false
	for entry in _legacy_visibility:
		var n: Node3D = entry["node"] as Node3D
		if is_instance_valid(n):
			n.visible = false
	for entry in _legacy_collision_state:
		var body: CollisionObject3D = entry["node"] as CollisionObject3D
		if is_instance_valid(body):
			body.collision_layer = 0
			body.collision_mask = 0
	for entry in _legacy_shape_state:
		var shape_node: Node = entry["node"] as Node
		if not is_instance_valid(shape_node):
			continue
		if shape_node is CollisionShape3D:
			(shape_node as CollisionShape3D).disabled = true
		elif shape_node is CollisionPolygon3D:
			(shape_node as CollisionPolygon3D).disabled = true
	for entry in _legacy_emitter_state:
		var emitter: Node = entry["node"] as Node
		if emitter is CPUParticles3D:
			(emitter as CPUParticles3D).emitting = false
			emitter.set_process(false)
		elif emitter is GPUParticles3D:
			(emitter as GPUParticles3D).emitting = false
			emitter.set_process(false)
	for anim in _legacy_animators:
		if is_instance_valid(anim):
			anim.stop()
	for audio_node in _legacy_audio_nodes:
		if is_instance_valid(audio_node):
			_stop_legacy_audio(audio_node)
	for node in _legacy_immediate_nodes:
		if not is_instance_valid(node):
			continue
		node.process_mode = Node.PROCESS_MODE_DISABLED
		if node is Camera3D:
			(node as Camera3D).current = false
	# Datacenter mode must not evaluate the old GI probes.
	var voxel := _find_legacy_node(&"VoxelGI")
	if voxel is VoxelGI:
		(voxel as VoxelGI).visible = false
	var probes := _find_legacy_node(&"ReflectionProbes")
	if probes is Node3D:
		(probes as Node3D).visible = false


func _apply_legacy_active_state() -> void:
	if _legacy_environment == null:
		_legacy_environment = world_environment.environment
	for node in _legacy_roots:
		if not is_instance_valid(node):
			continue
		node.process_mode = Node.PROCESS_MODE_INHERIT
	for entry in _legacy_visibility:
		var n: Node3D = entry["node"] as Node3D
		if is_instance_valid(n):
			n.visible = bool(entry["visible"])
	for entry in _legacy_collision_state:
		var body: CollisionObject3D = entry["node"] as CollisionObject3D
		if is_instance_valid(body):
			body.collision_layer = int(entry["layer"])
			body.collision_mask = int(entry["mask"])
	for entry in _legacy_shape_state:
		var shape_node: Node = entry["node"] as Node
		if not is_instance_valid(shape_node):
			continue
		if shape_node is CollisionShape3D:
			(shape_node as CollisionShape3D).disabled = bool(entry["disabled"])
		elif shape_node is CollisionPolygon3D:
			(shape_node as CollisionPolygon3D).disabled = bool(entry["disabled"])
	for entry in _legacy_emitter_state:
		var emitter: Node = entry["node"] as Node
		if not is_instance_valid(emitter):
			continue
		var emit: bool = bool(entry["emitting"])
		if emitter is CPUParticles3D:
			emitter.set_process(true)
			(emitter as CPUParticles3D).emitting = emit
		elif emitter is GPUParticles3D:
			emitter.set_process(true)
			(emitter as GPUParticles3D).emitting = emit
	for anim in _legacy_animators:
		if not is_instance_valid(anim):
			continue
		var auto_name: StringName = anim.autoplay
		if auto_name != &"" and anim.has_animation(auto_name) and not anim.is_playing():
			anim.play(auto_name)
	for audio_node in _legacy_audio_nodes:
		if is_instance_valid(audio_node):
			_stop_legacy_audio(audio_node)
	for node in _legacy_immediate_nodes:
		if not is_instance_valid(node):
			continue
		# Keep Music/Sound* camera/process nodes dormant; restore only the GI
		# helper visibility (Camera3D must never steal the player's view).
		if node is Camera3D:
			(node as Camera3D).current = false
	_apply_legacy_gi_visibility()


func _apply_legacy_gi_visibility() -> void:
	var voxel := _find_legacy_node(&"VoxelGI")
	if not (voxel is VoxelGI):
		return
	var gi_type: int = int(Settings.config_file.get_value("rendering", "gi_type", Settings.GIType.VOXEL_GI))
	var gi_quality: int = int(Settings.config_file.get_value("rendering", "gi_quality", Settings.GIQuality.LOW))
	# It costs more than the rest of the station put together, so only at High.
	# StationKeeper's fill lights and ambient stand in for it otherwise.
	# Six reflection probes cost 3 ms and, without bounce light, only smear old
	# orange light over the steel.
	var probes := _find_legacy_node(&"ReflectionProbes")
	if probes is Node3D:
		(probes as Node3D).visible = gi_quality == Settings.GIQuality.HIGH
	var use_voxel: bool = gi_type == Settings.GIType.VOXEL_GI and gi_quality == Settings.GIQuality.HIGH
	(voxel as VoxelGI).visible = use_voxel
	# Match the renderer's VoxelGI quality to the setting (it otherwise stays at
	# the engine default High and ignores the configured Low quality).
	if use_voxel:
		if gi_quality == Settings.GIQuality.HIGH:
			RenderingServer.voxel_gi_set_quality(RenderingServer.VOXEL_GI_QUALITY_HIGH)
		else:
			RenderingServer.voxel_gi_set_quality(RenderingServer.VOXEL_GI_QUALITY_LOW)
	if _legacy_environment != null:
		_legacy_environment.sdfgi_enabled = gi_type == Settings.GIType.SDFGI and gi_quality != Settings.GIQuality.DISABLED


func _find_legacy_node(node_name: StringName) -> Node:
	for node in _legacy_roots:
		if is_instance_valid(node):
			var found: Node = node.find_child(String(node_name), true, false)
			if found != null:
				return found
	for node in _legacy_immediate_nodes:
		if is_instance_valid(node) and node.name == node_name:
			return node
	return get_node_or_null(NodePath(String(node_name)))


# ---------------------------------------------------------------------------
# Portal setup, boss-defeat hook and world transition
# ---------------------------------------------------------------------------

func _setup_legacy_portal() -> void:
	if datacenter == null:
		return
	legacy_portal = LegacyPortalScript.new()
	legacy_portal.name = "LegacyPortal"
	datacenter.add_child(legacy_portal)
	legacy_portal.position = Vector3(0.0, 0.0, LEGACY_PORTAL_LOCAL_Z)


func _on_datacenter_boss_defeated() -> void:
	if _legacy_door_open:
		return
	_legacy_door_open = true
	if legacy_portal != null and is_instance_valid(legacy_portal) and legacy_portal.has_method(&"open_door"):
		legacy_portal.call(&"open_door")
	_play_portal_sfx(&"collapse", -2.0, 0.86)
	_play_portal_sfx(&"core_destroy", -4.0, 0.72)


func _play_portal_sfx(sfx_name: StringName, volume_db: float, pitch: float) -> void:
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null and ga.has_method(&"play_sfx"):
		ga.call(&"play_sfx", sfx_name, volume_db, pitch)


func _ensure_legacy_fade_overlay() -> void:
	if _fade_layer != null and is_instance_valid(_fade_layer):
		return
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "LegacyPortalFade"
	_fade_layer.layer = 126
	_fade_layer.visible = false
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = Color(0.004, 0.008, 0.014, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _begin_legacy_transition(player: Node3D) -> void:
	if _legacy_transitioning or player == null or not is_instance_valid(player):
		return
	_legacy_transitioning = true
	_legacy_transition_deadline_msec = Time.get_ticks_msec() + 4000
	_ensure_legacy_fade_overlay()
	_fade_rect.color = Color(0.004, 0.008, 0.014, 0.0)
	_fade_layer.visible = true
	_play_portal_sfx(&"whoosh", -4.0, 0.9)
	_legacy_fade_tween = create_tween()
	var tw: Tween = _legacy_fade_tween
	tw.tween_property(_fade_rect, ^"color:a", 1.0, LEGACY_TRANSITION_FADE_OUT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if _december(1):
			tw.kill()
		else:
			_perform_legacy_teleport(player))
	tw.tween_interval(LEGACY_TRANSITION_HOLD)
	tw.tween_property(_fade_rect, ^"color:a", 0.0, LEGACY_TRANSITION_FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_finish_legacy_transition)


const STATION_SHOTS: Array = [
	[Vector3(20.6, -3.0, 6.3), Vector3(0, -5.6, 0), 66.0, 3.8, Vector3(17.6, -2.7, 5.4), Vector3(0, -4.4, 0), 0.0],
	[Vector3(84, -3.5, 26), Vector3(50, -5, 15), 50.0, 3.4, Vector3(80, -3.6, 24.4), Vector3(48, -4.6, 14.4), 0.0],
	[Vector3(60.5, -0.5, 74.5), Vector3(64.8, 0.0, 78.7), 40.0, 3.8, Vector3(61.4, -0.3, 74.9), Vector3(64.8, 0.0, 78.7), 0.0]]


## The harness times its own runs; it asks for these when it wants them.
func _testing() -> bool:
	return OS.get_environment("ROGUE_BOSS_TEST") != "" and OS.get_environment("ROGUE_ARRIVE") == ""


func _perform_legacy_teleport(player: Node3D) -> void:
	# Switch world state first so the original station is already restored and
	# lit on the very frame the player lands (fully hidden by the black fade).
	_set_legacy_world_mode(true)
	print("Level: original station restored; orb at %s active=%s" % [str(get_legacy_orb_floor_position()), str(_orb_active)])
	if player == null or not is_instance_valid(player):
		return
	var spawn_xf: Transform3D = get_legacy_world_spawn_transform()
	# Land facing the orb portal on the open deck beside the spawn overlook so
	# the next objective is immediately visible (the glowing orb + beacon).
	# Facing convention: the player / camera rig looks along local +Z.
	if legacy_orb != null and is_instance_valid(legacy_orb):
		var to_orb: Vector3 = get_legacy_orb_floor_position() - spawn_xf.origin
		to_orb.y = 0.0
		if to_orb.length_squared() > 0.25:
			spawn_xf.basis = Basis(Vector3.UP, atan2(to_orb.x, to_orb.z))
	if player is Node3D:
		player.global_transform = spawn_xf
	if player.is_inside_tree() and player.has_method(&"set_respawn_position"):
		player.call(&"set_respawn_position", spawn_xf.origin)
	elif player.is_inside_tree() and player.get(&"initial_position") != null:
		player.set(&"initial_position", spawn_xf.origin)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	var knock: Variant = player.get(&"_knockback_velocity")
	if knock is Vector3:
		player.set(&"_knockback_velocity", Vector3.ZERO)
	if player.has_method(&"reset_physics_interpolation"):
		player.call(&"reset_physics_interpolation")
	if player.has_method(&"add_camera_shake_trauma"):
		player.call(&"add_camera_shake_trauma", 0.2)
	_station.start(player)
	player.call(&"set_edge", 0.10)
	_reached(1)
	if not _testing() and _cue == "":
		_arrive(_station, player, STATION_SHOTS, Vector3(52.0, -2.0, 63.0), "THE STATION", "EVERYTHING HERE USED TO HELP", 0.0)
	# Landing FX + sector title card timed with the fade-in.
	if _legacy_atmosphere != null and is_instance_valid(_legacy_atmosphere):
		var exclude: Array = []
		if player is CollisionObject3D:
			exclude.append((player as CollisionObject3D).get_rid())
		_legacy_atmosphere.call(&"trigger_arrival", exclude)
	_play_arrival_card()


func _finish_legacy_transition() -> void:
	if _fade_layer != null and is_instance_valid(_fade_layer):
		_fade_layer.visible = false
	_legacy_transitioning = false
	_legacy_transition_deadline_msec = 0


func _set_legacy_world_mode(enter: bool) -> void:
	if enter:
		_apply_legacy_active_state()
		_legacy_world_active = true
		_in_legacy_world = true
		_legacy_exit_queued = false
		# The datacenter hall is never revisited once the player steps through
		# the post-boss door: park its world, HUD, overclock post layer and air
		# motes so only the restored original station renders and ticks.
		_park_datacenter_hall()
		# Performance: the station's imported meshes carry auto-LODs; a coarser
		# threshold cuts ~25% of triangles with no visible change at 1080p.
		ViewQuality.detail(get_window(), true)
		if _legacy_environment != null:
			# Authored legacy environment has volumetric fog + SSAO baked on:
			# apply the player's (GPU-tuned) graphics settings to it as well.
			Settings.apply_environment_graphics_settings(_legacy_environment)
			world_environment.environment = _legacy_environment
		_ensure_legacy_ui()
		_set_datacenter_hud_visible(false)
		_show_legacy_hud(true)
		if _legacy_atmosphere != null and is_instance_valid(_legacy_atmosphere):
			_legacy_atmosphere.call(&"activate")
		# The orb portal only exists while the original station is live (after
		# the boss defeat door), never during the datacenter phase.
		_setup_legacy_orb()
		if legacy_orb != null and is_instance_valid(legacy_orb):
			legacy_orb.call(&"activate")
			_orb_active = true
		_spawn_legacy_robots()
		if _station == null:
			_station = StationKeeper.new()
			_station.name = "StationKeeper"
			_station.position = LEGACY_WORLD_OFFSET
			add_child(_station)
			_station.setup(_legacy_environment)
		_update_legacy_hud()
	else:
		_in_legacy_world = false
		_legacy_exit_queued = false
		ViewQuality.detail(get_window(), false)
		_apply_legacy_parked_state()
		_legacy_world_active = false
		if _station != null:
			_station.stop()
		if not _datacenter_parked:
			_set_datacenter_hud_visible(true)
		_show_legacy_hud(false)
		if _legacy_atmosphere != null and is_instance_valid(_legacy_atmosphere):
			_legacy_atmosphere.call(&"deactivate")
		if legacy_orb != null and is_instance_valid(legacy_orb):
			legacy_orb.call(&"deactivate")
		_orb_active = false
		if not _datacenter_parked and datacenter != null and datacenter.environment != null:
			world_environment.environment = datacenter.environment


## Nobody goes back from the city. The hall and the station were still being held
## behind it, which is gigabytes on a machine that has few.
func _drop_old_worlds() -> void:
	if not _in_city_world or _legacy_world_active:
		return
	if datacenter != null and is_instance_valid(datacenter):
		datacenter.queue_free() # and the door in it
	datacenter = null
	legacy_portal = null
	_datacenter_parked = true
	for root: Variant in _legacy_roots + _legacy_immediate_nodes + _legacy_robots:
		if is_instance_valid(root) and not (root as Node).is_ancestor_of(world_environment) and not (root as Node).is_ancestor_of(_get_local_player()):
			(root as Node).queue_free()
	for kept: Array in [_legacy_roots, _legacy_immediate_nodes, _legacy_robots, _legacy_visibility, _legacy_collision_state, _legacy_shape_state, _legacy_emitter_state, _legacy_animators, _legacy_audio_nodes]:
		kept.clear()
	_legacy_atmosphere = null
	_legacy_environment = null
	for n: Variant in [_station, legacy_orb]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_station = null
	legacy_orb = null


## Parks the datacenter hall (world, HUD, overclock post layer, air motes,
## legacy far-wall portal) once the original station or city takes over.
func _park_datacenter_hall() -> void:
	if datacenter == null or not is_instance_valid(datacenter):
		return
	_datacenter_parked = true
	if legacy_portal != null and is_instance_valid(legacy_portal):
		legacy_portal.process_mode = Node.PROCESS_MODE_DISABLED
		legacy_portal.visible = false
	if datacenter.has_method(&"park_for_transition"):
		datacenter.call(&"park_for_transition")
	else:
		datacenter.process_mode = Node.PROCESS_MODE_DISABLED
		if datacenter is Node3D:
			(datacenter as Node3D).visible = false


func _deferred_exit_legacy_world() -> void:
	_legacy_exit_queued = false
	if _in_legacy_world:
		_set_legacy_world_mode(false)


# ---------------------------------------------------------------------------
# Original-station orb portal -> metropolitan downtown city sector
# ---------------------------------------------------------------------------

## Floor point of the orb portal (relocated with the station).
func get_legacy_orb_floor_position() -> Vector3:
	return LEGACY_ORB_LOCAL_FLOOR + LEGACY_WORLD_OFFSET


func get_legacy_orb() -> Node3D:
	return legacy_orb


func get_city_world() -> Node3D:
	return city_world


## True once the player has jumped through the orb into downtown (one-way;
## there is no return to the datacenter or the original station).
func is_in_city_world() -> bool:
	return _in_city_world


func _setup_legacy_orb() -> void:
	if legacy_orb != null and is_instance_valid(legacy_orb):
		return
	var inst: Variant = LegacyOrbScript.new()
	if not (inst is Node3D):
		return
	legacy_orb = inst as Node3D
	legacy_orb.name = "LegacyOrbPortal"
	add_child(legacy_orb)
	legacy_orb.global_position = get_legacy_orb_floor_position()
	if legacy_orb.has_method(&"use_reactor_mode"):
		legacy_orb.call(&"use_reactor_mode", LEGACY_REACTOR_FLOOR_DROP)
	_orb_active = false


func _update_legacy_orb() -> void:
	if legacy_orb == null or not is_instance_valid(legacy_orb):
		return
	if not _orb_active:
		# Self-heal: the orb is the only exit from the restored station, so it
		# must never sit there inert if its active flag was ever cleared.
		legacy_orb.call(&"activate")
		_orb_active = true
	var player: Node3D = _get_local_player()
	if player == null or _is_player_dead(player):
		return
	var p: Vector3 = player.global_position
	var d: float = float(legacy_orb.call(&"horizontal_distance_to", p))
	legacy_orb.call(&"set_invite_target", 1.0 if d <= LEGACY_ORB_INVITE_RADIUS else 0.0)
	# Generous grab: inside the orb gate ring, OR within 5.2 m horizontally at
	# any height between 4 m below and 14 m above the pad (covers tap jumps,
	# charged/rocket jumps sailing over the gate and hops from lower walkways).
	# Walk up to the reactor pedestal (or leap at the core from a walkway).
	var grabbed: bool = bool(_station.call(&"is_aboard", p))
	if grabbed:
		_begin_city_transition(player)


var _ride: Node3D = null


## Off the end of the balcony and through the tunnel. Comes back when there is
## daylight at the end of it.
func _ride_out(player: Node3D) -> void:
	var film: Node3D = (load("res://city/swarm_film.gd") as Script).new()
	_station.add_child(film)
	film.set(&"can_skip", false)
	film.call(&"begin", player)
	player.visible = false
	var rider: Node3D = (load("res://origin/gen_body.gd") as Script).new()
	_station.call(&"depart", film, rider)
	rider.call(&"build", ((load("res://origin/origin_encounter.gd") as Script).get(&"LOOKS") as Array)[2])
	_play_portal_sfx(&"ride_launch", 0.0, 1.0)
	_ensure_legacy_fade_overlay()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_layer.visible = true
	var tw := create_tween()
	tw.tween_interval(2.55)
	tw.tween_property(_fade_rect, ^"color:a", 1.0, 0.35)
	await tw.finished
	film.call(&"finish", Vector3.ZERO)
	film.queue_free()
	_ride = (load("res://level/ride.gd") as Script).new()
	add_child(_ride)
	_ride.position = Vector3(0, 900, -900)
	_ride.call(&"go", player, world_environment)
	create_tween().tween_property(_fade_rect, ^"color:a", 0.0, 0.5)
	await _ride.arrived


func _begin_city_transition(player: Node3D) -> void:
	if _city_transitioning or _in_city_world or player == null or not is_instance_valid(player):
		return
	if not _in_legacy_world:
		return
	_city_transitioning = true
	_city_transition_deadline_msec = Time.get_ticks_msec() + 45000
	print("Level: aboard the last sled")
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	await _ride_out(player)
	if _in_city_world:
		return # it took so long that somebody else has put him there
	_ensure_legacy_fade_overlay()
	_fade_rect.color = Color(CITY_FADE_COLOR.r, CITY_FADE_COLOR.g, CITY_FADE_COLOR.b, 0.0)
	_fade_layer.visible = true
	_play_portal_sfx(&"whoosh", 0.0, 0.7)
	if _city_fade_tween != null and _city_fade_tween.is_valid():
		_city_fade_tween.kill()
	_city_fade_tween = create_tween()
	# Short beat so the orb visibly flares as it grabs the player, then a
	# bright daylight white-out while we rebuild downtown and move the Player.
	_city_fade_tween.tween_interval(0.01)
	_city_fade_tween.tween_property(_fade_rect, ^"color:a", 1.0, CITY_TRANSITION_FADE_OUT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_city_fade_tween.tween_callback(func() -> void:
		if _ride != null:
			_ride.call(&"leave")
			_ride = null
		player.visible = true)
	_city_fade_tween.tween_callback(func() -> void:
		if _december(2):
			_city_fade_tween.kill()
		else:
			_perform_city_teleport(player))
	_city_fade_tween.tween_interval(CITY_TRANSITION_HOLD)
	_city_fade_tween.tween_property(_fade_rect, ^"color:a", 0.0, CITY_TRANSITION_FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_city_fade_tween.tween_callback(_finish_city_transition)


func _ensure_city_world() -> Node3D:
	if city_world != null and is_instance_valid(city_world):
		return city_world
	var inst: Variant = CityWorldScript.new()
	if not (inst is Node3D):
		return null
	city_world = inst as Node3D
	city_world.name = "CityWorld"
	city_world.connect(&"go_down", func() -> void:
		if not _december(3):
			_enter_under(_get_local_player()))
	add_child(city_world)
	return city_world


## Parks everything that belongs to the old sectors once the city is entered:
## the legacy station roots (already parked by _set_legacy_world_mode(false)),
## the orb, the legacy patrol robots, the datacenter hall + far-wall door.
## Nothing is freed, so the old world remains intact if ever inspected.
func _park_previous_worlds_for_city() -> void:
	_orb_active = false
	if legacy_orb != null and is_instance_valid(legacy_orb):
		legacy_orb.call(&"deactivate")
	_park_datacenter_hall()
	if _legacy_atmosphere != null and is_instance_valid(_legacy_atmosphere):
		_legacy_atmosphere.call(&"deactivate")
	for entry: Variant in _legacy_robots:
		if not is_instance_valid(entry):
			continue
		var robot: Node3D = entry as Node3D
		if robot != null:
			robot.process_mode = Node.PROCESS_MODE_DISABLED
			robot.visible = false
			_disable_collision_recursive(robot)


func _perform_city_teleport(player: Node3D) -> void:
	# Runs at full white-out: park the original station + old sectors, then
	# lazily build downtown, swap to the daytime environment, move the SAME
	# Player to the city spawn and hand off to the encounter.
	_set_legacy_world_mode(false)
	_park_previous_worlds_for_city()
	var cw: Node3D = _ensure_city_world()
	if cw == null:
		push_warning("Level: city world script unavailable; remaining in the original sector.")
		_set_legacy_world_mode(true)
		return
	# Build downtown first so its daytime Environment exists, swap the active
	# WorldEnvironment to it (sky + sun + fog), then activate/teleport.
	cw.call(&"build_if_needed")
	var city_env: Variant = cw.call(&"get_environment")
	if city_env is Environment:
		world_environment.environment = city_env as Environment
		(world_environment.environment as Environment).sdfgi_enabled = false
	elif world_environment.environment != null:
		world_environment.environment.sdfgi_enabled = false
	cw.call(&"activate", player)
	if city_env is Environment and world_environment.environment != city_env:
		world_environment.environment = city_env as Environment
		(world_environment.environment as Environment).sdfgi_enabled = false
	_in_city_world = true
	_legacy_world_active = false
	_city_transition_deadline_msec = 0
	_reached(2)
	_drop_old_worlds.call_deferred()
	if player != null and player.has_method(&"revive"):
		player.call(&"revive", 3.0)
	if not _testing() and _cue in ["", "ride"]:
		cw.call(&"first_look", player, Arrival)
	print("Level: city world active; player at %s" % str(player.global_position if player != null and is_instance_valid(player) else Vector3.ZERO))
	_show_legacy_hud(false)
	_set_datacenter_hud_visible(false)
	# Final safety pass on the player's motion/physics interpolation (the city
	# world's teleport_player does the placement + respawn tracking).
	if player != null and is_instance_valid(player):
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
		var knock: Variant = player.get(&"_knockback_velocity")
		if knock is Vector3:
			player.set(&"_knockback_velocity", Vector3.ZERO)
		if player.has_method(&"reset_physics_interpolation"):
			player.call(&"reset_physics_interpolation")


var under: Node3D = null

## Down the line after them, and out by the flood door.
func _enter_under(player: Node3D) -> void:
	if under != null or player == null:
		return
	under = (load("res://under/under_encounter.gd") as Script).new() as Node3D
	under.name = "Under"
	_reached(3)
	add_child(under)
	under.call(&"setup", player)
	under.connect(&"go_down", func() -> void:
		if not _december(4):
			_enter_origin(_get_local_player()))
	world_environment.environment = (under.get(&"station") as Node3D).get(&"environment")
	Settings.apply_graphics_settings(get_window(), world_environment.environment, self)
	world_environment.environment.sdfgi_enabled = false
	under.call(&"start")
	if city_world != null and is_instance_valid(city_world):
		city_world.queue_free()
		city_world = null


## Under the street: where it is being trained. One way, like the others.
func _enter_origin(player: Node3D) -> void:
	if origin != null or player == null:
		return
	origin = (load("res://origin/origin_encounter.gd") as Script).new() as Node3D
	origin.name = "Origin"
	_reached(4)
	add_child(origin)
	origin.call(&"setup", player)
	world_environment.environment = (origin.get(&"world") as Node3D).get(&"environment")
	origin.call(&"start")
	if under != null and is_instance_valid(under):
		under.queue_free()
		under = null
	if city_world != null and is_instance_valid(city_world):
		city_world.queue_free()
		city_world = null


func _finish_city_transition() -> void:
	if _fade_layer != null and is_instance_valid(_fade_layer):
		_fade_layer.visible = false
	_city_transitioning = false
	_city_transition_deadline_msec = 0


func _get_local_player() -> Node3D:
	if spawned_nodes == null:
		return null
	var local_id: String = str(multiplayer.get_unique_id())
	var candidate: Node = spawned_nodes.get_node_or_null(NodePath(local_id))
	if candidate is Player:
		return candidate as Node3D
	for child in spawned_nodes.get_children():
		if child is Player:
			return child as Node3D
	return null


func _is_player_dead(player: Node3D) -> bool:
	if player == null:
		return true
	var dead_flag: Variant = player.get(&"_dead")
	if dead_flag is bool:
		return bool(dead_flag)
	if player.has_method(&"is_dead"):
		return bool(player.call(&"is_dead"))
	return false


## Transform of the original station's first authored player spawn marker,
## relocated by LEGACY_WORLD_OFFSET (same orientation the original game used).
func get_legacy_world_spawn_transform() -> Transform3D:
	var marker: Node3D = player_spawn_points.get_node_or_null(^"Marker3D1") as Node3D
	var local_xf: Transform3D
	if marker != null:
		local_xf = marker.transform
	else:
		local_xf = Transform3D(Basis.IDENTITY, Vector3(64.8183, -1.0765, 78.7639))
	local_xf.origin += LEGACY_WORLD_OFFSET
	return local_xf


func is_legacy_door_open() -> bool:
	if not _legacy_door_open:
		return false
	if legacy_portal != null and is_instance_valid(legacy_portal) and legacy_portal.has_method(&"is_open"):
		return bool(legacy_portal.call(&"is_open"))
	return true


func is_in_legacy_world() -> bool:
	return _in_legacy_world


func get_legacy_roots() -> Array[Node3D]:
	return _legacy_roots


func get_legacy_portal() -> Node3D:
	return legacy_portal


func setup_datacenter_scene() -> void:
	_prepare_legacy_station()
	if datacenter == null:
		return
	# Datacenter owns its own environment (cool server-hall lighting).
	if datacenter.environment != null:
		world_environment.environment = datacenter.environment
		world_environment.environment.sdfgi_enabled = false
	# Keep any legacy GI nodes out of the active datacenter render path.
	_set_node_visible(&"VoxelGI", false)
	_set_node_visible(&"ReflectionProbes", false)


func _set_node_visible(node_name: StringName, node_visible: bool) -> void:
	var node: Node = _find_legacy_node(node_name)
	if node is Node3D:
		(node as Node3D).visible = node_visible


func setup_sdfgi() -> void:
	world_environment.environment.sdfgi_enabled = true
	_set_node_visible(&"VoxelGI", false)
	_set_node_visible(&"ReflectionProbes", false)
	# LightmapGI nodes override SDFGI (even when hidden)
	# so we need to free the LightmapGI node if it exists
	if lightmap_gi != null:
		lightmap_gi.queue_free()

	if Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.HIGH:
		RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_96)
	elif Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.LOW:
		RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_32)
	else:
		world_environment.environment.sdfgi_enabled = false


func setup_voxelgi() -> void:
	world_environment.environment.sdfgi_enabled = false
	_set_node_visible(&"VoxelGI", true)
	_set_node_visible(&"ReflectionProbes", false)
	# LightmapGI nodes override VoxelGI (even when hidden)
	# so we need to free the LightmapGI node if it exists
	if lightmap_gi != null:
		lightmap_gi.queue_free()

	if Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.HIGH:
		RenderingServer.voxel_gi_set_quality(RenderingServer.VOXEL_GI_QUALITY_HIGH)
	elif Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.LOW:
		RenderingServer.voxel_gi_set_quality(RenderingServer.VOXEL_GI_QUALITY_LOW)
	else:
		_set_node_visible(&"VoxelGI", false)


func _disable_collision_recursive(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	elif node is CollisionPolygon3D:
		(node as CollisionPolygon3D).disabled = true
	for child in node.get_children():
		_disable_collision_recursive(child)


func setup_lightmapgi() -> void:
	world_environment.environment.sdfgi_enabled = false
	_set_node_visible(&"VoxelGI", false)
	_set_node_visible(&"ReflectionProbes", true)
	# If no LightmapGI node, create one
	if lightmap_gi == null:
		var new_gi := LightmapGI.new()
		new_gi.light_data = load("res://level/level.lmbake")
		new_gi.name = "LightmapGI"
		lightmap_gi = new_gi
		add_child(new_gi)

	if Settings.config_file.get_value("rendering", "gi_quality") == Settings.GIQuality.DISABLED:
		lightmap_gi.hide()
		_set_node_visible(&"ReflectionProbes", false)


## Spawns the original research station's red patrol robots inside the
## restored legacy world (offset with the station), once, when the player
## enters it through the post-boss door.
func _spawn_legacy_robots() -> void:
	if _legacy_robots_spawned or robot_spawn_points == null:
		return
	_legacy_robots_spawned = true
	for spawn_point in robot_spawn_points.get_children():
		spawn_robot(spawn_point, LEGACY_WORLD_OFFSET)


func spawn_robot(spawn_point, legacy_offset: Vector3 = Vector3.ZERO) -> void:
	if _red_robot_scene == null:
		_red_robot_scene = load(RedRobotPath) as PackedScene
	var robot: CharacterBody3D = _red_robot_scene.instantiate()
	var spawn_xf: Transform3D = spawn_point.transform
	if legacy_offset != Vector3.ZERO:
		spawn_xf.origin += legacy_offset
		robot.name = "LegacyRedRobot"
		robot.rogue = true
		_add_legacy_robot_beacon(robot)
		_legacy_robots.append(robot as Node3D)
	robot.transform = spawn_xf
	robot.exploded.connect(_respawn_robot.bind(spawn_point, legacy_offset))
	spawned_nodes.add_child(robot, true)


func _respawn_robot(spawn_point, legacy_offset: Vector3 = Vector3.ZERO) -> void:
	await get_tree().create_timer(15.0).timeout
	if not is_inside_tree():
		return
	if legacy_offset != Vector3.ZERO and not _in_legacy_world:
		return
	spawn_robot(spawn_point, legacy_offset)


func del_player(id: int) -> void:
	if not spawned_nodes.has_node(str(id)):
		return
	spawned_nodes.get_node(str(id)).queue_free()


func add_player(id: int, spawn_point = null) -> void:
	var spawn_xf: Transform3D
	if spawn_point is Transform3D:
		spawn_xf = spawn_point
	elif spawn_point != null:
		spawn_xf = spawn_point.transform
	elif datacenter != null:
		spawn_xf = datacenter.get_spawn_transform()
	else:
		spawn_xf = player_spawn_points.get_child(randi() % player_spawn_points.get_child_count()).transform
	var player: CharacterBody3D = PlayerScene.instantiate()
	player.name = str(id)
	player.player_id = id
	player.transform = spawn_xf
	spawned_nodes.add_child(player)
	player.set_edge(0.60)


# ---------------------------------------------------------------------------
# Legacy-sector presentation: atmosphere FX, patrol beacon, sector HUD + card
# ---------------------------------------------------------------------------

func _create_legacy_atmosphere() -> void:
	if _legacy_atmosphere != null and is_instance_valid(_legacy_atmosphere):
		return
	var atmo: Node3D = LegacyAtmosphereScript.new()
	atmo.name = "LegacyAtmosphere"
	add_child(atmo)
	_legacy_atmosphere = atmo


func _add_legacy_robot_beacon(robot: Node3D) -> void:
	if robot == null:
		return
	var light := OmniLight3D.new()
	light.name = "LegacyPatrolBeacon"
	light.position = Vector3(0.0, 2.1, 0.0)
	light.light_color = Color(1.0, 0.28, 0.14)
	light.light_energy = 0.8
	light.omni_range = 6.0
	light.omni_attenuation = 1.5
	light.shadow_enabled = false
	robot.add_child(light)


func _ensure_legacy_ui() -> void:
	if _legacy_ui_built:
		return
	_legacy_ui_built = true
	_load_hud_font()
	_build_legacy_hud()
	_build_arrival_card()


func _load_hud_font() -> void:
	if ResourceLoader.exists(HUD_FONT_PATH):
		var res: Resource = load(HUD_FONT_PATH)
		if res is Font:
			_legacy_hud_font = res as Font


func _style_hud_label(label: Label, font_size: int, color: Color, outline: int = 4) -> void:
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color(0.01, 0.02, 0.04, 0.85))
	label.add_theme_constant_override(&"outline_size", outline)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _legacy_hud_font != null:
		label.add_theme_font_override(&"font", _legacy_hud_font)


func _build_legacy_hud() -> void:
	_legacy_hud_layer = CanvasLayer.new()
	_legacy_hud_layer.name = "LegacySectorHUD"
	_legacy_hud_layer.layer = 6
	_legacy_hud_layer.visible = false
	add_child(_legacy_hud_layer)

	# Mirrors the datacenter objective panel layout so the swap reads seamless.
	var root := Control.new()
	root.name = "SectorRoot"
	root.anchor_left = 0.0
	root.anchor_top = 0.0
	root.anchor_right = 0.0
	root.anchor_bottom = 0.0
	root.offset_left = 28.0
	root.offset_top = 24.0
	root.offset_right = 648.0
	root.offset_bottom = 116.0
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legacy_hud_layer.add_child(root)

	var bg := ColorRect.new()
	bg.name = "SectorBackground"
	bg.color = Color(0.03, 0.055, 0.09, 0.72)
	bg.anchor_left = 0.0
	bg.anchor_top = 0.0
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)

	var accent := ColorRect.new()
	accent.name = "SectorAccent"
	accent.color = Color(0.2, 0.82, 1.0)
	accent.anchor_left = 0.0
	accent.anchor_top = 0.0
	accent.anchor_right = 0.0
	accent.anchor_bottom = 1.0
	accent.offset_right = 4.0
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(accent)

	var margin := MarginContainer.new()
	margin.name = "SectorMargin"
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override(&"margin_left", 18)
	margin.add_theme_constant_override(&"margin_right", 16)
	margin.add_theme_constant_override(&"margin_top", 9)
	margin.add_theme_constant_override(&"margin_bottom", 9)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "SectorVBox"
	vbox.add_theme_constant_override(&"separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	var header := Label.new()
	header.name = "SectorHeader"
	header.text = "SECTOR // ORIGINAL RESEARCH STATION"
	_style_hud_label(header, 12, Color(0.42, 0.64, 0.8), 2)
	vbox.add_child(header)

	_legacy_hud_label = Label.new()
	_legacy_hud_label.name = "SectorLabel"
	_legacy_hud_label.text = "PATROL ROBOTS ACTIVE // 4 OF 4"
	_style_hud_label(_legacy_hud_label, 19, Color(0.86, 0.94, 1.0), 4)
	vbox.add_child(_legacy_hud_label)

	var pip_row := HBoxContainer.new()
	pip_row.name = "SectorPips"
	pip_row.add_theme_constant_override(&"separation", 6)
	pip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pip_row.custom_minimum_size = Vector2(0.0, 6.0)
	vbox.add_child(pip_row)
	for i in 4:
		var pip := ColorRect.new()
		pip.name = "Pip%d" % i
		pip.custom_minimum_size = Vector2(0.0, 6.0)
		pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pip.color = Color(1.0, 0.36, 0.22, 0.95)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip_row.add_child(pip)
		_legacy_hud_pips.append(pip)


func _build_arrival_card() -> void:
	_arrival_layer = CanvasLayer.new()
	_arrival_layer.name = "LegacyArrivalCardLayer"
	_arrival_layer.layer = 7
	add_child(_arrival_layer)

	_arrival_root = Control.new()
	_arrival_root.name = "LegacyArrivalCard"
	_arrival_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrival_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrival_root.visible = false
	_arrival_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_arrival_layer.add_child(_arrival_root)

	var box := VBoxContainer.new()
	box.name = "CardBox"
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.13
	box.anchor_bottom = 0.13
	box.offset_left = -480.0
	box.offset_right = 480.0
	box.offset_top = 0.0
	box.offset_bottom = 132.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override(&"separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrival_root.add_child(box)

	var title := Label.new()
	title.name = "ArrivalTitle"
	title.text = "ORIGINAL SECTOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_hud_label(title, 44, Color(0.88, 0.96, 1.0), 8)
	box.add_child(title)

	var rule_wrap := CenterContainer.new()
	rule_wrap.name = "ArrivalRuleWrap"
	rule_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule_wrap)
	var rule := ColorRect.new()
	rule.name = "ArrivalRule"
	rule.custom_minimum_size = Vector2(420.0, 2.0)
	rule.color = Color(0.18, 0.78, 1.0, 0.85)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_wrap.add_child(rule)

	var sub := Label.new()
	sub.name = "ArrivalSubtitle"
	sub.text = "RESEARCH STATION // PATROL GRID ONLINE"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_hud_label(sub, 18, Color(0.68, 0.9, 1.0), 4)
	box.add_child(sub)


func _play_arrival_card() -> void:
	if not _legacy_ui_built or _arrival_root == null or not is_instance_valid(_arrival_root):
		return
	_arrival_root.visible = false
	return
	if _arrival_tween != null and _arrival_tween.is_valid():
		_arrival_tween.kill()
	_arrival_root.visible = true
	_arrival_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_arrival_tween = create_tween()
	_arrival_tween.tween_property(_arrival_root, ^"modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_arrival_tween.tween_interval(2.3)
	_arrival_tween.tween_property(_arrival_root, ^"modulate:a", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_arrival_tween.tween_callback(_hide_arrival_card)


func _hide_arrival_card() -> void:
	if _arrival_root != null and is_instance_valid(_arrival_root):
		_arrival_root.visible = false


func _set_datacenter_hud_visible(show_it: bool) -> void:
	if datacenter == null or not is_instance_valid(datacenter):
		return
	var hud: Variant = datacenter.get(&"objective_hud")
	if hud is CanvasLayer and is_instance_valid(hud):
		(hud as CanvasLayer).visible = show_it


func _show_legacy_hud(_show_it: bool) -> void:
	if _legacy_hud_layer != null and is_instance_valid(_legacy_hud_layer):
		_legacy_hud_layer.visible = false


func _update_legacy_hud() -> void:
	if _legacy_hud_label == null or not is_instance_valid(_legacy_hud_label):
		return
	var alive: int = 0
	var i: int = 0
	while i < _legacy_robots.size():
		var entry: Variant = _legacy_robots[i]
		if entry == null or not is_instance_valid(entry) or not (entry as Node).is_inside_tree():
			_legacy_robots.remove_at(i)
			continue
		var node := entry as Node3D
		var dead_flag: Variant = node.get(&"dead")
		var is_dead: bool = dead_flag is bool and bool(dead_flag)
		if not is_dead and node.visible:
			alive += 1
		i += 1
	var total: int = 4
	if robot_spawn_points != null:
		total = maxi(robot_spawn_points.get_child_count(), alive)
	total = maxi(total, 1)
	if alive > 0:
		_legacy_hud_label.text = "PATROL ROBOTS ACTIVE // %d OF %d" % [alive, total]
		_legacy_hud_label.add_theme_color_override(&"font_color", Color(0.86, 0.94, 1.0))
	else:
		_legacy_hud_label.text = "PATROL GRID CLEAR // RESPAWNING..."
		_legacy_hud_label.add_theme_color_override(&"font_color", Color(0.62, 1.0, 0.86))
	_legacy_hud_label.text += "\nOBJECTIVE // REACH THE REACTOR CORE"
	for j in _legacy_hud_pips.size():
		var pip: ColorRect = _legacy_hud_pips[j]
		if is_instance_valid(pip):
			pip.color = Color(1.0, 0.36, 0.22, 0.95) if j < alive else Color(0.16, 0.22, 0.3, 0.9)


## Whatever is playing gets the button first: a film that can be skipped is.
func _unhandled_input(input_event: InputEvent) -> void:
	if input_event.is_action_pressed(&"quit") and not get_tree().paused:
		get_viewport().set_input_as_handled()
		var p: CanvasLayer = (load("res://menu/pause.gd") as Script).new()
		p.connect(&"leave", func() -> void:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			quit.emit())
		add_child(p)
