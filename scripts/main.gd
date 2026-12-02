extends Node

# Main Game Controller - Harvest Moon: Friends of Mineral Town

@onready var world_container = $WorldContainer
@onready var hud = $HUD

var current_scene_node: Node = null

func _ready():
	print("[Main] Booting Harvest Moon: Friends of Mineral Town (Godot 4 Native)...")
	load_initial_scene("res://scenes/farm_house.tscn")

func load_initial_scene(scene_path: String):
	if ResourceLoader.exists(scene_path):
		var scene_res = load(scene_path)
		current_scene_node = scene_res.instantiate()
		world_container.add_child(current_scene_node)
	else:
		printerr("[Main] Failed to load scene: ", scene_path)
