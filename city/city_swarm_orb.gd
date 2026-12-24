extends CharacterBody3D
## Seer seeker orb: a slow, loud, homing swarm spark.
##
## - Flies a short arm/hover beat, then homes on the player's chest with a
##   limited turn rate so strafing, jumping or rocket-jumping slips it.
## - 9 damage on contact (same as a regular enemy bolt).
## - Shootable: a single player bullet (or charged shot) pops it. It is
##   deliberately NOT a lock-on candidate (no health property / is_alive /
##   get_lock_point and not in lock/enemy groups) so lock-on keeps snapping to
##   the leader and agents.
## - Layer 1 / mask 1 (world only): it never body-blocks the player and never
##   hurts squad mates; collision exceptions are added for every enemy and orb.
## - Frees itself on hit, wall contact, lifetime expiry or dismiss(); cleans up
##   on its own if the encounter leaves the tree.

const SwarmFx = preload("res://city/city_swarm_fx.gd")
const CityFx = preload("res://city/city_combat_fx.gd")

var encounter: Node = null
var _color: Color = Color(1.0, 0.12, 0.08)
var _dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var _spawn_pos: Vector3 = Vector3.ZERO
var _speed: float = 7.4
var _turn_rate: float = 1.66
var _life: float = 5.0
var _arm_delay: float = 0.2
var _hit_radius: float = 0.82
var _age: float = 0.0
var _t: float = 0.0
var _dead: bool = false
var _core: MeshInstance3D = null
var _halo: MeshInstance3D = null


## Called before add_child().
func configure(p_encounter: Node, spawn_pos: Vector3, initial_dir: Vector3, color: Color, speed: float, turn_rate_deg: float, lifetime: float, arm_delay: float = 0.2) -> void:
	encounter = p_encounter
	_spawn_pos = spawn_pos
	_dir = initial_dir.normalized() if initial_dir.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	_color = color
	_speed = maxf(speed, 1.0)
	_turn_rate = deg_to_rad(clampf(turn_rate_deg, 5.0, 360.0))
	_life = maxf(lifetime, 0.5)
	_arm_delay = maxf(arm_delay, 0.0)


func _ready() -> void:
	name = "SeekerOrb"
	collision_layer = 1
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group(&"city_swarm_orb")
	_build_collision()
	_build_visual()
	global_position = _spawn_pos
	_exclude_physics_friends()


## Generous sphere so a player tap/charged shot can swat the spark out of the
## air (player bullets use mask 3 and collide with layer 1 bodies).
func _build_collision() -> void:
	var shape := SphereShape3D.new()
	shape.radius = 0.42
	var cs := CollisionShape3D.new()
	cs.name = "OrbShape"
	cs.shape = shape
	add_child(cs)


func _build_visual() -> void:
	var sphere: Mesh = SwarmFx.unit_sphere()
	_core = MeshInstance3D.new()
	_core.name = "OrbCore"
	_core.mesh = sphere
	_core.material_override = SwarmFx.mat(_color, &"bright")
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.scale = Vector3.ONE * 0.16
	add_child(_core)
	_halo = MeshInstance3D.new()
	_halo.name = "OrbHalo"
	_halo.mesh = sphere
	_halo.material_override = SwarmFx.mat(_color, &"dim")
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.scale = Vector3.ONE * 0.34
	add_child(_halo)


## Orbs ride layer 1 so player bullets (mask 3) can shoot them, but they must
## never act as moving walls: physical character bodies and squad projectiles
## get pairwise collision exceptions in both directions.
func _exclude_physics_friends() -> void:
	if encounter == null or not is_instance_valid(encounter):
		return
	var others: Array = []
	for e in encounter.call(&"get_enemies"):
		if e != null and is_instance_valid(e) and e is CollisionObject3D and e != self:
			others.append(e)
	var pl: Variant = encounter.call(&"get_player_node")
	if pl != null and is_instance_valid(pl) and pl is CollisionObject3D and pl != self:
		others.append(pl)
	if is_inside_tree():
		for o in get_tree().get_nodes_in_group(&"city_swarm_orb"):
			if o != self and o is CollisionObject3D and is_instance_valid(o):
				others.append(o)
		var host: Variant = encounter.call(&"get_projectile_host")
		if host is Node and is_instance_valid(host):
			for ch in (host as Node).get_children():
				if ch is CollisionObject3D and ch != self and ch.get("player_owned") == false:
					others.append(ch)
	for o2 in others:
		if o2 == null or not is_instance_valid(o2) or not (o2 is CollisionObject3D):
			continue
		add_collision_exception_with(o2 as CollisionObject3D)
		(o2 as CollisionObject3D).add_collision_exception_with(self)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	if encounter == null or not is_instance_valid(encounter) or not encounter.is_inside_tree():
		_silent_free()
		return
	_age += delta
	_t += delta
	_update_visual()
	if _age < _arm_delay:
		# Brief hover/drift beat while the spark arms (readability window).
		global_position += _dir * _speed * 0.22 * delta
		return
	if not bool(encounter.call(&"is_player_targetable")):
		_pop(false)
		return
	var aim: Vector3 = encounter.call(&"get_player_aim_point")
	var to_aim: Vector3 = aim - (global_position + Vector3(0.0, 0.08, 0.0))
	var dist: float = to_aim.length()
	if dist <= _hit_radius:
		_hit_player()
		return
	# Horizontal-only homing: the spark keeps its chest-level altitude, so a
	# well-timed jump (or rocket-jump) lets it pass underneath, while strafing
	# and its limited turn rate make it overshoot.
	var flat := Vector3(to_aim.x, 0.0, to_aim.z)
	if flat.length_squared() > 0.0025:
		var desired: Vector3 = flat.normalized()
		var cur_flat := Vector3(_dir.x, 0.0, _dir.z)
		if cur_flat.length_squared() > 0.0001:
			cur_flat = cur_flat.normalized()
			var ang: float = cur_flat.angle_to(desired)
			if ang > 0.0001:
				var sgn: float = 1.0 if cur_flat.cross(desired).y >= 0.0 else -1.0
				var yaw: float = atan2(cur_flat.x, cur_flat.z) + sgn * minf(ang, _turn_rate * delta)
				_dir = Vector3(sin(yaw), 0.0, cos(yaw))
		else:
			_dir = desired
	var col: KinematicCollision3D = move_and_collide(_dir * _speed * delta)
	if col != null:
		# World geometry: harmless pop (never spawns or travels inside walls).
		_pop(true)
		return
	if _t >= _life:
		_pop(false)


func _update_visual() -> void:
	var grow: float = clampf(_age / maxf(_arm_delay, 0.001), 0.2, 1.0) if _age < _arm_delay else 1.0
	var pulse: float = 0.5 + 0.5 * sin(_t * 18.0)
	if _core != null:
		_core.scale = Vector3.ONE * (0.22 + 0.04 * pulse + 0.08 * grow)
	if _halo != null:
		_halo.scale = Vector3.ONE * (0.40 + 0.08 * pulse + 0.12 * grow)


func _hit_player() -> void:
	if _dead:
		return
	if encounter != null and is_instance_valid(encounter) and bool(encounter.call(&"is_player_targetable")):
		var p: Node = encounter.call(&"get_player_node") as Node
		if p != null and is_instance_valid(p) and p.has_method(&"hit"):
			p.set(&"hit_from", _spawn_pos)
			p.call(&"hit")
		if encounter.has_method(&"on_swarm_orb_player_hit"):
			encounter.call(&"on_swarm_orb_player_hit", self)
	_pop(true)


## Shot down by the player (bullet.gd calls hit.rpc()).
@rpc("call_local")
func hit() -> void:
	if _dead:
		return
	if encounter != null and is_instance_valid(encounter) and encounter.has_method(&"on_swarm_orb_destroyed"):
		encounter.call(&"on_swarm_orb_destroyed", self)
	_pop(true)


func is_destroyed() -> bool:
	return _dead


func get_health() -> float:
	return 0.0 if _dead else 1.0


## Cancel path: vanish without FX or damage.
func dismiss() -> void:
	_silent_free()


func _silent_free() -> void:
	if _dead and not is_inside_tree():
		return
	_dead = true
	collision_layer = 0
	collision_mask = 0
	queue_free()


func _pop(with_fx: bool) -> void:
	if _dead:
		return
	_dead = true
	collision_layer = 0
	collision_mask = 0
	if with_fx and encounter != null and is_instance_valid(encounter) and encounter.is_inside_tree():
		var host: Node = encounter.call(&"get_fx_host") as Node
		if host != null and is_instance_valid(host) and host.is_inside_tree():
			CityFx.spawn_pulse(host, global_position, _color, 0.85, 0.22)
	queue_free()
