extends "res://city/city_agent.gd"
## CityBoss - the rogue overseer trying to seize the city's power grid and the
## newly established data center. Roughly player-shaped but a head taller than
## the player's android (~2.3 m tall vs the 1.8 m player) with obsidian/crimson corrupted armour, a
## glowing red core and a command halo: the charismatic "superior being" that
## commands the 4-agent swarm.
##
## Contract: health, state (1 emerging / 2 ACTIVE / 3 DEAD), HITS_TO_KILL,
## is_alive(), hit() @rpc(call_local), get_lock_point(), global_position.
## 22 hits = 4.4 full 5-hit charged shots; 1 tap = 1 hit.

const HITS_TO_KILL: int = 22

const SPECIAL_TELEGRAPH: float = 1.08
const SPECIAL_BURST: int = 3
const SPECIAL_GAP: float = 0.34
const SPECIAL_SPEED: float = 23.5
const SPECIAL_INTERVAL_MIN: float = 14.0
const SPECIAL_INTERVAL_MAX: float = 18.0
const DASH_TRIGGER_RANGE: float = 6.2
const DASH_COOLDOWN: float = 6.0
const DASH_SPEED: float = 17.0

var _special_cd: float = 10.0
var _special_active: bool = false
var _dash_cd: float = 3.0
var _enraged: bool = false
var _barrages_fired: int = 0
var _dashes: int = 0


func _init() -> void:
	is_boss = true
	role = &"leader"
	_apply_cfg(_boss_cfg())
	health = HITS_TO_KILL
	max_health = HITS_TO_KILL


func _boss_cfg() -> Dictionary:
	return {
		"role": &"leader", "visual_scale": 1.02,
		"capsule_radius": 0.46, "capsule_height": 2.0, "lock_height": 1.24,
		"core_height": 1.2, "muzzle_side": 0.33, "muzzle_height": 1.42, "muzzle_forward": 0.88,
		"core_size": 0.135, "move_speed": 4.35, "strafe_speed": 3.3, "accel": 19.0,
		"slot_angle": 0.0, "slot_radius": 12.5, "orbit_amp": 15.0, "orbit_period": 5.6,
		"orbit_phase": 0.0, "lead": 0.32, "cutoff_lead": 0.0, "max_attack_range": 36.0,
		"min_attack_range": 2.2, "telegraph_time": 0.68, "burst_count": 2, "burst_gap": 0.40,
		"fire_interval_min": 2.9, "fire_interval_max": 3.6, "bullet_speed": 21.5,
		"aim_jitter_deg": 0.95, "retreat_health_frac": 0.0, "retreat_time": 0.0, "bullet_scale": 1.12,
		"armor_tint": Color(0.27, 0.045, 0.055), "glow_tint": Color(1.0, 0.12, 0.06),
		"emitter_color": Color(1.0, 0.17, 0.08), "rim_energy": 1.2, "idle_light_energy": 1.05,
		"orbit_sign": -1.0,
	}


func _ready() -> void:
	super._ready()
	_special_cd = 9.5
	_dash_cd = 2.5
	_barrages_fired = 0
	_dashes = 0


# --- Public boss extras ----------------------------------------------------
func set_enraged(value: bool = true) -> void:
	if _enraged == value:
		return
	_enraged = value
	if _enraged:
		_special_cd = minf(_special_cd, 4.0)


func is_enraged() -> bool:
	return _enraged


func get_special_cooldown() -> float:
	return _special_cd


func get_barrages_fired() -> int:
	return _barrages_fired


# --- AI hooks ---------------------------------------------------------------
func _tick_role(delta: float) -> void:
	if _special_cd > 0.0:
		_special_cd -= delta
	if _dash_cd > 0.0:
		_dash_cd -= delta
	if _dash_cd <= 0.0 and state == STATE_ACTIVE and _phase == 0 and encounter != null and encounter.is_player_targetable():
		var ppos: Vector3 = encounter.get_player_pos()
		var away := Vector3(global_position.x - ppos.x, 0.0, global_position.z - ppos.z)
		var dist: float = away.length()
		if dist < DASH_TRIGGER_RANGE and dist > 0.05:
			_try_command_dash(away / dist)


## Evasive repositioning burst when the player crowds the leader: quick
## dash back toward the leader's anchor slot (telegraphed by a whoosh + core
## flare), which also opens room for the swarm to flank.
func _try_command_dash(away_dir: Vector3) -> void:
	var dir: Vector3 = away_dir
	if _think_t > 0.0 and _slot_target != Vector3.ZERO:
		var to_slot: Vector3 = _slot_target - global_position
		to_slot.y = 0.0
		if to_slot.length() > 1.0:
			dir = (away_dir * 0.62 + to_slot.normalized() * 0.58).normalized()
	dir = _avoid_obstacles(global_position, dir)
	_dash_vel = dir * DASH_SPEED
	_dash_cd = DASH_COOLDOWN
	_orbit_sign = -_orbit_sign
	_think_t = 0.0
	_dashes += 1
	_play_sfx(&"whoosh", -9.0, 0.72)
	var host: Node = _fx_host()
	if host != null:
		CityFx.spawn_pulse(host, global_position + Vector3(0.0, core_height, 0.0), emitter_color, 0.95, 0.26)


func _slot_radius_now() -> float:
	var r: float = slot_radius
	if encounter != null:
		var ppos: Vector3 = encounter.get_player_pos()
		var d: float = Vector2(ppos.x - global_position.x, ppos.z - global_position.z).length()
		if d < 7.0:
			r += 4.5
		elif d < 10.0:
			r += 1.5
	if _enraged:
		r -= 1.6
	return r


func _cooldown_scale_hook() -> float:
	return 0.8 if _enraged else 1.0


func _begin_attack_request() -> void:
	if encounter == null:
		return
	# Periodic Command Barrage: reserves BOTH squad fire tokens (so nobody else
	# is shooting), fires a heavy 3-bolt burst and orders one free agent to add
	# a synchronized shot right after it - a clear, dodgeable focus-fire window.
	if _special_cd <= 0.0 and _cur_kind != &"barrage":
		var alive_n: int = encounter.get_alive_count()
		var want: int = 2 if alive_n >= 2 else 1
		var delay: float = float(encounter.request_fire_tokens(self, want))
		if delay < 0.0:
			# With 2+ alive the director has reserved the token pair for this
			# barrage, so retry quickly; otherwise back off like a normal volley.
			_token_retry_t = 0.12 if want >= 2 else randf_range(0.25, 0.45)
			return
		_special_active = true
		_special_cd = randf_range(SPECIAL_INTERVAL_MIN, SPECIAL_INTERVAL_MAX) * (0.75 if _enraged else 1.0)
		_setup_attack(&"barrage", SPECIAL_BURST, _adjusted_telegraph(SPECIAL_TELEGRAPH), SPECIAL_GAP, SPECIAL_SPEED)
		if delay > 0.0:
			_phase = 1
			_t_left = delay
		else:
			_enter_telegraph()
		return
	super._begin_attack_request()


func _enter_telegraph() -> void:
	super._enter_telegraph()
	if _cur_kind == &"barrage":
		_play_sfx(&"blast_charge", -8.0, 0.82)


func _on_burst_start() -> void:
	if _cur_kind == &"barrage":
		_barrages_fired += 1
		if encounter != null and encounter.has_method(&"command_sync_shot"):
			encounter.command_sync_shot(self, 0.5)


func _on_burst_finished() -> void:
	_special_active = false


func _cancel_attack(retry_delay: float, do_release: bool = true) -> void:
	super._cancel_attack(retry_delay, do_release)
	if _special_active:
		_special_active = false
		_special_cd = minf(_special_cd, 2.5)


func on_tokens_revoked() -> void:
	super.on_tokens_revoked()
	if _special_active:
		_special_active = false
		_special_cd = minf(_special_cd, 2.5)


func _on_damaged() -> void:
	if encounter != null and encounter.has_method(&"on_boss_health_changed"):
		encounter.on_boss_health_changed(self)
