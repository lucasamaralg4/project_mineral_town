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
	
	# Find the DayNightModulate inside farm_scene!
	var farm_mod = farm_scene.get_node("DayNightModulate")
	print("Found farm_mod in FarmField: ", farm_mod)
	
	# Set to Rainy weather
	gm.weather = "Rainy"
	gm.weather_changed.emit("Rainy")
	gm.hour = 12
	gm.minute = 0
	dnm.update_lighting(true)
	
	# Apply dnm.current_color to farm_mod!
	farm_mod.color = dnm.current_color
	print("farm_mod.color set to: ", farm_mod.color)
	
	for i in range(5):
		await process_frame
		
	var img = root.get_viewport().get_texture().get_image()
	var p = img.get_pixel(50, 50)
	print("Pixel at (50, 50) in rainy day: ", p)
	print("In 0..255: R=%d, G=%d, B=%d" % [int(p.r * 255), int(p.g * 255), int(p.b * 255)])
	
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/actual_rainy_world_fixed.png")
	print("Saved actual_rainy_world_fixed.png!")
	quit()
