extends Node
## It missed you by the width of a hand, and you get a little of yourself back.
## Time never stops or slows for it: in the hands that is lag.

const Difficulty = preload("res://player/difficulty.gd")
const AGAIN: int = 420 ## ms
const BACK: float = 9.0

static var _last: int = -10000


static func near(player: Node3D) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last < AGAIN or player == null or player.get(&"_dead") == true:
		return
	_last = now
	player.set(&"health", minf(float(player.get(&"max_health")), float(player.get(&"health")) + BACK * Difficulty.mend()))
	player.call(&"_update_health_hud")
	player.get(&"player_input").call(&"add_fov_kick", -2.0)
	var ga: Node = player.get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"play_sfx", &"whoosh", 0.0, 0.55)
		ga.call(&"play_sfx", &"link_open", -10.0, 1.6)

