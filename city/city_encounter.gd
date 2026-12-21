extends Node3D
## City encounter director: 1 rogue-overseer boss (CityBoss) + 4 coordinated
## swarm agents defending a freshly established data center in a quarantined
## downtown block.
##
## CityWorld instantiates this node, calls setup(world, player), then start()
## after ~2.0-2.5 s. Everything on `world` is read defensively and falls back to
## standalone-test coordinates when absent/null.
##
## Responsibilities:
##  - spawns the leader (CityBoss, 22 hits) and 4 role agents (vanguard, lancer,
##    warden, seer; 5-7 hits each) on verified, unobstructed ground positions;
##  - briefing flow: leader arrives (state 1), squad goes ACTIVE (state 2),
##    audio-only dialogue through /root/GameAudio (no text overlays anywhere);
##  - squad tactics: shared player snapshot, flank-slot assignment around the
##    player relative to the data center, cover/LOS checks, fire-token budget
##    (max 2 concurrent shooters, volleys staggered behind each other),
##    regroup/retreat on ally death / boss hurt, leader Command Barrage with a
##    synchronized agent shot, enrage after leader death - agents keep fighting
##    until all 5 are destroyed;
##  - coordinated swarm patterns (res://city/city_swarm_director.gd): leader-
##    called ENCIRCLE / CROSSFIRE / DIVE / GRID LOCK maneuvers plus per-role
##    signatures (Vanguard pounce, Lancer lanes, Warden suppression wave, Seer
##    seeker orbs), one pattern at a time, with telegraphs, mercy gaps and
##    safe cancellation when the leader or any agent dies mid-pattern;
##  - calls world.notify_boss_arrived() when the arrival speech begins and
##    world.notify_squad_defeated() exactly once when every enemy is dead.

signal squad_defeated()

const BossScript = preload("res://city/city_boss.gd")
const AgentScript = preload("res://city/city_agent.gd")
const CityFx = preload("res://city/city_combat_fx.gd")
const SwarmDirector = preload("res://city/city_swarm_director.gd")
const SwarmFx = preload("res://city/city_swarm_fx.gd")

const ARRIVAL_TIME: float = 2.35
const MAX_CONCURRENT_SHOOTERS: int = 2
const SWARM_VOICE_DELAY: float = 2.9
const TAUNT_FIRST_DELAY: float = 21.0
const TAUNT_INTERVAL_MIN: float = 19.0
const TAUNT_INTERVAL_MAX: float = 24.0
const REGROUP_ON_ALLY_DEATH: float = 2.8
const REGROUP_ON_LEADER_DEATH: float = 1.15
const REGROUP_ON_BOSS_HURT: float = 2.0
const PLAYER_MERCY_TIME: float = 0.7
const BOSS_HURT_STAGE_2_RATIO: float = 0.3
const BOSS_HURT_STAGE_1_RATIO: float = 0.6

const SLOT_ANGLE_OFFSETS: Array = [0.0, 22.0, -22.0, 44.0, -44.0, 68.0, -68.0, 96.0, -96.0, 130.0, -130.0, 165.0, -165.0, 180.0]
const RETREAT_ANGLE_OFFSETS: Array = [0.0, 35.0, -35.0, 70.0, -70.0, 110.0, -110.0, 150.0, -150.0, 180.0]
const AGENT_ROLES: Array = [&"vanguard", &"lancer", &"warden", &"seer"]
const AGENT_NAMES: Array = [&"CityAgent_Vanguard", &"CityAgent_Lancer", &"CityAgent_Warden", &"CityAgent_Seer"]

# --- Setup / world contract -------------------------------------------------
var world: Node = null
var player: Node3D = null

# --- Encounter state --------------------------------------------------------
var _started: bool = false
var _start_pending: bool = false
var _ended: bool = false
var _squad_active: bool = false
var _squad_defeated: bool = false
var _defeat_notified: bool = false
var _notified_arrived: bool = false
var _elapsed: float = 0.0
var _activate_at: float = ARRIVAL_TIME

# --- Speech schedule (audio only) ------------------------------------------
var _swarm_voice_at: float = -1.0
var _swarm_voice_deadline: float = -1.0
var _swarm_voice_played: bool = false
var _taunt_at: float = -1.0
var _taunt_deadline: float = -1.0
var _last_voice_log: Array[StringName] = []  # debug/testing trace of requested lines

# --- Squad ------------------------------------------------------------------
var _boss: Node3D = null
var _agents: Array[Node3D] = []
var _enemies: Array[Node3D] = []
var _dead_ids: Dictionary = {}
var _token_holders: Dictionary = {}  # instance_id -> token count
var _boss_hurt_stage: int = 0
var _leader_dead: bool = false
var _enraged: bool = false
var _sync_partner_id: int = 0
var _regroup_count: int = 0
var _barrage_reserved_id: int = 0
var _barrage_reserve_time: float = -1.0

# --- World / arena values (with standalone fallbacks) -----------------------
var _arena_center: Vector3 = Vector3.ZERO
var _arena_radius: float = 30.0
var _ground_y: float = 0.0
var _dc_center: Vector3 = Vector3(0.0, 0.0, -12.0)
var _dc_size: Vector3 = Vector3(6.0, 6.0, 6.0)

# --- Shared player snapshot (read by all enemies every physics tick) --------
var _player_pos: Vector3 = Vector3.ZERO
var _player_vel: Vector3 = Vector3.ZERO
var _player_speed: float = 0.0
var _player_aim: Vector3 = Vector3.ZERO
var _prev_player_pos: Vector3 = Vector3.ZERO
var _has_player_snapshot: bool = false
var _last_player_hp: float = -1.0
var _mercy_until: float = -1.0
var _slot_base_dir: Vector3 = Vector3(0.0, 0.0, 1.0)

# --- Query scratch ----------------------------------------------------------
var _probe_shape: SphereShape3D = null

# --- Swarm maneuver director -------------------------------------------------
var _swarm: RefCounted = null

# --- Stats (useful for tuning / tests) --------------------------------------
var shots_fired_total: int = 0
var shots_fired_by_role: Dictionary = {}
var hits_taken_total: int = 0


func _ready() -> void:
	if _start_pending:
		_start_pending = false
		call_deferred(&"_start_now")


func _exit_tree() -> void:
	if _swarm != null:
		_swarm.cancel_all(&"teardown", false)
		_swarm = null
	SwarmFx.release_caches()


## Called by CityWorld when the encounter node enters the city.
func setup(p_world: Node, p_player: Node3D) -> void:
	world = p_world
	player = p_player
	_resolve_world_values()


## Called by CityWorld ~2.0-2.5 s after setup (idempotent).
func start() -> void:
	if _started or _start_pending:
		return
	if not is_inside_tree():
		_start_pending = true
		return
	_start_now()


# ---------------------------------------------------------------------------
# Public read API for enemies / HUD / tests
# ---------------------------------------------------------------------------
func get_boss() -> Node3D:
	return _boss


func get_agents() -> Array[Node3D]:
	return _agents


func get_enemies() -> Array[Node3D]:
	return _enemies


func get_player_node() -> Node3D:
	return player


func get_arena_center() -> Vector3:
	return _arena_center


func get_arena_radius() -> float:
	return _arena_radius


func get_ground_y() -> float:
	return _ground_y


func get_projectile_host() -> Node:
	var p: Node = get_parent()
	if p != null and is_instance_valid(p):
		return p
	return self


func get_fx_host() -> Node:
	return self


func is_squad_active() -> bool:
	return _squad_active


func is_squad_defeated() -> bool:
	return _squad_defeated


func is_squad_enraged() -> bool:
	return _enraged


func is_leader_dead() -> bool:
	return _leader_dead


func get_regroup_count() -> int:
	return _regroup_count


func get_tokens_used() -> int:
	return _tokens_used()


func get_voice_log() -> Array[StringName]:
	return _last_voice_log


func get_alive_count() -> int:
	var n: int = 0
	for e in _enemies:
		if e != null and is_instance_valid(e) and e.is_alive():
			n += 1
	return n


## Swarm maneuver director (RefCounted): get_state(), get_active_name(),
## get_active_fx_counts(), force_maneuver(), force_solo() for tuning / tests.
func get_swarm() -> RefCounted:
	return _swarm


func get_swarm_state() -> Dictionary:
	if _swarm == null:
		return {"active": false, "name": &"", "kind": &""}
	return _swarm.get_state()


## Seeker-orb / pattern callbacks (called by city_swarm_orb.gd).
func on_swarm_orb_player_hit(orb: Node) -> void:
	if _swarm != null:
		_swarm.on_orb_player_hit(orb)


func on_swarm_orb_destroyed(orb: Node) -> void:
	if _swarm != null:
		_swarm.on_orb_destroyed(orb)


# ---------------------------------------------------------------------------
# World contract resolution (defensive)
# ---------------------------------------------------------------------------
func _world_call(method: StringName) -> Variant:
	if world == null or not is_instance_valid(world) or not world.has_method(method):
		return null
	return world.call(method)


func _notify_world(method: StringName) -> void:
	if world == null or not is_instance_valid(world) or not world.has_method(method):
		return
	world.call(method)


func _resolve_world_values() -> void:
	var v: Variant = _world_call(&"get_arena_center")
	if v is Vector3:
		_arena_center = v as Vector3
	v = _world_call(&"get_arena_radius")
	if (v is float or v is int) and float(v) > 0.5:
		_arena_radius = float(v)
	v = _world_call(&"get_ground_y")
	if v is float or v is int:
		_ground_y = float(v)
	v = _world_call(&"get_datacenter_center")
	if v is Vector3:
		_dc_center = v as Vector3
	v = _world_call(&"get_datacenter_size")
	if v is Vector3 and (v as Vector3).length() > 0.1:
		_dc_size = v as Vector3


func _resolve_player() -> void:
	if player != null and is_instance_valid(player):
		return
	var v: Variant = _world_call(&"get_player")
	if v is Node3D:
		player = v as Node3D
		return
	if is_inside_tree():
		var p: Node = get_tree().get_first_node_in_group(&"local_player")
		if p is Node3D:
			player = p as Node3D


# ---------------------------------------------------------------------------
# Start: spawn the 1v5 squad and begin the leader's arrival
# ---------------------------------------------------------------------------
func _start_now() -> void:
	if _started:
		return
	_started = true
	_resolve_world_values()
	_resolve_player()
	_arena_radius = maxf(_arena_radius, 8.0)
	_elapsed = 0.0
	_squad_active = false
	_squad_defeated = false
	_ended = false
	_leader_dead = false
	_enraged = false
	_boss_hurt_stage = 0
	_dead_ids.clear()
	_token_holders.clear()
	_agents.clear()
	_enemies.clear()
	_boss = null
	if _swarm != null:
		_swarm.cancel_all(&"restart", false)
		_swarm = null

	var boss_xf: Transform3D = _resolve_spawn_xf(_request_boss_spawn(), 0)
	var agent_xfs: Array[Transform3D] = _request_agent_spawns()

	# Leader (CityBoss) first so the single boss HUD picks it up immediately.
	var boss: Node3D = BossScript.new() as Node3D
	if boss != null:
		boss.name = &"CityBoss"
		boss.call(&"configure", self, player, boss_xf, {})
		boss.call(&"preplace", _to_local_xf(boss_xf))
		add_child(boss)
		_boss = boss
		_enemies.append(boss)

	var cfg_by_role: Dictionary = _agent_cfgs()
	for i in 4:
		var agent: Node3D = AgentScript.new() as Node3D
		if agent == null:
			continue
		var role: StringName = AGENT_ROLES[i] as StringName
		agent.name = AGENT_NAMES[i] as StringName
		agent.call(&"configure", self, player, agent_xfs[i], cfg_by_role.get(role, {}))
		agent.call(&"preplace", _to_local_xf(agent_xfs[i]))
		add_child(agent)
		_agents.append(agent)
		_enemies.append(agent)

	# Swarm maneuver director (leader-called formations + role signatures).
	_swarm = SwarmDirector.new()
	_swarm.setup(self)

	# Short arrival flourish on the new power core of the block.
	var fxf: Node = get_fx_host()
	if fxf != null and _boss != null:
		CityFx.spawn_pulse(fxf, _boss.global_position + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.2, 0.08), 1.5, 0.55)
		CityFx.spawn_burst(fxf, _dc_center + Vector3(0.0, _dc_size.y * 0.5 + 0.4, 0.0), Color(1.0, 0.22, 0.1), 0.45, false)

	# Humans flee the moment the rogue leader starts seizing the block.
	if not _notified_arrived:
		_notified_arrived = true
		_notify_world(&"notify_boss_arrived")
	_play_boss_voice(&"city_boss_spawn")
	_activate_at = _elapsed + ARRIVAL_TIME


# ---------------------------------------------------------------------------
# Spawn transforms + verification
# ---------------------------------------------------------------------------
## Converts a world-space spawn transform into this encounter node's local
## space (encounter is normally at identity, but CityWorld may be offset).
func _to_local_xf(global_xf: Transform3D) -> Transform3D:
	if not is_inside_tree():
		return global_xf
	return global_transform.affine_inverse() * global_xf


func _fallback_frame() -> Dictionary:
	var f := Vector3(_arena_center.x - _dc_center.x, 0.0, _arena_center.z - _dc_center.z)
	if f.length() < 1.0:
		f = _arena_center - _dc_center
		f.y = 0.0
		if f.length() < 0.25:
			f = Vector3(0.0, 0.0, 1.0)
	f = f.normalized()
	var r := Vector3(f.z, 0.0, -f.x)
	var half: float = maxf(maxf(_dc_size.x, _dc_size.z) * 0.5, 2.5)
	return {"f": f, "r": r, "half": half}


func _xf_facing(pos: Vector3, target: Vector3) -> Transform3D:
	var d: Vector3 = target - pos
	d.y = 0.0
	if d.length() < 0.05:
		return Transform3D(Basis.IDENTITY, pos)
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos)


func _request_boss_spawn() -> Transform3D:
	var v: Variant = _world_call(&"get_boss_spawn_transform")
	if v is Transform3D:
		return v as Transform3D
	var fr: Dictionary = _fallback_frame()
	var pos: Vector3 = _dc_center + (fr["f"] as Vector3) * (float(fr["half"]) + 3.0)
	pos.y = _ground_y
	return _xf_facing(pos, _arena_center)


func _fallback_agent_xfs() -> Array[Transform3D]:
	var fr: Dictionary = _fallback_frame()
	var f: Vector3 = fr["f"] as Vector3
	var r: Vector3 = fr["r"] as Vector3
	var half: float = float(fr["half"])
	var offsets: Array = [
		Vector2(-7.5, half + 2.0), Vector2(8.5, half + 1.5),
		Vector2(5.0, half + 5.0), Vector2(-11.0, half + 5.5),
	]
	var out: Array[Transform3D] = []
	for o in offsets:
		var off: Vector2 = o as Vector2
		var pos: Vector3 = _dc_center + r * off.x + f * off.y
		pos.y = _ground_y
		out.append(_xf_facing(pos, _arena_center))
	return out


func _request_agent_spawns() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var v: Variant = _world_call(&"get_agent_spawn_transforms")
	if v is Array:
		for item in (v as Array):
			if item is Transform3D and out.size() < 4:
				out.append(item as Transform3D)
	var fallback: Array[Transform3D] = _fallback_agent_xfs()
	var resolved: Array[Transform3D] = []
	for i in 4:
		var xf: Transform3D = out[i] if i < out.size() else fallback[i]
		resolved.append(_resolve_spawn_xf(xf, i))
	return resolved


func _clamp_to_arena_point(p: Vector3, margin: float = 1.2) -> Vector3:
	var off := Vector3(p.x - _arena_center.x, 0.0, p.z - _arena_center.z)
	var lim: float = maxf(_arena_radius - margin, 2.0)
	if off.length() > lim:
		off = off.normalized() * lim
	return Vector3(_arena_center.x + off.x, _ground_y, _arena_center.z + off.z)


func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree() or not (self is Node3D):
		return null
	var w: World3D = get_world_3d()
	if w == null:
		return null
	return w.direct_space_state


func get_enemy_rids() -> Array[RID]:
	var out: Array[RID] = []
	for e in _enemies:
		if e != null and is_instance_valid(e) and e is CollisionObject3D:
			out.append((e as CollisionObject3D).get_rid())
	# Live seeker orbs ride layer 1 so player bullets can shoot them down; they
	# are excluded from squad LOS / obstacle probes so they never act as cover.
	if _swarm != null:
		out.append_array(_swarm.get_blocking_rids())
	return out


func _probe_floor_y(pos: Vector3, hint_y: float) -> float:
	var space: PhysicsDirectSpaceState3D = _space()
	if space == null:
		return hint_y
	var excl: Array[RID] = get_enemy_rids()
	var from := Vector3(pos.x, hint_y + 2.3, pos.z)
	var to := Vector3(pos.x, hint_y - 3.5, pos.z)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, excl)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return hint_y
	var hy: float = (hit.get("position", Vector3(0.0, hint_y, 0.0)) as Vector3).y
	if absf(hy - hint_y) <= 2.6:
		return hy
	return hint_y


## Validates a requested spawn transform: stays inside the arena, snaps onto
## the ground, nudges out of any blocking geometry and falls back to a clear
## ring position if nothing near the request is free.
func _resolve_spawn_xf(xf: Transform3D, index: int) -> Transform3D:
	var pos: Vector3 = xf.origin
	var yaw: float = xf.basis.get_euler().y
	pos = _clamp_to_arena_point(pos, 1.4)
	var toward := Vector3(_arena_center.x - pos.x, 0.0, _arena_center.z - pos.z)
	if toward.length() < 1.0:
		var fr: Dictionary = _fallback_frame()
		toward = fr["f"] as Vector3
	else:
		toward = toward.normalized()
	var hint_y: float = _ground_y
	pos.y = _probe_floor_y(pos, hint_y)
	var clear: bool = false
	for _i in 12:
		if is_point_clear(pos, 0.62, 0.3):
			clear = true
			break
		pos += toward * 1.7
		pos = _clamp_to_arena_point(pos, 1.4)
		pos.y = _probe_floor_y(pos, hint_y)
	if not clear:
		var ang: float = float(index) * TAU / 5.0 + 0.55
		var r: float = minf(_arena_radius * 0.5, 17.0)
		pos = _arena_center + Vector3(sin(ang), 0.0, cos(ang)) * r
		pos.y = _probe_floor_y(pos, hint_y)
		var d: Vector3 = _arena_center - pos
		d.y = 0.0
		if d.length() > 0.2:
			yaw = atan2(d.x, d.z)
	return Transform3D(Basis(Vector3.UP, yaw), pos)


# ---------------------------------------------------------------------------
# Shared spatial queries (used by enemies + spawn validation)
# ---------------------------------------------------------------------------
func _enemy_exclude() -> Array[RID]:
	return get_enemy_rids()


func is_point_clear(pos: Vector3, radius: float = 0.55, clearance: float = 0.3) -> bool:
	var space: PhysicsDirectSpaceState3D = _space()
	if space == null:
		return true
	if _probe_shape == null:
		_probe_shape = SphereShape3D.new()
	_probe_shape.radius = maxf(radius, 0.05)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _probe_shape
	params.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + _probe_shape.radius + clearance, pos.z))
	params.collision_mask = 1
	params.collide_with_bodies = true
	params.collide_with_areas = false
	params.exclude = get_enemy_rids()
	return space.intersect_shape(params, 1).is_empty()


## True when nothing on the world layer blocks `from` -> `to`.
func has_los(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = _space()
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, get_enemy_rids())
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return true
	# A squad body (excluded above) can never be returned; any hit is world cover.
	return false


func is_segment_blocked(from: Vector3, to: Vector3) -> bool:
	return not has_los(from, to)


# ---------------------------------------------------------------------------
# Shared player snapshot / slot math
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if not _started:
		return
	_update_player_snapshot(delta)


func _update_player_snapshot(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		_has_player_snapshot = false
		_player_vel = Vector3.ZERO
		_player_speed = 0.0
		return
	var pos: Vector3 = player.global_position
	if _has_player_snapshot and delta > 0.00001:
		var raw: Vector3 = (pos - _prev_player_pos) / delta
		if raw.length() > 32.0:
			raw = Vector3.ZERO  # respawn / teleport: discard spike
		_player_vel = _player_vel.lerp(raw, clampf(delta * 18.0, 0.0, 1.0))
	else:
		_player_vel = Vector3.ZERO
		_has_player_snapshot = true
	_prev_player_pos = pos
	_player_pos = pos
	_player_aim = pos + Vector3(0.0, 1.08, 0.0)
	var planar: float = Vector2(_player_vel.x, _player_vel.z).length()
	_player_speed = clampf(maxf(planar, absf(_player_vel.y) * 0.6), 0.0, 9.0)
	if not is_player_targetable():
		_player_speed = 0.0
		_player_vel = Vector3.ZERO
	# Fairness: when the player takes a hit, pause new volley starts briefly so
	# two bursts cannot chain into a cheap multi-hit combo while cornered.
	var hp_val: Variant = player.get("health")
	if hp_val is int or hp_val is float:
		var hp_now: float = float(hp_val)
		if _last_player_hp >= 0.0 and hp_now < _last_player_hp - 0.5 and hp_now > 0.0:
			hits_taken_total += 1
			_mercy_until = maxf(_mercy_until, _elapsed + PLAYER_MERCY_TIME)
			_extend_waiting_shooters(0.6)
			if _swarm != null:
				_swarm.on_player_hit()
		_last_player_hp = hp_now
	# Flank frame: player -> data center, so slots spread around the player
	# while the squad keeps the data center between itself and the arena at large.
	var dc_dir := Vector3(_dc_center.x - pos.x, 0.0, _dc_center.z - pos.z)
	if dc_dir.length() < 1.5:
		dc_dir = _dc_center - _arena_center
		dc_dir.y = 0.0
	if dc_dir.length() < 0.4:
		dc_dir = Vector3(0.0, 0.0, 1.0)
	dc_dir = dc_dir.normalized()
	# Angle-space smoothing (plain vector lerp would never cross zero when the
	# player crosses the data center and the bearing flips 180 degrees).
	var cur_a: float = atan2(_slot_base_dir.x, _slot_base_dir.z)
	var tgt_a: float = atan2(dc_dir.x, dc_dir.z)
	cur_a = lerp_angle(cur_a, tgt_a, clampf(delta * 5.0, 0.0, 1.0))
	_slot_base_dir = Vector3(sin(cur_a), 0.0, cos(cur_a))


func get_player_pos() -> Vector3:
	return _player_pos


func get_player_vel() -> Vector3:
	return _player_vel


func get_player_velocity() -> Vector3:
	return _player_vel


func get_player_speed() -> float:
	return _player_speed


func get_player_aim_point() -> Vector3:
	return _player_aim


func is_player_targetable() -> bool:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return false
	var dead_val: Variant = player.get("_dead")
	if dead_val is bool and bool(dead_val):
		return false
	var menu_val: Variant = player.get("_menu_return_requested")
	if menu_val is bool and bool(menu_val):
		return false
	var hp_val: Variant = player.get("health")
	if (hp_val is int or hp_val is float) and float(hp_val) <= 0.0:
		return false
	return true


## Lead point for slot assignment (player ground position + optional predicted
## movement, used by the cutoff/cut-off role to block the player's path).
func get_slot_center(cutoff_lead: float = 0.0) -> Vector3:
	var c: Vector3 = _clamp_to_arena_point(Vector3(_player_pos.x, _ground_y, _player_pos.z), 0.3)
	if cutoff_lead > 0.0:
		var lead := Vector3(_player_vel.x, 0.0, _player_vel.z) * cutoff_lead
		if lead.length() > 4.5:
			lead = lead.normalized() * 4.5
		c = _clamp_to_arena_point(c + lead, 0.3)
	return c


## Finds a clear, line-of-sight flank point `radius` away from `center` at
## (base_angle + angle_deg), rotating around that ideal bearing if cover (the
## data center, skyscrapers, arena edge) blocks it.
func find_slot_point(center: Vector3, angle_deg: float, radius: float, want_los: bool = true) -> Vector3:
	var base_angle: float = atan2(_slot_base_dir.x, _slot_base_dir.z)
	var first_clear: Vector3 = Vector3.ZERO
	var has_first: bool = false
	for off in SLOT_ANGLE_OFFSETS:
		var a: float = base_angle + deg_to_rad(angle_deg + float(off))
		var dir := Vector3(sin(a), 0.0, cos(a))
		var cand: Vector3 = _clamp_to_arena_point(center + dir * radius, 1.5)
		if not is_point_clear(cand, 0.55, 0.3):
			continue
		if want_los:
			var eye: Vector3 = cand + Vector3(0.0, 1.45, 0.0)
			if not has_los(eye, _player_aim):
				if not has_first:
					first_clear = cand
					has_first = true
				continue
		return cand
	if has_first:
		return first_clear
	var a0: float = base_angle + deg_to_rad(angle_deg)
	return _clamp_to_arena_point(center + Vector3(sin(a0), 0.0, cos(a0)) * radius, 1.5)


## Fallback point for a regrouping / hurt agent: breaks contact away from the
## player, staying inside the arena and out of geometry.
func find_retreat_point(from_pos: Vector3, distance: float) -> Vector3:
	var ppos := Vector3(_player_pos.x, _ground_y, _player_pos.z)
	var away := Vector3(from_pos.x - ppos.x, 0.0, from_pos.z - ppos.z)
	if away.length() < 0.3:
		away = _slot_base_dir
	away = away.normalized()
	for off in RETREAT_ANGLE_OFFSETS:
		var d: Vector3 = away.rotated(Vector3.UP, deg_to_rad(float(off)))
		var cand: Vector3 = _clamp_to_arena_point(ppos + d * distance, 1.5)
		if is_point_clear(cand, 0.55, 0.3):
			return cand
	return _clamp_to_arena_point(ppos + away * distance, 1.5)


# ---------------------------------------------------------------------------
# Fire-token budget: at most 2 token units in flight, volleys staggered
# ---------------------------------------------------------------------------
func _token_used() -> int:
	var used: int = 0
	for id in _token_holders.keys():
		var h: Object = instance_from_id(int(id))
		if h == null or not is_instance_valid(h) or not (h is Node) or not (h as Node).is_inside_tree():
			_token_holders.erase(id)
			continue
		var alive_val: Variant = true
		if (h as Node).has_method(&"is_alive"):
			alive_val = (h as Node).call(&"is_alive")
		if alive_val is bool and not bool(alive_val):
			_token_holders.erase(id)
			continue
		used += int(_token_holders[id])
	return used


func _tokens_used() -> int:
	return _token_used()


func _max_tokens() -> int:
	var cap: int = MAX_CONCURRENT_SHOOTERS
	if _swarm != null:
		cap = mini(cap, int(_swarm.get_token_cap()))
	return mini(cap, maxi(get_alive_count(), 1))


func _clear_barrage_reservation() -> void:
	_barrage_reserved_id = 0
	_barrage_reserve_time = -1.0


## True while the leader's Command Barrage is waiting for both fire tokens to
## free up; agents hold off requesting during this short window so the leader
## (and its synchronized wing shot) can claim the pair without being starved.
func _barrage_reservation_active() -> bool:
	if _barrage_reserved_id == 0:
		return false
	if _elapsed > _barrage_reserve_time:
		_clear_barrage_reservation()
		return false
	var h: Object = instance_from_id(_barrage_reserved_id)
	if h == null or not is_instance_valid(h) or not (h is Node):
		_clear_barrage_reservation()
		return false
	if not _boss_alive() or not bool((h as Node).call(&"is_alive")):
		_clear_barrage_reservation()
		return false
	return true


## Request `n` fire-token units for `who`. Returns -1.0 when denied, or the
## stagger delay (seconds >= 0) the caller must wait before telegraphing so its
## volley starts after the teammate already mid-attack finishes firing.
func request_fire_tokens(who: Node, n: int = 1) -> float:
	if who == null or not is_instance_valid(who):
		return -1.0
	if _squad_defeated or not _squad_active or not is_player_targetable():
		return -1.0
	# Leader maneuvers own the whole fire budget while telegraphing/executing.
	if _swarm != null and _swarm.blocks_normal_fire():
		return -1.0
	if _elapsed < _mercy_until:
		return -1.0
	var id: int = who.get_instance_id()
	n = clampi(n, 1, MAX_CONCURRENT_SHOOTERS)
	if _token_holders.has(id):
		return -1.0
	var used: int = _token_used()
	var fits: bool = used + n <= _max_tokens()
	if n >= 2 and who == _boss:
		if not fits:
			# Leader's Command Barrage: reserve the pair and retry shortly.
			_barrage_reserved_id = id
			_barrage_reserve_time = _elapsed + 4.0
			return -1.0
		_clear_barrage_reservation()
	elif _barrage_reservation_active():
		return -1.0
	if not fits:
		return -1.0
	_token_holders[id] = n
	# Stagger behind anyone already telegraphing or firing (including a free
	# agent delivering the leader's synchronized barrage shot).
	var busy: float = 0.0
	for e in _enemies:
		if e == null or not is_instance_valid(e) or e == who:
			continue
		if not e.is_alive():
			continue
		if _token_holders.has(e.get_instance_id()) or e.is_volley_active():
			var bt: float = e.get_token_busy_time()
			if bt > busy:
				busy = bt
	if busy > 0.04:
		return busy + _stagger_gap()
	return 0.0


## Breathing room between volleys, scaled by squad size: a full 5-strong squad
## keeps up steady alternating pressure, while each loss visibly eases the
## incoming fire cadence for the player.
func _stagger_gap() -> float:
	var alive: int = get_alive_count()
	if alive >= 5:
		return 1.15
	if alive == 4:
		return 1.35
	if alive == 3:
		return 1.65
	if alive == 2:
		return 2.05
	return 2.4


## After the player is hit, shooters that were only waiting in the queue (token
## held, telegraph not started yet) wait a little longer before winding up, so
## one hit never rolls straight into the next telegraphed volley.
func _extend_waiting_shooters(extra: float) -> void:
	for e in _enemies:
		if e == null or not is_instance_valid(e) or not e.is_alive():
			continue
		if int(e.get("_phase")) == 1:
			var cur: float = float(e.get("_t_left"))
			if cur < extra:
				e.set("_t_left", extra)


func release_fire_tokens(who: Node) -> void:
	if who == null or not is_instance_valid(who):
		return
	_token_holders.erase(who.get_instance_id())
	if who.has_method(&"get_instance_id"):
		who.set(&"_tokens_held", 0)


func _revoke_all_tokens() -> void:
	_clear_barrage_reservation()
	if _token_holders.is_empty():
		return
	var holders: Array = _token_holders.keys()
	_token_holders.clear()
	for id in holders:
		var h: Object = instance_from_id(int(id))
		if h != null and is_instance_valid(h) and h is Node and (h as Node).has_method(&"on_tokens_revoked"):
			(h as Node).call(&"on_tokens_revoked")


## Leader ability: pick the best-placed free agent and order a synchronized
## extra shot shortly after the leader's first barrage bolt.
func command_sync_shot(leader: Node, delay: float = 0.5) -> Node:
	_sync_partner_id = 0
	if _squad_defeated or not _squad_active or not is_player_targetable():
		return null
	var best: Node3D = null
	var best_score: float = -1.0
	for e in _agents:
		if e == null or not is_instance_valid(e) or not e.is_alive():
			continue
		if _token_holders.has(e.get_instance_id()):
			continue
		var ok: Variant = e.call(&"can_accept_sync")
		if not (ok is bool and bool(ok)):
			continue
		var eye: Vector3 = e.global_position + Vector3(0.0, 1.3, 0.0)
		if not has_los(eye, _player_aim):
			continue
		var d: float = e.global_position.distance_to(_player_pos)
		var role_v: Variant = e.get("role")
		var bonus: float = 4.0 if (role_v == &"lancer" or role_v == &"seer") else 1.5
		var score: float = 30.0 - d + bonus + randf() * 2.5
		if score > best_score:
			best_score = score
			best = e
	if best == null:
		return null
	var ordered: Variant = best.call(&"order_sync_shot", delay)
	if ordered is bool and bool(ordered):
		_sync_partner_id = best.get_instance_id()
		return best
	return null


func get_sync_partner() -> Node3D:
	if _sync_partner_id == 0:
		return null
	var o: Object = instance_from_id(_sync_partner_id)
	if o is Node3D and is_instance_valid(o):
		return o as Node3D
	return null


# ---------------------------------------------------------------------------
# Enemy event callbacks
# ---------------------------------------------------------------------------
func on_enemy_damaged(who: Node) -> void:
	hits_taken_total += 1
	# Damaging the caller during a maneuver telegraph builds toward a disrupt.
	if _swarm != null:
		_swarm.on_enemy_damaged(who)


func notify_shot_fired(who: Node, bullet: Node) -> void:
	shots_fired_total += 1
	var key: StringName = &"unknown"
	if who != null and is_instance_valid(who):
		var role_v: Variant = who.get("role")
		if role_v is StringName:
			key = role_v as StringName
	shots_fired_by_role[key] = int(shots_fired_by_role.get(key, 0)) + 1
	# Squad plasma passes through live seeker orbs (no friendly fire).
	if _swarm != null and bullet != null:
		_swarm.add_bullet_exceptions(bullet)


func on_boss_health_changed(boss: Node) -> void:
	if _leader_dead or boss == null or boss != _boss or not is_instance_valid(boss):
		return
	var hp_val: Variant = boss.get("health")
	var max_val: Variant = boss.get("max_health")
	var hp: float = float(hp_val) if (hp_val is int or hp_val is float) else 0.0
	var mx: float = float(max_val) if (max_val is int or max_val is float) else 1.0
	if hp <= 0.0:
		return
	var ratio: float = hp / maxf(mx, 1.0)
	var stage: int = 0
	if ratio <= BOSS_HURT_STAGE_2_RATIO:
		stage = 2
	elif ratio <= BOSS_HURT_STAGE_1_RATIO:
		stage = 1
	# Near-death sliver always counts as stage 2 once stage 1 fired.
	if _boss_hurt_stage == 1 and stage == 1 and ratio <= BOSS_HURT_STAGE_2_RATIO + 0.001:
		stage = 2
	if stage <= _boss_hurt_stage:
		return
	_boss_hurt_stage = stage
	_play_boss_voice(&"city_boss_hurt")
	if stage >= 2:
		_enraged = true
		if boss.has_method(&"set_enraged"):
			boss.call(&"set_enraged", true)
	_regroup_agents(REGROUP_ON_BOSS_HURT if stage == 1 else 1.5)


func on_enemy_killed(who: Node) -> void:
	if who == null or not is_instance_valid(who):
		return
	if not _enemies.has(who):
		return
	var id: int = who.get_instance_id()
	if _dead_ids.has(id):
		return
	_dead_ids[id] = true
	_token_holders.erase(id)
	# Any loss breaks a running swarm formation safely before the regroup.
	if _swarm != null:
		_swarm.on_member_killed(who)
	var boss_flag: Variant = who.get("is_boss")
	if who == _boss or (boss_flag is bool and bool(boss_flag)):
		_clear_barrage_reservation()
		_on_leader_killed(who)
	else:
		# An ally just went down: the rest of the squad breaks contact and
		# regroups for a moment before resuming coordinated pressure.
		_regroup_agents(REGROUP_ON_ALLY_DEATH)
	_check_squad_defeated()


func _on_leader_killed(_boss: Node) -> void:
	if _leader_dead:
		return
	_leader_dead = true
	_clear_barrage_reservation()
	_taunt_at = -1.0
	_sync_partner_id = 0
	if not _swarm_voice_played:
		_swarm_voice_played = true  # never queue the swarm line after the leader dies
	_play_boss_voice(&"city_boss_death")
	# Brief shock, then the remaining agents keep fighting (enraged cadence)
	# until every one of them is destroyed.
	_regroup_agents(REGROUP_ON_LEADER_DEATH)
	_enraged = true


func _regroup_agents(duration: float) -> void:
	_regroup_count += 1
	# Regroup breaks any running swarm pattern first (telegraphs fizzle, orbs
	# vanish) so the retreat order never fights a hold/pounce override.
	if _swarm != null:
		_swarm.cancel_all(&"regroup")
	_revoke_all_tokens()
	for e in _agents:
		if e != null and is_instance_valid(e) and e.is_alive() and e.has_method(&"order_regroup"):
			e.call(&"order_regroup", duration)


func _check_squad_defeated() -> void:
	if _squad_defeated:
		return
	var alive: int = 0
	for e in _enemies:
		if e != null and is_instance_valid(e) and e.is_alive():
			alive += 1
	if alive > 0:
		return
	_squad_defeated = true
	_squad_active = false
	_ended = true
	if _swarm != null:
		_swarm.cancel_all(&"defeated", false)
	_revoke_all_tokens()
	if not _defeat_notified:
		_defeat_notified = true
		_notify_world(&"notify_squad_defeated")
		squad_defeated.emit()


# ---------------------------------------------------------------------------
# Briefing / speech timeline (process time)
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if not _started or _ended:
		return
	_elapsed += delta
	if not _squad_active and _elapsed >= _activate_at:
		_activate_squad()
	if _squad_active:
		_tick_voice()
	if _swarm != null:
		_swarm.tick(delta, _elapsed)


func _activate_squad() -> void:
	if _squad_active:
		return
	_squad_active = true
	for e in _enemies:
		if e != null and is_instance_valid(e) and e.is_alive():
			e.call(&"set_active")
	_swarm_voice_at = _elapsed + SWARM_VOICE_DELAY
	_swarm_voice_deadline = _swarm_voice_at + 6.0
	_swarm_voice_played = false
	_taunt_at = _elapsed + TAUNT_FIRST_DELAY
	_taunt_deadline = _taunt_at + 6.0
	if _swarm != null:
		_swarm.on_squad_activated(_elapsed)


func _boss_alive() -> bool:
	return _boss != null and is_instance_valid(_boss) and _boss.is_alive()


func _tick_voice() -> void:
	# Swarm reveal line: a few seconds after the squad goes ACTIVE. GameAudio
	# queues it behind the longer spawn line (priority spawn > swarm), so it
	# plays right after that without overlapping; the skip flag only prevents
	# a swarm line from being queued once the leader is already dead.
	if not _swarm_voice_played and _swarm_voice_at > 0.0 and _elapsed >= _swarm_voice_at:
		_swarm_voice_played = true
		if _boss_alive():
			_play_boss_voice(&"city_boss_swarm")

	# Periodic taunt (~19-24 s apart), skipped while any boss line is speaking
	# or whenever the leader is gone.
	if _taunt_at > 0.0 and _elapsed >= _taunt_at:
		if not _boss_alive():
			_taunt_at = -1.0
		elif _voice_busy():
			if _elapsed < _taunt_deadline:
				_taunt_at = _elapsed + 1.2
			else:
				_taunt_at = _elapsed + randf_range(TAUNT_INTERVAL_MIN, TAUNT_INTERVAL_MAX)
				_taunt_deadline = _taunt_at + 6.0
		else:
			_play_boss_voice(&"city_boss_taunt")
			_taunt_at = _elapsed + randf_range(TAUNT_INTERVAL_MIN, TAUNT_INTERVAL_MAX)
			_taunt_deadline = _taunt_at + 6.0


func _voice_busy() -> bool:
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga == null or not ga.has_method(&"is_boss_voice_playing"):
		return false
	var v: Variant = ga.call(&"is_boss_voice_playing")
	return v is bool and bool(v)


## Defensive boss-voice call. Skips silently when GameAudio is absent, has no
## play_boss_voice(), or its boss-voice tables exist but do not list this city
## line yet (avoids unknown-line warnings on older audio builds).
func _play_boss_voice(key: StringName, volume_db: float = 0.0) -> bool:
	_last_voice_log.append(key)
	if not is_inside_tree():
		return false
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga == null or not ga.has_method(&"play_boss_voice"):
		return false
	var scr: Script = ga.get_script() as Script
	if scr != null:
		var consts: Dictionary = scr.get_script_constant_map()
		var has_voice_table: bool = false
		var key_listed: bool = false
		for k in consts.keys():
			var v: Variant = consts[k]
			if v is Dictionary:
				if (v as Dictionary).has(key):
					key_listed = true
					break
				var ks: String = String(k)
				if ks.contains("VOICE") or ks.contains("BOSS"):
					has_voice_table = true
		if has_voice_table and not key_listed:
			return false
	ga.call(&"play_boss_voice", key, volume_db)
	return true


# ---------------------------------------------------------------------------
# Role definitions (tuning lives here)
# ---------------------------------------------------------------------------
func _agent_cfgs() -> Dictionary:
	var vanguard := {
		"role": &"vanguard", "health": 6, "visual_scale": 0.84,
		"capsule_radius": 0.37, "capsule_height": 1.68, "lock_height": 1.0, "core_height": 0.94,
		"muzzle_side": 0.25, "muzzle_height": 1.06, "muzzle_forward": 0.67, "core_size": 0.095,
		"move_speed": 5.9, "strafe_speed": 4.3, "accel": 24.0,
		"slot_angle": 72.0, "slot_radius": 8.2, "orbit_amp": 13.0, "orbit_period": 3.6, "orbit_phase": 0.4,
		"lead": 0.08, "cutoff_lead": 0.0, "max_attack_range": 17.0, "min_attack_range": 2.4,
		"telegraph_time": 0.55, "burst_count": 2, "burst_gap": 0.32,
		"fire_interval_min": 2.7, "fire_interval_max": 3.3, "bullet_speed": 17.5, "aim_jitter_deg": 1.6,
		"retreat_health_frac": 0.4, "retreat_time": 3.0, "bullet_scale": 1.0,
		"armor_tint": Color(0.46, 0.2, 0.09), "glow_tint": Color(1.0, 0.42, 0.08),
		"emitter_color": Color(1.0, 0.45, 0.1), "rim_energy": 0.95, "idle_light_energy": 0.75, "orbit_sign": 1.0,
	}
	var lancer := {
		"role": &"lancer", "health": 6, "visual_scale": 0.83,
		"capsule_radius": 0.37, "capsule_height": 1.66, "lock_height": 0.99, "core_height": 0.93,
		"muzzle_side": 0.25, "muzzle_height": 1.04, "muzzle_forward": 0.67, "core_size": 0.095,
		"move_speed": 5.65, "strafe_speed": 4.0, "accel": 25.0,
		"slot_angle": 138.0, "slot_radius": 12.5, "orbit_amp": 9.0, "orbit_period": 4.6, "orbit_phase": 1.3,
		"lead": 0.16, "cutoff_lead": 0.0, "max_attack_range": 24.0, "min_attack_range": 3.0,
		"telegraph_time": 0.62, "burst_count": 1, "burst_gap": 0.0,
		"fire_interval_min": 2.4, "fire_interval_max": 3.0, "bullet_speed": 20.0, "aim_jitter_deg": 1.2,
		"retreat_health_frac": 0.4, "retreat_time": 3.0, "bullet_scale": 1.0,
		"armor_tint": Color(0.25, 0.14, 0.4), "glow_tint": Color(0.8, 0.3, 1.0),
		"emitter_color": Color(0.78, 0.3, 1.0), "rim_energy": 0.95, "idle_light_energy": 0.75, "orbit_sign": -1.0,
	}
	var warden := {
		"role": &"warden", "health": 7, "visual_scale": 0.86,
		"capsule_radius": 0.39, "capsule_height": 1.73, "lock_height": 1.03, "core_height": 0.98,
		"muzzle_side": 0.26, "muzzle_height": 1.09, "muzzle_forward": 0.69, "core_size": 0.105,
		"move_speed": 4.5, "strafe_speed": 3.3, "accel": 21.0,
		"slot_angle": -36.0, "slot_radius": 15.0, "orbit_amp": 6.0, "orbit_period": 5.4, "orbit_phase": 2.2,
		"lead": 0.36, "cutoff_lead": 0.0, "max_attack_range": 30.0, "min_attack_range": 3.2,
		"telegraph_time": 0.74, "burst_count": 2, "burst_gap": 0.44,
		"fire_interval_min": 3.0, "fire_interval_max": 3.7, "bullet_speed": 21.0, "aim_jitter_deg": 1.4,
		"retreat_health_frac": 0.4, "retreat_time": 3.0, "bullet_scale": 1.04,
		"armor_tint": Color(0.1, 0.27, 0.34), "glow_tint": Color(0.2, 0.75, 1.0),
		"emitter_color": Color(0.18, 0.78, 1.0), "rim_energy": 0.9, "idle_light_energy": 0.8, "orbit_sign": 1.0,
	}
	var seer := {
		"role": &"seer", "health": 5, "visual_scale": 0.82,
		"capsule_radius": 0.36, "capsule_height": 1.63, "lock_height": 0.97, "core_height": 0.915,
		"muzzle_side": 0.24, "muzzle_height": 1.03, "muzzle_forward": 0.66, "core_size": 0.095,
		"move_speed": 5.5, "strafe_speed": 4.2, "accel": 25.0,
		"slot_angle": -125.0, "slot_radius": 11.0, "orbit_amp": 10.0, "orbit_period": 3.9, "orbit_phase": 2.9,
		"lead": 0.22, "cutoff_lead": 0.55, "max_attack_range": 22.0, "min_attack_range": 2.8,
		"telegraph_time": 0.58, "burst_count": 1, "burst_gap": 0.0,
		"fire_interval_min": 2.5, "fire_interval_max": 3.1, "bullet_speed": 19.0, "aim_jitter_deg": 1.3,
		"retreat_health_frac": 0.4, "retreat_time": 3.0, "bullet_scale": 1.0,
		"armor_tint": Color(0.35, 0.3, 0.1), "glow_tint": Color(1.0, 0.85, 0.2),
		"emitter_color": Color(1.0, 0.8, 0.22), "rim_energy": 0.9, "idle_light_energy": 0.8, "orbit_sign": 1.0,
	}
	return {&"vanguard": vanguard, &"lancer": lancer, &"warden": warden, &"seer": seer}
