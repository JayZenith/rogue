extends RefCounted
## City swarm director: turns the 1v5 squad from alternating shots into a real
## coordinated swarm with telegraphed, dodgeable formations.
##
## Two layers of patterns, never overlapping each other:
##  - Leader-called maneuvers (CityBoss alive): ENCIRCLE (pincer volley from
##    flanking slots), CROSSFIRE (two flankers fire crossing lane traps with
##    offset side lanes), DIVE (rusher pounce pack with telegraphed landing
##    rings; the second pouncer cuts off the player's escape vector) and
##    GRID LOCK (Warden + relay helper lay down a burst grid: centre blast,
##    then a delayed outer ring with a safe annulus between them).
##  - Solo signatures (one at a time, for the owning role): Vanguard pounce,
##    Lancer triple lane, Warden rolling suppression waves (jump or step out),
##    Seer homing seeker orbs (shootable / lock-free).
##
## Fairness rules enforced here:
##  - at most ONE swarm pattern at a time; during a leader maneuver all normal
##    fire tokens are blocked, during a solo signature the token budget drops
##    to 1 (so the player faces the pattern + at most one regular volley);
##  - every pattern has a >= 1.0 s pre-attack telegraph (rings/lanes/links +
##    charge SFX) and no on-screen text;
##  - ground blasts/waves miss a player who is more than 2.6 m / 1.55 m above
##    the ground (jump or charged rocket-jump clears them);
##  - a stationary player can only eat 1-2 hits per pattern (offset/pincer
##    lanes and non-overlapping rings);
##  - damaging the leader twice during a telegraph DISRUPTS (cancels) the
##    maneuver; killing the leader or ANY squad member breaks the formation
##    safely (telegraphs fizzle, pending blasts are cancelled, an already
##    airborne pounce lands without its blast, orbs are dismissed);
##  - mercy gaps after every pattern and after every player hit; no new
##    pattern starts while the squad regroups or the player is dead.

const SwarmFx = preload("res://city/city_swarm_fx.gd")
const SwarmOrbScript = preload("res://city/city_swarm_orb.gd")
const CityFx = preload("res://city/city_combat_fx.gd")
const BulletScene = preload("res://player/bullet/bullet.tscn")

const MANEUVER_ORDER: Array = [&"encircle", &"crossfire", &"dive", &"grid_lock"]
const ROLE_SIGNATURE: Dictionary = {
	&"vanguard": &"pounce", &"lancer": &"lanes", &"warden": &"wave", &"seer": &"seekers",
}
const ROLE_COLORS: Dictionary = {
	&"leader": Color(1.0, 0.08, 0.05),
	&"vanguard": Color(1.0, 0.14, 0.08),
	&"lancer": Color(0.95, 0.06, 0.14),
	&"warden": Color(1.0, 0.2, 0.12),
	&"seer": Color(1.0, 0.1, 0.18),
}

# --- Scheduling / fairness --------------------------------------------------
const FIRST_MANEUVER_DELAY: float = 5.2
const FIRST_SOLO_DELAY: float = 3.6
const SOLO_GRACE_AFTER_MANEUVER: float = 3.2
const MANEUVER_COOLDOWN_MIN: float = 8.8
const MANEUVER_COOLDOWN_MAX: float = 11.2
const MANEUVER_COOLDOWN_ENRAGED_MULT: float = 0.82
const SOLO_COOLDOWN_MIN: float = 6.6
const SOLO_COOLDOWN_MAX: float = 8.6
const SOLO_COOLDOWN_LAST_AGENT: float = 5.4
const SOLO_COOLDOWN_TWO_AGENTS: float = 6.2
const ROLE_SOLO_CD_MIN: float = 12.0
const ROLE_SOLO_CD_MAX: float = 15.5
const END_MERCY_GAP: float = 1.3
const END_MERCY_GAP_SOLO: float = 0.9
const HIT_EXTRA_DELAY: float = 1.1
const HIT_BLOCK_AFTER: float = 0.45
const DISRUPT_HITS: int = 2
const DISRUPT_COOLDOWN: float = 4.6
const KILL_REGROUP_SOLO_DELAY: float = 3.6
const KILL_REGROUP_MANEUVER_DELAY: float = 4.4

# --- ENCIRCLE (leader maneuver) ---------------------------------------------
const ENCIRCLE_TELEGRAPH: float = 1.45
const ENCIRCLE_RADIUS: float = 9.5
const ENCIRCLE_PINCE_OFFSET: float = 2.7
const ENCIRCLE_LINGER: float = 1.05
const ENCIRCLE_BOLT_SPEED: float = 20.5
const ENCIRCLE_MAX_START_DIST: float = 17.0
const ENCIRCLE_MAX_FIRE_DIST: float = 18.5

# --- CROSSFIRE / lanes ------------------------------------------------------
const CROSSFIRE_TELEGRAPH: float = 1.35
const CROSSFIRE_LINGER: float = 1.0
const CROSSFIRE_MAX_START_DIST: float = 21.0
const LANE_TELEGRAPH: float = 1.3
const LANE_LINGER: float = 0.9
const LANE_WIDTH: float = 1.3
const LANE_SPEED: float = 25.0
const LANE_OFFSET: float = 3.2
const LANE_MAX_LEN: float = 30.0
const LANE_SIDE_DELAY: float = 0.16
const LANE_MAX_ENGAGE_DIST: float = 20.0

# --- DIVE / pounce ----------------------------------------------------------
const DIVE_TELEGRAPH: float = 1.2
const DIVE_FLIGHT: float = 0.62
const DIVE_RECOVER: float = 1.35
const DIVE_RADIUS: float = 3.1
const DIVE_BLAST_DMG: float = 13.0
const DIVE_HEIGHT: float = 2.6
const DIVE_KNOCK: float = 14.0
const DIVE_CUTOFF_DIST: float = 4.9
const DIVE_LINGER: float = 0.2
const DIVE_MAX_START_DIST: float = 12.5
const POUNCE_SOLO_TELEGRAPH: float = 1.1
const POUNCE_SOLO_FLIGHT: float = 0.6
const POUNCE_SOLO_RECOVER: float = 1.25
const POUNCE_SOLO_RADIUS: float = 2.9
const POUNCE_SOLO_DMG: float = 12.0
const POUNCE_SOLO_MAX_DIST: float = 12.5

# --- GRID LOCK --------------------------------------------------------------
const GRID_TELEGRAPH: float = 1.2
const GRID_RING_DELAY: float = 0.95
const GRID_LINGER: float = 0.55
const GRID_RADIUS: float = 2.45
const GRID_RING_DIST: float = 6.0
const GRID_DMG: float = 11.0
const GRID_HEIGHT: float = 2.6
const GRID_KNOCK: float = 10.0
const GRID_COL_HEIGHT: float = 5.0

# --- Warden suppression wave ------------------------------------------------
const WAVE_TELEGRAPH: float = 1.0
const WAVE_SPEED: float = 11.5
const WAVE_MAX_LEN: float = 24.0
const WAVE_HALF_WIDTH: float = 1.25
const WAVE_HEIGHT: float = 1.55
const WAVE_FRONT: float = 0.55
const WAVE_STAGGER: float = 0.6
const WAVE_OFFSET: float = 3.4
const WAVE_LINGER: float = 0.25
const WAVE_MAX_ENGAGE_DIST: float = 21.0

# --- Seer seeker orbs -------------------------------------------------------
const SEEKER_TELEGRAPH: float = 1.05
const SEEKER_COUNT: int = 3
const SEEKER_STAGGER: float = 0.34
const SEEKER_SPEED: float = 6.4
const SEEKER_TURN_DEG: float = 62.0
const SEEKER_LIFE: float = 4.2
const SEEKER_ARM: float = 0.2
const SEEKER_LINGER: float = 0.25
const SEEKER_HIT_RADIUS: float = 0.72
const SEEKER_MAX_ENGAGE_DIST: float = 22.0


class ActivePattern:
	var kind: StringName = &"maneuver"
	var name: StringName = &""
	var id: int = 0
	var t: float = 0.0
	var telegraph_time: float = 1.0
	var end_t: float = 1.5
	var telegraph_done: bool = false
	var fired: bool = false
	var fired_count: int = 0
	var player_hits: int = 0
	var leader: Node3D = null
	var caster: Node3D = null
	var agents: Array = []
	var links: Array = []
	var markers: Array = []
	var lanes: Array = []
	var pouncers: Array = []
	var bursts: Array = []
	var waves: Array = []
	var orb_spawns: Array = []
	var orb_owner: Node3D = null
	var encircle: Array = []
	var center: Vector3 = Vector3.ZERO
	var hits_leader: int = 0
	var grid_stage: int = 0


var enc: Node = null
var _elapsed: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _active: ActivePattern = null
var _seq: int = 0
var _maneuver_idx: int = 0
var _activated: bool = false
var _next_maneuver_at: float = FIRST_MANEUVER_DELAY
var _next_solo_at: float = FIRST_SOLO_DELAY
var _hit_block_until: float = -1.0
var _role_ready_at: Dictionary = {}
var _wave_side: int = 1
var _orbs: Array = []

# --- Stats / introspection (used by tuning + tests) -------------------------
var maneuvers_started: int = 0
var maneuvers_completed: int = 0
var maneuvers_cancelled: int = 0
var maneuvers_disrupted: int = 0
var solos_started: int = 0
var solos_completed: int = 0
var solos_cancelled: int = 0
var orbs_spawned: int = 0
var orbs_shot_down: int = 0
var orbs_hit_player: int = 0
var patterns_by_name: Dictionary = {}
var event_log: Array = []


func setup(p_encounter: Node) -> void:
	enc = p_encounter
	_rng.randomize()
	_elapsed = 0.0
	_active = null
	_activated = false
	_orbs.clear()
	_role_ready_at.clear()
	_next_maneuver_at = FIRST_MANEUVER_DELAY
	_next_solo_at = FIRST_SOLO_DELAY
	_hit_block_until = -1.0
	_wave_side = 1
	_maneuver_idx = 0


# ---------------------------------------------------------------------------
# Hooks called by the encounter
# ---------------------------------------------------------------------------
func on_squad_activated(elapsed: float) -> void:
	_elapsed = elapsed
	_activated = true
	_next_maneuver_at = elapsed + FIRST_MANEUVER_DELAY
	_next_solo_at = elapsed + FIRST_SOLO_DELAY
	for role in ROLE_SIGNATURE.keys():
		_role_ready_at[role] = 0.0


func blocks_normal_fire() -> bool:
	return _active != null and _active.kind == &"maneuver"


## Normal shooters allowed alongside whatever swarm pattern is running.
func get_token_cap() -> int:
	if _active != null and _active.kind == &"maneuver":
		return 0
	if _active != null or _live_orb_count() > 0:
		return 1
	return 2


func has_active() -> bool:
	return _active != null


func is_maneuver_active() -> bool:
	return _active != null and _active.kind == &"maneuver"


func is_solo_active() -> bool:
	return _active != null and _active.kind == &"solo"


func get_active_name() -> StringName:
	return _active.name if _active != null else &""


func is_telegraphing() -> bool:
	if _active == null:
		return false
	return not _active.telegraph_done and _active.t < _active.telegraph_time


func get_blocking_rids() -> Array[RID]:
	var out: Array[RID] = []
	for o in _orbs:
		if o == null or not is_instance_valid(o):
			continue
		if not (o is CollisionObject3D) or (o as Node).is_queued_for_deletion():
			continue
		if bool(o.call(&"is_destroyed")):
			continue
		out.append((o as CollisionObject3D).get_rid())
	return out


func add_bullet_exceptions(bullet: Node) -> void:
	if bullet == null or not (bullet is CollisionObject3D):
		return
	for o in _orbs:
		if o != null and is_instance_valid(o) and o is CollisionObject3D and not (o as Node).is_queued_for_deletion():
			(bullet as CollisionObject3D).add_collision_exception_with(o as CollisionObject3D)


## Called when a squad member dies (before the encounter regroups the rest).
func on_member_killed(who: Node) -> void:
	if _active != null:
		var is_leader: bool = (who == _active.leader) or bool(who.get("is_boss"))
		_finish_active(false, &"leader_killed" if is_leader else &"ally_killed")
	_dismiss_all_orbs()
	_next_maneuver_at = maxf(_next_maneuver_at, _elapsed + KILL_REGROUP_MANEUVER_DELAY)
	_next_solo_at = maxf(_next_solo_at, _elapsed + KILL_REGROUP_SOLO_DELAY)


func on_enemy_damaged(who: Node) -> void:
	var p: ActivePattern = _active
	if p == null or p.kind != &"maneuver" or p.telegraph_done or p.t >= p.telegraph_time:
		return
	if who == null or who != p.leader:
		return
	p.hits_leader += 1
	if p.hits_leader >= DISRUPT_HITS:
		var pname: StringName = p.name
		maneuvers_disrupted += 1
		_log_event("disrupt", pname, &"maneuver")
		_finish_active(false, &"disrupted")
		# Broken formation: the next maneuver is delayed less than a normal full cycle.
		_next_maneuver_at = _elapsed + DISRUPT_COOLDOWN
		_next_solo_at = maxf(_next_solo_at, _elapsed + 2.0)
		var host: Node = _fx_host()
		if p.leader != null and is_instance_valid(p.leader) and host != null:
			CityFx.spawn_pulse(host, p.leader.global_position + Vector3(0.0, float(p.leader.get("core_height")) + 0.25, 0.0), Color(1.0, 0.86, 0.62), 1.25, 0.3)
		_play_sfx(&"whoosh", -6.0, 0.55)


func on_player_hit() -> void:
	_hit_block_until = _elapsed + HIT_BLOCK_AFTER
	_next_maneuver_at = maxf(_next_maneuver_at, _elapsed + HIT_EXTRA_DELAY)
	_next_solo_at = maxf(_next_solo_at, _elapsed + HIT_EXTRA_DELAY)


## Cancel any running pattern/orbs (regroup, leader death, player death, defeat).
func cancel_all(reason: StringName = &"cancelled", mercy: bool = true) -> void:
	if _active != null:
		_finish_active(false, reason, mercy)
	_dismiss_all_orbs()
	if mercy:
		enc.set(&"_mercy_until", maxf(float(enc.get(&"_mercy_until")), _elapsed + END_MERCY_GAP - 0.05))


# ---------------------------------------------------------------------------
# Per-frame tick (driven from the encounter's _process so timers share _elapsed)
# ---------------------------------------------------------------------------
func tick(delta: float, elapsed: float) -> void:
	_elapsed = elapsed
	_prune_orbs()
	if not _activated:
		return
	if not bool(enc.call(&"is_squad_active")) or bool(enc.call(&"is_squad_defeated")):
		if _active != null:
			_finish_active(false, &"inactive", false)
		_dismiss_all_orbs()
		return
	if _active != null:
		if not bool(enc.call(&"is_player_targetable")):
			_finish_active(false, &"player_untargetable", false)
			_dismiss_all_orbs()
			return
		_tick_active(delta)
		return
	if not bool(enc.call(&"is_player_targetable")):
		_dismiss_all_orbs()
		return
	if int(enc.call(&"get_alive_count")) <= 0:
		return
	if _elapsed < _hit_block_until:
		return
	if _elapsed >= _next_maneuver_at and _boss() != null:
		if _try_start_maneuver():
			return
	if _elapsed >= _next_solo_at:
		_try_start_solo()


func _tick_active(delta: float) -> void:
	var p: ActivePattern = _active
	if p == null:
		return
	p.t += delta
	match p.name:
		&"encircle":
			_tick_encircle(p, delta)
		&"crossfire":
			_tick_crossfire(p, delta)
		&"dive", &"pounce":
			_tick_dive(p, delta)
		&"grid_lock":
			_tick_grid_lock(p, delta)
		&"lanes":
			_tick_lanes(p, delta)
		&"wave":
			_tick_wave(p, delta)
		&"seekers":
			_tick_seekers(p, delta)
	if _active == p and p.t >= p.end_t:
		_finish_active(true)


# ---------------------------------------------------------------------------
# Scheduling
# ---------------------------------------------------------------------------
func _try_start_maneuver() -> bool:
	for k in MANEUVER_ORDER.size():
		var idx: int = (_maneuver_idx + k) % MANEUVER_ORDER.size()
		var mname: StringName = MANEUVER_ORDER[idx] as StringName
		if _start_maneuver(mname):
			_maneuver_idx = (idx + 1) % MANEUVER_ORDER.size()
			return true
	return false


func _start_maneuver(mname: StringName) -> bool:
	var boss: Node3D = _boss()
	if boss == null:
		return false
	if _boss_actively_firing():
		_next_maneuver_at = _elapsed + 0.45
		return false
	var p := ActivePattern.new()
	p.kind = &"maneuver"
	p.name = mname
	p.leader = boss
	var ok: bool = false
	match mname:
		&"encircle":
			ok = _setup_encircle(p)
		&"crossfire":
			ok = _setup_crossfire(p)
		&"dive":
			ok = _setup_dive(p, false, null)
		&"grid_lock":
			ok = _setup_grid_lock(p)
	if not ok:
		_next_maneuver_at = _elapsed + 1.0
		return false
	_commit_start(p)
	return true


func _try_start_solo() -> bool:
	if _boss_actively_firing():
		_next_solo_at = _elapsed + 0.5
		return false
	var cands: Array = []
	for ag in _alive_agents():
		if not bool(ag.call(&"can_join_swarm")):
			continue
		if int(ag.get("_phase")) != 0:
			continue
		var role: StringName = StringName(ag.get("role"))
		if not ROLE_SIGNATURE.has(role):
			continue
		if _elapsed < float(_role_ready_at.get(role, 0.0)):
			continue
		cands.append(ag)
	if cands.is_empty():
		_next_solo_at = _elapsed + 0.8
		return false
	var best: Node3D = null
	var best_t: float = INF
	for ag in cands:
		var role2: StringName = StringName(ag.get("role"))
		var rt: float = float(_role_ready_at.get(role2, 0.0)) + _rng.randf() * 1.5
		if rt < best_t:
			best_t = rt
			best = ag as Node3D
	if best == null:
		return false
	if _start_solo_for(best):
		return true
	_next_solo_at = _elapsed + 0.8
	return false


func _start_solo_for(ag: Node3D) -> bool:
	if ag == null or not is_instance_valid(ag) or not bool(ag.call(&"is_alive")):
		return false
	var role: StringName = StringName(ag.get("role"))
	if not ROLE_SIGNATURE.has(role):
		return false
	var sname: StringName = ROLE_SIGNATURE[role] as StringName
	var p := ActivePattern.new()
	p.kind = &"solo"
	p.name = sname
	p.caster = ag
	var ok: bool = false
	match sname:
		&"pounce":
			ok = _setup_dive(p, true, ag)
		&"lanes":
			ok = _setup_lanes(p)
		&"wave":
			ok = _setup_wave(p)
		&"seekers":
			ok = _setup_seekers(p)
	if not ok:
		_role_ready_at[role] = _elapsed + 1.5
		return false
	_role_ready_at[role] = _elapsed + _rng.randf_range(ROLE_SOLO_CD_MIN, ROLE_SOLO_CD_MAX)
	_commit_start(p)
	return true


func _commit_start(p: ActivePattern) -> void:
	_seq += 1
	p.id = _seq
	_active = p
	var host: Node = _fx_host()
	if p.kind == &"maneuver":
		maneuvers_started += 1
		_count(p.name, "started")
		_log_event("start", p.name, p.kind)
		if p.leader != null and is_instance_valid(p.leader) and host != null:
			CityFx.spawn_pulse(host, p.leader.global_position + Vector3(0.0, float(p.leader.get("core_height")) + 0.35, 0.0), ROLE_COLORS[&"leader"], 1.15, 0.32)
		match p.name:
			&"encircle":
				_play_sfx(&"blast_charge", -6.0, 0.86)
			&"crossfire":
				_play_sfx(&"laser_charge", -6.0, 0.82)
			&"dive":
				_play_sfx(&"whoosh", -5.0, 0.62)
				_play_sfx(&"blast_charge", -9.0, 1.14)
			&"grid_lock":
				_play_sfx(&"blast_charge", -5.0, 0.72)
	else:
		# Solo signatures run alongside at most ONE regular volley: drop any
		# pair of tokens already in flight so the cap holds from frame one.
		_trim_tokens_for_solo()
		solos_started += 1
		_count(p.name, "started")
		_log_event("start", p.name, p.kind)
		if p.caster != null and is_instance_valid(p.caster) and host != null:
			CityFx.spawn_pulse(host, p.caster.global_position + Vector3(0.0, float(p.caster.get("core_height")) + 0.2, 0.0), _agent_color(p.caster), 0.72, 0.26)
		match p.name:
			&"pounce":
				_play_sfx(&"blast_charge", -7.0, 1.12)
			&"lanes":
				_play_sfx(&"laser_charge", -7.0, 1.05)
			&"wave":
				_play_sfx(&"laser_charge", -8.0, 0.72)
				_play_sfx(&"whoosh", -7.0, 0.7)
			&"seekers":
				_play_sfx(&"laser_charge", -7.0, 0.9)


## Ends the active pattern. `completed` = ran to its natural end; otherwise it
## was cancelled (fizzle telegraphs, cancel pending damage, safe agent exits).
func _finish_active(completed: bool, reason: StringName = &"", set_mercy: bool = true) -> void:
	var p: ActivePattern = _active
	if p == null:
		return
	_active = null
	# Agents: normal finish ends the hold/recover; cancel aborts holds and lets
	# already-airborne pounces land harmlessly (callback cleared by the agent).
	for a in p.agents:
		if a == null or not is_instance_valid(a):
			continue
		if completed:
			a.call(&"end_swarm_mode")
		else:
			a.call(&"cancel_swarm_mode")
	for m in p.markers:
		if m != null and is_instance_valid(m):
			m.call(&"fizzle")
	for ld in p.lanes:
		var lnode = ld.get("node")
		if lnode != null and is_instance_valid(lnode):
			lnode.call(&"fizzle")
	for l in p.links:
		var ln = l.get("node")
		if ln != null and is_instance_valid(ln):
			ln.call(&"release", 0.2)
	p.links.clear()
	for w in p.waves:
		if not bool(w["stopped"]):
			_stop_wave(p, w, false)
	for b in p.bursts:
		b["done"] = true
	# Counters / log
	if p.kind == &"maneuver":
		if completed:
			maneuvers_completed += 1
			_count(p.name, "completed")
			_log_event("complete", p.name, p.kind)
		else:
			maneuvers_cancelled += 1
			_count(p.name, "cancelled")
			_log_event("cancel", p.name, p.kind, String(reason))
	else:
		if completed:
			solos_completed += 1
			_count(p.name, "completed")
			_log_event("complete", p.name, p.kind)
		else:
			solos_cancelled += 1
			_count(p.name, "cancelled")
			_log_event("cancel", p.name, p.kind, String(reason))
	if not set_mercy:
		return
	var mercy_now: float = float(enc.get(&"_mercy_until"))
	if p.kind == &"maneuver":
		enc.set(&"_mercy_until", maxf(mercy_now, _elapsed + END_MERCY_GAP - 0.05))
		var cd: float = _rng.randf_range(MANEUVER_COOLDOWN_MIN, MANEUVER_COOLDOWN_MAX)
		if bool(enc.call(&"is_squad_enraged")):
			cd *= MANEUVER_COOLDOWN_ENRAGED_MULT
		if not completed:
			cd = minf(cd, 7.4)
		_next_maneuver_at = _elapsed + maxf(cd, END_MERCY_GAP + 1.2)
		_next_solo_at = maxf(_next_solo_at, _elapsed + SOLO_GRACE_AFTER_MANEUVER)
	else:
		enc.set(&"_mercy_until", maxf(mercy_now, _elapsed + END_MERCY_GAP_SOLO - 0.05))
		var n_alive: int = int(enc.call(&"get_alive_count"))
		var scd: float = _rng.randf_range(SOLO_COOLDOWN_MIN, SOLO_COOLDOWN_MAX)
		if n_alive <= 1:
			scd = SOLO_COOLDOWN_LAST_AGENT
		elif n_alive == 2:
			scd = minf(scd, SOLO_COOLDOWN_TWO_AGENTS)
		if not completed:
			scd = minf(scd, 5.6)
		_next_solo_at = _elapsed + maxf(scd, END_MERCY_GAP_SOLO + 0.6)
		_next_maneuver_at = maxf(_next_maneuver_at, _elapsed + END_MERCY_GAP + 0.5)


# ---------------------------------------------------------------------------
# Test / tuning helpers
# ---------------------------------------------------------------------------
## Force a specific leader maneuver right now (cancels anything running).
func force_maneuver(mname: StringName) -> bool:
	if _active != null:
		_finish_active(false, &"forced", false)
	_cancel_all_fire()
	_next_maneuver_at = _elapsed
	return _start_maneuver(mname)


## Force a specific role's solo signature right now.
func force_solo(role: StringName) -> bool:
	if _active != null:
		_finish_active(false, &"forced", false)
	_cancel_all_fire()
	var ag: Node3D = null
	for e in _alive_agents():
		if StringName(e.get("role")) == role:
			ag = e
			break
	if ag == null:
		return false
	_next_solo_at = _elapsed
	return _start_solo_for(ag)


func get_state() -> Dictionary:
	var p: ActivePattern = _active
	return {
		"active": p != null,
		"name": p.name if p != null else &"",
		"kind": p.kind if p != null else &"",
		"t": p.t if p != null else 0.0,
		"telegraph_time": p.telegraph_time if p != null else 0.0,
		"telegraph_done": p.telegraph_done if p != null else false,
		"telegraphing": is_telegraphing(),
		"end_t": p.end_t if p != null else 0.0,
		"fired": p.fired if p != null else false,
		"fired_count": p.fired_count if p != null else 0,
		"player_hits": p.player_hits if p != null else 0,
		"orbs": _live_orb_count(),
		"next_maneuver_at": _next_maneuver_at,
		"next_solo_at": _next_solo_at,
		"maneuvers_started": maneuvers_started,
		"maneuvers_completed": maneuvers_completed,
		"maneuvers_cancelled": maneuvers_cancelled,
		"maneuvers_disrupted": maneuvers_disrupted,
		"solos_started": solos_started,
		"solos_completed": solos_completed,
		"solos_cancelled": solos_cancelled,
		"orbs_spawned": orbs_spawned,
		"orbs_shot_down": orbs_shot_down,
		"orbs_hit_player": orbs_hit_player,
		"elapsed": _elapsed,
	}


func get_active_fx_counts() -> Dictionary:
	var p: ActivePattern = _active
	if p == null:
		return {"markers": 0, "lanes": 0, "links": 0, "pouncers": 0, "bursts": 0, "waves": 0, "orbs": _live_orb_count()}
	var live_waves: int = 0
	for w in p.waves:
		if bool(w["spawned"]) and not bool(w["stopped"]):
			live_waves += 1
	var pending_bursts: int = 0
	for b in p.bursts:
		if not bool(b["done"]):
			pending_bursts += 1
	return {
		"markers": p.markers.size(),
		"lanes": p.lanes.size(),
		"links": p.links.size(),
		"pouncers": p.pouncers.size(),
		"bursts": pending_bursts,
		"waves": live_waves,
		"orbs": _live_orb_count(),
	}


func get_role_ready_at() -> Dictionary:
	return _role_ready_at.duplicate()


# ---------------------------------------------------------------------------
# Encounter-facing orb callbacks
# ---------------------------------------------------------------------------
func on_orb_player_hit(_orb: Node) -> void:
	orbs_hit_player += 1


func on_orb_destroyed(_orb: Node) -> void:
	orbs_shot_down += 1


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------
func _boss() -> Node3D:
	var b: Variant = enc.call(&"get_boss") if enc != null else null
	# The boss node frees itself after its corpse linger, so validate the
	# reference before any type test / method call.
	if b == null or not is_instance_valid(b):
		return null
	if not (b is Node3D) or not bool((b as Node).call(&"is_alive")):
		return null
	return b as Node3D


func _fx_host() -> Node:
	if enc == null or not is_instance_valid(enc):
		return null
	return enc.call(&"get_fx_host") as Node


func _ground_y() -> float:
	return float(enc.call(&"get_ground_y"))


func _player_ground() -> Vector3:
	var gy: float = _ground_y()
	var ppos: Vector3 = enc.call(&"get_player_pos")
	return Vector3(ppos.x, gy, ppos.z)


func _alive_agents() -> Array:
	var out: Array = []
	var v: Variant = enc.call(&"get_agents")
	if v is Array:
		for a in (v as Array):
			if a != null and is_instance_valid(a) and bool(a.call(&"is_alive")):
				out.append(a)
	return out


func _ready_agents() -> Array:
	var out: Array = []
	for a in _alive_agents():
		if bool(a.call(&"can_join_swarm")):
			out.append(a)
	return out


func _agent_color(ag: Node) -> Color:
	if ag != null and is_instance_valid(ag):
		var c: Variant = ag.get("emitter_color")
		if c is Color:
			return c as Color
	return Color(1.0, 0.14, 0.08)


func _bearing(pos: Vector3, center: Vector3) -> float:
	return atan2(pos.x - center.x, pos.z - center.z)


func _planar_dist_to_player(pos: Vector3) -> float:
	var pp: Vector3 = enc.call(&"get_player_pos")
	return Vector2(pos.x - pp.x, pos.z - pp.z).length()


func _clamp_arena(p: Vector3, margin: float = 1.6) -> Vector3:
	var c: Vector3 = enc.call(&"get_arena_center")
	var gy: float = _ground_y()
	var off := Vector3(p.x - c.x, 0.0, p.z - c.z)
	var lim: float = maxf(float(enc.call(&"get_arena_radius")) - margin, 2.0)
	if off.length() > lim:
		off = off.normalized() * lim
	return Vector3(c.x + off.x, gy, c.z + off.z)


func _safe_ground_point(p: Vector3, radius: float = 0.55, clearance: float = 0.3) -> Vector3:
	var gy: float = _ground_y()
	var base: Vector3 = _clamp_arena(Vector3(p.x, gy, p.z), 1.6)
	if bool(enc.call(&"is_point_clear", base, radius, clearance)):
		return base
	for ring in [1.3, 2.6, 3.9, 5.2]:
		for i in 8:
			var a: float = float(i) * TAU / 8.0 + float(ring) * 0.7
			var cand: Vector3 = _clamp_arena(base + Vector3(sin(a), 0.0, cos(a)) * float(ring), 1.6)
			if bool(enc.call(&"is_point_clear", cand, radius, clearance)):
				return cand
	return base


func _lane_origin_ok(origin: Vector3) -> bool:
	if not bool(enc.call(&"is_point_clear", origin, 0.36, 0.2)):
		return false
	return bool(enc.call(&"has_los", origin + Vector3(0.0, 0.25, 0.0), origin + Vector3(0.0, 1.55, 0.0)))


## Max clear travel distance along a ground lane (world geometry + arena disc).
func _lane_length(origin: Vector3, dir: Vector3, max_len: float) -> float:
	var lim: float = max_len
	var c: Vector3 = enc.call(&"get_arena_center")
	var r: float = maxf(float(enc.call(&"get_arena_radius")) - 1.7, 2.0)
	var oc := Vector3(origin.x - c.x, 0.0, origin.z - c.z)
	var b: float = oc.dot(dir)
	var cc: float = oc.dot(oc) - r * r
	if cc < 0.0:
		var disc: float = b * b - cc
		if disc > 0.0:
			var t_exit: float = -b + sqrt(disc)
			if t_exit > 0.0:
				lim = minf(lim, t_exit)
	var space: PhysicsDirectSpaceState3D = null
	if enc.has_method(&"_space"):
		space = enc.call(&"_space") as PhysicsDirectSpaceState3D
	if space != null:
		var from: Vector3 = origin + Vector3(0.0, 0.85, 0.0)
		var to: Vector3 = from + dir * lim
		var excl: Array[RID] = enc.call(&"get_enemy_rids")
		var q := PhysicsRayQueryParameters3D.create(from, to, 1, excl)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit.get("position", to)
			var d: float = Vector2(hp.x - from.x, hp.z - from.z).length()
			lim = minf(lim, maxf(d - 1.0, 0.0))
	return maxf(lim, 0.0)


func _build_lane(from: Vector3, dir: Vector3, perp: Vector3, off: float, max_len: float, t_fire: float, primary: bool, color: Color) -> Dictionary:
	var gy: float = _ground_y()
	var origin: Vector3 = Vector3(from.x, gy, from.z) + dir * 0.9 + perp * off
	if not _lane_origin_ok(origin):
		return {}
	var length: float = _lane_length(origin + dir * 0.4, dir, max_len)
	if length < 3.0:
		return {}
	return {"origin": origin, "dir": dir, "len": length, "t": t_fire, "primary": primary, "done": false, "color": color}


func _clear_all_fire() -> void:
	if enc == null:
		return
	enc.call(&"_revoke_all_tokens")
	enc.call(&"_clear_barrage_reservation")
	var b: Node3D = _boss()
	if b != null:
		b.call(&"_cancel_attack", 0.0)


func _cancel_all_fire() -> void:
	_clear_all_fire()
	enc.call(&"_revoke_all_tokens")


func _trim_tokens_for_solo() -> void:
	if enc == null:
		return
	if int(enc.call(&"get_tokens_used")) > 1:
		enc.call(&"_revoke_all_tokens")
		enc.call(&"_clear_barrage_reservation")
		var b: Node3D = _boss()
		if b != null and int(b.get("_phase")) == 1:
			b.call(&"_cancel_attack", 0.0)


func _boss_actively_firing() -> bool:
	var b: Variant = enc.call(&"get_boss") if enc != null else null
	if b == null or not is_instance_valid(b) or not (b is Node3D):
		return false
	if not bool((b as Node).call(&"is_alive")):
		return false
	var ph: int = int((b as Node).get("_phase"))
	return ph == 2 or ph == 3


func _play_sfx(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if enc == null or not is_instance_valid(enc) or not enc.is_inside_tree():
		return
	var ga: Node = enc.get_tree().root.get_node_or_null(^"GameAudio")
	if ga == null or not ga.has_method(&"play_sfx"):
		return
	var scr: Script = ga.get_script() as Script
	if scr != null:
		var consts: Dictionary = scr.get_script_constant_map()
		if consts.has("SFX_FILES"):
			var files: Variant = consts["SFX_FILES"]
			if files is Dictionary and not (files as Dictionary).has(sfx_name):
				return
	ga.call(&"play_sfx", sfx_name, volume_db, pitch)


func _count(pname: StringName, field: String) -> void:
	var key: String = String(pname)
	if not patterns_by_name.has(key):
		patterns_by_name[key] = {"started": 0, "completed": 0, "cancelled": 0, "hits": 0, "shots": 0}
	var d: Dictionary = patterns_by_name[key]
	d[field] = int(d.get(field, 0)) + 1


func _log_event(kind: String, pname: StringName, pkind: StringName, extra: String = "") -> void:
	event_log.append({"t": _elapsed, "kind": kind, "name": String(pname), "pattern_kind": String(pkind), "extra": extra, "seq": _seq})
	while event_log.size() > 128:
		event_log.pop_front()


# ---------------------------------------------------------------------------
# Orbs
# ---------------------------------------------------------------------------
func _prune_orbs() -> void:
	if _orbs.is_empty():
		return
	var i: int = _orbs.size() - 1
	while i >= 0:
		var o: Variant = _orbs[i]
		var dead: bool = o == null or not is_instance_valid(o) or not (o as Node).is_inside_tree() or (o as Node).is_queued_for_deletion()
		if not dead and o.has_method(&"is_destroyed"):
			dead = bool(o.call(&"is_destroyed"))
		if dead:
			_orbs.remove_at(i)
		i -= 1


func _live_orb_count() -> int:
	var n: int = 0
	for o in _orbs:
		if o == null or not is_instance_valid(o) or not (o as Node).is_inside_tree() or (o as Node).is_queued_for_deletion():
			continue
		if o.has_method(&"is_destroyed") and bool(o.call(&"is_destroyed")):
			continue
		n += 1
	return n


func _dismiss_all_orbs() -> void:
	for o in _orbs:
		if o != null and is_instance_valid(o) and o.has_method(&"dismiss"):
			o.call(&"dismiss")
	_orbs.clear()


# ---------------------------------------------------------------------------
# Shared combat helpers
# ---------------------------------------------------------------------------
func _damage_player_blast(pos: Vector3, radius: float, base_dmg: float, height_limit: float, knock: float) -> bool:
	if not bool(enc.call(&"is_player_targetable")):
		return false
	var player: Node3D = enc.call(&"get_player_node") as Node3D
	if player == null or not is_instance_valid(player):
		return false
	var pp: Vector3 = player.global_position
	# Height escape: airborne above the burst column -> clean miss.
	if pp.y - pos.y > height_limit:
		return false
	if Vector2(pp.x - pos.x, pp.z - pos.z).length() > radius:
		return false
	if player.has_method(&"apply_blast_damage"):
		player.call(&"apply_blast_damage", base_dmg, pos, radius, knock)
	elif player.has_method(&"hit"):
		player.call(&"hit")
	return true


func _hit_player_plain(from: Vector3) -> bool:
	if not bool(enc.call(&"is_player_targetable")):
		return false
	var player: Node3D = enc.call(&"get_player_node") as Node3D
	if player == null or not is_instance_valid(player) or not player.has_method(&"hit"):
		return false
	player.set(&"hit_from", from)
	player.call(&"hit")
	return true


func _add_bolt_exceptions(b: Node) -> void:
	if b == null or not (b is CollisionObject3D):
		return
	for e in enc.call(&"get_enemies"):
		if e != null and is_instance_valid(e) and e is CollisionObject3D:
			(b as CollisionObject3D).add_collision_exception_with(e as CollisionObject3D)
	add_bullet_exceptions(b)


## Spawns an enemy-owned plasma bolt (res://player/bullet/bullet.tscn,
## player_owned=false) from `muzzle` toward `target`. Never spawns inside a
## wall; `need_player_los` additionally requires a clear line to the player.
func _spawn_bolt(caster: Node, muzzle: Vector3, target: Vector3, speed: float, jitter_deg: float, scale_mult: float, need_player_los: bool = true) -> bool:
	if enc == null or not bool(enc.call(&"is_player_targetable")):
		return false
	var diff: Vector3 = target - muzzle
	if diff.length() < 0.3:
		return false
	var dir: Vector3 = diff.normalized()
	if bool(enc.call(&"is_segment_blocked", muzzle, muzzle + dir * 2.4)):
		return false
	if need_player_los:
		var aim: Vector3 = enc.call(&"get_player_aim_point")
		if not bool(enc.call(&"has_los", muzzle, aim)):
			return false
	var j: float = deg_to_rad(jitter_deg)
	if j > 0.0:
		dir = dir.rotated(Vector3.UP, _rng.randf_range(-j, j))
		var right_axis: Vector3 = dir.cross(Vector3.UP)
		if right_axis.length_squared() > 0.001:
			dir = dir.rotated(right_axis.normalized(), _rng.randf_range(-j, j) * 0.6).normalized()
	var host: Node = enc.call(&"get_projectile_host") as Node
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return false
	var b: CharacterBody3D = BulletScene.instantiate() as CharacterBody3D
	if b == null:
		return false
	b.set("shooter", caster)
	b.set("player_owned", false)
	b.set("bullet_speed", speed)
	b.set("time_alive", 2.2)
	host.add_child(b, true)
	b.global_transform.origin = muzzle
	var upv: Vector3 = Vector3.UP if absf(dir.y) < 0.94 else Vector3(0.0, 0.0, 1.0)
	b.look_at(muzzle + dir * 25.0, upv)
	if not is_equal_approx(scale_mult, 1.0):
		b.scale = Vector3.ONE * scale_mult
	_add_bolt_exceptions(b)
	enc.call(&"notify_shot_fired", caster, b)
	return true


## Fires one fast lane bolt along a pre-telegraphed lane (fixed direction).
func _fire_lane(ld: Dictionary) -> bool:
	var ag: Variant = ld.get("caster")
	if ag == null or not is_instance_valid(ag) or not bool((ag as Node).call(&"is_alive")):
		return false
	var origin: Vector3 = ld["origin"]
	var dir: Vector3 = ld["dir"]
	var gy: float = _ground_y()
	var muzzle: Vector3 = Vector3(origin.x, gy + 1.12, origin.z) + dir * 0.45
	if not _spawn_bolt(ag as Node, muzzle, muzzle + dir * 14.0, LANE_SPEED, 0.0, 1.05, false):
		return false
	var host: Node = _fx_host()
	if host != null and host.is_inside_tree():
		CityFx.spawn_pulse(host, muzzle, ld["color"] as Color, 0.5, 0.17)
	return true


func _update_links(p: ActivePattern) -> void:
	for l in p.links:
		var node: Variant = l.get("node")
		if node == null or not is_instance_valid(node):
			continue
		var kind: int = int(l.get("kind", 2))
		var ln: Node3D = node as Node3D
		match kind:
			0:
				var ag: Variant = l.get("agent")
				if ag != null and is_instance_valid(ag):
					ln.call(&"set_points", (ag as Node3D).global_position + Vector3(0.0, 1.1, 0.0), p.center + Vector3(0.0, 0.25, 0.0))
			1:
				var ag2: Variant = l.get("agent")
				var lead: Variant = l.get("leader")
				if ag2 != null and is_instance_valid(ag2) and lead != null and is_instance_valid(lead):
					ln.call(&"set_points", (lead as Node3D).global_position + Vector3(0.0, 1.55, 0.0), (ag2 as Node3D).global_position + Vector3(0.0, 1.2, 0.0))
			3:
				var src: Variant = l.get("src")
				if src != null and is_instance_valid(src):
					ln.call(&"set_points", (src as Node3D).global_position + Vector3(0.0, 1.2, 0.0), l.get("dst", p.center))
			_:
				pass


func _release_links(p: ActivePattern, _keep: bool = false) -> void:
	for l in p.links:
		var node: Variant = l.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).call(&"release", 0.2)
	p.links.clear()


func _add_static_link(p: ActivePattern, host: Node, a: Vector3, b: Vector3, color: Color, thick: float) -> void:
	var ln: Variant = SwarmFx.spawn_link(host, a, b, color, thick)
	if ln != null and is_instance_valid(ln):
		p.links.append({"node": ln, "kind": 2, "a": a, "b": b})


# ---------------------------------------------------------------------------
# 1) ENCIRCLE — leader-called pincer volley from flanking slots
# ---------------------------------------------------------------------------
func _setup_encircle(p: ActivePattern) -> bool:
	var boss: Node3D = _boss()
	if boss == null:
		return false
	var ready: Array = _ready_agents()
	var in_range: Array = []
	for ag0 in ready:
		if _planar_dist_to_player((ag0 as Node3D).global_position) <= ENCIRCLE_MAX_START_DIST:
			in_range.append(ag0)
	if in_range.size() < 2:
		return false
	var ppos: Vector3 = enc.call(&"get_player_pos")
	var center: Vector3 = _player_ground()
	var sorted: Array = in_range.duplicate()
	sorted.sort_custom(func(a, b): return _bearing((a as Node3D).global_position, ppos) < _bearing((b as Node3D).global_position, ppos))
	var n: int = sorted.size()
	var direct_n: int = maxi(1, n / 2)
	var angles: Array = [52.0, -52.0, 128.0, -128.0]
	if n == 2:
		angles = [82.0, -82.0]
	elif n == 3:
		angles = [62.0, -62.0, 180.0]
	var recs: Array = []
	for i in n:
		var ag: Node3D = sorted[i] as Node3D
		var slot: Vector3 = enc.call(&"find_slot_point", center, float(angles[i]), ENCIRCLE_RADIUS, true) as Vector3
		recs.append({
			"agent": ag,
			"direct": i < direct_n,
			"offset": ENCIRCLE_PINCE_OFFSET * (1.0 if (i % 2 == 0) else -1.0),
			"slot": slot,
		})
	# commit
	_clear_all_fire()
	p.leader = boss
	p.caster = boss
	p.telegraph_time = ENCIRCLE_TELEGRAPH
	p.end_t = ENCIRCLE_TELEGRAPH + ENCIRCLE_LINGER
	p.center = Vector3(center.x, _ground_y(), center.z)
	p.encircle = recs
	var host: Node = _fx_host()
	var mark: Variant = SwarmFx.spawn_marker(host, p.center, ROLE_COLORS[&"leader"], 2.25, ENCIRCLE_TELEGRAPH, true)
	if mark != null and is_instance_valid(mark):
		p.markers.append(mark)
	for rec in recs:
		var ag2: Node3D = rec["agent"] as Node3D
		ag2.call(&"begin_swarm_hold", ENCIRCLE_TELEGRAPH)
		ag2.call(&"order_swarm_move", rec["slot"], ENCIRCLE_TELEGRAPH, 1.45)
		p.agents.append(ag2)
		var ln: Variant = SwarmFx.spawn_link(host, ag2.global_position + Vector3(0.0, 1.1, 0.0), p.center + Vector3(0.0, 0.25, 0.0), _agent_color(ag2), 0.075)
		if ln != null and is_instance_valid(ln):
			p.links.append({"node": ln, "kind": 0, "agent": ag2})
		var ln2: Variant = SwarmFx.spawn_link(host, boss.global_position + Vector3(0.0, 1.55, 0.0), ag2.global_position + Vector3(0.0, 1.2, 0.0), ROLE_COLORS[&"leader"], 0.045)
		if ln2 != null and is_instance_valid(ln2):
			p.links.append({"node": ln2, "kind": 1, "agent": ag2, "leader": boss})
	return true


func _tick_encircle(p: ActivePattern, _delta: float) -> void:
	if p.fired:
		return
	_update_links(p)
	if p.t < p.telegraph_time:
		return
	p.fired = true
	p.telegraph_done = true
	_fire_encircle(p)


func _fire_encircle(p: ActivePattern) -> void:
	_release_links(p)
	for m in p.markers:
		if m != null and is_instance_valid(m):
			m.call(&"detonate")
	var aim: Vector3 = enc.call(&"get_player_aim_point")
	var pvel: Vector3 = enc.call(&"get_player_velocity")
	var host: Node = _fx_host()
	var fired: int = 0
	for rec in p.encircle:
		var ag: Variant = rec["agent"]
		if ag == null or not is_instance_valid(ag) or not bool((ag as Node).call(&"is_alive")):
			continue
		if _planar_dist_to_player((ag as Node3D).global_position) > ENCIRCLE_MAX_FIRE_DIST:
			continue
		var muzzle: Vector3 = (ag as Node).call(&"_muzzle_global") as Vector3
		var to_aim: Vector3 = aim - muzzle
		var dist: float = to_aim.length()
		if dist < 0.4:
			continue
		var dir: Vector3 = to_aim / dist
		var direct: bool = bool(rec["direct"])
		var target: Vector3
		if direct:
			var flight: float = dist / ENCIRCLE_BOLT_SPEED
			var lv: Vector3 = pvel * (flight * 0.22)
			lv.y = clampf(lv.y, -1.0, 1.2)
			if lv.length() > 1.6:
				lv = lv.normalized() * 1.6
			target = aim + lv
		else:
			var fwd := Vector3(dir.x, 0.0, dir.z)
			fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
			var perp := Vector3(fwd.z, 0.0, -fwd.x)
			target = aim + perp * float(rec["offset"]) + fwd * 0.35
		if _spawn_bolt(ag as Node, muzzle, target, ENCIRCLE_BOLT_SPEED, 1.4 if direct else 0.5, 1.0):
			fired += 1
			if host != null and host.is_inside_tree():
				CityFx.spawn_pulse(host, muzzle, _agent_color(ag as Node), 0.44, 0.16)
	p.fired_count = fired
	_play_sfx(&"laser_fire", -6.0, 0.94)
	if fired > 0:
		_log_event("fire", p.name, p.kind)
		_count(p.name, "shots")


# ---------------------------------------------------------------------------
# 2) CROSSFIRE — two flankers fire crossing lane traps with offset side lanes
# ---------------------------------------------------------------------------
func _setup_crossfire(p: ActivePattern) -> bool:
	var boss: Node3D = _boss()
	if boss == null:
		return false
	var ready: Array = _ready_agents()
	if ready.size() < 2:
		return false
	var aim: Vector3 = enc.call(&"get_player_aim_point")
	var order: Array = [&"lancer", &"seer", &"vanguard", &"warden"]
	var flankers: Array = []
	for role in order:
		for ag in ready:
			if flankers.has(ag):
				continue
			if StringName(ag.get("role")) != (role as StringName):
				continue
			if _planar_dist_to_player((ag as Node3D).global_position) > CROSSFIRE_MAX_START_DIST:
				continue
			if not bool(enc.call(&"has_los", (ag as Node3D).global_position + Vector3(0.0, 1.25, 0.0), aim)):
				continue
			flankers.append(ag)
			break
		if flankers.size() >= 2:
			break
	if flankers.size() < 2:
		return false
	var ppos: Vector3 = enc.call(&"get_player_pos")
	var lanes_data: Array = []
	for i in flankers.size():
		var ag2: Node3D = flankers[i] as Node3D
		var from: Vector3 = ag2.global_position
		var to_p := Vector3(ppos.x - from.x, 0.0, ppos.z - from.z)
		if to_p.length() < 2.0:
			continue
		var dir: Vector3 = to_p.normalized()
		var perp := Vector3(dir.z, 0.0, -dir.x)
		var col: Color = _agent_color(ag2)
		var side: float = 1.0 if (i % 2 == 0) else -1.0
		var center_ld: Dictionary = _build_lane(from, dir, perp, 0.0, LANE_MAX_LEN, CROSSFIRE_TELEGRAPH, true, col)
		if center_ld.is_empty():
			continue
		center_ld["caster"] = ag2
		lanes_data.append(center_ld)
		var side_ld: Dictionary = _build_lane(from, dir, perp, LANE_OFFSET * side, LANE_MAX_LEN, CROSSFIRE_TELEGRAPH, false, col)
		if not side_ld.is_empty():
			side_ld["caster"] = ag2
			lanes_data.append(side_ld)
	if lanes_data.is_empty():
		return false
	# commit
	_clear_all_fire()
	p.leader = boss
	p.caster = flankers[0] as Node3D
	p.telegraph_time = CROSSFIRE_TELEGRAPH
	p.end_t = CROSSFIRE_TELEGRAPH + CROSSFIRE_LINGER
	var host: Node = _fx_host()
	var gy: float = _ground_y()
	for agf in flankers:
		var a3: Node3D = agf as Node3D
		a3.call(&"begin_swarm_hold", CROSSFIRE_TELEGRAPH)
		p.agents.append(a3)
		var ln: Variant = SwarmFx.spawn_link(host, boss.global_position + Vector3(0.0, 1.55, 0.0), a3.global_position + Vector3(0.0, 1.2, 0.0), ROLE_COLORS[&"leader"], 0.05)
		if ln != null and is_instance_valid(ln):
			p.links.append({"node": ln, "kind": 1, "agent": a3, "leader": boss})
	for ld in lanes_data:
		var node: Variant = SwarmFx.spawn_lane(host, ld["origin"] as Vector3, ld["dir"] as Vector3, float(ld["len"]), LANE_WIDTH, ld["color"] as Color, gy)
		ld["node"] = node
		p.lanes.append(ld)
	return true


func _tick_crossfire(p: ActivePattern, _delta: float) -> void:
	if not p.fired:
		_update_links(p)
		if p.t < p.telegraph_time:
			return
		p.fired = true
		p.telegraph_done = true
		_release_links(p)
		var fired: int = 0
		for ld in p.lanes:
			var ok: bool = _fire_lane(ld)
			var node: Variant = ld.get("node")
			if node != null and is_instance_valid(node):
				(node as Node).call(&"bloom", CROSSFIRE_LINGER)
			if ok:
				ld["done"] = true
				fired += 1
		p.fired_count = fired
		_play_sfx(&"laser_fire", -5.0, 1.06)
		if fired > 0:
			_log_event("fire", p.name, p.kind)
			_count(p.name, "shots")


# ---------------------------------------------------------------------------
# 3) DIVE (leader) / POUNCE (Vanguard solo) — rusher dash/pounce pack
# ---------------------------------------------------------------------------
func _setup_dive(p: ActivePattern, solo: bool, owner: Node3D = null) -> bool:
	var boss: Node3D = _boss()
	if not solo and boss == null:
		return false
	var rushers: Array = []
	if solo:
		if owner == null or not is_instance_valid(owner) or not bool(owner.call(&"is_alive")):
			return false
		if StringName(owner.get("role")) != &"vanguard":
			return false
		if not bool(owner.call(&"can_join_swarm")) or int(owner.get("_phase")) != 0:
			return false
		if _planar_dist_to_player(owner.global_position) > POUNCE_SOLO_MAX_DIST:
			return false
		rushers.append(owner)
	else:
		var ready: Array = _ready_agents()
		for role in [&"vanguard", &"lancer", &"seer"]:
			for ag in ready:
				if rushers.size() >= 2:
					break
				if StringName(ag.get("role")) == (role as StringName) and not rushers.has(ag):
					if _planar_dist_to_player((ag as Node3D).global_position) <= DIVE_MAX_START_DIST:
						rushers.append(ag)
			if rushers.size() >= 2:
				break
		if rushers.is_empty():
			return false
	# Telegraphed landing points (clamped, clear of geometry, non-overlapping).
	var gy: float = _ground_y()
	var ppos: Vector3 = enc.call(&"get_player_pos")
	var primary: Vector3 = _safe_ground_point(Vector3(ppos.x, gy, ppos.z), 0.55, 0.3)
	var targets: Array = [primary]
	if rushers.size() >= 2:
		var pvel: Vector3 = enc.call(&"get_player_velocity")
		pvel.y = 0.0
		var cutoff: Vector3
		if pvel.length() > 1.5:
			cutoff = pvel.normalized()
		else:
			var a0: Vector3 = (rushers[0] as Node3D).global_position
			var away := Vector3(primary.x - a0.x, 0.0, primary.z - a0.z)
			cutoff = Vector3(away.z, 0.0, -away.x).normalized() if away.length() > 0.3 else Vector3(1.0, 0.0, 0.0)
		var min_sep: float = DIVE_RADIUS * 1.45
		var sec: Vector3 = _safe_ground_point(_clamp_arena(Vector3(primary.x + cutoff.x * DIVE_CUTOFF_DIST, gy, primary.z + cutoff.z * DIVE_CUTOFF_DIST), 1.6), 0.5, 0.3)
		if Vector2(sec.x - primary.x, sec.z - primary.z).length() < min_sep:
			sec = _safe_ground_point(_clamp_arena(Vector3(primary.x - cutoff.x * DIVE_CUTOFF_DIST, gy, primary.z - cutoff.z * DIVE_CUTOFF_DIST), 1.6), 0.5, 0.3)
		# Near a wall/arena edge the cutoff ring can collapse onto the primary
		# one: drop the wingman rather than stacking two lethal blasts.
		if Vector2(sec.x - primary.x, sec.z - primary.z).length() >= min_sep:
			targets.append(sec)
		else:
			rushers.resize(1)
	var tele: float = POUNCE_SOLO_TELEGRAPH if solo else DIVE_TELEGRAPH
	var flight: float = POUNCE_SOLO_FLIGHT if solo else DIVE_FLIGHT
	var recover: float = POUNCE_SOLO_RECOVER if solo else DIVE_RECOVER
	var radius: float = POUNCE_SOLO_RADIUS if solo else DIVE_RADIUS
	var dmg: float = POUNCE_SOLO_DMG if solo else DIVE_BLAST_DMG
	# commit
	if not solo:
		_clear_all_fire()
		p.leader = boss
	p.telegraph_time = tele
	p.end_t = tele + flight + recover + DIVE_LINGER
	var host: Node = _fx_host()
	for i in rushers.size():
		var ag2: Node3D = rushers[i] as Node3D
		var target: Vector3 = targets[i] as Vector3
		var col: Color = _agent_color(ag2)
		var cb: Callable = Callable(self, "_on_pounce_landed").bind(p, ag2, target)
		var ok: bool = bool(ag2.call(&"start_swarm_pounce", target, tele, flight, recover, cb))
		if not ok:
			continue
		var marker: Variant = SwarmFx.spawn_marker(host, target, col, radius, tele + flight, true)
		p.markers.append(marker)
		p.pouncers.append({"agent": ag2, "target": target, "marker": marker, "landed": false, "radius": radius, "dmg": dmg, "knock": DIVE_KNOCK, "height": DIVE_HEIGHT})
		p.agents.append(ag2)
		if p.caster == null:
			p.caster = ag2
	return not p.pouncers.is_empty()


func _tick_dive(p: ActivePattern, _delta: float) -> void:
	if not p.telegraph_done and p.t >= p.telegraph_time:
		p.telegraph_done = true
		p.fired = true
		_log_event("launch", p.name, p.kind)
	# Safety net: any pouncer that died/vanished or overran its flight loses its marker.
	var max_air: float = p.telegraph_time + POUNCE_SOLO_FLIGHT + 1.0
	if p.name == &"dive":
		max_air = p.telegraph_time + DIVE_FLIGHT + 1.0
	for pn in p.pouncers:
		if bool(pn["landed"]):
			continue
		var ag: Variant = pn["agent"]
		var bad: bool = ag == null or not is_instance_valid(ag) or not bool((ag as Node).call(&"is_alive"))
		if not bad and p.t > max_air:
			bad = true
			if (ag as Node).has_method(&"cancel_swarm_mode"):
				(ag as Node).call(&"cancel_swarm_mode")
		if bad:
			pn["landed"] = true
			var m: Variant = pn["marker"]
			if m != null and is_instance_valid(m):
				(m as Node).call(&"fizzle")


func _on_pounce_landed(_who: Node3D, _land_pos: Vector3, p: ActivePattern, ag: Node3D, target: Vector3) -> void:
	if p == null or _active != p or ag == null or not is_instance_valid(ag) or not bool(ag.call(&"is_alive")):
		return
	for pn in p.pouncers:
		if pn["agent"] != ag or bool(pn["landed"]):
			continue
		pn["landed"] = true
		var gy: float = _ground_y()
		var blast_pos := Vector3(target.x, gy, target.z)
		var mark: Variant = pn["marker"]
		# Wall-blocked pounce landed short of its ring: fizzle with no blast.
		if Vector2(_land_pos.x - blast_pos.x, _land_pos.z - blast_pos.z).length() > float(pn["radius"]) * 0.8:
			if mark != null and is_instance_valid(mark):
				(mark as Node).call(&"fizzle")
			_log_event("impact_missed", p.name, p.kind)
			break
		if mark != null and is_instance_valid(mark):
			(mark as Node).call(&"detonate")
		var hit: bool = _on_pounce_impact(blast_pos, float(pn["radius"]), float(pn["dmg"]), float(pn["knock"]), _agent_color(ag))
		if hit:
			p.player_hits += 1
		p.fired_count += 1
		_count(p.name, "shots")
		_log_event("impact", p.name, p.kind)
		break


func _on_pounce_impact(pos: Vector3, radius: float, dmg: float, knock: float, color: Color) -> bool:
	var hit: bool = false
	if bool(enc.call(&"is_player_targetable")):
		hit = _damage_player_blast(pos, radius, dmg, DIVE_HEIGHT, knock)
	var host: Node = _fx_host()
	if host != null and host.is_inside_tree():
		SwarmFx.spawn_shock(host, pos, color, radius * 1.12, 0.44, false)
		CityFx.spawn_burst(host, pos + Vector3(0.0, 0.45, 0.0), color, 0.36, false)
	_play_sfx(&"explosion", -8.0, 1.12)
	return hit


# ---------------------------------------------------------------------------
# 4) GRID LOCK — Warden + relay helper lay down a burst grid (area denial)
# ---------------------------------------------------------------------------
func _setup_grid_lock(p: ActivePattern) -> bool:
	var boss: Node3D = _boss()
	if boss == null:
		return false
	var ready: Array = _ready_agents()
	var warden: Node3D = null
	var helper: Node3D = null
	for ag in ready:
		var r: StringName = StringName(ag.get("role"))
		if r == &"warden" and warden == null:
			warden = ag as Node3D
		elif r == &"seer" and helper == null:
			helper = ag as Node3D
	if warden == null:
		return false
	if not bool(enc.call(&"has_los", warden.global_position + Vector3(0.0, 1.25, 0.0), enc.call(&"get_player_aim_point"))):
		return false
	var gy: float = _ground_y()
	var ppos: Vector3 = enc.call(&"get_player_pos")
	var center: Vector3 = _safe_ground_point(Vector3(ppos.x, gy, ppos.z), 0.6, 0.3)
	var pts: Array = [center]
	var from_w := Vector3(center.x - warden.global_position.x, 0.0, center.z - warden.global_position.z)
	var base_a: float = atan2(from_w.x, from_w.z) if from_w.length() > 0.4 else 0.0
	for deg in [0.0, 90.0, 180.0, 270.0]:
		var ang: float = base_a + deg_to_rad(float(deg) + 45.0)
		var cand := Vector3(center.x + sin(ang) * GRID_RING_DIST, gy, center.z + cos(ang) * GRID_RING_DIST)
		cand = _clamp_arena(cand, 1.9)
		if Vector2(cand.x - center.x, cand.z - center.z).length() < GRID_RADIUS * 2.0 + 0.5:
			continue
		if not bool(enc.call(&"is_point_clear", cand, 0.5, 0.25)):
			continue
		var ok: bool = true
		for ex in pts:
			if ex == center:
				continue
			var exv: Vector3 = ex as Vector3
			if Vector2(cand.x - exv.x, cand.z - exv.z).length() < GRID_RADIUS * 2.0 + 0.5:
				ok = false
				break
		if ok:
			pts.append(cand)
	if pts.size() < 3:
		return false
	# commit
	_clear_all_fire()
	p.leader = boss
	p.caster = warden
	p.telegraph_time = GRID_TELEGRAPH
	p.end_t = GRID_TELEGRAPH + GRID_RING_DELAY + GRID_LINGER
	p.center = center
	p.grid_stage = 0
	var host: Node = _fx_host()
	var wcol: Color = ROLE_COLORS[&"warden"]
	warden.call(&"begin_swarm_hold", GRID_TELEGRAPH)
	p.agents.append(warden)
	if helper != null:
		helper.call(&"begin_swarm_hold", GRID_TELEGRAPH)
		p.agents.append(helper)
	for i in pts.size():
		var pt: Vector3 = pts[i] as Vector3
		var at_t: float = GRID_TELEGRAPH if i == 0 else GRID_TELEGRAPH + GRID_RING_DELAY
		var mark: Variant = SwarmFx.spawn_marker(host, pt, wcol, GRID_RADIUS, at_t, true)
		p.markers.append(mark)
		p.bursts.append({"pos": pt, "radius": GRID_RADIUS, "dmg": GRID_DMG, "knock": GRID_KNOCK, "height": GRID_HEIGHT, "marker": mark, "at": at_t, "done": false, "index": i})
	# Relay lattice on the ground (caster -> helper -> grid nodes).
	var ly: float = gy + 0.095
	var center_g := Vector3(center.x, ly, center.z)
	_add_static_link(p, host, Vector3(warden.global_position.x, ly, warden.global_position.z), center_g, wcol, 0.06)
	if helper != null:
		_add_static_link(p, host, Vector3(helper.global_position.x, ly, helper.global_position.z), center_g, _agent_color(helper), 0.05)
	var ring_n: int = pts.size() - 1
	for i in range(1, pts.size()):
		var ri: Vector3 = pts[i] as Vector3
		_add_static_link(p, host, center_g, Vector3(ri.x, ly, ri.z), wcol, 0.055)
	for i in ring_n:
		var ra: Vector3 = pts[1 + i] as Vector3
		var rb: Vector3 = pts[1 + ((i + 1) % ring_n)] as Vector3
		_add_static_link(p, host, Vector3(ra.x, ly, ra.z), Vector3(rb.x, ly, rb.z), wcol, 0.045)
	var cl: Variant = SwarmFx.spawn_link(host, boss.global_position + Vector3(0.0, 1.55, 0.0), warden.global_position + Vector3(0.0, 1.2, 0.0), ROLE_COLORS[&"leader"], 0.05)
	if cl != null and is_instance_valid(cl):
		p.links.append({"node": cl, "kind": 1, "agent": warden, "leader": boss})
	return true


func _tick_grid_lock(p: ActivePattern, _delta: float) -> void:
	for b in p.bursts:
		if bool(b["done"]) or p.t < float(b["at"]):
			continue
		b["done"] = true
		var idx: int = int(b["index"])
		if idx == 0:
			p.telegraph_done = true
			p.fired = true
			_detonate_grid_burst(p, b, 0.46, true)
			_play_sfx(&"explosion", -6.0, 1.02)
			_log_event("fire", p.name, p.kind)
			_count(p.name, "shots")
		else:
			if p.grid_stage == 0:
				p.grid_stage = 1
				_play_sfx(&"explosion", -5.0, 0.86)
				_release_links(p)
				_log_event("ring", p.name, p.kind)
				_count(p.name, "shots")
			_detonate_grid_burst(p, b, 0.28, false)


func _detonate_grid_burst(p: ActivePattern, b: Dictionary, power: float, big: bool) -> void:
	var pos: Vector3 = b["pos"]
	var radius: float = float(b["radius"])
	var mark: Variant = b["marker"]
	if mark != null and is_instance_valid(mark):
		(mark as Node).call(&"detonate")
	var hit: bool = false
	if bool(enc.call(&"is_player_targetable")):
		hit = _damage_player_blast(pos, radius, float(b["dmg"]), float(b["height"]), float(b["knock"]))
	if hit:
		p.player_hits += 1
	var host: Node = _fx_host()
	var col: Color = ROLE_COLORS[&"warden"]
	if host != null and host.is_inside_tree():
		SwarmFx.spawn_shock(host, pos, col, radius * 1.12, 0.46, true, GRID_COL_HEIGHT)
		if big:
			CityFx.spawn_burst(host, pos + Vector3(0.0, 0.45, 0.0), col, 0.46, false)


# ---------------------------------------------------------------------------
# Solo: LANCER lane trap (centre + two staggered side lanes)
# ---------------------------------------------------------------------------
func _setup_lanes(p: ActivePattern) -> bool:
	var lancer: Node3D = null
	for ag in _ready_agents():
		if StringName(ag.get("role")) == &"lancer" and int(ag.get("_phase")) == 0:
			lancer = ag as Node3D
			break
	if lancer == null:
		return false
	if _planar_dist_to_player(lancer.global_position) > LANE_MAX_ENGAGE_DIST:
		return false
	var aim: Vector3 = enc.call(&"get_player_aim_point")
	if not bool(enc.call(&"has_los", lancer.global_position + Vector3(0.0, 1.25, 0.0), aim)):
		return false
	var gy: float = _ground_y()
	var ppos: Vector3 = enc.call(&"get_player_pos")
	var from := Vector3(lancer.global_position.x, gy, lancer.global_position.z)
	var to_p := Vector3(ppos.x - from.x, 0.0, ppos.z - from.z)
	if to_p.length() < 2.0:
		return false
	var dir: Vector3 = to_p.normalized()
	var perp := Vector3(dir.z, 0.0, -dir.x)
	var col: Color = ROLE_COLORS[&"lancer"]
	var center_ld: Dictionary = _build_lane(from, dir, perp, 0.0, LANE_MAX_LEN, LANE_TELEGRAPH, true, col)
	if center_ld.is_empty():
		return false
	center_ld["caster"] = lancer
	var lanes_data: Array = [center_ld]
	var side_ld: Dictionary = _build_lane(from, dir, perp, -LANE_OFFSET, LANE_MAX_LEN, LANE_TELEGRAPH + LANE_SIDE_DELAY, false, col)
	if not side_ld.is_empty():
		side_ld["caster"] = lancer
		lanes_data.append(side_ld)
	side_ld = _build_lane(from, dir, perp, LANE_OFFSET, LANE_MAX_LEN, LANE_TELEGRAPH + LANE_SIDE_DELAY * 2.0, false, col)
	if not side_ld.is_empty():
		side_ld["caster"] = lancer
		lanes_data.append(side_ld)
	# commit
	p.caster = lancer
	p.leader = null
	p.telegraph_time = LANE_TELEGRAPH
	p.end_t = LANE_TELEGRAPH + LANE_SIDE_DELAY * 2.0 + LANE_LINGER
	var host: Node = _fx_host()
	lancer.call(&"begin_swarm_hold", p.end_t)
	p.agents.append(lancer)
	for ld in lanes_data:
		var node: Variant = SwarmFx.spawn_lane(host, ld["origin"] as Vector3, ld["dir"] as Vector3, float(ld["len"]), LANE_WIDTH, col, gy)
		ld["node"] = node
		p.lanes.append(ld)
	return true


func _tick_lanes(p: ActivePattern, _delta: float) -> void:
	for ld in p.lanes:
		if bool(ld["done"]) or p.t < float(ld["t"]):
			continue
		ld["done"] = true
		if not p.telegraph_done:
			p.telegraph_done = true
			p.fired = true
		var ok: bool = _fire_lane(ld)
		var node: Variant = ld.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).call(&"bloom", 0.45)
		if ok:
			p.fired_count += 1
			_count(p.name, "shots")
			_log_event("fire", p.name, p.kind)
			_play_sfx(&"laser_fire", -8.0, 0.94 + 0.06 * float(p.fired_count))


# ---------------------------------------------------------------------------
# Solo: WARDEN rolling suppression waves
# ---------------------------------------------------------------------------
func _setup_wave(p: ActivePattern) -> bool:
	var warden: Node3D = null
	for ag in _ready_agents():
		if StringName(ag.get("role")) == &"warden" and int(ag.get("_phase")) == 0:
			warden = ag as Node3D
			break
	if warden == null:
		return false
	var aim: Vector3 = enc.call(&"get_player_aim_point")
	if not bool(enc.call(&"has_los", warden.global_position + Vector3(0.0, 1.25, 0.0), aim)):
		return false
	var gy: float = _ground_y()
	var ppos: Vector3 = enc.call(&"get_player_pos")
	var from := Vector3(warden.global_position.x, gy, warden.global_position.z)
	var to_p := Vector3(ppos.x - from.x, 0.0, ppos.z - from.z)
	if to_p.length() < 1.8 or to_p.length() > WAVE_MAX_ENGAGE_DIST:
		return false
	var dir: Vector3 = to_p.normalized()
	var perp := Vector3(dir.z, 0.0, -dir.x)
	var side: float = float(_wave_side)
	var main_origin: Vector3 = from + dir * 0.5
	var main_len: float = minf(_lane_length(main_origin + dir * 0.9, dir, WAVE_MAX_LEN) + 0.9, WAVE_MAX_LEN)
	if main_len < 5.0:
		return false
	var waves_data: Array = [{
		"origin": main_origin, "dir": dir, "perp": perp, "len": main_len, "half_w": WAVE_HALF_WIDTH,
		"t": WAVE_TELEGRAPH, "dist": 0.0, "hit": false, "spawned": false, "stopped": false,
		"node": null, "color": ROLE_COLORS[&"warden"], "ground": gy, "telegraph_node": null,
	}]
	var side_origin: Vector3 = main_origin + perp * (WAVE_OFFSET * side)
	if bool(enc.call(&"is_point_clear", side_origin, 0.55, 0.25)):
		var side_len: float = minf(_lane_length(side_origin + dir * 0.9, dir, WAVE_MAX_LEN) + 0.9, WAVE_MAX_LEN)
		if side_len >= 5.0:
			waves_data.append({
				"origin": side_origin, "dir": dir, "perp": perp, "len": side_len, "half_w": WAVE_HALF_WIDTH,
				"t": WAVE_TELEGRAPH + WAVE_STAGGER, "dist": 0.0, "hit": false, "spawned": false, "stopped": false,
				"node": null, "color": ROLE_COLORS[&"warden"], "ground": gy, "telegraph_node": null,
			})
	# commit
	_wave_side = -_wave_side
	p.caster = warden
	p.leader = null
	p.telegraph_time = WAVE_TELEGRAPH
	var max_end: float = WAVE_TELEGRAPH
	for w in waves_data:
		max_end = maxf(max_end, float(w["t"]) + float(w["len"]) / WAVE_SPEED)
	p.end_t = max_end + WAVE_LINGER
	p.center = Vector3(from.x, gy, from.z)
	var host: Node = _fx_host()
	warden.call(&"begin_swarm_hold", WAVE_TELEGRAPH + 0.2)
	p.agents.append(warden)
	for w in waves_data:
		var tnode: Variant = SwarmFx.spawn_lane(host, w["origin"] as Vector3, dir, float(w["len"]), WAVE_HALF_WIDTH * 2.0, ROLE_COLORS[&"warden"], gy)
		w["telegraph_node"] = tnode
		if tnode != null and is_instance_valid(tnode):
			p.lanes.append({"node": tnode})
	p.waves = waves_data
	return true


func _tick_wave(p: ActivePattern, delta: float) -> void:
	var all_done: bool = true
	for w in p.waves:
		if bool(w["stopped"]):
			continue
		var wdir: Vector3 = w["dir"]
		var origin: Vector3 = w["origin"]
		var perp: Vector3 = w["perp"]
		var half_w: float = float(w["half_w"])
		var wground: float = float(w["ground"])
		if not bool(w["spawned"]):
			if p.t < float(w["t"]):
				all_done = false
				continue
			w["spawned"] = true
			if not p.telegraph_done:
				p.telegraph_done = true
				p.fired = true
				_log_event("fire", p.name, p.kind)
			var tnode: Variant = w.get("telegraph_node")
			if tnode != null and is_instance_valid(tnode):
				(tnode as Node).call(&"fizzle")
			var host: Node = _fx_host()
			var wn: Variant = SwarmFx.spawn_wave(host, origin, wdir, w["color"] as Color, half_w, WAVE_HEIGHT, wground)
			w["node"] = wn
			_play_sfx(&"whoosh", -4.0, 0.64)
			_count(p.name, "shots")
		var prev_d: float = float(w["dist"])
		var next_d: float = prev_d + WAVE_SPEED * delta
		var stop_now: bool = false
		var blocked: bool = false
		if next_d >= float(w["len"]):
			next_d = float(w["len"])
			stop_now = true
		else:
			var fa: Vector3 = origin + wdir * (prev_d + 0.55)
			var fb: Vector3 = origin + wdir * (next_d + 0.55)
			fa.y = wground + 0.9
			fb.y = wground + 0.9
			for off in [0.0, 0.72, -0.72]:
				var o: Vector3 = perp * (half_w * float(off))
				if not bool(enc.call(&"has_los", fa + o, fb + o)):
					blocked = true
					break
			if blocked:
				stop_now = true
				next_d = prev_d
		w["dist"] = next_d
		var node: Variant = w.get("node")
		if node != null and is_instance_valid(node):
			var wp: Vector3 = origin + wdir * next_d
			(node as Node3D).global_position = Vector3(wp.x, wground, wp.z)
		if stop_now:
			_stop_wave(p, w, blocked)
			continue
		all_done = false
		# Ground-bound front: jumping above WAVE_HEIGHT (normal or charged jump) clears it.
		if not bool(w["hit"]) and bool(enc.call(&"is_player_targetable")):
			var ppos: Vector3 = enc.call(&"get_player_pos")
			var rel := Vector3(ppos.x - origin.x, 0.0, ppos.z - origin.z)
			var along: float = rel.dot(wdir) - next_d
			var across: float = absf(rel.dot(perp))
			if absf(along) <= WAVE_FRONT + 0.45 and across <= half_w + 0.42 and (ppos.y - wground) <= WAVE_HEIGHT:
				w["hit"] = true
				if _hit_player_plain(origin):
					p.player_hits += 1
				_count(p.name, "hits")
				_log_event("hit", p.name, p.kind)
				var host2: Node = _fx_host()
				if host2 != null and host2.is_inside_tree():
					CityFx.spawn_pulse(host2, ppos + Vector3(0.0, 1.0, 0.0), w["color"] as Color, 0.55, 0.2)
	if all_done and not p.waves.is_empty():
		p.end_t = minf(p.end_t, p.t + 0.12)


func _stop_wave(p: ActivePattern, w: Dictionary, blocked: bool) -> void:
	if bool(w["stopped"]):
		return
	w["stopped"] = true
	var node: Variant = w.get("node")
	if node != null and is_instance_valid(node):
		(node as Node).call(&"release", 0.22)
	if blocked:
		var host: Node = _fx_host()
		if host != null and host.is_inside_tree():
			var wp: Vector3 = (w["origin"] as Vector3) + (w["dir"] as Vector3) * float(w["dist"])
			CityFx.spawn_pulse(host, wp + Vector3(0.0, 0.8, 0.0), w["color"] as Color, 0.9, 0.2)


# ---------------------------------------------------------------------------
# Solo: SEER seeker orbs (staggered homing sparks, shootable)
# ---------------------------------------------------------------------------
func _setup_seekers(p: ActivePattern) -> bool:
	var seer: Node3D = null
	for ag in _ready_agents():
		if StringName(ag.get("role")) == &"seer" and int(ag.get("_phase")) == 0:
			seer = ag as Node3D
			break
	if seer == null:
		return false
	if _planar_dist_to_player(seer.global_position) > SEEKER_MAX_ENGAGE_DIST:
		return false
	var aim: Vector3 = enc.call(&"get_player_aim_point")
	if not bool(enc.call(&"has_los", seer.global_position + Vector3(0.0, 1.25, 0.0), aim)):
		return false
	# commit
	var gy: float = _ground_y()
	var ppos: Vector3 = enc.call(&"get_player_pos")
	p.caster = seer
	p.orb_owner = seer
	p.leader = null
	p.telegraph_time = SEEKER_TELEGRAPH
	p.end_t = SEEKER_TELEGRAPH + float(SEEKER_COUNT - 1) * SEEKER_STAGGER + SEEKER_LINGER
	p.center = Vector3(ppos.x, gy, ppos.z)
	seer.call(&"begin_swarm_hold", SEEKER_TELEGRAPH + 0.2)
	p.agents.append(seer)
	var host: Node = _fx_host()
	var scol: Color = ROLE_COLORS[&"seer"]
	var mark: Variant = SwarmFx.spawn_marker(host, p.center, scol, 1.5, SEEKER_TELEGRAPH, true)
	if mark != null and is_instance_valid(mark):
		p.markers.append(mark)
	var dst: Vector3 = p.center + Vector3(0.0, 0.3, 0.0)
	var ln: Variant = SwarmFx.spawn_link(host, seer.global_position + Vector3(0.0, 1.2, 0.0), dst, scol, 0.06)
	if ln != null and is_instance_valid(ln):
		p.links.append({"node": ln, "kind": 3, "src": seer, "dst": dst})
	for i in SEEKER_COUNT:
		p.orb_spawns.append({"t": SEEKER_TELEGRAPH + float(i) * SEEKER_STAGGER, "done": false})
	return true


func _tick_seekers(p: ActivePattern, _delta: float) -> void:
	if not p.telegraph_done:
		_update_links(p)
		if p.t < SEEKER_TELEGRAPH:
			return
		p.telegraph_done = true
		p.fired = true
		for m in p.markers:
			if m != null and is_instance_valid(m):
				(m as Node).call(&"fizzle")
		_release_links(p)
		_play_sfx(&"whoosh", -8.0, 1.3)
		_log_event("fire", p.name, p.kind)
	for sp in p.orb_spawns:
		if bool(sp["done"]) or p.t < float(sp["t"]):
			continue
		sp["done"] = true
		_spawn_orb(p)


func _spawn_orb(p: ActivePattern) -> void:
	var seer: Node3D = p.orb_owner
	if seer == null or not is_instance_valid(seer) or not bool(seer.call(&"is_alive")):
		return
	if not bool(enc.call(&"is_player_targetable")):
		return
	var eye: Vector3 = seer.global_position + Vector3(0.0, 1.35, 0.0)
	var aim: Vector3 = enc.call(&"get_player_aim_point")
	if not bool(enc.call(&"has_los", eye, aim)):
		return
	var away: Vector3 = aim - eye
	away.y = 0.0
	var fwd: Vector3 = away.normalized() if away.length() > 0.3 else Vector3(0.0, 0.0, 1.0)
	var spawn_pos: Vector3 = eye + fwd * 0.9 + Vector3(0.0, 0.22, 0.0)
	# Never materialise inside a wall: fall back to the Seer's own chest.
	var ground_probe := Vector3(spawn_pos.x, spawn_pos.y - 0.35, spawn_pos.z)
	if bool(enc.call(&"is_segment_blocked", eye, spawn_pos)) or not bool(enc.call(&"is_point_clear", ground_probe, 0.32, 0.0)):
		spawn_pos = eye + Vector3(0.0, 0.15, 0.0)
	var host: Node = enc.call(&"get_projectile_host") as Node
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var orb: CharacterBody3D = SwarmOrbScript.new() as CharacterBody3D
	if orb == null:
		return
	orb.call(&"configure", enc, spawn_pos, (aim - spawn_pos).normalized(), ROLE_COLORS[&"seer"], SEEKER_SPEED, SEEKER_TURN_DEG, SEEKER_LIFE, SEEKER_ARM)
	orb.set("_hit_radius", SEEKER_HIT_RADIUS)
	host.add_child(orb)
	orb.global_position = spawn_pos
	_orbs.append(orb)
	orbs_spawned += 1
	p.fired_count += 1
	_play_sfx(&"whoosh", -12.0, 1.25 + 0.06 * float(p.fired_count))
	_log_event("orb", p.name, p.kind)
