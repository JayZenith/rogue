extends Camera3D

const Comfort = preload("res://effects_shared/comfort.gd")

# Constant values of the effect.
const SPEED: float = 1.0
const DECAY_RATE: float = 1.5
const MAX_YAW: float = 0.030
const MAX_PITCH: float = 0.034
const MAX_ROLL: float = 0.022
const MAX_TRAUMA: float = 1.0

# Default values.
var start_rotation: Vector3 = rotation
var trauma: float = 0.0
var time: float = 0.0
var recoil: float = 0.0 ## pitch, on a spring
var recoil_v: float = 0.0
var nod: float = 0.0 ## down, to keep him in the picture; player_input sets it
var _nodded: float = 0.0
var _drop: float = 0.0
var _drop_t: float = 9.0
var noise := FastNoiseLite.new()
var noise_seed: int = randi()


func _ready() -> void:
	noise.seed = noise_seed
	noise.fractal_octaves = 1
	noise.fractal_lacunarity = 1.0

	# This variable is reset if the camera position is changed by other scripts,
	# such as when zooming in/out or focusing checked a different position.
	# This should NOT be done when the camera shake is happening.
	start_rotation = rotation


func _process(delta: float) -> void:
	var moving: bool = absf(recoil) > 0.00002 or absf(recoil_v) > 0.0002
	if moving:
		var d: float = minf(delta, 0.033)
		recoil_v += (-520.0 * recoil - 34.0 * recoil_v) * d
		recoil += recoil_v * d
	var falling: bool = _drop_t < 0.62
	_drop_t += delta
	if falling or trauma > 0.0 or moving or not is_equal_approx(nod, _nodded):
		_nodded = nod
		decay_trauma(delta)
		apply_shake(delta)


## The gun pushes back: up fast, down slower, past the middle a hair.
func kick(amount: float) -> void:
	recoil_v = minf(recoil_v + amount * 42.0, 2.2)


## Something very heavy came down: the picture goes down with it, once, and comes back.
func drop(amount: float) -> void:
	_drop = maxf(amount, _drop if _drop_t < 0.2 else 0.0)
	_drop_t = 0.0


# Add trauma to start/continue the shake.
func add_trauma(amount: float) -> void:
	trauma = minf(trauma + amount, MAX_TRAUMA)


# Decay the trauma effect over time.
func decay_trauma(delta: float) -> void:
	var change: float = DECAY_RATE * delta
	trauma = maxf(trauma - change, 0.0)


# Apply the random shake accoring to delta time.
func apply_shake(delta: float) -> void:
	# About seven swings a second. Any faster and it is only noise in the eyes.
	time += delta * SPEED * 700.0
	var shake: float = trauma * trauma * Comfort.shake
	var yaw: float = MAX_YAW * shake * get_noise_value(noise_seed, time)
	var pitch: float = MAX_PITCH * shake * get_noise_value(noise_seed + 1, time)
	var roll: float = MAX_ROLL * shake * get_noise_value(noise_seed + 2, time)
	# Down in a twentieth of a second, and half a second coming back.
	var down: float = _drop * 0.062 * lerpf(0.35, 1.0, Comfort.shake) * (smoothstep(0.0, 0.05, _drop_t) * (1.0 - smoothstep(0.05, 0.60, _drop_t)))
	rotation = start_rotation + Vector3(nod - down + pitch + recoil * lerpf(0.4, 1.0, Comfort.shake), yaw, roll)


# Return a random float in range(-1, 1) using OpenSimplex noise.
func get_noise_value(seed_value: int, pos: float) -> float:
	noise.seed = seed_value
	return noise.get_noise_1d(pos)
