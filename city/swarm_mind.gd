extends Node3D
## What is actually being fought: one mind, wherever it happens to be. The name
## and the line of health belong to it, and so does the lock-on.

const HITS_TO_KILL: int = 160

var health: int = HITS_TO_KILL
var state: int = 1 ## 1 arriving, 2 in the fight, 3 gone
var at := Vector3.ZERO ## world


func is_alive() -> bool:
	return state in [1, 2] and health > 0 # while it changes shape you still have hold of it


func get_lock_point() -> Vector3:
	return at
