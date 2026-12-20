extends Node3D


signal quit

const PlayerScene: PackedScene = preload("res://player/player.tscn")
const DatacenterScript: Script = preload("res://datacenter/datacenter.gd")
const RedRobotPath: String = "res://enemies/red_robot/red_robot.tscn"

# Legacy research-station nodes that are hidden/neutralized in the datacenter.
const LEGACY_STATION_ROOTS: Array[StringName] = [
	&"Lights", &"Core", &"FlyingForklifts", &"LightmapProbes", &"Props", &"Structure",
]
# Cheap-to-free legacy nodes that must not stay active even for one frame.
const LEGACY_IMMEDIATE_FREE: Array[StringName] = [
	&"Music", &"SoundOutside", &"SoundReactorRoom",
	&"VoxelGI", &"ReflectionProbes", &"GPUParticlesCollisionSDF3D", &"Camera3D",
]

var lightmap_gi: LightmapGI = null
var datacenter: Node3D = null

var _red_robot_scene: PackedScene = null
var _legacy_free_queue: Array[Node] = []
var _legacy_cleaned: bool = false

@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var robot_spawn_points: Node3D = $RobotSpawnpoints
@onready var player_spawn_points: Node3D = $PlayerSpawnpoints
@onready var spawned_nodes: Node3D = $SpawnedNodes


func _ready() -> void:
	_prepare_legacy_station()

	# Play the level inside the huge procedural datacenter arena instead of the
	# original research station.
	datacenter = DatacenterScript.new()
	datacenter.name = "Datacenter"
	add_child(datacenter)
	setup_datacenter_scene()
	# Apply render settings to the environment that is actually active (the
	# datacenter's), not the discarded research-station environment.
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


func _process(_delta: float) -> void:
	# Spread freeing of the large hidden research-station subtrees over frames
	# so scene startup does not take a single deletion hitch. Disabled as soon
	# as the queue is empty.
	if _legacy_free_queue.is_empty():
		set_process(false)
		return
	var node: Node = _legacy_free_queue.pop_front()
	if is_instance_valid(node):
		node.queue_free()
	if _legacy_free_queue.is_empty():
		set_process(false)


## Cheap, immediate neutralization of the old research station: stop audio and
## animation, hide lights/visuals, disable collisions/physics/particles and free
## the small high-cost nodes (old music, sound triggers, GI, old camera).
## Heavy geometry subtrees are queued for deferred freeing over the next frames.
func _prepare_legacy_station() -> void:
	if _legacy_cleaned:
		return
	_legacy_cleaned = true

	for node_name in LEGACY_STATION_ROOTS:
		var node: Node = get_node_or_null(NodePath(String(node_name)))
		if node == null:
			continue
		_neutralize_legacy_tree(node)
		_legacy_free_queue.append(node)

	for node_name in LEGACY_IMMEDIATE_FREE:
		var node: Node = get_node_or_null(NodePath(String(node_name)))
		if node == null:
			continue
		_stop_legacy_audio(node)
		if node is AnimationPlayer:
			(node as AnimationPlayer).stop()
		node.queue_free()

	if not _legacy_free_queue.is_empty():
		set_process(true)


func _neutralize_legacy_tree(node: Node) -> void:
	if node is Node3D:
		(node as Node3D).visible = false
	if node is Light3D:
		(node as Light3D).light_energy = 0.0
	if node is CollisionObject3D:
		var body := node as CollisionObject3D
		body.collision_layer = 0
		body.collision_mask = 0
	elif node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	elif node is CollisionPolygon3D:
		(node as CollisionPolygon3D).disabled = true
	elif node is CPUParticles3D:
		(node as CPUParticles3D).emitting = false
		node.set_process(false)
	elif node is GPUParticles3D:
		(node as GPUParticles3D).emitting = false
		node.set_process(false)
	elif node is AnimationPlayer:
		var anim := node as AnimationPlayer
		anim.stop()
		node.set_process(false)
		node.set_physics_process(false)
	elif node is OccluderInstance3D:
		(node as OccluderInstance3D).occluder = null
	_stop_legacy_audio(node)
	for child in node.get_children():
		_neutralize_legacy_tree(child)


func _stop_legacy_audio(node: Node) -> void:
	if node is AudioStreamPlayer:
		var player := node as AudioStreamPlayer
		player.stop()
		player.stream = null
	elif node is AudioStreamPlayer3D:
		var player3d := node as AudioStreamPlayer3D
		player3d.stop()
		player3d.stream = null


func setup_datacenter_scene() -> void:
	_prepare_legacy_station()
	if datacenter == null:
		return
	# Datacenter owns its own environment (cool server-hall lighting).
	if datacenter.environment != null:
		world_environment.environment = datacenter.environment
		world_environment.environment.sdfgi_enabled = false
	# Keep any remaining legacy GI nodes out of the render path.
	_set_node_visible(&"VoxelGI", false)
	_set_node_visible(&"ReflectionProbes", false)


func _set_node_visible(node_name: StringName, node_visible: bool) -> void:
	var node: Node = get_node_or_null(NodePath(String(node_name)))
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


func spawn_robot(spawn_point) -> void:
	if _red_robot_scene == null:
		_red_robot_scene = load(RedRobotPath) as PackedScene
	var robot: CharacterBody3D = _red_robot_scene.instantiate()
	robot.transform = spawn_point.transform
	robot.exploded.connect(_respawn_robot.bind(spawn_point))
	spawned_nodes.add_child(robot, true)


func _respawn_robot(spawn_point) -> void:
	await get_tree().create_timer(15.0).timeout
	spawn_robot(spawn_point)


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


func _input(input_event: InputEvent) -> void:
	if input_event.is_action_pressed(&"quit"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		quit.emit()
