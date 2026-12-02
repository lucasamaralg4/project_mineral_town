extends SceneTree

func _init():
	call_deferred("_run_test")

func _run_test():
	var main_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(main_scene)
	
	for i in range(5):
		await process_frame
	
	var house = main_scene.world_container.get_child(0)
	if house:
		house.queue_free()
	
	var farm = load("res://scenes/farm_field.tscn").instantiate()
	main_scene.world_container.add_child(farm)
	
	for i in range(15):
		await process_frame
	
	var player = farm.get_node("YSortEntities/Player")
	var cam = player.get_node("Camera2D")
	cam.position_smoothing_enabled = false
	
	# Test A: Pete behind Chicken Coop roof (X=144, Y=414 < Coop Y=528)
	player.global_position = Vector2(144, 414)
	player.apply_facing_from_vec(Vector2i(0, 1))
	cam.global_position = player.global_position
	
	for i in range(10):
		await process_frame
	
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("screenshot_coop_behind.png")
	print("Saved screenshot_coop_behind.png! Player at: ", player.global_position)
	
	quit()
