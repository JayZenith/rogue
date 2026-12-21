extends Node3D


@onready var spot_light: SpotLight3D = $SpotLight3D


func _ready() -> void:
	# The flying forklift's long-range projector spot never casts real-time
	# shadows (very costly for a moving light on integrated GPUs).
	spot_light.shadow_enabled = false
	spot_light.light_volumetric_fog_energy = 0.0

	# Randomize the forklift model.
	# We have 3 models, may as well use them.
	randomize()
	var children: Array[Node] = get_child(0).get_children()
	var child_count: int = children.size()
	var which_enabled: int = floori(randf() * float(child_count))
	for i in range(child_count):
		children[i].visible = i == which_enabled


# TODO: We can maybe implement func hit():
