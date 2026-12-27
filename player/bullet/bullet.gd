extends CharacterBody3D


const BULLET_VELOCITY: float = 20.0
const YOURS: float = 44.0 ## yours are heavier, and they do not hang about
const TAP: float = 1.0 ## what a small one counts for
const PER_CHARGE: float = 1.8 ## and each hit of a big one
const TRACER_LENGTH: float = 1.4
const BOLT: float = 0.95 ## yours, end to end

const MAX_CHARGE_TIER: int = 5

var time_alive: float = 5.0
var hit: bool = false
var bullet_speed: float = BULLET_VELOCITY
var distance_travelled: float = 0.0
var shooter: Node = null
var player_owned: bool = true
# Charged-shot power scaling (defaults keep every existing bullet a 1-hit weak
# shot, including boss-owned projectiles). Set before add_child by the shooter.
var charge_hits: int = 1
var charge_ratio: float = 0.0
var heavy: bool = false
var held: float = 1.0 ## less if he fired it flying along
var nova: float = 0.0 ## the size of the globe, when this is one
var _nova_hit: Object = null
static var _over: float = 0.0

static var _tracer_meshes: Dictionary[float, CylinderMesh] = {}

var _tracer_root: Node3D
var _explode_sfx_played: bool = false

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var omni_light: OmniLight3D = $OmniLight3D


var Nova: GDScript = load("res://player/nova.gd")
const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const Bite = preload("res://effects_shared/bite.gd")
const Impact = preload("res://effects_shared/impact.gd")
const FxHelpers = preload("res://datacenter/fx_helpers.gd")
const SoftParticleTexture = preload("res://player/particle_soft_texture.gd")
static var _boss_head_mesh: SphereMesh
static var _ball: SphereMesh
static var _halo: ShaderMaterial ## soft at its edge, whichever way you look at it
static var _core: StandardMaterial3D
var _slugs: Array = [] ## [node, how thick, how long]


func _ready() -> void:
	# Hidden BulletCache instance in player.tscn is not a live projectile.
	if name == &"BulletCache" and get_parent() is Player:
		player_owned = false
		set_physics_process(false)
		collision_shape.disabled = true
		return
	if nova > 0.0:
		_become_nova()
	else:
		_build_tracer()
		if player_owned:
			bullet_speed = YOURS
	if not player_owned:
		# Boss projectiles: smaller physical hit radius so strafing/running at
		# an angle actually dodges them, even though the visual mesh is scaled up.
		if collision_shape != null:
			collision_shape.scale = Vector3(0.42, 0.42, 0.42)
	elif nova <= 0.0:
		_apply_charge_visuals()
		# A clean bolt and a clean hit: the old puffs, wedges and balls are for theirs.
		for n: String in ["BulletBody", "Blast", "MeshInstance3D", "MeshInstance2"]:
			var old := get_node_or_null(n) as Node3D
			if old != null:
				old.visible = false
		var tip := MeshInstance3D.new()
		tip.name = "Tip"
		var tq := QuadMesh.new()
		tq.size = Vector2.ONE
		tip.mesh = tq
		tip.material_override = EnergyFx.material(&"flare", {"intensity": 1.8 + 0.8 * _charge_tier_t(), "seed": randf() * 20.0})
		tip.scale = Vector3.ONE * (0.30 + 0.5 * _charge_tier_t())
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tracer_root.add_child(tip)
		_let_out()
	if not multiplayer.is_server():
		set_physics_process(false)
		collision_shape.disabled = true


func _become_nova() -> void:
	Nova.dress(self, nova)
	for n: Node in get_children():
		if n is MeshInstance3D and n.name != &"NovaGlobe" and n.name == &"MeshInstance3D":
			(n as Node3D).visible = false
	if collision_shape != null:
		collision_shape.scale *= 2.2


## Charged-shot visual tier in 0..1 (0 = normal weak shot, 1 = full 5-hit shot).
## Derived from the discrete hit tier so cached tracer resources stay bounded.
func _charge_tier_t() -> float:
	if not player_owned or charge_hits <= 1:
		return 0.0
	var tier: int = clampi(charge_hits, 1, MAX_CHARGE_TIER)
	return float(tier - 1) / float(MAX_CHARGE_TIER - 1)


func _build_tracer() -> void:
	if _tracer_root != null:
		return
	_tracer_root = Node3D.new()
	_tracer_root.name = "TracerBeam"
	add_child(_tracer_root)
	# Hot cyan core + softer additive glow trail behind the projectile (+Z is behind).
	# Kept slim and short so the tracer reads as a crisp bolt even when it
	# spawns close to the over-the-shoulder camera.
	if player_owned:
		var t: float = _charge_tier_t()
		var core_col: Color = Color(0.72, 0.93, 1.0).lerp(Color(0.92, 0.97, 1.0), t)
		var glow_col: Color = Color(0.16, 0.50, 1.0).lerp(Color(0.34, 0.66, 1.0), t)
		# Charged shots: slightly thicker/brighter (blue -> white-hot).
		# A slug, not a needle: short, thick, and solid to look at, with its own light round it.
		if _ball == null:
			_ball = SphereMesh.new()
			_ball.radius = 1.0
			_ball.height = 2.0
			_ball.radial_segments = 14
			_ball.rings = 9
			_halo = EnergyFx.material(&"beam", {"color": Color(0.08, 0.32, 1.0), "intensity": 0.75, "flow": 0.0})
			_core = StandardMaterial3D.new()
			_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_core.albedo_color = Color(2.6, 3.6, 4.6)
		_slug(_core, 0.040 * (1.0 + 0.9 * t), BOLT * (0.75 + 0.3 * t))
		_slug(_halo, 0.120 * (1.0 + 0.8 * t), BOLT * (1.25 + 0.5 * t))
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


func _apply_charge_visuals() -> void:
	var t: float = _charge_tier_t()
	if t <= 0.0:
		return
	_add_charged_head(t)
	if omni_light != null:
		omni_light.light_color = Color(0.42, 0.76, 1.0).lerp(Color(0.66, 0.86, 1.0), t)
		omni_light.light_energy = 1.3 + 1.7 * t
		omni_light.omni_range = 2.4 + 1.8 * t
		omni_light.light_volumetric_fog_energy = 10.0 + 8.0 * t
	# Compensate the mesh's 0.1 import scale so the bolt core visibly grows.
	var core_mesh: Node = get_node_or_null(^"MeshInstance3D")
	if core_mesh is Node3D:
		(core_mesh as Node3D).scale = Vector3.ONE * 0.1 * (1.0 + 0.6 * t)


func _slug(mat: Material, thick: float, long: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _ball
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	_tracer_root.add_child(m)
	_slugs.append([m, thick, long])


func _make_tracer_mesh(radius: float, color: Color, energy: float, alpha: float, long: float = TRACER_LENGTH) -> MeshInstance3D:
	# Each projectile style / charge tier has a distinct radius, so the shared
	# static cache stays bounded (weak, boss, and 4 charged tiers).
	if not _tracer_meshes.has(radius):
		_tracer_meshes[radius] = _build_tracer_resource(radius, color, energy, alpha, long)
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_meshes[radius]
	mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	mi.position = Vector3(0.0, 0.0, long * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_tracer_resource(radius: float, color: Color, energy: float, alpha: float, long: float) -> CylinderMesh:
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
	mesh.height = long
	mesh.radial_segments = 10
	mesh.cap_top = false
	mesh.cap_bottom = false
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
	_let_out()
	if col:
		var collider: Node3D = col.get_collider() as Node3D
		var point: Vector3 = col.get_position()
		var normal: Vector3 = col.get_normal()
		_nova_hit = collider
		# A shot that lands counts, from wherever it was fired.
		if collider and collider.has_method(&"hit"):
			_apply_impact_hits(collider)
		var lethal: bool = _is_lethal_hit(collider)
		if player_owned:
			var resolved_shooter: Node = _resolve_shooter()
			if resolved_shooter != null and resolved_shooter.has_method(&"on_bullet_hit"):
				resolved_shooter.call(&"on_bullet_hit", collider, point, lethal)
			_play_heavy_impact_sfx()
		if nova <= 0.0:
			_spawn_impact_sparks(point, normal, collider)
		collision_shape.disabled = true
		explode.rpc()
		hit = true


## It comes out of the barrel, it is not suddenly there along his arm.
func _let_out() -> void:
	for g: Array in _slugs:
		var long: float = minf(g[2], maxf(distance_travelled, 0.05))
		var m: MeshInstance3D = g[0]
		m.visible = distance_travelled > 0.05
		m.scale = Vector3(g[1], g[1], long * 0.5)
		m.position.z = long * 0.5


## What it counts for, in hits.
func worth() -> float:
	return (TAP if charge_hits <= 1 else float(charge_hits) * PER_CHARGE) * held


## As many `hit.rpc()` as it is worth, stopping as soon as there is nothing
## left to hit.
func _apply_impact_hits(collider: Object) -> void:
	var total: int = 1
	if player_owned:
		# What it hits may have something to say about it first.
		# Small ones are worth so little that what is left over is kept for the next.
		_over += float(collider.call(&"shot_by", self)) if collider.has_method(&"shot_by") else worth()
		total = clampi(floori(_over + 0.001), 0, 14)
		_over = clampf(_over - float(total), 0.0, 1.0)
	for i in total:
		if i > 0 and _is_target_depleted(collider):
			break
		if collider == null or not is_instance_valid(collider) or not collider.has_method(&"hit"):
			break
		var target: Variant = collider
		if collider is Player:
			(collider as Player).hit_from = global_position + global_basis.z * 4.0 # it flies down -Z
		target.hit.rpc()


## True once the collider can no longer take hits (core activated, boss/robot
## dead, destructible destroyed, hits exhausted).
func _is_target_depleted(collider: Object) -> bool:
	if collider == null or not is_instance_valid(collider):
		return true
	if collider is Node and not (collider as Node).is_inside_tree():
		return true
	if collider.has_method(&"is_destroyed"):
		var destroyed: Variant = collider.call(&"is_destroyed")
		if destroyed is bool and destroyed:
			return true
	if collider.has_method(&"is_alive"):
		var alive: Variant = collider.call(&"is_alive")
		if alive is bool and not alive:
			return true
	if collider.has_method(&"get_damage_ratio"):
		var ratio: Variant = collider.call(&"get_damage_ratio")
		if (ratio is int or ratio is float) and float(ratio) >= 1.0:
			return true
	if collider.has_method(&"get_health"):
		var hp: Variant = collider.call(&"get_health")
		if (hp is int or hp is float) and float(hp) <= 0.0:
			return true
	var activated_val: Variant = collider.get("is_activated")
	if activated_val is bool and activated_val:
		return true
	var health_val: Variant = collider.get("health")
	if (health_val is int or health_val is float) and float(health_val) <= 0.0:
		return true
	var dead_val: Variant = collider.get("dead")
	if dead_val is bool and dead_val:
		return true
	var hits_taken: Variant = collider.get("hits_taken")
	var hits_required: Variant = collider.get("hits_required")
	if (hits_taken is int or hits_taken is float) and (hits_required is int or hits_required is float):
		if float(hits_taken) >= float(hits_required):
			return true
	return false


func _play_heavy_impact_sfx() -> void:
	if not player_owned or charge_hits < 4:
		return
	_play_sfx(&"big_explosion", -11.0 + 1.5 * clampf(charge_ratio, 0.0, 1.0), randf_range(0.92, 1.02))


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
	var col: Color = Color(0.34, 0.66, 1.0) if player_owned else Color(1.0, 0.55, 0.2)
	var k: float = Bite.heard() if player_owned else -1.0
	if k >= 0.0:
		col = Bite.color(k)
	var core_flavored: bool = false
	if collider != null:
		var act_val: Variant = collider.get("is_activated")
		core_flavored = collider.has_method(&"get_damage_ratio") or (act_val is bool and bool(act_val)) or (String(collider.get_class()) == "StaticBody3D" and String(collider.name).to_lower().contains("core"))
	if core_flavored:
		col = Color(0.4, 0.85, 1.0)
	fx.setup(col, _charge_tier_t(), normal, not player_owned)
	Impact.land(host, point, normal, maxf(_charge_tier_t(), 0.32) * (1.0 if k < 0.0 else 0.6 + 0.9 * k) if player_owned else 0.35, col, collider)


## Charged bolt: compact swirling plasma head + soft spark trail, growing with tier.
func _add_charged_head(t: float) -> void:
	var head := MeshInstance3D.new()
	head.name = "ChargedHead"
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 16
	sm.rings = 8
	head.mesh = sm
	head.material_override = EnergyFx.material(&"orb", {"charge": t, "intensity": 1.8 + 1.0 * t, "color_a": Color(0.20, 0.55, 1.0), "color_b": Color(0.50, 0.78, 1.0)})
	head.scale = Vector3.ONE * (0.16 + 0.20 * t)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(head)
	var trail := FxHelpers.make_sparks(int(14 + 22 * t), 0.32, Color(0.30, 0.66, 1.0).lerp(Color(0.62, 0.84, 1.0), t), 0.08 + 0.10 * t, 0.4, 1.6)
	trail.name = "ChargedTrail"
	trail.one_shot = false
	trail.explosiveness = 0.0
	var tpm := trail.process_material as ParticleProcessMaterial
	tpm.spread = 180.0
	tpm.gravity = Vector3.ZERO
	var tquad := trail.draw_pass_1 as QuadMesh
	if tquad != null:
		var tmat := tquad.material as StandardMaterial3D
		if tmat != null:
			tmat.albedo_texture = SoftParticleTexture.get_texture()
			tmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(trail)
	trail.emitting = true


## Compact player-sized impact burst for charged shots (fireball core + thin
## fresnel shock shell + short light flash). Deliberately NOT the boss-scale
## BlastEffect: a charged round must stay readable at point-blank range.
func _spawn_charged_burst(t: float) -> void:
	var host: Node = get_parent()
	if host == null or not is_inside_tree():
		return
	var fx := ChargedBurst.new()
	fx.name = "ChargedBurst"
	host.add_child(fx)
	fx.global_position = global_position
	fx.setup(t)
	var head: Node = get_node_or_null(^"ChargedHead")
	if head is Node3D:
		(head as Node3D).visible = false
	var trail: Node = get_node_or_null(^"ChargedTrail")
	if trail is GPUParticles3D:
		(trail as GPUParticles3D).emitting = false


func _play_sfx(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var ga: Node = get_tree().root.get_node_or_null(^"GameAudio")
	if ga == null or not ga.has_method(&"play_sfx"):
		return
	# Defensive: never ask GameAudio for a name its SFX table doesn't expose
	# (avoids unknown-sound warnings while audio hooks are reworked).
	var scr: Script = ga.get_script() as Script
	if scr != null:
		var consts: Dictionary = scr.get_script_constant_map()
		if consts.has("SFX_FILES"):
			var files: Variant = consts["SFX_FILES"]
			if files is Dictionary and not (files as Dictionary).has(sfx_name):
				return
	ga.call(&"play_sfx", sfx_name, volume_db - 7.0, pitch)


@rpc("call_local")
func explode() -> void:
	if _tracer_root != null:
		_tracer_root.visible = false
	if player_owned and nova <= 0.0 and omni_light != null:
		omni_light.visible = false # the hit has its own, and it is quicker
	if nova > 0.0:
		if not _explode_sfx_played:
			_explode_sfx_played = true
			visible = false
			Nova.burst(self, nova, _nova_hit, _resolve_shooter())
			for n: Node in get_children():
				if n is GPUParticles3D:
					(n as GPUParticles3D).emitting = false
		set_physics_process(false)
		get_tree().create_timer(0.2).timeout.connect(queue_free)
		return
	var t: float = _charge_tier_t()
	if t > 0.0:
		_spawn_charged_burst(t)
		# Charged shots burst modestly bigger: keep the pooled blast compact.
		var blast: Node = get_node_or_null(^"Blast")
		if blast is Node3D:
			(blast as Node3D).scale = Vector3.ONE * (1.0 + 0.3 * t)
		var body: Node = get_node_or_null(^"BulletBody")
		if body is Node3D:
			(body as Node3D).scale = Vector3.ONE * (1.0 + 0.2 * t)
	animation_player.play(&"explode")
	if collision_shape != null:
		collision_shape.disabled = true
	if player_owned and not _explode_sfx_played:
		_explode_sfx_played = true
		_play_sfx(&"explosion", -9.0 + 2.5 * t, randf_range(0.94, 1.08) - 0.2 * t)


func destroy() -> void:
	if not multiplayer.is_server():
		return
	queue_free()


class ImpactSparks extends Node3D:
	var _t: float = 0.0
	var _life: float = 0.28
	var _power: float = 0.0
	var _light: OmniLight3D
	var _light_energy: float = 3.2
	var _sparks: GPUParticles3D
	var _ring: MeshInstance3D
	var _ring_mat: StandardMaterial3D
	var _ring_axis: Vector3 = Vector3.UP

	func setup(color: Color, power: float = 0.0, normal: Vector3 = Vector3.UP, dots: bool = true) -> void:
		var FxHelpers = preload("res://datacenter/fx_helpers.gd")
		var SoftTex = preload("res://player/particle_soft_texture.gd")
		_power = clampf(power, 0.0, 1.0)
		var spark_amount: int = 16 + int(round(26.0 * _power))
		var spark_life: float = 0.32 + 0.16 * _power
		_sparks = FxHelpers.make_sparks(spark_amount, spark_life, color, 0.12 + 0.28 * _power, 4.0 + 3.5 * _power, 12.0 + 9.0 * _power)
		_sparks.name = "Sparks"
		_sparks.scale = Vector3.ONE * (1.0 + 0.45 * _power)
		var quad := _sparks.draw_pass_1 as QuadMesh
		if quad != null:
			var spark_mat := quad.material as StandardMaterial3D
			if spark_mat != null:
				spark_mat.albedo_texture = SoftTex.get_texture()
				spark_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if dots:
			add_child(_sparks)
			_sparks.restart()
			_sparks.emitting = true
		else:
			_sparks.free()
			_sparks = null
		_life = 0.28 + 0.16 * _power
		_light = OmniLight3D.new()
		_light.light_color = color.lerp(Color(0.95, 0.97, 1.0), _power * 0.55)
		_light_energy = 2.4 + 2.6 * _power
		_light.light_energy = _light_energy
		_light.omni_range = 4.2 + 2.2 * _power
		_light.omni_attenuation = 1.5
		_light.shadow_enabled = false
		add_child(_light)
		# Charged impacts add an expanding additive shock ring aligned to the surface.
		if _power > 0.05:
			_ring_axis = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
			_ring_mat = StandardMaterial3D.new()
			_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_ring_mat.albedo_color = Color(color.r, color.g, color.b, 0.55)
			_ring_mat.emission_enabled = true
			_ring_mat.emission = color
			_ring_mat.emission_energy_multiplier = 2.6
			_ring_mat.disable_receive_shadows = true
			var torus := TorusMesh.new()
			torus.inner_radius = 0.87
			torus.outer_radius = 0.92
			torus.rings = 28
			torus.ring_segments = 6
			torus.material = _ring_mat
			_ring = MeshInstance3D.new()
			_ring.name = "ShockRing"
			_ring.mesh = torus
			_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_ring)
			if _ring_axis.dot(Vector3.UP) < -0.999:
				_ring.basis = Basis(Vector3.RIGHT, PI)
			else:
				_ring.basis = Basis(Quaternion(Vector3.UP, _ring_axis))
			_ring.scale = Vector3.ONE * 0.16

	func _process(delta: float) -> void:
		_t += delta
		var k: float = clampf(_t / maxf(_life, 0.01), 0.0, 1.0)
		if _light != null:
			_light.light_energy = maxf(0.0, _light_energy * (1.0 - k))
		if _ring != null and _ring_mat != null:
			var rs: float = 0.16 + (0.55 + 0.5 * _power) * k
			_ring.scale = Vector3.ONE * rs
			_ring_mat.albedo_color = Color(_ring_mat.emission.r, _ring_mat.emission.g, _ring_mat.emission.b, (1.0 - k) * 0.55)
			_ring_mat.emission_energy_multiplier = (2.4 + 1.8 * _power) * (1.0 - k)
		if _t >= _life:
			queue_free()


## Player charged-shot impact: compact, readable fireball + shock shell + light.
class ChargedBurst extends Node3D:
	const EnergyFx = preload("res://effects_shared/energy_fx.gd")
	var _t: float = 0.0
	var _dur: float = 0.3
	var _power: float = 0.0
	var _flash: MeshInstance3D
	var _flash_mat: ShaderMaterial
	var _shell: MeshInstance3D
	var _shell_mat: ShaderMaterial
	var _light: OmniLight3D

	func setup(power: float) -> void:
		_power = clampf(power, 0.0, 1.0)
		_dur = 0.26 + 0.16 * _power
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 20
		sphere.rings = 10
		# Hot turbulent core.
		_flash_mat = EnergyFx.material(&"fireball", {
			"intensity": 2.5 + 1.5 * _power,
			"turbulence": 5.0,
			"mid": Color(0.26, 0.60, 1.0),
			"cool": Color(0.03, 0.10, 0.50),
		})
		sphere.material = _flash_mat
		_flash = MeshInstance3D.new()
		_flash.name = "FireCore"
		_flash.mesh = sphere
		_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flash)
		# Thin fresnel shock shell.
		var shell_mesh := SphereMesh.new()
		shell_mesh.radius = 1.0
		shell_mesh.height = 2.0
		shell_mesh.radial_segments = 24
		shell_mesh.rings = 12
		_shell_mat = EnergyFx.material(&"shock", {
			"color": Color(0.30, 0.62, 1.0),
			"intensity": 2.0 + 1.2 * _power,
			"noise_scale": 3.6,
		})
		shell_mesh.material = _shell_mat
		_shell = MeshInstance3D.new()
		_shell.name = "ShockShell"
		_shell.mesh = shell_mesh
		_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shell)
		_light = OmniLight3D.new()
		_light.name = "BurstLight"
		_light.light_color = Color(0.55, 0.80, 1.0)
		_light.light_energy = 2.4 + 1.8 * _power
		_light.omni_range = 4.2 + 2.2 * _power
		_light.omni_attenuation = 1.6
		_light.shadow_enabled = false
		add_child(_light)
		_update_fx(0.0)

	func _process(delta: float) -> void:
		_t += delta
		if _t >= _dur:
			queue_free()
			return
		_update_fx(delta)

	func _update_fx(_delta: float) -> void:
		var k: float = clampf(_t / maxf(_dur, 0.01), 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - k, 2.6)
		var fade: float = pow(maxf(1.0 - k, 0.0), 1.6)
		if _flash != null:
			var fr: float = (0.16 + 0.32 * _power) * (0.65 + 0.55 * ease_out)
			_flash.scale = Vector3.ONE * fr
		if _flash_mat != null:
			_flash_mat.set_shader_parameter(&"fade", pow(maxf(1.0 - k, 0.0), 1.4))
		if _shell != null:
			var sr: float = (0.32 + 0.72 * _power) * (0.25 + 0.85 * ease_out)
			_shell.scale = Vector3.ONE * sr
		if _shell_mat != null:
			_shell_mat.set_shader_parameter(&"fade", fade * 0.9)
		if _light != null:
			_light.light_energy = (2.4 + 1.8 * _power) * fade * fade
