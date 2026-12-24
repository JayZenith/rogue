extends Node
## It missed you by the width of a hand. The world holds its breath for that
## long, and you get a little of yourself back.

const Difficulty = preload("res://player/difficulty.gd")
const HOLD: float = 0.42 ## real seconds
const SLOW: float = 0.28
const BACK: float = 9.0

static var _on: bool = false
var _t: float = 0.0


static func near(player: Node3D) -> void:
	if _on or player == null or player.get(&"_dead") == true or Engine.time_scale < 0.95:
		return
	var c: Node = (load("res://effects_shared/clutch.gd") as Script).new()
	player.add_child(c)
	player.set(&"health", minf(float(player.get(&"max_health")), float(player.get(&"health")) + BACK * Difficulty.mend()))
	player.call(&"_update_health_hud")
	player.get(&"player_input").call(&"add_fov_kick", -4.5)
	var ga: Node = player.get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"play_sfx", &"whoosh", 0.0, 0.55)
		ga.call(&"play_sfx", &"link_open", -10.0, 1.6)


func _ready() -> void:
	_on = true
	Engine.time_scale = SLOW


func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)
	Engine.time_scale = lerpf(SLOW, 1.0, smoothstep(HOLD * 0.55, HOLD, _t))
	if _t >= HOLD:
		queue_free()


func _exit_tree() -> void:
	_on = false
	Engine.time_scale = 1.0
