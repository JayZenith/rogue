extends Node3D
## What the lock-on and the line of health belong to in the last fight.

var health: int = 30
var max_health: int = 30
var state: int = 0 ## 0 nobody, 2 in the fight, 3 down
var title: String = ""
var at := Vector3.ZERO


func is_alive() -> bool:
	return state == 2 and health > 0


func get_lock_point() -> Vector3:
	return at
