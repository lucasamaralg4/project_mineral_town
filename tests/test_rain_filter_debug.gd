extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	for i in range(15):
		await process_frame
		
	var gm = root.get_node("/root/GameManager")
	var dnm = root.get_node("/root/DayNightManager")
	
	# Attach active_modulate to farm_scene directly!
	if dnm.active_modulate:
		dnm.active_modulate.get_parent().remove_child(dnm.active_modulate)
		farm_scene.add_child(dnm.active_modulate)
		print("Reparented active_modulate to farm_scene: ", dnm.active_modulate.get_parent().name)
	
	# Test 1: Sunny Day at 12:00
	gm.weather = "Sunny"
	gm.weather_changed.emit("Sunny")
	gm.hour = 12
	gm.minute = 0
	dnm.update_lighting(true)
	
	for i in range(10):
		await process_frame
		
	var img_sunny = root.get_viewport().get_texture().get_image()
	img_sunny.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/fixed_sunny_world.png")
	
	# Test 2: Rainy Day at 12:00
	gm.weather = "Rainy"
	gm.weather_changed.emit("Rainy")
	dnm.update_lighting(true)
	
	for i in range(10):
		await process_frame
		
	var img_rainy = root.get_viewport().get_texture().get_image()
	img_rainy.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/fixed_rainy_world.png")
	
	print("Done test!")
	quit()
