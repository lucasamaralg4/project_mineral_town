extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var main_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(main_scene)
	
	for i in range(10):
		await process_frame
	
	var hud = main_scene.get_node("HUD")
	hud.toggle_inventory()
	
	for i in range(10):
		await process_frame
	
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("screenshot_current_inventory.png")
	print("Saved screenshot_current_inventory.png!")
	quit()
