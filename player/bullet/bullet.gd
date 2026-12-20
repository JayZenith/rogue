extends CharacterBody3D


const BULLET_VELOCITY: float = 20.0
const TRACER_LENGTH: float = 2.4
const PLAYER_BOSS_DAMAGE_RANGE: float = 18.0
const PLAYER_CORE_DAMAGE_RANGE: float = 13.0

var time_alive: float = 5.0
var hit: bool = false
var bullet_speed: float = BULLET_VELOCITY
var distance_travelled: float = 0.0
var shooter: Node = null
var player_owned: bool = true

static var _tracer_meshes: Dictionary[float, CylinderMesh] = {}

var _tracer_root: Node3D
var _explode_sfx_played: bool = false

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var omni_light: OmniLight3D = $OmniLight3D


const EnergyFx = preload("res://effects_shared/energy_fx.gd")
static var _boss_head_mesh: SphereMesh


func _ready() -> void:
	# Hidden BulletCache instance in player.tscn is not a live projectile.
	if name == &"BulletCache" and get_parent() is Player:
		player_owned = false
		set_physics_process(false)
		collision_shape.disabled = true
		return
	_build_tracer()
	if not player_owned:
		# Boss projectiles: smaller physical hit radius so strafing/running at
		# an angle actually dodges them, even though the visual mesh is scaled up.
		if collision_shape != null:
			collision_shape.scale = Vector3(0.42, 0.42, 0.42)
	if not multiplayer.is_server():
		set_physics_process(false)
		collision_shape.disabled = true


func _build_tracer() -> void:
	if _tracer_root != null:
		return
	_tracer_root = Node3D.new()
	_tracer_root.name = "TracerBeam"
	add_child(_tracer_root)
	# Hot cyan core + softer additive glow trail behind the projectile (+Z is behind).
	if player_owned:
		_tracer_root.add_child(_make_tracer_mesh(0.032, Color(0.72, 0.93, 1.0), 7.0, 0.85))
		_tracer_root.add_child(_make_tracer_mesh(0.095, Color(0.16, 0.55, 1.0), 3.5, 0.30))
	else:
		_tracer_root.add_child(_make_tracer_mesh(0.034, Color(1.0, 0.72, 0.32), 7.5, 0.9))
		_tracer_root.add_child(_make_tracer_mesh(0.10, Color(1.0, 0.22, 0.08), 4.0, 0.34))
		# Boiling plasma head on boss shots.
		if _boss_head_mesh == null:
			var sm := SphereMesh.new()
			sm.radius = 0.16
			sm.height = 0.32
			sm.radial_segments = 16
			sm.rings = 8
			sm.material = EnergyFx.material(&"fireball", {"intensity": 5.0, "turbulence": 14.0,
				"mid": Color(1.0, 0.38, 0.08), "cool": Color(0.8, 0.06, 0.02)})
			_boss_head_mesh = sm
		var head := MeshInstance3D.new()
		head.mesh = _boss_head_mesh
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tracer_root.add_child(head)


func _make_tracer_mesh(radius: float, color: Color, energy: float, alpha: float) -> MeshInstance3D:
	# The four barrel/trail profiles each have a distinct radius.
	if not _tracer_meshes.has(radius):
		_tracer_meshes[radius] = _build_tracer_resource(radius, color, energy, alpha)
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_meshes[radius]
	mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	mi.position = Vector3(0.0, 0.0, TRACER_LENGTH * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_tracer_resource(radius: float, color: Color, energy: float, alpha: float) -> CylinderMesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Unshaded ignores emission: push HDR albedo so tracers actually bloom.
	var hdr: float = maxf(1.0, energy * 0.4)
	mat.albedo_color = Color(color.r * hdr, color.g * hdr, color.b * hdr, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.disable_receive_shadows = true
	mat.disable_ambient_light = true
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.35
	mesh.height = TRACER_LENGTH
	mesh.radial_segments = 10
	mesh.rings = 1
	mesh.material = mat
	return mesh


func _physics_process(delta: float) -> void:
	if hit:
		return
	time_alive -= delta
	if time_alive < 0.0:
		hit = true
		collision_shape.disabled = true
		explode.rpc()
		return
	var displacement: Vector3 = -delta * bullet_speed * transform.basis.z
	var col: KinematicCollision3D = move_and_collide(displacement)
	distance_travelled += displacement.length()
	if col:
		var collider: Node3D = col.get_collider() as Node3D
		var point: Vector3 = col.get_position()
		var normal: Vector3 = col.get_normal()
		var deflected: bool = false
		if player_owned and collider != null:
			var is_boss: bool = collider.has_method(&"begin_emergence") and collider.has_method(&"get_lock_point")
			var is_core: bool = collider.has_method(&"get_damage_ratio")
			if is_boss:
				var limit: float = PLAYER_BOSS_DAMAGE_RANGE
				if collider.has_method(&"get_player_hit_range"):
					limit = float(collider.call(&"get_player_hit_range"))
				deflected = distance_travelled > limit
			elif is_core:
				deflected = distance_travelled > PLAYER_CORE_DAMAGE_RANGE
		if deflected:
			var resolved_deflector: Node = _resolve_shooter()
			if resolved_deflector != null and resolved_deflector.has_method(&"on_shot_deflected"):
				resolved_deflector.call(&"on_shot_deflected", point)
			_play_sfx(&"hitmarker", -7.0, randf_range(1.25, 1.45))
			_spawn_impact_sparks(point, normal, collider)
		else:
			if collider and collider.has_method(&"hit"):
				collider.hit.rpc()
			var lethal: bool = _is_lethal_hit(collider)
			if player_owned:
				var resolved_shooter: Node = _resolve_shooter()
				if resolved_shooter != null and resolved_shooter.has_method(&"on_bullet_hit"):
					resolved_shooter.call(&"on_bullet_hit", collider, point, lethal)
			_spawn_impact_sparks(point, normal, collider)
		collision_shape.disabled = true
		explode.rpc()
		hit = true


func _resolve_shooter() -> Node:
	if shooter != null and is_instance_valid(shooter):
		return shooter
	if not player_owned or not is_inside_tree():
		return null
	var found: Node = _find_player_recursive(get_tree().root)
	if found != null:
		shooter = found
	return found


func _find_player_recursive(node: Node) -> Node:
	if node is Player:
		return node
	for child in node.get_children():
		var found: Node = _find_player_recursive(child)
		if found != null:
			return found
	return null


func _is_lethal_hit(collider: Object) -> bool:
	if collider == null:
		return false
	if collider.has_method(&"is_destroyed"):
		var destroyed: Variant = collider.call(&"is_destroyed")
		if destroyed is bool and destroyed:
			return true
	if collider.has_method(&"get_health"):
		var hp: Variant = collider.call(&"get_health")
		if (hp is int or hp is float) and float(hp) <= 0.0:
			return true
	var health_val: Variant = collider.get("health")
	if (health_val is int or health_val is float) and float(health_val) <= 0.0:
		return true
	var hits_taken: Variant = collider.get("hits_taken")
	var hits_required: Variant = collider.get("hits_required")
	if (hits_taken is int or hits_taken is float) and (hits_required is int or hits_required is float):
		if float(hits_taken) >= float(hits_required):
			return true
	return false


func _spawn_impact_sparks(point: Vector3, normal: Vector3, collider: Object) -> void:
	# Lightweight one-shot burst parented to the current scene; frees itself.
	if not is_inside_tree():
		return
	var host: Node = get_parent()
	if host == null:
		return
	var fx := ImpactSparks.new()
	host.add_child(fx)
	fx.global_position = point + normal * 0.05
	var col: Color = Color(1.0, 0.55, 0.2)
	if collider != null and (collider.has_method(&"is_activated") or collider.has_method(&"get_damage_ratio")):
		col = Color(0.4, 0.85, 1.0)
	fx.setup(col)


func _play_sfx(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var ga: Node = get_tree().root.get_node_or_null(^"GameAudio")
	if ga != null and ga.has_method(&"play_sfx"):
		ga.call(&"play_sfx", sfx_name, volume_db, pitch)


@rpc("call_local")
func explode() -> void:
	if _tracer_root != null:
		_tracer_root.visible = false
	animation_player.play(&"explode")
	if collision_shape != null:
		collision_shape.disabled = true
	if player_owned and not _explode_sfx_played:
		_explode_sfx_played = true
		_play_sfx(&"explosion", -9.0, randf_range(0.94, 1.08))


func destroy() -> void:
	if not multiplayer.is_server():
		return
	queue_free()


class ImpactSparks extends Node3D:
	var _t: float = 0.0
	var _life: float = 0.28
	var _light: OmniLight3D
	var _sparks: GPUParticles3D

	func setup(color: Color) -> void:
		var FxHelpers = preload("res://datacenter/fx_helpers.gd")
		var SoftTex = preload("res://player/particle_soft_texture.gd")
		_sparks = FxHelpers.make_sparks(16, 0.32, color, 0.12, 4.0, 13.0)
		_sparks.name = "Sparks"
		var quad := _sparks.draw_pass_1 as QuadMesh
		if quad != null:
			var spark_mat := quad.material as StandardMaterial3D
			if spark_mat != null:
				spark_mat.albedo_texture = SoftTex.get_texture()
				spark_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(_sparks)
		_sparks.restart()
		_sparks.emitting = true
		_light = OmniLight3D.new()
		_light.light_color = color
		_light.light_energy = 3.2
		_light.omni_range = 5.0
		_light.omni_attenuation = 1.5
		_light.shadow_enabled = false
		add_child(_light)

	func _process(delta: float) -> void:
		_t += delta
		if _light != null:
			_light.light_energy = maxf(0.0, 3.2 * (1.0 - _t / _life))
		if _t >= _life:
			queue_free()
