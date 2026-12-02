extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	for i in range(15):
		await process_frame
	
	var gm = root.get_node("/root/GameManager")
	var player = farm_scene.get_node("YSortEntities/Player")
	
	# Equip Watering Can
	gm.equipped_tool = gm.get_item_def("WateringCan")
	gm.tool_equipped_changed.emit(gm.equipped_tool)
	
	# 1. TEST WATERING DOWN
	player.global_position = Vector2(280, 200)
	player.snap_to_grid()
	player.apply_facing_from_vec(Vector2i(0, 1))
	player.set_anim("idle_down")
	
	for i in range(5):
		await process_frame
	
	# Start tool action
	player.use_tool()
	
	# Wait for watering frame (frame 1 or 2 of tool_water_down: duration is 10 ticks ~ 0.16s)
	# Wait ~0.20 seconds to be in frame 1 (watering posture)
	await create_timer(0.20).timeout
	
	var img_down = root.get_viewport().get_texture().get_image()
	img_down.save_png("screenshot_watering_down.png")
	print("Saved screenshot_watering_down.png!")
	
	# Wait for action to finish
	while player.is_acting:
		await process_frame
	
	for i in range(10):
		await process_frame
	
	# 2. TEST WATERING UP
	player.apply_facing_from_vec(Vector2i(0, -1))
	player.set_anim("idle_up")
	
	for i in range(5):
		await process_frame
	
	player.use_tool()
	await create_timer(0.20).timeout
	
	var img_up = root.get_viewport().get_texture().get_image()
	img_up.save_png("screenshot_watering_up.png")
	print("Saved screenshot_watering_up.png!")
	
	quit()
