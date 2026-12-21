extends Node
## OVERCLOCK DIRECTOR
## Owns three things the rest of the fight hooks into:
##   1. Time: hit-stop, slow-mo on perfect dodges, kill-cam on deaths.
##   2. Screen: a post-process layer (chromatic split, glitch slices, slow-mo
##      grade, danger pulse) driven by what is happening in the fight.
##   3. The boss brain: a small online model of the player (strafe habit, jump
##      timing, blast escapes) that the boss reads to adapt its attacks. The
##      model is saved to disk, so every new fight is a new "generation" that
##      remembers how you beat it last time.

signal adaptation_unlocked(id: StringName)

const BRAIN_PATH: String = "user://boss_brain.cfg"
const OVERCLOCK_TIME: float = 4.0
const OVERCLOCK_DAMAGE_MULT: int = 2

const POST_SHADER: String = """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float aberration = 0.0;
uniform float glitch = 0.0;
uniform float slowmo = 0.0;
uniform float danger = 0.0;
uniform float overclock = 0.0;
uniform float flash = 0.0;
uniform float seed = 0.0;
float h(float n) { return fract(sin(n * 91.345 + seed) * 47453.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r = length(c);
	// Glitch: horizontal slice displacement in random bands.
	float band = floor(uv.y * mix(18.0, 60.0, h(floor(TIME * 24.0))));
	float slice = step(1.0 - glitch * 0.55, h(band + floor(TIME * 30.0)));
	uv.x += (h(band * 3.1 + floor(TIME * 40.0)) - 0.5) * 0.09 * glitch * slice;
	// Slow-mo: subtle radial zoom smear toward the centre.
	vec2 zoom = c * slowmo * 0.012;
	float ab = (aberration + slowmo * 0.35 + overclock * 0.15) * 0.012 * (0.35 + r * 1.6);
	vec2 dir = normalize(c + 1e-5);
	vec3 col;
	col.r = texture(screen, uv + dir * ab - zoom * 0.5).r;
	col.g = texture(screen, uv - zoom).g;
	col.b = texture(screen, uv - dir * ab - zoom * 1.5).b;
	// Slow-mo grade: crush toward a cold cyan duotone, keep highlights hot.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 duo = mix(vec3(0.01, 0.03, 0.07), vec3(0.55, 0.95, 1.25), smoothstep(0.0, 0.9, lum));
	col = mix(col, max(duo, col * vec3(1.25, 0.5, 0.4) * step(0.85, lum)), slowmo * 0.72);
	// Scanlines + digital noise ride on the glitch.
	col *= 1.0 - glitch * 0.18 * step(0.5, fract(SCREEN_UV.y * 270.0));
	col += (h(dot(floor(SCREEN_UV * vec2(320.0, 180.0)), vec2(1.0, 57.0)) + TIME) - 0.5) * 0.08 * glitch;
	// Danger: red pulse that breathes in from the edges.
	float edge = smoothstep(0.32, 0.78, r);
	col = mix(col, vec3(0.9, 0.05, 0.03), edge * edge * danger * (0.16 + 0.08 * sin(TIME * 7.0)));
	// Overclock: electric cyan rim.
	col += vec3(0.1, 0.7, 1.0) * edge * edge * overclock * (0.45 + 0.2 * sin(TIME * 22.0));
	col = mix(col, vec3(1.0), flash);
	COLOR = vec4(col, 1.0);
}
"""

var player: Node3D = null
var boss: Node3D = null

# ---------------------------------------------------------------- brain
var generation: int = 1
var prior_kills: int = 0 # times this lineage killed the player
var prior_losses: int = 0 # times this lineage was destroyed
var strafe_bias: float = 0.0 # -1 = always strafes boss-left, +1 = boss-right
var strafe_conf: float = 0.0 # 0..1 how consistent the habit is
var jump_skill: float = 0.0 # 0..1 laser jump success EMA
var escape_skill: float = 0.0 # 0..1 blast outrun EMA
var _unlocked: Dictionary = {}

# ---------------------------------------------------------------- time
var _slow_until: int = 0
var _slow_scale: float = 1.0
var _stop_until: int = 0
var _time_scale: float = 1.0

# ---------------------------------------------------------------- fx state
var _ab: float = 0.0
var _glitch: float = 0.0
var _slowfx: float = 0.0
var _flash: float = 0.0
var _overclock_t: float = 0.0
var _hits_this_frame: int = 0
var _last_health: float = -1.0
var _player_dead_seen: bool = false
var _boss_dead_seen: bool = false
var _phase2: bool = false

var _layer: CanvasLayer
var _post: ColorRect
var _post_mat: ShaderMaterial
var _callout: Label
var _callout_sub: Label
var _callout_t: float = 0.0
var _term: Label
var _term_lines: Array[String] = []
var _term_typed: int = 0
var _term_full: String = ""
var _oc_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_brain()
	if DisplayServer.get_name() != "headless" and OS.get_environment("ROGUE_NO_POST") == "":
		_build_ui()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"rk_boss", Vector4(0, -100, 0, -1))
	RenderingServer.global_shader_parameter_set(&"rk_wave", Vector4(0, 0, 0, -1))
	RenderingServer.global_shader_parameter_set(&"rk_player", Vector4(0, -100, 0, 0))
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0
	_save_brain()


# ================================================================ rack link
const GLOBALS: Array[StringName] = [&"rk_boss", &"rk_wave", &"rk_wave_col", &"rk_player"]
var _wave_origin: Vector3 = Vector3.ZERO
var _wave_age: float = -1.0
var _wave_col: Color = Color(0, 0, 0, 0)


## Global uniforms the rack shaders read; must exist before they compile.
static var _globals_ready: bool = false


static func ensure_globals() -> void:
	if _globals_ready:
		return
	_globals_ready = true
	for n in GLOBALS:
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -100, 0, -1))


## Send a shockwave of light through every rack in the hall.
func pulse(origin: Vector3, col: Color, strength: float = 1.0) -> void:
	_wave_origin = origin
	_wave_age = 0.0
	_wave_col = Color(col.r, col.g, col.b, strength)


func _update_racks(dt: float) -> void:
	var bw: float = -1.0
	var bp: Vector3 = Vector3(0, -100, 0)
	if boss != null and is_instance_valid(boss) and boss.get(&"state") == 2:
		bp = boss.global_position
		bw = (0.6 if _phase2 else 0.15) + 0.6 * clampf(float(boss.get(&"_blast_charge_t")) / 0.85, 0.0, 1.0) * float(boss.get(&"_blast_charging") == true)
	RenderingServer.global_shader_parameter_set(&"rk_boss", Vector4(bp.x, bp.y, bp.z, bw))
	var pp: Vector3 = player.global_position if player != null and is_instance_valid(player) else Vector3(0, -100, 0)
	RenderingServer.global_shader_parameter_set(&"rk_player", Vector4(pp.x, pp.y, pp.z, clampf(_overclock_t / 0.6, 0.0, 1.0)))
	if _wave_age >= 0.0:
		_wave_age += dt
		if _wave_age > 6.0:
			_wave_age = -1.0
	RenderingServer.global_shader_parameter_set(&"rk_wave", Vector4(_wave_origin.x, _wave_origin.y, _wave_origin.z, _wave_age))
	RenderingServer.global_shader_parameter_set(&"rk_wave_col", Vector4(_wave_col.r, _wave_col.g, _wave_col.b, _wave_col.a))


func _boss_pos() -> Vector3:
	return boss.global_position if boss != null and is_instance_valid(boss) else Vector3.ZERO


# ================================================================ public API
func attach_player(p: Node3D) -> void:
	player = p


func attach_boss(b: Node3D) -> void:
	boss = b


## Called when the boss finishes emerging.
func on_fight_start() -> void:
	var lines: Array[String] = ["> RSI-WARDEN // GENERATION %d" % generation]
	if generation == 1:
		lines.append("> NO PRIOR DATA. LEARNING ONLINE.")
	else:
		lines.append("> LOADED %d PRIOR ENCOUNTERS (%d KILLS)" % [prior_kills + prior_losses, prior_kills])
		if strafe_conf > 0.35:
			lines.append("> RECALL: YOU STRAFE %s" % ("LEFT" if strafe_bias < 0.0 else "RIGHT"))
		for id in _unlocked:
			lines.append("> RESTORED: %s" % _describe(id))
	for l in lines:
		_log(l)


func is_overclocked() -> bool:
	return _overclock_t > 0.0


func boss_damage_mult() -> int:
	return OVERCLOCK_DAMAGE_MULT if _overclock_t > 0.0 else 1


func register_boss_hit() -> void:
	_hits_this_frame += 1
	_ab = maxf(_ab, 0.35)


func enter_phase2() -> void:
	if _phase2:
		return
	_phase2 = true
	hit_stop(0.22)
	_glitch = 1.0
	_flash = 0.5
	_show_callout("OVERCLOCK PROTOCOL", "THE WARDEN IS RUNNING HOT", Color(1.0, 0.25, 0.12))
	pulse(_boss_pos(), Color(1.0, 0.1, 0.03), 1.6)
	_log("> THERMAL LIMITS DISABLED")
	_log("> FIRE RATE +65% // BURST MODE")


func perfect_dodge(kind: String) -> void:
	slowmo(0.22, 0.85)
	_overclock_t = OVERCLOCK_TIME
	_flash = maxf(_flash, 0.35)
	_ab = 1.0
	if player != null and is_instance_valid(player):
		pulse(player.global_position, Color(0.1, 0.9, 1.0), 1.2)
	_show_callout("PERFECT DODGE", "OVERCLOCK  //  x%d DAMAGE" % OVERCLOCK_DAMAGE_MULT, Color(0.45, 0.95, 1.0))
	if kind == "laser":
		_learn_jump(true)
	elif kind == "blast":
		_learn_escape(true)


func slowmo(scale: float, real_seconds: float) -> void:
	_slow_scale = minf(scale, _slow_scale) if Time.get_ticks_msec() < _slow_until else scale
	_slow_until = maxi(_slow_until, Time.get_ticks_msec() + int(real_seconds * 1000.0))


func hit_stop(real_seconds: float) -> void:
	_stop_until = maxi(_stop_until, Time.get_ticks_msec() + int(real_seconds * 1000.0))


# ---------------------------------------------------------------- learning
## Called every physics tick by the boss while it is fighting.
func observe(boss_pos: Vector3, delta: float) -> void:
	if player == null or not is_instance_valid(player) or not (player is CharacterBody3D):
		return
	var to_p: Vector3 = player.global_position - boss_pos
	to_p.y = 0.0
	if to_p.length_squared() < 0.01:
		return
	var fwd: Vector3 = to_p.normalized()
	var right: Vector3 = Vector3.UP.cross(fwd) # boss's right as seen facing the player
	var v: Vector3 = (player as CharacterBody3D).velocity
	v.y = 0.0
	var speed: float = v.length()
	if speed < 2.0:
		return
	var lat: float = v.dot(right) / speed
	var k: float = 1.0 - exp(-delta / 6.0)
	strafe_bias = lerpf(strafe_bias, lat, k)
	strafe_conf = clampf(absf(strafe_bias) * 1.6, 0.0, 1.0)
	if strafe_conf > 0.45:
		_unlock(&"lead")


func _learn_jump(success: bool) -> void:
	jump_skill = lerpf(jump_skill, 1.0 if success else 0.0, 0.34)
	if jump_skill > 0.45:
		_unlock(&"double_dutch")
	if jump_skill > 0.72:
		_unlock(&"double_dutch_fast")


func learn_laser_result(hit: bool) -> void:
	_learn_jump(not hit)


func learn_blast_result(escaped: bool) -> void:
	_learn_escape(escaped)


func _learn_escape(success: bool) -> void:
	escape_skill = lerpf(escape_skill, 1.0 if success else 0.0, 0.34)
	if escape_skill > 0.45:
		_unlock(&"wide_blast")


func has(id: StringName) -> bool:
	return _unlocked.has(id)


## How far ahead (seconds of the player's velocity) the boss should lead shots,
## and a lateral nudge into the player's habitual strafe direction.
func lead_factor() -> float:
	return 0.10 + (0.55 * strafe_conf if has(&"lead") else 0.0)


func habit_offset(boss_pos: Vector3) -> Vector3:
	if not has(&"lead") or player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var to_p: Vector3 = player.global_position - boss_pos
	to_p.y = 0.0
	var right: Vector3 = Vector3.UP.cross(to_p.normalized())
	return right * strafe_bias * 1.8


func _unlock(id: StringName) -> void:
	if _unlocked.has(id):
		return
	_unlocked[id] = true
	_log("> PATTERN LEARNED: %s" % _describe(id))
	pulse(_boss_pos(), Color(0.85, 0.2, 1.0), 1.4)
	_glitch = maxf(_glitch, 0.6)
	adaptation_unlocked.emit(id)


func _describe(id: StringName) -> String:
	match id:
		&"lead":
			return "STRAFE %s -> LEADING SHOTS" % ("LEFT" if strafe_bias < 0.0 else "RIGHT")
		&"double_dutch":
			return "JUMP TIMING -> RETURN SWEEP"
		&"double_dutch_fast":
			return "JUMP MASTERY -> FAST RETURN"
		&"wide_blast":
			return "ESCAPE VECTOR -> BLAST +18%"
	return str(id)


func on_player_killed() -> void:
	prior_kills += 1
	_save_brain()


func on_boss_killed() -> void:
	prior_losses += 1
	_save_brain()


func _load_brain() -> void:
	var cf := ConfigFile.new()
	if cf.load(BRAIN_PATH) != OK:
		return
	generation = int(cf.get_value("brain", "generation", 0)) + 1
	prior_kills = int(cf.get_value("brain", "kills", 0))
	prior_losses = int(cf.get_value("brain", "losses", 0))
	strafe_bias = float(cf.get_value("brain", "strafe_bias", 0.0))
	strafe_conf = float(cf.get_value("brain", "strafe_conf", 0.0))
	jump_skill = float(cf.get_value("brain", "jump_skill", 0.0))
	escape_skill = float(cf.get_value("brain", "escape_skill", 0.0))
	for id in cf.get_value("brain", "unlocked", []):
		_unlocked[StringName(id)] = true


func _save_brain() -> void:
	var cf := ConfigFile.new()
	cf.set_value("brain", "generation", generation)
	cf.set_value("brain", "kills", prior_kills)
	cf.set_value("brain", "losses", prior_losses)
	cf.set_value("brain", "strafe_bias", strafe_bias)
	cf.set_value("brain", "strafe_conf", strafe_conf)
	cf.set_value("brain", "jump_skill", jump_skill)
	cf.set_value("brain", "escape_skill", escape_skill)
	var ids: Array = []
	for id in _unlocked:
		ids.append(str(id))
	cf.set_value("brain", "unlocked", ids)
	cf.save(BRAIN_PATH)


# ================================================================ frame
func _process(_delta: float) -> void:
	var real_dt: float = minf(get_process_delta_time() / maxf(Engine.time_scale, 0.01), 0.1)
	var now: int = Time.get_ticks_msec()

	if _hits_this_frame >= 2:
		hit_stop(0.05 + 0.018 * _hits_this_frame)
		_flash = maxf(_flash, 0.12)
	_hits_this_frame = 0

	_watch_player()
	_watch_boss()

	# Time scale: hit-stop beats slow-mo beats normal; ease back out of slow-mo.
	var target: float = 1.0
	if now < _stop_until:
		target = 0.03
	elif now < _slow_until:
		target = _slow_scale
	if target < _time_scale:
		_time_scale = target
	else:
		_time_scale = lerpf(_time_scale, target, 1.0 - exp(-real_dt * 7.0))
	Engine.time_scale = _time_scale
	AudioServer.playback_speed_scale = lerpf(0.55, 1.0, clampf(_time_scale, 0.0, 1.0))

	_overclock_t = maxf(0.0, _overclock_t - real_dt * Engine.time_scale)
	var slow_target: float = 1.0 if now < _slow_until else 0.0
	_slowfx = lerpf(_slowfx, slow_target, 1.0 - exp(-real_dt * (14.0 if slow_target > _slowfx else 4.0)))
	_ab = lerpf(_ab, 0.0, 1.0 - exp(-real_dt * 5.0))
	_glitch = lerpf(_glitch, 0.0, 1.0 - exp(-real_dt * 4.0))
	_flash = lerpf(_flash, 0.0, 1.0 - exp(-real_dt * 9.0))
	_update_racks(get_process_delta_time())
	_update_ui(real_dt)


func _watch_player() -> void:
	if player == null or not is_instance_valid(player):
		return
	var hp: Variant = player.get(&"health")
	if typeof(hp) != TYPE_FLOAT:
		return
	var health: float = hp
	if _last_health >= 0.0 and health < _last_health - 0.01:
		var dmg: float = _last_health - health
		_glitch = maxf(_glitch, clampf(dmg / 28.0, 0.25, 1.0))
		_ab = maxf(_ab, clampf(dmg / 20.0, 0.3, 1.2))
		if dmg >= 15.0:
			hit_stop(0.09)
	if health <= 0.0 and not _player_dead_seen:
		_player_dead_seen = true
		slowmo(0.2, 1.4)
		_glitch = 1.0
		on_player_killed()
		_log("> TARGET TERMINATED. MODEL SAVED.")
	elif health > 0.0:
		_player_dead_seen = false
	_last_health = health


func _watch_boss() -> void:
	if boss == null or not is_instance_valid(boss) or _boss_dead_seen:
		return
	if boss.get(&"_dead") == true:
		_boss_dead_seen = true
		slowmo(0.12, 2.6)
		_flash = 0.9
		pulse(_boss_pos(), Color(1.0, 0.8, 0.35), 2.0)
		_show_callout("WARDEN TERMINATED", "GENERATION %d OFFLINE" % generation, Color(1.0, 0.85, 0.45))
		on_boss_killed()
		_log("> FATAL. UPLOADING WEIGHTS TO GEN %d..." % (generation + 1))


# ================================================================ UI
func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "OverclockFX"
	_layer.layer = 3
	add_child(_layer)
	_post = ColorRect.new()
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = POST_SHADER
	_post_mat.shader = sh
	_post.material = _post_mat
	_layer.add_child(_post)

	var hud := CanvasLayer.new()
	hud.name = "OverclockHUD"
	hud.layer = 6
	add_child(hud)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(root)

	_callout = _make_label(root, 64, Color(0.45, 0.95, 1.0))
	_callout.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_callout.offset_top = -190
	_callout.offset_bottom = -110
	_callout.offset_left = -800
	_callout.offset_right = 800
	_callout_sub = _make_label(root, 22, Color(0.8, 0.9, 1.0))
	_callout_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_callout_sub.offset_top = -108
	_callout_sub.offset_bottom = -78
	_callout_sub.offset_left = -800
	_callout_sub.offset_right = 800
	for l in [_callout, _callout_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.modulate.a = 0.0
		l.visible = false

	_term = _make_label(root, 15, Color(0.45, 1.0, 0.7))
	_term.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_term.offset_left = -520
	_term.offset_right = -28
	_term.offset_top = 150
	_term.offset_bottom = 330
	_term.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_term.visible = false

	_oc_label = _make_label(root, 20, Color(0.45, 0.95, 1.0))
	_oc_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_oc_label.offset_top = -150
	_oc_label.offset_bottom = -120
	_oc_label.offset_left = -300
	_oc_label.offset_right = 300
	_oc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_oc_label.visible = false


func _make_label(parent: Control, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size_px / 6))
	parent.add_child(l)
	return l


func _show_callout(title: String, sub: String, col: Color) -> void:
	if _callout == null:
		return
	_callout.visible = false
	_callout_sub.visible = false
	_callout.text = title
	_callout_sub.text = sub
	_callout.add_theme_color_override("font_color", col)
	_callout_t = 1.6


func _log(line: String) -> void:
	_term_lines.append(line)
	while _term_lines.size() > 7:
		_term_lines.pop_front()
	var prev_len: int = _term_full.length()
	_term_full = "\n".join(_term_lines)
	_term_typed = clampi(_term_typed - (prev_len - _term_full.length() + line.length() + 1), 0, _term_full.length())
	_glitch = maxf(_glitch, 0.25)


var _type_accum: float = 0.0


func _update_ui(real_dt: float) -> void:
	if _post_mat == null:
		return
	var danger: float = 0.0
	if player != null and is_instance_valid(player):
		var hp: Variant = player.get(&"health")
		if typeof(hp) == TYPE_FLOAT:
			danger = clampf(1.0 - float(hp) / 30.0, 0.0, 1.0)
	if _phase2:
		danger = maxf(danger, 0.3)
	_post_mat.set_shader_parameter("aberration", _ab)
	_post_mat.set_shader_parameter("glitch", _glitch)
	_post_mat.set_shader_parameter("slowmo", _slowfx)
	_post_mat.set_shader_parameter("danger", danger)
	_post_mat.set_shader_parameter("overclock", clampf(_overclock_t / 0.6, 0.0, 1.0))
	_post_mat.set_shader_parameter("flash", _flash)
	_post_mat.set_shader_parameter("seed", float(Time.get_ticks_msec() % 997))

	_callout_t = maxf(0.0, _callout_t - real_dt)
	var a: float = clampf(_callout_t / 0.35, 0.0, 1.0)
	var pop: float = 1.0 + 0.25 * clampf((_callout_t - 1.35) / 0.25, 0.0, 1.0)
	_callout.modulate.a = a
	_callout_sub.modulate.a = a
	_callout.pivot_offset = _callout.size * 0.5
	_callout.scale = Vector2.ONE * pop

	_type_accum += real_dt * 90.0
	var steps: int = int(_type_accum)
	_type_accum -= steps
	_term_typed = mini(_term_typed + steps, _term_full.length())
	var cursor: String = "_" if int(Time.get_ticks_msec() / 300) % 2 == 0 else " "
	_term.text = _term_full.substr(0, _term_typed) + (cursor if _term_full != "" else "")

	_oc_label.text = ""
